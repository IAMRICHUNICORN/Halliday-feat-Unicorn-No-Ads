@main struct StreamSoundTests {
    static func main() {
        let best = StreamSound.limits(best: true), least = StreamSound.limits(best: false)
        precondition(best.peakBitRate == 0 && best.height == 720, "best sound must not stay on the lowest quality")
        precondition(least.peakBitRate == 1 && least.height == 240)
        print("stream sound: ok")
    }
}
