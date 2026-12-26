@main
struct DirectVideoPolicyTests {
    static func check(_ condition: Bool, _ what: String) {
        precondition(condition, what)
    }

    static func main() {
        check(DirectVideoPolicy().blocker == "off", "off until wanted")
        check(DirectVideoPolicy(wanted: true).blocker == nil, "a video alone is drawn directly")
        let others: [(DirectVideoPolicy, String)] = [
            (DirectVideoPolicy(wanted: true, keyed: true), "keyed"),
            (DirectVideoPolicy(wanted: true, panels: true), "panels"),
            (DirectVideoPolicy(wanted: true, pointer: true), "pointer"),
            (DirectVideoPolicy(wanted: true, underInterface: true), "interface"),
            (DirectVideoPolicy(wanted: true, recentering: true), "recenter ring"),
            (DirectVideoPolicy(wanted: true, game: true), "game"),
            (DirectVideoPolicy(wanted: true, passthrough: true), "passthrough"),
        ]
        for (policy, what) in others {
            check(policy.blocker != nil, "\(what) needs the ordinary drawing")
        }
        print("direct video policy: ok")
    }
}
