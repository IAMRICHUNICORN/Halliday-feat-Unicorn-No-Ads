// Native VR video player (ROADMAP W6): 360°/180°/fisheye video around the viewer, or ordinary 2D/3D
// movies on a cinema screen. Decoding is AVFoundation's (hardware HEVC, 8K included); frames stay
// in YUV 4:2:0 and are converted on the GPU (GAV found BGRA output unreliable for 8K). The format is
// guessed by the core (file name, container metadata, frame shape; rules from GAV).

import AVFoundation
import CHallidayCore
import CoreVideo
import Metal
import simd

@MainActor
final class VideoPlayer {
    private let renderer: Renderer
    private let pipeline: MTLRenderPipelineState
    private var textureCache: CVMetalTextureCache?
    private(set) var player: AVPlayer?
    private var output: AVPlayerItemVideoOutput?
#if UNICORN
    /// Set while FFmpeg decodes the picture (AV1, H.264 wider than 4096); `output` is then unused.
    private var unicorn: UnicornVideo?
    /// What the web video was opened with, to open another quality of it.
    private var unicornRequest: UnicornRequest?
    /// Fetches the sound of a web video AVFoundation can't read itself (WebSoundLoader.swift).
    private var soundLoader: WebSoundLoader?
    private var streamMaster: StreamMaster?
    /// Where a stream's sound comes from, to fetch it again in another quality.
    private var soundSource: (url: URL, headers: [String: String], cookies: [HTTPCookie])?
    private var switchingQuality = false
#endif
    private var target: MTLTexture?
    private var screen: QuadLayer?
    private(set) var url: URL?
    /// Name to detect the format from, when the URL's file name says little (web videos).
    private var nameHint: String?
    private(set) var format = HallidayVideoFormat()
    private var videoSize = CGSize.zero
    /// YUV conversion constants for the current track.
    private var yuv = YUVParams.bt709Video
    /// Called when the cinema screen layer appears or disappears (the owner manages layer lists).
    var onScreenChange: ((QuadLayer?) -> Void)?
    /// Called when a video opens (true) or closes (false).
    var onOpenChange: ((Bool) -> Void)?
    /// The video played to its end (a local file's URL).
    var onEnded: ((URL) -> Void)?
    private var endObserver: NSObjectProtocol?
    /// Called with a message for the user and whether it is a problem.
    var onNotice: ((String, Bool) -> Void)?
    /// A question with one action: the text, the button's title, what it does.
    var onAsk: ((String, String, @escaping @MainActor () -> Void) -> Void)?
    /// Opens so far, so a conversion that ends after another open (or a close) is let go.
    private var openCount = 0
    private var conversion: VideoConversion.Job?
    /// Called with the subtitle to show now (nil: none).
    var onSubtitle: ((String?) -> Void)?

    // Audio tracks and subtitles (ROADMAP W6): the file's own, and an .srt file beside it.
    private var item: AVPlayerItem?
    private var cadence = VideoCadence()
    /// Pictures shown so far, over all videos (`renderer.videoPicture`).
    private var pictureCount: UInt64 = 0
    private var smoothClock = SmoothClock()

    /// A stream's picture is FFmpeg's and its sound AVPlayer's: "Best sound" acts on it.
    private(set) var soundFromStream = false

    /// The Sound list's choice (see `OneDownload.listed`).
    var soundChoice: Int? {
#if UNICORN
        return OneDownload.listed(web: url?.isFileURL == false, ownDecoder: unicorn != nil, stream: soundFromStream,
                                  qualities: qualities.count, height: Settings.shared.streamSoundHeight)
#else
        return nil
#endif
    }

    /// The sound from the stream's quality of this height, from the same moment: AVPlayer
    /// gets a new item, the picture's decoder stays.
    func setSoundQuality(_ height: Int) {
        guard height != Settings.shared.streamSoundHeight else { return }
        Settings.shared.streamSoundHeight = height
#if UNICORN
        guard soundFromStream, let source = soundSource else { return }
        let opening = openCount
        Task {
            let narrowed = await StreamMaster.asset(url: source.url, headers: source.headers, cookies: source.cookies, height: height)
            // Closed, another video, or another choice meanwhile.
            guard openCount == opening, Settings.shared.streamSoundHeight == height, let player else { return }
            guard let narrowed else {
                onNotice?("The sound of \(height)p couldn't be opened", true)
                return
            }
            let new = AVPlayerItem(asset: narrowed.0)
            let group = try? await narrowed.0.loadMediaSelectionGroup(for: .legible)
            guard openCount == opening, Settings.shared.streamSoundHeight == height else { return }
            if let subtitleOutput {
                item?.remove(subtitleOutput)
                new.add(subtitleOutput)
            }
            legible = group
            legibleOptions = group?.options.filter { !$0.hasMediaCharacteristic(.containsOnlyForcedSubtitles) } ?? []
            if subtitleChoice > legibleOptions.count { subtitleChoice = 0 }
            if let group { new.select(subtitleChoice > 0 ? legibleOptions[subtitleChoice - 1] : nil, in: group) }
            let at = player.currentTime()
            item = new
            streamMaster = narrowed.1
            Self.silencePicture(of: new)
            player.replaceCurrentItem(with: new)
            _ = await player.seek(to: at)
            log("[sound] the sound of \(height)p")
            logStreamQuality(new)
        }
#endif
    }

    /// What AVPlayer then plays, once it has settled.
    private func logStreamQuality(_ item: AVPlayerItem) {
        Task { @MainActor [weak item] in
            for wait in [15, 30] {
                try? await Task.sleep(for: .seconds(wait))
                guard let event = item?.accessLog()?.events.last else { return }
                log("[sound] AVPlayer plays a \(Int(event.indicatedBitrate / 1000)) kbit/s quality")
            }
        }
    }

    /// "Direct" on or off, kept for the next video.
    func toggleDirect() {
        Settings.shared.directVideo.toggle()
        if format.projection != 3, target != nil { updateSphere() }
    }

    /// "Sharp" on or off, kept for the next video.
    func toggleSharp() {
        Settings.shared.sharpVideo.toggle()
        if format.projection != 3, target != nil { updateSphere() }
    }
    /// Side comfort as chosen in the player's list. Kept until the next start.
    var sideComfortMode: SideComfort.Mode {
        get {
            let settings = Settings.shared
            if !settings.sideComfort { return .off }
            if settings.sideComfortSoft { return .soft }
            return settings.sideComfortMasked ? .blink : .switching
        }
        set {
            let settings = Settings.shared
            settings.sideComfortSoft = newValue == .soft
            settings.sideComfortMasked = newValue != .switching
            settings.sideComfort = newValue != .off
        }
    }
    /// FFmpeg decodes this video's picture: "Smooth" acts only then.
    var canSmooth: Bool {
#if UNICORN
        unicorn != nil
#else
        false
#endif
    }
    private var audible: AVMediaSelectionGroup?
    private var subtitleOutput: AVPlayerItemLegibleOutput?
    private var legible: AVMediaSelectionGroup?
    private var legibleOptions: [AVMediaSelectionOption] = []
    private var legibleReceiver: LegibleReceiver?
    private var externalCues: [SubtitleCue] = []
    private var externalName = ""
    /// 0: off; 1…: the file's subtitle tracks; after them, the .srt beside the file.
    private(set) var subtitleChoice = 0
    private var shownSubtitle: String?

