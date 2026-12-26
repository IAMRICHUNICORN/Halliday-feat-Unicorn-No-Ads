#!/bin/bash
# "Direct": used only while the video is all there is to see, on by default, and the shader of
# its own maps the video as the scene's does.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
python3 - "$root/app/Sources/Halliday" <<'PY'
import sys
from pathlib import Path
src = Path(sys.argv[1])
direct = (src / "DirectVideoShader.swift").read_text()
scene = (src / "Shaders.swift").read_text()
# Lines of the mapping that must stay the same in both.
for line in ["float back = 1.0 / zoom - 1.0;",
             "float turn = eye < 0.5 ? u.videoView.w : -u.videoView.w;",
             "v = (u.videoTilt * float4(v, 0.0)).xyz;",
             "float r = fisheye_radius(theta, u.videoParams.z, u.videoAlign.z);",
             "float a = -u.videoAlign.x * (1.0 - flatness), b = -u.videoAlign.y * (1.0 - flatness);",
             "v = float3(v.x * cos(b) - v.y * sin(b), v.x * sin(b) + v.y * cos(b), v.z);",
             "v = float3(v.x, v.y * cos(a) - v.z * sin(a), v.y * sin(a) + v.z * cos(a));",
             "smoothstep(45.0, 65.0, abs(atan2(v.x, -v.z)) * 180.0 / M_PI_F)"]:
    assert line in direct and line in scene, line
assert "direct_video_fs" in (src / "Renderer.swift").read_text()
assert 'defaults.object(forKey: "directVideo") as? Bool ?? true' in (src / "Settings.swift").read_text()
assert "direct: Settings.shared.directVideo" in (src / "VideoPlayer.swift").read_text()
assert 'case "direct"' in (src / "VideoControls.swift").read_text()
PY
mkdir -p "$root/build/tests" "$root/build/ModuleCache"
if command -v xcrun >/dev/null; then
  xcrun swiftc -O -swift-version 6 -module-cache-path "$root/build/ModuleCache" \
    "$root/app/Sources/Halliday/DirectVideoPolicy.swift" "$root/tools/tests/DirectVideoPolicyTests.swift" \
    -o "$root/build/tests/direct-video-tests"
  "$root/build/tests/direct-video-tests"
fi
