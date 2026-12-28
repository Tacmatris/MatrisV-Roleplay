/* Homescreen und Dock mit Verschieben per Drag-and-drop */
(() => {
  const home = T.$('#home'), dock = T.$('#dock'), comps = new Map(); let page = 0, edit = false, drag = null;
  const grid = () => matchMedia('(max-aspect-ratio: 1/1)').matches ? [6, 7] : [8, 5];
  const isW = id => id.startsWith('w:'), size = id => isW(id) ? [T.widgets[id.slice(2)].w, T.widgets[id.slice(2)].h] : [1, 1];
  const items = () => {
    const av = T.available().map(a => a.id), dk = T.settings.dock.filter(i => av.includes(i)), lay = T.settings.layout.filter(i => isW(i) ? T.widgets[i.slice(2)] && (T.widgets[i.slice(2)].show?.() ?? true) : av.includes(i) && !dk.includes(i));
    return { dk, lay: [...lay, ...av.filter(i => !lay.includes(i) && !dk.includes(i))] };
  };
  // Legt Einträge der Reihe nach auf das erste freie Feld, volle Seiten laufen über
  const pack = (list, [C, R]) => { const pages = []; let p = 0; const grids = []; for (const id of list) { const [w, h] = size(id); let done = false; for (let q = p; !done; q++) { const g = grids[q] = grids[q] || new Set(); pages[q] = pages[q] || []; outer: for (let r = 0; r + h <= R; r++) for (let c = 0; c + w <= C; c++) { let ok = true; for (let i = 0; i < w && ok; i++) for (let j = 0; j < h && ok; j++) if (g.has((r + j) * C + c + i)) ok = false; if (ok) { for (let i = 0; i < w; i++) for (let j = 0; j < h; j++) g.add((r + j) * C + c + i); pages[q].push([id, c, r, w, h]); done = true; break outer; } } } } return pages; };
  const appBtn = (def, lbl, n) => html`<button class="${lbl ? 'h-app' : ''}" data-app="${def.id}" aria-label="${def.name}"><span class="icw">${T.ui.appIcon(def)}${n > 0 && html`<b class="badge">${n}</b>`}</span>${lbl && html`<span class="lbl">${def.name}</span>`}</button>`;
  const draw = () => {
    if (!T.data.profile) return; const [C, R] = grid(), { dk, lay } = items(), bd = T.badges(), pages = pack(lay, [C, R]); page = Math.min(page, pages.length - 1);
    home.style.setProperty('--cols', C); home.style.setProperty('--rows', R); home.classList.toggle('edit', edit); dock.className = 'glass' + (edit ? ' edit' : '');
    T.paint(home, html`${edit && html`<div class="edit-bar"><button class="glass" data-h="add">Widget hinzufügen</button><button class="glass" data-h="done">Fertig</button></div>`}<div class="pages" data-scroll="pages">${pages.map(p => html`<div class="page">${p.map(([id, c, r, w, h]) => html`<div class="h-item ${drag?.id === id ? 'drag' : ''}" data-id="${id}" style="grid-area:${r + 1}/${c + 1}/span ${h}/span ${w}">${isW(id) ? html`<div role="button" tabindex="0" style="height:100%;cursor:pointer" data-app="${T.widgets[id.slice(2)].app}" aria-label="${T.widgets[id.slice(2)].name}">${T.widgets[id.slice(2)].view()}</div>` : appBtn(T.apps[id], true, bd[id])}${edit && isW(id) && html`<button class="rm" data-rm="${id}" aria-label="Entfernen">${T.icon('ui:minus')}</button>`}</div>`)}</div>`)}</div><div class="dots">${pages.length > 1 && pages.map((_, i) => html`<button data-page="${i}" class="${i === page ? 'on' : ''}" aria-label="Seite ${i + 1}"><i></i></button>`)}</div>`, comps);
    dock.innerHTML = dk.map(id => html`<div class="d-item ${drag?.id === id ? 'drag' : ''}" data-id="${id}">${appBtn(T.apps[id], false, bd[id])}</div>`).join('');
    T.$('.pages', home).onscroll = e => { const p = Math.round(e.target.scrollLeft / e.target.clientWidth); if (p !== page) { page = p; T.$$('.dots button', home).forEach((b, i) => b.classList.toggle('on', i === p)); } };
  };
  const setEdit = on => { edit = on; draw(); if (!on) T.$('.wpick')?.remove(); };
  const goPage = i => { const s = T.$('.pages', home); s.scrollTo({ left: i * s.clientWidth, behavior: document.documentElement.dataset.fx === 'low' ? 'auto' : 'smooth' }); };
  const addWidget = () => {
    const free = Object.entries(T.widgets).filter(([k, w]) => !T.settings.layout.includes('w:' + k) && (w.show?.() ?? true)); if (!free.length) return T.toast('Alle Widgets sind schon auf dem Homescreen.');
    const b = T.el(html`<div class="sheet" style="max-width:30rem"><header><h2>Widget hinzufügen</h2></header><div class="sbody"><div class="list">${free.map(([k, w]) => T.ui.row({ title: w.name, sub: w.w > 2 ? 'Breit' : 'Quadratisch', right: T.icon('ui:plus-circle'), data: { w: k } }))}</div></div></div>`, 'div', 'sheet-bg wpick'); b.style.zIndex = 45; b.style.color = 'var(--ink)';
    b.onclick = e => { const r = e.target.closest('[data-w]'); if (r) { T.set({ layout: ['w:' + r.dataset.w, ...T.settings.layout] }); goPage(0); } if (r || e.target === b) b.remove(); }; T.$('#screen').append(b);
  };

  const move = (id, targetId, toDock, after) => {
    const { dk, lay } = items(); let d = dk.filter(i => i !== id), l = lay.filter(i => i !== id); const list = toDock ? d : l; let at = targetId ? list.indexOf(targetId) + (after ? 1 : 0) : list.length; if (at < 0) at = list.length; list.splice(at, 0, id);
    const rest = T.settings.layout.filter(i => !l.includes(i) && i !== id), restD = T.settings.dock.filter(i => !d.includes(i) && i !== id && !l.includes(i)); // für andere Jobs merken
    T.settings.layout = [...l, ...rest]; T.settings.dock = [...d, ...restD];
  };
  const begin = (id, src, e) => {
    const s = T.$('#screen').getBoundingClientRect(), r = src.getBoundingClientRect(), g = T.el('', 'div', 'ghost'); g.innerHTML = src.firstElementChild.outerHTML; Object.assign(g.style, { left: r.left - s.left + 'px', top: r.top - s.top + 'px', width: r.width + 'px', height: r.height + 'px' }); if (src.classList.contains('d-item')) g.innerHTML = `<span style="font-size:4.7rem">${T.ui.appIcon(T.apps[id])}</span>`; T.$('#screen').append(g);
    drag = { id, g, x: e.clientX, y: e.clientY, last: '', edge: 0 }; draw();
  };
  const onMove = e => {
    if (!drag) return; drag.g.style.transform = `translate(${e.clientX - drag.x}px,${e.clientY - drag.y}px) scale(1.08)`;
    const s = T.$('#screen').getBoundingClientRect(), side = e.clientX > s.right - 40 ? 1 : e.clientX < s.left + 40 ? -1 : 0; if (side) { if (!drag.edge) drag.edge = Date.now(); else if (Date.now() - drag.edge > 550) { drag.edge = Date.now() + 500; goPage(page + side); } } else drag.edge = 0;
    const under = document.elementFromPoint(e.clientX, e.clientY), inDock = under?.closest('#dock'), t = under?.closest('.h-item,.d-item'); if (inDock && (isW(drag.id) || (items().dk.length >= 6 && !items().dk.includes(drag.id)))) return; if (!inDock && !under?.closest('#home')) return; if (t?.dataset.id === drag.id) { drag.last = ''; return; }
    const r = t?.getBoundingClientRect(), after = r ? e.clientX > r.left + r.width / 2 : true, key = (t?.dataset.id || 'end') + !!inDock + after; if (!t && !inDock && items().lay.includes(drag.id)) return; if (key === drag.last) return; drag.last = key; move(drag.id, t?.dataset.id, !!inDock, after); draw();
  };
  const down = e => {
    if (e.button || e.target.closest('.rm,.edit-bar,.dots')) return; const src = e.target.closest('.h-item,.d-item'); if (!src) return; const id = src.dataset.id, x = e.clientX, y = e.clientY; let hold = null, started = false;
    if (!edit) hold = setTimeout(() => { edit = true; started = true; begin(id, src, e); T.sound.click(); }, 480);
    const mv = ev => { const d = Math.hypot(ev.clientX - x, ev.clientY - y); if (!started && d > 8) { clearTimeout(hold); if (edit) { started = true; begin(id, src, e); } } if (started) { ev.preventDefault(); onMove(ev); } };
    const up = () => { clearTimeout(hold); removeEventListener('pointermove', mv); removeEventListener('pointerup', up); removeEventListener('pointercancel', up); if (drag) { drag.g.remove(); drag = null; T.set({}); suppress = Date.now(); } };
    addEventListener('pointermove', mv); addEventListener('pointerup', up); addEventListener('pointercancel', up);
  };
  let suppress = 0;
  const click = e => {
    const h = e.target.closest('[data-h]'); if (h) return h.dataset.h === 'done' ? setEdit(false) : addWidget(); const rm = e.target.closest('[data-rm]'); if (rm) return T.set({ layout: T.settings.layout.filter(i => i !== rm.dataset.rm) }); const p = e.target.closest('[data-page]'); if (p) return goPage(+p.dataset.page);
    if (edit) { if (Date.now() - suppress > 300 && !e.target.closest('.h-item,.d-item')) setEdit(false); return; } const a = e.target.closest('[data-app]'); if (a) T.shell.open(a.dataset.app);
  };
  for (const el of [home, dock]) { el.addEventListener('pointerdown', down); el.addEventListener('click', click); el.addEventListener('contextmenu', e => { e.preventDefault(); if (!edit) setEdit(true); }); el.addEventListener('keydown', e => { if (e.key === 'Enter' && e.target.matches('div[data-app]')) T.shell.open(e.target.dataset.app); }); el.addEventListener('dragstart', e => e.preventDefault()); }
  home.addEventListener('wheel', e => { if (Math.abs(e.deltaY) > 10 && !home._w) { home._w = setTimeout(() => { home._w = 0; }, 450); goPage(page + Math.sign(e.deltaY)); } }, { passive: true });
  T.home = { draw: () => { if (!drag) draw(); }, edit: setEdit, get editing() { return edit; }, tick() { const s = T.$('.sec', home); if (s) s.setAttribute('transform', `rotate(${T.now().getSeconds() * 6} 100 100)`); } };
  let mt = 0; for (const ev of ['settings', 'notifications', 'device', 'data']) T.on(ev, () => T.home.draw()); T.on('market', () => { if (Date.now() - mt > 5000 && !T.shell.wins.length && !T.lock.locked) { mt = Date.now(); T.home.draw(); } });
  addEventListener('resize', () => T.home.draw());
})();