    var hasSubtitles: Bool { !legibleOptions.isEmpty || !externalCues.isEmpty }
    var subtitleName: String {
        if subtitleChoice == 0 { return "Off" }
        if subtitleChoice <= legibleOptions.count { return legibleOptions[subtitleChoice - 1].displayName }
        return externalName
    }
    var audioTrackCount: Int { audible?.options.count ?? 0 }
    var audioTrackName: String {
        guard let audible, let item else { return "" }
        return item.currentMediaSelection.selectedMediaOption(in: audible)?.displayName ?? ""
    }

    /// The next subtitle choice: off, each of the file's tracks, the .srt beside the file.
    func cycleSubtitles() {
        let count = legibleOptions.count + (externalCues.isEmpty ? 0 : 1)
        guard count > 0 else { return }
        subtitleChoice = (subtitleChoice + 1) % (count + 1)
        if let legible { item?.select(subtitleChoice >= 1 && subtitleChoice <= legibleOptions.count ? legibleOptions[subtitleChoice - 1] : nil, in: legible) }
        show(subtitle: nil)
        log("[video] subtitles: \(subtitleName)")
    }

    /// The next audio track.
    func cycleAudio() {
        guard let audible, let item, audible.options.count > 1 else { return }
        let current = item.currentMediaSelection.selectedMediaOption(in: audible).flatMap { audible.options.firstIndex(of: $0) } ?? 0
        item.select(audible.options[(current + 1) % audible.options.count], in: audible)
        log("[video] audio: \(audioTrackName)")
    }

    private func show(subtitle: String?) {
        let text = subtitle.flatMap { $0.isEmpty ? nil : $0 }
        guard text != shownSubtitle else { return }
        shownSubtitle = text
        onSubtitle?(text)
    }

    /// The .srt beside the file: the cue at the current time.
    private func tickSubtitles() {
        guard subtitleChoice > legibleOptions.count, !externalCues.isEmpty else { return }
        let t = time
        show(subtitle: externalCues.first { t >= $0.start && t < $0.end }?.text)
    }

    init(renderer: Renderer) throws {
        self.renderer = renderer
        pipeline = try renderer.makeFullscreenPipeline(fragment: "yuv_fs", format: .rgba8Unorm)
        CVMetalTextureCacheCreate(nil, nil, renderer.device, nil, &textureCache)
        renderer.beforeFrame.append { [weak self] cb in self?.update(cb) }
    }

    var isOpen: Bool { player != nil }
    /// The qualities a playlist offers (picture heights, largest first) and the one playing.
    private(set) var qualities: [Int] = []
    private(set) var quality = 0

    /// What the bar calls the video: the picture's size and its name (a web video's is the page's).
    var title: String {
        guard let url else { return "" }
        let name = url.isFileURL ? url.deletingPathExtension().lastPathComponent
            : nameHint ?? url.deletingPathExtension().lastPathComponent
        return UnicornRequest.barTitle(name: name, width: Int(videoSize.width), height: Int(videoSize.height))
    }

    /// Plays quality `next` from the same moment: only the picture's decoder is changed; sound,
    /// position and view stay.
    func setQuality(_ next: Int) {
#if UNICORN
        guard !switchingQuality, next != quality, qualities.contains(next),
              let request = unicornRequest else { return }
        switchingQuality = true
        let opening = openCount
        let playSound = unicorn?.ownSound ?? false
        Task {
            let decoder = await Task.detached(priority: .userInitiated) {
                UnicornVideo(request: request, force: true, maxHeight: next, playSound: playSound)
            }.value
            // Closed, or another video, meanwhile.
            guard openCount == opening else { decoder?.stop(); return }
            switchingQuality = false
            guard let decoder else {
                onNotice?("\(next)p couldn't be opened", true)
                return
            }
            unicorn?.stop()
            unicorn = decoder
            videoSize = decoder.size
            quality = next
            log("[video] quality: \(next)p")
        }
#endif
    }
    /// Position and length in seconds (0 while unknown).
    var time: Double { player.map { max(0, $0.currentTime().seconds) }.flatMap { $0.isFinite ? $0 : nil } ?? 0 }
    var duration: Double { (player?.currentItem?.duration.seconds).flatMap { $0.isFinite ? $0 : nil } ?? 0 }
    /// The player's level: Halliday's master volume (`AppDelegate.applyVolume` sets it).
    var volume: Float = 0.5 {
        didSet { player?.volume = max(0, min(1, volume)) }
    }

    /// Zoom (0.5 … 2.5, 1 as filmed): a video around the viewer is made larger or smaller
    /// around the middle of the view, a cinema screen wider or narrower.
    static let zoomRange: ClosedRange<Float> = 0.5...2.5
    private(set) var zoom: Float = 1
    func zoom(by step: Float) {
        zoom = min(max(((zoom + step) * 10).rounded() / 10, Self.zoomRange.lowerBound), Self.zoomRange.upperBound)
        if let screen { screen.width = 4 * zoom } else { updateSphere() }
    }

    /// How far a 3D video around the viewer seems (VideoDepth.swift); 0 as filmed.
    private(set) var depth: Float = 0
    func deepen(by steps: Int) {
        depth = VideoDepth.stepped(depth, by: steps)
        updateSphere()
    }

    /// The right eye's picture moved and turned to meet the left's (VideoAlign.swift).
    private(set) var align = VideoAlign()
    /// The file the alignment and the lens are kept for (nil: a web video, kept while it is open).
    private var alignPath: String?
    private static let alignKey = "videoAlign"

    func realign(vertical: Int = 0, roll: Int = 0) { setAlign(align.moved(vertical: vertical, roll: roll)) }
    func resetAlign() { setAlign(VideoAlign()) }

    private func setAlign(_ value: VideoAlign) {
        guard value != align else { return }
        align = value
        if let alignPath {
            let all = UserDefaults.standard.dictionary(forKey: Self.alignKey) as? [String: [Double]] ?? [:]
            UserDefaults.standard.set(VideoAlign.storing(value, for: alignPath, at: Date().timeIntervalSince1970, in: all), forKey: Self.alignKey)
        }
        log("[video] eye alignment: height \(VideoAlign.label(value.vertical)), tilt \(VideoAlign.label(value.roll))")
        updateSphere()
    }

    /// The lens a fisheye video is taken to be filmed with (VideoLens.swift).
    private(set) var lens = VideoLens()
    private static let lensKey = "videoLens"

    func setLens(_ value: VideoLens) {
        guard value != lens else { return }
        lens = value
        if let alignPath {
            let all = UserDefaults.standard.dictionary(forKey: Self.lensKey) as? [String: [Double]] ?? [:]
            UserDefaults.standard.set(VideoLens.storing(value, for: alignPath, at: Date().timeIntervalSince1970, in: all), forKey: Self.lensKey)
        }
        log("[video] lens: \(Int(value.degrees(filed: format.fisheye_fov_deg)))°\(value.angle == 0 ? " as the file says" : ""), \(value.curve.label.lowercased())")
        updateSphere()
    }

    /// Turns where the viewer's "straight ahead" looks in a video around them (radians: `yaw`
    /// to the right, `pitch` up), so a comfortable head looks at the part worth seeing. A
    /// recenter puts it back on the video's middle.
    func tilt(yaw: Float, pitch: Float) {
        guard format.projection != 3 else { return }
        tiltYaw -= yaw
        tiltPitch = min(max(tiltPitch + pitch, -1.4), 1.4)
        updateSphere()
    }
    private var tiltYaw: Float = 0, tiltPitch: Float = 0

    /// Zoom, tilt and 3D depth as at the start (three taps on the trackpad; the owner then
    /// recenters, which puts the video in front of where the head looks).
    func resetView() {
        tiltYaw = 0
        tiltPitch = 0
        depth = 0
        zoom = 1
        if let screen { screen.width = 4 } else { updateSphere() }
    }

