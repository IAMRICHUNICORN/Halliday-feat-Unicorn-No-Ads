// The video player's controls in VR (ROADMAP W11 B.11, W6 6.9), in two levels. The bar, a
// floating Night Glass panel in front of the viewer below the picture, holds what is used every
// minute: the video's name, the seek bar with times, back 10 s, play/pause, forward 10 s, the
// volume (Halliday's master volume), and at the right the view drawer's switch, hide and close.
// The view drawer (`VideoViewPanel`), a second small panel that opens above the bar, holds what is
// set once for a video: zoom, the backdrop of a video made for passthrough, projection and stereo
// layout (for files whose format was guessed wrong), subtitles, audio track, recenter.

import AVFoundation
import AppKit

@MainActor
final class VideoControls: VRPanel {
    private weak var video: VideoPlayer?
    var onRecenter: (() -> Void)?
    /// Called with a line saying what a click chose (which subtitles, which audio track).
    var onInfo: ((String) -> Void)?
    /// Projection and stereo changes need the head pose: the owner does them.
    var onCycle: ((String) -> Void)?
    /// The video's backdrop for passthrough changed: the owner switches the cameras with it.
    var onBackdrop: (() -> Void)?
    /// The bar's hide button: the owner puts the bar and the dock away.
    var onHide: (() -> Void)?
    /// The view drawer is open (the owner shows `VideoViewPanel` above the bar).
    private(set) var viewOpen = false
    /// Plays the next video of the folder (the owner opens it).
    var onNext: (() -> Void)?
    /// The video came from a page that can still be asked for its address.
    var canDownload: (() -> Bool)?
    var onDownload: (() -> Void)?

    // The picture at the place on the seek bar under the pointer (or held), for `ScrubPreview`.
    private(set) var preview: (time: Double, image: CGImage)?
    private var previewer: AVAssetImageGenerator?
    private var previewerURL: URL?
    private var previewBusy = false
    private var previewWanted: Double?

