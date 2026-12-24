import Foundation

@main struct StreamSoundTests {
    static func main() {
        let base = URL(string: "https://example.com/a/master.m3u8?t=1")!
        let master = """
        #EXTM3U
        #EXT-X-MEDIA:TYPE=SUBTITLES,GROUP-ID="s",NAME="x",URI="subs.m3u8"
        #EXT-X-STREAM-INF:BANDWIDTH=290000,RESOLUTION=480x240,SUBTITLES="s"
        low.m3u8
        #EXT-X-STREAM-INF:PROGRAM-ID=1,BANDWIDTH=3000000,RESOLUTION=1440x720,CODECS="avc1,mp4a"
        mid.m3u8
        #EXT-X-STREAM-INF:BANDWIDTH=9000000,RESOLUTION=2880x1440
        sound.m3u8
        #EXT-X-STREAM-INF:BANDWIDTH=20000000,RESOLUTION=4320x2160
        /top.m3u8
        #EXT-X-I-FRAME-STREAM-INF:BANDWIDTH=1,URI="i.m3u8"
        """
        let out = StreamSound.narrowed(master, base: base)!
        precondition(out.contains("https://example.com/a/sound.m3u8"), "1440p is the one kept")
        precondition(!out.contains("low.m3u8") && !out.contains("mid.m3u8") && !out.contains("top.m3u8") && !out.contains("i.m3u8"))
        precondition(out.contains(#"URI="https://example.com/a/subs.m3u8""#), "subtitles stay, absolute")
        precondition(StreamSound.narrowed(master.replacingOccurrences(of: "2880x1440", with: "5760x2880"), base: base)!.contains("mid.m3u8"))
        precondition(StreamSound.narrowed(master, base: base, height: 240)!.contains("low.m3u8"), "the chosen height")
        precondition(StreamSound.narrowed(master, base: base, height: 2160)!.contains("top.m3u8"))
        precondition(StreamSound.narrowed("#EXTM3U\n#EXTINF:4,\nseg.ts\n", base: base) == nil, "a media playlist is left alone")
        print("stream sound: ok")
    }
}