    /// A video made for passthrough has a flat backdrop where the room belongs: which one
    /// this video's is (off for an ordinary video). Only for a video around the viewer.
    enum Backdrop: Int, CaseIterable {
        /// `auto`: whatever flat colour the video's own backdrop is, measured as it plays.
        case off, auto, green, blue, black, grey, maskBelow, maskBeside
        var name: String {
            ["Off", "Automatic", "Green backdrop", "Blue backdrop", "Black backdrop", "Grey backdrop", "Mask in the lower half",
             "Mask in the right half"][rawValue]
        }
        /// As the scene shader takes it (`SceneUniforms.videoKey`; `auto`'s is measured, see `found`).
        var key: SIMD4<Float> {
            [.zero, SIMD4(0, 0, 0, 6), SIMD4(0, 1, 0, 1), SIMD4(0, 0, 1, 1), SIMD4(0, 0, 0, 2), SIMD4(0.5, 0.5, 0.5, 3), SIMD4(0, 0, 0, 4),
             SIMD4(0, 0, 0, 5)][rawValue]
        }
        /// A mask carried in the frame, beside or below the picture, instead of a backdrop colour.
        var isMask: Bool { self == .maskBelow || self == .maskBeside }
    }
    private(set) var backdrop = Backdrop.off
    func cycleBackdrop() {
        backdrop = Backdrop(rawValue: (backdrop.rawValue + 1) % Backdrop.allCases.count) ?? .off
        found = nil
        lastScan = 0
        updateSphere()
        log("[video] passthrough: \(backdrop.name)")
    }
    /// The backdrop found in the video (`Backdrop.auto`): its colour, how near it a pixel is the
    /// room's and from where the video's own, how much brightness counts, and how much of the
    /// picture it covers. Nil until the first look, or when the video has no flat backdrop.
    private(set) var found: (color: SIMD3<Float>, near: Float, far: Float, luma: Float, share: Float)?
    private var lastScan = 0.0
    /// Whether the last look found a backdrop (nil before the first).
    private(set) var foundBackdrop: Bool?

