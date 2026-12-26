/* Rechner mit Verlauf, auch über die Tastatur bedienbar */
(() => {
  const U = T.ui, OP = { '+': (a, b) => a + b, '−': (a, b) => a - b, '×': (a, b) => a * b, '÷': (a, b) => a / b };
  const show = n => { if (!Number.isFinite(n)) return 'Nicht möglich'; const r = +n.toPrecision(12); return Math.abs(r) >= 1e15 || r && Math.abs(r) < 1e-9 ? r.toExponential(6).replace('.', ',') : r.toLocaleString('de-DE', { maximumFractionDigits: 9 }); };
  const typed = s => { const [i, f] = s.split('.'); return (i === '-' || i === '-0' ? i.replace('-', '−') : (+i).toLocaleString('de-DE')) + (f == null ? '' : ',' + f); };
  const KEYS = [['C', 'fn'], ['±', 'fn'], ['%', 'fn'], ['÷', 'op'], ['7'], ['8'], ['9'], ['×', 'op'], ['4'], ['5'], ['6'], ['−', 'op'], ['1'], ['2'], ['3'], ['+', 'op'], ['0', 'zero'], [','], ['=', 'eq']], MAP = { '*': '×', x: '×', '/': '÷', '-': '−', '.': ',', Enter: '=', Backspace: 'back', Delete: 'C', c: 'C' };
  const press = (c, k) => {
    const s = c.s, num = () => s.cur === '' ? s.acc ?? 0 : +s.cur;
    if (/^\d$/.test(k)) { if (s.done) { s.cur = ''; s.done = false; } if (s.cur.replace(/\D/g, '').length < 12) s.cur = s.cur === '0' ? k : s.cur === '-0' ? '-' + k : s.cur + k; }
    else if (k === ',') { if (s.done) { s.cur = ''; s.done = false; } if (!s.cur.includes('.')) s.cur = (s.cur || '0') + '.'; }
    else if (k === 'C') Object.assign(s, { cur: '', acc: null, op: '', done: false });
    else if (k === 'back') { s.cur = s.done ? '' : s.cur.slice(0, -1); if (s.cur === '-') s.cur = ''; s.done = false; }
    else if (k === '±') { const n = s.cur || '0'; s.cur = n[0] === '-' ? n.slice(1) : '-' + n; s.done = false; }
    else if (k === '%') { const n = num(); s.cur = String(+((s.op === '+' || s.op === '−') && s.acc != null ? s.acc * n / 100 : n / 100).toPrecision(12)); s.done = true; }
    else if (OP[k] || k === '=') {
      if (s.op && s.cur !== '') { const a = s.acc, b = +s.cur, r = OP[s.op](a, b); if (k === '=') { s.log = [[`${show(a)} ${s.op} ${show(b)}`, r], ...s.log].slice(0, 30); s.acc = null; s.op = ''; s.cur = Number.isFinite(r) ? String(r) : ''; s.bad = !Number.isFinite(r); s.done = true; } else { s.acc = r; s.cur = ''; } }
      else if (k !== '=') { s.acc = num(); s.cur = ''; }
      if (k !== '=') { s.op = k; s.done = false; if (!Number.isFinite(s.acc)) Object.assign(s, { acc: null, op: '', bad: true }); }
    }
    if (k !== '=' && !OP[k]) s.bad = false; c.render();
  };
  T.app({
    id: 'calc', name: 'Rechner', icon: 'calculator', tint: 'linear-gradient(#49525c,#20262c)', local: true, state: () => ({ cur: '', acc: null, op: '', done: false, log: [] }),
    open: c => { c.key = e => { if (T.lock.locked || !T.device.open || T.device.walk || /INPUT|TEXTAREA|SELECT/.test(document.activeElement?.tagName) || e.ctrlKey || e.altKey) return; const k = MAP[e.key] || e.key; if (/^[\d,+−×÷=%C]$|^back$/.test(k)) { e.preventDefault(); press(c, k); } }; addEventListener('keydown', c.key); }, close: c => removeEventListener('keydown', c.key),
    view: c => { const s = c.s; return html`<div class="pane"><header class="nav"><h1>Rechner</h1></header><div class="body calc"><div class="calc-main"><div class="calc-out" aria-live="polite"><small>${s.op ? `${show(s.acc)} ${s.op}` : ''}</small><b>${s.bad ? 'Nicht möglich' : s.cur !== '' ? (s.done ? show(+s.cur) : typed(s.cur)) : s.acc != null ? show(s.acc) : '0'}</b></div><div class="calc-keys">${KEYS.map(([k, cls]) => html`<button class="${cls || ''} ${k === s.op && s.cur === '' ? 'on' : ''}" data-act="key" data-k="${k}">${k}</button>`)}</div></div><div class="calc-log">${s.log.length ? html`${U.group('Verlauf', s.log.map((l, i) => U.row({ title: show(l[1]), sub: l[0], data: { act: 'use', i } })))}${U.btn('Verlauf löschen', { act: 'clear' })}` : html`<h3>Verlauf</h3><p class="muted">Deine Rechnungen stehen hier. Klick auf ein Ergebnis übernimmt es.</p>`}</div></div></div>`; },
    actions: { key: (c, d, el) => { el.blur(); press(c, d.k); }, use: (c, d) => { const r = c.s.log[+d.i][1]; if (Number.isFinite(r)) { c.s.cur = String(r); c.s.done = true; c.s.bad = false; c.render(); } }, clear: c => c.set({ log: [] }) },
  });
})();
