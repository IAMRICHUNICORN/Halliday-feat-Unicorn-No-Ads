import Foundation

/// Which quality AVPlayer plays when it is only the sound of a stream (FFmpeg decodes the
/// picture). The lowest may carry much worse sound (measured: mono 51 kbit/s at 240p, stereo
/// 132 at 720p, 165 at 1440p and 2160p), and AVPlayer stays low by itself whatever limit it is given: with "Best sound"
/// it is handed a master playlist holding one quality only, the largest up to the chosen height (1440p unless chosen: the lowest with the best sound).
enum StreamSound {
    static let height = 1440

    /// `master` narrowed to that one quality, its addresses made absolute (subtitles and
    /// separate sound stay listed). Nil: nothing to narrow.
    static func narrowed(_ master: String, base: URL, height: Int = StreamSound.height) -> String? {
        let lines = master.split(whereSeparator: \.isNewline).map(String.init)
        var variants: [(height: Int, rate: Int, info: String, address: String)] = []
        var kept: [String] = []
        var info: String?
        for line in lines {
            if line.hasPrefix("#EXT-X-STREAM-INF:") {
                info = line
            } else if line.hasPrefix("#EXT-X-I-FRAME-STREAM-INF:") {
                continue
            } else if line.hasPrefix("#") {
                kept.append(absolute(line, base: base))
            } else if let found = info {
                let size = value("RESOLUTION", in: found)?.split(separator: "x").last.flatMap { Int($0) } ?? 0
                variants.append((size, value("BANDWIDTH", in: found).flatMap { Int($0) } ?? 0, found, line))
                info = nil
            }
        }
        guard variants.count > 1 else { return nil }
        let fitting = variants.filter { $0.height <= height }
        let chosen = fitting.max { ($0.height, $0.rate) < ($1.height, $1.rate) }
            ?? variants.min { ($0.height, $0.rate) < ($1.height, $1.rate) }!
        guard let address = URL(string: chosen.address, relativeTo: base)?.absoluteString else { return nil }
        return (kept + [chosen.info, address]).joined(separator: "\n") + "\n"
    }

    private static func value(_ name: String, in line: String) -> String? {
        guard let match = line.range(of: "[:,]\(name)=[^,]*", options: .regularExpression) else { return nil }
        return line[match].split(separator: "=").last.map(String.init)
    }

    private static func absolute(_ line: String, base: URL) -> String {
        guard let start = line.range(of: "URI=\""), let end = line[start.upperBound...].firstIndex(of: "\""),
              let url = URL(string: String(line[start.upperBound..<end]), relativeTo: base) else { return line }
        return line.replacingCharacters(in: start.upperBound..<end, with: url.absoluteString)
    }
}