    /// Looks for the video's backdrop in a frame: the one colour that covers a good part of an
    /// eye's picture. A few thousand pixels are read from the decoded frame and gathered by
    /// brightness and hue; the fullest heap is the backdrop when it holds a sixth of them or
    /// more, and its spread says how far from it a pixel may be and still be backdrop (folds,
    /// uneven light, the compression's noise). Called twice a second, eased, so the key follows
    /// the video's light.
    private func scanBackdrop(_ pixels: CVPixelBuffer, params p: YUVParams, tenBit: Bool) {
        CVPixelBufferLockBaseAddress(pixels, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixels, .readOnly) }
        guard let lumaBase = CVPixelBufferGetBaseAddressOfPlane(pixels, 0), let chromaBase = CVPixelBufferGetBaseAddressOfPlane(pixels, 1) else { return }
        let lw = CVPixelBufferGetWidthOfPlane(pixels, 0), lh = CVPixelBufferGetHeightOfPlane(pixels, 0)
        let cw = CVPixelBufferGetWidthOfPlane(pixels, 1), chh = CVPixelBufferGetHeightOfPlane(pixels, 1)
        let lumaRow = CVPixelBufferGetBytesPerRowOfPlane(pixels, 0), chromaRow = CVPixelBufferGetBytesPerRowOfPlane(pixels, 1)
        // One eye's picture (the left, or the upper), and of a fisheye only its disc.
        let eye = CGRect(x: 0, y: 0, width: format.stereo == 1 ? 0.5 : 1, height: format.stereo == 2 ? 0.5 : 1)
        let disc = format.projection == 2
        var samples: [SIMD3<Float>] = [] // brightness, cb, cr of the picture as shown
        samples.reserveCapacity(80 * 80)
        let n = 80
        for j in 0..<n {
            for i in 0..<n {
                let u = (Double(i) + 0.5) / Double(n), v = (Double(j) + 0.5) / Double(n)
                if disc, (u - 0.5) * (u - 0.5) + (v - 0.5) * (v - 0.5) > 0.46 * 0.46 { continue }
                let fx = eye.minX + u * eye.width, fy = eye.minY + v * eye.height
                let lx = min(lw - 1, Int(fx * Double(lw))), ly = min(lh - 1, Int(fy * Double(lh)))
                let cx = min(cw - 1, Int(fx * Double(cw))), cy = min(chh - 1, Int(fy * Double(chh)))
                var y: Float, cb: Float, cr: Float
                if tenBit {
                    y = Float(lumaBase.load(fromByteOffset: ly * lumaRow + lx * 2, as: UInt16.self)) / 65535
                    cb = Float(chromaBase.load(fromByteOffset: cy * chromaRow + cx * 4, as: UInt16.self)) / 65535
                    cr = Float(chromaBase.load(fromByteOffset: cy * chromaRow + cx * 4 + 2, as: UInt16.self)) / 65535
                } else {
                    y = Float(lumaBase.load(fromByteOffset: ly * lumaRow + lx, as: UInt8.self)) / 255
                    cb = Float(chromaBase.load(fromByteOffset: cy * chromaRow + cx * 2, as: UInt8.self)) / 255
                    cr = Float(chromaBase.load(fromByteOffset: cy * chromaRow + cx * 2 + 1, as: UInt8.self)) / 255
                }
                // To the colour the scene shader sees (as `yuv_fs`, without HDR's tone mapping).
                y = (y - p.range.x) * p.range.y
                cb = (cb - 0.5) * p.range.z
                cr = (cr - 0.5) * p.range.z
                let rgb = simd_clamp(SIMD3(y + p.rCoeffs.z * cr, y + p.gCoeffs.y * cb + p.gCoeffs.z * cr, y + p.bCoeffs.y * cb), .zero, .one)
                samples.append(SIMD3(simd_dot(rgb, SIMD3(0.299, 0.587, 0.114)), simd_dot(rgb, SIMD3(-0.169, -0.331, 0.5)),
                                     simd_dot(rgb, SIMD3(0.5, -0.419, -0.081))))
            }
        }
        guard samples.count > 500 else { return }
        // Heaps of 1/12 in brightness and 1/16 in each of the two hue axes.
        var heaps = [Int](repeating: 0, count: 12 * 16 * 16)
        func heap(_ s: SIMD3<Float>) -> Int {
            let a = min(11, max(0, Int(s.x * 12))), b = min(15, max(0, Int((s.y + 0.5) * 16))), c = min(15, max(0, Int((s.z + 0.5) * 16)))
            return (a * 16 + b) * 16 + c
        }
        for s in samples { heaps[heap(s)] += 1 }
        guard let fullest = heaps.indices.max(by: { heaps[$0] < heaps[$1] }) else { return }
        let seed = samples.filter { heap($0) == fullest }
        var center = seed.reduce(SIMD3<Float>.zero, +) / Float(seed.count)
        // A coloured backdrop's shadows are the same hue darker: brightness counts for less.
        let coloured = simd_length(SIMD2(center.y, center.z)) > 0.08
        let lumaWeight: Float = coloured ? 0.12 : 1
        func distance(_ s: SIMD3<Float>) -> Float {
            let d = s - center
            return (d.y * d.y + d.z * d.z + lumaWeight * d.x * d.x).squareRoot()
        }
        // Twice: what lies near the heap's middle, then near that group's own middle.
        var group = seed
        for _ in 0..<2 {
            group = samples.filter { distance($0) < 0.11 }
            guard !group.isEmpty else { break }
            center = group.reduce(SIMD3<Float>.zero, +) / Float(group.count)
        }
        let share = Float(group.count) / Float(samples.count)
        guard share >= 0.16, !group.isEmpty else {
            foundBackdrop = false
            found = nil
            return
        }
        let spread = (group.reduce(Float(0)) { $0 + distance($1) * distance($1) } / Float(group.count)).squareRoot()
        let near = min(0.13, max(0.045, 2.6 * spread + 0.02))
        // Back to a colour: brightness and the two hue axes, as the shader takes them apart.
        let color = simd_clamp(SIMD3(center.x + 1.402 * center.z, center.x - 0.344 * center.y - 0.714 * center.z, center.x + 1.772 * center.y), .zero, .one)
        if let before = found, simd_distance(before.color, color) < 0.2 {
            // The same backdrop, a little changed: followed gently.
            found = (simd_mix(before.color, color, SIMD3(repeating: 0.35)), before.near + (near - before.near) * 0.35,
                     before.near + (near - before.near) * 0.35 + 0.07, lumaWeight, share)
        } else {
            found = (color, near, near + 0.07, lumaWeight, share)
            log(String(format: "[video] passthrough: a backdrop found, colour %.2f %.2f %.2f, over %.0f %% of the picture, spread %.3f",
                       color.x, color.y, color.z, share * 100, spread))
        }
        foundBackdrop = true
    }

    /// Whether the room can show through this video now.
    var keyed: Bool { backdrop != .off && format.projection != 3 }

    func seek(to seconds: Double) {
        player?.seek(to: CMTime(seconds: max(0, seconds), preferredTimescale: 600), toleranceBefore: CMTime(seconds: 0.5, preferredTimescale: 600),
                     toleranceAfter: CMTime(seconds: 0.5, preferredTimescale: 600))
    }

    // Resume positions of local files, kept between runs (the 200 most recent).
    private static let resumeKey = "videoResume"

    private func saveResumePosition() {
        guard let url, url.isFileURL, duration > 60 else { return }
        var all = UserDefaults.standard.dictionary(forKey: Self.resumeKey) as? [String: [Double]] ?? [:]
        // Near the start or the end: next time it starts over.
        all[url.path] = time > 15 && time < duration - 15 ? [time, Date().timeIntervalSince1970, duration] : nil
        // (An entry is [position, when it was saved, the video's length]; older ones lack the length.)
        if all.count > 200, let oldest = all.min(by: { ($0.value.dropFirst().first ?? 0) < ($1.value.dropFirst().first ?? 0) }) { all[oldest.key] = nil }
        UserDefaults.standard.set(all, forKey: Self.resumeKey)
    }

    private func resumePosition(for url: URL) -> Double {
        guard url.isFileURL else { return 0 }
        return (UserDefaults.standard.dictionary(forKey: Self.resumeKey) as? [String: [Double]])?[url.path]?.first ?? 0
    }
    var isPlaying: Bool { (player?.rate ?? 0) != 0 }

    /// Where a local video was left and how long it is (0: not kept), for the Videos wall.
    static func resume(for url: URL) -> (position: Double, length: Double)? {
        guard let entry = (UserDefaults.standard.dictionary(forKey: resumeKey) as? [String: [Double]])?[url.path], let position = entry.first else { return nil }
        return (position, entry.count > 2 ? entry[2] : 0)
    }

    /// The videos left unfinished that are still where they were, the last watched first.
    static func unfinished() -> [URL] {
        let all = UserDefaults.standard.dictionary(forKey: resumeKey) as? [String: [Double]] ?? [:]
        return all.sorted { ($0.value.dropFirst().first ?? 0) > ($1.value.dropFirst().first ?? 0) }
            .map { URL(fileURLWithPath: $0.key) }.filter { FileManager.default.fileExists(atPath: $0.path) }
    }

    /// The video after `url` in its folder, by name (nil at the last one).
    nonisolated static func next(after url: URL) -> URL? {
        let keys: [URLResourceKey] = [.contentTypeKey]
        let items = (try? FileManager.default.contentsOfDirectory(at: url.deletingLastPathComponent(), includingPropertiesForKeys: keys,
                                                                  options: [.skipsHiddenFiles])) ?? []
        let videos = items.filter {
            let type = try? $0.resourceValues(forKeys: Set(keys)).contentType
            return type?.conforms(to: .movie) == true || type?.conforms(to: .video) == true || $0.pathExtension.lowercased() == "mkv"
        }.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        guard let i = videos.firstIndex(where: { $0.path == url.path }), i + 1 < videos.count else { return nil }
        return videos[i + 1]
    }

    /// A file's format from its name and frame size alone (the wall's badges and one-eye
    /// thumbnails; the player itself also reads the track's metadata).
    nonisolated static func guessFormat(name: String, width: Int, height: Int) -> HallidayVideoFormat {
        var f = HallidayVideoFormat()
        _ = name.withCString { halliday_video_detect($0, nil, nil, false, UInt32(max(0, width)), UInt32(max(0, height)), &f) }
        return f
    }

    /// Opens a file or web video and starts playing it in front of `head`. For web videos, pass the
    /// page's cookies and headers (Referer, User-Agent) and a name to guess the format from (the
    /// page title plus the file name: VR sites put "180", "SBS"… in titles); `startAt` resumes
    /// where the page was.
    /// `convert`: the user asked for a video macOS can't decode to be converted (it is offered,
    /// never started unasked: a long one takes hours).
    func open(_ url: URL, head: HeadPose, cookies: [HTTPCookie] = [], headers: [String: String] = [:],
              nameHint: String? = nil, startAt: Double = 0, convert: Bool = false) async {
        close()
        openCount &+= 1
        let opening = openCount, original = url
        // Matroska: macOS can't read the container. With ffmpeg on the Mac its streams are repacked
        // into an MP4 (no re-encoding of the picture), once, and that is played.
        var url = url, nameHint = nameHint
        if url.isFileURL, url.pathExtension.lowercased() == "mkv" {
            guard let ffmpeg = Self.ffmpegPath else {
                onNotice?("MKV files need ffmpeg on the Mac (brew install ffmpeg): macOS can't read them itself", true)
                return
            }
            onNotice?("Preparing \(url.lastPathComponent)", false)
            let source = url
            guard let repacked = await Task.detached(priority: .userInitiated, operation: { Self.repack(source, ffmpeg: ffmpeg) }).value else {
                onNotice?("\(url.lastPathComponent) couldn't be prepared for playing", true)
                return
            }
            nameHint = nameHint ?? url.lastPathComponent
            url = repacked
        }
        // A picture macOS can't decode: only its sound would play. HEVC labelled `hev1` is read
        // as `hvc1` as it is played, the file untouched (RelabeledVideo.swift); a codec the Mac
        // has no decoder for (AV1 before the M3, VP9, 10-bit H.264…) is converted once through
        // ffmpeg, and the copy played (VideoConversion.swift).
        var options: [String: Any] = [:]
        if !cookies.isEmpty { options[AVURLAssetHTTPCookiesKey] = cookies }
        if !headers.isEmpty { options["AVURLAssetHTTPHeaderFieldsKey"] = headers }
        // AV1, very wide H.264 and every web video go to FFmpeg,
        // ahead of the conversion below. It needs a sound
        // track for the clock; without one AVFoundation's path is taken.
        var clock: AVAsset?
#if UNICORN
        var backend: UnicornVideo?
        var loader: WebSoundLoader?
        var playlist: CGSize?
        var master: StreamMaster?
        // Stopped unless this open hands it to the player.
        defer { if let backend, backend !== unicorn { backend.stop() } }
        defer { if let loader, loader !== soundLoader { loader.stop() } }
        // A web video is taken whatever its codec and size: it is what stuttered.
        let web = !url.isFileURL
        let direct = Settings.shared.streamDirectSound
        if let request = UnicornRequest(url: url, headers: headers, cookies: cookies),
           let candidate = await Task.detached(priority: .userInitiated, operation: { UnicornVideo(request: request, force: web, playSound: direct) }).value {
            backend = candidate
            guard openCount == opening else { return }
            // On the web the page's own asset is the clock: a composition of its sound alone
            // would fetch it without the cookies and headers. Its picture is switched off below.
            let silent = candidate.ownSound ? SilentClock.file(seconds: candidate.duration) : nil
            // No clock to be had: AVPlayer plays the sound after all.
            if silent == nil { candidate.dropSound() }
            if let silent {
                // FFmpeg plays the sound too: AVPlayer only keeps time, and fetches nothing.
                clock = AVURLAsset(url: silent)
                playlist = candidate.size
                log("[sound] one download: the picture's own sound")
            } else if candidate.isPlaylist {
                // AVFoundation lists no tracks for HLS, so none can be asked for.
                let height = Settings.shared.streamSoundHeight
                let narrowed = await StreamMaster.asset(url: url, headers: headers, cookies: cookies, height: height)
                log(narrowed == nil ? "[sound] the stream's own qualities" : "[sound] one quality for the sound, up to \(height)p")
                clock = narrowed?.0 ?? AVURLAsset(url: url, options: options)
                master = narrowed?.1
                playlist = candidate.size
            } else if web {
                let source = AVURLAsset(url: url, options: options)
                var sound: [AVAssetTrack] = []
                do {
                    sound = try await source.loadTracks(withMediaType: .audio)
                } catch {
                    // The codes tell a refusing server from a file macOS can't parse.
                    let failure = error as NSError
                    let under = failure.userInfo[NSUnderlyingErrorKey] as? NSError
                    log("[libav] AVFoundation can't read this web video: \(failure.domain) \(failure.code), under it "
                        + "\(under?.domain ?? "nothing") \(under?.code ?? 0); its sound is \(candidate.soundCodec)")
                }
                // FFmpeg hears a sound AVFoundation couldn't get: Halliday fetches the file for it.
                var fetched: AVURLAsset?
                if sound.isEmpty, candidate.hasSound {
                    let own = WebSoundLoader(url: url, headers: headers, cookies: cookies)
                    let asset = own.asset()
                    do {
                        let tracks = try await asset.loadTracks(withMediaType: .audio)
                        if !tracks.isEmpty {
                            loader = own
                            fetched = asset
                        }
                    } catch {
                        log("[sound] fetched by Halliday, still unreadable: \((error as NSError).domain) \((error as NSError).code)")
                    }
                    if fetched == nil { own.stop() }
                }
                if !sound.isEmpty {
                    clock = source
                } else if let fetched {
                    clock = fetched
                    // The picture's size is the decoder's: AVFoundation can't read the address.
                    playlist = candidate.size
                    log("[sound] Halliday fetches this video's sound")
                } else if let silent = SilentClock.file(seconds: candidate.duration) {
                    // FFmpeg has the picture: a silent sound of the same length keeps time.
                    clock = AVURLAsset(url: silent)
                    playlist = candidate.size
                    log(candidate.hasSound ? "[libav] its sound can't be played: the picture plays without it"
                        : "[libav] no sound track: a silent one keeps time")
                    if candidate.hasSound { onNotice?("This video plays without sound: the Mac couldn't open its sound", true) }
                }
            } else {
                clock = await Self.soundOnly(url)
            }
            guard openCount == opening else { return }
            if clock == nil {
                candidate.stop()
                backend = nil
                log("[libav] no sound track to keep time by: AVFoundation plays this one")
            }
        } else if web {
            log("[libav] this web video can't be opened: AVFoundation plays it")
        }
#endif
        var relabeled: RelabeledVideo?
        if clock == nil, url.isFileURL, !(await VideoConversion.decodable(url)) {
            let name = original.deletingPathExtension().lastPathComponent
            let file = url
            relabeled = await Task.detached(priority: .userInitiated) { RelabeledVideo.relabeled(file) }.value
            if relabeled != nil {
                log("[video] HEVC labelled hev1: read as hvc1")
            } else if let copy = VideoConversion.existingCopy(of: original) {
                url = copy
            } else {
                guard VideoConversion.ffmpeg != nil else {
                    onNotice?("\(name) is in a format macOS can't decode. With ffmpeg on the Mac (brew install ffmpeg), Halliday converts it to play it", true)
                    return
                }
                let probe = AVURLAsset(url: url)
                let duration = (try? await probe.load(.duration).seconds).flatMap { $0.isFinite ? $0 : nil } ?? 0
                guard convert else {
                    // How long it would take: about 1.4× real time at 4K (3840 × 1920) on an M2
                    // Pro, slower in proportion to the pixels.
                    var pixels = 3840.0 * 1920
                    if let track = try? await probe.loadTracks(withMediaType: .video).first, let size = try? await track.load(.naturalSize) {
                        pixels = max(Double(abs(size.width * size.height)), 1)
                    }
                    let minutes = Int((duration / 1.4 * pixels / (3840 * 1920) / 60).rounded(.up))
                    let estimate = minutes < 2 ? "a minute or so" : minutes < 90 ? "about \(minutes) min" : "about \(Int((Double(minutes) / 60).rounded())) h"
                    onAsk?("\(name) is in a format macOS can't decode (only its sound would play). Converting it takes \(estimate), once", "Convert") { [weak self] in
                        Task { await self?.open(original, head: head, nameHint: nameHint, startAt: startAt, convert: true) }
                    }
                    return
                }
                let job = VideoConversion.Job()
                conversion = job
                log("[video] converting a video whose picture macOS can't decode (\(Int(duration)) s)")
                onNotice?("Converting \(name) for this Mac. Closing the video stops it", false)
                let converted = await job.run(original, duration: duration) { [weak self] done, left in
                    guard let self, self.openCount == opening else { return }
                    let rest = left < 60 ? "less than a minute" : "about \(Int((left / 60).rounded(.up))) min"
                    self.onNotice?("Converting \(name): \(Int(done * 100)) %, \(rest) left", false)
                }
                // Another video opened, or this one closed, meanwhile: that stopped it.
                guard openCount == opening else { return }
                conversion = nil
                guard let converted else {
                    onNotice?("\(name) couldn't be converted", true)
                    return
                }
                log("[video] converted")
                url = converted
            }
            nameHint = nameHint ?? original.lastPathComponent
        }
        let asset = relabeled?.asset() ?? AVURLAsset(url: url, options: options)
        self.nameHint = nameHint
        // For a playlist FFmpeg decodes, the size is the decoder's.
#if UNICORN
        let decodedSize = playlist
#else
        let decodedSize: CGSize? = nil
#endif
        if let decodedSize {
            videoSize = decodedSize
            format = detectFormat(url: url, description: nil)
            yuv = YUVParams.from(description: nil)
        } else {
            do {
                guard let track = try await asset.loadTracks(withMediaType: .video).first else {
                    log("[video] \(url.lastPathComponent): no video track")
                    return
                }
                let (size, transform, descriptions) = try await track.load(.naturalSize, .preferredTransform, .formatDescriptions)
                let shown = size.applying(transform)
                videoSize = CGSize(width: abs(shown.width), height: abs(shown.height))
                let desc = descriptions.first
                format = detectFormat(url: url, description: desc)
                yuv = YUVParams.from(description: desc)
            } catch {
                log("[video] can't open \(url.lastPathComponent): \(error.localizedDescription)")
                return
            }
        }

        let item = AVPlayerItem(asset: clock ?? asset)
#if UNICORN
        // AVPlayer is only the sound of a playlist: let it fetch the smallest quality.
        soundFromStream = playlist != nil
        if soundFromStream {
            // Without the one-quality list (it couldn't be made) AVPlayer is
            // held to the lowest: with no limit it fetched the 4K picture a second time.
            if master == nil {
                item.preferredPeakBitRate = 1
                item.preferredMaximumResolution = CGSize(width: 426, height: 240)
            }
            logStreamQuality(item)
            soundSource = backend?.ownSound == true ? nil : (url, headers, cookies)
        }
#endif
        let output = AVPlayerItemVideoOutput(pixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: [
                kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
                kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange, kCVPixelFormatType_420YpCbCr10BiPlanarFullRange,
            ],
            kCVPixelBufferMetalCompatibilityKey as String: true,
        ])
        if clock == nil { item.add(output) }
        // Subtitles come to Halliday as text (it draws them in VR), off until asked for.
        audible = try? await (clock ?? asset).loadMediaSelectionGroup(for: .audible)
        legible = try? await (clock ?? asset).loadMediaSelectionGroup(for: .legible)
        legibleOptions = legible?.options.filter { !$0.hasMediaCharacteristic(.containsOnlyForcedSubtitles) } ?? []
        let receiver = LegibleReceiver { [weak self] text in
            guard let self, subtitleChoice >= 1, subtitleChoice <= legibleOptions.count else { return }
            show(subtitle: text)
        }
        let text = AVPlayerItemLegibleOutput()
        text.suppressesPlayerRendering = true
        text.setDelegate(receiver, queue: .main)
        item.add(text)
        subtitleOutput = text
        legibleReceiver = receiver
        self.item = item
        subtitleChoice = 0
        externalCues = []
        if url.isFileURL {
            let srt = url.deletingPathExtension().appendingPathExtension("srt")
            if let content = (try? String(contentsOf: srt, encoding: .utf8)) ?? (try? String(contentsOf: srt, encoding: .isoLatin1)) {
                externalCues = SubtitleCue.parse(srt: content)
                externalName = srt.lastPathComponent
            }
        }
        let player = AVPlayer(playerItem: item)
        endObserver = NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: item, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self, let url = self.url, url.isFileURL else { return }
                self.onEnded?(url)
            }
        }
        player.volume = max(0, min(1, volume))
        zoom = 1
        depth = 0
        alignPath = original.isFileURL ? original.path : nil
        align = alignPath.map {
            VideoAlign.stored(for: $0, in: UserDefaults.standard.dictionary(forKey: Self.alignKey) as? [String: [Double]] ?? [:])
        } ?? VideoAlign()
        lens = alignPath.map {
            VideoLens.stored(for: $0, in: UserDefaults.standard.dictionary(forKey: Self.lensKey) as? [String: [Double]] ?? [:])
        } ?? VideoLens()
        // A file that says it is made for passthrough starts keyed on green, the usual backdrop.
        let said = (nameHint ?? url.lastPathComponent).lowercased()
        // (A file that says "alpha" carries a mask; which half it is in is tried by hand.)
        found = nil
        foundBackdrop = nil
        lastScan = 0
        backdrop = ["passthrough", "pass-through", "greenscreen", "green screen", "chromakey"].contains { said.contains($0) } ? .auto
            : said.contains("alpha") ? .maskBelow : .off
        player.appliesMediaSelectionCriteriaAutomatically = false
        if let legible { item.select(nil, in: legible) }
        self.player = player
        self.output = output