    /// Call each frame: follows the pointer along the seek bar and asks for the picture there.
    func updatePreview() {
        guard let video, let url = video.url, url.isFileURL, video.duration > 0, hovered == "seek" || pressed == "seek",
              let p = lastPoint, let track = tracks["seek"] else {
            preview = nil
            previewWanted = nil
            return
        }
        let time = Double(max(0, min(1, (p.x - track.minX) / track.width))) * video.duration
        if let preview, abs(preview.time - time) < max(1, video.duration / 300) { return }
        previewWanted = time
        if previewerURL != url {
            let generator = AVAssetImageGenerator(asset: RelabeledVideo.asset(for: url))
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 900, height: 520)
            // The nearest picture the file can give quickly, not the exact frame.
            generator.requestedTimeToleranceBefore = CMTime(seconds: 4, preferredTimescale: 600)
            generator.requestedTimeToleranceAfter = CMTime(seconds: 4, preferredTimescale: 600)
            (previewer, previewerURL) = (generator, url)
        }
        guard !previewBusy, let previewer else { return }
        previewBusy = true
        previewWanted = nil
        let stereo = video.format.stereo, projection = video.format.projection
        // (Only this one request uses the generator at a time: `previewBusy`.)
        nonisolated(unsafe) let generator = previewer
        Task { [weak self] in
            var image = try? await generator.image(at: CMTime(seconds: time, preferredTimescale: 600)).image
            if let whole = image {
                // One eye's picture, and of a picture all around the middle of it.
                var part = CGRect(x: 0, y: 0, width: whole.width, height: whole.height)
                if stereo == 1 { part.size.width /= 2 } else if stereo == 2 { part.size.height /= 2 }
                if projection == 0 { part = part.insetBy(dx: part.width * 0.3, dy: part.height * 0.2) }
                if projection == 1 || projection == 2 { part = part.insetBy(dx: part.width * 0.14, dy: part.height * 0.14) }
                image = whole.cropping(to: part.integral) ?? whole
            }
            guard let self else { return }
            self.previewBusy = false
            if let image, self.hovered == "seek" || self.pressed == "seek" { self.preview = (time, image) }
        }
    }

    /// What the bar shows; it redraws only when this changes.
    private struct Model: Equatable {
        var title = ""
        var time = 0, duration = 0
        var playing = false
        var volume: Float = 1
        var viewOpen = false
        /// The view is not as the file gave it (zoomed, keyed): the drawer's switch says so.
        var viewChanged = false
        var hasNext = false
        var canDownload = false, downloading = false
    }

    private var model = Model() {
        didSet { if model != oldValue { setNeedsDisplay() } }
    }
    /// While the seek bar is held: the position it shows (seeking happens as it moves).
    private var scrub: Double?
    private var tracks: [String: CGRect] = [:]

    /// Where the bar sits: closer than the screen, between the picture and the dock.
    static let distance: Float = 1.1
    static let below: Float = 20

    private static let margin: CGFloat = 24
    static let width: CGFloat = 1060
    private static let height: CGFloat = 92
    private var glassRect: CGRect { CGRect(x: Self.margin, y: Self.margin, width: Self.width, height: Self.height) }

    init(renderer: Renderer, video: VideoPlayer) {
        self.video = video
        let size = CGSize(width: Self.width + 2 * Self.margin, height: Self.height + 2 * Self.margin)
        super.init(renderer: renderer, size: size,
                   surface: CGRect(x: Self.margin, y: Self.margin, width: Self.width, height: Self.height))
        onActivate = { [weak self] id in self?.choose(id) }
        onPress = { [weak self] id in if let p = self?.lastPoint { self?.slide(id, to: p) } }
        onDrag = { [weak self] id, p in self?.slide(id, to: p) }
        refresh()
    }

    /// Re-reads the player's state (call a few times per second).
    func refresh() {
        guard let video else { return }
        if pressed != "seek" { scrub = nil }
        // Anything in the View drawer set otherwise than as filmed.
        var changed = abs(video.zoom - 1) > 0.01 || video.depth != 0 || video.backdrop != .off
        if !video.align.isZero { changed = true }
        if video.format.projection == 2, !video.lens.isAsFiled { changed = true }
        model = Model(title: video.title, time: Int(scrub ?? video.time),
                      duration: Int(video.duration), playing: video.isPlaying, volume: Settings.shared.volume, viewOpen: viewOpen,
                      viewChanged: changed, hasNext: hasNext,
                      canDownload: StreamDownload.shared.running || (Settings.shared.videoDownloadButton && canDownload?() == true),
                      downloading: StreamDownload.shared.running)
    }

    /// Whether the folder has a video after this one (looked up once per video).
    private var hasNext: Bool {
        guard let url = video?.url, url.isFileURL else { return false }
        if nextKnownFor != url {
            nextKnownFor = url
            nextExists = VideoPlayer.next(after: url) != nil
        }
        return nextExists
    }
    private var nextKnownFor: URL?
    private var nextExists = false

    /// Does what control `id` does (the bar's own controls and the view drawer's).
    func choose(_ id: String) {
        guard let video else { return }
        switch id {
        case "back": video.seek(by: -10)
        case "play": video.togglePlay()
        case "forward": video.seek(by: 10)
        case "next": onNext?()
        case "download": onDownload?()
        case "view": viewOpen.toggle()
        case "zoomOut": video.zoom(by: -0.1)
        case "zoomIn": video.zoom(by: 0.1)
        case "depthLess": video.deepen(by: -1)
        case "depthMore": video.deepen(by: 1)
        case "heightLess": video.realign(vertical: -1)
        case "heightMore": video.realign(vertical: 1)
        case "tiltLess": video.realign(roll: -1)
        case "tiltMore": video.realign(roll: 1)
        case "alignReset": video.resetAlign()
        case let id where id.hasPrefix("lensAngle:"):
            guard let angle = Float(id.dropFirst(10)) else { break }
            var lens = video.lens
            lens.angle = angle
            video.setLens(lens)
        case let id where id.hasPrefix("lensCurve:"):
            guard let raw = Int32(id.dropFirst(10)), let curve = VideoLens.Curve(rawValue: raw) else { break }
            var lens = video.lens
            lens.curve = curve
            video.setLens(lens)
        case "backdrop":
            video.cycleBackdrop()
            onInfo?(video.backdrop == .off ? "Passthrough video: off"
                : video.backdrop == .auto ? "Passthrough video: automatic · finds the backdrop's colour by itself"
                : video.backdrop.isMask ? "Passthrough video: \(video.backdrop.name.lowercased())"
                : "Passthrough video: \(video.backdrop.name.lowercased()) shows the room")
            onBackdrop?()
        case "projection": onCycle?("projection")
        case "stereo": onCycle?("stereo")
        case let id where id.hasPrefix("quality:"):
            guard let next = Int(id.dropFirst(8)), next != video.quality else { break }
            video.setQuality(next)
            onInfo?("Loading \(next)p")
        case "recenter": onRecenter?()
        case let id where id.hasPrefix("eyes:"):
            guard let mode = SideComfort.Mode(rawValue: String(id.dropFirst(5))) else { break }
            video.sideComfortMode = mode
            onInfo?(mode == .blink ? "Eyes: a blink changes · three quick blinks aside hold 2D" : "Eyes: \(mode.label)")
        case "sound:direct":
            Settings.shared.streamDirectSound.toggle()
            onInfo?("One download \(Settings.shared.streamDirectSound ? "on" : "off"): open the video again")
        case let id where id.hasPrefix("sound:"):
            guard let height = Int(id.dropFirst(6)), height != Settings.shared.streamSoundHeight else { break }
            let was = Settings.shared.streamDirectSound
            Settings.shared.streamDirectSound = false
            video.setSoundQuality(height)
            onInfo?(was ? "Sound of \(height)p: open the video again" : "Sound of \(height)p")
        case "direct":
            video.toggleDirect()
            onInfo?("Direct: \(Settings.shared.directVideo ? "on" : "off")")
        case "sharp":
            video.toggleSharp()
            onInfo?("Sharp: \(Settings.shared.sharpVideo ? "on" : "off")")
        case "smooth":
            Settings.shared.smoothVideo.toggle()
            onInfo?("Smooth: \(Settings.shared.smoothVideo ? "on" : "off")")
        case "subtitles":
            video.cycleSubtitles()
            onInfo?("Subtitles: \(video.subtitleName)")
        case "audio":
            video.cycleAudio()
            onInfo?("Audio: \(video.audioTrackName)")
        case "hide": onHide?()
        case "close": video.close()
        default: break
        }
        refresh()
    }

    private func slide(_ id: String, to p: CGPoint) {
        guard let video, let track = tracks[id] else { return }
        let t = Double(max(0, min(1, (p.x - track.minX) / track.width)))
        if id == "seek", video.duration > 0 {
            scrub = t * video.duration
            video.seek(to: t * video.duration)
        } else if id == "volume" {
            Settings.shared.volume = Float((t * 20).rounded() / 20)
        } else {
            return
        }
        refresh()
    }

    static func clock(_ seconds: Int) -> String {
        let h = seconds / 3600, m = seconds % 3600 / 60, s = seconds % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }

    override func drawBackground(in ctx: CGContext) {
        drawGlass(ctx, glassRect, radius: NightGlass.panelRadius)
    }

    override func draw(in ctx: CGContext) {
        // One floating capsule (board 20): the lit play button, the title and time over the
        // scrubber, then quiet glass for the rest.
        let g = glassRect
        let midY = g.midY
        var x = g.minX + 18
        iconButton(ctx, "play", model.playing ? "pause.fill" : "play.fill", CGRect(x: x, y: midY - 28, width: 56, height: 56), symbolSize: 21, lit: true)
        x += 56 + 16

        // The right side, from the edge inward: close, hide, View, the volume, next, ±10 s.
        var end = g.maxX - 14
        for (id, symbol) in [("close", "xmark"), ("hide", "chevron.down")] {
            iconButton(ctx, id, symbol, CGRect(x: end - 44, y: midY - 22, width: 44, height: 44), symbolSize: 14, quiet: true)
            end -= 46
        }
        end -= 6
        let viewWidth = NightGlass.textSize("View", style: .label).width + 58
        button(ctx, "view", "View", CGRect(x: end - viewWidth, y: midY - 20, width: viewWidth, height: 40), symbol: model.viewOpen ? "chevron.up" : "slider.horizontal.3",
               kind: model.viewOpen || model.viewChanged ? .main : .plain)
        end -= viewWidth + 14
        tracks["volume"] = slider(ctx, "volume", row: CGRect(x: end - 120, y: midY - 20, width: 120, height: 40), fraction: CGFloat(model.volume))
        NightGlass.drawSymbol(model.volume < 0.01 ? "speaker.slash.fill" : "speaker.wave.2.fill",
                              in: CGRect(x: end - 148, y: midY - 26, width: 28, height: 52), size: 14, color: NightGlass.secondary)
        end -= 156
        if model.hasNext {
            iconButton(ctx, "next", "forward.end.fill", CGRect(x: end - 46, y: midY - 23, width: 46, height: 46), symbolSize: 15)
            end -= 48
        }
        if model.canDownload {
            iconButton(ctx, "download", model.downloading ? "xmark.circle" : "arrow.down.circle",
                       CGRect(x: end - 46, y: midY - 23, width: 46, height: 46), symbolSize: 17,
                       tint: model.downloading ? NightGlass.accent : nil)
            end -= 48
        }
        for (id, symbol) in [("forward", "goforward.10"), ("back", "gobackward.10")] {
            iconButton(ctx, id, symbol, CGRect(x: end - 46, y: midY - 23, width: 46, height: 46), symbolSize: 17)
            end -= 48
        }
        end -= 10

        // The middle: the name and the times above, the scrubber below.
        let right = end
        let time = "\(Self.clock(model.time)) · \(model.duration > model.time ? "\(Self.clock(model.duration - model.time)) left" : Self.clock(model.duration))"
        let timeWidth = NightGlass.textSize(time, style: .caption, tabular: true).width
        NightGlass.drawText(model.title, at: CGPoint(x: x, y: g.minY + 16), style: .label, weight: .semibold, width: max(40, right - x - timeWidth - 14))
        NightGlass.drawText(time, at: CGPoint(x: right - timeWidth, y: g.minY + 18), style: .caption, color: NightGlass.secondary, tabular: true)
        let fraction = model.duration > 0 ? CGFloat(model.time) / CGFloat(model.duration) : 0
        tracks["seek"] = slider(ctx, "seek", row: CGRect(x: x - 12, y: g.minY + 38, width: right - x + 24, height: 40), fraction: fraction)
    }
}

