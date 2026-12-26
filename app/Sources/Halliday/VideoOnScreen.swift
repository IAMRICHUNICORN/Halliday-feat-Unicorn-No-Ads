// How evenly a video's pictures reach the display: each picture's time on screen counted in
// refreshes, from the times the display says a frame was shown. `VideoCadence` counts the frames
// Halliday drew, which misses a frame drawn and never shown; this is what the eyes got. It only
// measures: nothing is changed by it.

struct VideoOnScreen {
    /// Pictures a log line stands for.
    static let window = 600
    /// Longer than this on one picture, or with nothing shown: a pause or a seek, not judder.
    static let gap = 0.5

    private var picture: UInt64 = 0
    private var since = 0.0, last = 0.0
    private var smooth = false
    private var held: [Int: Int] = [:]
    private var pictures = 0, refreshes = 0, never = 0

    /// A frame holding the video's picture number `new` was shown at `time`, on a display that
    /// refreshes every `period`. A line for the log every `window` pictures.
    mutating func shown(picture new: UInt64, at time: Double, period: Double, smooth now: Bool) -> String? {
        guard new != 0, period > 0, time >= last else { return nil }
        let silent = time - last
        last = time
        if now != smooth {
            smooth = now
            forget()
            picture = 0
        }
        if picture == 0 || new < picture || silent > Self.gap {
            picture = new
            since = time
            return nil
        }
        guard new != picture else { return nil }
        let hold = time - since, skipped = Int(clamping: new - picture - 1)
        picture = new
        since = time
        guard hold <= Self.gap else { return nil }
        let count = max(1, Int((hold / period).rounded()))
        held[count, default: 0] += 1
        pictures += 1
        refreshes += count
        never += skipped
        guard pictures >= Self.window else { return nil }
        defer { forget() }
        return line()
    }

    private mutating func forget() {
        held = [:]
        pictures = 0
        refreshes = 0
        never = 0
    }

    /// The counts a steady video would have at this rate: one when the pictures divide into the
    /// refreshes, else the two beside the mean (24 pictures at 90 Hz: 3 and 4).
    static func steady(mean: Double) -> ClosedRange<Int> {
        let near = mean.rounded()
        return abs(mean - near) < 0.1 ? Int(near)...Int(near) : Int(mean.rounded(.down))...Int(mean.rounded(.up))
    }

    static func twoPlaces(_ value: Double) -> String {
        let hundredths = Int((value * 100).rounded())
        return "\(hundredths / 100).\(hundredths % 100 < 10 ? "0" : "")\(hundredths % 100)"
    }

    private func line() -> String {
        let mean = Double(refreshes) / Double(pictures)
        let steady = Self.steady(mean: mean)
        let uneven = held.filter { !steady.contains($0.key) }.reduce(0) { $0 + $1.value }
        let counts = held.sorted { $0.key < $1.key }.map { "\($0.key)x\($0.value)" }.joined(separator: " ")
        return "[video] on screen (smooth \(smooth ? "on" : "off")): \(pictures) pictures, \(Self.twoPlaces(mean)) refreshes each; "
            + "refreshes x pictures: \(counts); uneven \(uneven), never shown \(never)"
    }
}