#if UNICORN
        unicorn = backend
        soundLoader = loader
        streamMaster = master
        unicornRequest = backend == nil ? nil : UnicornRequest(url: url, headers: headers, cookies: cookies)
        qualities = backend?.qualities ?? []
        quality = backend.map { Int($0.size.height) } ?? 0
        if backend != nil { log("[video] decoding with FFmpeg/libav") }
        if backend != nil, !url.isFileURL { Self.silencePicture(of: item) }
#endif
        self.url = url
        onOpenChange?(true)
        place(facing: head)
        let start = startAt > 1 ? startAt : resumePosition(for: url)
        if start > 1 { await player.seek(to: CMTime(seconds: start, preferredTimescale: 600)) }
        player.play()
        log(String(format: "[video] %@: %.0fx%.0f, %@ %@%@, %d audio, %d subtitles", url.lastPathComponent, videoSize.width, videoSize.height,
                   Self.projectionName(format.projection), Self.stereoName(format.stereo), yuv.isHDR ? ", HDR (tone-mapped)" : "",
                   audioTrackCount, legibleOptions.count + (externalCues.isEmpty ? 0 : 1)))
    }

    func close() {
        // A conversion under way is for the video being closed (and the open waiting on it lets go).
        openCount &+= 1
        conversion?.cancel()
        conversion = nil
        let wasOpen = player != nil
        saveResumePosition()
        defer { if wasOpen { onOpenChange?(false) } }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        endObserver = nil
        player?.pause()
        player = nil
        output = nil
#if UNICORN
        unicorn?.stop()
        unicorn = nil
        unicornRequest = nil
        soundLoader?.stop()
        soundLoader = nil
        streamMaster = nil
        soundSource = nil
#endif
        qualities = []
        quality = 0
        switchingQuality = false
        item = nil
        audible = nil
        legible = nil
        legibleOptions = []
        legibleReceiver = nil
        externalCues = []
        subtitleChoice = 0
        show(subtitle: nil)
        url = nil
        alignPath = nil
        align = VideoAlign()
        lens = VideoLens()
        target = nil
        renderer.videoSphere = nil
        renderer.videoPicture = 0
        renderer.environmentDimming = 0
        if screen != nil {
            screen = nil
            onScreenChange?(nil)
        }
    }

    func togglePlay() {
        guard let player else { return }
        if isPlaying { player.pause() } else { player.play() }
    }

    func seek(by seconds: Double) {
        guard let player else { return }
        let t = CMTimeAdd(player.currentTime(), CMTime(seconds: seconds, preferredTimescale: 600))
        player.seek(to: CMTimeMaximum(t, .zero), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    /// Cycles the projection (360 → 180 → fisheye → flat), for files whose format was guessed wrong.
    func cycleProjection(head: HeadPose) {
        format.projection = (format.projection + 1) % 4
        place(facing: head)
        log("[video] projection: \(Self.projectionName(format.projection))")
    }

    /// Cycles the stereo layout (mono → side by side → top/bottom).
    func cycleStereo(head: HeadPose) {
        format.stereo = (format.stereo + 1) % 3
        place(facing: head)
        log("[video] stereo: \(Self.stereoName(format.stereo))")
    }

    /// Re-centers the video on where the head looks now (yaw only).
    func recenter(head: HeadPose) { place(facing: head) }

    // --- Presentation ---

    private func place(facing head: HeadPose) {
        let fwd = head.orientation.act(SIMD3<Float>(0, 0, -1))
        let yaw = simd_quatf(angle: atan2(-fwd.x, -fwd.z), axis: [0, 1, 0])
        if format.projection == 3 {
            // Cinema: a 4 m wide screen 3.5 m away at eye height, surroundings dimmed.
            renderer.videoSphere = nil
            renderer.environmentDimming = 0.75
            let aspect = format.flat_aspect > 0 ? format.flat_aspect : 16 / 9
            let layer = screen ?? QuadLayer(texture: target ?? renderer.placeholderTexture, position: .zero, width: 4)
            layer.width = 4 * zoom
            layer.aspect = 1 / aspect
            layer.stereo = format.stereo
            layer.orientation = yaw
            layer.position = SIMD3(head.position.x, head.position.y, head.position.z) + yaw.act(SIMD3(0, 0, -3.5))
            if screen == nil {
                screen = layer
                onScreenChange?(layer)
            }
        } else {
            renderer.environmentDimming = 0
            if screen != nil {
                screen = nil
                onScreenChange?(nil)
            }
            sphereOrientation = yaw
            tiltYaw = 0
            tiltPitch = 0
            updateSphere()
        }
    }

    private var sphereOrientation = simd_quatf(angle: 0, axis: [0, 1, 0])

    private func updateSphere() {
        guard format.projection != 3, let target else { return }
        renderer.videoSphere = VideoSphere(texture: target, projection: format.projection, stereo: format.stereo,
                                           fisheyeFovDeg: lens.degrees(filed: format.fisheye_fov_deg), orientation: sphereOrientation,
                                           tilt: simd_quatf(angle: tiltYaw, axis: [0, 1, 0]) * simd_quatf(angle: tiltPitch, axis: [1, 0, 0]), zoom: zoom,
                                           depth: depth, align: align.radians, curve: lens.curve.rawValue, sharp: Settings.shared.sharpVideo,
                                           direct: Settings.shared.directVideo,
                                           key: backdrop == .auto ? SIMD4(found?.color ?? .zero, 6) : backdrop.key,
                                           keyFit: backdrop == .auto ? SIMD4(found?.near ?? 0, found?.far ?? 0, found?.luma ?? 1, 0) : .zero)
    }

    /// Converts the newest decoded frame into `target` (called before each rendered frame).
    private func update(_ cb: MTLCommandBuffer) {
        tickSubtitles()
        let next = nextPicture()
        if next != nil {
            pictureCount &+= 1
            renderer.videoPicture = pictureCount
            renderer.videoSmooth = Settings.shared.smoothVideo && canSmooth
        }
        if isPlaying, let line = cadence.frame(newPicture: next != nil) { log("[video] cadence (smooth \(Settings.shared.smoothVideo && canSmooth ? "on" : "off")): \(line)") }
        guard let pixels = next, let cache = textureCache else { return }
        let w = CVPixelBufferGetWidth(pixels), h = CVPixelBufferGetHeight(pixels)
        let tenBit = CVPixelBufferGetPixelFormatType(pixels) == kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange
            || CVPixelBufferGetPixelFormatType(pixels) == kCVPixelFormatType_420YpCbCr10BiPlanarFullRange
        var lumaRef: CVMetalTexture?, chromaRef: CVMetalTexture?
        CVMetalTextureCacheCreateTextureFromImage(nil, cache, pixels, nil, tenBit ? .r16Unorm : .r8Unorm,
                                                  CVPixelBufferGetWidthOfPlane(pixels, 0), CVPixelBufferGetHeightOfPlane(pixels, 0), 0, &lumaRef)
        CVMetalTextureCacheCreateTextureFromImage(nil, cache, pixels, nil, tenBit ? .rg16Unorm : .rg8Unorm,
                                                  CVPixelBufferGetWidthOfPlane(pixels, 1), CVPixelBufferGetHeightOfPlane(pixels, 1), 1, &chromaRef)
        guard let lumaRef, let chromaRef, let luma = CVMetalTextureGetTexture(lumaRef),
              let chroma = CVMetalTextureGetTexture(chromaRef) else { return }

        // The flat screen samples a minified frame: give it mipmaps. The sphere samples level 0.
        let flat = format.projection == 3
        if target?.width != w || target?.height != h || (target?.mipmapLevelCount ?? 1 > 1) != flat {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: w, height: h, mipmapped: flat)
            d.usage = [.renderTarget, .shaderRead]
            d.storageMode = .private
            target = renderer.device.makeTexture(descriptor: d)
        }
        guard let target else { return }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let enc = cb.makeRenderCommandEncoder(descriptor: pass) else { return }
        enc.setRenderPipelineState(pipeline)
        enc.setFragmentTexture(luma, index: 0)
        enc.setFragmentTexture(chroma, index: 1)
        enc.setFragmentSamplerState(renderer.linearSampler, index: 0)
        var params = CVPixelBufferGetPixelFormatType(pixels) == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
            || CVPixelBufferGetPixelFormatType(pixels) == kCVPixelFormatType_420YpCbCr10BiPlanarFullRange ? yuv.fullRange : yuv
        enc.setFragmentBytes(&params, length: MemoryLayout<YUVParams>.stride, index: 0)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        enc.endEncoding()
        if flat, let blit = cb.makeBlitCommandEncoder() {
            blit.generateMipmaps(for: target)
            blit.endEncoding()
        }
        // A video keyed by its own backdrop: looked at twice a second.
        if backdrop == .auto, !flat, CACurrentMediaTime() - lastScan > 0.5 {
            lastScan = CACurrentMediaTime()
            scanBackdrop(pixels, params: params, tenBit: tenBit)
        }
        // The decoder pool may reuse the buffer: keep it until the GPU is done.
        let keep = KeepAlive([pixels, lumaRef, chromaRef])
        cb.addCompletedHandler { _ in keep.release() }

        if flat { screen?.texture = target } else { updateSphere() }
    }

    /// The picture to show now, if there is a new one.
    private func nextPicture() -> CVPixelBuffer? {
#if UNICORN
        if let unicorn {
            guard let player else { return nil }
            var time = player.currentTime().seconds
            unicorn.follow(time: time, rate: player.rate, volume: player.volume)
            if Settings.shared.smoothVideo, time.isFinite {
                time = smoothClock.time(player: time, host: CACurrentMediaTime(), rate: Double(player.rate))
            }
            return unicorn.frame(at: time)
        }
#endif
        guard let output, player != nil else { return nil }
        let time = output.itemTime(forHostTime: CACurrentMediaTime())
        guard output.hasNewPixelBuffer(forItemTime: time) else { return nil }
        return output.copyPixelBuffer(forItemTime: time, itemTimeForDisplay: nil)
    }

#if UNICORN
    /// The file's first sound track alone, so that AVPlayer doesn't decode the picture too.
    private static func soundOnly(_ url: URL) async -> AVAsset? {
        let source = AVURLAsset(url: url)
        guard let audio = try? await source.loadTracks(withMediaType: .audio).first,
              let range = try? await audio.load(.timeRange) else { return nil }
        let composition = AVMutableComposition()
        guard let track = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid),
              (try? track.insertTimeRange(range, of: audio, at: range.start)) != nil else { return nil }
        return composition
    }

    /// Keeps AVPlayer from decoding the picture FFmpeg decodes; the item's tracks appear only
    /// once it has loaded them.
    private static func silencePicture(of item: AVPlayerItem) {
        Task { [weak item] in
            for _ in 0..<100 {
                guard let item else { return }
                if !item.tracks.isEmpty {
                    for track in item.tracks where track.assetTrack?.mediaType == .video { track.isEnabled = false }
                    return
                }
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }
#endif

    // --- Format ---

    private func detectFormat(url: URL, description: CMFormatDescription?) -> HallidayVideoFormat {
        func ext(_ key: String) -> String? {
            guard let d = description else { return nil }
            return CMFormatDescriptionGetExtension(d, extensionKey: key as CFString) as? String
        }
        let kind = ext("ProjectionKind"), packing = ext("ViewPackingKind")
        let multiview = description.map { CMFormatDescriptionGetExtension($0, extensionKey: "HasLeftStereoEyeView" as CFString) != nil } ?? false
        var f = HallidayVideoFormat()
        let name = [nameHint, url.lastPathComponent].compactMap { $0 }.joined(separator: " ")
        _ = name.withCString { name in
            withOptionalCString(kind) { k in
                withOptionalCString(packing) { p in
                    halliday_video_detect(name, k, p, multiview, UInt32(videoSize.width), UInt32(videoSize.height), &f)
                }
            }
        }
        return f
    }

    // --- Matroska through ffmpeg ---

    private static var ffmpegPath: String? { VideoConversion.ffmpeg }

    /// Repacks `source` (an MKV) into an MP4 in the caches folder: the picture is copied as it is,
    /// the sound becomes ALAC (lossless: nothing more is lost, whatever it was; AAC if that fails), and its first text subtitle track is written beside it as .srt. Kept
    /// for the next time the same file is opened. Nil if ffmpeg fails.
    private nonisolated static func repack(_ source: URL, ffmpeg: String) -> URL? {
        let fm = FileManager.default
        let folder = fm.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("\(RuntimePaths.folderName)/Repacked")
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let attributes = try? fm.attributesOfItem(atPath: source.path)
        let stamp = "\((attributes?[.size] as? Int) ?? 0)-\(Int((attributes?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0))-lossless"
        let base = folder.appendingPathComponent("\(source.deletingPathExtension().lastPathComponent)-\(stamp)")
        let out = base.appendingPathExtension("mp4")
        if fm.fileExists(atPath: out.path) { return out }
        func run(_ arguments: [String]) -> Bool {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: ffmpeg)
            p.arguments = ["-nostdin", "-y", "-loglevel", "error"] + arguments
            p.standardOutput = FileHandle.nullDevice
            p.standardError = FileHandle.nullDevice
            do { try p.run() } catch { return false }
            p.waitUntilExit()
            return p.terminationStatus == 0
        }
        let partial = base.appendingPathExtension("part.mp4")
        let done = [["-c:a", "alac"], ["-c:a", "aac", "-b:a", "256k"]].contains { sound in
            let common = ["-i", source.path, "-map", "0:v:0", "-map", "0:a:0?", "-c:v", "copy"] + sound
            // HEVC must be tagged hvc1 for macOS to play it; the tag is refused for other codecs.
            return run(common + ["-tag:v", "hvc1", partial.path]) || run(common + [partial.path])
        }
        guard done, (try? fm.moveItem(at: partial, to: out)) != nil else {
            try? fm.removeItem(at: partial)
            return nil
        }
        _ = run(["-i", source.path, "-map", "0:s:0", base.appendingPathExtension("srt").path])
        return out
    }

    static func projectionName(_ p: Int32) -> String {
        ["360°", "180°", "fisheye", "flat screen"][Int(max(0, min(3, p)))]
    }

    static func stereoName(_ s: Int32) -> String {
        ["mono", "side by side", "top/bottom"][Int(max(0, min(2, s)))]
    }
}

