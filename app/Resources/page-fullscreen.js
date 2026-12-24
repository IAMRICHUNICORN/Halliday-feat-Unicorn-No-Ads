// A page's "full screen" stays in the browser's window. WebKit's own moves the element to a
// window of its own, which the headset doesn't show: the video slid out of view. Here the
// element covers the page instead (in the top layer, so no transformed parent holds it), and
// the page is told what it would be told.
(() => {
  if (window.__hallidayFullscreen) return;
  window.__hallidayFullscreen = true;
  let current = null, before = null;
  // The whole page already fills the window: it is only told it is full screen.
  const isPage = (el) => el === document.documentElement || el === document.body;
  // A page told it is full screen should make its video fill the window. YouTube in Halliday
  // doesn't: then the player is stretched over the window here, and the next request (it
  // doesn't know it is full screen) puts it back.
  const styled = "data-halliday-full";
  let cover = null, coverStyle = null, sheet = null;
  const fill = () => {
    const video = [...(document.querySelectorAll?.("video") || [])]
      .sort((a, b) => b.clientWidth * b.clientHeight - a.clientWidth * a.clientHeight)[0];
    if (!video) return;
    const box = video.getBoundingClientRect();
    const reported = "video " + Math.round(box.width) + "x" + Math.round(box.height) +
      " in " + window.innerWidth + "x" + window.innerHeight;
    if (box.width >= window.innerWidth * 0.9 || box.height >= window.innerHeight * 0.9) {
      console.warn("halliday: page full screen: the page filled it, " + reported);
      return;
    }
    console.warn("halliday: page full screen: the page didn't, " + reported + "; the player is stretched");
    cover = video.closest("#movie_player, .html5-video-player") || video.parentElement;
    coverStyle = { style: cover.getAttribute("style"), popover: cover.getAttribute("popover") };
    sheet = document.createElement("style");
    // The video and the boxes holding it: YouTube sizes them in pixels, or not at all.
    sheet.textContent = `[${styled}] :has(> video),[${styled}] video{width:100%!important;height:100%!important;` +
      `left:0!important;top:0!important}[${styled}] video{object-fit:contain!important}`;
    document.documentElement.appendChild(sheet);
    cover.setAttribute(styled, "");
    stretch(cover);
    window.dispatchEvent(new Event("resize"));
  };
  const stretch = (el) => {
    const style = el.getAttribute("style");
    el.setAttribute("popover", "manual");
    el.setAttribute("style", (style ? style + ";" : "") +
      "position:fixed!important;inset:0!important;width:100vw!important;height:100vh!important;" +
      "max-width:none!important;max-height:none!important;min-width:0!important;margin:0!important;" +
      "padding:0!important;border:0!important;transform:none!important;background:#000!important;" +
      "object-fit:contain!important;z-index:2147483647!important");
    try { el.showPopover(); } catch {}
  };
  const restore = (el, saved) => {
    try { el.hidePopover(); } catch {}
    for (const [name, value] of Object.entries(saved)) {
      if (value === null) el.removeAttribute(name); else el.setAttribute(name, value);
    }
  };
  // As the real thing does, the page is told after the call returns: YouTube notes what it
  // asked for only then, and missed events sent from inside the call.
  const tell = (el) => setTimeout(() => {
    for (const name of ["fullscreenchange", "webkitfullscreenchange"])
      (el.isConnected ? el : document).dispatchEvent(new Event(name, { bubbles: true }));
    window.dispatchEvent(new Event("resize"));
  }, 0);
  // Halliday is told: the window comes in front and what is around it goes away.
  const say = (on) => {
    if (window !== window.top) return;
    try { window.webkit.messageHandlers.halliday.postMessage({ type: "fullscreen", on }); } catch {}
  };
  const leave = () => {
    const el = current;
    if (!el) return Promise.resolve();
    current = null;
    say(false);
    console.warn("halliday: page full screen off");
    if (before) restore(el, before);
    if (cover) {
      cover.removeAttribute(styled);
      restore(cover, coverStyle);
      sheet.remove();
      cover = coverStyle = sheet = null;
    }
    tell(el);
    return Promise.resolve();
  };
  const enter = function () {
    // Asked again: the page lost track. Where the player was stretched here, this is the way
    // back; else the page is told again.
    if (current === this) {
      if (cover) return leave();
      tell(this);
      return Promise.resolve();
    }
    leave();
    current = this;
    say(true);
    console.warn("halliday: page full screen on " + this.tagName);
    if (isPage(this)) {
      before = null;
      tell(this);
      setTimeout(() => { if (current === this && !cover) fill(); }, 700);
      return Promise.resolve();
    }
    before = { style: this.getAttribute("style"), popover: this.getAttribute("popover") };
    stretch(this);
    tell(this);
    return Promise.resolve();
  };
  const set = (object, name, value) => Object.defineProperty(object, name, { configurable: true, writable: true, value });
  const get = (object, name, read) => Object.defineProperty(object, name, { configurable: true, get: read });
  for (const name of ["requestFullscreen", "webkitRequestFullscreen", "webkitRequestFullScreen"]) set(Element.prototype, name, enter);
  if (window.HTMLVideoElement) {
    for (const name of ["webkitEnterFullscreen", "webkitEnterFullScreen"]) set(HTMLVideoElement.prototype, name, enter);
    for (const name of ["webkitExitFullscreen", "webkitExitFullScreen"]) set(HTMLVideoElement.prototype, name, leave);
    get(HTMLVideoElement.prototype, "webkitSupportsFullscreen", () => true);
    get(HTMLVideoElement.prototype, "webkitDisplayingFullscreen", function () { return current === this; });
  }
  for (const name of ["exitFullscreen", "webkitExitFullscreen", "webkitCancelFullScreen"]) set(Document.prototype, name, leave);
  for (const name of ["fullscreenElement", "webkitFullscreenElement", "webkitCurrentFullScreenElement"]) get(Document.prototype, name, () => current);
  for (const name of ["fullscreen", "webkitIsFullScreen"]) get(Document.prototype, name, () => current !== null);
  for (const name of ["fullscreenEnabled", "webkitFullscreenEnabled"]) get(Document.prototype, name, () => true);
  // While this is being tried: whether it runs here, and whether clicks reach the player.
  if (window === window.top) {
    say(false); // a page just loaded is not full screen
    console.warn("halliday: page full screen in window is on in this page");
    let told = 0;
    window.addEventListener("click", (e) => {
      if (told++ < 40) console.warn("halliday: click on " + e.target.tagName + " " + String(e.target.className).slice(0, 60));
    }, true);
  }
  // Halliday's own button under the window: the way back, else the player's button (so the
  // player knows), else its largest video or framed player.
  window.__hallidayToggleFullscreen = () => {
    if (current) return leave();
    const button = document.querySelector?.(".ytp-fullscreen-button");
    if (button) return button.click();
    const size = (el) => el.clientWidth * el.clientHeight;
    const largest = [...(document.querySelectorAll?.("video, iframe") || [])].sort((a, b) => size(b) - size(a))[0];
    if (largest) return enter.call(largest);
  };
  window.addEventListener("keydown", (e) => { if (e.key === "Escape") leave(); }, true);
})();
