// The one curve from Halliday's volume slider to a player's gain: videos, web pages, Quest apps
// and game audio. A player's volume is a plain factor on the samples and the headset plays at
// full, so the slider's lower half stayed loud: squared, 10 % is -40 dB, not -20.
enum Loudness {
    static func gain(_ volume: Float) -> Float {
        let v = max(0, min(1, volume))
        return v * v
    }
}