/// The player's view drawer: what is set once for a video, in a small panel above the bar.
@MainActor
final class VideoViewPanel: VRPanel {
    private weak var video: VideoPlayer?
    /// A control was clicked: the bar does it (`VideoControls.choose`).
    var onChoose: ((String) -> Void)?

    private struct Model: Equatable {
        var zoom = 100
        /// A 3D video around the viewer: how far it is pushed (nil: nothing to push).
        var depth: Float?
        /// The same video's eye alignment (VideoAlign.swift).
        var align: VideoAlign?
        /// Its controls are out, in place of the drawer's others.
        var pickingAlign = false
        /// A fisheye video's lens (nil: not a fisheye), and the angle its file says.
        var lens: VideoLens?
        var filedAngle = 0
        var pickingLens = false
        var backdrop: VideoPlayer.Backdrop?
        var projection = "", stereo = ""
        var subtitles: String?, audio: String?
        /// The quality playing, when there are others.
        var quality: String?
        var qualities: [Int] = []
        /// "Smooth" on or off (nil: it wouldn't act on this video).
        var smooth: Bool?
        /// "Sharp" on or off (nil: a flat screen, where it doesn't act).
        var sharp: Bool?
        /// "Direct" on or off (nil: a flat screen, where it doesn't act).
        var direct: Bool?
        /// What the eyes do ("Side comfort"; nil: not a 3D video around the viewer).
        var comfort: SideComfort.Mode?
        /// The quality the sound is from (nil: not a stream with several).
        var sound: Int?
        /// The list of qualities is out, in place of the drawer's other controls.
        var picking = false
        /// The same list, for the sound.
        var pickingSound = false
        /// The same list, for the eyes.
        var pickingEyes = false
    }

