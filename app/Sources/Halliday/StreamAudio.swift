// "One download": the sound FFmpeg decoded out of the same segments as the picture, played
// through AVFoundation's sample renderer and held to the video's clock (the silent one that
// AVPlayer runs then, so play, pause and seek stay as they are).

import AVFoundation
import CoreMedia

final class StreamAudio: @unchecked Sendable {
    private let renderer = AVSampleBufferAudioRenderer()
    private let synchronizer = AVSampleBufferRenderSynchronizer()
    private let lock = NSLock()
    private var format: CMAudioFormatDescription?
    private var rate = 0
    private var stopped = false

    init() {
        synchronizer.addRenderer(renderer)
        synchronizer.delaysRateChangeUntilHasSufficientMediaData = false
    }

    /// `frames` interleaved stereo floats that start at `pts` seconds.
    func enqueue(_ samples: UnsafePointer<Float>, frames: Int, pts: Double, rate: Int) {
        lock.lock()
        defer { lock.unlock() }
        guard !stopped, frames > 0, rate > 0 else { return }
        if format == nil || rate != self.rate {
            var basic = AudioStreamBasicDescription(
                mSampleRate: Double(rate), mFormatID: kAudioFormatLinearPCM,
                mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked,
                mBytesPerPacket: 8, mFramesPerPacket: 1, mBytesPerFrame: 8,
                mChannelsPerFrame: 2, mBitsPerChannel: 32, mReserved: 0)
            format = nil
            CMAudioFormatDescriptionCreate(allocator: kCFAllocatorDefault, asbd: &basic, layoutSize: 0, layout: nil,
                                           magicCookieSize: 0, magicCookie: nil, extensions: nil,
                                           formatDescriptionOut: &format)
            self.rate = rate
        }
        let bytes = frames * 8
        var block: CMBlockBuffer?
        CMBlockBufferCreateWithMemoryBlock(allocator: kCFAllocatorDefault, memoryBlock: nil, blockLength: bytes,
                                           blockAllocator: kCFAllocatorDefault, customBlockSource: nil,
                                           offsetToData: 0, dataLength: bytes,
                                           flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block)
        guard let format, let block,
              CMBlockBufferReplaceDataBytes(with: samples, blockBuffer: block, offsetIntoDestination: 0,
                                            dataLength: bytes) == noErr else { return }
        var buffer: CMSampleBuffer?
        CMAudioSampleBufferCreateReadyWithPacketDescriptions(
            allocator: kCFAllocatorDefault, dataBuffer: block, formatDescription: format, sampleCount: frames,
            presentationTimeStamp: CMTime(value: CMTimeValue((pts * Double(rate)).rounded()), timescale: CMTimeScale(rate)),
            packetDescriptions: nil, sampleBufferOut: &buffer)
        if let buffer { renderer.enqueue(buffer) }
    }

    /// Once a frame, with the video's clock.
    func follow(time: Double, rate: Float, volume: Float) {
        lock.lock()
        defer { lock.unlock() }
        guard !stopped, time.isFinite else { return }
        let gain = SoundFollow.gain(volume: volume)
        if gain != renderer.volume {
            renderer.volume = gain
            log("[sound] one download: volume \(Int((volume * 100).rounded())) %, gain \(renderer.volume)")
        }
        if SoundFollow.correct(sound: synchronizer.currentTime().seconds, video: time,
                               soundRate: synchronizer.rate, videoRate: rate) {
            synchronizer.setRate(rate, time: CMTime(seconds: time, preferredTimescale: 48_000))
        }
    }

    /// A seek: what is queued belongs elsewhere.
    func flush() {
        lock.lock()
        defer { lock.unlock() }
        renderer.flush()
    }

    func stop() {
        lock.lock()
        defer { lock.unlock() }
        stopped = true
        synchronizer.setRate(0, time: .zero)
        renderer.flush()
    }
}
