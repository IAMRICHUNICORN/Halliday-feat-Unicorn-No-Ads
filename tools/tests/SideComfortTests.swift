import Foundation

// "Side comfort": a 3D video goes flat when looked at from well to one side, not at a stray reading.
@MainActor @main struct SideComfortTests {
    static var failures = 0
    static func check(_ ok: Bool, _ what: String) {
        if !ok { failures += 1; print("FAIL: \(what)") }
    }

    static var now = 0.0

    /// Looks for `seconds` with the head at `head` degrees and the eyes at `eyes`.
    static func look(_ c: inout SideComfort, _ seconds: Double, head: Double = 0, eyes: Double?) {
        let end = now + seconds
        while now < end {
            now += 1.0 / 120
            _ = c.tick(now: now, eyeYaw: eyes) { head + $0 }
        }
    }

    static func main() {
        var c = SideComfort()
        look(&c, 1, eyes: 0)
        check(c.flatten == 0, "ahead: 3D")
        look(&c, 0.02, eyes: 35)
        look(&c, 0.5, eyes: 0)
        check(c.flatten == 0, "a stray reading changes nothing")
        look(&c, 0.12, eyes: 35)
        check(c.flatten == 1, "flat by the time the eyes have landed")
        look(&c, 0.5, eyes: 0)
        look(&c, 1, eyes: 30)
        check(c.flatten == 1, "eyes to the side: flat")
        look(&c, 1, eyes: 19)
        check(c.flatten == 1, "between the two angles it stays as it was")
        look(&c, 0.2, eyes: nil)
        check(c.flatten == 1, "a blink changes nothing")
        look(&c, 1, eyes: 0)
        check(c.flatten == 0, "back ahead: 3D")
        look(&c, 1, head: -50, eyes: 0)
        check(c.flatten == 1, "head to the other side: flat")
        look(&c, 1, head: 0, eyes: nil)
        check(c.flatten == 0, "without eye tracking the head alone brings it back")
        look(&c, 1, head: 30, eyes: 12)
        check(c.flatten == 1, "head and eyes add up")

        // "At a blink": the change waits for a moment it is not seen, and is then whole.
        var m = SideComfort()
        m.masked = true
        look(&m, 1, eyes: 0)
        /// Drifts the eyes to `to` slowly (30 degrees a second).
        func drift(_ from: Double, _ to: Double) {
            var yaw = from
            while abs(yaw - to) > 0.25 {
                yaw += to > from ? 0.25 : -0.25
                now += 1.0 / 120
                _ = m.tick(now: now, eyeYaw: yaw) { $0 }
            }
        }
        drift(0, 30)
        check(m.flatten == 0, "slowly to the side, eyes open: still 3D")
        look(&m, 0.1, eyes: nil)
        check(m.flatten == 1, "the blink: flat, whole")
        look(&m, 0.3, eyes: 30)
        drift(30, 0)
        check(m.flatten == 1, "slowly back: waits")
        look(&m, 2.0, eyes: 0)
        check(m.flatten > 0 && m.flatten < 1, "no blink for long: a slow fade")
        look(&m, 1, eyes: 0)
        check(m.flatten == 0, "and it ends in 3D")
        look(&m, 0.05, eyes: 35)
        check(m.flatten == 1, "a fast look aside hides the change")

        if failures > 0 { print("\(failures) failed"); exit(1) }
        print("side comfort: ok")
    }
}
