// A VR player's video that is in no page tree was never found: the page's own player ran even
// with the site set to Halliday's.
const assert = require("assert");
const fs = require("fs");
const posts = [];
class Media { addEventListener() {} play() { return "played"; } pause() { this.paused = true; } }
class Video extends Media {
  constructor(src) { super(); Object.assign(this, { src, currentSrc: src, videoWidth: 2880, videoHeight: 1440, duration: 600, currentTime: 0, paused: false, ended: false }); }
  querySelector() { return null; }
  getBoundingClientRect() { return { width: 0, height: 0 }; }
}
global.window = { HTMLMediaElement: Media, HTMLVideoElement: Video, webkit: { messageHandlers: { halliday: { postMessage: (m) => posts.push(m) } } } };
global.document = { querySelectorAll: () => [], addEventListener() {}, documentElement: {}, title: "t" };
global.location = { href: "https://example.test/" };
global.MutationObserver = class { observe() {} };
eval(fs.readFileSync(require("path").join(__dirname, "../../app/Resources/video-finder.js"), "utf8"));
const detached = new Video("https://example.test/a.mp4");
assert.strictEqual(detached.play(), "played");
setTimeout(() => {
  assert.strictEqual(posts.at(-1).items[0].src, "https://example.test/a.mp4");
  window.__hallidayVideos.pause();
  assert(detached.paused);
  console.log("video finder ok");
}, 500);
