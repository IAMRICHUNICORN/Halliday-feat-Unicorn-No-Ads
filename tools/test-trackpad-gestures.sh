#!/bin/bash
# The player's trackpad gestures, and the app asking the tested type.
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
mkdir -p "$repo_dir/build/tests" "$repo_dir/build/ModuleCache"
xcrun swiftc -swift-version 6 -parse-as-library -module-cache-path "$repo_dir/build/ModuleCache" \
    "$repo_dir/app/Sources/Halliday/TrackpadGestures.swift" \
    "$repo_dir/tools/tests/TrackpadGesturesTests.swift" \
    -o "$repo_dir/build/tests/trackpad-gestures-tests"
"$repo_dir/build/tests/trackpad-gestures-tests"
grep -q "trackpadGestures.frame(" "$repo_dir/app/Sources/Halliday/AppDelegate.swift"
grep -A6 "case .reset:" "$repo_dir/app/Sources/Halliday/AppDelegate.swift" | grep -q "recenterUI()"
