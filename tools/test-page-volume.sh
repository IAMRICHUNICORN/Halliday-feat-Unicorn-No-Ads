#!/bin/bash
# Needs node.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
node "$root/tools/tests/pageVolumeTest.js" "$root/app/Resources/page-volume.js"
grep -q '"page-volume"' "$root/app/Sources/Halliday/BrowserWindow.swift"
grep -q 'app/Resources/page-volume.js' "$root/Makefile"
# The browser's volume is apart from the players', full at every start.
grep -q 'mediaGain = Settings.shared.browserVolume' "$root/app/Sources/Halliday/AppDelegate.swift"
grep -q 'browserVolume = 1$' "$root/app/Sources/Halliday/Settings.swift"
# A changed setting never lays the windows out again.
! grep -q 'if s.mode == .seated { anchorNeeded = true }' "$root/app/Sources/Halliday/AppDelegate.swift"
