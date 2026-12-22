"""A web video goes to the libav decoder with the page's headers and cookies."""
from pathlib import Path

root = Path(__file__).resolve().parents[2]
player = (root / "app/Sources/Halliday/VideoPlayer.swift").read_text()
decoder = (root / "app/Sources/Halliday/UnicornVideo.swift").read_text()
assert "UnicornRequest(url: url, headers: headers, cookies: cookies)" in player
assert "uvr_open_web(" in decoder
print("unicorn web wiring ok")

# A playlist sent without its length ends like a dropped connection: told to reconnect, FFmpeg
# fetched it for ever and the video never opened.
c = (root / "app/Sources/CUnicornDecode/unicorn_decode.c").read_text()
assert '"reconnect_streamed"' not in c
assert c.index('if (!strstr(path, ".m3u8")) {') < c.index('av_dict_set(&options, "reconnect", "1", 0);')

# The pointer's ring stayed over a video with its controls away (seen as two white dots).
app = (root / "app/Sources/Halliday/AppDelegate.swift").read_text()
assert "!chromeShown, !gameActive { renderer.cursorDirection = nil }" in app
assert "video.title," in (root / "app/Sources/Halliday/VideoControls.swift").read_text()

# The quality button went through them one click at a time: it brings out the list instead.
controls = (root / "app/Sources/Halliday/VideoControls.swift").read_text()
assert '"quality:\\(quality)"' in controls and "video.setQuality(next)" in controls
