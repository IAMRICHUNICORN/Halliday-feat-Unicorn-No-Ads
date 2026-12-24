#!/bin/bash
# Needs node.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
node "$root/tools/tests/pageVolumeTest.js" "$root/app/Resources/page-volume.js"
grep -q '"page-volume"' "$root/app/Sources/Halliday/BrowserWindow.swift"
grep -q 'app/Resources/page-volume.js' "$root/Makefile"
