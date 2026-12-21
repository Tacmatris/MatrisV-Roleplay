/*
  NUI-Vorschau :: harness.js
  Laeuft im Browser VOR rm_ui.js bzw. der App einer Ressource und ersetzt das Spiel:
    * GetParentResourceName() liefert den Ressourcen-Namen
    * fetch('https://<ressource>/<callback>') wird abgefangen und von den Mock-Daten beantwortet
      (rm:call -> calls[name](...args), sonstige NUI-Callbacks -> posts[name](body))
    * Nachrichten vom Client (SendNUIMessage) werden per window.postMessage nachgestellt
  Dazu kommt eine Steuerleiste (Ansichten, Ereignisse, Fehler erzwingen, Hintergrund, Aufrufprotokoll).
  Nur fuer die Vorschau - wird nie im Spiel geladen.
*/
(() => {
  'use strict';

  const RES = window.__PV_RES || 'rm_dev';
  window.GetParentResourceName = () => RES;

  const clone = (x) => (x === undefined ? undefined : JSON.parse(JSON.stringify(x)));
  const P = {
    res: RES, def: null, errorMode: '', latency: 220, log: [], status: 'idle',
    clone,
    now: () => Math.floor(Date.now() / 1000),
    ok: (data) => ({ ok: true, data: data === undefined ? null : data }),
    fail: (why) => ({ ok: false, data: why }),
    sleep: (ms) => new Promise((r) => setTimeout(r, ms)),
  };
  window.Preview = P;

  // -------------------------------------------------------------------------
  // Client -> NUI
  // -------------------------------------------------------------------------
  P.send = (action, data, extra) => window.postMessage(Object.assign({ action }, data === undefined ? {} : { data: clone(data) }, extra || {}), '*');
  P.raw = (msg) => window.postMessage(clone(msg), '*');
  P.openView = (view, data) => { P.setStatus('open'); window.postMessage({ action: 'open', view, data: clone(data) }, '*'); };
  P.closeView = () => { P.setStatus('closed'); window.postMessage({ action: 'close' }, '*'); };
  /** Fortschrittsbalken wie bei zeitgesteuerten Arbeiten (Fenster ist dabei zu) */
  P.progress = async (label, seconds) => {
    P.send('progress', { label, seconds });
    await P.sleep(seconds * 1000);
    P.send('progressEnd', {});
  };
  /** Wie im Spiel: Fenster zu (Fokus frei), dann Fortschrittsbalken */
  P.work = async (label, seconds) => {
    window.postMessage({ action: 'close' }, '*');
    P.setStatus('hidden');
    await P.progress(label, seconds);
  };
  P.define = (def) => { P.def = def; };

  // -------------------------------------------------------------------------
  // NUI -> Client/Server (fetch abfangen)
  // -------------------------------------------------------------------------
  const normalize = (r) => (r && typeof r === 'object' && 'ok' in r ? r : P.ok(r));
  const origFetch = window.fetch ? window.fetch.bind(window) : null;
  window.fetch = async (url, opts) => {
    const m = /^https:\/\/([^/]+)\/(.+)$/.exec(String(url));
    if (!m || m[1].startsWith('cfx-nui')) return origFetch ? origFetch(url, opts) : Promise.reject(new Error('offline'));
    let body = {};
    try { body = JSON.parse((opts && opts.body) || '{}'); } catch (e) { body = {}; }
    const result = await P.handle(decodeURIComponent(m[2]), body);
    const out = clone(result === undefined ? { ok: true } : result);
    return { ok: true, status: 200, json: async () => out, text: async () => JSON.stringify(out) };
  };

  P.handle = async (name, body) => {
    const def = P.def || {};
    if (name === 'rm:call') {
      const full = String(body.name || '');
      const cb = full.startsWith(RES + ':') ? full.slice(RES.length + 1) : full;
      const args = Array.isArray(body.args) ? body.args : [];
      await P.sleep(P.latency);
      let r;
      let note = '';
      if (P.errorMode) { r = P.fail(P.errorMode); note = 'erzwungener Fehler'; }
      else {
        const fn = (def.calls || {})[cb];
        if (fn) {
          try { r = normalize(await fn.apply(P, args)); } catch (e) { console.error(e); r = P.fail('internal_error'); note = 'Mock-Fehler: ' + e.message; }
        } else { r = P.ok(null); note = 'ohne Mock: Standardantwort ok'; }
      }
      addLog('Server', cb, args, r, note);
      return r;
    }
    const fn = (def.posts || {})[name];
    let r = { ok: true };
    if (fn) {
      try { const x = await fn.call(P, body); if (x !== undefined) r = x; } catch (e) { console.error(e); }
    }
    if (/(^|:)close$/.test(name)) P.setStatus('closed');
    else if (/(^|:)hide$/.test(name)) P.setStatus('hidden');
    addLog('Client', name, body && Object.keys(body).length ? [body] : [], r, '');
    return r;
  };

  // -------------------------------------------------------------------------
  // Steuerleiste
  // -------------------------------------------------------------------------
  const el = (tag, cls, text) => { const e = document.createElement(tag); if (cls) e.className = cls; if (text !== undefined) e.textContent = text; return e; };
  const STATUS = {
    idle: ['Bereit', ''], open: ['Fenster offen · NUI-Fokus aktiv', 'on'],
    closed: ['Geschlossen · Fokus freigegeben', 'off'], hidden: ['Ausgeblendet · Spielaktion läuft, Fokus frei', 'mid'],
  };
  let ui = null;

  function short(v) {
    let s;
    try { s = JSON.stringify(v); } catch (e) { s = String(v); }
    if (s === undefined) s = 'nil';
    return s.length > 80 ? s.slice(0, 77) + '…' : s;
  }
  function addLog(kind, name, args, r, note) {
    P.log.unshift({ kind, name, args, r, note, t: new Date() });
    if (P.log.length > 30) P.log.length = 30;
    renderLog();
  }
  function renderLog() {
    if (!ui) return;
    ui.log.textContent = '';
    if (!P.log.length) { ui.log.appendChild(el('li', 'pv-muted', 'Noch keine Aufrufe. Klicke in der Oberfläche.')); return; }
    for (const e of P.log.slice(0, 12)) {
      const li = el('li', e.r && e.r.ok === false ? 'pv-err' : '');
      li.appendChild(el('span', 'pv-k', e.kind === 'Server' ? 'rm:call' : 'NUI'));
      li.appendChild(el('b', '', ' ' + e.name));
      li.appendChild(el('span', 'pv-a', '(' + e.args.map(short).join(', ') + ')'));
      const res = e.r && e.r.ok === false ? '✗ ' + String(e.r.data) : '✓';
      li.appendChild(el('span', 'pv-r', ' → ' + res));
      if (e.note) li.appendChild(el('span', 'pv-n', ' · ' + e.note));
      li.title = 'Argumente: ' + short(e.args) + '\nAntwort: ' + short(e.r);
      ui.log.appendChild(li);
    }
  }
  P.setStatus = (s) => {
    P.status = s;
    if (!ui) return;
    const st = STATUS[s] || STATUS.idle;
    ui.status.textContent = st[0];
    ui.status.className = 'pv-status ' + st[1];
  };

  // Hintergruende (nachgestellte Spielwelt)
  const SCENES = {
    prairie: { label: 'Prärie am Abend', cls: 'pv-bg-prairie' },
    night: { label: 'Nacht', cls: 'pv-bg-night' },
    saloon: { label: 'Innenraum (Holz)', cls: 'pv-bg-saloon' },
    plain: { label: 'Neutral', cls: 'pv-bg-plain' },
  };
  function prairieSvg(night) {
    const sky = night
      ? '<stop offset="0" stop-color="#05070f"/><stop offset=".55" stop-color="#121b33"/><stop offset="1" stop-color="#2a3550"/>'
      : '<stop offset="0" stop-color="#231c38"/><stop offset=".42" stop-color="#6e3540"/><stop offset=".72" stop-color="#d9824a"/><stop offset="1" stop-color="#f3c47c"/>';
    let stars = '';
    if (night) {
      let seed = 7;
      const rnd = () => { seed = (seed * 16807) % 2147483647; return seed / 2147483647; };
      for (let i = 0; i < 140; i++) stars += `<circle cx="${(rnd() * 1600).toFixed(0)}" cy="${(rnd() * 520).toFixed(0)}" r="${(rnd() * 1.4 + .3).toFixed(1)}" fill="#fff" opacity="${(rnd() * .6 + .2).toFixed(2)}"/>`;
    }
    const orb = night
      ? '<circle cx="1180" cy="200" r="38" fill="#f1ead2"/><circle cx="1196" cy="190" r="34" fill="#121b33" opacity=".85"/>'
      : '<circle cx="1120" cy="610" r="230" fill="url(#glow)"/><circle cx="1120" cy="628" r="58" fill="#ffe2a0" opacity=".95"/>';
    const f1 = night ? '#1a2238' : '#7a3f3c', f2 = night ? '#121827' : '#4c2a25', f3 = night ? '#07090f' : '#1d120c';
    return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1600 900" preserveAspectRatio="xMidYMid slice">
<defs><linearGradient id="sky" x1="0" y1="0" x2="0" y2="1">${sky}</linearGradient>
<radialGradient id="glow"><stop offset="0" stop-color="#ffd890" stop-opacity=".75"/><stop offset="1" stop-color="#ffb060" stop-opacity="0"/></radialGradient></defs>
<rect width="1600" height="900" fill="url(#sky)"/>${stars}${orb}
<path fill="${f1}" opacity=".85" d="M0 650 L90 640 L130 590 L290 588 L320 630 L520 640 L560 600 L600 560 L780 556 L800 600 L840 640 L1010 650 L1060 610 L1240 606 L1270 650 L1450 655 L1490 620 L1600 615 L1600 900 L0 900Z"/>
<path fill="${f2}" d="M0 720 Q200 660 420 700 T860 690 T1280 700 T1600 680 L1600 900 L0 900Z"/>
<path fill="${f3}" d="M0 800 Q300 760 640 790 T1300 780 T1600 770 L1600 900 L0 900Z"/>
<g fill="${f3}"><path d="M210 800 v-120 a14 14 0 0 1 28 0 v120z"/><path d="M196 740 h-26 a12 12 0 0 1 -12 -12 v-34 a8 8 0 0 1 16 0 v26 h22z"/><path d="M252 720 h22 v-30 a8 8 0 0 1 16 0 v38 a12 12 0 0 1 -12 12 h-26z"/></g>
<g stroke="${f3}" stroke-width="7" fill="none"><path d="M980 800 v-70 M1080 795 v-70 M1180 790 v-70 M1280 788 v-70 M1380 790 v-70"/><path stroke-width="5" d="M970 750 L1390 742 M970 775 L1390 768"/></g>
</svg>`;
  }
  function setScene(key) {
    const s = SCENES[key] ? key : 'prairie';
    const bg = document.getElementById('pv-scene');
    if (!bg) return;
    bg.className = SCENES[s].cls;
    bg.innerHTML = (s === 'prairie' || s === 'night') ? prairieSvg(s === 'night') : '';
    try { localStorage.setItem('pv-scene', s); } catch (e) { /* Datei-URL ohne Speicher */ }
  }

  function build() {
    const def = P.def || { title: RES };
    const bg = el('div');
    bg.id = 'pv-scene';
    bg.setAttribute('aria-hidden', 'true');
    document.body.insertBefore(bg, document.body.firstChild);
    const vig = el('div', 'pv-vignette');
    vig.setAttribute('aria-hidden', 'true');
    document.body.insertBefore(vig, bg.nextSibling);

    const bar = el('aside', 'pv-bar');
    bar.id = 'pv-bar';
    const head = el('div', 'pv-head');
    const ttl = el('div', 'pv-ttl');
    ttl.appendChild(el('b', '', 'NUI-Vorschau'));
    ttl.appendChild(el('span', 'pv-res', def.title ? `${def.title} · ${RES}` : RES));
    const tog = el('button', 'pv-tog', '–');
    tog.type = 'button';
    tog.title = 'Leiste ein-/ausklappen';
    tog.addEventListener('click', () => {
      bar.classList.toggle('pv-min');
      tog.textContent = bar.classList.contains('pv-min') ? '+' : '–';
    });
    head.append(ttl, tog);
    const body = el('div', 'pv-body');
    const status = el('div', 'pv-status');
    body.appendChild(status);

    const sec = (label) => { const s = el('div', 'pv-sec'); s.appendChild(el('div', 'pv-lbl', label)); body.appendChild(s); return s; };
    const scenes = def.scenes || [];
    if (scenes.length) {
      const s = sec('Ansichten öffnen');
      const wrap = el('div', 'pv-btns');
      scenes.forEach((sc) => {
        const b = el('button', 'pv-btn', sc.label);
        b.type = 'button';
        if (sc.hint) b.title = sc.hint;
        b.addEventListener('click', () => runScene(sc));
        wrap.appendChild(b);
      });
      s.appendChild(wrap);
    }
    const events = def.events || [];
    if (events.length) {
      const s = sec('Ereignisse aus dem Spiel');
      const wrap = el('div', 'pv-btns');
      events.forEach((ev) => {
        const b = el('button', 'pv-btn alt', ev.label);
        b.type = 'button';
        if (ev.hint) b.title = ev.hint;
        b.addEventListener('click', () => { try { ev.run(P); } catch (e) { console.error(e); } });
        wrap.appendChild(b);
      });
      s.appendChild(wrap);
    }
    const opt = sec('Server-Antwort');
    const errSel = el('select', 'pv-sel');
    const errs = [['', 'normal (Mock-Daten)']].concat((def.errors || ['no_capability', 'insufficient_funds', 'too_far', 'rate_limited', 'lock_timeout'])
      .map((c) => [c, 'Fehler erzwingen: ' + c]));
    errs.forEach(([v, l]) => { const o = el('option', '', l); o.value = v; errSel.appendChild(o); });
    errSel.addEventListener('change', () => { P.errorMode = errSel.value; });
    opt.appendChild(errSel);
    if (!def.noBackground) {
      const bgSec = sec('Hintergrund');
      const bgSel = el('select', 'pv-sel');
      let saved = 'prairie';
      try { saved = localStorage.getItem('pv-scene') || def.scene || 'prairie'; } catch (e) { saved = def.scene || 'prairie'; }
      Object.entries(SCENES).forEach(([k, v]) => { const o = el('option', '', v.label); o.value = k; if (k === saved) o.selected = true; bgSel.appendChild(o); });
      bgSel.addEventListener('change', () => setScene(bgSel.value));
      bgSec.appendChild(bgSel);
      setScene(saved);
    } else setScene(def.scene || 'prairie');

    const logSec = sec('Aufrufe (neueste oben)');
    const log = el('ul', 'pv-log');
    logSec.appendChild(log);
    const foot = el('div', 'pv-foot');
    const back = el('a', '', '← Alle Oberflächen');
    back.href = 'index.html';
    foot.appendChild(back);
    foot.appendChild(el('span', 'pv-muted', def.keys || 'ESC / Rücktaste schließen wie im Spiel'));
    body.appendChild(foot);
    bar.append(head, body);
    document.body.appendChild(bar);
    if (window.innerWidth < 1700) { bar.classList.add('pv-min'); tog.textContent = '+'; }
    ui = { bar, status, log };
    P.setStatus(P.status);
    renderLog();
  }

  function runScene(sc) {
    try {
      if (typeof sc.run === 'function') sc.run(P);
      else P.openView(sc.view, typeof sc.data === 'function' ? sc.data(P) : sc.data);
    } catch (e) { console.error(e); }
  }

  // Bilder aus anderen Ressourcen (cfx-nui-...) gibt es in der Vorschau nicht: sofort den Ersatz der App zeigen
  const killExternal = (img) => { if (img.src && img.src.startsWith('https://cfx-nui-')) img.src = 'data:,'; };
  new MutationObserver((list) => {
    for (const m of list) {
      for (const n of m.addedNodes) {
        if (n.nodeType !== 1) continue;
        if (n.tagName === 'IMG') killExternal(n);
        else n.querySelectorAll && n.querySelectorAll('img').forEach(killExternal);
      }
    }
  }).observe(document.documentElement, { childList: true, subtree: true });

  P.start = () => {
    build();
    const def = P.def || {};
    if (typeof def.init === 'function') def.init(P);
    const first = (def.scenes || [])[def.autoScene || 0];
    if (first && def.autoScene !== false) setTimeout(() => runScene(first), 60);
  };
})();