    private var model = Model() {
        didSet { if model != oldValue { setNeedsDisplay() } }
    }

    /// Align's row is out: the video stays in 3D under it (`AppDelegate.aligningVideo`).
    var isAligning: Bool { model.pickingAlign }

    private static let margin: CGFloat = 24
    private static let height: CGFloat = 72
    private static let width: CGFloat = VideoControls.width + 196
    private var glassRect: CGRect { CGRect(x: Self.margin, y: Self.margin, width: Self.width, height: Self.height) }

    init(renderer: Renderer, video: VideoPlayer) {
        self.video = video
        let size = CGSize(width: Self.width + 2 * Self.margin, height: Self.height + 2 * Self.margin)
        super.init(renderer: renderer, size: size, surface: CGRect(x: Self.margin, y: Self.margin, width: Self.width, height: Self.height))
        onActivate = { [weak self] id in
            guard let self else { return }
            // The quality's button brings out the list; a choice from it, or its cross, puts it away.
            if id == "quality" || id == "qualityClose" {
                model.picking = id == "quality"
                return
            }
            if id.hasPrefix("quality:") { model.picking = false }
            if id == "align" || id == "alignClose" {
                model.pickingAlign = id == "align"
                return
            }
            if id == "lens" || id == "lensClose" {
                model.pickingLens = id == "lens"
                return
            }
            if id == "sound" || id == "soundClose" {
                model.pickingSound = id == "sound"
                return
            }
            if id.hasPrefix("sound:") { model.pickingSound = false }
            if id == "comfort" || id == "eyesClose" {
                model.pickingEyes = id == "comfort"
                return
            }
            if id.hasPrefix("eyes:") { model.pickingEyes = false }
            onChoose?(id)
            refresh()
        }
        refresh()
    }

