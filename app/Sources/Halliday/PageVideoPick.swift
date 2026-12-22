// Which of a page's videos "Watch in VR" takes: thumbnails' previews and small advertising clips
// play by themselves beside the video the page is about.

enum PageVideoPick {
    /// A short or very small video. What is not known yet (0) doesn't count against it.
    static func isClip(duration: Double, width: Int) -> Bool {
        (duration > 0 && duration < 90) || (width > 0 && width <= 360)
    }

    /// Higher wins: not a clip, then playing, then the larger on the page.
    static func rank(duration: Double, width: Int, playing: Bool, area: Int) -> (Int, Int, Int) {
        (isClip(duration: duration, width: width) ? 0 : 1, playing ? 1 : 0, area)
    }
}
