import Foundation

@main
struct VideoDownloadTests {
    static func main() {
        typealias F = VideoDownload.Frame
        typealias I = VideoDownload.Item
        func url(_ s: String) -> URL { URL(string: s)! }
        let page = url("https://site.test/watch")

        // The best of the playing video's own files, not another video's.
        var main = F(playing: true, area: 100, own: [I(url: "https://cdn.test/a480.mp4", height: 480), I(url: "https://cdn.test/a1080.mp4", height: 1080)])
        let preview = F(area: 10, own: [I(url: "https://cdn.test/preview2160.mp4", height: 2160)])
        precondition(VideoDownload.choose([preview, main], page: page) == .file(url("https://cdn.test/a1080.mp4")))
        // A download link that says it is better.
        main.links = [I(url: "https://cdn.test/a2160.mp4", height: 2160)]
        precondition(VideoDownload.choose([main], page: page) == .file(url("https://cdn.test/a2160.mp4")))

        // A script-fed video: its master playlist.
        let fed = F(playing: true, area: 100, blob: true, requests: ["https://cdn.test/720/index.m3u8", "https://cdn.test/master.m3u8"])
        precondition(VideoDownload.choose([fed], page: page) == .stream(url("https://cdn.test/master.m3u8")))

        // YouTube, other schemes and nothing at all are refused.
        for bad in [VideoDownload.choose([main], page: url("https://www.youtube.com/watch")),
                    VideoDownload.choose([F(playing: true, own: [I(url: "file:///etc/x.mp4")])], page: page),
                    VideoDownload.choose([F(playing: true, own: [I(url: "https://x.googlevideo.com/v.mp4")])], page: page),
                    VideoDownload.choose([], page: page)] {
            guard case .refused = bad else { preconditionFailure("\(bad)") }
        }

        // The player's video: its file unless a link says it is better; its playlist as it is.
        let played = url("https://cdn.test/a720.mp4")
        precondition(VideoDownload.choosePlayed(played, height: 720, reports: [], page: page) == .file(played))
        let linked = F(links: [I(url: "https://cdn.test/a1080.mp4", height: 1080)])
        precondition(VideoDownload.choosePlayed(played, height: 720, reports: [linked], page: page) == .file(url("https://cdn.test/a1080.mp4")))
        precondition(VideoDownload.choosePlayed(played, height: 2160, reports: [linked], page: page) == .file(played))
        let list = url("https://cdn.test/master.m3u8")
        precondition(VideoDownload.choosePlayed(list, height: 0, reports: [linked], page: page) == .stream(list))
        guard case .refused = VideoDownload.choosePlayed(url("file:///x.mp4"), height: 0, reports: [], page: page)
        else { preconditionFailure("a local file") }

        precondition(VideoDownload.fileName("../a/b: c\n") == "-a-b- c")
        precondition(VideoDownload.fileName("  ") == "video")
        let a = VideoDownload.ffmpegArguments(input: "https://x.test/m.m3u8", userAgent: "UA", headers: "", cookies: "", output: "/tmp/o.part")
        precondition(a.contains("http,https,tcp,tls,crypto") && !a.contains("-headers") && a.last == "/tmp/o.part")
        print("video download: ok")
    }
}
