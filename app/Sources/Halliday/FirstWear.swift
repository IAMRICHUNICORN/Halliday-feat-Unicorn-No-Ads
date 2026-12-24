/// The interface is placed when tracking starts, often with the headset still on the desk, and
/// was then somewhere else once it was put on. The first time it has been worn for a moment,
/// it is brought in front of the eyes. Once a run.
struct FirstWear {
    static let settle = 1.5
    private var since: Double?
    private var done = false

    /// Once a frame. True once: recenter now.
    mutating func tick(now: Double, worn: Bool) -> Bool {
        guard !done else { return false }
        guard worn else {
            since = nil
            return false
        }
        guard let start = since else {
            since = now
            return false
        }
        done = now - start >= Self.settle
        return done
    }
}
