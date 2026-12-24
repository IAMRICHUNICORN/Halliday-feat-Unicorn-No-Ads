// The curve from Halliday's volume slider to a player's gain: videos, Quest apps and game audio
// (the browser has a plain slider of its own). A player's volume is a plain factor on the samples
// and the headset plays at full, so the slider's lower half stayed loud in headphones: to the
// power of 3.5, 20 % is -49 dB and 50 % -21 dB; 100 % stays the file as it is.
enum Loudness {
    static func gain(_ volume: Float) -> Float {
        let v = max(0, min(1, volume))
        return v * v * v * v.squareRoot()
    }
}
