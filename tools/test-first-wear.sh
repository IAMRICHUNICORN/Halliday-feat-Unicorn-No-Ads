#!/bin/bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
out="$(mktemp -d)"
swiftc "$root/app/Sources/Halliday/FirstWear.swift" "$root/tools/tests/FirstWearTests.swift" -o "$out/t"
"$out/t"
grep -q "firstWear.tick" "$root/app/Sources/Halliday/AppDelegate.swift"
grep -q "pauseAllMediaPlayback" "$root/app/Sources/Halliday/AppDelegate.swift"
