// While a video or a photo has the whole view (theater mode) the windows are not drawn, so
// nothing of them is captured: a capture kept running behind a web video cost frames, and any
// capture puts macOS's recording indicator on the headset, which delays the picture.

enum TheaterCapture {
    /// An immersive page is the exception: its frames are read from the capture.
    static func paused(windowsHidden: Bool, immersivePage: Bool) -> Bool {
        windowsHidden && !immersivePage
    }
}
