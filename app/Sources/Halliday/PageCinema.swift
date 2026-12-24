// A page's full screen in VR: its window is held straight ahead, and what is around it (the dock,
// the browser's bar, the bar under the window) is shown only while the mouse or a controller has
// just moved. Pure, so `tools/test-page-cinema.sh` runs it.
import simd

enum PageCinema {
    /// Seconds the controls stay after the last movement.
    static let idle = 2.0

    static func controlsShown(now: Double, lastMove: Double, pointerOnThem: Bool) -> Bool {
        pointerOnThem || now - lastMove < idle
    }

    /// Where the window's middle goes: ahead of the eyes, level with them, `distance` away, facing
    /// back. The head's tilt and roll are left out: the window stays upright.
    static func place(eye: SIMD3<Float>, forward: SIMD3<Float>, distance: Float) -> (position: SIMD3<Float>, orientation: simd_quatf) {
        let turn = simd_quatf(angle: atan2(-forward.x, -forward.z), axis: [0, 1, 0])
        return (eye + turn.act(SIMD3(0, 0, -distance)), turn)
    }
}
