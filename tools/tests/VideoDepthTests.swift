@main
struct VideoDepthTests {
    static func main() {
        precondition(VideoDepth.stepped(0, by: 1) == 0.5)
        precondition(VideoDepth.stepped(2, by: 1) == 2)
        precondition(VideoDepth.stepped(-2, by: -1) == -2)
        precondition(VideoDepth.label(0) == "Depth 0")
        precondition(VideoDepth.label(1) == "Depth +1.0")
        precondition(VideoDepth.label(-0.5) == "Depth −0.5")
        print("video depth ok")
    }
}
