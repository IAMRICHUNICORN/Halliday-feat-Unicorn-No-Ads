// "Calibrate eyes": the headset shows dots one at a time, the eyes follow them, and the fit
// (the core's `gaze_calibration`) is checked on further dots it was not fitted to. Only the
// fit's numbers and its error are kept; what the eyes did is not.
// Pure (no AppKit, no core), so `tools/test-eye-calibration.sh` runs it.

import Foundation

/// A direction from the eyes, in degrees: yaw to the wearer's left, pitch up.
struct GazeDirection: Equatable {
    var yaw: Double
    var pitch: Double

    /// Degrees between two nearby directions.
    func distance(to other: GazeDirection) -> Double {
        let c = cos((pitch + other.pitch) / 2 * .pi / 180)
        return hypot((yaw - other.yaw) * c, pitch - other.pitch)
    }
}

struct EyeCalibrationRun {
    enum Phase: Equatable {
        /// Looking at a dot; `collecting` once the eyes had time to get there.
        case dot(index: Int, collecting: Bool)
        /// Done: the mean error at the check dots, degrees.
        case result(error: Double, kept: Bool)
        /// The eyes could not be read.
        case noEyes
        case done
    }

    static let fitTargets: [GazeDirection] = [(0, 0), (20, 0), (-20, 0), (0, 15), (0, -15), (20, 15), (-20, 15), (20, -15), (-20, -15)]
        .map { GazeDirection(yaw: $0.0, pitch: $0.1) }
    /// Dots the fit does not see: they say how good it is.
    static let checkTargets: [GazeDirection] = [(10, 8), (-10, -8), (-12, 9), (12, -9)]
        .map { GazeDirection(yaw: $0.0, pitch: $0.1) }
    static var targets: [GazeDirection] { fitTargets + checkTargets }

    static let settle = 1.0, firstSettle = 3.0, collect = 1.0
    static let needed = 20, attempts = 3
    /// A fit worse than this at the check dots is not kept.
    static let acceptable = 4.0
    static let resultSeconds = 30.0

    typealias Fit = ([(reported: GazeDirection, target: GazeDirection)]) -> [Double]?
    typealias Apply = ([Double], GazeDirection) -> GazeDirection

    private(set) var phase: Phase = .dot(index: 0, collecting: false)
    private(set) var coefficients: [Double]?
    private var since: Double
    private var looks: [GazeDirection] = []
    private var failed = 0
    private var medians: [GazeDirection] = []
    private let fit: Fit
    private let apply: Apply

    init(now: Double, fit: @escaping Fit, apply: @escaping Apply) {
        since = now
        self.fit = fit
        self.apply = apply
    }

    /// Where the dot being shown is.
    var target: GazeDirection? {
        if case let .dot(index, _) = phase { return Self.targets[index] }
        return nil
    }

    /// Once a frame. `look` is a new reading, or nil when there is none (a blink, no packet).
    mutating func tick(now: Double, look: GazeDirection?) {
        switch phase {
        case let .dot(index, _):
            let settle = index == 0 && failed == 0 ? Self.firstSettle : Self.settle
            let elapsed = now - since
            if elapsed < settle { return }
            if let look { looks.append(look) }
            if elapsed < settle + Self.collect {
                phase = .dot(index: index, collecting: true)
                return
            }
            finishDot(index, now: now)
        case .result, .noEyes:
            if now - since >= Self.resultSeconds { phase = .done }
        case .done:
            break
        }
    }

    private mutating func finishDot(_ index: Int, now: Double) {
        since = now
        defer { looks.removeAll(keepingCapacity: true) }
        guard looks.count >= Self.needed else {
            failed += 1
            phase = failed >= Self.attempts ? .noEyes : .dot(index: index, collecting: false)
            return
        }
        failed = 0
        medians.append(Self.median(looks))
        if index + 1 < Self.targets.count {
            phase = .dot(index: index + 1, collecting: false)
        } else {
            judge()
        }
    }

    private mutating func judge() {
        let count = Self.fitTargets.count
        guard let found = fit((0..<count).map { (reported: medians[$0], target: Self.fitTargets[$0]) }) else {
            phase = .noEyes
            return
        }
        let errors = Self.checkTargets.indices.map { apply(found, medians[count + $0]).distance(to: Self.checkTargets[$0]) }
        let error = errors.reduce(0, +) / Double(errors.count)
        let kept = error <= Self.acceptable
        coefficients = found
        phase = .result(error: error, kept: kept)
    }

    static func median(_ looks: [GazeDirection]) -> GazeDirection {
        func middle(_ v: [Double]) -> Double {
            let s = v.sorted()
            return s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2
        }
        return GazeDirection(yaw: middle(looks.map(\.yaw)), pitch: middle(looks.map(\.pitch)))
    }
}

/// The kept calibration.
struct EyeCalibrationStore {
    static let key = "eyeCalibration", errorKey = "eyeCalibrationError"
    let defaults: UserDefaults

    func save(_ coefficients: [Double], error: Double) {
        defaults.set(coefficients, forKey: Self.key)
        defaults.set(error, forKey: Self.errorKey)
    }

    var coefficients: [Double]? {
        guard let all = defaults.array(forKey: Self.key) as? [Double], all.count == 12,
              all.allSatisfy(\.isFinite) else { return nil }
        return all
    }
}
