// What "Calibrate eyes" draws in the headset (a dot, a line of text, then a ring that follows
// the eyes), and the driving of `EyeCalibrationRun` from the headset's readings. The panels are
// fixed to the head and take no pointer.

import AppKit
import CHallidayCore
import simd

@MainActor
private final class EyePanel: VRPanel {
    enum Content: Equatable {
        case dot(collecting: Bool)
        case ring
        case text(String)
    }

    var content = Content.ring { didSet { if content != oldValue { setNeedsDisplay() } } }

    init(renderer: Renderer, size: CGSize) {
        super.init(renderer: renderer, size: size, surface: .zero)
        setNeedsDisplay()
    }

    override func draw(in ctx: CGContext) {
        let mid = CGPoint(x: size.width / 2, y: size.height / 2)
        func circle(_ r: CGFloat) -> CGRect { CGRect(x: mid.x - r, y: mid.y - r, width: 2 * r, height: 2 * r) }
        switch content {
        case let .dot(collecting):
            ctx.setFillColor(NSColor(white: 0, alpha: 0.75).cgColor)
            ctx.fillEllipse(in: circle(28))
            ctx.setStrokeColor((collecting ? NightGlass.accent : NightGlass.secondary).cgColor)
            ctx.setLineWidth(3)
            ctx.strokeEllipse(in: circle(collecting ? 14 : 22))
            ctx.setFillColor(NSColor.white.cgColor)
            ctx.fillEllipse(in: circle(5))
        case .ring:
            ctx.setStrokeColor(NSColor(white: 0, alpha: 0.6).cgColor)
            ctx.setLineWidth(7)
            ctx.strokeEllipse(in: circle(18))
            ctx.setStrokeColor(NightGlass.accent.cgColor)
            ctx.setLineWidth(3)
            ctx.strokeEllipse(in: circle(18))
        case let .text(text):
            let textSize = NightGlass.textSize(text, style: .label, weight: .medium)
            let width = min(size.width, textSize.width + 44)
            let pill = CGRect(x: mid.x - width / 2, y: mid.y - 27, width: width, height: 54)
            NightGlass.fill(ctx, pill, radius: 27, color: NightGlass.solidGlass.withAlphaComponent(0.9))
            NightGlass.drawText(text, at: CGPoint(x: pill.minX + 22, y: mid.y - textSize.height / 2), style: .label,
                                weight: .medium, width: width - 44)
        }
    }
}

@MainActor
final class EyeCalibrationScreen {
    private static let distance: Float = 1.5

    private let headset: Headset
    private let dot: EyePanel, ring: EyePanel, message: EyePanel
    private var run: EyeCalibrationRun
    private var seen: UInt32
    private var look: GazeDirection?
    private(set) var finished = false

    init(renderer: Renderer, headset: Headset) {
        self.headset = headset
        dot = EyePanel(renderer: renderer, size: CGSize(width: 64, height: 64))
        ring = EyePanel(renderer: renderer, size: CGSize(width: 48, height: 48))
        message = EyePanel(renderer: renderer, size: CGSize(width: 900, height: 60))
        headset.setGaze(true)
        seen = headset.gaze?.count ?? 0
        run = EyeCalibrationRun(now: CACurrentMediaTime(), fit: Self.fit, apply: Self.apply)
    }

    func end() {
        headset.setGaze(false)
        for panel in [dot, ring, message] { panel.isShown = false }
        finished = true
    }

