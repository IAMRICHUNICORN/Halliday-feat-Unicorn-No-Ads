// Ad blocking in Halliday's browser, made at build time from filter lists (tools/build-adblock.sh):
// WebKit content rule lists block requests and elements, and on YouTube, whose ads come inside
// the video's own answers, the lists' scriptlets run before the page's scripts and take the ads
// out of those answers.

import WebKit

@MainActor
final class AdBlocker {
    static let shared = AdBlocker()

    /// Each controller with the user scripts it has of its own.
    private let controllers = NSMapTable<WKUserContentController, NSArray>.weakToStrongObjects()
    private var rules: [String: WKContentRuleList] = [:]
    private var loading = false
    private lazy var youtube: WKUserScript? = {
        guard let url = Bundle.main.url(forResource: "youtube", withExtension: "js"),
              let source = try? String(contentsOf: url, encoding: .utf8) else {
            log("[adblock] no YouTube scriptlets in this build")
            return nil
        }
        // All frames: embedded videos too. The script checks the frame's host itself.
        return WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: false)
    }()

    private init() {
        Settings.shared.adBlockChanged = { [weak self] in MainActor.assumeIsolated { self?.apply() } }
    }

    /// Call once the controller has all its own user scripts.
    func attach(_ controller: WKUserContentController) {
        controllers.setObject(controller.userScripts as NSArray, forKey: controller)
        apply()
        load()
    }

    private func apply() {
        let on = Settings.shared.adBlock
        for controller in controllers.keyEnumerator().allObjects.compactMap({ $0 as? WKUserContentController }) {
            let own = controllers.object(forKey: controller) as? [WKUserScript] ?? []
            controller.removeAllUserScripts()
            for script in AdBlockRules.scripts(own, blocker: youtube, on: on) { controller.addUserScript(script) }
            controller.removeAllContentRuleLists()
            if on { AdBlockRules.lists.compactMap { rules[$0] }.forEach { controller.add($0) } }
        }
    }

    private func load() {
        guard !loading else { return }
        loading = true
        for name in AdBlockRules.lists { load(name) }
    }

    private func load(_ name: String) {
        guard let url = Bundle.main.url(forResource: name, withExtension: "json"),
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
