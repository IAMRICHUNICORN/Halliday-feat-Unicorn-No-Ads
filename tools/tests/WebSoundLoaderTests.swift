import Foundation

func log(_ message: String) {}

@main
struct WebSoundLoaderTests {
    static func main() {
        precondition(WebSoundLoader.range(from: 0, to: 2) == "bytes=0-1")
        precondition(WebSoundLoader.range(from: 10, to: 10) == nil)
        precondition(WebSoundLoader.range(from: 0, to: 5_000_000) == "bytes=0-1048575")
        precondition(WebSoundLoader.length(contentRange: "bytes 0-1/12345") == 12345)
        precondition(WebSoundLoader.length(contentRange: "bytes 0-1/*") == nil)
        precondition(WebSoundLoader.length(contentRange: nil) == nil)
        print("web sound loader ok")
    }
}
