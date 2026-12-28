/* Dynamic Island: Ruhezustand, laufende Aktivität (kompakt) und Meldung (offen) */
(() => {
  const el = T.$('#island'), queue = [], acts = new Map(); let cur = null, hide;
  el.innerHTML = '<div class="isl"></div>'; const isl = el.firstChild;
  const draw = () => {
    if (cur) {
      isl.className = 'isl open' + (cur.actions ? ' has-actions' : '');
      isl.innerHTML = html`<div><button class="isl-body" data-go><span class="ic-badge" style="--c:${cur.color || '#3a4149'}">${T.icon(cur.icon || T.apps[cur.app]?.icon || 'bell')}</span><div><strong>${cur.title}</strong><p>${cur.text}</p></div></button>${cur.actions && html`<div class="isl-actions">${cur.actions.map((a, i) => html`<button data-i="${i}" class="${a.pri ? 'pri' : ''}" style="--c:${cur.color}">${a.label}</button>`)}</div>`}</div>`;
      return;
    }
    const a = [...acts.values()].pop();
    isl.className = 'isl' + (a ? ' compact' : '');
    isl.innerHTML = a ? html`<div><button class="isl-compact" data-act><span style="color:${a.color}">${T.icon(a.icon)}<span style="color:#fff">${a.left}</span></span><span class="r" style="color:${a.color}">${a.right()}</span></button></div>` : '';
  };
  const next = () => { clearTimeout(hide); cur = queue.shift() || null; draw(); if (cur) hide = setTimeout(next, cur.actions ? 9000 : 5200); };
  isl.addEventListener('click', e => {
    const b = e.target.closest('[data-i]');
    if (b && cur) { const a = cur.actions[b.dataset.i]; next(); if (a.waypoint) T.waypoint(...a.waypoint); if (a.app) T.shell.open(a.app, a.param); a.run?.(); return; }
    if (e.target.closest('[data-go]') && cur) { const c = cur; next(); if (c.app) T.shell.open(c.app, c.param); return; }
    if (e.target.closest('[data-act]')) { const a = [...acts.values()].pop(); if (a?.app) T.shell.open(a.app, a.param); else T.panels.show('cc'); }
  });
  T.island = {
    alert(n) { if (queue.length > 3) queue.shift(); queue.push(n); if (!cur) next(); else if (n.critical && !cur.critical) { queue.splice(queue.indexOf(n), 1); queue.unshift(n); next(); } },
    activity(id, a) { a ? acts.set(id, a) : acts.delete(id); if (!cur) draw(); },
    tick() { if (!cur && acts.size) { const a = [...acts.values()].pop(), r = T.$('.r', isl); if (r) r.textContent = a.right(); } },
    clear() { queue.length = 0; next(); },
  };
})();
