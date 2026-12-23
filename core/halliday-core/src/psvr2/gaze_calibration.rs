//! Eye calibration: from the gaze angles the headset reports to where the wearer really looks.
//!
//! The wearer looks at targets in known directions; per eye and per axis a second-order
//! surface in (yaw, pitch) is fitted by least squares. Angles are in degrees. No I/O.

/// The terms fitted for each axis: 1, x, y, xy, x², y².
const TERMS: usize = 6;
/// Fewer targets than this would leave nothing to judge the fit by.
pub const MIN_POINTS: usize = TERMS + 2;

/// One target looked at: the median of what the headset reported, and where the target was.
#[derive(Debug, Clone, Copy)]
pub struct Sample {
    pub reported: [f64; 2],
    pub target: [f64; 2],
}

#[derive(Debug, Clone, PartialEq)]
pub struct Calibration {
    yaw: [f64; TERMS],
    pitch: [f64; TERMS],
}

// Scaled to about ±1 so that the normal equations stay well conditioned.
fn terms([x, y]: [f64; 2]) -> [f64; TERMS] {
    let (x, y) = (x / 40.0, y / 40.0);
    [1.0, x, y, x * y, x * x, y * y]
}

fn solve(mut a: [[f64; TERMS]; TERMS], mut b: [f64; TERMS]) -> Option<[f64; TERMS]> {
    for col in 0..TERMS {
        let pivot = (col..TERMS).max_by(|&i, &j| a[i][col].abs().total_cmp(&a[j][col].abs()))?;
        if a[pivot][col].abs() < 1e-9 {
            return None;
        }
        a.swap(col, pivot);
        b.swap(col, pivot);
        let lead = a[col];
        for row in col + 1..TERMS {
            let f = a[row][col] / lead[col];
            for (cell, l) in a[row].iter_mut().zip(lead).skip(col) {
                *cell -= f * l;
            }
            b[row] -= f * b[col];
        }
    }
    let mut x = [0.0; TERMS];
    for row in (0..TERMS).rev() {
        let known: f64 = (row + 1..TERMS).map(|k| a[row][k] * x[k]).sum();
        x[row] = (b[row] - known) / a[row][row];
    }
    Some(x)
}

impl Calibration {
    /// The fit as numbers to keep: yaw's terms, then pitch's.
    pub fn coefficients(&self) -> [f64; 2 * TERMS] {
        let mut all = [0.0; 2 * TERMS];
        all[..TERMS].copy_from_slice(&self.yaw);
        all[TERMS..].copy_from_slice(&self.pitch);
        all
    }

    pub fn from_coefficients(all: [f64; 2 * TERMS]) -> Calibration {
        let mut fit = Calibration {
            yaw: [0.0; TERMS],
            pitch: [0.0; TERMS],
        };
        fit.yaw.copy_from_slice(&all[..TERMS]);
        fit.pitch.copy_from_slice(&all[TERMS..]);
        fit
    }

    /// `None` when there are too few targets, or they don't span both directions.
    pub fn fit(samples: &[Sample]) -> Option<Calibration> {
        if samples.len() < MIN_POINTS {
            return None;
        }
        let axis = |which: usize| {
            let mut a = [[0.0; TERMS]; TERMS];
            let mut b = [0.0; TERMS];
            for s in samples {
                let t = terms(s.reported);
                for i in 0..TERMS {
                    for j in 0..TERMS {
                        a[i][j] += t[i] * t[j];
                    }
                    b[i] += t[i] * s.target[which];
                }
            }
            solve(a, b)
        };
        Some(Calibration {
            yaw: axis(0)?,
            pitch: axis(1)?,
        })
    }

    /// Where the wearer looks, for what the headset reports.
    pub fn apply(&self, reported: [f64; 2]) -> [f64; 2] {
        let t = terms(reported);
        let dot = |c: &[f64; TERMS]| c.iter().zip(t).map(|(c, t)| c * t).sum();
        [dot(&self.yaw), dot(&self.pitch)]
    }

    /// The typical distance in degrees between targets and what the fit makes of them.
    pub fn rms_error(&self, samples: &[Sample]) -> f64 {
        let sum: f64 = samples
            .iter()
            .map(|s| {
                let got = self.apply(s.reported);
                (got[0] - s.target[0]).powi(2) + (got[1] - s.target[1]).powi(2)
            })
            .sum();
        (sum / samples.len().max(1) as f64).sqrt()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// What a headset with an offset, a scale error and a little skew would report.
    fn reported([x, y]: [f64; 2]) -> [f64; 2] {
        [1.1 * x + 0.05 * y - 1.0, 0.95 * y + 11.0 + 0.001 * x * x]
    }

    fn grid() -> Vec<Sample> {
        let mut samples = Vec::new();
        for x in [-20.0, 0.0, 20.0] {
            for y in [-15.0, 0.0, 15.0] {
                samples.push(Sample {
                    reported: reported([x, y]),
                    target: [x, y],
                });
            }
        }
        samples
    }

    #[test]
    fn takes_out_offset_scale_and_skew_between_the_targets() {
        let fit = Calibration::fit(&grid()).unwrap();
        assert!(fit.rms_error(&grid()) < 0.3);
        let got = fit.apply(reported([10.0, -7.0]));
        assert!(
            (got[0] - 10.0).abs() < 0.5 && (got[1] + 7.0).abs() < 0.5,
            "{got:?}"
        );
    }

    #[test]
    fn refuses_what_cannot_be_fitted() {
        assert!(Calibration::fit(&grid()[..MIN_POINTS - 1]).is_none());
        let line: Vec<Sample> = (0..9)
            .map(|i| Sample {
                reported: [i as f64, 0.0],
                target: [i as f64, 0.0],
            })
            .collect();
        assert!(Calibration::fit(&line).is_none());
    }
}
