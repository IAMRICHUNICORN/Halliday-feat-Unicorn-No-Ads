// The name WebKit keeps a compiled rule list under: it changes with the rules, so new lists are
// compiled again and unchanged ones are only looked up.

import Foundation

enum AdBlockRules {
    /// The bundle's rule lists (tools/build-adblock.sh).
    static let lists = ["adblock", "adblock-privacy"]
    /// The page scripts: YouTube's scriptlets, and the other sites'.
    static let youtubeScript = "youtube"
    static let siteScript = "sites"

    /// Sign-in pages other sites open in a window of their own.
    static let signInHosts: Set<String> = [
        "accounts.google.com", "appleid.apple.com", "login.microsoftonline.com", "login.live.com",
        "www.facebook.com", "github.com", "www.paypal.com",
    ]

    /// uBlock Origin's and Brave's lists may use scriptlets that need trust.
    static func trusted(_ name: String) -> Bool { name.hasPrefix("ubo-") || name.hasPrefix("brave-") }

    /// A list begins with "[Adblock …]" or a "!" comment; an error page does not.
    static func looksLikeList(_ data: Data) -> Bool {
        data.first == UInt8(ascii: "[") || data.first == UInt8(ascii: "!")
    }

    /// Whether `host` or a domain above it is among `hosts`.
    static func listed(_ host: String, in hosts: Set<String>) -> Bool {
        var parts = host.lowercased().split(separator: ".")
        while parts.count >= 2 {
            if hosts.contains(parts.joined(separator: ".")) { return true }
            parts.removeFirst()
        }
        return false
    }

    /// The domain a host belongs to: its last two labels, three under "co.uk" and the like.
    static func domain(_ host: String) -> String {
        let parts = host.lowercased().split(separator: ".")
        var keep = 2
        if parts.count >= 3, parts[parts.count - 1].count == 2,
           ["co", "com", "org", "net", "ac", "gov"].contains(String(parts[parts.count - 2])) { keep = 3 }
        return parts.suffix(keep).joined(separator: ".")
    }

    /// Whether a page on `opener` may open a window on `target` while pop-ups are blocked: a
    /// link the user clicked, a window of the same domain or a sign-in page, and never a host
    /// the lists block as a pop-up. A window with no address yet is how ads open theirs.
    static func allowsPopup(from opener: String?, to target: String?, linkClicked: Bool, listed hosts: Set<String>) -> Bool {
        if let target, listed(target, in: hosts) { return false }
        if linkClicked { return true }
        guard let target, !target.isEmpty else { return false }
        if let opener, domain(opener) == domain(target) { return true }
        return signInHosts.contains(target.lowercased())
    }

    /// A page's user scripts: its own, with the blocker's first while ads are blocked.
    static func scripts<Script>(_ own: [Script], blockers: [Script], on: Bool) -> [Script] {
        on ? blockers + own : own
    }

    /// A site's name for the list of sites allowed their ads: its host, without "www.".
    static func site(_ host: String?) -> String? {
        guard var host = host?.lowercased(), !host.isEmpty else { return nil }
        if host.hasPrefix("www.") { host.removeFirst(4) }
        return host
    }

    /// Whether ads are blocked on a page of `host`.
    static func blocks(host: String?, on: Bool, allowed: Set<String>) -> Bool {
        guard on else { return false }
        guard let site = site(host) else { return true }
        return !allowed.contains(site)
    }

    static func identifier(_ data: Data) -> String {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325 // FNV-1a
        for byte in data { hash = (hash ^ UInt64(byte)) &* 0x0000_0100_0000_01b3 }
        return "halliday-adblock-" + String(hash, radix: 16)
    }
}
