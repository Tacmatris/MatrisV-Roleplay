/* ==========================================================================
   OX-WHEEL  ·  Radialmenü im Stil von Red Dead Redemption 2
   --------------------------------------------------------------------------
   Gegenstück zu ox_inventory/modules/wheel/client.lua (TAB-Taste).
   Das Rad wird komplett hier gezeichnet – am React-Inventar wird nichts geändert.

   Nachrichten vom Spiel   { action: 'oxWheel', data: { show: true, items, categories, stats, mode } }
                           { action: 'oxWheel', data: { release: true } }   (TAB losgelassen)
                           { action: 'oxWheel', data: { show: false } }
   Rückmeldungen ans Spiel POST oxWheelUse   { slot }
                           POST oxWheelClose {}
   Farben & Schrift kommen aus dem Skin (--oxs-accent …) – das Rad passt sich dem Design an.
   ========================================================================== */
(function () {
  'use strict';

  var PER_PAGE = 8;
  var R_OUT = 470, R_IN = 262, GAP = 2.4;
  var NS = 'http://www.w3.org/2000/svg';

  var CFG = {
    maxName: 15            // Zeichen des Item-Namens im Segment
  };

  var ICONS = {            // Kategorie-Symbole (SVG-Pfade, 24x24)
    weapon: 'M3 10h11l2-2h5v4h-3l-1 2h-4l-1 5H7l1-5H3z',
    ammo:   'M9 3h6v4l1 2v12H8V9l1-2z',
    use:    'M12 3c4 4 6 7 6 10a6 6 0 0 1-12 0c0-3 2-6 6-10z',
    other:  'M4 8l8-4 8 4v8l-8 4-8-4z'
  };

  var root, svg, segLayer, hub, tabsEl, pagerEl, footEl;
  var state = {
    open: false, data: null, cat: null, page: 0, hover: -1, moved: false, lastCat: null, pageItems: []
  };

  /* ------------------------------------------------------------------------
     Helfer
     ------------------------------------------------------------------------ */
  function el(tag, attrs, text, ns) {
    var n = ns ? document.createElementNS(NS, tag) : document.createElement(tag);
    if (attrs) for (var k in attrs) if (Object.prototype.hasOwnProperty.call(attrs, k)) n.setAttribute(k, attrs[k]);
    if (text !== undefined && text !== null) n.textContent = text;
    return n;
  }
  function post(name, body) {
    var res = window.GetParentResourceName ? window.GetParentResourceName() : 'ox_inventory';
    try {
      var p = fetch('https://' + res + '/' + name, {
        method: 'POST', headers: { 'Content-Type': 'application/json; charset=UTF-8' },
        body: JSON.stringify(body || {})
      });
      if (p && p.catch) p.catch(function () {});
    } catch (e) { /* außerhalb von FiveM */ }
  }
  function pol(r, deg) {            // 0° = oben, im Uhrzeigersinn
    var a = deg * Math.PI / 180;
    return [r * Math.sin(a), -r * Math.cos(a)];
  }
  function f(n) { return Math.round(n * 100) / 100; }
  function sector(i) {
    var c = i * (360 / PER_PAGE), half = 360 / PER_PAGE / 2 - GAP / 2;
    var a1 = c - half, a2 = c + half;
    var o1 = pol(R_OUT, a1), o2 = pol(R_OUT, a2), i2 = pol(R_IN, a2), i1 = pol(R_IN, a1);
    return 'M' + f(o1[0]) + ' ' + f(o1[1]) + ' A' + R_OUT + ' ' + R_OUT + ' 0 0 1 ' + f(o2[0]) + ' ' + f(o2[1]) +
      ' L' + f(i2[0]) + ' ' + f(i2[1]) + ' A' + R_IN + ' ' + R_IN + ' 0 0 0 ' + f(i1[0]) + ' ' + f(i1[1]) + ' Z';
  }
  function trunc(t, n) { t = String(t || ''); return t.length > n ? t.slice(0, n - 1) + '…' : t; }
  function kg(g) {
    var v = (Number(g) || 0) / 1000;
    return (Math.round(v * 100) / 100).toString().replace('.', ',') + ' kg';
  }
  function itemsOf(cat) {
    var out = [], list = state.data ? state.data.items : [];
    for (var i = 0; i < list.length; i++) if (list[i].cat === cat) out.push(list[i]);
    return out;
  }
  function pagesOf(cat) { return Math.max(1, Math.ceil(itemsOf(cat).length / PER_PAGE)); }

  /* ------------------------------------------------------------------------
     Aufbau (einmalig)
     ------------------------------------------------------------------------ */
  function build() {
    root = el('div', { id: 'oxw', class: 'oxw', 'aria-hidden': 'true' });
    root.appendChild(el('div', { class: 'oxw-vignette' }));

    var stage = el('div', { class: 'oxw-stage' });
    tabsEl = el('div', { class: 'oxw-tabs' });
    root.appendChild(tabsEl);        // nicht in die Bühne: transform würde position:fixed verschieben

    var wrap = el('div', { class: 'oxw-wheel' });
    svg = el('svg', { class: 'oxw-svg', viewBox: '-500 -500 1000 1000' }, null, true);

    var defs = el('defs', null, null, true);
    var g1 = el('linearGradient', { id: 'oxw-hot', x1: '0', y1: '0', x2: '1', y2: '1' }, null, true);
    g1.appendChild(el('stop', { offset: '0', class: 'oxw-stop-a' }, null, true));
    g1.appendChild(el('stop', { offset: '1', class: 'oxw-stop-b' }, null, true));
    defs.appendChild(g1);
    svg.appendChild(defs);

    svg.appendChild(el('circle', { class: 'oxw-ring', r: R_OUT + 14 }, null, true));
    segLayer = el('g', { class: 'oxw-segs' }, null, true);
    svg.appendChild(segLayer);
    svg.appendChild(el('circle', { class: 'oxw-core', r: R_IN - 28 }, null, true));
    wrap.appendChild(svg);

    hub = el('div', { class: 'oxw-hub' });
    hub.appendChild(el('div', { class: 'oxw-hub-title' }));
    hub.appendChild(el('div', { class: 'oxw-hub-meta' }));
    hub.appendChild(el('div', { class: 'oxw-hub-text' }));
    hub.appendChild(el('div', { class: 'oxw-hub-tag' }));
    wrap.appendChild(hub);

    pagerEl = el('div', { class: 'oxw-pager' });
    wrap.appendChild(pagerEl);
    stage.appendChild(wrap);
    root.appendChild(stage);

    footEl = el('div', { class: 'oxw-foot' });
    root.appendChild(footEl);

    document.body.appendChild(root);

    root.addEventListener('mousemove', onMove);
    root.addEventListener('mousedown', onDown);
    root.addEventListener('contextmenu', function (e) { e.preventDefault(); });
    root.addEventListener('wheel', onWheel, { passive: true });
  }

  /* ------------------------------------------------------------------------
     Zeichnen
     ------------------------------------------------------------------------ */
  function renderTabs() {
    tabsEl.textContent = '';
    tabsEl.appendChild(el('span', { class: 'oxw-key' }, 'Q'));
    var cats = state.data.categories || [];
    for (var i = 0; i < cats.length; i++) (function (c) {
      var n = itemsOf(c.id).length;
      var b = el('button', { type: 'button', class: 'oxw-tab' + (c.id === state.cat ? ' is-active' : '') + (n === 0 ? ' is-none' : ''), 'data-cat': c.id });
      var ic = el('svg', { viewBox: '0 0 24 24', class: 'oxw-tab-ic' }, null, true);
      ic.appendChild(el('path', { d: ICONS[c.icon] || ICONS.other }, null, true));
      b.appendChild(ic);
      b.appendChild(el('span', { class: 'oxw-tab-l' }, c.label));
      b.appendChild(el('span', { class: 'oxw-tab-n' }, String(n)));
      b.addEventListener('mousedown', function (e) { e.stopPropagation(); setCat(c.id); });
      tabsEl.appendChild(b);
    })(cats[i]);
    tabsEl.appendChild(el('span', { class: 'oxw-key' }, 'E'));
  }

  function renderPager() {
    pagerEl.textContent = '';
    var pages = pagesOf(state.cat);
    if (pages < 2) return;
    for (var p = 0; p < pages; p++) pagerEl.appendChild(el('i', { class: p === state.page ? 'is-on' : '' }));
  }

  function renderFoot() {
    var s = state.data.stats || {};
    footEl.textContent = '';
    var left = el('div', { class: 'oxw-foot-l' });
    left.appendChild(el('b', null, 'Slots ' + (s.slots || 0) + '/' + (s.maxSlots || 0)));
    left.appendChild(el('span', null, kg(s.weight) + ' / ' + kg(s.maxWeight)));
    left.appendChild(el('span', { class: 'oxw-bp' + (s.backpack ? ' is-on' : '') }, s.backpack ? 'Rucksack: ' + s.backpack : 'Kein Rucksack'));
    footEl.appendChild(left);
    if (s.loadout) footEl.appendChild(el('div', { class: 'oxw-foot-c' + (s.holster ? ' is-holster' : '') }, s.loadout));
    var hint = state.data.mode === 'toggle'
      ? 'Klick = benutzen  ·  Mausrad = Seite  ·  Q / E = Kategorie  ·  TAB / Esc = schließen'
      : 'TAB loslassen oder Klick = benutzen  ·  Mausrad = Seite  ·  Q / E = Kategorie';
    footEl.appendChild(el('div', { class: 'oxw-foot-r' }, hint));
  }

  function renderSegments() {
    segLayer.textContent = '';
    var all = itemsOf(state.cat);
    state.pageItems = all.slice(state.page * PER_PAGE, state.page * PER_PAGE + PER_PAGE);

    for (var i = 0; i < PER_PAGE; i++) {
      var it = state.pageItems[i];
      var g = el('g', { class: 'oxw-seg' + (it ? '' : ' is-empty') + (it && it.equipped ? ' is-equipped' : ''), 'data-i': i }, null, true);
      g.style.setProperty('--i', i);
      g.appendChild(el('path', { class: 'oxw-seg-bg', d: sector(i) }, null, true));

      if (it) {
        var c = pol((R_IN + R_OUT) / 2 - 6, i * (360 / PER_PAGE));
        var cx = c[0], cy = c[1];
        var ph = el('text', { class: 'oxw-ph', x: f(cx), y: f(cy + 22), 'text-anchor': 'middle' }, String(it.label || '?').charAt(0).toUpperCase(), true);
        g.appendChild(ph);
        var img = el('image', { class: 'oxw-img', x: f(cx - 72), y: f(cy - 92), width: 144, height: 144, preserveAspectRatio: 'xMidYMid meet' }, null, true);
        img.setAttribute('href', it.image);
        img.addEventListener('error', function (ev) { var seg = ev.target.parentNode; ev.target.remove(); if (seg) seg.classList.add('is-broken'); });
        g.appendChild(img);

        g.appendChild(el('text', { class: 'oxw-name', x: f(cx), y: f(cy + 78), 'text-anchor': 'middle' }, trunc(it.label, CFG.maxName), true));

        if (it.count > 1) {
          var bx = cx + 74, by = cy - 80;
          g.appendChild(el('rect', { class: 'oxw-cnt-bg', x: f(bx - 40), y: f(by - 22), width: 70, height: 36, rx: 10 }, null, true));
          g.appendChild(el('text', { class: 'oxw-cnt', x: f(bx - 5), y: f(by + 5), 'text-anchor': 'middle' }, '×' + it.count, true));
        }
        if (typeof it.durability === 'number') {
          var w = 110, pct = Math.max(0, Math.min(100, it.durability)) / 100;
          g.appendChild(el('rect', { class: 'oxw-dur-bg', x: f(cx - w / 2), y: f(cy + 92), width: w, height: 7, rx: 3.5 }, null, true));
          var bar = el('rect', { class: 'oxw-dur' + (pct < 0.2 ? ' is-low' : pct < 0.5 ? ' is-mid' : ''), x: f(cx - w / 2), y: f(cy + 92), width: f(w * pct), height: 7, rx: 3.5 }, null, true);
          g.appendChild(bar);
        }
        if (it.equipped) {
          var m = pol(R_OUT - 22, i * (360 / PER_PAGE));
          g.appendChild(el('circle', { class: 'oxw-eq', cx: f(m[0]), cy: f(m[1]), r: 9 }, null, true));
        }
      }
      segLayer.appendChild(g);
    }
  }

  function renderHub() {
    var t = hub.children[0], m = hub.children[1], d = hub.children[2], tag = hub.children[3];
    var it = state.hover >= 0 ? state.pageItems[state.hover] : null;
    hub.classList.toggle('has-item', !!it);

    if (it) {
      t.textContent = it.label;
      var meta = [kg(it.weight)];
      if (it.count > 1) meta.unshift('×' + it.count);
      if (typeof it.durability === 'number') meta.push(Math.round(it.durability) + ' %');
      if (typeof it.ammo === 'number') meta.push(it.ammo + ' Schuss');
      m.textContent = meta.join('  ·  ');
      d.textContent = it.description || '';
      tag.textContent = it.equipped ? (/^backpack/.test(it.name) ? 'ANGELEGT' : 'AUSGERÜSTET') : (it.passive ? 'NICHT BENUTZBAR' : 'BENUTZEN');
      tag.className = 'oxw-hub-tag' + (it.equipped ? ' is-eq' : '');
      return;
    }

    var cats = state.data.categories || [], name = '';
    for (var i = 0; i < cats.length; i++) if (cats[i].id === state.cat) name = cats[i].label;
    var n = itemsOf(state.cat).length, pages = pagesOf(state.cat);
    t.textContent = name;
    m.textContent = n === 0 ? 'Leer' : n + (n === 1 ? ' Gegenstand' : ' Gegenstände') + (pages > 1 ? '  ·  Seite ' + (state.page + 1) + '/' + pages : '');
    d.textContent = n === 0 ? 'In dieser Kategorie liegt nichts in deinem Inventar.' : 'Bewege die Maus über einen Gegenstand.';
    tag.textContent = '';
    tag.className = 'oxw-hub-tag';
  }

  function renderAll() {
    renderTabs(); renderSegments(); renderPager(); renderFoot();
    setHover(-1, true);
  }

  /* ------------------------------------------------------------------------
     Navigation
     ------------------------------------------------------------------------ */
  function setCat(id) {
    if (id === state.cat) return;
    state.cat = id; state.lastCat = id; state.page = 0;
    renderTabs(); renderSegments(); renderPager();
    setHover(-1, true);
  }
  function stepCat(d) {
    var cats = state.data.categories || [], idx = 0;
    for (var i = 0; i < cats.length; i++) if (cats[i].id === state.cat) idx = i;
    setCat(cats[(idx + d + cats.length) % cats.length].id);
  }
  function stepPage(d) {
    var pages = pagesOf(state.cat);
    if (pages < 2) return false;
    state.page = (state.page + d + pages) % pages;
    renderSegments(); renderPager();
    setHover(-1, true);
    return true;
  }

  function setHover(i, force) {
    if (!force && i === state.hover) return;
    state.hover = i;
    var segs = segLayer.children;
    for (var k = 0; k < segs.length; k++) segs[k].classList.toggle('is-hover', k === i);
    renderHub();
  }

  /* ------------------------------------------------------------------------
     Eingaben
     ------------------------------------------------------------------------ */
  function pick(e) {
    var r = svg.getBoundingClientRect();
    var cx = r.left + r.width / 2, cy = r.top + r.height / 2;
    var scale = r.width / 1000;
    var dx = (e.clientX - cx) / scale, dy = (e.clientY - cy) / scale;
    var dist = Math.sqrt(dx * dx + dy * dy);
    if (dist < R_IN - 20 || dist > R_OUT + 120) return -1;
    var ang = Math.atan2(dx, -dy) * 180 / Math.PI;            // 0° oben, im Uhrzeigersinn
    if (ang < 0) ang += 360;
    var i = Math.round(ang / (360 / PER_PAGE)) % PER_PAGE;
    return state.pageItems[i] ? i : -1;
  }
  function onMove(e) {
    if (!state.open) return;
    state.moved = true;
    setHover(pick(e));
  }
  function use(it) {
    if (!it) return;
    hide();
    post('oxWheelUse', { slot: it.slot });
  }
  function onDown(e) {
    if (!state.open || e.button !== 0) return;
    var i = pick(e);
    if (i >= 0) use(state.pageItems[i]);
  }
  function onWheel(e) {
    if (!state.open) return;
    var d = e.deltaY > 0 ? 1 : -1;
    if (!stepPage(d)) stepCat(d);
  }
  function onKey(e) {
    if (!state.open) return;
    var k = e.key;
    if (k === 'Tab') { e.preventDefault(); return; }
    if (e.repeat) return;
    if (k === 'q' || k === 'Q' || k === 'ArrowLeft') { e.preventDefault(); stepCat(-1); }
    else if (k === 'e' || k === 'E' || k === 'ArrowRight') { e.preventDefault(); stepCat(1); }
    else if (k === 'Escape') { e.preventDefault(); e.stopPropagation(); hide(); post('oxWheelClose'); }
  }

  /* ------------------------------------------------------------------------
     Anzeigen / Verstecken
     ------------------------------------------------------------------------ */
  function show(data) {
    if (!root) build();
    state.data = data;
    state.moved = false;
    state.hover = -1;

    var cats = data.categories || [], first = null, equippedCat = null;
    for (var i = 0; i < data.items.length; i++) {
      if (data.items[i].equipped && data.items[i].cat === 'weapons') equippedCat = 'weapons';
    }
    for (var c = 0; c < cats.length; c++) if (!first && itemsOf(cats[c].id).length) first = cats[c].id;
    var want = equippedCat || (state.lastCat && itemsOf(state.lastCat).length ? state.lastCat : first) || (cats[0] && cats[0].id);
    state.cat = want; state.lastCat = want; state.page = 0;

    renderAll();
    state.open = true;
    root.setAttribute('aria-hidden', 'false');
    root.classList.remove('is-closing');
    root.classList.add('is-open');
    document.documentElement.classList.add('oxw-active');
  }
  function hide() {
    state.open = false;
    if (!root) return;
    root.setAttribute('aria-hidden', 'true');
    root.classList.remove('is-open');
    document.documentElement.classList.remove('oxw-active');
  }
  function release() {
    if (!state.open) return;
    var it = state.data && state.data.selectOnRelease && state.moved && state.hover >= 0 ? state.pageItems[state.hover] : null;
    if (it) use(it); else { hide(); post('oxWheelClose'); }
  }

  window.addEventListener('message', function (e) {
    var m = e.data;
    if (!m || m.action !== 'oxWheel') return;
    var d = m.data || {};
    if (d.show === false) return hide();
    if (d.release) return release();
    if (d.show && d.items) show(d);
  });
  window.addEventListener('keydown', onKey, true);

  // Für Tests in der F8-Konsole:  oxWheel.show({ ... })
  window.oxWheel = { show: show, hide: hide, release: release };
})();
