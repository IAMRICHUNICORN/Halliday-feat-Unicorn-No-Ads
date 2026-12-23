#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
mkdir -p "$repo_dir/build/tests" "$repo_dir/build/ModuleCache"
xcrun swiftc -swift-version 6 -parse-as-library -module-cache-path "$repo_dir/build/ModuleCache" \
    "$repo_dir/app/Sources/Halliday/SideComfort.swift" \
    "$repo_dir/tools/tests/SideComfortTests.swift" \
    -o "$repo_dir/build/tests/side-comfort-tests"
"$repo_dir/build/tests/side-comfort-tests"
