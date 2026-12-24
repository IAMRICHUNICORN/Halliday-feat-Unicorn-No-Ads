// The bar under every panel in VR (ROADMAP W11.C): buttons that stand in for a Mac window's own
// title-bar buttons (which are small, and whose full-screen button would take the window where
// Halliday can't follow), and a handle to grab and drag the panel around. Night Glass; used with
// Halliday's own pointer.
//
//   ✕  close the window for real (as its red button would)
//   ↩  send it back to the Mac's desktop, still open (Mac windows only)
//   ━  the handle: hold to drag, scroll for distance, two clicks to return to the arc
//
// Resizing is at the window's corners (ResizeHandle).

import AppKit

@MainActor
final class PanelBar: VRPanel {
    /// The handle is being held (the panel follows the saber).
    var grabbed = false {
        didSet { if grabbed != oldValue { setNeedsDisplay() } }
    }
    /// A Mac window can be sent back to the desktop; Halliday's own panels only close.
    private let canSendBack: Bool

    // Layout (dmm): buttons, then the handle with a generous hit area; room below for a tooltip.
    private static let button: CGFloat = 40
    private static let gap: CGFloat = 6
    private static let handleHit = CGSize(width: 180, height: 40)
    private static let handle = CGSize(width: 140, height: 10)
    private static let margin: CGFloat = 8
    private static let tooltipRoom: CGFloat = 44
    private var buttonsWidth: CGFloat { canSendBack ? 2 * Self.button + Self.gap : Self.button }
    /// A browser window's bar has the browser's volume at the right.
    private static let volumeWidth: CGFloat = 300
    private let hasVolume: Bool
    private var side: CGFloat { hasVolume ? Self.volumeWidth : buttonsWidth }
    private var volumeTrack = CGRect.zero
    /// The large button left of the handle: whether the page is full screen; nil: no button.
    var pageFullscreen: Bool? {
        didSet { if pageFullscreen != oldValue, hasVolume { setNeedsDisplay() } }
    }
    /// Under a full-screen page, "Download": nil when there is nothing to save, else whether a
    /// stream is being saved now.
    var download: Bool? {
        didSet { if download != oldValue, hasVolume { setNeedsDisplay() } }
    }
    /// A browser window's bar: whether the background is black.
    var black = false {
        didSet { if black != oldValue, hasVolume { setNeedsDisplay() } }
    }
    var volume: Float = 0 {
        didSet { if volume != oldValue, hasVolume { setNeedsDisplay() } }
    }

    init(renderer: Renderer, canSendBack: Bool, hasVolume: Bool = false) {
        self.canSendBack = canSendBack
        self.hasVolume = hasVolume
        let buttons = hasVolume ? Self.volumeWidth : canSendBack ? 2 * Self.button + Self.gap : Self.button
        // Balanced on both sides of the handle, so the handle is centered under the window.
        let width = 2 * (buttons + 10) + Self.handleHit.width
        let size = CGSize(width: width + 2 * Self.margin, height: Self.button + 2 * Self.margin + Self.tooltipRoom)
        super.init(renderer: renderer, size: size, surface: CGRect(x: Self.margin, y: Self.margin, width: width, height: Self.button))
        onDrag = { [weak self] id, point in if id == "volume" { self?.slideVolume(to: point) } }
        setNeedsDisplay()
    }

    /// The pointer on the volume's slider: pressed or dragged.
    func slideVolume(to point: CGPoint? = nil) {
        guard volumeTrack.width > 0, let p = point ?? lastPoint else { return }
        let t = Float(max(0, min(1, (p.x - volumeTrack.minX) / volumeTrack.width)))
        Settings.shared.browserVolume = (t * 50).rounded() / 50
        volume = Settings.shared.browserVolume
    }

