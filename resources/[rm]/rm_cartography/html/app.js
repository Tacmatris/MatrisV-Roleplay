/*
  rm_cartography :: app.js
  Ansicht 'carto': Entdeckerbuch mit Skizzenkarte (Canvas, Raster), Landmarken, Regionen, Erstentdecker-Tafel und Zeichentisch.
  Das Raster kommt als Hex-Bitfeld vom Server; der Client zeigt es nur an. Alle Texte per textContent.
*/
(() => {
  'use strict';
  const U = window.RMUI;
  const { h, btn, badge, $ } = U;

  U.addReasons({
    not_at_table: 'Ihr steht an keinem Zeichentisch.', invalid_region: 'Unbekannte Region.', coverage_too_low: 'Ihr kennt diese Region noch zu wenig.',
    need_quill: 'Ihr braucht eine Schreibfeder.', need_materials: 'Es fehlen Papier oder Tinte.', cannot_carry: 'Ihr könnt nichts mehr tragen.',
    document_failed: 'Die Karte konnte nicht ausgestellt werden.', invalid_slot: 'Ungültige Karte.', map_not_found: 'Diese Karte habt Ihr nicht dabei.',
    map_forged: 'Diese Karte ist eine Fälschung.', map_invalid: 'Diese Karte ist ungültig.', busy: 'Ihr seid beschäftigt.', moved: 'Abgebrochen: Ihr habt Euch bewegt.', cancelled: 'Abgebrochen.',
  });

  const S = { view: null, data: null, busy: false, tab: 'map', region: '', hover: null };
  const app = $('app');
  const frame = $('frame');
  const content = $('content');
  const panel = (...kids) => h('section', { class: 'panel rm-parchment' }, ...kids);
  const side = (...kids) => h('section', { class: 'panel side rm-parchment' }, ...kids);
  const kv = (rows) => h('div', { class: 'kv' }, ...rows.flatMap(([k, v]) => [h('span', { text: k }), typeof v === 'object' && v ? v : h('span', { text: v ?? '–' })]));

  function hide() {
    S.view = null;
    S.data = null;
    S.prog = null;
    U.closeModal(null);
    progressEl.classList.add('rm-hidden');
    app.classList.add('rm-hidden');
  }
  function close() {
    if (!S.view) return;
    if (S.prog) U.post('ca:cancel', {});
    hide();
    U.post('ca:close', {});
  }
  $('btn-close').addEventListener('click', close);
  function fill(...kids) { content.replaceChildren(...[].concat(...kids).filter(Boolean)); }

  const progLabel = h('div', { class: 'pg-label' });
  const progFill = h('div', { class: 'pg-fill' });
  const progressEl = h('div', { class: 'progress-ov rm-parchment rm-hidden' }, progLabel, h('div', { class: 'pg-track' }, progFill),
    h('div', { class: 'row-inline', style: 'justify-content:center;margin-top:6px' }, btn('Abbrechen', () => U.post('ca:cancel', {}), 'ghost')));
  frame.appendChild(progressEl);
  function showProgress(p) {
    S.prog = { ends: Date.now() + p.seconds * 1000, total: p.seconds * 1000 };
    progLabel.textContent = p.label;
    progressEl.classList.remove('rm-hidden');
    const tick = () => {
      if (!S.prog) return;
      const left = Math.max(0, S.prog.ends - Date.now());
      progFill.style.width = `${100 - (left / S.prog.total) * 100}%`;
      if (left > 0) requestAnimationFrame(tick);
    };
    tick();
  }
  function endProgress() { S.prog = null; progressEl.classList.add('rm-hidden'); }

  async function run(promise, timeoutMsg) {
    if (S.busy) return { ok: false };
    S.busy = true;
    const r = await U.act(promise, null);
    S.busy = false;
    if (r.ok && r.data && typeof r.data === 'object' && S.view) {
      if (r.data.view) S.data = r.data.view;
      if (r.data.result) U.toast(r.data.result.label, 'success');
      else if (timeoutMsg) U.toast(timeoutMsg, 'success');
      render();
    }
    return r;
  }

  // ---------------------------------------------------------------------------
  // Bitfeld (wie shared/logic.lua): Zelle i in Byte floor(i/8), Bit i % 8
  // ---------------------------------------------------------------------------
  function decode(hex, total) {
    const bytes = new Uint8Array(Math.ceil(total / 8));
    if (typeof hex !== 'string' || hex.length !== bytes.length * 2 || /[^0-9a-f]/i.test(hex)) return bytes;
    for (let i = 0; i < bytes.length; i++) bytes[i] = parseInt(hex.substr(i * 2, 2), 16);
    return bytes;
  }
  const has = (bytes, i) => ((bytes[i >> 3] >> (i & 7)) & 1) === 1;

  // ---------------------------------------------------------------------------
  // Skizzenkarte
  // ---------------------------------------------------------------------------
  function drawMap(canvas, d) {
    const g = d.grid;
    const px = 12;
    canvas.width = g.cols * px;
    canvas.height = g.rows * px;
    const ctx = canvas.getContext('2d');
    const bits = decode(d.cells, g.cols * g.rows);
    ctx.fillStyle = '#3a2a1a';
    ctx.fillRect(0, 0, canvas.width, canvas.height);
    for (let cy = 0; cy < g.rows; cy++) {
      for (let cx = 0; cx < g.cols; cx++) {
        const i = cy * g.cols + cx;
        if (!has(bits, i)) continue;
        const y = (g.rows - 1 - cy) * px; // Norden oben
        ctx.fillStyle = (cx + cy) % 2 ? '#efe0b9' : '#eadab0';
        ctx.fillRect(cx * px, y, px, px);
      }
    }
    // Rasterlinien (fein)
    ctx.strokeStyle = 'rgba(43,29,18,.12)';
    ctx.lineWidth = 1;
    for (let cx = 0; cx <= g.cols; cx += 5) { ctx.beginPath(); ctx.moveTo(cx * px + 0.5, 0); ctx.lineTo(cx * px + 0.5, canvas.height); ctx.stroke(); }
    for (let cy = 0; cy <= g.rows; cy += 5) { ctx.beginPath(); ctx.moveTo(0, cy * px + 0.5); ctx.lineTo(canvas.width, cy * px + 0.5); ctx.stroke(); }
    // Landmarken
    const toPx = (x, y) => [((x - g.minX) / g.cell) * px, (g.rows - (y - g.minY) / g.cell) * px];
    for (const lm of U.arr(d.landmarks)) {
      const [x, y] = toPx(lm.x, lm.y);
      ctx.beginPath();
      ctx.arc(x, y, 5, 0, Math.PI * 2);
      ctx.fillStyle = lm.source === 'found' ? '#8a5a1c' : '#5a6e3a';
      ctx.fill();
      ctx.strokeStyle = '#2b1d12';
      ctx.lineWidth = 1.5;
      ctx.stroke();
      if (S.hover === lm.id) {
        ctx.font = '13px serif';
        ctx.fillStyle = '#2b1d12';
        ctx.fillText(lm.label, x + 8, y - 6);
      }
    }
    // Kompassrose
    ctx.save();
    ctx.translate(canvas.width - 34, 34);
    ctx.fillStyle = '#2b1d12';
    ctx.beginPath(); ctx.moveTo(0, -20); ctx.lineTo(5, 0); ctx.lineTo(0, 20); ctx.lineTo(-5, 0); ctx.closePath(); ctx.fill();
    ctx.font = 'bold 12px serif'; ctx.textAlign = 'center'; ctx.fillText('N', 0, -24);
    ctx.restore();
    return { toPx };
  }

  function renderMap() {
    const d = S.data;
    const canvas = h('canvas', { 'aria-label': `Skizzenkarte, ${d.cellCount} von ${d.totalCells} Feldern erkundet` });
    const geo = drawMap(canvas, d);
    canvas.addEventListener('mousemove', (e) => {
      const r = canvas.getBoundingClientRect();
      const sx = canvas.width / r.width, sy = canvas.height / r.height;
      const mx = (e.clientX - r.left) * sx, my = (e.clientY - r.top) * sy;
      let best = null, bd = 100;
      for (const lm of U.arr(d.landmarks)) {
        const [x, y] = geo.toPx(lm.x, lm.y);
        const dd = (x - mx) ** 2 + (y - my) ** 2;
        if (dd < bd) { bd = dd; best = lm.id; }
      }
      if (best !== S.hover) { S.hover = best; drawMap(canvas, d); }
    });
    const pct = U.arr(d.regions).length ? Math.round((d.cellCount / d.totalCells) * 100) : 0;
    fill(panel(h('h2', { text: 'Skizzenkarte' }), h('div', { class: 'mapwrap' }, canvas),
      h('div', { class: 'legend' },
        h('span', null, h('span', { class: 'sw', style: 'background:#efe0b9' }), 'erkundet'),
        h('span', null, h('span', { class: 'sw', style: 'background:#3a2a1a' }), 'unbekannt'),
        h('span', null, h('span', { class: 'sw', style: 'background:#8a5a1c;border-radius:50%' }), 'selbst entdeckt'),
        h('span', null, h('span', { class: 'sw', style: 'background:#5a6e3a;border-radius:50%' }), 'von Karte gelernt'))),
    side(h('h2', { text: 'Euer Stand' }), kv([['Felder', `${d.cellCount} / ${d.totalCells} (${pct} %)`], ['Landmarken', `${U.arr(d.landmarks).length} / ${d.landmarksTotal}`],
      ['Kompass', d.compass ? 'dabei – die Umgebung zählt mit' : 'nicht dabei']]),
    h('div', { class: 'note', text: `Für jede Landmarke, die Ihr selbst erreicht, zahlt die Gesellschaft ${U.money(d.rewards.landmark)}; dem Ersten auf dem Server zusätzlich ${U.money(d.rewards.first)} – solange ihre Kasse reicht.` })));
  }

  function renderLandmarks() {
    const d = S.data;
    const list = U.arr(d.landmarks).slice().sort((a, b) => a.regionLabel.localeCompare(b.regionLabel) || a.label.localeCompare(b.label));
    fill(panel(h('h2', { text: 'Landmarken' }),
      list.length ? h('table', { class: 'tbl' }, h('thead', null, h('tr', null, ...['Landmarke', 'Region', 'Herkunft'].map((t) => h('th', { text: t })))),
        h('tbody', null, ...list.map((lm) => h('tr', null, h('td', { text: lm.label }), h('td', { text: lm.regionLabel }),
          h('td', null, badge(lm.source === 'found' ? 'selbst entdeckt' : 'gelernt', lm.source === 'found' ? 'ok' : null)))))) :
        h('p', { class: 'small', text: 'Noch keine Landmarke. Reitet hinaus!' })),
    side(h('div', { class: 'note', text: `${list.length} von ${d.landmarksTotal} Landmarken. Fehlende Orte erscheinen erst, wenn Ihr dort wart oder sie von einer Karte gelernt habt.` })));
  }

  function covBar(r) {
    return h('div', { class: 'cov' }, h('div', { class: 'row-inline', style: 'justify-content:space-between' },
      h('strong', { text: r.label }), h('span', { class: 'small', text: `${r.pct} % · ${r.landmarks}/${r.landmarksTotal} Landmarken` })),
    h('div', { class: 'bar' }, h('div', { style: `width:${Math.min(100, r.pct)}%` }),
      ...U.arr(r.milestones).map((m) => h('span', { class: 'tick' + (m.done ? ' done' : ''), style: `left:${m.pct}%`, title: `${m.pct} %: ${U.money(m.reward)}${m.done ? ' (erhalten)' : ''}` }))));
  }

  function renderRegions() {
    const d = S.data;
    fill(panel(h('h2', { text: 'Regionen' }), ...U.arr(d.regions).map(covBar)),
      side(h('h3', { text: 'Meilensteine' }), h('div', { class: 'note', text: 'Jede Marke auf dem Balken zahlt einmal, sobald Ihr so viel einer Region erkundet habt. Die Praemie kommt aus der Staatskasse.' })));
  }

  function renderFirsts() {
    const list = U.arr(S.data.firsts);
    fill(panel(h('h2', { text: 'Tafel der Erstentdecker' }),
      list.length ? h('table', { class: 'tbl' }, h('thead', null, h('tr', null, ...['Landmarke', 'Region', 'Entdecker', 'Datum'].map((t) => h('th', { text: t })))),
        h('tbody', null, ...list.map((r) => h('tr', null, h('td', { text: r.label }), h('td', { text: r.region }),
          h('td', null, r.mine ? badge(r.name, 'ok') : h('span', { text: r.name })), h('td', { text: U.fmtDate(r.at) }))))) :
        h('p', { class: 'small', text: 'Noch hat niemand etwas entdeckt.' })));
  }

  function renderTable() {
    const d = S.data;
    const t = d.table;
    const regions = U.arr(d.regions);
    if (!S.region && regions.length) S.region = (regions.find((r) => r.pct >= t.minCoverage) || regions[0]).key;
    const r = regions.find((x) => x.key === S.region);
    const ready = r && r.pct >= t.minCoverage && t.quill && t.paper >= t.needPaper && t.ink >= t.needInk;
    const maps = U.arr(t.maps);
    fill(panel(h('h2', { text: t.label }), h('h3', { text: 'Karte zeichnen' }),
      U.field('Region', U.sel(regions.map((x) => ({ value: x.key, label: `${x.label} (${x.pct} %)` })), S.region, (v) => { S.region = v; render(); })),
      kv([['Abdeckung', r ? `${r.pct} % (nötig: ${t.minCoverage} %)` : '–'], ['Landmarken', r ? `${r.landmarks} werden eingetragen` : '–'],
        ['Feder', t.quill ? 'vorhanden' : 'fehlt'], ['Papier', `${t.paper} / ${t.needPaper}`], ['Tinte', `${t.ink} / ${t.needInk}`]]),
      h('div', { class: 'actions' }, btn('Karte zeichnen', () => run(U.callT(60000, 'draw', S.region)), '', ready ? {} : { disabled: true })),
      h('h3', { text: 'Karten studieren' }),
      maps.length ? h('table', { class: 'tbl' }, h('thead', null, h('tr', null, ...['Karte', 'Zeichner', 'Landmarken', 'Siegel', ''].map((x) => h('th', { text: x })))),
        h('tbody', null, ...maps.map((m) => h('tr', null, h('td', { text: `${m.regionLabel} (${m.coverage} %)` }), h('td', { text: m.author }), h('td', { text: String(m.landmarks) }),
          h('td', null, badge(m.statusLabel || m.status, m.status === 'valid' ? 'ok' : 'err')),
          h('td', null, btn('Studieren', () => run(U.callT(40000, 'study', m.slot)), 'ghost', m.status === 'valid' ? {} : { disabled: true })))))) :
        h('p', { class: 'small', text: 'Ihr habt keine Karte dabei.' })),
    side(h('div', { class: 'note', text: 'Eine gezeichnete Karte trägt Euer Siegel und die Landmarken, die Ihr kennt. Wer sie studiert, lernt die Orte – eine Prämie gibt es dafür nicht.' })));
  }

  function tabs() {
    const list = [['map', 'Skizzenkarte'], ['landmarks', 'Landmarken'], ['regions', 'Regionen'], ['firsts', 'Erstentdecker']];
    if (S.data.table) list.push(['table', 'Zeichentisch']);
    if (!list.find(([k]) => k === S.tab)) S.tab = list[0][0];
    $('tabs').replaceChildren(...list.map(([k, l]) => h('button', {
      class: 'rm-tab' + (S.tab === k ? ' active' : ''), role: 'tab', 'aria-selected': S.tab === k ? 'true' : 'false', type: 'button', text: l,
      onclick: () => { S.tab = k; render(); },
    })));
  }

  function render() {
    if (S.view !== 'carto') return;
    const d = S.data;
    frame.className = 'frame rm-leather';
    $('ca-title').textContent = d.table ? d.table.label : 'Entdeckerbuch';
    $('ca-sub').replaceChildren(...[badge(`${U.arr(d.landmarks).length}/${d.landmarksTotal} Landmarken`, null), d.compass ? badge('Kompass', 'ok') : null].filter(Boolean));
    tabs();
    if (S.tab === 'landmarks') renderLandmarks();
    else if (S.tab === 'regions') renderRegions();
    else if (S.tab === 'firsts') renderFirsts();
    else if (S.tab === 'table') renderTable();
    else renderMap();
  }

  function open(view, data) {
    U.closeModal(null);
    S.view = view;
    S.data = data || {};
    S.busy = false;
    S.region = '';
    S.hover = null;
    S.tab = S.data.tab || (S.data.table ? 'table' : 'map');
    app.classList.remove('rm-hidden');
    render();
    setTimeout(() => content.focus(), 0);
  }

  async function refresh() {
    if (!S.view || S.busy) return;
    const r = await U.call('view');
    if (r && r.ok && S.view) { S.data = r.data; render(); }
  }

  U.installKeys({ isOpen: () => S.view !== null, close });
  U.onMessage({
    open: (m) => open(m.view, m.data),
    close: () => hide(),
    refresh: () => refresh(),
    progress: (m) => showProgress(m.data || {}),
    progressEnd: () => endProgress(),
  });
})();
