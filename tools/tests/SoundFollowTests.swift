@main struct SoundFollowTests {
    static func main() {
        precondition(!SoundFollow.correct(sound: 10, video: 10.05, soundRate: 1, videoRate: 1), "close enough")
        precondition(SoundFollow.correct(sound: 10, video: 10.2, soundRate: 1, videoRate: 1), "a seek")
        precondition(SoundFollow.correct(sound: 10, video: 10, soundRate: 1, videoRate: 0), "pause")
        precondition(SoundFollow.correct(sound: 10, video: 10, soundRate: 0, videoRate: 1), "play")
        precondition(Loudness.gain(1) == 1 && Loudness.gain(0) == 0)
        precondition(abs(Loudness.gain(0.1) - 0.01) < 1e-6, "quiet at the low end")
        print("stream audio: ok")
    }
}
