import Foundation

@main
struct SilentClockTests {
    static func main() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("silent-clock-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        precondition(SilentClock.file(seconds: 0, in: folder) == nil)
        precondition(SilentClock.file(seconds: .nan, in: folder) == nil)
        guard let url = SilentClock.file(seconds: 2.5, in: folder) else { fatalError("no file") }
        let data = try Data(contentsOf: url)
        precondition(data.count == 44 + 2 * 20000)
        precondition(String(decoding: data.prefix(4), as: UTF8.self) == "RIFF")
        precondition(data.dropFirst(44).allSatisfy { $0 == 0 })
        precondition(SilentClock.file(seconds: 2.5, in: folder) == url)
        print("silent clock ok")
    }
}
