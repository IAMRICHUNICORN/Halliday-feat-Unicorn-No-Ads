#!/bin/bash
# A fisheye video's lens: the angles and curves, what is kept, and that both places that draw a
# video use the same curve.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
mkdir -p "$root/build/tests" "$root/build/ModuleCache"
xcrun swiftc -swift-version 6 -parse-as-library -module-cache-path "$root/build/ModuleCache" \
    "$root/app/Sources/Halliday/VideoLens.swift" \
    "$root/tools/tests/VideoLensTests.swift" \
    -o "$root/build/tests/video-lens-tests"
"$root/build/tests/video-lens-tests"
grep -q "fisheye_radius(theta" "$root/app/Sources/Halliday/Shaders.swift"
grep -q "fisheye_radius(theta" "$root/app/Sources/Halliday/DirectVideoShader.swift"
grep -q "lens.curve.rawValue" "$root/app/Sources/Halliday/VideoPlayer.swift"
