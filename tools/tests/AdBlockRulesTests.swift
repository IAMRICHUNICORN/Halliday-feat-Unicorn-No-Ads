// The compiled rules' name follows their content.

import Foundation

@main struct AdBlockRulesTests {
    static func main() {
        let a = AdBlockRules.identifier(Data("[1]".utf8))
        precondition(a == AdBlockRules.identifier(Data("[1]".utf8)))
        precondition(a != AdBlockRules.identifier(Data("[2]".utf8)))
        precondition(AdBlockRules.identifier(Data()) == "halliday-adblock-cbf29ce484222325")
        precondition(AdBlockRules.scripts(["a", "b"], blocker: "x", on: true) == ["x", "a", "b"])
        precondition(AdBlockRules.scripts(["a", "b"], blocker: "x", on: false) == ["a", "b"])
        precondition(AdBlockRules.scripts(["a"], blocker: nil, on: true) == ["a"])
        print("ad block rules tests passed")
    }
}
