// Eye alignment of a 3D video around the viewer. A film whose two lenses sat a little askew shows
// one eye's picture higher than the other's, or turned against it, and the eyes strain or see
// double. Here the wearer moves the right eye's picture up or down and turns it to meet the
// left's; it is kept for each file of their own. As filmed (both zero) until chosen.

struct VideoAlign: Equatable {
    /// Degrees the right eye's picture is moved up (negative: down).
    var vertical: Float = 0
    /// Degrees it is turned counter-clockwise (negative: clockwise).
    var roll: Float = 0

    static let range: ClosedRange<Float> = -3...3
    static let step: Float = 0.25
    /// Files remembered at most; the one set longest ago is forgotten first.
    static let kept = 200

    var isZero: Bool { vertical == 0 && roll == 0 }
    var radians: SIMD2<Float> { SIMD2<Float>(vertical, roll) * (Float.pi / 180) }

    static func clamped(_ degrees: Float) -> Float {
        degrees.isFinite ? min(max(degrees, range.lowerBound), range.upperBound) : 0
    }

    func moved(vertical up: Int = 0, roll turns: Int = 0) -> VideoAlign {
        VideoAlign(vertical: Self.clamped(vertical + Float(up) * Self.step),
                   roll: Self.clamped(roll + Float(turns) * Self.step))
    }

    /// The step an arrow key takes while Align's row is open (Mac key codes): ↑ and ↓ move the
    /// right eye's picture, ← turns it counter-clockwise and → clockwise. nil: not an arrow.
    static func step(forKey code: UInt16) -> (vertical: Int, roll: Int)? {
        switch code {
        case 126: (1, 0)
        case 125: (-1, 0)
        case 123: (0, 1)
        case 124: (0, -1)
        default: nil
        }
    }

    static func label(_ degrees: Float) -> String {
        degrees == 0 ? "0°" : "\(degrees > 0 ? "+" : "−")\(abs(degrees))°"
    }

    /// The kept list (path: [vertical, roll, when]) with `align` for `path`; a video as filmed
    /// is not kept.
    static func storing(_ align: VideoAlign, for path: String, at time: Double,
                        in all: [String: [Double]]) -> [String: [Double]] {
        var all = all
        all[path] = align.isZero ? nil : [Double(align.vertical), Double(align.roll), time]
        while all.count > kept, let oldest = all.min(by: { ($0.value.last ?? 0) < ($1.value.last ?? 0) }) {
            all[oldest.key] = nil
        }
        return all
    }

    static func stored(for path: String, in all: [String: [Double]]) -> VideoAlign {
        guard let entry = all[path], entry.count >= 2 else { return VideoAlign() }
        return VideoAlign(vertical: clamped(Float(entry[0])), roll: clamped(Float(entry[1])))
    }
}
