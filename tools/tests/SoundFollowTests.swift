@main struct SoundFollowTests {
    static func main() {
        precondition(!SoundFollow.correct(sound: 10, video: 10.05, soundRate: 1, videoRate: 1), "close enough")
        precondition(SoundFollow.correct(sound: 10, video: 10.2, soundRate: 1, videoRate: 1), "a seek")
        precondition(SoundFollow.correct(sound: 10, video: 10, soundRate: 1, videoRate: 0), "pause")
        precondition(SoundFollow.correct(sound: 10, video: 10, soundRate: 0, videoRate: 1), "play")
        precondition(Loudness.gain(1) == 1 && Loudness.gain(0) == 0)
        precondition(abs(Loudness.gain(0.2) - 0.0035777) < 1e-5, "quiet at the start volume")
        precondition(abs(Loudness.gain(0.5) - 0.088388) < 1e-5)
        // One MP4 on the web was fetched twice and had no "1 download" to choose.
        precondition(OneDownload.decodes(asked: true, web: true, duration: 60), "a web file or stream")
        precondition(!OneDownload.decodes(asked: true, web: false, duration: 60), "a local file")
        precondition(!OneDownload.decodes(asked: true, web: true, duration: 0), "no length, no clock")
        precondition(!OneDownload.decodes(asked: false, web: true, duration: 60), "off unless chosen")
        precondition(OneDownload.listed(web: true, ownDecoder: true, stream: false, qualities: 0, height: 1440) == 0, "one file")
        precondition(OneDownload.listed(web: true, ownDecoder: true, stream: true, qualities: 4, height: 1440) == 1440, "a stream")
        precondition(OneDownload.listed(web: true, ownDecoder: true, stream: true, qualities: 1, height: 1440) == 0)
        precondition(OneDownload.listed(web: false, ownDecoder: true, stream: false, qualities: 0, height: 1440) == nil)
        precondition(OneDownload.listed(web: true, ownDecoder: false, stream: false, qualities: 0, height: 1440) == nil)
        print("stream audio: ok")
    }
}
