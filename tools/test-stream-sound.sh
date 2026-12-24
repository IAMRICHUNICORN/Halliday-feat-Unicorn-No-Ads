#!/bin/bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
out="$(mktemp -d)"
swiftc "$root/app/Sources/Halliday/StreamSound.swift" "$root/tools/tests/StreamSoundTests.swift" -o "$out/t"
"$out/t"
grep -q "StreamMaster.asset" "$root/app/Sources/Halliday/VideoPlayer.swift"
grep -q "preferredPeakBitRate = 1" "$root/app/Sources/Halliday/VideoPlayer.swift"
grep -q 'hasPrefix("sound:")' "$root/app/Sources/Halliday/VideoControls.swift"
