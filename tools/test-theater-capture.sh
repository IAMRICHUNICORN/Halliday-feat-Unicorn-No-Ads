#!/bin/bash
# Windows are not captured behind a video (web video stuttered), and the cadence count is right.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
mkdir -p "$root/build/tests" "$root/build/ModuleCache"
xcrun swiftc -swift-version 6 -parse-as-library -module-cache-path "$root/build/ModuleCache" \
    "$root/app/Sources/Halliday/TheaterCapture.swift" \
    "$root/app/Sources/Halliday/VideoCadence.swift" \
    "$root/tools/tests/TheaterCaptureTests.swift" \
    -o "$root/build/tests/theater-capture-tests"
"$root/build/tests/theater-capture-tests"
grep -q "TheaterCapture.paused" "$root/app/Sources/Halliday/WindowManager.swift"
grep -q "cadence.frame" "$root/app/Sources/Halliday/VideoPlayer.swift"
