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
        check(!SideComfort.onByDefault, "off until the wearer chooses it: a 3D video stays 3D")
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

        // "At a blink": nothing changes until the eyes close.
        var m = SideComfort()
        m.masked = true
        look(&m, 1, eyes: 0)
        look(&m, 3, eyes: 30)
        check(m.flatten == 0, "looking aside for long: still 3D")
        look(&m, 0.15, eyes: nil)
        check(m.flatten == 1, "a blink: flat, whole")
        look(&m, 3, eyes: 0)
        check(m.flatten == 1, "looking back: waits")
        look(&m, 0.15, eyes: nil)
        check(m.flatten == 0, "a blink: 3D again")
        look(&m, 1, head: 50, eyes: 0)
        check(m.flatten == 0, "the head turned: waits")
        look(&m, 0.15, head: 50, eyes: nil)
        check(m.flatten == 1, "and the blink")

        // At a blink, three quick ones aside hold 2D; three more let go.
        var h = SideComfort()
        h.masked = true
        func blink(eyes: Double) {
            look(&h, 0.15, eyes: nil)
            look(&h, 0.15, eyes: eyes)
        }
        look(&h, 1, eyes: 30)
        blink(eyes: 30)
        check(h.flatten == 1 && !h.held, "one blink aside: flat, not held")
        look(&h, 3, eyes: 30)
        blink(eyes: 30)
        blink(eyes: 30)
        check(!h.held, "two quick blinks don't hold")
        blink(eyes: 30)
        check(h.held && h.flatten == 1, "three quick blinks aside: held")
        look(&h, 3, eyes: 0)
        blink(eyes: 0)
        check(h.flatten == 1, "a blink ahead keeps it")
        look(&h, 3, eyes: 0)
        blink(eyes: 0)
        blink(eyes: 0)
        blink(eyes: 0)
        check(!h.held && h.flatten == 0, "three quick blinks: 3D, at a blink again")

        if failures > 0 { print("\(failures) failed"); exit(1) }
        print("side comfort: ok")
    }
}
