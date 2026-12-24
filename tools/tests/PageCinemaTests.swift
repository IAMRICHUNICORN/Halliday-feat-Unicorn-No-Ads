import simd

@main struct PageCinemaTests {
    static func main() {
        precondition(PageCinema.controlsShown(now: 10, lastMove: 9, pointerOnThem: false), "just moved")
        precondition(!PageCinema.controlsShown(now: 10, lastMove: 7, pointerOnThem: false), "at rest")
        precondition(PageCinema.controlsShown(now: 10, lastMove: 0, pointerOnThem: true), "pointed at")
        let eye = SIMD3<Float>(1, 1.2, 2)
        let ahead = PageCinema.place(eye: eye, forward: [0, -0.5, -0.8], distance: 2)
        precondition(simd_distance(ahead.position, [1, 1.2, 0]) < 1e-5, "level with the eyes, straight ahead")
        let right = PageCinema.place(eye: eye, forward: [1, 0, 0], distance: 2)
        precondition(simd_distance(right.position, [3, 1.2, 2]) < 1e-5, "where the head is turned")
        precondition(simd_distance(right.orientation.act([0, 0, 1]), [-1, 0, 0]) < 1e-5, "facing back")
        print("page cinema: ok")
    }
}
