#!/bin/bash
# In the video player: what a click says stays 2 s, the controls go after 2 s of rest.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
grep -q 'controls.onInfo = .*notify(text, seconds: 2)' "$root/app/Sources/Halliday/AppDelegate.swift"
grep -q 'now - lastPointerActivity < 2)' "$root/app/Sources/Halliday/AppDelegate.swift"
echo "video chrome times: ok"
