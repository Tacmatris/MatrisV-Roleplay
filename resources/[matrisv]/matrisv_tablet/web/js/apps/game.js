/* 2048: Zahlen schieben, mit Bestenliste für den ganzen Server */
(() => {
  const U = T.ui, D = T.data, empty = b => b.map((v, i) => v ? -1 : i).filter(i => i >= 0), add = s => { const e = empty(s.b); if (e.length) { const i = e[Math.floor(Math.random() * e.length)]; s.b[i] = Math.random() < .9 ? 2 : 4; s.fresh = i; } };
  const fresh = s => { Object.assign(s, { b: Array(16).fill(0), score: 0, over: false, won: false, fresh: -1, hit: [] }); add(s); add(s); return s; };
  const LINES = { left: i => [0, 1, 2, 3].map(k => i * 4 + k), right: i => [3, 2, 1, 0].map(k => i * 4 + k), up: i => [0, 1, 2, 3].map(k => k * 4 + i), down: i => [3, 2, 1, 0].map(k => k * 4 + i) };
  const slide = (s, dir) => { const old = s.b.join(); s.hit = []; for (let i = 0; i < 4; i++) { const idx = LINES[dir](i), v = idx.map(k => s.b[k]).filter(Boolean), out = []; while (v.length) { const a = v.shift(); if (v[0] === a) { v.shift(); out.push(a * 2); s.score += a * 2; s.hit.push(idx[out.length - 1]); if (a * 2 === 2048) s.won = true; } else out.push(a); } idx.forEach((k, j) => { s.b[k] = out[j] || 0; }); } return s.b.join() !== old; };
  const stuck = b => !empty(b).length && !b.some((v, i) => (i % 4 < 3 && b[i + 1] === v) || (i < 12 && b[i + 4] === v));
  const best = () => D.scores.find(x => x[2])?.[1] || 0;
  // Nur ein neuer Rekord geht an den Server
  const send = async s => { if (!s.score || s.sent === s.score || s.score <= Math.max(best(), T.settings.best2048 || 0)) return; s.sent = s.score; T.set({ best2048: s.score }); const r = await T.api('game:score', { score: s.score }); if (r.ok && r.data) T.mergeData(r.data); };
  const KEY = { ArrowLeft: 'left', ArrowRight: 'right', ArrowUp: 'up', ArrowDown: 'down', a: 'left', d: 'right', w: 'up', s: 'down' };
  const move = (c, dir) => { const s = c.s; if (s.over || !slide(s, dir)) return; add(s); if (stuck(s.b)) { s.over = true; send(s); } c.render(); };
  T.app({
    id: 'game', name: '2048', icon: 'game-controller', tint: 'linear-gradient(#edb73b,#c2761a)', local: true, state: () => fresh({}),
    open: c => {
      c.key = e => { if (T.lock.locked || !T.device.open || T.device.walk || c.sheetEl || /INPUT|TEXTAREA|SELECT/.test(document.activeElement?.tagName) || !KEY[e.key]) return; e.preventDefault(); move(c, KEY[e.key]); }; addEventListener('keydown', c.key);
      let p = null; c.el.addEventListener('pointerdown', e => { p = e.target.closest('.g2048') && [e.clientX, e.clientY]; }); c.up = e => { if (!p) return; const x = e.clientX - p[0], y = e.clientY - p[1]; p = null; if (Math.max(Math.abs(x), Math.abs(y)) > 24) move(c, Math.abs(x) > Math.abs(y) ? x > 0 ? 'right' : 'left' : y > 0 ? 'down' : 'up'); }; addEventListener('pointerup', c.up);
    },
    close: c => { removeEventListener('keydown', c.key); removeEventListener('pointerup', c.up); send(c.s); },
    view: c => {
      const s = c.s, top = Math.max(best(), T.settings.best2048 || 0, s.score);
      return U.page({ title: '2048', actions: U.btn('Neues Spiel', { act: 'again' }, { icon: 'ui:arrow-clockwise' }), body: html`<div class="g-wrap"><div class="g-main"><div class="g-score"><span>Punkte<b>${T.num(s.score)}</b></span><span>Dein Rekord<b>${T.num(top)}</b></span></div><div class="g2048" role="img" aria-label="Spielfeld, ${s.score} Punkte">${s.b.map((v, i) => html`<i class="${v ? 'v' + Math.min(v, 4096) : ''} ${i === s.fresh ? 'new' : s.hit.includes(i) ? 'hit' : ''}">${v || ''}</i>`)}${s.over && html`<div class="g-over"><b>Kein Zug mehr möglich</b><span>${T.num(s.score)} Punkte</span>${U.btn('Noch einmal', { act: 'again' }, { kind: 'pri' })}</div>`}</div><p class="muted small">Pfeiltasten, WASD oder wischen. Gleiche Zahlen verschmelzen.${s.won ? ' Die 2048 hast du geschafft.' : ''}</p></div>
        <div>${T.has('scores') && U.group('Bestenliste', D.scores.length ? D.scores.map((x, i) => U.row({ lead: html`<b class="g-rank">${i + 1}</b>`, title: html`<span style="font-weight:${x[2] ? 700 : 500}">${x[0]}</span>`, val: T.num(x[1]), strong: true })) : html`<div class="row"><span class="t muted">Noch keine Einträge</span></div>`)}</div></div>` });
    },
    actions: { again: c => { send(c.s); fresh(c.s); c.render(); } },
  });
})();
