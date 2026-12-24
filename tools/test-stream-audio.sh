#!/bin/bash
# "One download": the sound follows the video's clock; off unless chosen.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
out="$(mktemp -d)"
swiftc "$root/app/Sources/Halliday/SoundFollow.swift" "$root/app/Sources/Halliday/Loudness.swift" "$root/tools/tests/SoundFollowTests.swift" -o "$out/t"
"$out/t"
grep -q 'bool(forKey: "streamDirectSound")' "$root/app/Sources/Halliday/Settings.swift"
grep -q 'unicorn.follow(' "$root/app/Sources/Halliday/VideoPlayer.swift"
