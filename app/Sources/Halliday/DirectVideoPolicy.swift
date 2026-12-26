// "Direct" (the view drawer): a video around the viewer is sampled straight in the lens pass, one
// enlargement instead of two (into the eye picture, then from it through the lens).
// Only the video is drawn that way, so it is used only while nothing else is to be seen.

struct DirectVideoPolicy: Equatable {
    /// The switch is on and a video (or a photo) is all around the viewer.
    var wanted = false
    /// A video made for passthrough, keyed by its backdrop or mask.
    var keyed = false
    /// A panel, a window, the controls or subtitles.
    var panels = false
    /// The beam, the hilt or the pointer's ring.
    var pointer = false
    /// The video dimmed and flattened under Halliday's interface.
    var underInterface = false
    var recentering = false
    var game = false
    var passthrough = false

    /// Why this frame is drawn the ordinary way; nil: directly.
    var blocker: String? {
        if !wanted { return "off" }
        if keyed { return "passthrough video" }
        if game { return "game" }
        if passthrough { return "passthrough" }
        if underInterface { return "interface over the video" }
        if panels { return "panels" }
        if pointer { return "pointer" }
        if recentering { return "recentering" }
        return nil
    }
}
