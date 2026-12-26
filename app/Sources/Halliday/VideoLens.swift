// Which lens a fisheye video is taken to be filmed with: how wide it sees, and how the angle from
// the lens's axis grows toward the edge of its circle. The file's name says at most the angle
// (MKX200, RF52…), and the player takes the circle to be even (equidistant). Here the wearer can
// say otherwise and see which keeps straight things straight. These are the angles the lenses are
// sold as and the textbook curves, not measurements of any one lens. As the file says until chosen.

struct VideoLens: Equatable {
    enum Curve: Int32, CaseIterable {
        case even = 0, equisolid = 1, stereographic = 2

        var label: String {
            switch self {
            case .even: "Even"
            case .equisolid: "Equisolid"
            case .stereographic: "Stereographic"
            }
        }
    }

    /// Degrees the lens sees; 0: what the file says.
    var angle: Float = 0
    var curve = Curve.even

    /// The angles offered, with a lens sold at each.
    static let angles: [(degrees: Float, label: String)] = [
        (180, "180°"), (190, "190° RF52"), (200, "200° MKX200"), (220, "220° MKX220"),
    ]
    /// Files remembered at most; the one set longest ago is forgotten first.
    static let kept = 200

    var isAsFiled: Bool { angle == 0 && curve == .even }

    /// The angle drawn with, for a file that says `filed`.
    func degrees(filed: Float) -> Float { angle > 0 ? angle : filed }

    /// How far from the circle's middle (0.5 at its edge) a ray `theta` radians off the axis
    /// falls, on a lens seeing `degrees`. The shader's `fisheye_radius` repeats this.
    static func radius(theta: Double, degrees: Double, curve: Curve, sine: (Double) -> Double, tangent: (Double) -> Double) -> Double {
        let half = degrees * .pi / 360
        switch curve {
        case .even: return 0.5 * theta / half
        case .equisolid: return 0.5 * sine(theta / 2) / sine(half / 2)
        case .stereographic: return 0.5 * tangent(theta / 2) / tangent(half / 2)
        }
    }

    /// The kept list (path: [angle, curve, when]) with `lens` for `path`; "as the file says" is
    /// not kept.
    static func storing(_ lens: VideoLens, for path: String, at time: Double,
                        in all: [String: [Double]]) -> [String: [Double]] {
        var all = all
        all[path] = lens.isAsFiled ? nil : [Double(lens.angle), Double(lens.curve.rawValue), time]
        while all.count > kept, let oldest = all.min(by: { ($0.value.last ?? 0) < ($1.value.last ?? 0) }) {
            all[oldest.key] = nil
        }
        return all
    }

    static func stored(for path: String, in all: [String: [Double]]) -> VideoLens {
        guard let entry = all[path], entry.count >= 2 else { return VideoLens() }
        let angle = Float(entry[0])
        return VideoLens(angle: angles.contains { $0.degrees == angle } ? angle : 0,
                         curve: Curve.allCases.first { Double($0.rawValue) == entry[1] } ?? .even)
    }
}
