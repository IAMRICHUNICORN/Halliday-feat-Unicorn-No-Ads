#!/bin/bash
# Halliday starts at a fifth of full volume, not at the volume it was left at.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
grep -q 'volume = 0.2 ' "$root/app/Sources/Halliday/Settings.swift"
! grep -q 'forKey: "volume") as' "$root/app/Sources/Halliday/Settings.swift"
echo "start volume: ok"
