#!/bin/bash
# The ad blocker: the list converter, the rules' name, and that the app uses both.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
mkdir -p "$root/build/tests" "$root/build/ModuleCache"
(cd "$root" && cargo test -q --manifest-path tools/adblock-rules/Cargo.toml)
xcrun swiftc -swift-version 6 -parse-as-library -module-cache-path "$root/build/ModuleCache" \
    "$root/app/Sources/Halliday/AdBlockRules.swift" \
    "$root/tools/tests/AdBlockRulesTests.swift" \
    -o "$root/build/tests/adblock-rules-tests"
"$root/build/tests/adblock-rules-tests"
node "$root/tools/tests/siteRulesTest.js"
python3 "$root/tools/tests/test_adblock_wiring.py"
