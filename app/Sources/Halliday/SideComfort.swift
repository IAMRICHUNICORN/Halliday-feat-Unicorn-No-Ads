// "Side comfort": looking well to one side of a 3D video, with the eyes or the head, both eyes
// are given the left picture, so what was seen double is seen once. Looking back brings 3D again.
// Lens edges and a 180° pair's weak sides are what make it double there.
// "Soft edges", the other way: nothing switches with time or with where one looks, so nothing
// can jerk. The sides of the video itself are flat, its middle is 3D, with a ramp between.
// Pure (no AppKit), so `tools/test-side-comfort.sh` runs it.

struct SideComfort {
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

    // "At a blink" (`masked`): the same angles, but the change is made whole at a moment it
    // is not seen: the eyes closed, or the eyes or the head moving fast. With none in time, it
    // fades slowly.
    /// No eye reading for this long, after there were some: the eyes are closed. (Blinks
    /// measured at 0.13 to 0.25 s, readings 8 ms apart.)
    static let closed = 0.06
    /// Degrees a second over `window` that count as fast.
    static let fastEyes = 100.0, fastHead = 60.0, window = 0.05
    /// How long after a fast movement the change still hides in it.
    static let after = 0.08
    /// The longest wait for such a moment, and the fade without one.
    static let patience = 2.0, slowFade = 0.6

    var masked = false
    private var slow = false
    private var eyeTrack: [(at: Double, yaw: Double)] = []
    private var headTrack: [(at: Double, yaw: Double)] = []
    private var fastAt = -1.0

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
        if masked { return tickMasked(now: now, eyeYaw: eyeYaw, lookYaw: lookYaw) }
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

    private mutating func tickMasked(now: Double, eyeYaw: Double?, lookYaw: (Double) -> Double) -> Double {
        let open = eyesAt >= 0 && now - eyesAt <= Self.blink
        let held = open ? eyes : 0
        if let eyeYaw, Self.speed(&eyeTrack, now, eyeYaw) > Self.fastEyes { fastAt = now }
        if Self.speed(&headTrack, now, lookYaw(0)) > Self.fastHead { fastAt = now }
        let side = abs(held), look = abs(lookYaw(held))
        let wanted = flat ? !(side < Self.eyesBack && look < Self.lookBack) : side > Self.eyesOut || look > Self.lookOut
        let step = last.map { max(0, min(now - $0, 0.1)) / Self.slowFade } ?? 0
        last = now
        let hidden = (eyesAt >= 0 && now - eyesAt >= Self.closed && open) || (fastAt >= 0 && now - fastAt <= Self.after)
        if wanted == flat {
            pending = nil
        } else if hidden {
            (flat, pending, slow) = (wanted, nil, false)
        } else if let since = pending {
            if now - since >= Self.patience { (flat, pending, slow) = (wanted, nil, true) }
        } else {
            pending = now
        }
        let goal = flat ? 1.0 : 0.0
        if !slow { flatten = goal } else { flatten = flat ? min(1, flatten + step) : max(0, flatten - step) }
        return flatten
    }

    private static func speed(_ track: inout [(at: Double, yaw: Double)], _ now: Double, _ yaw: Double) -> Double {
        track.append((now, yaw))
        while track.count > 2, now - track[1].at >= window { track.removeFirst() }
        let first = track[0]
        // A reading from before a gap says nothing of speed.
        guard now - first.at > 0.001, now - first.at < 3 * window else { return 0 }
        return abs(yaw - first.yaw) / max(now - first.at, window)
    }
}
