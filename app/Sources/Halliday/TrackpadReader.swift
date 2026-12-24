import CoreGraphics
import Foundation

/// Where the fingers are on the trackpad, from macOS's private MultitouchSupport framework (no
/// public API tells an app the number of fingers wherever the pointer is). Loaded when asked
/// for; without it, or without a trackpad, nothing is reported. Keep every use of it here.
@MainActor
final class TrackpadReader {
    /// The fingers touching (0…1, y up), whether the pad is pressed, the pad's time in seconds.
    var onFrame: (([SIMD2<Float>], Bool, Double) -> Void)?
    /// How many fingers are on the pad now.
    private(set) var fingers = 0
    private var devices: CFArray?
    fileprivate static weak var current: TrackpadReader?

    func start() {
        guard devices == nil,
              let library = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_NOW),
              let list = dlsym(library, "MTDeviceCreateList"),
              let register = dlsym(library, "MTRegisterContactFrameCallback"),
              let begin = dlsym(library, "MTDeviceStart") else { return }
        typealias List = @convention(c) () -> Unmanaged<CFArray>?
        typealias Register = @convention(c) (UnsafeMutableRawPointer, TrackpadContact) -> Void
        typealias Begin = @convention(c) (UnsafeMutableRawPointer, Int32) -> Int32
        guard let found = unsafeBitCast(list, to: List.self)()?.takeRetainedValue() else { return }
        devices = found
        Self.current = self
        for i in 0..<CFArrayGetCount(found) {
            guard let value = CFArrayGetValueAtIndex(found, i) else { continue }
            let device = UnsafeMutableRawPointer(mutating: value)
            unsafeBitCast(register, to: Register.self)(device, trackpadContact)
            _ = unsafeBitCast(begin, to: Begin.self)(device, 0)
        }
        log("[trackpad] \(CFArrayGetCount(found)) device(s)")
    }

    fileprivate func report(_ points: [SIMD2<Float>], time: Double) {
        fingers = points.count
        let pressed = CGEventSource.buttonState(.hidSystemState, button: .left)
            || CGEventSource.buttonState(.hidSystemState, button: .right)
        onFrame?(points, pressed, time)
    }
}

private typealias TrackpadContact = @convention(c) (UnsafeMutableRawPointer?, UnsafeMutableRawPointer?, Int32, Double, Int32) -> Int32

/// Called on the framework's own thread. A contact is 96 bytes: its state at 20 (3 landing,
/// 4 touching), its place on the pad (two floats, 0…1) at 32.
private let trackpadContact: TrackpadContact = { _, data, count, time, _ in
    var points: [SIMD2<Float>] = []
    if let data {
        for i in 0..<Int(max(count, 0)) {
            let at = i * 96
            let state = data.load(fromByteOffset: at + 20, as: Int32.self)
            guard state == 3 || state == 4 else { continue }
            points.append(SIMD2(data.load(fromByteOffset: at + 32, as: Float.self),
                                data.load(fromByteOffset: at + 36, as: Float.self)))
        }
    }
    let touching = points
    DispatchQueue.main.async {
        MainActor.assumeIsolated { TrackpadReader.current?.report(touching, time: time) }
    }
    return 0
}
