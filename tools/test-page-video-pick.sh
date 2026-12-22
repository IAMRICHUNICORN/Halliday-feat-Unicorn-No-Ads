#!/bin/bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
mkdir -p "$root/build/tests" "$root/build/ModuleCache"
xcrun swiftc -swift-version 6 -parse-as-library -module-cache-path "$root/build/ModuleCache" \
    "$root/app/Sources/Halliday/PageVideoPick.swift" \
    "$root/tools/tests/PageVideoPickTests.swift" \
    -o "$root/build/tests/page-video-pick-tests"
"$root/build/tests/page-video-pick-tests"
