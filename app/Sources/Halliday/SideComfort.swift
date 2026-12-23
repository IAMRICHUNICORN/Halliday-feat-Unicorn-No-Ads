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
}
