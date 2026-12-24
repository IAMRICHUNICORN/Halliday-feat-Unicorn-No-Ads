// "Side comfort": looking well to one side of a 3D video, with the eyes or the head, both eyes
// are given the left picture, so what was seen double is seen once. Looking back brings 3D again.
// Lens edges and a 180° pair's weak sides are what make it double there.
// "Soft edges", the other way: nothing switches with time or with where one looks, so nothing
// can jerk. The sides of the video itself are flat, its middle is 3D, with a ramp between.
// Pure (no AppKit), so `tools/test-side-comfort.sh` runs it.

struct SideComfort {
    /// The choices of the player's list.
    enum Mode: String, CaseIterable {
        case off, blink, hold, soft, switching
        var label: String {
            switch self {
            case .off: "Off"
            case .blink: "Blink"
            case .hold: "Blink + hold"
            case .soft: "Soft edges"
            case .switching: "Automatic"
            }
        }
    }
    /// "Blink + hold": flat stays flat until three blinks within this many seconds.
    static let quick = 1.5
    /// "Soft edges": degrees to either side of the video's middle where the ramp begins and
    /// where it is flat (repeated in the shader).
    static let softFrom = 45.0, softTo = 65.0
    /// What the renderer is given for "Soft edges" in place of a share from 0 to 1.
    static let softEdges = -1.0
    /// Degrees of the eyes from straight ahead in the head: flat past the first, 3D again
    /// within the second.
    static let eyesOut = 22.0, eyesBack = 16.0
    /// Degrees of the look (head and eyes) from the video's straight ahead, likewise.
    static let lookOut = 38.0, lookBack = 30.0
    /// A look shorter than this is noise. Kept short so the change falls while the eyes (or the
    /// head) are still moving, where it is not seen: a slow fade after they had landed was.
    static let dwell = 0.03
    /// Seconds from 3D to flat and back.
    static let fade = 0.05
    /// How long the last eye reading stands in during a blink.
    static let blink = 0.3

    // "At a blink" (`masked`): the same angles, but the change is made only while the eyes are
    // closed, so the wearer chooses the moment: look aside, nothing happens; blink, it changes.
    /// No eye reading for this long, after there were some: the eyes are closed. (Blinks
    /// measured at 0.13 to 0.25 s, readings 8 ms apart.) Longer than `longest`: not a blink.
    static let closed = 0.06, longest = 1.0

    var masked = false
    /// With `masked`: a blink aside makes it flat, only three quick blinks bring 3D back.
    var hold = false
    private var blinks: [Double] = []
    /// Three blinks have just let go of a held 2D: the choice goes back to "Blink".
    private(set) var released = false
    private var blinked = false

    /// 0: 3D as the video is; 1: both eyes see the left picture.
    private(set) var flatten = 0.0
    private(set) var flat = false
    private var pending: Double?
    private var last: Double?
    private var eyes = 0.0, eyesAt = -1.0

    /// Once a frame. `eyeYaw`: a new reading of the eyes against the head, or nil. `lookYaw`:
    /// the look against the video's straight ahead, given the eyes' yaw as this takes it to be.
    mutating func tick(now: Double, eyeYaw: Double?, lookYaw: (Double) -> Double) -> Double {
        if let eyeYaw { (eyes, eyesAt) = (eyeYaw, now) }
        if masked { return tickMasked(now: now, lookYaw: lookYaw) }
        let held = now - eyesAt <= Self.blink && eyesAt >= 0 ? eyes : 0
        let side = abs(held), look = abs(lookYaw(held))
        let wanted = flat ? !(side < Self.eyesBack && look < Self.lookBack) : side > Self.eyesOut || look > Self.lookOut
        if wanted == flat {
            pending = nil
        } else if let since = pending {
            if now - since >= Self.dwell { (flat, pending) = (wanted, nil) }
        } else {
            pending = now
        }
        let step = last.map { max(0, min(now - $0, 0.1)) / Self.fade } ?? 0
        last = now
        flatten = flat ? min(1, flatten + step) : max(0, flatten - step)
        return flatten
    }

    private mutating func tickMasked(now: Double, lookYaw: (Double) -> Double) -> Double {
        let gap = eyesAt >= 0 ? now - eyesAt : -1
        guard gap >= Self.closed, gap <= Self.longest else {
            if gap >= 0, gap < Self.closed { blinked = false }
            return flatten
        }
        // Once a blink, by where the eyes were as they closed.
        guard !blinked else { return flatten }
        blinked = true
        let side = abs(eyes), look = abs(lookYaw(eyes))
        if hold {
            blinks = blinks.filter { now - $0 < Self.quick } + [now]
            if flat, blinks.count >= 3 {
                (flat, blinks, released) = (false, [], true)
            } else if !flat, side > Self.eyesOut || look > Self.lookOut {
                (flat, blinks) = (true, [])
            }
            flatten = flat ? 1 : 0
            return flatten
        }
        flat = flat ? !(side < Self.eyesBack && look < Self.lookBack) : side > Self.eyesOut || look > Self.lookOut
        flatten = flat ? 1 : 0
        return flatten
    }
}