    func refresh() {
        guard let video else { return }
        model = Model(zoom: Int((video.zoom * 100).rounded()),
                      depth: video.format.stereo != 0 && video.format.projection != 3 ? video.depth : nil,
                      align: video.format.stereo != 0 && video.format.projection != 3 ? video.align : nil,
                      pickingAlign: model.pickingAlign && video.format.stereo != 0 && video.format.projection != 3,
                      lens: video.format.projection == 2 ? video.lens : nil,
                      filedAngle: Int(video.format.fisheye_fov_deg),
                      pickingLens: model.pickingLens && video.format.projection == 2,
                      backdrop: video.format.projection == 3 ? nil : video.backdrop,
                      projection: VideoPlayer.projectionName(video.format.projection),
                      stereo: ["2D", "3D SBS", "3D TB"][Int(max(0, min(2, video.format.stereo)))],
                      subtitles: video.hasSubtitles ? video.subtitleName : nil, audio: video.audioTrackCount > 1 ? video.audioTrackName : nil,
                      quality: video.qualities.count > 1 ? "\(video.quality)p" : nil,
                      qualities: video.qualities, smooth: video.canSmooth ? Settings.shared.smoothVideo : nil,
                      sharp: video.format.projection == 3 ? nil : Settings.shared.sharpVideo,
                      direct: video.format.projection == 3 ? nil : Settings.shared.directVideo,
                      comfort: video.format.stereo != 0 && video.format.projection != 3 ? video.sideComfortMode : nil,
                      sound: video.soundChoice,
                      picking: model.picking && video.qualities == model.qualities,
                      pickingSound: model.pickingSound && video.qualities == model.qualities,
                      pickingEyes: model.pickingEyes)
    }

    override func drawBackground(in ctx: CGContext) {
        drawGlass(ctx, glassRect, radius: NightGlass.panelRadius)
    }

