@main
struct LaunchSplashPolicyTests {
    static func check(_ ok: Bool, _ what: String) {
        if !ok { fatalError(what) }
    }

    static func main() {
        var s = LaunchSplashPolicy(active: true)
        check(!s.tick(now: 0, worn: false) && s.active, "waits for the headset to be worn")
        check(s.tick(now: 10, worn: true), "shown once worn")
        check(s.tick(now: 14.9, worn: true), "stays five seconds")
        check(!s.tick(now: 15, worn: true) && !s.active, "then the menu")
        check(!s.tick(now: 100, worn: true), "once a start")
        var never = LaunchSplashPolicy(active: true)
        _ = never.tick(now: 0, worn: false)
        check(!never.tick(now: 30, worn: false) && !never.active, "never worn: the menu comes anyway")
        var off = LaunchSplashPolicy(active: false)
        check(!off.tick(now: 0, worn: true) && !off.active, "test runs have none")
        check(LaunchSplashPolicy.text == "RICH UNICORN RELEASE 3.3", "the text")
        check(ReleaseDefaults.keysToForget(applied: false).contains("directVideo"), "trial choices forgotten once")
        check(ReleaseDefaults.keysToForget(applied: true).isEmpty, "later choices kept")
    }
}
