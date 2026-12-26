// The line shown in the headset at a start (LaunchSplashPolicy): white text on black, no glass,
// nothing to press.

import AppKit

@MainActor
final class LaunchSplashPanel: VRPanel {
    static let distance: Float = 1.6
    static let below: Float = 0

    init(renderer: Renderer) {
        super.init(renderer: renderer, size: CGSize(width: 900, height: 120), surface: .zero)
    }

    override func draw(in ctx: CGContext) {
        let text = LaunchSplashPolicy.text
        let s = NightGlass.textSize(text, style: .display, weight: .semibold)
        let scale = min(1.8, (size.width - 40) / max(s.width, 1))
        ctx.saveGState()
        ctx.translateBy(x: size.width / 2, y: size.height / 2)
        ctx.scaleBy(x: scale, y: scale)
        NightGlass.drawText(text, at: CGPoint(x: -s.width / 2, y: -s.height / 2), style: .display, weight: .semibold)
        ctx.restoreGState()
    }
}
