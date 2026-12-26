#!/bin/bash
# What every start begins with: a fifth of full volume, side comfort at a blink until another is chosen.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
grep -q 'volume = 0.2 ' "$root/app/Sources/Halliday/Settings.swift"
! grep -q 'forKey: "volume") as' "$root/app/Sources/Halliday/Settings.swift"
grep -q 'forKey: "sideComfort") as? Bool ?? SideComfort.onByDefault' "$root/app/Sources/Halliday/Settings.swift"
grep -q 'static let onByDefault = true' "$root/app/Sources/Halliday/SideComfort.swift"
grep -q 'forKey: "sideComfortMasked") as? Bool ?? true' "$root/app/Sources/Halliday/Settings.swift"
echo "start values: ok"
