#!/bin/bash
# macOS's questions out of sight are found and put on the Mac's screen (PromptPlacement).
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
mkdir -p "$root/build/tests" "$root/build/ModuleCache"
xcrun swiftc -swift-version 6 -parse-as-library -module-cache-path "$root/build/ModuleCache" \
    "$root/app/Sources/Halliday/PromptPlacement.swift" \
    "$root/tools/tests/PromptPlacementTests.swift" \
    -o "$root/build/tests/prompt-placement-tests"
"$root/build/tests/prompt-placement-tests"
