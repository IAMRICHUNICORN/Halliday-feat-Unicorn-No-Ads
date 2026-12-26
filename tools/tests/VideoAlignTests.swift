@main
struct VideoAlignTests {
    static func check(_ ok: Bool, _ what: String) {
        if !ok { fatalError(what) }
    }

    static func main() {
        let filmed = VideoAlign()
        check(filmed.isZero && filmed.radians == .zero, "as filmed until chosen")
        check(filmed.moved(vertical: 1).vertical == 0.25, "a step up")
        check(filmed.moved(roll: -2).roll == -0.5, "two steps clockwise")
        check(filmed.moved(vertical: 100).vertical == 3 && filmed.moved(vertical: -100).vertical == -3, "no farther than 3 degrees")
        check(VideoAlign.clamped(.nan) == 0, "a broken number is none")
        check(VideoAlign.label(0) == "0°" && VideoAlign.label(0.25) == "+0.25°" && VideoAlign.label(-1) == "−1.0°", "labels")

        let a = VideoAlign(vertical: 0.5, roll: -0.25)
        var all = VideoAlign.storing(a, for: "/a", at: 1, in: [:])
        check(VideoAlign.stored(for: "/a", in: all) == a, "kept for the file")
        check(VideoAlign.stored(for: "/b", in: all).isZero, "another file is as filmed")
        all = VideoAlign.storing(VideoAlign(), for: "/a", at: 2, in: all)
        check(all.isEmpty, "a file put back as filmed is forgotten")
        for i in 0...VideoAlign.kept { all = VideoAlign.storing(a, for: "/\(i)", at: Double(i), in: all) }
        check(all.count == VideoAlign.kept && all["/0"] == nil && all["/1"] != nil, "the oldest is forgotten first")
        for (code, vertical, roll) in [(UInt16(126), 1, 0), (125, -1, 0), (123, 0, 1), (124, 0, -1)] {
            let step = VideoAlign.step(forKey: code)
            check(step?.vertical == vertical && step?.roll == roll, "arrow \(code)")
        }
        check(VideoAlign.step(forKey: 49) == nil, "Space is not an arrow")
        print("video align ok")
    }
}
