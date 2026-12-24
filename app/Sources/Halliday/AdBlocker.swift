// Ad blocking in Halliday's browser, made at build time from filter lists (tools/build-adblock.sh):
// WebKit content rule lists block requests and elements, and on YouTube, whose ads come inside
// the video's own answers, the lists' scriptlets run before the page's scripts and take the ads
// out of those answers. Other sites' scriptlets run the same way (sites.js). The lists can be
// updated (AdBlockUpdate).

import WebKit

@MainActor
final class AdBlocker {
    static let shared = AdBlocker()

    /// Each controller with the user scripts it has of its own.
    private let controllers = NSMapTable<WKUserContentController, NSArray>.weakToStrongObjects()
    /// The site each controller's page is on.
    private let hosts = NSMapTable<WKUserContentController, NSString>.weakToStrongObjects()
    /// Sites allowed from private tabs: until Halliday quits, written nowhere.
    private var allowedPrivately: Set<String> = []
    private var rules: [String: WKContentRuleList] = [:]
    private var loading = false
    /// The blockers' page scripts and the pop-up hosts, read when first needed.
    private var pageScripts: [String: WKUserScript]?
    private var popups: Set<String>?

    private init() {
        Settings.shared.adBlockChanged = { [weak self] in MainActor.assumeIsolated { self?.apply() } }
    }

    /// Call once the controller has all its own user scripts.
    func attach(_ controller: WKUserContentController) {
        controllers.setObject(controller.userScripts as NSArray, forKey: controller)
        apply()
        load()
    }

    /// The hosts the lists block as pop-ups.
    var popupHosts: Set<String> {
        if let popups { return popups }
        let read = AdBlockUpdate.file("popups", "json").flatMap { try? Data(contentsOf: $0) }
            .flatMap { try? JSONDecoder().decode([String].self, from: $0) }
        let made = Set(read ?? [])
        popups = made
        return made
    }

    private func blockerScripts() -> [WKUserScript] {
        if pageScripts == nil {
            var made: [String: WKUserScript] = [:]
            for name in [AdBlockRules.youtubeScript, AdBlockRules.siteScript] {
                guard let url = AdBlockUpdate.file(name, "js"), let source = try? String(contentsOf: url, encoding: .utf8) else {
                    log("[adblock] no \(name) scriptlets in this build")
                    continue
                }
                // All frames: embedded players too. The script checks the frame's host itself.
                made[name] = WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: false)
            }
            pageScripts = made
        }
        var names = [AdBlockRules.youtubeScript]
        if Settings.shared.adSiteScripts { names.append(AdBlockRules.siteScript) }
        return names.compactMap { pageScripts?[$0] }
    }

    /// The lists were updated: the new rules take the old ones' place as they are compiled.
    func reload() {
        pageScripts = nil
        popups = nil
        loading = false
        load()
        apply()
    }

    private var allowed: Set<String> { allowedPrivately.union(Settings.shared.adAllowedSites) }

    func blocks(_ host: String?) -> Bool {
        AdBlockRules.blocks(host: host, on: Settings.shared.adBlock, allowed: allowed)
    }

    /// Before a page of `host` loads in the controller's tab.
    func show(_ host: String?, in controller: WKUserContentController) {
        let site = AdBlockRules.site(host) ?? ""
        guard hosts.object(forKey: controller) as String? != site else { return }
        hosts.setObject(site as NSString, forKey: controller)
        apply(controller)
    }

    /// Lets `host` show its ads, or blocks them there again (which turns blocking on).
    func set(blocked: Bool, host: String, isPrivate: Bool) {
        guard let site = AdBlockRules.site(host) else { return }
        if blocked {
            allowedPrivately.remove(site)
            Settings.shared.adAllowedSites.removeAll { $0 == site }
            if !Settings.shared.adBlock { Settings.shared.adBlock = true }
        } else if isPrivate {
            allowedPrivately.insert(site)
        } else if !Settings.shared.adAllowedSites.contains(site) {
            Settings.shared.adAllowedSites.append(site)
        }
        apply()
    }

    private func apply() {
        for controller in controllers.keyEnumerator().allObjects.compactMap({ $0 as? WKUserContentController }) {
            apply(controller)
        }
    }

    private func apply(_ controller: WKUserContentController) {
        let on = blocks(hosts.object(forKey: controller) as String?)
        let own = controllers.object(forKey: controller) as? [WKUserScript] ?? []
        controller.removeAllUserScripts()
        for script in AdBlockRules.scripts(own, blockers: blockerScripts(), on: on) { controller.addUserScript(script) }
        controller.removeAllContentRuleLists()
        if on { AdBlockRules.lists.compactMap { rules[$0] }.forEach { controller.add($0) } }
    }

    private func load() {
        guard !loading else { return }
        loading = true
        for name in AdBlockRules.lists { load(name) }
    }

    private func load(_ name: String) {
        guard let url = AdBlockUpdate.file(name, "json"),
              let data = try? Data(contentsOf: url), let store = WKContentRuleListStore.default() else {
            log("[adblock] no \(name) rules in this build")
            return
        }
        let identifier = AdBlockRules.identifier(data)
        store.lookUpContentRuleList(forIdentifier: identifier) { found, _ in
            MainActor.assumeIsolated {
                if let found { AdBlocker.shared.ready(name, found); return }
                let json = String(decoding: data, as: UTF8.self)
                store.compileContentRuleList(forIdentifier: identifier, encodedContentRuleList: json) { made, error in
                    MainActor.assumeIsolated {
                        if let made { AdBlocker.shared.ready(name, made) }
                        else { log("[adblock] \(name) did not compile: \(error.map { String(describing: $0) } ?? "unknown error")") }
                    }
                }
            }
        }
    }

    private func ready(_ name: String, _ list: WKContentRuleList) {
        rules[name] = list
        apply()
        log("[adblock] \(name) rules ready")
    }
}
