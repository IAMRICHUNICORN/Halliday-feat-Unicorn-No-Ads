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
  // As the real thing does, the page is told after the call returns: YouTube notes what it
  // asked for only then, and missed events sent from inside the call.
  const tell = (el) => setTimeout(() => {
    for (const name of ["fullscreenchange", "webkitfullscreenchange"])
      (el.isConnected ? el : document).dispatchEvent(new Event(name, { bubbles: true }));
    window.dispatchEvent(new Event("resize"));
  }, 0);
  const leave = () => {
    const el = current;
    if (!el) return Promise.resolve();
    current = null;
    console.warn("halliday: page full screen off");
    if (before) try { el.hidePopover(); } catch {}
    for (const [name, value] of Object.entries(before || {})) {
      if (value === null) el.removeAttribute(name); else el.setAttribute(name, value);
    }
    tell(el);
    return Promise.resolve();
  };
  const enter = function () {
    // Asked again: the page lost track, so it is told again.
    if (current === this) { tell(this); return Promise.resolve(); }
    leave();
    current = this;
    console.warn("halliday: page full screen on " + this.tagName);
    if (isPage(this)) { before = null; tell(this); return Promise.resolve(); }
    before = { style: this.getAttribute("style"), popover: this.getAttribute("popover") };
    this.setAttribute("popover", "manual");
    this.setAttribute("style", (before.style ? before.style + ";" : "") +
      "position:fixed!important;inset:0!important;width:100vw!important;height:100vh!important;" +
      "max-width:none!important;max-height:none!important;min-width:0!important;margin:0!important;" +
      "padding:0!important;border:0!important;transform:none!important;background:#000!important;" +
      "object-fit:contain!important;z-index:2147483647!important");
    try { this.showPopover(); } catch {}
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
    console.warn("halliday: page full screen in window is on in this page");
    let told = 0;
    window.addEventListener("click", (e) => {
      if (told++ < 40) console.warn("halliday: click on " + e.target.tagName + " " + String(e.target.className).slice(0, 60));
    }, true);
  }
  window.addEventListener("keydown", (e) => { if (e.key === "Escape") leave(); }, true);
})();
