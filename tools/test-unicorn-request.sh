#!/bin/bash
# The libav decoder's requests, and that the player gives a web video to it.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
mkdir -p "$root/build/tests" "$root/build/ModuleCache"
xcrun swiftc -swift-version 6 -parse-as-library -module-cache-path "$root/build/ModuleCache" \
    "$root/app/Sources/Halliday/UnicornRequest.swift" \
    "$root/tools/tests/UnicornRequestTests.swift" \
    -o "$root/build/tests/unicorn-request-tests"
"$root/build/tests/unicorn-request-tests"
python3 "$root/tools/tests/test_unicorn_web_wiring.py"
