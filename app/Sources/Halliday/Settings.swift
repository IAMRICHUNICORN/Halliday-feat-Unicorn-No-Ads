// Halliday's settings (ROADMAP W11 B.5, D.1), kept in UserDefaults between runs.

import Foundation

@MainActor
final class Settings {
    static let shared = Settings(defaults: .standard)
    private let defaults: UserDefaults
    /// Called after any setting changes.
    var onChange: (() -> Void)?
    /// Crop changes only renegotiate the next game camera; they must not reanchor the VR UI.
    var onGameCropChange: (() -> Void)?
    /// HUD visibility changes never reanchor panels or renegotiate game cameras.
    var onGamePerformanceHUDChange: (() -> Void)?
    /// Counts the changes: the companion re-renders its settings only when it moved.
    private(set) var revision = 0
    private func changed() {
        revision &+= 1
        onChange?()
    }

    /// How the space behaves around the user.
    enum Mode: String, CaseIterable {
        /// Stationary: panels and dock are arranged around where the user is; recentering brings
        /// everything back in front. The default.
        case seated
        /// Panels stay where they are in the room and the user moves among them.
        case roomScale

        var label: String { self == .seated ? "Seated" : "Room-scale" }
    }

    var mode: Mode {
        didSet { defaults.set(mode.rawValue, forKey: "mode"); changed() }
    }

    /// Distance of the arc of panels from the user, in meters.
    static let panelDistanceRange: ClosedRange<Float> = 0.8...3.0
    var panelDistance: Float {
        didSet { defaults.set(panelDistance, forKey: "panelDistance"); changed() }
    }

    /// How much the environment is dimmed around the panels (0 none … 0.9).
    /// Nothing around what is watched: the place is black and passthrough isn't shown.
    var blackBackground: Bool {
        didSet { defaults.set(blackBackground, forKey: "blackBackground"); changed() }
    }
    static let dimmingRange: ClosedRange<Float> = 0...0.9
    var dimming: Float {
        didSet { defaults.set(dimming, forKey: "dimming"); changed() }
    }

    /// Mouse pointer speed in VR (1 = as built; 0.4 … 2.5).
    static let pointerSpeedRange: ClosedRange<Float> = 0.4...2.5
    var pointerSpeed: Float {
        didSet { defaults.set(pointerSpeed, forKey: "pointerSpeed"); changed() }
    }

    /// The video player's "Sharp": a video around the viewer enlarged with a bicubic filter
    /// (`sharp_video` in the scene shader).
    var sharpVideo: Bool {
        didSet { defaults.set(sharpVideo, forKey: "sharpVideo"); changed() }
    }
    /// The video player's "Direct": a video around the viewer sampled by the lens pass itself
    /// (`DirectVideoPolicy`). A trial, off until chosen.
    var directVideo: Bool {
        didSet { defaults.set(directVideo, forKey: "directVideo"); changed() }
    }
    /// "One download": FFmpeg plays a stream's sound from the picture's own segments.
    var streamDirectSound: Bool {
        didSet { defaults.set(streamDirectSound, forKey: "streamDirectSound"); changed() }
    }
    /// A stream's sound comes from its quality of this picture height (StreamSound.swift);
    /// 1440 at every start, the lowest one with the best sound.
    var streamSoundHeight = 1440 {  // StreamSound.height
        didSet { changed() }
    }
    /// The video player's "Side comfort" (SideComfort.swift).
    var sideComfort: Bool {
        didSet { defaults.set(sideComfort, forKey: "sideComfort"); changed() }
    }
    /// Side comfort's way: soft edges (fixed in the video), or switching by where one looks.
    var sideComfortSoft: Bool {
        didSet { defaults.set(sideComfortSoft, forKey: "sideComfortSoft"); changed() }
    }
    /// A page's full screen covers the browser's window (page-fullscreen.js) instead of
    /// WebKit's own window, which the headset doesn't show. Off until tried.
    var pageFullscreenInWindow: Bool {
        didSet { defaults.set(pageFullscreenInWindow, forKey: "pageFullscreenInWindow"); changed() }
    }
    /// Side comfort switching only where it is not seen (a blink, a fast movement).
    var sideComfortMasked: Bool {
        didSet { defaults.set(sideComfortMasked, forKey: "sideComfortMasked"); changed() }
    }
    /// The video player's "Smooth" (SmoothClock.swift).
    var smoothVideo: Bool {
        didSet { defaults.set(smoothVideo, forKey: "smoothVideo"); changed() }
    }

