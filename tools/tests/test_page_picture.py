"""A browser page showed pink, with nothing on it, until the trackpad moved."""
from pathlib import Path

source = (Path(__file__).resolve().parents[2] / "app/Sources/Halliday/PagePicture.swift").read_text()
assert "clear(made)" in source, "a new texture must not show what was in its memory"
assert "now - handedOver < 3" in source, "the first picture is drawn whole again for a while"
# While a window is resized a new texture is made every frame: none may be shown before it is drawn.
assert "return old" not in source and "return drawnOnce" not in source, "only a drawn texture is handed out"
assert source.count("return shown") == 3 and "shown = texture" in source and "shown = nil" in source
# Scrolling showed black: a changed page is drawn whole, never in part.
assert "renderer.addUpdate(renderer.bounds)\n            renderer.render()" in source
print("page picture ok")
