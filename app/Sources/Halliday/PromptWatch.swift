// While the headset is connected, looks once a second for a question from macOS that is not on
// the Mac's own screen (PromptPlacement), moves it there through Accessibility and brings the
// companion forward, which also gives the mouse back. It covers every question, whatever raised
// it: a folder, the game's sound, another app to control. Without Accessibility the window can't
// be moved, but the mouse is still given back and the headset says where to look.

import AppKit
import ApplicationServices

@MainActor
final class PromptWatch {
    private struct Found: Sendable {
        let number: UInt32
        let pid: pid_t
    }

    private var timer: Timer?
    private var busy = false
    private var announced: Set<UInt32> = []
    /// Asked at each tick (PromptPlacement.watches).
    var allowed: (() -> Bool)?

    func start() {
        guard timer == nil else { return }
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in Task { @MainActor in self?.tick() } }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func tick() {
        guard !busy, allowed?() != false, Permissions.shared.askerIsElsewhere?() == true, let mac = Self.macScreen() else { return }
        busy = true
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let found = Self.moveStrays(to: mac)
            DispatchQueue.main.async { self?.finished(found) }
        }
    }

    private func finished(_ found: [Found]) {
        busy = false
        let new = found.filter { !announced.contains($0.number) }
        guard !new.isEmpty else { return }
        announced.formUnion(new.map(\.number))
        log("[permissions] macOS's question was out of sight: moving it to the Mac's screen")
        Permissions.shared.bringAskerForward?()
    }

    /// The Mac's own screen (not the headset's, not one of Halliday's virtual ones).
    private static func macScreen() -> CGRect? {
        let own = NSScreen.screens.first { screen in
            guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else { return false }
            return !Headsets.current.isDisplay(screen) && CGDisplayVendorNumber(id) != 0x4841 // Halliday's virtual displays
        }
        guard let own, let primary = NSScreen.screens.first else { return nil }
        let f = own.frame
        return CGRect(x: f.minX, y: primary.frame.maxY - f.maxY, width: f.width, height: f.height)
    }

    private nonisolated static func moveStrays(to mac: CGRect) -> [Found] {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] else { return [] }
        var found: [Found] = []
        for info in list {
            guard let number = info[kCGWindowNumber as String] as? UInt32,
                  let pid = info[kCGWindowOwnerPID as String] as? pid_t,
                  let owner = info[kCGWindowOwnerName as String] as? String,
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary),
                  PromptPlacement.isPrompt(owner: owner, bundle: NSRunningApplication(processIdentifier: pid)?.bundleIdentifier, frame: frame),
                  PromptPlacement.target(for: frame, mac: mac) != nil
            else { continue }
            found.append(Found(number: number, pid: pid))
        }
        for pid in Set(found.map(\.pid)) {
            let app = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(app, AXWindow.timeout)
            var value: CFTypeRef?
            guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value) == .success,
                  let windows = value as? [AXUIElement] else { continue }
            for element in windows {
                let window = AXWindow(element: element)
                if let frame = window.frame, let to = PromptPlacement.target(for: frame, mac: mac) { _ = window.setFrame(to) }
            }
        }
        return found
    }
}
