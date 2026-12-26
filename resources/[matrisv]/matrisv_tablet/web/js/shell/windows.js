/* App-Fenster: Vollbild, Split-Screen, App-Auswahl */
(() => {
  const box = T.$('#windows'), scr = T.$('#screen'); let ratio = .5;
  const S = T.shell = {
    wins: [],
    open(id, param, side) {
      const def = T.apps[id]; if (!def) return; if (T.lock.locked) { return T.lock.tryOpen(); }
      if (!T.available().includes(def)) return T.toast(T.installed(def) ? `${def.name} ist für deinen Job nicht freigeschaltet.` : `${def.name} ist nicht installiert.`, 'bad');
      T.panels.close(); if (T.home.editing) T.home.edit(false);
      let w = this.wins.find(x => x.id === id);
      if (!w) { w = this.make(id); if (side != null && this.wins.length) { const old = this.wins[side]; if (this.wins.length === 2 && old) { this.kill(old); this.wins[side] = w; } else this.wins.splice(side ? 1 : 0, 0, w); } else { this.wins.forEach(x => this.kill(x)); this.wins = [w]; } }
      this.layout(); if (param && w.view) def.param?.(w.view, param);
    },
    make(id) {
      const el = T.el('', 'section', 'win'); el.dataset.size = this.wins.length ? 'compact' : 'regular'; const w = { id, el };
      el.innerHTML = html`<button class="win-dots" aria-label="Fenster anordnen">${T.icon('ui:dots-three')}</button>`; el.firstChild.onclick = () => this.menu(w); box.append(el);
      if (id === '$pick') { el.setAttribute('aria-label', 'App auswählen'); const p = T.el(html`<h2>Zweite App wählen</h2><div class="picker-grid">${T.available().filter(a => !this.wins.some(x => x.id === a.id)).map(a => html`<button data-app="${a.id}">${T.ui.appIcon(a)}<span>${a.name}</span></button>`)}</div>`, 'div', 'picker'); el.append(p); p.onclick = e => { const b = e.target.closest('[data-app]'); if (b) this.open(b.dataset.app, null, this.wins.indexOf(w)); }; }
      else { el.setAttribute('aria-label', T.apps[id].name); w.view = new T.View(T.apps[id], el); if (T.inGame && T.config.demo && !w.view.def.local && !(w.view.def.needs || [id]).every(k => T.live.has(k))) el.append(T.el('Beispieldaten', 'div', 'demo-chip')); }
      return w;
    },
    kill(w) { w.view?.destroy(); w.el.classList.add('leaving'); w.el.style.position = 'absolute'; w.el.style.pointerEvents = 'none'; w.el.remove(); },
    close(w) { this.kill(w); this.wins = this.wins.filter(x => x !== w); this.layout(); },
    home() { this.wins.forEach(w => this.kill(w)); this.wins = []; this.layout(); },
    layout() {
      const two = this.wins.length === 2; box.classList.toggle('split', two); scr.classList.toggle('in-app', this.wins.length > 0); T.$('#statusbar').classList.toggle('on-app', this.wins.length > 0);
      T.$('.divider', box)?.remove(); this.wins.forEach((w, i) => { w.el.style.order = i * 2; w.el.style.flexGrow = two ? (i ? 1 - ratio : ratio) : 1; });
      if (two) { const d = T.el('<i></i>', 'div', 'divider'); d.style.order = 1; d.setAttribute('aria-label', 'Breite anpassen'); d.onpointerdown = e => { d.setPointerCapture(e.pointerId); d.onpointermove = ev => { const r = box.getBoundingClientRect(); this.wins.forEach((w, i) => { const f = T.clamp((ev.clientX - r.left) / r.width, .25, .75); w.el.style.flexGrow = i ? 1 - f : f; ratio = f; }); }; d.onpointerup = () => { d.onpointermove = null; ratio = [.36, .5, .64].reduce((a, b) => Math.abs(b - ratio) < Math.abs(a - ratio) ? b : a); this.layout(); }; }; box.append(d); }
      if (!this.wins.length) T.home?.draw();
    },
    menu(w) {
      if (T.$('.win-menu', w.el)) return T.$('.win-menu', w.el).remove(); const two = this.wins.length === 2, m = T.el(html`${[['full', 'ui:corners-out', 'Vollbild', two], ['left', 'ui:square-split-horizontal', two ? 'Seiten tauschen' : 'Split links', true], ['right', 'ui:square-split-horizontal', 'Split rechts', !two], ['close', 'ui:x', 'Schließen', true]].filter(x => x[3]).map(x => html`<button data-m="${x[0]}">${T.icon(x[1])}${x[2]}</button>`)}`, 'div', 'win-menu glass');
      w.el.append(m); const off = e => { if (!m.contains(e.target) && !e.target.closest('.win-dots')) { m.remove(); removeEventListener('pointerdown', off, true); } }; addEventListener('pointerdown', off, true);
      m.onclick = e => { const k = e.target.closest('[data-m]')?.dataset.m; if (!k) return; m.remove(); if (k === 'close') return this.close(w); if (k === 'full') { this.wins.filter(x => x !== w).forEach(x => this.kill(x)); this.wins = [w]; } else if (two) this.wins.reverse(); else { const p = this.make('$pick'); this.wins = k === 'left' ? [w, p] : [p, w]; } this.layout(); };
    },
    // Von innen nach außen schließen. true = es gab etwas zu schließen
    back() { if (T.panels.current) { T.panels.close(); return true; } const s = this.wins.find(w => w.view?.sheetEl); if (s) { s.view.closeSheet(); return true; } if (T.home.editing) { T.home.edit(false); return true; } return false; },
  };
  const bar = T.$('#home-bar'); bar.onclick = () => S.home(); let y = null; bar.addEventListener('pointerdown', e => { y = e.clientY; }); addEventListener('pointerup', e => { if (y != null && y - e.clientY > 30) S.home(); y = null; });
  T.$('#side-button').onclick = () => { if (T.device.off) return; T.lock.locked ? T.power(false) : T.lock.show(true); };
})();
