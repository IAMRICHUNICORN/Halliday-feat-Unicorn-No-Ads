#!/bin/bash
# "Smooth" keeps 60 fps pictures two frames each on 120 Hz, and the player uses it.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
mkdir -p "$root/build/tests" "$root/build/ModuleCache"
xcrun swiftc -swift-version 6 -parse-as-library -module-cache-path "$root/build/ModuleCache" \
    "$root/app/Sources/Halliday/SmoothClock.swift" \
    "$root/app/Sources/Halliday/VideoCadence.swift" \
    "$root/tools/tests/SmoothClockTests.swift" \
    -o "$root/build/tests/smooth-clock-tests"
"$root/build/tests/smooth-clock-tests"
grep -q "smoothClock.time" "$root/app/Sources/Halliday/VideoPlayer.swift"
grep -q 'case "smooth"' "$root/app/Sources/Halliday/VideoControls.swift"
