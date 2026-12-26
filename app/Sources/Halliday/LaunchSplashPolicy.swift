// What a start of Halliday looks like since 3.4: the headset shows a line of text on black for a
// few seconds, then the menu; and the release's own defaults are applied once.
// Pure (no AppKit), so `tools/test-launch-splash.sh` runs it.

struct LaunchSplashPolicy {
    static let text = "RICH UNICORN RELEASE 3.4"
    /// Seconds the text stays, counted from the headset being worn.
    static let seconds = 5.0
    /// With the headset never reported worn the menu comes anyway after this long.
    static let unworn = 30.0

    /// The text is to be seen, or waits to be; false for good once over.
    private(set) var active: Bool
    private(set) var startedAt: Double?
    private var first: Double?

    init(active: Bool) { self.active = active }

    /// Once a frame on the headset. True while the text is shown.
    mutating func tick(now: Double, worn: Bool) -> Bool {
        guard active else { return false }
        let since = first ?? now
        first = since
        if startedAt == nil, worn { startedAt = now }
        if let startedAt {
            if now - startedAt >= Self.seconds { active = false }
        } else if now - since >= Self.unworn {
            active = false
        }
        return active && startedAt != nil
    }
}

/// Choices kept from the trials would hide the release's new defaults: they are forgotten once.
/// What is chosen afterwards is kept as usual.
enum ReleaseDefaults {
    static let marker = "defaultsOfRelease34"
    static let keys = ["sideComfort", "sideComfortSoft", "sideComfortMasked", "directVideo"]

    static func keysToForget(applied: Bool) -> [String] { applied ? [] : keys }
}
