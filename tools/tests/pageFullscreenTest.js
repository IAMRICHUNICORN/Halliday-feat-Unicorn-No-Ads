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
const later = [];
global.setTimeout = (f) => later.push(f);
const run = () => { while (later.length) later.shift()(); };
document.documentElement = new Element();
global.Event = class { constructor(type) { this.type = type; } };
new Function("window", "document", "Element", "Document", "HTMLVideoElement", fs.readFileSync(process.argv[2], "utf8"))(
  window, document, Element, Document, HTMLVideoElement);

const player = new Element();
player.setAttribute("style", "color:red");
assert.strictEqual(document.fullscreenEnabled, true);
player.requestFullscreen();
assert.strictEqual(document.fullscreenElement, player);
assert.match(player.getAttribute("style"), /^color:red;position:fixed/);
assert.deepStrictEqual(player.events, []);  // not from inside the call
run();
assert(player.events.includes("fullscreenchange") && window.events.includes("resize"));
player.events.length = 0;
player.requestFullscreen(); run();          // asked again: told again
assert(player.events.includes("fullscreenchange"));
document.exitFullscreen();
assert.strictEqual(document.fullscreenElement, null);
assert.deepStrictEqual(player.attrs, { style: "color:red" });

const video = new HTMLVideoElement();
video.webkitEnterFullscreen();
assert(video.webkitDisplayingFullscreen);
player.webkitRequestFullScreen();  // another takes over; the first is put back
assert.deepStrictEqual(video.attrs, {});
assert.strictEqual(document.webkitFullscreenElement, player);
// The whole page (YouTube asks for <html>) is left as it is.
const root = document.documentElement;
root.requestFullscreen(); run();
assert.strictEqual(document.fullscreenElement, root);
assert.deepStrictEqual(root.attrs, {});
assert(root.events.includes("fullscreenchange"));
document.exitFullscreen(); run();
assert.strictEqual(document.fullscreenElement, null);
// Halliday's button: a player's own button where there is one, else the largest video.
let pressed = 0;
document.querySelector = () => ({ click: () => pressed++ });
window.__hallidayToggleFullscreen();
assert.strictEqual(pressed, 1);
document.querySelector = () => null;
const small = new Element(), big = new Element();
Object.assign(small, { clientWidth: 10, clientHeight: 10 });
Object.assign(big, { clientWidth: 100, clientHeight: 100 });
document.querySelectorAll = () => [small, big];
window.__hallidayToggleFullscreen(); run();
assert.strictEqual(document.fullscreenElement, big);
window.__hallidayToggleFullscreen(); run();
assert.strictEqual(document.fullscreenElement, null);
console.log("page fullscreen: ok");
