// A page's media plays at its own volume times Halliday's.
const assert = require("assert"), fs = require("fs");
class HTMLMediaElement { constructor() { this.real = 1; } play() { return "played"; } }
Object.defineProperty(HTMLMediaElement.prototype, "volume", {
  configurable: true,
  get() { return this.real; },
  set(v) { if (!(v >= 0 && v <= 1)) throw new RangeError("volume"); this.real = v; },
});
const window = { HTMLMediaElement, frames: [], addEventListener() {} };
window.parent = window;
const document = { addEventListener() {} };
new Function("window", "document", "HTMLMediaElement",
  fs.readFileSync(process.argv[2], "utf8").replace("__GAIN__", "0.04"))(window, document, HTMLMediaElement);

const video = new HTMLMediaElement();
assert.strictEqual(video.play(), "played");
assert.strictEqual(video.real, 0.04);   // never touched by the page: Halliday's alone
assert.strictEqual(video.volume, 1);    // and the page sees its own
video.volume = 0.5;
assert.strictEqual(video.real, 0.02);
assert.strictEqual(video.volume, 0.5);
window.__hallidayVolume(1);
assert.strictEqual(video.real, 0.5);
window.__hallidayVolume(0);
assert.strictEqual(video.real, 0);
assert.throws(() => { video.volume = 2; });
console.log("page volume: ok");
