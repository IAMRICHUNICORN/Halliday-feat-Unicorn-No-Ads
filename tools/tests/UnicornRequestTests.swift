// What the libav decoder is given for a file and for a web video.

import Foundation

@main struct UnicornRequestTests {
    static func main() {
        precondition(UnicornRequest(url: URL(fileURLWithPath: "/tmp/a b.mp4"))?.input == "/tmp/a b.mp4")
        precondition(UnicornRequest(url: URL(string: "blob:https://a.example/1")!) == nil)
        let cookie = HTTPCookie(properties: [.name: "s", .value: "1", .domain: ".a.example", .path: "/"])!
        let secure = HTTPCookie(properties: [.name: "t", .value: "2", .domain: ".a.example", .path: "/", .secure: "TRUE"])!
        let web = UnicornRequest(url: URL(string: "https://v.a.example/x.mp4?k=1")!,
                                 headers: ["User-Agent": "UA", "Referer": "https://a.example/\r\nEvil: 1"],
                                 cookies: [cookie, secure])!
        precondition(web.input == "https://v.a.example/x.mp4?k=1")
        precondition(web.userAgent == "UA")
        precondition(web.headers == "Referer: https://a.example/Evil: 1\r\n")
        precondition(web.cookies == "s=1; path=/; domain=.a.example\nt=2; path=/; domain=.a.example")
        let plain = UnicornRequest(url: URL(string: "http://v.a.example/x.mp4")!, cookies: [cookie, secure])!
        precondition(plain.cookies == "s=1; path=/; domain=.a.example")
        precondition(UnicornRequest.barTitle(name: "A", width: 4320, height: 2160) == "4320×2160 · A")
        precondition(UnicornRequest.barTitle(name: "A", width: 0, height: 0) == "A")
        precondition(UnicornRequest.quality(after: 2160, in: [2160, 1440, 1080]) == 1440)
        precondition(UnicornRequest.quality(after: 1080, in: [2160, 1440, 1080]) == 2160)
        precondition(UnicornRequest.quality(after: 2160, in: []) == nil)
        print("unicorn request tests passed")
    }
}
