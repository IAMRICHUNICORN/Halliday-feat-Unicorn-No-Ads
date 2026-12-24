#!/bin/bash
# A page's full screen: the window ahead, the controls only after a movement.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
out="$(mktemp -d)"
swiftc "$root/app/Sources/Halliday/PageCinema.swift" "$root/tools/tests/PageCinemaTests.swift" -o "$out/t"
"$out/t"
grep -q '__hallidayToggleFullscreen()' "$root/app/Sources/Halliday/BrowserWindow.swift"
grep -q 'type: "fullscreen"' "$root/app/Resources/page-fullscreen.js"
grep -q 'case "fullscreen":' "$root/app/Sources/Halliday/BrowserWindow.swift"
grep -q 'PageCinema.controlsShown(' "$root/app/Sources/Halliday/AppDelegate.swift"
