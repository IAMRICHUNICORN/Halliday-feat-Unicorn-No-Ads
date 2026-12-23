import Foundation

// "Calibrate eyes": the run walks its dots, fits on nine, is judged on four others, and keeps
// only the fit's numbers.
@MainActor @main struct EyeCalibrationTests {
    static var failures = 0
    static func check(_ ok: Bool, _ what: String) {
        if !ok { failures += 1; print("FAIL: \(what)") }
    }

    /// Eyes that report 12° high and a little off, looking at `target`.
    static func reported(_ target: GazeDirection) -> GazeDirection { GazeDirection(yaw: target.yaw + 1, pitch: target.pitch + 12) }

    /// Runs to the end of the dots at 60 Hz; `eyes` gives the reading for a dot.
    static func play(_ eyes: (GazeDirection) -> GazeDirection?) -> (EyeCalibrationRun, Double) {
        // The stand-in fit: the mean offset.
        var run = EyeCalibrationRun(now: 0, fit: { s in
            [s.map { $0.target.yaw - $0.reported.yaw }.reduce(0, +) / Double(s.count),
             s.map { $0.target.pitch - $0.reported.pitch }.reduce(0, +) / Double(s.count)]
        }, apply: { c, l in GazeDirection(yaw: l.yaw + c[0], pitch: l.pitch + c[1]) })
        var now = 0.0
        while let target = run.target, now < 300 {
            now += 1.0 / 60
            run.tick(now: now, look: eyes(target))
        }
        return (run, now)
    }

    static func main() {
        check(EyeCalibrationRun.fitTargets.count == 9 && EyeCalibrationRun.checkTargets.count == 4, "nine and four")
        check(EyeCalibrationRun.checkTargets.allSatisfy { !EyeCalibrationRun.fitTargets.contains($0) }, "the check dots are others")

        let (good, seconds) = play { reported($0) }
        if case let .result(error, kept) = good.phase {
            check(kept && error < 0.01, "steady eyes: kept, no error (\(error))")
        } else {
            check(false, "steady eyes end in a result: \(good.phase)")
        }
        check(seconds > 26 && seconds < 32, "about half a minute: \(seconds)")

        // Eyes off by a lot at the check dots only: not kept.
        let (bad, _) = play { t in
            EyeCalibrationRun.checkTargets.contains(t) ? GazeDirection(yaw: t.yaw + 20, pitch: t.pitch) : reported(t)
        }
        if case let .result(_, kept) = bad.phase { check(!kept, "a poor fit is not kept") } else { check(false, "a poor fit is judged") }

        let (blind, _) = play { _ in nil }
        check(blind.phase == .noEyes, "no readings: says so, \(blind.phase)")

        var closing = blind
        closing.tick(now: 1000, look: nil)
        check(closing.phase == .done, "the last screen closes by itself")

        let spread = [(0.0, 0.0), (1, 1), (90, -90)].map { GazeDirection(yaw: $0.0, pitch: $0.1) }
        check(EyeCalibrationRun.median(spread) == GazeDirection(yaw: 1, pitch: 0), "the median ignores a stray look")

        let name = "halliday-eye-test-\(getpid())"
        let store = EyeCalibrationStore(defaults: UserDefaults(suiteName: name)!)
        check(store.coefficients == nil, "nothing kept yet")
        store.save(Array(repeating: 0.5, count: 12), error: 1.5)
        check(store.coefficients == Array(repeating: 0.5, count: 12), "kept")
        store.save([1, 2], error: 0)
        check(store.coefficients == nil, "a wrong length is not a calibration")
        UserDefaults.standard.removePersistentDomain(forName: name)

        if failures > 0 { print("\(failures) failed"); exit(1) }
        print("eye calibration: ok")
    }
}