    override func draw(in ctx: CGContext) {
        let g = glassRect
        let y = g.minY + 14
        var x = g.minX + 14
        if model.picking {
            for quality in model.qualities.prefix(10) {
                let label = "\(quality)p"
                let w = NightGlass.textSize(label, style: .label).width + 28
                button(ctx, "quality:\(quality)", label, CGRect(x: x, y: y + 2, width: w, height: 40),
                       selected: label == model.quality)
                x += w + 8
            }
            iconButton(ctx, "qualityClose", "xmark", CGRect(x: g.maxX - 58, y: y, width: 44, height: 44), symbolSize: 14, quiet: true)
            return
        }
        if model.pickingAlign, let align = model.align {
            // The right eye's picture: down and up, then turned left (counter-clockwise) and right.
            // The arrow keys do the same.
            let rows = [(title: "Height", degrees: align.vertical, first: (id: "heightLess", symbol: "arrow.down"), second: (id: "heightMore", symbol: "arrow.up")),
                        (title: "Tilt", degrees: align.roll, first: (id: "tiltMore", symbol: "arrow.counterclockwise"), second: (id: "tiltLess", symbol: "arrow.clockwise"))]
            for row in rows {
                let title = row.title, degrees = row.degrees
                let size = NightGlass.textSize(title, style: .label)
                NightGlass.drawText(title, at: CGPoint(x: x, y: y + 22 - size.height / 2), style: .label, color: NightGlass.secondary)
                x += size.width + 8
                iconButton(ctx, row.first.id, row.first.symbol, CGRect(x: x, y: y, width: 44, height: 44), symbolSize: 14)
                let text = VideoAlign.label(degrees)
                let textSize = NightGlass.textSize(text, style: .label, tabular: true)
                NightGlass.drawText(text, at: CGPoint(x: x + 44 + (72 - textSize.width) / 2, y: y + 22 - textSize.height / 2), style: .label,
                                    color: degrees == 0 ? NightGlass.secondary : NightGlass.text, tabular: true)
                iconButton(ctx, row.second.id, row.second.symbol, CGRect(x: x + 116, y: y, width: 44, height: 44), symbolSize: 14)
                x += 160 + 36
            }
            let w = NightGlass.textSize("Reset", style: .label).width + 28
            button(ctx, "alignReset", "Reset", CGRect(x: x, y: y + 2, width: w, height: 40))
            x += w + 24
            let hint = "Arrow keys too"
            let hintSize = NightGlass.textSize(hint, style: .label)
            NightGlass.drawText(hint, at: CGPoint(x: x, y: y + 22 - hintSize.height / 2), style: .label, color: NightGlass.secondary)
            iconButton(ctx, "alignClose", "xmark", CGRect(x: g.maxX - 58, y: y, width: 44, height: 44), symbolSize: 14, quiet: true)
            return
        }
        if model.pickingLens, let lens = model.lens {
            // How wide the lens sees, then how its circle is laid out.
            var choices: [(id: String, label: String, selected: Bool)] = [(id: "lensAngle:0", label: "File's \(model.filedAngle)°", selected: lens.angle == 0)]
            for angle in VideoLens.angles {
                choices.append((id: "lensAngle:\(angle.degrees)", label: angle.label, selected: lens.angle == angle.degrees))
            }
            for choice in choices {
                let w = NightGlass.textSize(choice.label, style: .label).width + 24
                button(ctx, choice.id, choice.label, CGRect(x: x, y: y + 2, width: w, height: 40), selected: choice.selected)
                x += w + 6
            }
            x += 18
            for curve in VideoLens.Curve.allCases {
                let w = NightGlass.textSize(curve.label, style: .label).width + 24
                button(ctx, "lensCurve:\(curve.rawValue)", curve.label, CGRect(x: x, y: y + 2, width: w, height: 40), selected: lens.curve == curve)
                x += w + 6
            }
            iconButton(ctx, "lensClose", "xmark", CGRect(x: g.maxX - 58, y: y, width: 44, height: 44), symbolSize: 14, quiet: true)
            return
        }
        if model.pickingSound {
            let title = "Sound"
            let size = NightGlass.textSize(title, style: .label)
            NightGlass.drawText(title, at: CGPoint(x: x, y: y + 22 - size.height / 2), style: .label, color: NightGlass.secondary)
            x += size.width + 14
            // The stream's qualities, each with its own sound; 1440p where it isn't one of them.
            let chosen = model.qualities.filter { $0 <= model.sound ?? 0 }.max()
            for quality in model.qualities.count > 1 ? Array(model.qualities.prefix(10)) : [] {
                let label = "\(quality)p"
                let w = NightGlass.textSize(label, style: .label).width + 28
                button(ctx, "sound:\(quality)", label, CGRect(x: x, y: y + 2, width: w, height: 40), selected: !Settings.shared.streamDirectSound && quality == chosen)
                x += w + 8
            }
            let one = "1 download"
            let w = NightGlass.textSize(one, style: .label).width + 28
            button(ctx, "sound:direct", one, CGRect(x: x + 6, y: y + 2, width: w, height: 40),
                   selected: Settings.shared.streamDirectSound)
            iconButton(ctx, "soundClose", "xmark", CGRect(x: g.maxX - 58, y: y, width: 44, height: 44), symbolSize: 14, quiet: true)
            return
        }
        if model.pickingEyes {
            let title = "Eyes"
            let size = NightGlass.textSize(title, style: .label)
            NightGlass.drawText(title, at: CGPoint(x: x, y: y + 22 - size.height / 2), style: .label, color: NightGlass.secondary)
            x += size.width + 14
            for mode in SideComfort.Mode.allCases {
                let w = NightGlass.textSize(mode.label, style: .label).width + 28
                button(ctx, "eyes:\(mode.rawValue)", mode.label, CGRect(x: x, y: y + 2, width: w, height: 40), selected: mode == model.comfort)
                x += w + 8
            }
            iconButton(ctx, "eyesClose", "xmark", CGRect(x: g.maxX - 58, y: y, width: 44, height: 44), symbolSize: 14, quiet: true)
            return
        }
        // Zoom: smaller, how much, larger.
        iconButton(ctx, "zoomOut", "minus.magnifyingglass", CGRect(x: x, y: y, width: 38, height: 44), symbolSize: 15)
        let zoom = "\(model.zoom)%"
        let zoomSize = NightGlass.textSize(zoom, style: .label, tabular: true)
        NightGlass.drawText(zoom, at: CGPoint(x: x + 38 + (44 - zoomSize.width) / 2, y: y + 22 - zoomSize.height / 2), style: .label,
                            color: model.zoom == 100 ? NightGlass.secondary : NightGlass.text, tabular: true)
        iconButton(ctx, "zoomIn", "plus.magnifyingglass", CGRect(x: x + 82, y: y, width: 38, height: 44), symbolSize: 15)
        x += 128
        // Depth of a 3D video: nearer, how much, farther.
        if let depth = model.depth {
            iconButton(ctx, "depthLess", "minus", CGRect(x: x, y: y, width: 38, height: 44), symbolSize: 14)
            let text = VideoDepth.label(depth)
            let size = NightGlass.textSize(text, style: .label, tabular: true)
            NightGlass.drawText(text, at: CGPoint(x: x + 38 + (80 - size.width) / 2, y: y + 22 - size.height / 2), style: .label,
                                color: depth == 0 ? NightGlass.secondary : NightGlass.text, tabular: true)
            iconButton(ctx, "depthMore", "plus", CGRect(x: x + 118, y: y, width: 38, height: 44), symbolSize: 14)
            x += 164
        }
        if let align = model.align {
            iconButton(ctx, "align", "arrow.up.and.down", CGRect(x: x, y: y, width: 40, height: 44), symbolSize: 15,
                       tint: align.isZero ? nil : NightGlass.accent)
            x += 48
        }
        // The format the file is taken to be (each click the next one).
        for (id, label) in [("projection", model.projection), ("stereo", model.stereo)] {
            let w = NightGlass.textSize(label, style: .label).width + 28
            button(ctx, id, label, CGRect(x: x, y: y + 2, width: w, height: 40))
            x += w + 8
        }
        if let lens = model.lens {
            iconButton(ctx, "lens", "camera.aperture", CGRect(x: x, y: y, width: 40, height: 44), symbolSize: 15,
                       tint: lens.isAsFiled ? nil : NightGlass.accent)
            x += 48
        }
        if let quality = model.quality {
            let w = NightGlass.textSize(quality, style: .label).width + 28
            button(ctx, "quality", quality, CGRect(x: x, y: y + 2, width: w, height: 40))
        }
        var end = g.maxX - 14
        iconButton(ctx, "recenter", "scope", CGRect(x: end - 44, y: y, width: 44, height: 44), symbolSize: 14)
        end -= 48
        if let smooth = model.smooth {
            let w = NightGlass.textSize("Smooth", style: .label).width + 28
            button(ctx, "smooth", "Smooth", CGRect(x: end - w, y: y + 2, width: w, height: 40), kind: smooth ? .main : .plain)
            end -= w + 8
        }
        if let sharp = model.sharp {
            let w = NightGlass.textSize("Sharp", style: .label).width + 28
            button(ctx, "sharp", "Sharp", CGRect(x: end - w, y: y + 2, width: w, height: 40), kind: sharp ? .main : .plain)
            end -= w + 8
        }
        if let direct = model.direct {
            let w = NightGlass.textSize("Direct", style: .label).width + 28
            button(ctx, "direct", "Direct", CGRect(x: end - w, y: y + 2, width: w, height: 40), kind: direct ? .main : .plain)
            end -= w + 8
        }
        if model.sound != nil {
            iconButton(ctx, "sound", "hifispeaker", CGRect(x: end - 44, y: y, width: 44, height: 44), symbolSize: 15)
            end -= 48
        }
        if let comfort = model.comfort {
            iconButton(ctx, "comfort", "eyes", CGRect(x: end - 44, y: y, width: 44, height: 44), symbolSize: 15,
                       tint: comfort != .off ? NightGlass.accent : nil)
            end -= 48
        }
        // A video made for passthrough: which backdrop of it is the room's (each click the next).
        if let backdrop = model.backdrop {
            iconButton(ctx, "backdrop", backdrop == .off ? "eye" : "eye.fill", CGRect(x: end - 44, y: y, width: 44, height: 44), symbolSize: 15,
                       tint: backdrop == .off ? nil : NightGlass.accent)
            end -= 48
        }
        // Subtitles and audio track, when the video has a choice (each click takes the next one).
        if let subtitles = model.subtitles {
            iconButton(ctx, "subtitles", subtitles == "Off" ? "captions.bubble" : "captions.bubble.fill", CGRect(x: end - 44, y: y, width: 44, height: 44),
                       symbolSize: 15, tint: subtitles == "Off" ? nil : NightGlass.accent)
            end -= 48
        }
        if model.audio != nil {
            iconButton(ctx, "audio", "waveform", CGRect(x: end - 44, y: y, width: 44, height: 44), symbolSize: 15)
        }
    }
}

