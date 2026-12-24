// When the sound of "One download" is set again by the video's clock. Pure, so
// `tools/test-stream-audio.sh` runs it.
enum SoundFollow {
    /// Seconds the sound may be off the picture's clock before it is moved.
    static let slack = 0.08

    static func correct(sound: Double, video: Double, soundRate: Float, videoRate: Float) -> Bool {
        soundRate != videoRate || abs(sound - video) > slack
    }
}

// Where "1 download" applies: a web video, a stream or one file. Either would be fetched twice,
// once for the picture and once for the sound.
enum OneDownload {
    static func decodes(asked: Bool, web: Bool, duration: Double) -> Bool {
        // Without a length there is no clock to run.
        asked && web && duration > 0
    }

    /// What the video bar's Sound list shows as chosen; nil: no list. 0: only "1 download".
    static func listed(web: Bool, ownDecoder: Bool, stream: Bool, qualities: Int, height: Int) -> Int? {
        guard web, ownDecoder else { return nil }
        return stream && qualities > 1 ? height : 0
    }
}
