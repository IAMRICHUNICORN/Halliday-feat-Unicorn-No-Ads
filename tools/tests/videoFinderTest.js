// What video-finder.js reports for "Download".
"use strict";
const assert = require("node:assert");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");

const element = (attributes, more = {}) => ({ getAttribute: (n) => attributes[n] ?? null, ...more });
const sources = [element({ label: "1080p" }, { src: "https://cdn.test/a1080.mp4" }), element({ res: "720" }, { src: "https://cdn.test/a720.mp4" })];
const video = {
  currentSrc: "https://cdn.test/a480.mp4", videoHeight: 480, paused: false, ended: false,
  getBoundingClientRect: () => ({ width: 10, height: 10 }), querySelectorAll: () => sources,
};
const links = [
  { href: "https://cdn.test/full.mp4?x=1", textContent: "Download 4K" },
  { href: "https://cdn.test/page.html", textContent: "1080p" },
];
const window = {};
vm.runInNewContext(fs.readFileSync(path.join(__dirname, "../../app/Resources/video-finder.js"), "utf8"), {
  window,
  location: { href: "https://site.test/" },
  document: {
    title: "", documentElement: {}, addEventListener() {},
    querySelectorAll: (s) => (s === "video" ? [video] : s === "a[href]" ? links : []),
  },
  MutationObserver: class { observe() {} },
  performance: { setResourceTimingBufferSize() {}, getEntriesByType: () => [{ name: "https://cdn.test/master.m3u8?t=1" }, { name: "https://cdn.test/seg.ts" }] },
  setTimeout() {}, clearTimeout() {},
});
const r = JSON.parse(JSON.stringify(window.__hallidayVideos.downloads()));
assert.deepStrictEqual(r.own, [{ url: "https://cdn.test/a480.mp4", height: 480 }, { url: "https://cdn.test/a1080.mp4", height: 1080 }, { url: "https://cdn.test/a720.mp4", height: 720 }]);
assert.deepStrictEqual(r.links, [{ url: "https://cdn.test/full.mp4?x=1", height: 2160 }]);
assert.deepStrictEqual(r.requests, ["https://cdn.test/master.m3u8?t=1"]);
assert.strictEqual(r.blob, false);
console.log("video finder: ok");
