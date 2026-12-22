#!/bin/bash
# A web video with no sound AVFoundation can play still has a clock (the FFmpeg player).
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
mkdir -p "$root/build/tests" "$root/build/ModuleCache"
xcrun swiftc -swift-version 6 -parse-as-library -module-cache-path "$root/build/ModuleCache" \
    "$root/app/Sources/Halliday/SilentClock.swift" \
    "$root/tools/tests/SilentClockTests.swift" \
    -o "$root/build/tests/silent-clock-tests"
"$root/build/tests/silent-clock-tests"
grep -q "SilentClock.file(seconds: candidate.duration)" "$root/app/Sources/Halliday/VideoPlayer.swift"
