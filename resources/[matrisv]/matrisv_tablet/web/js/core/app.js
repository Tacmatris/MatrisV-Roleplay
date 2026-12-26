/* App-Rahmen.
   T.app({ id, name, icon, tint, state(), view(c), actions: { name(c, data, el) } })
   view() gibt html`...` zurück; nach jeder Aktion zeichnet c.render() neu.
   Attribute: data-act (Klick), data-input, data-change, data-submit, data-set + data-val (Zustand setzen). */
(() => {
  T.apps = {};
  T.app = def => { T.apps[def.id] = def; };
  T.mounts = {};                                     // Komponenten: chart, map, feed
  const queue = [];
  T.mount = (kind, key, opts, cls = '') => { queue.push(opts); return T.raw(`<div class="${cls}" data-mount="${kind}" data-key="${T.esc(key)}" data-q="${queue.length - 1}"></div>`); };

  // Während eines Klicks nicht neu zeichnen, sonst verschwindet der Knopf unter dem Zeiger. Danach nachholen.
  let pointerDown = false; const waiting = new Set();
  addEventListener('pointerdown', () => { pointerDown = true; }, true);
  for (const e of ['pointerup', 'pointercancel']) addEventListener(e, () => setTimeout(() => { pointerDown = false; const l = [...waiting]; waiting.clear(); l.forEach(v => v.live()); }, 30), true);

  // Verfügbarkeit nach Job, Rang und Installation
  T.allowed = def => {
    const job = T.data.profile?.job || {};
    if (def.jobs && !def.jobs.includes(job.kind || job.name)) return false;
    if (def.boss && !job.boss) return false;
    // Was der Server diesem Spieler nicht liefert, taucht gar nicht erst auf
    return def.local || (def.needs || [def.id]).every(T.has);
  };
  T.installed = def => !T.settings.removed.includes(def.id) && (!def.secret || T.settings.extra.includes(def.id));
  T.available = () => Object.values(T.apps).filter(d => T.allowed(d) && T.installed(d));

  // Zeichnet HTML in ein Element und erhält Scrollposition, Fokus, Eingaben und Komponenten
  T.paint = (root, markup, comps) => {
    const scroll = {}, dirty = {}, act = document.activeElement, focus = root.contains(act) && act.name ? { name: act.name, a: act.selectionStart, b: act.selectionEnd } : null;
    T.$$('[data-scroll]', root).forEach(e => { scroll[e.dataset.scroll] = [e.scrollTop, e.scrollLeft]; });
    T.$$('input[name],textarea[name],select[name]', root).forEach(e => { if (e._dirty) dirty[e.name] = e.value; });
    root.innerHTML = markup;
    const seen = new Set();
    T.$$('[data-mount]', root).forEach(el => {
      const key = el.dataset.mount + ':' + el.dataset.key, opts = queue[el.dataset.q], old = comps.get(key);
      seen.add(key);
      if (old) { old.el.className = el.className; el.replaceWith(old.el); old.inst.update(opts); }
      else comps.set(key, { el, inst: T.mounts[el.dataset.mount](el, opts) });
    });
    for (const [k, c] of comps) if (!seen.has(k)) { c.inst.destroy?.(); comps.delete(k); }
    queue.length = 0;
    T.$$('[data-scroll]', root).forEach(e => { const p = scroll[e.dataset.scroll]; if (p) { e.scrollTop = p[0]; e.scrollLeft = p[1]; } });
    T.$$('input[name],textarea[name],select[name]', root).forEach(e => {
      if (e.name in dirty) { e.value = dirty[e.name]; e._dirty = true; }
      if (focus && e.name === focus.name) { e.focus(); try { e.setSelectionRange(focus.a, focus.b); } catch { /* z. B. number */ } }
    });
  };

  T.View = class {
    constructor(def, el) {
      this.def = def; this.el = el; this.comps = new Map(); this.sheetComps = new Map(); this.offs = []; this.timers = [];
      this.s = def._state = def._state || (def.state ? def.state() : {});
      this.root = T.el('', 'div', 'app'); el.append(this.root);
      this.sheetEl = null;
      this.bind(el);
      (def.live || []).forEach(ev => this.offs.push(T.on(ev, () => this.live())));
      this.offs.push(T.on('data', () => this.live()));
      this.ro = new ResizeObserver(() => { const rem = parseFloat(getComputedStyle(document.documentElement).fontSize), s = el.clientWidth / rem < 58 ? 'compact' : 'regular'; if (el.dataset.size !== s) el.dataset.size = s; });
      this.ro.observe(el);
      def.open?.(this);
      this.render();
    }
    render() {
      if (this.dead) return;
      const view = T.allowed(this.def) ? this.def.view(this) : T.ui.page({ title: this.def.name, body: T.ui.empty('lock', 'Nicht verfügbar', 'Diese App ist für dich gerade nicht freigeschaltet.') });
      T.paint(this.root, view, this.comps);
      if (this.sheetFn) this.paintSheet();
      if (T.allowed(this.def)) this.def.after?.(this);
    }
    live() { if (this.dead) return; if (pointerDown) waiting.add(this); else if (!this.def.hold?.(this)) this.render(); }
    set(patch) { Object.assign(this.s, patch); this.render(); }
    // Dialog: title + Funktion, die den Inhalt liefert
    sheet(title, fn, opts = {}) { this.sheetTitle = title; this.sheetFn = fn; this.sheetOpts = opts; if (this.sheetEl) this.sheetEl.remove(); this.sheetEl = T.el('', 'div', 'sheet-bg'); this.el.append(this.sheetEl); this.paintSheet(); this.sheetEl.addEventListener('pointerdown', e => { if (e.target === this.sheetEl) this.closeSheet(); }); }
    paintSheet() { T.paint(this.sheetEl, html`<div class="sheet ${this.sheetOpts.wide ? 'wide' : ''}" role="dialog" aria-label="${this.sheetTitle}"><header><h2>${this.sheetTitle}</h2><button class="btn icon" data-act="$close" aria-label="Schließen">${T.icon('ui:x')}</button></header><div class="sbody" data-scroll="sheet">${this.sheetFn()}</div></div>`, this.sheetComps); }
    closeSheet() { if (!this.sheetEl) return; this.sheetFn = null; for (const c of this.sheetComps.values()) c.inst.destroy?.(); this.sheetComps.clear(); this.sheetEl.remove(); this.sheetEl = null; }
    every(ms, fn) { this.timers.push(setInterval(fn, ms)); }
    call(name, data, el, ev) {
      if (name === '$close') return this.closeSheet();
      if (name === '$toast') return T.toast(data.msg);
      if (name === '$open') return T.shell.open(data.app);
      const fn = this.def.actions?.[name]; if (fn) return fn(this, data, el, ev); console.warn('Aktion fehlt:', this.def.id, name);
    }
    bind(el) {
      el.addEventListener('click', e => {
        const t = e.target.closest('[data-act],[data-set]'); if (!t || !el.contains(t) || t.disabled) return;
        if (t.dataset.set) { this.s[t.dataset.set] = t.dataset.val; if (!t.dataset.act) return this.render(); }
        this.call(t.dataset.act, { ...t.dataset }, t, e);
      });
      el.addEventListener('input', e => { e.target._dirty = true; if (e.target.type === 'range') e.target.style.setProperty('--v', (e.target.value - e.target.min) / (e.target.max - e.target.min) * 100 + '%'); const n = e.target.dataset.input; if (n) this.call(n, { ...e.target.dataset, value: e.target.value }, e.target, e); });
      el.addEventListener('change', e => { const n = e.target.dataset.change; if (n) this.call(n, { ...e.target.dataset, value: e.target.value }, e.target, e); });
      el.addEventListener('submit', e => { e.preventDefault(); const n = e.target.dataset.submit; if (n) this.call(n, { ...e.target.dataset, ...Object.fromEntries(new FormData(e.target)) }, e.target, e); });
    }
    destroy() { this.dead = true; this.closeSheet(); this.offs.forEach(f => f()); this.timers.forEach(clearInterval); this.ro.disconnect(); for (const c of this.comps.values()) c.inst.destroy?.(); this.def.close?.(this); }
  };
})();
