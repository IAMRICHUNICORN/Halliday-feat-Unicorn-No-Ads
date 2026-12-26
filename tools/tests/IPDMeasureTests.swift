import Foundation

// "Measure IPD": the dial is judged against the median of the eyes' readings.
@main struct IPDMeasureTests {
    static func main() {
        var failures = 0
        func check(_ ok: Bool, _ what: String) {
            if !ok { failures += 1; print("FAIL: \(what)") }
        }
        func filled(_ mm: Double) -> IPDMeasure {
            var m = IPDMeasure()
            for i in 0..<120 { m.add(i % 17 == 0 ? mm + 9 : mm, now: Double(i) / 120) }
            return m
        }
        var few = IPDMeasure()
        few.add(63, now: 0)
        check(few.state(dial: 63, now: 0) == .waiting, "one reading says nothing")
        var m = filled(63.4)
        check(m.state(dial: 63, now: 1) == .matched(measured: 63.4), "within a whole step: right")
        check(m.state(dial: 61, now: 1) == .turn(measured: 63.4, to: 63), "off: says what to turn to")
        check(m.state(dial: 63, now: 10) == .waiting, "old readings are dropped")
        var far = filled(12)
        check(far.state(dial: 63, now: 1) == .implausible(12), "no eyes are 12 mm apart")

        if failures > 0 { print("\(failures) failed"); exit(1) }
        print("ipd measure: ok")
    }
}
