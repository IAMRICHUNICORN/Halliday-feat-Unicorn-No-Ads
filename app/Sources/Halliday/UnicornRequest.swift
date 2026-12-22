// What FFmpeg is given to open a video: a file's path, or a web address with what the page would
// send with it (UnicornVideo, uvr_open_web).

import Foundation

struct UnicornRequest: Equatable {
    let input: String
    var userAgent = ""
    /// "Name: value\r\n" lines.
    var headers = ""
    /// Set-Cookie lines, one a line: FFmpeg sends each only to its domain.
    var cookies = ""

    /// Nil for what is neither a file nor http(s): a page's own stream (blob:) has no address.
    init?(url: URL, headers: [String: String] = [:], cookies: [HTTPCookie] = []) {
        if url.isFileURL {
            input = url.path
            return
        }
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return nil }
        input = url.absoluteString
        for (name, value) in headers.sorted(by: { $0.key < $1.key }) {
            if name.lowercased() == "user-agent" { userAgent = Self.oneLine(value) }
            else { self.headers += "\(Self.oneLine(name)): \(Self.oneLine(value))\r\n" }
        }
        self.cookies = cookies
            .filter { !$0.isSecure || scheme == "https" }
            .map { "\(Self.oneLine($0.name))=\(Self.oneLine($0.value)); path=\(Self.oneLine($0.path)); domain=\(Self.oneLine($0.domain))" }
            .joined(separator: "\n")
    }

    /// The player bar's title: the picture's size first, so a long name never cuts it off.
    static func barTitle(name: String, width: Int, height: Int) -> String {
        width > 0 && height > 0 ? "\(width)×\(height) · \(name)" : name
    }

    /// The quality after `current`, going down and round again.
    static func quality(after current: Int, in qualities: [Int]) -> Int? {
        guard qualities.count > 1 else { return nil }
        return qualities.first { $0 < current } ?? qualities.first
    }

    /// A value from a page can't start a header or a cookie of its own.
    private static func oneLine(_ text: String) -> String {
        String(String.UnicodeScalarView(text.unicodeScalars.filter { $0 != "\r" && $0 != "\n" && $0 != "\0" }))
    }
}
