import Foundation

@main
struct VideoLensTests {
    static func check(_ ok: Bool, _ what: String) {
        if !ok { fatalError(what) }
    }

    static func radius(_ degreesOff: Double, _ lens: Double, _ curve: VideoLens.Curve) -> Double {
        VideoLens.radius(theta: degreesOff * .pi / 180, degrees: lens, curve: curve, sine: { sin($0) }, tangent: { tan($0) })
    }

    static func main() {
        let filed = VideoLens()
        check(filed.isAsFiled && filed.degrees(filed: 190) == 190, "as the file says until chosen")
        check(VideoLens(angle: 220).degrees(filed: 190) == 220, "the wearer's angle wins")
        for curve in VideoLens.Curve.allCases {
            check(abs(radius(0, 190, curve)) < 1e-9, "the axis is the middle")
            check(abs(radius(95, 190, curve) - 0.5) < 1e-9, "the lens's edge is the circle's: \(curve)")
        }
        check(abs(radius(47.5, 190, .even) - 0.25) < 1e-9, "even: half the angle, half the way")
        check(radius(47.5, 190, .equisolid) > 0.25 && radius(47.5, 190, .stereographic) < 0.25, "the two curves bend apart")

        let mine = VideoLens(angle: 200, curve: .equisolid)
        var all = VideoLens.storing(mine, for: "/a", at: 1, in: [:])
        check(VideoLens.stored(for: "/a", in: all) == mine, "kept for the file")
        check(VideoLens.stored(for: "/b", in: all).isAsFiled, "another file is as filed")
        check(VideoLens.stored(for: "/c", in: ["/c": [123, 9, 0]]).isAsFiled, "an unknown entry is as filed")
        all = VideoLens.storing(VideoLens(), for: "/a", at: 2, in: all)
        check(all.isEmpty, "put back, it is forgotten")
        print("video lens ok")
    }
}
