// Which of macOS's question windows are out of sight, and where they belong: the middle of the
// Mac's own screen. A question on the headset's display, or on one of Halliday's virtual ones,
// can be neither seen nor answered. Pure (no AppKit), so `tools/test-prompt-placement.sh` runs it.
// Frames are in the window list's coordinates (origin at the primary screen's top left, y down).

import Foundation

enum PromptPlacement {
    /// The processes that put up macOS's questions, by name and by bundle identifier.
    static let owners: Set<String> = [
        "UserNotificationCenter", "com.apple.UserNotificationCenter",
        "universalAccessAuthWarn", "com.apple.accessibility.universalAccessAuthWarn",
        "CoreServicesUIAgent", "com.apple.coreservices.uiagent",
        "SecurityAgent", "com.apple.SecurityAgent",
    ]

    /// Whether to go through the window list now. Not while a playing video is all there is to
    /// see: the look, once a second, cost the headset refreshes and the video stuttered.
    static func watches(videoPlaying: Bool, interfaceShown: Bool) -> Bool { !videoPlaying || interfaceShown }

    static func isPrompt(owner: String, bundle: String?, frame: CGRect) -> Bool {
        (owners.contains(owner) || bundle.map(owners.contains) == true) && frame.width >= 200 && frame.height >= 80
    }

    /// Where a window belongs, or nil when it is already on the Mac's screen.
    static func target(for frame: CGRect, mac: CGRect) -> CGRect? {
        guard !mac.contains(CGPoint(x: frame.midX, y: frame.midY)) else { return nil }
        return CGRect(x: mac.midX - frame.width / 2, y: mac.midY - frame.height / 2, width: frame.width, height: frame.height)
    }
}
