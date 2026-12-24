// Halliday's volume for a page's own videos and sounds: what plays is the page's volume times
// Halliday's. The page still reads and sets its own, so its slider works as before. Sound made
// with Web Audio alone isn't covered.
(() => {
  if (window.__hallidayVolume || !window.HTMLMediaElement) return;
  let gain = __GAIN__;
  const proto = HTMLMediaElement.prototype, real = Object.getOwnPropertyDescriptor(proto, "volume");
  const own = new WeakMap();
  let known = [];
  const apply = (el) => real.set.call(el, own.get(el) * gain);
  const know = (el) => {
    if (own.has(el)) return;
    own.set(el, 1);
    known.push(new WeakRef(el));
  };
  Object.defineProperty(proto, "volume", {
    configurable: true,
    enumerable: true,
    get() { return own.has(this) ? own.get(this) : 1; },
    set(value) {
      const v = Number(value);
      if (!(v >= 0 && v <= 1)) { real.set.call(this, value); return; }  // throws as it would
      know(this);
      own.set(this, v);
      apply(this);
    },
  });
  const take = (el) => { if (el instanceof HTMLMediaElement) { know(el); apply(el); } };
  const play = proto.play;
  proto.play = function (...args) { take(this); return play.apply(this, args); };
  for (const name of ["loadstart", "play"]) document.addEventListener(name, (e) => take(e.target), true);
  window.__hallidayVolume = (next) => {
    gain = Math.max(0, Math.min(1, Number(next) || 0));
    known = known.filter((ref) => { const el = ref.deref(); if (el) apply(el); return !!el; });
    for (let i = 0; i < window.frames.length; i++) {
      try { window.frames[i].postMessage({ hallidayGain: gain }, "*"); } catch {}
    }
  };
  // Frames: told by the page above them, and they ask when they start.
  window.addEventListener("message", (e) => {
    const d = e.data;
    if (!d || typeof d !== "object") return;
    if (typeof d.hallidayGain === "number" && window.parent !== window && e.source === window.parent) window.__hallidayVolume(d.hallidayGain);
    if (d.hallidayGainAsk === true && e.source) e.source.postMessage({ hallidayGain: gain }, "*");
  });
  if (window.parent !== window) window.parent.postMessage({ hallidayGainAsk: true }, "*");
})();
