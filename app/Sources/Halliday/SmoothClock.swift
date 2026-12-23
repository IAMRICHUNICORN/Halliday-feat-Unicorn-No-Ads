// "Smooth" in the video player: the time a picture is chosen for moves in whole refresh steps,
// held to the sound's clock only gently. The sound's clock read once a frame is uneven by a few
// milliseconds, so a 60 fps picture on 120 Hz was held 1, 2 or 3 refreshes (the log's
// `[video] cadence:` line). Nothing is interpolated and no picture is made up.

struct SmoothClock {
    private var time: Double?
    private var host = 0.0
    /// The time between rendered frames, learned from them.
    private(set) var period = 1.0 / 120
    /// How far the two clocks may part before the sound's is taken as it is (a seek, a stall).
    static let reset = 0.1
    /// The part of the difference taken back each frame.
    static let pull = 0.01

    /// The time to show a picture for. `player`: the sound's clock; `host`: now; `rate`: 0 paused.
    mutating func time(player: Double, host now: Double, rate: Double) -> Double {
        let elapsed = now - host
        host = now
        guard let last = time, rate > 0, elapsed > 0, elapsed < 0.5 else {
            time = rate > 0 ? player : nil
            return player
        }
        let steps = max(1, (elapsed / period).rounded())
        let one = elapsed / steps
        if one > period * 0.7, one < period * 1.3 { period += (one - period) * 0.01 }
        let predicted = last + steps * period * rate
        let error = player - predicted
        let next = abs(error) > Self.reset ? player : predicted + error * Self.pull
        time = next
        return next
    }
}
