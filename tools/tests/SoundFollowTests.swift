@main struct SoundFollowTests {
    static func main() {
        precondition(!SoundFollow.correct(sound: 10, video: 10.05, soundRate: 1, videoRate: 1), "close enough")
        precondition(SoundFollow.correct(sound: 10, video: 10.2, soundRate: 1, videoRate: 1), "a seek")
        precondition(SoundFollow.correct(sound: 10, video: 10, soundRate: 1, videoRate: 0), "pause")
        precondition(SoundFollow.correct(sound: 10, video: 10, soundRate: 0, videoRate: 1), "play")
        print("stream audio: ok")
    }
}
