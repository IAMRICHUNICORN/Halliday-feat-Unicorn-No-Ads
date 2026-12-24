// The compiled rules' name follows their content.

import Foundation

@main struct AdBlockRulesTests {
    static func main() {
        let a = AdBlockRules.identifier(Data("[1]".utf8))
        precondition(a == AdBlockRules.identifier(Data("[1]".utf8)))
        precondition(a != AdBlockRules.identifier(Data("[2]".utf8)))
        precondition(AdBlockRules.identifier(Data()) == "halliday-adblock-cbf29ce484222325")
        precondition(AdBlockRules.scripts(["a", "b"], blockers: ["x", "y"], on: true) == ["x", "y", "a", "b"])
        precondition(AdBlockRules.scripts(["a", "b"], blockers: ["x"], on: false) == ["a", "b"])
        precondition(AdBlockRules.scripts(["a"], blockers: [], on: true) == ["a"])
        func popup(_ from: String?, _ to: String?, link: Bool = false) -> Bool {
            AdBlockRules.allowsPopup(from: from, to: to, linkClicked: link, listed: ["popads.test"])
        }
        precondition(popup("video.example.com", "www.example.com"))
        precondition(popup("example.com", "accounts.google.com"))
        precondition(popup("example.com", "other.test", link: true))
        precondition(!popup("example.com", "other.test"))
        precondition(!popup("example.com", nil))
        precondition(!popup("example.com", "a.popads.test", link: true))
        precondition(!popup("shop.co.uk", "ads.co.uk"))
        precondition(AdBlockRules.trusted("ubo-filters.txt") && !AdBlockRules.trusted("easylist.txt"))
        precondition(AdBlockRules.looksLikeList(Data("! x".utf8)) && !AdBlockRules.looksLikeList(Data("<html>".utf8)))
        precondition(AdBlockRules.site("WWW.Example.com") == "example.com")
        precondition(AdBlockRules.blocks(host: "example.com", on: true, allowed: []))
        precondition(!AdBlockRules.blocks(host: "www.example.com", on: true, allowed: ["example.com"]))
        precondition(AdBlockRules.blocks(host: "other.test", on: true, allowed: ["example.com"]))
        precondition(!AdBlockRules.blocks(host: "other.test", on: false, allowed: []))
        precondition(AdBlockRules.blocks(host: nil, on: true, allowed: []))
        print("ad block rules tests passed")
    }
}
