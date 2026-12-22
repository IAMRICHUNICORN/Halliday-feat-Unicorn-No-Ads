// The name WebKit keeps a compiled rule list under: it changes with the rules, so new lists are
// compiled again and unchanged ones are only looked up.

import Foundation

enum AdBlockRules {
    /// The bundle's rule lists (tools/build-adblock.sh).
    static let lists = ["adblock", "adblock-privacy"]

    /// A page's user scripts: its own, with the blocker's first while ads are blocked.
    static func scripts<Script>(_ own: [Script], blocker: Script?, on: Bool) -> [Script] {
        if on, let blocker { return [blocker] + own }
        return own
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