    /// Once a frame: reads the eyes, moves the run on and places what is shown.
    func update(head: HeadPose) {
        var fresh: GazeDirection?
        if let read = headset.gaze, read.count != seen {
            seen = read.count
            fresh = GazeDirection(yaw: read.yaw, pitch: read.pitch)
        }
        let before = run.phase
        run.tick(now: CACurrentMediaTime(), look: fresh)
        if before != run.phase, case let .result(error, kept) = run.phase {
            if kept, let c = run.coefficients { EyeCalibrationStore(defaults: .standard).save(c, error: error) }
            log(String(format: "[eyes] calibration: %.1f deg at the check dots, %@", error, kept ? "kept" : "not kept"))
        }
        switch run.phase {
        case let .dot(index, collecting):
            dot.content = .dot(collecting: collecting)
            show(dot, at: run.target!, head: head)
            ring.isShown = false
            message.content = .text("Keep your head still and look at the dot · \(index + 1) of \(EyeCalibrationRun.targets.count)")
            show(message, at: GazeDirection(yaw: 0, pitch: -23), head: head)
        case let .result(error, kept):
            dot.content = .dot(collecting: false)
            show(dot, at: GazeDirection(yaw: 0, pitch: 0), head: head)
            if let fresh, let c = run.coefficients {
                let now = Self.apply(c, fresh)
                let last = look ?? now
                look = GazeDirection(yaw: last.yaw + (now.yaw - last.yaw) * 0.12, pitch: last.pitch + (now.pitch - last.pitch) * 0.12)
            }
            if let look {
                ring.content = .ring
                show(ring, at: look, head: head)
            }
            let line = kept
                ? String(format: "Calibrated: %.1f° off on average. The ring follows your eyes. Esc closes.", error)
                : String(format: "%.1f° off on average, not kept. Refit the headset and try again. Esc closes.", error)
            message.content = .text(line)
            show(message, at: GazeDirection(yaw: 0, pitch: -12), head: head)
        case .noEyes:
            dot.isShown = false
            ring.isShown = false
            message.content = .text("The eyes could not be read. Refit the headset and try again. Esc closes.")
            show(message, at: GazeDirection(yaw: 0, pitch: 0), head: head)
        case .done:
            end()
        }
    }

    var layers: [QuadLayer] {
        [message, dot, ring].filter(\.isVisible).map { panel in
            panel.layer.tier = 3
            return panel.layer
        }
    }

    private func show(_ panel: EyePanel, at direction: GazeDirection, head: HeadPose) {
        let yaw = Float(direction.yaw * .pi / 180), pitch = Float(direction.pitch * .pi / 180)
        let turn = simd_quatf(angle: yaw, axis: [0, 1, 0]) * simd_quatf(angle: pitch, axis: [1, 0, 0])
        let orientation = head.orientation * turn
        panel.place(center: head.position + orientation.act(SIMD3(0, 0, -Self.distance)), orientation: orientation, distance: Self.distance)
        panel.isShown = true
    }

    nonisolated private static func fit(_ samples: [(reported: GazeDirection, target: GazeDirection)]) -> [Double]? {
        let flat = samples.flatMap { [$0.reported.yaw, $0.reported.pitch, $0.target.yaw, $0.target.pitch] }
        var out = [Double](repeating: 0, count: 12)
        return halliday_gaze_fit(flat, UInt32(samples.count), &out) ? out : nil
    }

    nonisolated private static func apply(_ coefficients: [Double], _ look: GazeDirection) -> GazeDirection {
        var yaw = look.yaw, pitch = look.pitch
        halliday_gaze_apply(coefficients, &yaw, &pitch)
        return GazeDirection(yaw: yaw, pitch: pitch)
    }
}

/// "Measure IPD": one line in the headset with the measured distance and the dial's, updated
/// as the dial is turned.
@MainActor
final class IPDScreen {
    private static let distance: Float = 1.5

    private let headset: Headset
    private let dot: EyePanel, message: EyePanel
    private var measure = IPDMeasure()
    private var seen: UInt32
    private var logged = 0.0
    private(set) var finished = false

    init(renderer: Renderer, headset: Headset) {
        self.headset = headset
        dot = EyePanel(renderer: renderer, size: CGSize(width: 64, height: 64))
        message = EyePanel(renderer: renderer, size: CGSize(width: 900, height: 60))
        headset.setGaze(true)
        seen = headset.eyeDistance?.count ?? 0
        dot.content = .dot(collecting: false)
    }

    func end() {
        headset.setGaze(false)
        for panel in [dot, message] { panel.isShown = false }
        finished = true
    }

