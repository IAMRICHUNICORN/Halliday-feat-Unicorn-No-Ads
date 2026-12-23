@main
struct TheaterCaptureTests {
    static func main() {
        precondition(!TheaterCapture.paused(windowsHidden: false, immersivePage: false))
        precondition(TheaterCapture.paused(windowsHidden: true, immersivePage: false))
        precondition(!TheaterCapture.paused(windowsHidden: true, immersivePage: true))

        var even = VideoCadence()
        var line: String?
        for i in 0..<12 { line = even.frame(newPicture: i % 2 == 0, every: 12) ?? line }
        precondition(line == "pictures held for 1/2/3/4+ frames: 0/5/0/0")

        var uneven = VideoCadence()
        line = nil
        // Held 1, 3, then 5.
        for new in [true, true, false, false, true, false, false, false, false, true] {
            line = uneven.frame(newPicture: new, every: 10) ?? line
        }
        precondition(line == "pictures held for 1/2/3/4+ frames: 1/0/1/1")
        print("theater capture and video cadence ok")
    }
}
