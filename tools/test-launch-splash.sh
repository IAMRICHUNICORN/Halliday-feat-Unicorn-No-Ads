#!/bin/bash
# The text of a start and the release's defaults (release 3.3).
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
python3 - "$root/app/Sources/Halliday" <<'PY'
import sys
from pathlib import Path
src = Path(sys.argv[1])
app = (src / "AppDelegate.swift").read_text()
settings = (src / "Settings.swift").read_text()
assert "splash = LaunchSplashPolicy(active:" in app and "splash.tick(" in app
assert "ReleaseDefaults.keysToForget" in settings
assert "blackBackground = true" in settings
PY
mkdir -p "$root/build/tests" "$root/build/ModuleCache"
if command -v xcrun >/dev/null; then
  xcrun swiftc -swift-version 6 -parse-as-library -module-cache-path "$root/build/ModuleCache" \
    "$root/app/Sources/Halliday/LaunchSplashPolicy.swift" "$root/tools/tests/LaunchSplashPolicyTests.swift" \
    -o "$root/build/tests/launch-splash-tests"
  "$root/build/tests/launch-splash-tests"
fi
