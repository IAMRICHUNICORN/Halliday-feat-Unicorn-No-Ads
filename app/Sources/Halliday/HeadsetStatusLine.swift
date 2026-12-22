enum HeadsetStatusLine {
    static func text(onHeadset: Bool, displayPresent: Bool, usbConnected: Bool, link: String?) -> String {
        if onHeadset {
            return usbConnected ? "Connected" : "Display connected, USB: \(link ?? "not open")"
        }
        return displayPresent ? "Display found, not in use" : "Not connected"
    }
}
