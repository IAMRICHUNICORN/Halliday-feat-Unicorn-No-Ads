"""Zoomed out, a video bent its edges (scaled angles), then stretched faces (a scaled flat
picture): the viewer now steps back inside the sphere."""
from math import atan2, cos, degrees, pi, radians, sin, sqrt
from pathlib import Path

source = (Path(__file__).resolve().parents[2] / "app/Sources/Halliday/Shaders.swift").read_text()
assert "float back = 1.0 / zoom - 1.0;" in source
assert "v = normalize(float3(0.0, 0.0, back) + t * v);" in source
assert source.count("u.videoTilt * float4(v") == 1, "the tilt turns the picture once"


def sampled(angle, zoom):
    """The angle of the video seen at `angle` from its middle (the shader's arithmetic)."""
    back = 1 / zoom - 1
    x, z = sin(angle), -cos(angle)
    ahead = back * z
    t = -ahead + sqrt(ahead * ahead + 1 - back * back)
    return atan2(t * x, -(back + t * z))


def stretch(angle, zoom, h=1e-5):
    """How much longer than wide a small round thing at `angle` of the view comes out."""
    radial = 2 * h / (sampled(angle + h, zoom) - sampled(angle - h, zoom))
    across = sin(angle) / sin(sampled(angle, zoom))
    return radial / across


assert abs(sampled(radians(1), 0.7) - radians(1) / 0.7) < 1e-4, "the middle is 70 %"
for a in (10, 20, 30, 45):
    assert abs(stretch(radians(a), 0.7) - 1) < 0.05, (a, stretch(radians(a), 0.7))
print("video zoom ok: picture ends %.0f degrees to the side at 70 %%" % degrees(atan2(1, 1 / 0.7 - 1)))
