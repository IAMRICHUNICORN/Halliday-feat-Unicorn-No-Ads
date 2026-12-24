#!/bin/bash
# "Download": which address is taken, and what the page's script reports.
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
mkdir -p "$repo_dir/build/tests" "$repo_dir/build/ModuleCache"
xcrun swiftc -swift-version 6 -parse-as-library -module-cache-path "$repo_dir/build/ModuleCache" \
    "$repo_dir/app/Sources/Halliday/VideoDownload.swift" \
    "$repo_dir/tools/tests/VideoDownloadTests.swift" \
    -o "$repo_dir/build/tests/video-download-tests"
"$repo_dir/build/tests/video-download-tests"
node "$repo_dir/tools/tests/videoFinderTest.js"
grep -q "VideoDownload.choose(" "$repo_dir/app/Sources/Halliday/BrowserWindow.swift"
grep -q "browser.download(from: from.tab, playing: from.video)" "$repo_dir/app/Sources/Halliday/AppDelegate.swift"
grep -q 'iconButton(ctx, "download"' "$repo_dir/app/Sources/Halliday/PanelBar.swift"
