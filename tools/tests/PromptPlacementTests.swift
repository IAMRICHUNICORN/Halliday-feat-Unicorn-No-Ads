// A question from macOS on the headset's display could be neither seen nor answered until the
// headset was switched off (found 2026-12-25).

import Foundation

@main struct PromptPlacementTests {
    static func main() {
        let mac = CGRect(x: 0, y: 0, width: 1512, height: 982)
        let headset = CGRect(x: 1512, y: 0, width: 4000, height: 2040)
        let dialog = CGRect(x: headset.midX - 130, y: 400, width: 260, height: 300)

        // No look through the windows while a video plays with nothing over it (it stuttered).
        precondition(!PromptPlacement.watches(videoPlaying: true, interfaceShown: false))
        precondition(PromptPlacement.watches(videoPlaying: true, interfaceShown: true))
        precondition(PromptPlacement.watches(videoPlaying: false, interfaceShown: false))

        precondition(PromptPlacement.isPrompt(owner: "UserNotificationCenter", bundle: nil, frame: dialog))
        precondition(PromptPlacement.isPrompt(owner: "?", bundle: "com.apple.accessibility.universalAccessAuthWarn", frame: dialog))
        precondition(!PromptPlacement.isPrompt(owner: "Safari", bundle: "com.apple.Safari", frame: dialog))
        precondition(!PromptPlacement.isPrompt(owner: "UserNotificationCenter", bundle: nil, frame: CGRect(x: 0, y: 0, width: 20, height: 20)))

        let to = PromptPlacement.target(for: dialog, mac: mac)!
        precondition(mac.contains(to) && to.size == dialog.size)
        precondition(PromptPlacement.target(for: to, mac: mac) == nil)
    }
}
