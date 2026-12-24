@main
struct TrackpadGesturesTests {
    static func main() {
        func two(_ y: Float) -> [SIMD2<Float>] { [SIMD2(0.4, y), SIMD2(0.6, y)] }
        func five(_ r: Float) -> [SIMD2<Float>] {
            [SIMD2(0.5 - r, 0.5), SIMD2(0.5 + r, 0.5), SIMD2(0.5, 0.5 - r), SIMD2(0.5, 0.5 + r), SIMD2(0.5 + r, 0.5)]
        }

        // Two fingers pressed and moved down turn the view up; unpressed (a scroll) they do nothing.
        var g = TrackpadGestures()
        precondition(g.frame(two(0.6), pressed: true, time: 0).isEmpty)
        guard case .tilt(let up)? = g.frame(two(0.5), pressed: true, time: 0.01).first else { preconditionFailure("tilt") }
        precondition(up > 0)
        precondition(g.frame(two(0.3), pressed: false, time: 0.02).isEmpty)
        precondition(g.frame([SIMD2(0.5, 0.5)], pressed: true, time: 0.03).isEmpty)
        // Pressing again elsewhere starts afresh: no jump.
        precondition(g.frame(two(0.9), pressed: true, time: 0.04).isEmpty)

        // Five fingers spread zoom in, drawn together out; four do nothing.
        g = TrackpadGestures()
        precondition(g.frame(five(0.1), pressed: false, time: 0).isEmpty)
        let out = g.frame(five(0.14), pressed: false, time: 0.1)
        precondition(!out.isEmpty && out.allSatisfy { $0 == .zoom(0.1) })
        let back = g.frame(five(0.1), pressed: false, time: 0.2)
        precondition(!back.isEmpty && back.allSatisfy { $0 == .zoom(-0.1) })
        precondition(g.frame(Array(five(0.2).prefix(4)), pressed: false, time: 0.3).isEmpty)

        // Three quick taps with two fingers reset; a slow third, one finger or a press don't.
        func taps(_ fingers: [SIMD2<Float>], at times: [Double], pressed: Bool = false) -> [TrackpadGestures.Action] {
            var g = TrackpadGestures()
            var all: [TrackpadGestures.Action] = []
            for t in times {
                all += g.frame(fingers, pressed: pressed, time: t)
                all += g.frame([], pressed: false, time: t + 0.08)
            }
            return all
        }
        precondition(taps(two(0.5), at: [0, 0.3, 0.6]) == [.reset])
        precondition(taps(two(0.5), at: [0, 0.3]).isEmpty)
        precondition(taps(two(0.5), at: [0, 0.3, 1.8]).isEmpty)
        precondition(taps([SIMD2(0.5, 0.5)], at: [0, 0.3, 0.6]).isEmpty)
        precondition(taps(two(0.5), at: [0, 0.3, 0.6], pressed: true).isEmpty)
        print("trackpad gestures: ok")
    }
}