    /// The browser blocks ads and trackers (AdBlocker).
    var adBlock: Bool {
        didSet { defaults.set(adBlock, forKey: "adBlock"); changed(); adBlockChanged?() }
    }
    var adBlockChanged: (() -> Void)?
    /// The lists' scriptlets on every site (YouTube's run whenever ads are blocked).
    var adSiteScripts: Bool {
        didSet { defaults.set(adSiteScripts, forKey: "adSiteScripts"); changed(); adBlockChanged?() }
    }
    /// The browser bar offers "Download" for a page's video.
    var videoDownloadButton: Bool {
        didSet { defaults.set(videoDownloadButton, forKey: "videoDownloadButton"); changed() }
    }
    /// Windows that pages open by themselves are blocked while ads are.
    var adBlockPopups: Bool {
        didSet { defaults.set(adBlockPopups, forKey: "adBlockPopups"); changed() }
    }
    /// Sites whose own VR button opens Halliday's player (the browser's own settings).
    var ownPlayerSites: [String] {
        didSet { defaults.set(ownPlayerSites, forKey: "ownPlayerSites"); changed() }
    }
    /// Sites the user let show their ads (the browser's own settings).
    var adAllowedSites: [String] {
        didSet { defaults.set(adAllowedSites, forKey: "adAllowedSites"); changed(); adBlockChanged?() }
    }

    /// Pages see an Apple Vision Pro (WebXR sites offer their VR features) or a plain Mac.
    var visionIdentity: Bool {
        didSet { defaults.set(visionIdentity, forKey: "visionIdentity"); changed() }
    }

    /// Browser windows drawn from their own layers (PagePicture.swift): smoother as the head
    /// moves, but pages flashed black while scrolling and loading. Off: captured from the screen.
    var drawPages: Bool {
        didSet { defaults.set(drawPages, forKey: "drawPages"); changed() }
    }

    /// The browser's home page; empty for Halliday's start page (bookmarks and recent pages).
    var homePage: String {
        didSet { defaults.set(homePage, forKey: "homePage"); changed() }
    }

    /// The virtual keyboard opens by itself when a Halliday text field is focused.
    var keyboardAuto: Bool {
        didSet { defaults.set(keyboardAuto, forKey: "keyboardAuto"); changed() }
    }

    /// On the headset, the Mac's own keyboard types into Halliday: a text field chosen there
    /// (the address bar, Notes, the launcher's search, a page of the browser) takes the Mac's
    /// keys, Halliday becoming the active app for it. Off, the headset's window never takes
    /// the keyboard and the Mac's keys stay with whatever app has them.
    var trackpadGestures: Bool {
        didSet { defaults.set(trackpadGestures, forKey: "trackpadGestures"); changed() }
    }
    var macKeyboardInHeadset: Bool {
        didSet { defaults.set(macKeyboardInHeadset, forKey: "macKeyboardInHeadset"); changed() }
    }

    /// The place the user stands in (see Environments).
    var environment: String {
        didSet { defaults.set(environment, forKey: "environment"); changed() }
    }

    /// Reduce motion: panels fade without growing, and nothing glides from place to place.
    var reduceMotion: Bool {
        didSet { defaults.set(reduceMotion, forKey: "reduceMotion"); changed() }
    }

    /// Volume of the interface sounds (0 off … 1).
    var soundVolume: Float {
        didSet { defaults.set(soundVolume, forKey: "soundVolume"); changed() }
    }

    /// Halliday's master volume (0 … 1, a fifth at every start): videos, Quest apps and
    /// the interface sounds all play at it. It is Halliday's own, so it also works on outputs
    /// the Mac can't turn down (the headset's sound over DisplayPort plays at full); there the
    /// Mac's volume keys change it.
    var volume: Float {
        didSet { defaults.set(volume, forKey: "volume"); changed() }
    }
    /// The browser pages' volume, apart from `volume`: full at every start, the pages' own level.
    var browserVolume: Float = 1 {
        didSet { changed() }
    }

    /// Relay other apps' system audio into the headset while a VR game is active.
    /// The system's default output and microphone are never changed.
    var gameSystemAudio: Bool {
        didSet { defaults.set(gameSystemAudio, forKey: "gameSystemAudio"); changed() }
    }

