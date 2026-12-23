import Foundation

@main
struct SmoothClockTests {
    /// The share of 59.94 fps pictures held exactly two frames at 120 Hz, the sound's clock
    /// uneven by ±5 ms and the frames' start by ±2 ms.
    static func even(smooth: Bool) -> Double {
        var seed: UInt64 = 7
        func jitter(_ most: Double) -> Double {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return (Double(seed >> 11) / Double(1 << 53) * 2 - 1) * most
        }
        var clock = SmoothClock()
        var cadence = VideoCadence()
        var shown = -1
        var line: String?
        for i in 0..<6000 {
            let now = Double(i) / 120 + jitter(0.002)
            let player = Double(i) / 120 + 10 + jitter(0.005)
            let time = smooth ? clock.time(player: player, host: now, rate: 1) : player
            let picture = Int((time + 0.008) * 60000 / 1001)
            line = cadence.frame(newPicture: picture > shown, every: 5900) ?? line
            shown = max(shown, picture)
        }
        let held = line!.split(separator: " ").last!.split(separator: "/").map { Double($0)! }
        return held[1] / held.reduce(0, +)
    }

    static func main() {
        precondition(even(smooth: false) < 0.8)
        precondition(even(smooth: true) > 0.97)

        var clock = SmoothClock()
        precondition(clock.time(player: 5, host: 0, rate: 1) == 5)
        // A seek is taken at once; a pause gives the sound's clock.
        precondition(clock.time(player: 50, host: 1.0 / 120, rate: 1) == 50)
        precondition(clock.time(player: 50.5, host: 2.0 / 120, rate: 0) == 50.5)
        precondition(clock.time(player: 50.6, host: 3.0 / 120, rate: 1) == 50.6)
        print("smooth clock ok")
    }
}
