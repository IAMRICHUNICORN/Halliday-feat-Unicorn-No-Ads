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
# Black background, and the pointer gone while the mouse rests.
grep -q 'baseDimming = s.blackBackground ? 1 : s.dimming' "$root/app/Sources/Halliday/AppDelegate.swift"
grep -q 'seeThrough = Settings.shared.blackBackground ? 0' "$root/app/Sources/Halliday/AppDelegate.swift"
grep -q 'if resting { (renderer.saber, renderer.cursorDirection) = (nil, nil) }' "$root/app/Sources/Halliday/AppDelegate.swift"
# No light line along the top of a full-screen page.
grep -q 'w.layer.trimTop = w.windowID == full' "$root/app/Sources/Halliday/AppDelegate.swift"
grep -q 'trimTop > 0 ? 0 : hoverAmount' "$root/app/Sources/Halliday/Renderer.swift"