    /// Keep the prior exposure-clock path available as an immediate rollback.
    /// Makes up for the controllers' reports coming only 66 times a second over the Mac's
    /// Bluetooth: the turn between two reports follows a curve, and what the cameras see of a
    /// controller's orientation is taken at once after a fast swing. Off for a link fast
    /// enough to need neither.
    var senseMotionCompensation: Bool {
        didSet { defaults.set(senseMotionCompensation, forKey: "senseMotionCompensation"); changed() }
    }
    var senseLEDFeedback: Bool {
        didSet { defaults.set(senseLEDFeedback, forKey: "senseLEDFeedback"); changed() }
    }

    /// Zero retains the Mac's current mode until the user chooses 90 or 120 Hz.
    /// Persist only after a physical mode change has actually been verified.
    var headsetRefreshHz: Int {
        didSet { defaults.set(headsetRefreshHz, forKey: "headsetRefreshHz") }
    }

    /// The headset's panel brightness (0.1 … 1, full until the user sets it): the headset's own
    /// command, as Monado and GAV send it.
    static let brightnessRange: ClosedRange<Float> = 0.1...1
    var brightness: Float {
        didSet { defaults.set(brightness, forKey: "brightness"); changed() }
    }

    /// Pixels across one eye for WebXR pages (the render size they are offered; a page may ask
    /// for more or less). Larger is sharper and costs the page more.
    static let vrPageSizes = [1080, 1440, 1800, 2160]
    var vrPageEye: Int {
        didSet { defaults.set(vrPageEye, forKey: "vrPageEye"); changed() }
    }

    /// Non-interactive, head-locked game performance instrument; off by default.
    var gamePerformanceHUD: Bool {
        didSet {
            defaults.set(gamePerformanceHUD, forKey: "gamePerformanceHUD")
            if let onGamePerformanceHUDChange { revision &+= 1; onGamePerformanceHUDChange() } else { changed() }
        }
    }

    /// FSR 1 processes game frames before the headset's lens correction.
    var gameFSREnabled: Bool {
        didSet { defaults.set(gameFSREnabled, forKey: "gameFSREnabled"); changed() }
    }
    var gameCropEnabled: Bool {
        didSet { defaults.set(gameCropEnabled, forKey: "gameCropEnabled"); notifyGameCropChange() }
    }
    static let gameCropRange: ClosedRange<Float> = 0.5...1
    var gameCropHorizontal: Float {
        didSet {
            gameCropHorizontal = Self.validGameCrop(gameCropHorizontal, fallback: 0.85)
            defaults.set(gameCropHorizontal, forKey: "gameCropHorizontal")
            notifyGameCropChange()
        }
    }
    var gameCropVertical: Float {
        didSet {
            gameCropVertical = Self.validGameCrop(gameCropVertical, fallback: 0.90)
            defaults.set(gameCropVertical, forKey: "gameCropVertical")
            notifyGameCropChange()
        }
    }
    static func validGameCrop(_ value: Float, fallback: Float) -> Float {
        value.isFinite ? min(max(value, gameCropRange.lowerBound), gameCropRange.upperBound) : fallback
    }
    private func notifyGameCropChange() {
        if let onGameCropChange { revision &+= 1; onGameCropChange() } else { changed() }
    }

    /// RCAS sharpening is independent of FSR upscaling and is off by default.
    var gameSharpeningEnabled: Bool {
        didSet { defaults.set(gameSharpeningEnabled, forKey: "gameSharpeningEnabled"); changed() }
    }

    /// Auto is resolved by the live producer, never persisted as an On/Off decision.
    var gameHalfFrameRateMode: GameHalfFrameRateMode {
        didSet {
            defaults.set(gameHalfFrameRateMode.rawValue, forKey: "gameHalfFrameRateMode")
            // Preserve the old preference for rollback to a pre-Auto build.
            defaults.set(gameHalfFrameRateMode == .on, forKey: "gameHalfFrameRate")
            changed()
        }
    }
    /// Compatibility for older command-line fixtures and callers. New UI uses the mode.
    var gameHalfFrameRate: Bool {
        get { gameHalfFrameRateMode == .on }
        set { gameHalfFrameRateMode = newValue ? .on : .off }
    }

    /// Optional in-between game frames, used only while the producer is at half rate.
    var gameSpacewarpEnabled: Bool {
        didSet { defaults.set(gameSpacewarpEnabled, forKey: "gameSpacewarpEnabled"); changed() }
    }
    /// Initial cadence, before Auto has observed an active producer. Framegen being armed
    /// must not override Auto or a deliberate Off selection.
    var effectiveGameHalfFrameRate: Bool { gameHalfFrameRateMode == .on }

