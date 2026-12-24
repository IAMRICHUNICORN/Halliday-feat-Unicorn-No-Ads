#!/bin/bash
# Needs node (as tools/build-adblock.sh does).
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
node "$root/tools/tests/pageFullscreenTest.js" "$root/app/Resources/page-fullscreen.js"
grep -q '"page-fullscreen"' "$root/app/Sources/Halliday/BrowserWindow.swift"
# Off unless chosen.
grep -q 'bool(forKey: "pageFullscreenInWindow")' "$root/app/Sources/Halliday/Settings.swift"
