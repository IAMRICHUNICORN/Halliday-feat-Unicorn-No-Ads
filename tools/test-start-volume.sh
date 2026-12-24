#!/bin/bash
# What every start begins with: a fifth of full volume, side comfort at a blink.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
grep -q 'volume = 0.2 ' "$root/app/Sources/Halliday/Settings.swift"
! grep -q 'forKey: "volume") as' "$root/app/Sources/Halliday/Settings.swift"
grep -q 'sideComfort = true ' "$root/app/Sources/Halliday/Settings.swift"
grep -q 'sideComfortMasked = true' "$root/app/Sources/Halliday/Settings.swift"
echo "start values: ok"
