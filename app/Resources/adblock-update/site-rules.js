// Halliday's site rules: the filter lists' scriptlets for every site, which WebKit's content
// rules cannot express (uBlock Origin's "##+js(...)"), as one page script, and the hosts the
// lists block as pop-ups. Run by node when the app is built (tools/adblock-rules/sites.mjs) and
// by the app itself when the lists are updated (AdBlockUpdate.swift, JavaScriptCore), so it uses
// the language alone. YouTube is left to youtube.js. Written for Halliday (MIT).

(() => {
  "use strict";

  const OWN_HOSTS = ["www.youtube.com", "m.youtube.com", "youtube.com", "www.youtube-nocookie.com"];

  // uBlock's `!#if` blocks for other browsers are left out: here the browser is WebKit.
  function preprocess(text) {
    const holds = (e) => e.split("||").some((any) => any.split("&&").every((raw) => {
      let term = raw.trim().replace(/^\(+|\)+$/g, "");
      const not = term.startsWith("!");
      if (not) term = term.slice(1).trim();
      return (term === "env_safari") !== not;
    }));
    const stack = [];
    let keep = true;
    const out = [];
    for (const line of text.split("\n")) {
      const t = line.trim();
      if (t.startsWith("!#if ")) {
        const c = holds(t.slice(5));
        stack.push([keep, c]);
        keep = keep && c;
      } else if (t === "!#else") {
        const top = stack[stack.length - 1];
        if (top) keep = top[0] && !top[1];
      } else if (t === "!#endif") {
        const top = stack.pop();
        if (top) keep = top[0];
      } else if (keep) {
        out.push(t);
      }
    }
    return out;
  }

  // Base64 to text (UTF-8): JavaScriptCore has no atob.
  function decode(b64) {
    const abc = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    let bits = 0, held = 0, hex = "";
    for (const c of b64) {
      const v = abc.indexOf(c);
      if (v < 0) continue;
      held = ((held << 6) | v) & 0xffffff;
      bits += 6;
      if (bits >= 8) {
        bits -= 8;
        const byte = (held >> bits) & 255;
        hex += (byte < 16 ? "%0" : "%") + byte.toString(16);
      }
    }
    return decodeURIComponent(hex);
  }

  // The arguments between a rule's parentheses: comma separated, "\," a comma, quotes optional.
  function args(s) {
    const out = [];
    let i = 0;
    for (;;) {
      while (s[i] === " ") i += 1;
      const q = s[i];
      if (q === '"' || q === "'" || q === "`") {
        let j = i + 1;
        while (j < s.length && !(s[j] === q && s[j - 1] !== "\\")) j += 1;
        const after = /^\s*(,|$)/.exec(s.slice(j + 1));
        if (j < s.length && after) {
          out.push(s.slice(i + 1, j).split("\\" + q).join(q));
          if (after[1] !== ",") return out;
          i = j + 1 + after[0].length;
          continue;
        }
      }
      let j = i;
      while (j < s.length && !(s[j] === "," && s[j - 1] !== "\\")) j += 1;
      out.push(s.slice(i, j).trim().split("\\,").join(","));
      if (j >= s.length) return out;
      i = j + 1;
    }
  }

  // The resources as functions: by every name a list may use.
  function functions(resources) {
    const byName = new Map();
    for (const r of resources) {
      const source = decode(r.content || "");
      const m = /^\s*(?:async\s+)?(?:function\b\s*\*?|class\b)\s*([A-Za-z_$][\w$]*)/.exec(source);
      // Brave's {{1}} templates are not functions: left out.
      if (!m) continue;
      const f = { id: m[1], source, needs: r.dependencies || [], trusted: (r.permission || 0) !== 0 };
      for (const name of [r.name, ...(r.aliases || [])]) {
        for (const n of [name, name.replace(/\.js$/, ""), name + ".js"]) {
          if (!byName.has(n)) byName.set(n, f);
        }
      }
    }
    return byName;
  }

  // The page's side: which calls are for this page's host. Kept as a function so that it is
  // written and checked as code.
  function run(F, calls, rules, not, own) {
    const host = location.hostname;
    if (!host || own.indexOf(host) >= 0) return;
    const labels = host.split(".");
    const keys = [];
    for (let i = 0; i < labels.length; i += 1) {
      keys.push(labels.slice(i).join("."));
      for (let cut = 1; cut <= 2; cut += 1) {
        if (labels.length - cut > i) keys.push(labels.slice(i, labels.length - cut).join(".") + ".*");
      }
    }
    const has = Object.prototype.hasOwnProperty;
    const wanted = new Set(), refused = new Set();
    for (const k of keys) {
      if (has.call(rules, k)) for (const n of rules[k]) wanted.add(n);
      if (has.call(not, k)) for (const n of not[k]) refused.add(n);
    }
    if (refused.has(-1)) return;
    for (const n of wanted) {
      if (refused.has(n)) continue;
      const call = calls[n];
      try { F[call[0]](...call.slice(1)); } catch (e) { /* one scriptlet must not stop the rest */ }
    }
  }

  // lists: [{ text, trusted }]; resources: adblock-rust's resources (name, aliases, content in
  // base64, dependencies, permission).
  globalThis.hallidaySiteRules = (lists, resources) => {
    const byName = functions(resources);
    const calls = [], index = new Map(), rules = {}, not = {}, popups = new Set();
    const everywhere = new Set();
    const used = new Map();
    const need = (f) => {
      if (used.has(f.id)) return;
      used.set(f.id, f.source);
      for (const d of f.needs) {
        const g = byName.get(d);
        if (g) need(g);
      }
    };
    const callFor = (a) => {
      const key = JSON.stringify(a);
      let n = index.get(key);
      if (n === undefined) {
        n = calls.length;
        calls.push(a);
        index.set(key, n);
      }
      return n;
    };
    const add = (table, domain, n) => {
      if (!Object.prototype.hasOwnProperty.call(table, domain)) table[domain] = [];
      if (table[domain].indexOf(n) < 0) table[domain].push(n);
    };
    let skipped = 0;
    for (const list of lists) {
      for (const line of preprocess(list.text)) {
        if (line.startsWith("!")) continue;
        const popup = /^\|\|([a-z0-9-]+(?:\.[a-z0-9-]+)+)\^\$(?:popup|popup,third-party|popup,3p|third-party,popup|3p,popup|popup,all|all)$/.exec(line);
        if (popup) { popups.add(popup[1]); continue; }
        const m = /^([^#]*)#(@?)#\+js\((.*)\)$/.exec(line);
        if (!m) continue;
        const domains = m[1].split(",").map((d) => d.trim().toLowerCase()).filter((d) => d && d[0] !== "/");
        const exception = m[2] === "@";
        const a = m[3].trim() === "" ? [] : args(m[3]);
        let call = null;
        if (a.length) {
          const f = byName.get(a[0]);
          // A list without trust may not use the scriptlets that need it.
          if (!f || (f.trusted && !list.trusted)) { skipped += 1; continue; }
          call = [f.id, ...a.slice(1)];
          if (!exception) need(f);
        } else if (!exception) {
          continue;
        }
        const n = call ? callFor(call) : -1;
        if (exception) {
          if (!m[1].trim()) everywhere.add(n);
          for (const d of domains) add(not, d.replace(/^~/, ""), n);
        } else {
          for (const d of domains) add(d[0] === "~" ? not : rules, d.replace(/^~/, ""), n);
        }
      }
    }
    for (const n of everywhere) {
      for (const d of Object.keys(rules)) rules[d] = rules[d].filter((x) => x !== n);
    }
    const count = Object.keys(rules).length;
    let script = "";
    if (count) {
      script = "(function () {\n\"use strict\";\nconst scriptletGlobals = {};\n"
        + [...used.values()].join("\n")
        + "\n;(" + run.toString() + ")({ " + [...used.keys()].join(", ") + " },\n"
        + "JSON.parse(" + JSON.stringify(JSON.stringify(calls)) + "),\n"
        + "JSON.parse(" + JSON.stringify(JSON.stringify(rules)) + "),\n"
        + "JSON.parse(" + JSON.stringify(JSON.stringify(not)) + "),\n"
        + JSON.stringify(OWN_HOSTS) + ");\n})();\n";
    }
    return { script, popups: [...popups].sort(), hosts: count, skipped };
  };
})();
