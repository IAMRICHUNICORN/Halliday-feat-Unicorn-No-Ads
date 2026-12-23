import Foundation

/// Which quality AVPlayer fetches when it is only the sound of a stream (FFmpeg decodes the
/// picture). The lowest quality may carry much worse sound (measured: mono 51 kbit/s where the
/// best has stereo 165), so "Best sound" lets it go higher, though not to the largest
/// pictures, which would be fetched a second time.
enum StreamSound {
    struct Limits: Equatable {
        var peakBitRate: Double // 0: no limit
        var width: Double, height: Double
    }

    static func limits(best: Bool) -> Limits {
        best ? Limits(peakBitRate: 0, width: 1280, height: 720) : Limits(peakBitRate: 1, width: 426, height: 240)
    }
}
