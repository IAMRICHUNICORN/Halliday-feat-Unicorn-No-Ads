@main struct FirstWearTests {
    static func main() {
        var w = FirstWear()
        precondition(!w.tick(now: 0, worn: false) && !w.tick(now: 10, worn: false), "on the desk: nothing")
        precondition(!w.tick(now: 11, worn: true) && !w.tick(now: 12, worn: true), "not yet settled")
        precondition(!w.tick(now: 12.2, worn: false) && !w.tick(now: 13, worn: true), "lifted and put down: from the start")
        precondition(w.tick(now: 14.6, worn: true), "worn a moment: recenter")
        precondition(!w.tick(now: 15, worn: true) && !w.tick(now: 20, worn: false) && !w.tick(now: 30, worn: true), "once a run")
        print("first wear: ok")
    }
}
