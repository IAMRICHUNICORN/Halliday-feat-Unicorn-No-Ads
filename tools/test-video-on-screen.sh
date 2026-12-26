#!/bin/bash
# The count of refreshes each video picture was on the display, and that the display feeds it.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
mkdir -p "$root/build/tests" "$root/build/ModuleCache"
xcrun swiftc -swift-version 6 -parse-as-library -module-cache-path "$root/build/ModuleCache" \
    "$root/app/Sources/Halliday/VideoOnScreen.swift" \
    "$root/tools/tests/VideoOnScreenTests.swift" \
    -o "$root/build/tests/video-on-screen-tests"
"$root/build/tests/video-on-screen-tests"
grep -q "videoOnScreen.shown" "$root/app/Sources/Halliday/IndependentLensPresenter.swift"
grep -q "offered.videoPicture" "$root/app/Sources/Halliday/Renderer.swift"
grep -q "renderer.videoPicture = pictureCount" "$root/app/Sources/Halliday/VideoPlayer.swift"
