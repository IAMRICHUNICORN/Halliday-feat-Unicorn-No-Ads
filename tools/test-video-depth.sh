#!/bin/bash
# A 3D video can be pushed farther: the control's steps, and that the shader gets them.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
mkdir -p "$root/build/tests" "$root/build/ModuleCache"
xcrun swiftc -swift-version 6 -parse-as-library -module-cache-path "$root/build/ModuleCache" \
    "$root/app/Sources/Halliday/VideoDepth.swift" \
    "$root/tools/tests/VideoDepthTests.swift" \
    -o "$root/build/tests/video-depth-tests"
"$root/build/tests/video-depth-tests"
grep -q "u.videoView.w" "$root/app/Sources/Halliday/Shaders.swift"
grep -q "(sphere?.depth ?? 0)" "$root/app/Sources/Halliday/Renderer.swift"
