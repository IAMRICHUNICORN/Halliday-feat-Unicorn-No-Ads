// Halliday's video finder (ROADMAP W9 9.2): reports the <video> elements of a page (and its
// frames) to Halliday, so "Watch in VR" can open the page's video in the native player.
// Injected at document end into every frame of Halliday's browser. Written for Halliday (MIT).

(() => {
  "use strict";
  if (window.__hallidayVideos) return;

  const post = (msg) => {
    try { window.webkit.messageHandlers.halliday.postMessage(msg); } catch (_) { /* not in Halliday */ }
  };

  function sourceOf(v) {
    let src = v.currentSrc || v.src || "";
    if (!src) {
      const s = v.querySelector("source[src]");
      if (s) src = s.src;
    }
    return src;
  }

  // VR players often play a video that is in no page tree (it only feeds their canvas) or sits
  // in a shadow tree: such a one is known from the moment it is told to play.
  const played = new Set();
  const videos = () => new Set([...document.querySelectorAll("video"), ...played]);
  const media = window.HTMLMediaElement?.prototype;
  if (media?.play) {
    const play = media.play;
    media.play = function (...args) {
      if (this instanceof window.HTMLVideoElement && !played.has(this)) {
        played.add(this);
        for (const type of ["loadedmetadata", "play", "pause", "emptied"]) this.addEventListener(type, () => schedule());
        schedule();
      }
      return play.apply(this, args);
    };
  }

  function collect() {
    const items = [];
    for (const v of videos()) {
      const src = sourceOf(v);
      if (!src) continue;
      const r = v.getBoundingClientRect();
      items.push({
        src,
        width: v.videoWidth || 0,
        height: v.videoHeight || 0,
        duration: Number.isFinite(v.duration) ? v.duration : 0,
        time: v.currentTime || 0,
        playing: !v.paused && !v.ended,
        area: Math.round(r.width * r.height),
      });
    }
    return items;
  }

  let last = "", timer = 0;
  function report() {
    const items = collect();
    const key = JSON.stringify(items.map((i) => [i.src, i.width, i.height, i.playing]));
    if (key === last) return;
    last = key;
    post({ type: "videos", frame: location.href, title: document.title, items });
  }
  const schedule = () => { clearTimeout(timer); timer = setTimeout(report, 300); };

  new MutationObserver(schedule).observe(document.documentElement, {
    subtree: true, childList: true, attributes: true, attributeFilter: ["src"],
  });
  for (const type of ["loadedmetadata", "play", "pause", "emptied"]) document.addEventListener(type, schedule, true);
  schedule();

  // Kept longer, so that a player's playlist is still listed when "Download" is pressed.
  try { performance.setResourceTimingBufferSize(3000); } catch (_) { /* not offered */ }

  // A quality as a player or a link names it: "1080p", "4K", "720".
  function heightOf(text) {
    const t = String(text || "");
    if (/\b4k\b/i.test(t)) return 2160;
    const m = /(\d{3,4})\s*p(?![a-z])/i.exec(t) || /^\s*(\d{3,4})\s*$/.exec(t);
    return m ? Number(m[1]) : 0;
  }

  // For "Download": the main video's addresses, links to video files, playlists asked for.
  function downloads() {
    const main = [...videos()].map((v) => {
      const r = v.getBoundingClientRect();
      return { v, playing: !v.paused && !v.ended, area: Math.round(r.width * r.height) };
    }).filter((m) => sourceOf(m.v)).sort((a, b) => (b.playing - a.playing) || (b.area - a.area))[0];
    const own = [];
    let blob = false;
    if (main) {
      const src = sourceOf(main.v);
      blob = src.startsWith("blob:");
      if (!blob) own.push({ url: src, height: main.v.videoHeight || 0 });
      for (const s of main.v.querySelectorAll("source[src]")) {
        if (s.src === src) continue;
        const named = ["res", "data-res", "size", "label", "data-quality", "title"].map((a) => heightOf(s.getAttribute(a)));
        own.push({ url: s.src, height: Math.max(...named) });
      }
    }
    const links = [...document.querySelectorAll("a[href]")]
      .filter((a) => /\.(mp4|webm|mov|m4v|mkv)(\?|$)/i.test(a.href)).slice(0, 50)
      .map((a) => ({ url: a.href, height: heightOf(a.textContent) || heightOf(a.href) }));
    const requests = performance.getEntriesByType("resource").map((e) => e.name)
      .filter((n) => /\.m3u8(\?|$)/i.test(n)).slice(0, 20);
    return { playing: !!main && main.playing, area: main ? main.area : 0, blob, own, links, requests };
  }

  window.__hallidayVideos = {
    downloads,
    // Pauses this frame's videos (called when the video moves to Halliday's player).
    pause: () => { for (const v of videos()) v.pause(); },
  };
})();