/// The picture at the place on the seek bar under the pointer, with its time: a small panel
/// above the bar while the pointer is on the seek bar.
@MainActor
final class ScrubPreview: VRPanel {
    private var shown: (time: Double, image: CGImage)?
    private static let margin: CGFloat = 20
    private static let picture = CGSize(width: 300, height: 190)

    init(renderer: Renderer) {
        // (Its surface is the picture, for `attach`'s geometry; it is never among the panels the
        // pointer is tried against, so it takes no clicks.)
        super.init(renderer: renderer, size: CGSize(width: Self.picture.width + 2 * Self.margin, height: Self.picture.height + 2 * Self.margin),
                   surface: CGRect(origin: CGPoint(x: Self.margin, y: Self.margin), size: Self.picture))
    }

    func show(_ preview: (time: Double, image: CGImage)) {
        if let shown, shown.time == preview.time { return }
        shown = preview
        setNeedsDisplay()
    }

    override func draw(in ctx: CGContext) {
        guard let shown else { return }
        let rect = CGRect(origin: CGPoint(x: Self.margin, y: Self.margin), size: Self.picture)
        ctx.saveGState()
        ctx.addPath(CGPath(roundedRect: rect, cornerWidth: 16, cornerHeight: 16, transform: nil))
        ctx.clip()
        let image = shown.image
        let scale = max(rect.width / CGFloat(image.width), rect.height / CGFloat(image.height))
        let w = CGFloat(image.width) * scale, h = CGFloat(image.height) * scale
        ctx.saveGState()
        ctx.translateBy(x: rect.midX - w / 2, y: rect.midY + h / 2)
        ctx.scaleBy(x: 1, y: -1)
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        ctx.restoreGState()
        // The time, on a chip at the bottom.
        let text = VideoControls.clock(Int(shown.time))
        let size = NightGlass.textSize(text, style: .label, weight: .semibold, tabular: true)
        let chip = CGRect(x: rect.midX - size.width / 2 - 12, y: rect.maxY - 38, width: size.width + 24, height: 28)
        NightGlass.fill(ctx, chip, radius: 14, color: NSColor(white: 0, alpha: 0.62))
        NightGlass.drawText(text, at: CGPoint(x: chip.midX - size.width / 2, y: chip.midY - size.height / 2), style: .label, color: NightGlass.text,
                            weight: .semibold, tabular: true)
        ctx.restoreGState()
        ctx.addPath(CGPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), cornerWidth: 16, cornerHeight: 16, transform: nil))
        ctx.setStrokeColor(NightGlass.rim.cgColor)
        ctx.setLineWidth(1)
        ctx.strokePath()
    }
}

