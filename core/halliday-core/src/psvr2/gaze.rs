//! The eye-gaze stream's packets (interface 5, switched on by report 0x0C).
//!
//! Layout ported from PSVR2Toolkit's `hmd2_gaze.h` (BnuuySolutions, MIT), as GAV PSVR2 Player's
//! `psvr2_gaze` reads it on macOS (MIT). See THIRD-PARTY.md. Pure parsing, no I/O.

/// A packet's size; its first bytes are `GS`.
pub const PACKET_SIZE: usize = 0x148;

/// A value with the headset's own word on whether it holds.
#[derive(Debug, Clone, Copy, Default, PartialEq)]
pub struct Flagged<T> {
    pub valid: bool,
    pub value: T,
}

#[derive(Debug, Clone, Copy, Default, PartialEq)]
pub struct Eye {
    pub origin_mm: Flagged<[f32; 3]>,
    pub direction: Flagged<[f32; 3]>,
    pub pupil_mm: Flagged<f32>,
    /// The pupil's place in its camera's sensor.
    pub pupil_position: Flagged<[f32; 2]>,
    pub position_guide: Flagged<[f32; 2]>,
    pub blink: Flagged<bool>,
}

#[derive(Debug, Clone, Copy, Default, PartialEq)]
pub struct Gaze {
    pub frame: u32,
    /// 0 when the headset holds no user's calibration.
    pub calibration_id: u32,
    pub left: Eye,
    pub right: Eye,
    pub combined: Flagged<[f32; 3]>,
    /// The second record the headset sends, for foveated rendering: its own state and the
    /// combined direction.
    pub tracking_state: u32,
    pub foveated: [f32; 3],
}

impl Gaze {
    /// Where the eyes look, as (yaw to the wearer's left, pitch up) in degrees: the two eyes'
    /// valid directions together. `None` while neither is (a blink).
    pub fn angles(&self) -> Option<[f32; 2]> {
        let mut sum = [0.0f32; 3];
        for eye in [&self.left, &self.right] {
            if eye.direction.valid {
                for (s, v) in sum.iter_mut().zip(eye.direction.value) {
                    *s += v;
                }
            }
        }
        let [x, y, z] = sum;
        let length = (x * x + y * y + z * z).sqrt();
        if length < 1e-6 || !length.is_finite() {
            return None;
        }
        Some([x.atan2(z).to_degrees(), (y / length).asin().to_degrees()])
    }

    /// The distance between the two eyes' origins in millimetres, while both hold. Whether
    /// this equals the wearer's IPD has not been checked against a ruler.
    pub fn ipd_mm(&self) -> Option<f32> {
        let (l, r) = (self.left.origin_mm, self.right.origin_mm);
        if !l.valid || !r.valid {
            return None;
        }
        let squared: f32 = l.value.iter().zip(r.value).map(|(a, b)| (a - b) * (a - b)).sum();
        let distance = squared.sqrt();
        (distance.is_finite() && distance > 0.0).then_some(distance)
    }

    /// `None` for anything that is not a whole gaze packet.
    pub fn parse(data: &[u8]) -> Option<Gaze> {
        if data.len() < PACKET_SIZE || &data[..2] != b"GS" {
            return None;
        }
        let word =
            |at: usize| u32::from_le_bytes([data[at], data[at + 1], data[at + 2], data[at + 3]]);
        let float = |at: usize| f32::from_bits(word(at));
        let two = |at: usize| [float(at), float(at + 4)];
        let three = |at: usize| [float(at), float(at + 4), float(at + 8)];
        let flag = |at: usize| word(at) != 0;
        let eye = |at: usize| Eye {
            origin_mm: Flagged {
                valid: flag(at),
                value: three(at + 4),
            },
            direction: Flagged {
                valid: flag(at + 16),
                value: three(at + 20),
            },
            pupil_mm: Flagged {
                valid: flag(at + 32),
                value: float(at + 36),
            },
            pupil_position: Flagged {
                valid: flag(at + 40),
                value: two(at + 44),
            },
            position_guide: Flagged {
                valid: flag(at + 52),
                value: two(at + 56),
            },
            blink: Flagged {
                valid: flag(at + 64),
                value: flag(at + 68),
            },
        };
        Some(Gaze {
            frame: word(88),
            calibration_id: word(60),
            left: eye(92),
            right: eye(164),
            combined: Flagged {
                valid: flag(252),
                value: three(256),
            },
            tracking_state: word(284),
            foveated: three(312),
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn packet() -> Vec<u8> {
        let mut data = vec![0u8; PACKET_SIZE];
        data[..2].copy_from_slice(b"GS");
        data
    }

    fn put(data: &mut [u8], at: usize, value: u32) {
        data[at..at + 4].copy_from_slice(&value.to_le_bytes());
    }

    #[test]
    fn reads_both_eyes_at_their_places() {
        let mut data = packet();
        put(&mut data, 88, 7);
        // Left: direction valid, its z. Right: pupil diameter and a blink.
        put(&mut data, 92 + 16, 1);
        put(&mut data, 92 + 28, (-1.0f32).to_bits());
        put(&mut data, 164 + 32, 1);
        put(&mut data, 164 + 36, 3.5f32.to_bits());
        put(&mut data, 164 + 64, 1);
        put(&mut data, 164 + 68, 1);
        put(&mut data, 284, 2);
        put(&mut data, 320, 0.5f32.to_bits());
        let gaze = Gaze::parse(&data).unwrap();
        assert_eq!(gaze.frame, 7);
        assert!(gaze.left.direction.valid && !gaze.right.direction.valid);
        assert_eq!(gaze.left.direction.value, [0.0, 0.0, -1.0]);
        assert_eq!(
            gaze.right.pupil_mm,
            Flagged {
                valid: true,
                value: 3.5
            }
        );
        assert_eq!(
            gaze.right.blink,
            Flagged {
                valid: true,
                value: true
            }
        );
        assert_eq!(gaze.tracking_state, 2);
        assert_eq!(gaze.foveated[2], 0.5);
    }

    #[test]
    fn looks_where_the_valid_eyes_look() {
        let mut gaze = Gaze::default();
        assert_eq!(gaze.angles(), None);
        gaze.left.direction = Flagged {
            valid: true,
            value: [1.0, 0.0, 1.0],
        };
        gaze.right.direction = Flagged {
            valid: false,
            value: [0.0, 1.0, 0.0],
        };
        let [yaw, pitch] = gaze.angles().unwrap();
        assert!((yaw - 45.0).abs() < 1e-3 && pitch.abs() < 1e-3);
    }

    #[test]
    fn measures_between_the_two_origins() {
        let mut gaze = Gaze::default();
        gaze.left.origin_mm = Flagged {
            valid: true,
            value: [32.0, 1.0, 0.0],
        };
        assert_eq!(gaze.ipd_mm(), None);
        gaze.right.origin_mm = Flagged {
            valid: true,
            value: [-31.0, 1.0, 0.0],
        };
        assert!((gaze.ipd_mm().unwrap() - 63.0).abs() < 1e-3);
    }

    #[test]
    fn refuses_other_packets() {
        assert!(Gaze::parse(&packet()[..PACKET_SIZE - 1]).is_none());
        let mut other = packet();
        other[1] = b'C';
        assert!(Gaze::parse(&other).is_none());
    }
}
