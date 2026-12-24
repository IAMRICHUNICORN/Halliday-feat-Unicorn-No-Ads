import AVFoundation
import Foundation

/// The narrowed master playlist (StreamSound) as an asset: the stream's own master is fetched
/// once, with the page's cookies and headers, and handed to AVPlayer from memory. The quality's
/// playlist and segments it names AVPlayer fetches itself.
final class StreamMaster: NSObject, AVAssetResourceLoaderDelegate, @unchecked Sendable {
    private let playlist: Data
    private let queue = DispatchQueue(label: "halliday.streammaster")

    private init(_ playlist: String) { self.playlist = Data(playlist.utf8) }

    /// Nil: the stream is played as it is.
    @MainActor
    static func asset(url: URL, headers: [String: String], cookies: [HTTPCookie], height: Int) async -> (AVURLAsset, StreamMaster)? {
        let configuration = URLSessionConfiguration.ephemeral
        for cookie in cookies { configuration.httpCookieStorage?.setCookie(cookie) }
        var request = URLRequest(url: url, timeoutInterval: 10)
        for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        guard let (data, response) = try? await session.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200, data.count < 1 << 20,
              let text = String(data: data, encoding: .utf8),
              let narrowed = StreamSound.narrowed(text, base: response.url ?? url, height: height),
              let own = URL(string: "halliday-master:///master.m3u8") else { return nil }
        let master = StreamMaster(narrowed)
        var options: [String: Any] = [:]
        if !cookies.isEmpty { options[AVURLAssetHTTPCookiesKey] = cookies }
        if !headers.isEmpty { options["AVURLAssetHTTPHeaderFieldsKey"] = headers }
        let asset = AVURLAsset(url: own, options: options)
        asset.resourceLoader.setDelegate(master, queue: master.queue)
        return (asset, master)
    }

    func resourceLoader(_ resourceLoader: AVAssetResourceLoader,
                        shouldWaitForLoadingOfRequestedResource request: AVAssetResourceLoadingRequest) -> Bool {
        guard request.request.url?.scheme == "halliday-master" else { return false }
        request.contentInformationRequest?.contentType = "public.m3u-playlist"
        request.contentInformationRequest?.contentLength = Int64(playlist.count)
        request.contentInformationRequest?.isByteRangeAccessSupported = false
        request.dataRequest?.respond(with: playlist)
        request.finishLoading()
        return true
    }
}
