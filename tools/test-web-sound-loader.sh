#!/bin/bash
# The sound of a web video AVFoundation can't read itself, fetched by Halliday.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
mkdir -p "$root/build/tests" "$root/build/ModuleCache"
xcrun swiftc -swift-version 6 -parse-as-library -module-cache-path "$root/build/ModuleCache" \
    "$root/app/Sources/Halliday/WebSoundLoader.swift" \
    "$root/tools/tests/WebSoundLoaderTests.swift" \
    -o "$root/build/tests/web-sound-loader-tests"
"$root/build/tests/web-sound-loader-tests"
grep -q "WebSoundLoader(url: url, headers: headers, cookies: cookies)" "$root/app/Sources/Halliday/VideoPlayer.swift"
