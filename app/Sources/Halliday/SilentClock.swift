// A silent sound as long as a video, for AVPlayer to keep time by when the video brings no
// sound that AVFoundation can play: FFmpeg decodes the picture and follows this clock.

import Foundation

enum SilentClock {
    static let rate = 8000
    /// No video is longer; keeps the sizes within a WAV file's 32 bits.
    static let longest = 12.0 * 3600

    /// A WAV header for `samples` of 16-bit mono at `rate`.
    static func header(samples: Int) -> Data {
        var data = Data()
        func text(_ s: String) { data.append(contentsOf: Array(s.utf8)) }
        func number(_ n: Int, _ bytes: Int) { for i in 0..<bytes { data.append(UInt8((n >> (8 * i)) & 0xff)) } }
        text("RIFF"); number(36 + samples * 2, 4); text("WAVE")
        text("fmt "); number(16, 4); number(1, 2); number(1, 2)
        number(rate, 4); number(rate * 2, 4); number(2, 2); number(16, 2)
        text("data"); number(samples * 2, 4)
        return data
    }

    /// The file, made once per length. Its samples are a hole in the file: they read as zeros
    /// and take no disk. nil for an unknown length.
    static func file(seconds: Double, in folder: URL = FileManager.default.temporaryDirectory) -> URL? {
        guard seconds.isFinite, seconds > 0 else { return nil }
        let samples = Int((min(seconds, longest) * Double(rate)).rounded(.up))
        let url = folder.appendingPathComponent("halliday-silent-\(samples).wav")
        let head = header(samples: samples)
        let size = head.count + samples * 2
        if (try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? Int == size { return url }
        do {
            try head.write(to: url)
            let handle = try FileHandle(forWritingTo: url)
            defer { try? handle.close() }
            try handle.truncate(atOffset: UInt64(size))
        } catch {
            return nil
        }
        return url
    }
}
