/// The video player's trackpad gestures, from the fingers on the pad (no AppKit: tested by
/// tools/test-trackpad-gestures.sh). Two fingers pressed down and moved up or down tilt the
/// picture, three fingers spread or drawn together zoom it, and three taps with two fingers put
/// it back.
struct TrackpadGestures {
    enum Action: Equatable {
        /// Radians, up positive (`VideoPlayer.tilt`).
        case tilt(Float)
        /// One step of `VideoPlayer.zoom`.
        case zoom(Float)
        case reset
    }

    /// Radians of tilt for the pad's whole height. The picture follows the fingers: they move
    /// up, the view turns down.
    static let tiltPerPad: Float = 1.6
    /// How much further from their middle (of the pad's size) three fingers go for one step.
    static let zoomTravel: Float = 0.012
    static let zoomStep: Float = 0.1
    /// A tap: on and off again this soon, without moving or pressing.
    static let tapTime = 0.25
    static let tapMove: Float = 0.04
    /// The three taps all begin and end within this long.
    static let tripleTime = 1.0

    private var lastY: Float?
    private var lastSpread: Float?
    private var spreading: Float = 0
    private var touch: (began: Double, at: SIMD2<Float>, most: Int, spoiled: Bool)?
    private var taps: [Double] = []

    /// One report of the pad: where each finger on it is (0…1, y up), whether the pad is
    /// pressed down, and the time in seconds.
    mutating func frame(_ fingers: [SIMD2<Float>], pressed: Bool, time: Double) -> [Action] {
        var actions: [Action] = []
        let count = fingers.count
        let middle = fingers.reduce(SIMD2<Float>(0, 0), +) / Float(max(count, 1))

        if count == 2 && pressed {
            if let lastY, middle.y != lastY { actions.append(.tilt((lastY - middle.y) * Self.tiltPerPad)) }
            lastY = middle.y
        } else {
            lastY = nil
        }

        if count == 3 {
            let spread = fingers.reduce(Float(0)) { sum, f in
                let d = f - middle
                return sum + (d.x * d.x + d.y * d.y).squareRoot()
            } / Float(count)
            if let lastSpread { spreading += spread - lastSpread }
            lastSpread = spread
            while spreading >= Self.zoomTravel { actions.append(.zoom(Self.zoomStep)); spreading -= Self.zoomTravel }
            while spreading <= -Self.zoomTravel { actions.append(.zoom(-Self.zoomStep)); spreading += Self.zoomTravel }
        } else {
            lastSpread = nil
            spreading = 0
        }

        if count > 0 {
            if var t = touch {
                // A second finger lands after the first: the middle is taken from then.
                if count > t.most { t.most = count; t.at = middle }
                let d = middle - t.at
                if pressed || (count == t.most && (d.x * d.x + d.y * d.y).squareRoot() > Self.tapMove) { t.spoiled = true }
                touch = t
            } else {
                touch = (time, middle, count, pressed)
            }
        } else if let t = touch {
            touch = nil
            if t.most == 2 && !t.spoiled && time - t.began <= Self.tapTime {
                taps = taps.filter { time - $0 <= Self.tripleTime } + [t.began]
                if taps.count == 3 { actions.append(.reset); taps = [] }
            } else {
                taps = []
            }
        }
        return actions
    }
}