private func withOptionalCString<R>(_ s: String?, _ body: (UnsafePointer<CChar>?) -> R) -> R {
    guard let s else { return body(nil) }
    return s.withCString { body($0) }
}

/// YUV → RGB conversion constants (must match `YUVParams` in Shaders.swift).
struct YUVParams {
    var rCoeffs: SIMD4<Float>
    var gCoeffs: SIMD4<Float>
    var bCoeffs: SIMD4<Float>
    /// x: luma offset, y: luma scale, z: chroma scale (video range by default).
    var range: SIMD4<Float>

    static func matrix(kr: Float, kb: Float) -> YUVParams {
        let kg = 1 - kr - kb
        return YUVParams(
            rCoeffs: SIMD4(0, 0, 2 - 2 * kr, 0),
            gCoeffs: SIMD4(0, -(2 - 2 * kb) * kb / kg, -(2 - 2 * kr) * kr / kg, 0),
            bCoeffs: SIMD4(0, 2 - 2 * kb, 0, 0),
            range: SIMD4(16.0 / 255, 255.0 / 219, 255.0 / 224, 0))
    }

    static let bt709Video = matrix(kr: 0.2126, kb: 0.0722)
    static let bt2020Video = matrix(kr: 0.2627, kb: 0.0593)
    static let bt601Video = matrix(kr: 0.299, kb: 0.114)

