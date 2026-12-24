// When the sound of "One download" is set again by the video's clock. Pure, so
// `tools/test-stream-audio.sh` runs it.
enum SoundFollow {
    /// Seconds the sound may be off the picture's clock before it is moved.
    static let slack = 0.08

    /// The renderer's gain for Halliday's volume. Its own volume is a plain factor on the
    /// samples, and the slider's lower half stayed loud: squared, 10 % is -40 dB, not -20.
    static func gain(volume: Float) -> Float {
        let v = max(0, min(1, volume))
        return v * v
    }

    static func correct(sound: Double, video: Double, soundRate: Float, videoRate: Float) -> Bool {
        soundRate != videoRate || abs(sound - video) > slack
    }
}
