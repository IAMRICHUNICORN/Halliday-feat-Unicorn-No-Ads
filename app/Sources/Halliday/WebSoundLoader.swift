// A web video's bytes for AVPlayer, fetched by Halliday: for a server AVFoundation can't read
// by itself (CoreMediaErrorDomain -12939, its requests for parts of the file) while FFmpeg can.
// Only the sound is played from it; FFmpeg has the picture. Used only after AVFoundation's own
// loading failed. The page's cookies and headers go with each request; nothing is kept.

import AVFoundation
import UniformTypeIdentifiers

final class WebSoundLoader: NSObject, AVAssetResourceLoaderDelegate, @unchecked Sendable {
    static let scheme = "halliday-web"
    /// One request's size: small enough to stop soon after the player loses interest.
    static let chunk: Int64 = 1 << 20

    private let url: URL
    private let headers: [String: String]
    private let session: URLSession
    private let queue = DispatchQueue(label: "halliday.websound")

    init(url: URL, headers: [String: String], cookies: [HTTPCookie]) {
        self.url = url
        self.headers = headers
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        // The cookie store sends each only to its own domain, redirects included.
        for cookie in cookies { configuration.httpCookieStorage?.setCookie(cookie) }
        session = URLSession(configuration: configuration)
        super.init()
    }

    func asset() -> AVURLAsset {
        var parts = URLComponents()
        parts.scheme = Self.scheme
        parts.host = "sound"
        // The extension tells AVFoundation the container.
        parts.path = "/video." + (url.pathExtension.isEmpty ? "mp4" : url.pathExtension)
        let asset = AVURLAsset(url: parts.url ?? url)
        asset.resourceLoader.setDelegate(self, queue: queue)
        return asset
    }

    func stop() { session.invalidateAndCancel() }

    /// The next request's "Range" for what is left of `offset..<end`; nil when nothing is.
    static func range(from offset: Int64, to end: Int64) -> String? {
        offset < end ? "bytes=\(offset)-\(min(end, offset + chunk) - 1)" : nil
    }

    /// The whole file's length out of "Content-Range: bytes 0-1/12345".
    static func length(contentRange: String?) -> Int64? {
        guard let total = contentRange?.split(separator: "/").last, let n = Int64(total), n > 0 else { return nil }
        return n
    }

    private func fetch(_ range: String) async throws -> (Data, HTTPURLResponse) {
        var request = URLRequest(url: url)
        for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
        request.setValue(range, forHTTPHeaderField: "Range")
        // Streamed, so that a server which ignores the range isn't read to its end.
        let (bytes, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 206 else {
            bytes.task.cancel()
            log("[sound] the server answered \((response as? HTTPURLResponse)?.statusCode ?? 0) to a request for part of the file")
            throw URLError(.badServerResponse)
        }
        var data = Data()
        data.reserveCapacity(Int(Self.chunk))
        for try await byte in bytes { data.append(byte) }
        return (data, http)
    }

    func resourceLoader(_ resourceLoader: AVAssetResourceLoader,
                        shouldWaitForLoadingOfRequestedResource loading: AVAssetResourceLoadingRequest) -> Bool {
        nonisolated(unsafe) let loading = loading
        Task.detached(priority: .userInitiated) { [self] in
            do {
                if let info = loading.contentInformationRequest {
                    let (_, response) = try await fetch("bytes=0-1")
                    guard let length = Self.length(contentRange: response.value(forHTTPHeaderField: "Content-Range")) else {
                        throw URLError(.badServerResponse)
                    }
                    info.contentType = response.mimeType.flatMap { UTType(mimeType: $0)?.identifier } ?? UTType.mpeg4Movie.identifier
                    info.contentLength = length
                    info.isByteRangeAccessSupported = true
                }
                if let data = loading.dataRequest {
                    var offset = data.requestedOffset
                    var end = offset + Int64(data.requestedLength)
                    if data.requestsAllDataToEndOfResource {
                        let (_, response) = try await fetch("bytes=0-1")
                        end = Self.length(contentRange: response.value(forHTTPHeaderField: "Content-Range")) ?? end
                    }
                    while !loading.isCancelled, let range = Self.range(from: offset, to: end) {
                        let (part, _) = try await fetch(range)
                        if part.isEmpty || loading.isCancelled { break }
                        data.respond(with: part)
                        offset += Int64(part.count)
                    }
                }
                if !loading.isCancelled { loading.finishLoading() }
            } catch {
                if !loading.isCancelled { loading.finishLoading(with: error) }
            }
        }
        return true
    }
}