    override func draw(in ctx: CGContext) {
        let y = Self.margin
        var x = Self.margin
        var tooltip: (String, CGFloat)?
        var items = [("close", "xmark", "Close window")]
        if canSendBack { items.append(("back", "arrow.uturn.backward", "Send back to the Mac")) }
        // A page's full screen has two things under it: the way back and the volume.
        let alone = hasVolume && pageFullscreen == true
        for (id, symbol, label) in items where !alone {
            let rect = CGRect(x: x, y: y, width: Self.button, height: Self.button)
            NightGlass.fill(ctx, rect.insetBy(dx: 2, dy: 2), radius: Self.button / 2, color: NightGlass.solidGlass)
            iconButton(ctx, id, symbol, rect, symbolSize: 13, quiet: true)
            if hovered == id, pressed == nil { tooltip = (label, rect.midX) }
            x += Self.button + Self.gap
        }

        // Handle: a pill; brighter under the saber, accent while held.
        let hit = CGRect(x: Self.margin + side + 10, y: y, width: Self.handleHit.width, height: Self.handleHit.height)
        if !alone {
            control("grab", hit)
            let active = grabbed || pressed == "grab"
            let grow: CGFloat = active || hovered == "grab" ? 2 : 0
            let pill = CGRect(x: hit.midX - Self.handle.width / 2 - grow * 2, y: hit.midY - Self.handle.height / 2 - grow / 2,
                              width: Self.handle.width + grow * 4, height: Self.handle.height + grow)
            NightGlass.fill(ctx, pill, radius: pill.height / 2,
                            color: active ? NightGlass.accent : NSColor(white: 1, alpha: hovered == "grab" ? 0.85 : 0.55))
        }

        // Large, to be hit easily: everything left of the handle that the close button leaves.
        if hasVolume, let full = pageFullscreen {
            let start = alone ? Self.margin : Self.margin + buttonsWidth + 10
            var end = (alone ? hit.maxX : Self.margin + side) - Self.button - Self.gap
            // Full screen hides the browser's own bar: its "Download" is here meanwhile.
            if alone, let saving = download {
                let rect = CGRect(x: end - Self.button, y: y, width: Self.button, height: Self.button)
                NightGlass.fill(ctx, rect.insetBy(dx: 2, dy: 2), radius: Self.button / 2, color: saving ? NightGlass.accent : NightGlass.solidGlass)
                iconButton(ctx, "download", saving ? "xmark" : "arrow.down", rect, symbolSize: 13, quiet: true)
                if hovered == "download", pressed == nil { tooltip = (saving ? "Cancel the download" : "Download the video", rect.midX) }
                end -= Self.button + Self.gap
            }
            button(ctx, "full", full ? "Exit full screen" : "Full screen",
                   CGRect(x: start, y: y, width: end - start, height: Self.button),
                   symbol: full ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
        }
        if hasVolume {
            // Black background: lit while on.
            let rect = CGRect(x: (alone ? hit.maxX : Self.margin + side) - Self.button, y: y, width: Self.button, height: Self.button)
            NightGlass.fill(ctx, rect.insetBy(dx: 2, dy: 2), radius: Self.button / 2, color: black ? NightGlass.accent : NightGlass.solidGlass)
            iconButton(ctx, "black", black ? "moon.fill" : "moon", rect, symbolSize: 13, quiet: true)
            if hovered == "black", pressed == nil { tooltip = (black ? "Show the background" : "Black background", rect.midX) }
        }

        if hasVolume {
            let left = hit.maxX + 10
            let back = CGRect(x: left, y: y + 2, width: Self.volumeWidth, height: Self.button - 4)
            NightGlass.fill(ctx, back, radius: back.height / 2, color: NightGlass.solidGlass)
            let percent = volume < 0.01 ? "Off" : "\(Int((volume * 100).rounded()))%"
            NightGlass.drawText("Web", at: CGPoint(x: left + 14, y: y + Self.button / 2 - NightGlass.textSize("Web", style: .label).height / 2),
                                style: .label, color: NightGlass.secondary)
            volumeTrack = slider(ctx, "volume", row: CGRect(x: left + 46, y: y, width: Self.volumeWidth - 108, height: Self.button),
                                 fraction: CGFloat(volume))
            let text = NightGlass.textSize(percent, style: .label, tabular: true)
            NightGlass.drawText(percent, at: CGPoint(x: left + Self.volumeWidth - 14 - text.width, y: y + Self.button / 2 - text.height / 2),
                                style: .label, color: NightGlass.secondary)
        }

        if let (label, centerX) = tooltip {
            let half = NightGlass.textSize(label, style: .label, weight: .semibold).width / 2 + 14
            NightGlass.drawChip(ctx, label, centerX: min(size.width - half - 2, max(half + 2, centerX)), bottom: y + Self.button + 6 + 32)
        }
    }
}
