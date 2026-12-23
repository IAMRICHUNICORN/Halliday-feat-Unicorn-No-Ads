#!/bin/bash
# "Sharp": the shader's filter weights are a Catmull-Rom's, and the switch reaches the shader.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
python3 - "$root/app/Sources/Halliday" <<'PY'
import re, sys
from pathlib import Path
src = Path(sys.argv[1])
shader = (src / "Shaders.swift").read_text()
body = shader[shader.index("static float3 sharp_video("):]
exprs = {n: re.search(rf"float2 {n} = (.+);", body).group(1) for n in ("w0", "w1", "w2", "w3")}
for i in range(101):
    f = i / 100
    w = [eval(exprs[n], {"f": f}) for n in ("w0", "w1", "w2", "w3")]
    assert abs(sum(w) - 1) < 1e-9, (f, w)                       # keeps brightness
    assert abs(sum((k - 1) * v for k, v in enumerate(w)) - f) < 1e-9, (f, w)  # no shift
assert eval(exprs["w1"], {"f": 0.0}) == 1                        # a texel's centre is itself
assert "sharp_video(videoTexture" in shader
assert "$0.sharp ? 1 : 0" in (src / "Renderer.swift").read_text()
assert "sharp: Settings.shared.sharpVideo" in (src / "VideoPlayer.swift").read_text()
assert 'case "sharp"' in (src / "VideoControls.swift").read_text()
PY
