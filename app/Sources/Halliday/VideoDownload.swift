// Which address "Download" takes for the video a page is playing, at the best quality the page
// shows (no AppKit: tested by tools/test-video-download.sh). The page's own video only, never a
// YouTube one; protected (DRM) streams can't be read and fail.

import Foundation

enum VideoDownload {
    struct Item: Decodable, Equatable {
        let url: String
        var height = 0
    }

    /// What video-finder.js reports of one frame's main video (untrusted: the page's words).
    struct Frame: Decodable, Equatable {
        var playing = false
        var area = 0.0
        /// The video is fed by the page's script (MSE): its own address is no file.
        var blob = false
        /// The main video's addresses.
        var own: [Item] = []
        /// Links on the page that end as video files do.
        var links: [Item] = []
        /// Playlists (.m3u8) the frame has asked for, the first first.
        var requests: [String] = []
    }

    enum Choice: Equatable {
        case file(URL)
        /// An HLS playlist, for ffmpeg.
        case stream(URL)
        case refused(String)
    }

    private static func web(_ text: String) -> URL? {
        guard let url = URL(string: text), let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = url.host, !isYouTube(host) else { return nil }
        return url
    }

    static func isYouTube(_ host: String) -> Bool {
        let h = host.lowercased()
        return ["youtube.com", "youtu.be", "googlevideo.com", "youtube-nocookie.com"].contains { h == $0 || h.hasSuffix("." + $0) }
    }

    private static func isFile(_ url: URL) -> Bool { ["mp4", "webm", "mov", "m4v", "mkv"].contains(url.pathExtension.lowercased()) }
    private static func isPlaylist(_ url: URL) -> Bool { url.pathExtension.lowercased() == "m3u8" }

    /// The master playlist (which lists every quality) where one is named so, else the first asked for.
    private static func playlist(_ addresses: [String]) -> URL? {
        let found = addresses.compactMap(web).filter(isPlaylist)
        return found.first { $0.lastPathComponent.lowercased().contains("master") } ?? found.first
    }

    static func choose(_ frames: [Frame], page: URL?) -> Choice {
        if let host = page?.host, isYouTube(host) { return .refused("Downloading from YouTube isn't supported") }
        // The frame whose video plays, else the largest.
        let main = frames.filter { !$0.own.isEmpty || $0.blob }
            .max { ($0.playing ? 1 : 0, $0.area) < ($1.playing ? 1 : 0, $1.area) }
        let own = (main?.own ?? []).compactMap { i in web(i.url).map { (url: $0, height: i.height) } }
        if let stream = own.first(where: { isPlaylist($0.url) })?.url { return .stream(playlist(main?.requests ?? []) ?? stream) }
        let direct = own.filter { isFile($0.url) }.max { $0.height < $1.height }
        let link = frames.flatMap(\.links).compactMap { i in web(i.url).map { (url: $0, height: i.height) } }
            .filter { isFile($0.url) }.max { $0.height < $1.height }
        if let direct {
            // A download link that says it is better than what plays.
            if let link, direct.height > 0, link.height > direct.height { return .file(link.url) }
            return .file(direct.url)
        }
        if let stream = playlist(main?.requests ?? []) ?? playlist(frames.flatMap(\.requests)) { return .stream(stream) }
        if let link { return .file(link.url) }
        return .refused("No address of this video was found on the page. Start it playing first.")
    }

    /// For the video the VR player shows: its own playlist, else its file, unless a download link
    /// or another file of the same player says it is better.
    static func choosePlayed(_ src: URL, height: Int, reports: [Frame], page: URL?) -> Choice {
        if let host = page?.host, isYouTube(host) { return .refused("Downloading from YouTube isn't supported") }
        guard web(src.absoluteString) != nil else { return .refused("This video has no address that can be downloaded") }
        if isPlaylist(src) { return .stream(src) }
        let siblings = reports.filter { r in r.own.contains { $0.url == src.absoluteString } }.flatMap(\.own)
        let better = (reports.flatMap(\.links) + siblings).compactMap { i in web(i.url).map { (url: $0, height: i.height) } }
            .filter { isFile($0.url) }.max { $0.height < $1.height }
        if let better, height > 0, better.height > height { return .file(better.url) }
        return .file(src)
    }

    /// A file name from a page's title, without what a path can't hold.
    static func fileName(_ title: String) -> String {
        let kept = String(String.UnicodeScalarView(title.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) }))
        let clean = kept.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: ".")))
        let short = String(clean.prefix(80)).trimmingCharacters(in: .whitespaces)
        return short.isEmpty ? "video" : short
    }

    /// ffmpeg's arguments to copy a playlist's best picture and sound into an MP4, nothing
    /// encoded again. It may only reach the web: a playlist can't name a file on this Mac.
    static func ffmpegArguments(input: String, userAgent: String, headers: String, cookies: String, output: String) -> [String] {
        var a = ["-nostdin", "-loglevel", "error", "-protocol_whitelist", "http,https,tcp,tls,crypto"]
        if !userAgent.isEmpty { a += ["-user_agent", userAgent] }
        if !headers.isEmpty { a += ["-headers", headers] }
        if !cookies.isEmpty { a += ["-cookies", cookies] }
        return a + ["-i", input, "-c", "copy", "-f", "mp4", output]
    }
}
