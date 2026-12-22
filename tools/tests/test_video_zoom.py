"""Zoomed out, a video's straight lines bent: the angles were scaled, not the picture."""
from math import sqrt
from pathlib import Path

source = (Path(__file__).resolve().parents[2] / "app/Sources/Halliday/Shaders.swift").read_text()
assert "v = normalize(float3(v.xy / zoom, v.z));" in source

assert source.count("u.videoTilt * float4(v") == 1, "the tilt turns the picture once"


def mapped(v, zoom):
    x, y, z = v[0] / zoom, v[1] / zoom, v[2]
    n = sqrt(x * x + y * y + z * z)
    return (x / n, y / n, z / n)


def volume(a, b, c):
    return (a[0] * (b[1] * c[2] - b[2] * c[1]) - a[1] * (b[0] * c[2] - b[2] * c[0])
            + a[2] * (b[0] * c[1] - b[1] * c[0]))


# Three directions on one straight line stay on one.
line = [(x, 0.4, -1.0) for x in (-1.5, 0.2, 2.0)]
assert abs(volume(*[mapped(v, 0.7) for v in line])) < 1e-12
print("video zoom ok")