    enum NativeOpenXRBackend: String, CaseIterable, Identifiable, Sendable {
        case halliday = "halliday"
        var id: String { rawValue }
        var title: String { "Halliday" }
    }

    /// Native games use Halliday's source-built runtime.
    var nativeOpenXRBackend: NativeOpenXRBackend {
        didSet { defaults.set(nativeOpenXRBackend.rawValue, forKey: "nativeOpenXRBackend"); changed() }
    }

    /// Turning the effect off leaves the chosen cadence in place for live switching.
    func setGameSpacewarp(_ enabled: Bool) {
        if enabled, gameHalfFrameRateMode == .off { gameHalfFrameRateMode = .on }
        if gameSpacewarpEnabled != enabled { gameSpacewarpEnabled = enabled }
    }

    /// Percentage of the full game image rendered by the game, in five-percent steps.
    static let gameRenderPercentRange = 50...100
    var gameRenderPercent: Int {
        didSet {
            gameRenderPercent = Self.validGameRenderPercent(gameRenderPercent)
            defaults.set(gameRenderPercent, forKey: "gameRenderPercent")
            changed()
        }
    }

    static let gameSharpnessRange: ClosedRange<Float> = 0...1
    var gameSharpness: Float {
        didSet {
            gameSharpness = Self.validGameSharpness(gameSharpness)
            defaults.set(gameSharpness, forKey: "gameSharpness")
            changed()
        }
    }

    static func validGameRenderPercent(_ percent: Int) -> Int {
        let bounded = min(max(percent, gameRenderPercentRange.lowerBound), gameRenderPercentRange.upperBound)
        return Int((Double(bounded) / 5).rounded()) * 5
    }

    static func validGameSharpness(_ sharpness: Float) -> Float {
        sharpness.isFinite ? min(max(sharpness, 0), 1) : 0.3
    }

    /// Explicit old command-line flags retain precedence over a persisted new mode. Reading
    /// either preference never writes a migration or clobbers unrelated user settings.
    static func storedHalfFrameRateMode(_ defaults: UserDefaults) -> GameHalfFrameRateMode {
        let arguments = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
        if let value = arguments["gameHalfFrameRateMode"] as? String,
           let mode = GameHalfFrameRateMode(rawValue: value) { return mode }
        if arguments["gameHalfFrameRate"] != nil {
            return defaults.bool(forKey: "gameHalfFrameRate") ? .on : .off
        }
        if let saved = defaults.string(forKey: "gameHalfFrameRateMode"),
           let mode = GameHalfFrameRateMode(rawValue: saved) { return mode }
        // Old versions ORed both switches. Retain their effective cadence when no new
        // choice exists; once Off is explicitly saved, Framegen cannot override it.
        return defaults.bool(forKey: "gameHalfFrameRate") || defaults.bool(forKey: "gameSpacewarpEnabled") ? .on : .off
    }

    /// The Windows panel's layout is remembered for each set of apps open together.
    var rememberLayouts: Bool {
        didSet { defaults.set(rememberLayouts, forKey: "rememberLayouts"); changed() }
    }

