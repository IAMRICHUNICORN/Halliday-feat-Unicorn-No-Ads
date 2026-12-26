import Foundation

@main
struct VideoOnScreenTests {
    static func check(_ ok: Bool, _ what: String) {
        if !ok { fatalError(what) }
    }

    /// Feeds pictures held for `holds` refreshes over and over until a line comes.
    static func run(_ holds: [Int], period: Double, skipEvery: Int = 0) -> String {
        var m = VideoOnScreen()
        var time = 100.0
        var picture: UInt64 = 1
        for i in 0..<10_000 {
            for _ in 0..<holds[i % holds.count] {
                if let line = m.shown(picture: picture, at: time, period: period, smooth: false) { return line }
                time += period
            }
            picture += skipEvery > 0 && i % skipEvery == 0 ? 2 : 1
        }
        fatalError("no line")
    }

    static func main() {
        let p = 1.0 / 120
        let even = run([4], period: p)
        check(even.contains("600 pictures, 4.00 refreshes") && even.contains("4x600") && even.contains("uneven 0, never shown 0"), even)
        let pulled = run([5, 3], period: p)
        check(pulled.contains("uneven 600"), "4 on the mean but shown 5 and 3: all uneven: " + pulled)
        let cinema = run([3, 4, 4, 4], period: 1.0 / 90)
        check(cinema.contains("3.75 refreshes") && cinema.contains("uneven 0"), "24 at 90 Hz alternates by nature: " + cinema)
        let dropped = run([2], period: p, skipEvery: 100)
        check(dropped.contains("never shown 6"), dropped)

        check(VideoOnScreen.steady(mean: 2.01) == 2...2, "one count beside a near-whole mean")
        check(VideoOnScreen.steady(mean: 2.5) == 2...3, "two beside a half")
        check(VideoOnScreen.twoPlaces(4.0) == "4.00" && VideoOnScreen.twoPlaces(3.756) == "3.76", "numbers")

        // A pause is not judder, and time running backwards is left out.
        var m = VideoOnScreen()
        _ = m.shown(picture: 1, at: 1, period: p, smooth: false)
        for i in 1...200 { _ = m.shown(picture: 1, at: 1 + Double(i) * p, period: p, smooth: false) }
        check(m.shown(picture: 2, at: 1 + 201 * p, period: p, smooth: false) == nil, "a long hold is let go")
        check(m.shown(picture: 3, at: 0.5, period: p, smooth: false) == nil, "out of order")
        print("video on screen ok")
    }
}