    func update(head: HeadPose) {
        let now = CACurrentMediaTime()
        if let read = headset.eyeDistance, read.count != seen {
            seen = read.count
            measure.add(read.mm, now: now)
        }
        let dial = headset.status?.ipdMm ?? 0
        let state = measure.state(dial: dial, now: now)
        let line = switch state {
        case .waiting: "Look at the dot and keep still · reading your eyes. Esc closes."
        case let .implausible(mm): String(format: "The reading (%.1f mm) cannot be right. Refit the headset. Esc closes.", mm)
        case let .turn(mm, to): String(format: "Eyes %.1f mm · dial %d mm. Turn the dial to %d.", mm, dial, to)
        case let .matched(mm): String(format: "OK: dial %d mm matches your eyes (%.1f mm). Esc closes.", dial, mm)
        }
        if now - logged > 2, let mm = measure.value(now: now) {
            logged = now
            log(String(format: "[eyes] distance %.1f mm, dial %d mm", mm, dial))
        }
        message.content = .text(line)
        place(dot, pitch: 0, head: head)
        place(message, pitch: -12, head: head)
    }

    var layers: [QuadLayer] {
        [message, dot].filter(\.isVisible).map { panel in
            panel.layer.tier = 3
            return panel.layer
        }
    }

    private func place(_ panel: EyePanel, pitch: Double, head: HeadPose) {
        let orientation = head.orientation * simd_quatf(angle: Float(pitch * .pi / 180), axis: [1, 0, 0])
        panel.place(center: head.position + orientation.act(SIMD3(0, 0, -Self.distance)), orientation: orientation, distance: Self.distance)
        panel.isShown = true
    }
}

/// "Side comfort" while a 3D video plays: the eyes are read (when calibrated) and the video
/// goes flat for a look to the side.
@MainActor
final class SideComfortDriver {
    private var comfort = SideComfort()
    private var held = false
    /// 2D was just held, or let go.
    var onHold: ((Bool) -> Void)?
    private var seen: UInt32 = 0
    private var reading = false

    /// Lets a held 2D go.
    func reset() { (comfort, held) = (SideComfort(), false) }

    func update(renderer: Renderer, headset: Headset?, head: HeadPose) {
        let sphere = renderer.videoSphere
        guard Settings.shared.sideComfort, let sphere, sphere.stereo != 0 else {
            stop(headset)
            (comfort, held) = (SideComfort(), false)
            renderer.videoFlatten = 0
            return
        }
        if Settings.shared.sideComfortSoft {
            stop(headset)
            (comfort, held) = (SideComfort(), false)
            renderer.videoFlatten = Float(SideComfort.softEdges)
            return
        }
        let fit = EyeCalibrationStore(defaults: .standard).coefficients
        var eyeYaw: Double?
        var eyePitch = 0.0
        if let headset, let fit {
            headset.setGaze(true)
            reading = true
            if let read = headset.gaze, read.count != seen {
                seen = read.count
                var yaw = read.yaw, pitch = read.pitch
                halliday_gaze_apply(fit, &yaw, &pitch)
                (eyeYaw, eyePitch) = (yaw, pitch)
            }
        }
        let masked = Settings.shared.sideComfortMasked
        // Another choice starts afresh: nothing stays held from before.
        if comfort.masked != masked { (comfort, held) = (SideComfort(), false) }
        comfort.masked = masked
        let flatten = comfort.tick(now: CACurrentMediaTime(), eyeYaw: eyeYaw) { eyes in
            // Where the look falls in the video, as the shader turns it.
            let yaw = Float(eyes * .pi / 180), pitch = Float(eyePitch * .pi / 180)
            let ahead = SIMD3<Float>(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))
            let v = sphere.tilt.act(sphere.orientation.inverse.act(head.orientation.act(ahead)))
            return Double(atan2(v.x, -v.z)) * 180 / .pi
        }
        renderer.videoFlatten = Float(flatten)
        if comfort.held != held {
            held = comfort.held
            onHold?(held)
        }
    }

    private func stop(_ headset: Headset?) {
        if reading { headset?.setGaze(false) }
        reading = false
    }
}
