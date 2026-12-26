#!/bin/bash
# A 3D video's right picture can be moved and turned to meet the left: the values, what is kept,
# and that both places that draw a video get them.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
mkdir -p "$root/build/tests" "$root/build/ModuleCache"
xcrun swiftc -swift-version 6 -parse-as-library -module-cache-path "$root/build/ModuleCache" \
    "$root/app/Sources/Halliday/VideoAlign.swift" \
    "$root/tools/tests/VideoAlignTests.swift" \
    -o "$root/build/tests/video-align-tests"
"$root/build/tests/video-align-tests"
grep -q "u.videoAlign" "$root/app/Sources/Halliday/Shaders.swift"
grep -q "u.videoAlign" "$root/app/Sources/Halliday/DirectVideoShader.swift"
grep -q "sphere?.align.x" "$root/app/Sources/Halliday/Renderer.swift"