    var fullRange: YUVParams {
        var p = self
        p.range = SIMD4(0, 1, 1, range.w)
        return p
    }

    /// Picks the matrix from the track's YCbCr matrix tag (BT.709 if untagged), and marks HDR
    /// tracks (PQ or HLG transfer) so the conversion tone-maps them (`range.w`).
    static func from(description: CMFormatDescription?) -> YUVParams {
        guard let d = description else { return bt709Video }
        let m = CMFormatDescriptionGetExtension(d, extensionKey: kCMFormatDescriptionExtension_YCbCrMatrix) as? String
        var p = m == (kCMFormatDescriptionYCbCrMatrix_ITU_R_2020 as String) ? bt2020Video
            : m == (kCMFormatDescriptionYCbCrMatrix_ITU_R_601_4 as String) ? bt601Video : bt709Video
        let transfer = CMFormatDescriptionGetExtension(d, extensionKey: kCMFormatDescriptionExtension_TransferFunction) as? String
        if transfer == (kCMFormatDescriptionTransferFunction_SMPTE_ST_2084_PQ as String) { p.range.w = 1 }
        if transfer == (kCMFormatDescriptionTransferFunction_ITU_R_2100_HLG as String) { p.range.w = 2 }
        return p
    }

    /// True for an HDR track.
    var isHDR: Bool { range.w > 0.5 }
}

