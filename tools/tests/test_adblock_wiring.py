"""The browser's content controllers get the ad blocker, and the app's build makes the rules."""
from pathlib import Path

root = Path(__file__).resolve().parents[2]
browser = (root / "app/Sources/Halliday/BrowserWindow.swift").read_text()
body = browser.split("private func makeContentController()", 1)[1].split("\n    private func ", 1)[0]
assert "AdBlocker.shared.attach(c)" in body
assert "tools/build-adblock.sh $(APP)/Contents/Resources/adblock.json" in (root / "Makefile").read_text()
blocker = (root / "app/Sources/Halliday/AdBlocker.swift").read_text()
build = (root / "tools/build-adblock.sh").read_text()
assert 'forResource: "youtube"' in blocker and '"$folder/youtube.js"' in build
assert "AdBlockRules.lists" in blocker and '"$folder/adblock-privacy.json"' in build
# Blocking took a page's content with its ads: each site can be let through, by its own tab.
assert "AdBlocker.shared.show(" in browser and "config.userContentController = makeContentController()" in browser
assert '"ads:allow"' in (root / "app/Sources/Halliday/BrowserSettings.swift").read_text()
print("ad block wiring ok")

# A site's VR button can open Halliday's player in place of the page's own.
window = (root / "app/Sources/Halliday/BrowserWindow.swift").read_text()
assert "usesOwnPlayer(site), tab.bestVideo != nil" in window
assert '"player:own"' in (root / "app/Sources/Halliday/BrowserSettings.swift").read_text()
