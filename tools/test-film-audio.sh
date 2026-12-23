#!/bin/bash
# A film repacked or converted for playback keeps its sound without further loss.
set -euo pipefail
src="$(cd "$(dirname "$0")/.." && pwd)/app/Sources/Halliday"
grep -q '\["-c:a", "alac"\], \["-c:a", "aac"' "$src/VideoPlayer.swift"
grep -q -- '-lossless"' "$src/VideoPlayer.swift"
grep -q '\["-c:a", "alac", "-map_metadata"' "$src/VideoConversion.swift"