/// Receives the text of a video's own subtitle tracks from AVFoundation (on the main queue).
private final class LegibleReceiver: NSObject, AVPlayerItemLegibleOutputPushDelegate, @unchecked Sendable {
    private let handler: @MainActor (String) -> Void
    init(_ handler: @escaping @MainActor (String) -> Void) { self.handler = handler }

    func legibleOutput(_ output: AVPlayerItemLegibleOutput, didOutputAttributedStrings strings: [NSAttributedString],
                       nativeSampleBuffers nativeSamples: [Any], forItemTime itemTime: CMTime) {
        let text = strings.map(\.string).joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        MainActor.assumeIsolated { handler(text) }
    }
}

/// One subtitle of an .srt file.
struct SubtitleCue {
    var start: Double
    var end: Double
    var text: String

    /// Parses SubRip text: blocks of a number, "00:00:01,000 --> 00:00:04,000" and lines of text.
    static func parse(srt: String) -> [SubtitleCue] {
        func seconds(_ s: Substring) -> Double? {
            let parts = s.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".").split(separator: ":")
            guard parts.count == 3, let h = Double(parts[0]), let m = Double(parts[1]), let sec = Double(parts[2].prefix(6)) else { return nil }
            return h * 3600 + m * 60 + sec
        }
        var cues: [SubtitleCue] = []
        let lines = srt.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\u{FEFF}", with: "").split(separator: "\n", omittingEmptySubsequences: false)
        var i = 0
        while i < lines.count {
            guard let arrow = lines[i].range(of: "-->"), let start = seconds(lines[i][..<arrow.lowerBound]),
                  let end = seconds(lines[i][arrow.upperBound...]) else {
                i += 1
                continue
            }
            i += 1
            var text: [String] = []
            while i < lines.count, !lines[i].trimmingCharacters(in: .whitespaces).isEmpty {
                // Styling tags (<i>, {\an8}) are dropped.
                text.append(lines[i].replacingOccurrences(of: "<[^>]+>|\\{[^}]+\\}", with: "", options: .regularExpression))
                i += 1
            }
            if !text.isEmpty { cues.append(SubtitleCue(start: start, end: end, text: text.joined(separator: "\n"))) }
        }
        return cues
    }
}