/// A video's subtitles in VR: up to three centered lines, each on a dark strip, in front of the
/// viewer below the middle of the picture. It never takes the pointer.
@MainActor
final class SubtitlePanel: VRPanel {
    static let distance: Float = 1.8
    static let below: Float = 16

    var text: String? {
        didSet { if text != oldValue { setNeedsDisplay() } }
    }

    init(renderer: Renderer) {
        super.init(renderer: renderer, size: CGSize(width: 900, height: 132), surface: .zero)
    }

    override func draw(in ctx: CGContext) {
        guard let text else { return }
        var lines: [String] = []
        for part in text.split(separator: "\n") { lines += NightGlass.wrap(String(part), style: .title, width: size.width - 80) }
        let shown = lines.suffix(3)
        let lineHeight: CGFloat = 38
        var y = size.height - CGFloat(shown.count) * lineHeight - 6
        for line in shown {
            let s = NightGlass.textSize(line, style: .title, weight: .medium)
            NightGlass.fill(ctx, CGRect(x: size.width / 2 - s.width / 2 - 16, y: y, width: s.width + 32, height: lineHeight - 4), radius: 10,
                            color: NSColor(white: 0, alpha: 0.62))
            NightGlass.drawText(line, at: CGPoint(x: size.width / 2 - s.width / 2, y: y + (lineHeight - 4 - s.height) / 2), style: .title, weight: .medium)
            y += lineHeight
        }
    }
}