    init(defaults: UserDefaults) {
        self.defaults = defaults
        for key in ReleaseDefaults.keysToForget(applied: defaults.bool(forKey: ReleaseDefaults.marker)) {
            defaults.removeObject(forKey: key)
        }
        defaults.set(true, forKey: ReleaseDefaults.marker)
        senseLEDFeedback = defaults.object(forKey: "senseLEDFeedback") as? Bool ?? true
        senseMotionCompensation = defaults.object(forKey: "senseMotionCompensation") as? Bool ?? true
        gameFSREnabled = defaults.bool(forKey: "gameFSREnabled")
        gameCropEnabled = defaults.bool(forKey: "gameCropEnabled")
        gameCropHorizontal = Self.validGameCrop((defaults.object(forKey: "gameCropHorizontal") as? NSNumber)?.floatValue ?? 0.85, fallback: 0.85)
        gameCropVertical = Self.validGameCrop((defaults.object(forKey: "gameCropVertical") as? NSNumber)?.floatValue ?? 0.90, fallback: 0.90)
        gameSharpeningEnabled = defaults.bool(forKey: "gameSharpeningEnabled")
        gameHalfFrameRateMode = Self.storedHalfFrameRateMode(defaults)
        gameSpacewarpEnabled = defaults.bool(forKey: "gameSpacewarpEnabled")
        nativeOpenXRBackend = defaults.string(forKey: "nativeOpenXRBackend").flatMap(NativeOpenXRBackend.init(rawValue:)) ?? .halliday
        let renderPercent = defaults.object(forKey: "gameRenderPercent")
        gameRenderPercent = Self.validGameRenderPercent((renderPercent as? Int) ?? (renderPercent as? String).flatMap(Int.init) ?? 100)
        let sharpness = defaults.object(forKey: "gameSharpness")
        gameSharpness = Self.validGameSharpness((sharpness as? Float) ?? (sharpness as? String).flatMap(Float.init) ?? 0.3)
        rememberLayouts = defaults.object(forKey: "rememberLayouts") as? Bool ?? true
        vrPageEye = Self.vrPageSizes.contains(defaults.integer(forKey: "vrPageEye")) ? defaults.integer(forKey: "vrPageEye") : 1440
        reduceMotion = defaults.bool(forKey: "reduceMotion")
        brightness = min(max(defaults.object(forKey: "brightness") as? Float ?? 1, Self.brightnessRange.lowerBound), 1)
        volume = 0.2  // every start, whatever it was left at
        browserVolume = 1
        gameSystemAudio = defaults.object(forKey: "gameSystemAudio") as? Bool ?? true
        gamePerformanceHUD = defaults.object(forKey: "gamePerformanceHUD") as? Bool ?? false
        let savedRefresh = defaults.integer(forKey: "headsetRefreshHz")
        headsetRefreshHz = [90, 120].contains(savedRefresh) ? savedRefresh : 0
        soundVolume = min(max(defaults.object(forKey: "soundVolume") as? Float ?? 0.5, 0), 1)
        environment = defaults.string(forKey: "environment") ?? "dusk"
        pointerSpeed = min(max(defaults.object(forKey: "pointerSpeed") as? Float ?? 1, Self.pointerSpeedRange.lowerBound), Self.pointerSpeedRange.upperBound)
        visionIdentity = defaults.object(forKey: "visionIdentity") as? Bool ?? !CommandLine.arguments.contains("--desktop-identity")
        homePage = defaults.string(forKey: "homePage") ?? ""
        drawPages = defaults.bool(forKey: "drawPages")
        smoothVideo = defaults.bool(forKey: "smoothVideo")
        sharpVideo = defaults.bool(forKey: "sharpVideo")
        directVideo = defaults.object(forKey: "directVideo") as? Bool ?? true
        streamDirectSound = defaults.bool(forKey: "streamDirectSound")
        // The eyes' choice is kept as it was chosen; at a blink until one is.
        sideComfort = defaults.object(forKey: "sideComfort") as? Bool ?? SideComfort.onByDefault
        // On at every start: WebKit's own full screen slides the page off the view in VR.
        pageFullscreenInWindow = true
        sideComfortSoft = defaults.bool(forKey: "sideComfortSoft")
        sideComfortMasked = defaults.object(forKey: "sideComfortMasked") as? Bool ?? true
        adBlock = defaults.object(forKey: "adBlock") as? Bool ?? true
        adSiteScripts = defaults.object(forKey: "adSiteScripts") as? Bool ?? true
        adBlockPopups = defaults.object(forKey: "adBlockPopups") as? Bool ?? true
        videoDownloadButton = defaults.object(forKey: "videoDownloadButton") as? Bool ?? true
        adAllowedSites = defaults.stringArray(forKey: "adAllowedSites") ?? []
        ownPlayerSites = defaults.stringArray(forKey: "ownPlayerSites") ?? []
        keyboardAuto = defaults.bool(forKey: "keyboardAuto")
        trackpadGestures = defaults.object(forKey: "trackpadGestures") as? Bool ?? true
        macKeyboardInHeadset = defaults.object(forKey: "macKeyboardInHeadset") as? Bool ?? true
        mode = defaults.string(forKey: "mode").flatMap(Mode.init(rawValue:)) ?? .seated
        let d = defaults.object(forKey: "panelDistance") as? Float ?? 1.4
        panelDistance = min(max(d, Self.panelDistanceRange.lowerBound), Self.panelDistanceRange.upperBound)
        // On at every start, as the headset's first sight is; quick settings bring the place back.
        blackBackground = true
        dimming = min(max(defaults.object(forKey: "dimming") as? Float ?? 0, 0), Self.dimmingRange.upperBound)
    }
}
