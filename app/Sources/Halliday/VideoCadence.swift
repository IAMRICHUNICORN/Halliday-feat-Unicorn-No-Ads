// How evenly a video's pictures reach the view: for each new picture, how many rendered frames
// the one before it stayed. 60 pictures a second on 120 Hz should each stay 2; a mix of 1, 2
// and 3 is seen as judder, though no picture is dropped. A log line, nothing else.

struct VideoCadence {
    /// Frames held: 1, 2, 3, and 4 or more.
    private(set) var held = [0, 0, 0, 0]
    private var current = 0
    private var total = 0

    /// Once a rendered frame. Every `every` frames returns the line to log and starts over.
    mutating func frame(newPicture: Bool, every: Int = 600) -> String? {
        if newPicture {
            if current > 0 { held[min(current, held.count) - 1] += 1 }
            current = 1
        } else if current > 0 {
            current += 1
        }
        guard current > 0 else { return nil }
        total += 1
        guard total >= every else { return nil }
        let line = "pictures held for 1/2/3/4+ frames: \(held[0])/\(held[1])/\(held[2])/\(held[3])"
        held = [0, 0, 0, 0]
        total = 0
        return line
    }
}
