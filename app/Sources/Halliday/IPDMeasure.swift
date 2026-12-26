// "Measure IPD": the distance between the eyes as the headset's eye tracking places them,
// against what the headset's IPD dial is set to. A trial: whether the eyes' positions give the
// wearer's true IPD has not been checked against a ruler.
// Pure (no AppKit), so `tools/test-ipd-measure.sh` runs it.

struct IPDMeasure {
    enum State: Equatable {
        /// Not enough readings yet.
        case waiting
        /// A distance no pair of eyes has: the reading is not to be trusted.
        case implausible(Double)
        /// Turn the dial until it reads `to`.
        case turn(measured: Double, to: Int)
        case matched(measured: Double)
    }

    /// Seconds of readings the value is taken from, and how many it needs.
    static let window = 2.0, needed = 60
    static let plausible = 50.0...80.0
    /// Millimetres between dial and eyes within which the dial is right: it moves in whole ones.
    static let tolerance = 0.75

    private var readings: [(at: Double, mm: Double)] = []

    mutating func add(_ mm: Double, now: Double) {
        guard mm.isFinite else { return }
        readings.append((now, mm))
    }

    /// The median of the last `window` seconds: a stray reading does not move it.
    mutating func value(now: Double) -> Double? {
        readings.removeAll { now - $0.at > Self.window }
        guard readings.count >= Self.needed else { return nil }
        let sorted = readings.map(\.mm).sorted()
        return sorted[sorted.count / 2]
    }

    mutating func state(dial: Int, now: Double) -> State {
        guard let mm = value(now: now) else { return .waiting }
        guard Self.plausible.contains(mm) else { return .implausible(mm) }
        return abs(Double(dial) - mm) <= Self.tolerance ? .matched(measured: mm) : .turn(measured: mm, to: Int(mm.rounded()))
    }
}
