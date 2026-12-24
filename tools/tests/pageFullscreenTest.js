// A page's full screen stays in the window: the element covers the page and is put back after.
const assert = require("assert"), fs = require("fs");
class Target { constructor() { this.events = []; } dispatchEvent(e) { this.events.push(e.type); } addEventListener() {} }
class Element extends Target {
  constructor() { super(); this.attrs = {}; this.isConnected = true; }
  getAttribute(n) { return n in this.attrs ? this.attrs[n] : null; }
  setAttribute(n, v) { this.attrs[n] = v; }
  removeAttribute(n) { delete this.attrs[n]; }
}
class Document extends Target {}
class HTMLVideoElement extends Element {}
const window = new Target(), document = new Document();
window.HTMLVideoElement = HTMLVideoElement;
window.top = window;
global.Event = class { constructor(type) { this.type = type; } };
new Function("window", "document", "Element", "Document", "HTMLVideoElement", fs.readFileSync(process.argv[2], "utf8"))(
  window, document, Element, Document, HTMLVideoElement);

const player = new Element();
player.setAttribute("style", "color:red");
assert.strictEqual(document.fullscreenEnabled, true);
player.requestFullscreen();
assert.strictEqual(document.fullscreenElement, player);
assert.match(player.getAttribute("style"), /^color:red;position:fixed/);
assert(player.events.includes("fullscreenchange") && window.events.includes("resize"));
document.exitFullscreen();
assert.strictEqual(document.fullscreenElement, null);
assert.deepStrictEqual(player.attrs, { style: "color:red" });

const video = new HTMLVideoElement();
video.webkitEnterFullscreen();
assert(video.webkitDisplayingFullscreen);
player.webkitRequestFullScreen();  // another takes over; the first is put back
assert.deepStrictEqual(video.attrs, {});
assert.strictEqual(document.webkitFullscreenElement, player);
console.log("page fullscreen: ok");
