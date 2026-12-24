// The one stream being saved to Downloads by ffmpeg (VideoDownload says which). It goes on when
// its tab or window is closed, and ends with Halliday.

import AppKit

@MainActor
final class StreamDownload {
    static let shared = StreamDownload()
    private var process: Process?
    private var cancelled = false
    var running: Bool { process != nil }

    private init() {
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { StreamDownload.shared.cancel() }
        }
    }

    func cancel() {
        cancelled = true
        process?.terminate()
    }

    /// `ended` is told what to say when it is over.
    func start(ffmpeg: String, request: UnicornRequest, name: String, ended: @escaping @MainActor @Sendable (String) -> Void) {
        guard process == nil else { return }
        let fm = FileManager.default
        let folder = fm.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
        var file = folder.appendingPathComponent("\(name).mp4")
        var n = 2
        while fm.fileExists(atPath: file.path) {
            file = folder.appendingPathComponent("\(name) \(n).mp4")
            n += 1
        }
        let part = file.appendingPathExtension("part")
        try? fm.removeItem(at: part)

        let p = Process()
        p.executableURL = URL(fileURLWithPath: ffmpeg)
        p.arguments = VideoDownload.ffmpegArguments(input: request.input, userAgent: request.userAgent,
                                                    headers: request.headers, cookies: request.cookies, output: part.path)
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        let done = file
        p.terminationHandler = { finished in
            let status = finished.terminationStatus
            Task { @MainActor in
                let download = StreamDownload.shared
                download.process = nil
                let fm = FileManager.default
                if status == 0, !download.cancelled, (try? fm.moveItem(at: part, to: done)) != nil {
                    log("[browser] stream saved to Downloads")
                    ended("Video saved to Downloads")
                } else {
                    try? fm.removeItem(at: part)
                    log("[browser] stream download \(download.cancelled ? "cancelled" : "failed (ffmpeg \(status))")")
                    ended(download.cancelled ? "Download cancelled" : "Download failed: the stream is protected or could not be read")
                }
            }
        }
        cancelled = false
        do {
            try p.run()
            process = p
            log("[browser] stream download started")
        } catch {
            ended("Download failed: ffmpeg did not start")
        }
    }
}
