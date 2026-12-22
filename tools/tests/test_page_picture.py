"""A browser page showed pink, with nothing on it, until the trackpad moved."""
from pathlib import Path

source = (Path(__file__).resolve().parents[2] / "app/Sources/Halliday/PagePicture.swift").read_text()
assert "clear(made)" in source, "a new texture must not show what was in its memory"
assert "now - handedOver < 3" in source, "the first picture is drawn whole again for a while"
print("page picture ok")
