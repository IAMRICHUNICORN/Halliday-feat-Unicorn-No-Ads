// The site rules (app/Resources/adblock-update/site-rules.js): which page gets which scriptlet.
"use strict";
const assert = require("node:assert");
const path = require("node:path");
const vm = require("node:vm");
require(path.join(__dirname, "../../app/Resources/adblock-update/site-rules.js"));

const res = (name, source, more = {}) => ({ name, aliases: [], content: Buffer.from(source).toString("base64"), ...more });
const resources = [
  res("say.js", "function say(word) { helper(); window.said.push(word); }", { aliases: ["s"], dependencies: ["helper.fn"] }),
  res("helper.fn", "function helper() { window.helped = true; }"),
  res("secret.js", "function secret() { window.said.push('secret'); }", { permission: 1 }),
  res("boom.js", "function boom() { throw new Error('boom'); }"),
];
const list = [
  "example.com##+js(s, one)",
  "example.com##+js(boom)",
  "example.com##+js(say, a\\, b)",
  "shop.*##+js(s, entity)",
  "example.net,~quiet.example.net##+js(s, net)",
  "off.example.com#@#+js(s, one)",
  "none.example.com#@#+js()",
  "youtube.com##+js(s, never)",
  "plain.example##+js(secret)",
  "!#if env_firefox",
  "example.com##+js(s, firefox)",
  "!#endif",
  "||popads.example^$popup",
  "||other.example^$popup,third-party",
  "||image.example^$image",
].join("\n");

const made = globalThis.hallidaySiteRules([{ text: list, trusted: false }], resources);
const said = (hostname) => {
  const window = { said: [] };
  vm.runInNewContext(made.script, { window, location: { hostname } });
  return window.said;
};
assert.deepStrictEqual(Array.from(said("example.com")), ["one", "a, b"]);
assert.deepStrictEqual(Array.from(said("www.example.com")), ["one", "a, b"]);
assert.deepStrictEqual(Array.from(said("off.example.com")), ["a, b"]);
assert.deepStrictEqual(Array.from(said("none.example.com")), []);
assert.deepStrictEqual(Array.from(said("www.shop.co.uk")), ["entity"]);
assert.deepStrictEqual(Array.from(said("example.net")), ["net"]);
assert.deepStrictEqual(Array.from(said("quiet.example.net")), []);
assert.deepStrictEqual(Array.from(said("youtube.com")), []);
assert.deepStrictEqual(Array.from(said("other.test")), []);
assert.deepStrictEqual(Array.from(said("plain.example")), [], "a list without trust");
const trusted = globalThis.hallidaySiteRules([{ text: list, trusted: true }], resources);
assert.ok(trusted.script.includes("function secret"));
assert.deepStrictEqual(made.popups, ["other.example", "popads.example"]);
console.log("site rules: ok");
