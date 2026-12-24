// Software video decoding through FFmpeg/libav (dav1d for AV1), ported from the GAV PSVR2
// Player fork "UNICORN VR 0.4". Built only with `make UNICORN=1`; AVPlayer keeps the sound and
// is the clock.

#if UNICORN
import CUnicornDecode
import Foundation
import AVFoundation
import CoreVideo
import CoreMedia
import QuartzCore

final class UnicornVideo: @unchecked Sendable {
    private let decoder: OpaquePointer
    private let lock = NSCondition()

    private var frames:
        [(Double, CVPixelBuffer)] = []

    private var stopped = false
    private var seekRequest: Double?
    private var generation = 0
    private var lastClock: Double?
    private var eof = false
    /// Decoded frames kept ahead: more for the web, to ride over a slow moment of the network.
    private var ahead = 6
    private let web: Bool
    /// Read at opening, before the decode thread owns the decoder.
    let isPlaylist: Bool
    let size: CGSize
    /// Seconds, 0 when unknown; and whether the file has a sound track at all.
    let duration: Double
    let hasSound: Bool
    let soundCodec: String
    /// A playlist's qualities (picture heights), largest first; empty for a single file.
    let qualities: [Int]

    /// "One download": the sound decoded here too (nil: AVPlayer fetches and plays it).
    private let sound: StreamAudio?
    /// Cleared when that can't be used after all.
    private(set) var ownSound: Bool

    private var displayed = 0
    private var reportTime = CACurrentMediaTime()

    init?(request: UnicornRequest, force: Bool, maxHeight: Int = 0, playSound: Bool = false) {
        let started = CACurrentMediaTime()
        if !request.input.hasPrefix("/") { log("[libav] opening a web video") }
        guard let handle = uvr_open_web(
            request.input, force ? 1 : 0,
            request.userAgent, request.headers, request.cookies, Int32(maxHeight)
        ) else {
            let reason = String(cString: uvr_error())
            if !reason.isEmpty { log("[libav] open failed: \(reason)") }
            return nil
        }
        log(String(format: "[libav] opened %dx%d in %.1f s",
                   uvr_width(handle), uvr_height(handle), CACurrentMediaTime() - started))

        decoder = handle
        var heights: [Int] = []
        for index in 0..<16 {
            let height = Int(uvr_quality(handle, Int32(index)))
            if height > 0 { heights.append(height) }
        }
        qualities = heights.sorted(by: >)
        web = !request.input.hasPrefix("/")
        isPlaylist = uvr_is_playlist(handle) != 0
        size = CGSize(width: Int(uvr_width(handle)), height: Int(uvr_height(handle)))
        duration = uvr_duration(handle)
        hasSound = uvr_has_sound(handle) != 0
        soundCodec = String(cString: uvr_sound_codec(handle))
        // Only a playlist is fetched twice otherwise; without a length there is no clock.
        sound = playSound && isPlaylist && duration > 0 && uvr_sound_open(handle) != 0 ? StreamAudio() : nil
        ownSound = sound != nil

        DispatchQueue.global(
            qos: .userInitiated
        ).async { [self] in
            decodeLoop()
        }
    }

    private func decodeLoop() {
        defer { uvr_close(decoder) }

        var discardBefore = -Double.infinity
        var reached = 0.0
        var samples = [Float](repeating: 0, count: sound == nil ? 0 : 8192 * 2)

        while true {
            lock.lock()

            while !stopped &&
                seekRequest == nil &&
                (frames.count >= ahead || eof) {
                lock.wait()
            }

            if stopped {
                lock.unlock()
                return
            }

            let request = seekRequest
            seekRequest = nil

            let token = generation

            lock.unlock()

            if let request {
                let r = uvr_seek(decoder, request)

                discardBefore =
                    r >= 0 ? request - 0.1
                           : -Double.infinity

                reached = request
                log("[libav] seek \(request), result=\(r)")
            }

            var pts = 0.0

            let pb = uvr_next(decoder, &pts)

            // The sound two seconds ahead of the picture.
            if sound != nil {
                if pb != nil { reached = pts }
                uvr_sound_fill(decoder, reached + 2)
            }

            lock.lock()

            if stopped {
                lock.unlock()
                return
            }

            if token == generation {
                if let sound {
                    var start = 0.0
                    var rate: Int32 = 0
                    while true {
                        let count = samples.withUnsafeMutableBufferPointer {
                            uvr_sound_next(decoder, $0.baseAddress, 8192, &start, &rate)
                        }
                        if count <= 0 { break }
                        sound.enqueue(samples, frames: Int(count), pts: start, rate: Int(rate))
                    }
                }
                if let pb {
                    if pts >= discardBefore {
                        frames.append((pts, pb))
                        if web {
                            // Half a second at most, and no more than about 400 MB.
                            let bytes = max(1, CVPixelBufferGetWidth(pb) * CVPixelBufferGetHeight(pb) * 3 / 2)
                            ahead = max(6, min(30, 400_000_000 / bytes))
                        }
                        discardBefore =
                            -Double.infinity
                    }
                } else {
                    eof = true
                    log("[libav] end/error")
                }
            }

            lock.unlock()
        }
    }

    func frame(at time: Double) -> CVPixelBuffer? {
        guard time.isFinite else { return nil }

        lock.lock()
        defer { lock.unlock() }

        if stopped { return nil }

        if let last = lastClock {
            if time < last - 0.1 ||
               time > last + 0.8 {
                requestSeek(time)
            }
        } else if time > 0.8 {
            requestSeek(time)
        }

        lastClock = time

        var result: CVPixelBuffer?

        while let f = frames.first,
              f.0 <= time + 0.008 {
            result = frames.removeFirst().1
        }

        if result != nil {
            displayed += 1
            lock.signal()
        }

        let now = CACurrentMediaTime()

        if now - reportTime >= 2 {
            let fps =
                Double(displayed) /
                (now - reportTime)

            log(
                "[libav] videoFPS=\(fps) " +
                "queue=\(frames.count)"
            )

            displayed = 0
            reportTime = now
        }

        return result
    }

    private func requestSeek(_ time: Double) {
        frames.removeAll()
        sound?.flush()
        eof = false
        generation += 1
        seekRequest = max(0, time)

        lock.broadcast()
    }

    /// The sound's clock is the video's: once a frame.
    func follow(time: Double, rate: Float, volume: Float) {
        if ownSound { sound?.follow(time: time, rate: rate, volume: volume) }
    }

    func dropSound() {
        ownSound = false
        sound?.stop()
    }

    func stop() {
        sound?.stop()
        lock.lock()

        stopped = true
        frames.removeAll()

        lock.broadcast()
        lock.unlock()
    }
}
#endif
