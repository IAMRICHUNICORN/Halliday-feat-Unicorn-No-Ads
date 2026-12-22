// How far a 3D video around the viewer seems: each eye's picture is turned sideways by this
// many degrees, away from the other's (positive: farther, so near things ask less of the eyes
// to meet; negative: nearer). Kept small: far things pushed farther make the eyes diverge.

enum VideoDepth {
    static let range: ClosedRange<Float> = -2...2
    static let step: Float = 0.5

    static func stepped(_ depth: Float, by steps: Int) -> Float {
        min(max(depth + Float(steps) * step, range.lowerBound), range.upperBound)
    }

    static func label(_ depth: Float) -> String {
        depth == 0 ? "Depth 0" : "Depth \(depth > 0 ? "+" : "−")\(abs(depth))"
    }
}
