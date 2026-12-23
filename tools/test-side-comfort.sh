#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
mkdir -p "$repo_dir/build/tests" "$repo_dir/build/ModuleCache"
xcrun swiftc -swift-version 6 -parse-as-library -module-cache-path "$repo_dir/build/ModuleCache" \
    "$repo_dir/app/Sources/Halliday/SideComfort.swift" \
    "$repo_dir/tools/tests/SideComfortTests.swift" \
    -o "$repo_dir/build/tests/side-comfort-tests"
"$repo_dir/build/tests/side-comfort-tests"
# The shader's ramp is SideComfort's.
grep -q "smoothstep(45.0, 65.0" "$repo_dir/app/Sources/Halliday/Shaders.swift"
grep -q "softFrom = 45.0, softTo = 65.0" "$repo_dir/app/Sources/Halliday/SideComfort.swift"
grep -q "Float(SideComfort.softEdges)" "$repo_dir/app/Sources/Halliday/EyeCalibrationPanel.swift"
