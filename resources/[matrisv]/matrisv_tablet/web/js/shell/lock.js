/* Sperrbildschirm: Uhr, Mitteilungen, Face ID, PIN */
(() => {
  const el = T.$('#lock'), I = T.icon;
  const FACE = html`<svg class="faceid" viewBox="0 0 80 80" aria-hidden="true"><g class="face"><path d="M8 24V16a8 8 0 0 1 8-8h8M56 8h8a8 8 0 0 1 8 8v8M72 56v8a8 8 0 0 1-8 8h-8M24 72h-8a8 8 0 0 1-8-8v-8"/><path d="M28 30v6M52 30v6M41 30v13h-4M28 53c7 6 17 6 24 0"/></g><path class="ring" d="M40 6a34 34 0 1 1 0 68a34 34 0 1 1 0-68"/></svg>`;
  let mode = 'clock', pin = '', msg = '', wait = 0, tm;
  const L = T.lock = {
    locked: true, face: false,
    show(quiet) { this.locked = true; this.face = false; mode = 'clock'; pin = ''; msg = ''; T.panels.close(); el.classList.remove('gone'); T.$('#screen').classList.add('locked'); this.draw(); if (!quiet) this.scan(); },
    // Face ID erkennt nur den Besitzer. Ein beschlagnahmtes Tablet braucht die PIN.
    scan() {
      clearTimeout(tm); if (T.device.lost || !T.settings.faceId || !T.device.hasPin) return; el.classList.add('scanning');
      tm = setTimeout(async () => { el.classList.remove('scanning'); if (!this.locked) return; const r = T.device.owner ? await T.api('device:unlock', { face: true }) : { ok: false }; if (r.ok) { this.face = true; if (r.data) T.mergeData(r.data); if (mode === 'pin') { T.$('.faceid', el)?.classList.add('ok'); setTimeout(() => this.open(), 450); return; } this.draw(); if (T.settings.autoOpen) tm = setTimeout(() => this.open(), 900); } else { msg = 'Gesicht nicht erkannt'; this.draw(); } }, 850);
    },
    async tryOpen() { if (T.device.lost) { T.sound.error(); return; } if (this.face) return this.open(); if (!T.device.hasPin) { const r = await T.api('device:unlock', {}); if (r.ok) this.open(r); return; } mode = 'pin'; pin = ''; this.draw(); },
    open(r) { if (r?.data) T.mergeData(r.data); this.locked = false; clearTimeout(tm); el.classList.add('gone'); el.classList.remove('scanning'); T.$('#screen').classList.remove('locked'); T.sound.click(); T.home.draw(); T.emit('data'); },
    async key(k) {
      if (mode !== 'pin' || Date.now() < wait) return; if (k === 'del') pin = pin.slice(0, -1); else if (pin.length < 4) pin += k; T.sound.click(); this.dots(); if (pin.length < 4) return;
      const r = await T.verifyPin(pin); pin = '';
      if (r.ok) { this.dots(4); return this.open(r); }
      T.sound.error(); msg = r.message || 'Falsche PIN'; if (r.wait) { wait = Date.now() + r.wait * 1000; msg = `Zu viele Versuche. Warte ${r.wait} Sekunden.`; setTimeout(() => { msg = ''; this.draw(); }, r.wait * 1000); }
      this.draw(); T.$('.pin-dots', el)?.classList.add('shake');
    },
    dots(n = pin.length) { T.$$('.pin-dots i', el).forEach((d, i) => d.classList.toggle('on', i < n)); },
    draw() {
      if (!this.locked) return; const n = T.now(), hide = !T.settings.lockPreview || (T.device.hasPin && !this.face);
      el.classList.toggle('ask-pin', mode === 'pin');
      const foot = html`<div class="lk-foot"><button class="round ${T.device.torch ? 'on' : ''}" data-k="torch" aria-label="Taschenlampe">${I('flashlight')}</button>${mode === 'pin' ? html`<button class="lk-open" data-k="back">Zurück</button>` : html`<button class="lk-open" data-k="open"><span>${T.device.lost ? 'Vom Besitzer gesperrt' : this.face ? 'Entsperrt. Klicke oder wische nach oben' : 'Zum Öffnen klicken oder nach oben wischen'}</span><i></i></button>`}<button class="round" data-k="off" aria-label="Ausschalten">${I('ui:power')}</button></div>`;
      el.innerHTML = mode === 'pin'
        ? html`<div class="lk-pin">${FACE}<h2>PIN eingeben</h2><p>${msg || (T.device.owner ? 'Oder schau auf das Tablet' : 'Dieses Tablet gehört jemand anderem')}</p><div class="pin-dots"><i></i><i></i><i></i><i></i></div><div class="keypad">${[1, 2, 3, 4, 5, 6, 7, 8, 9].map(k => html`<button data-p="${k}">${k}</button>`)}<button class="txt" data-k="scan">Face ID</button><button data-p="0">0</button><button class="txt" data-p="del">Löschen</button></div></div>${foot}`
        : html`<div class="lk-state">${I(this.face || !T.device.hasPin ? 'lock-open' : 'lock')}</div><div class="lk-date">${T.longDate(n)}</div><div class="lk-time">${T.time(n).replace(/\s?[AP]M/, '')}</div>${T.device.lost && html`<div class="lk-lost glass">${I('lock-key')}<b>${T.device.lost === 'wiped' ? 'Dieses Tablet wurde gelöscht' : 'Dieses Tablet wurde gesperrt'}</b><p>Es gehört jemand anderem und lässt sich nur vom Besitzer öffnen.</p></div>`}<div class="lk-list">${!T.device.lost && T.data.notifications.slice(0, 4).map(x => T.ntfHtml(x, hide))}</div>${foot}`;
      if (Date.now() < wait) T.$$('.keypad button', el).forEach(b => { b.disabled = true; });
    },
    tick() { if (this.locked && mode === 'clock') { const t = T.$('.lk-time', el); if (t) { const v = T.time(T.now()).replace(/\s?[AP]M/, ''); if (t.textContent !== v) t.textContent = v; } } },
  };
  let bad = 0;
  T.verifyPin = async p => {
    if (T.inGame) return T.api('device:unlock', { pin: p });
    if (p === T.device.demoPin) { bad = 0; return { ok: true }; }
    bad++; return bad >= 5 ? (bad = 0, { ok: false, wait: 30 }) : { ok: false, message: `Falsche PIN. Noch ${5 - bad} Versuche.` };
  };
  el.addEventListener('click', e => {
    const p = e.target.closest('[data-p]'); if (p) return L.key(p.dataset.p); const k = e.target.closest('[data-k]')?.dataset.k;
    if (k === 'open') L.tryOpen(); else if (k === 'back') { mode = 'clock'; msg = ''; L.draw(); } else if (k === 'scan') { msg = ''; L.scan(); } else if (k === 'off') T.power(false); else if (k === 'torch') { T.device.torch = !T.device.torch; T.client('torch', { on: T.device.torch }); T.emit('device'); L.draw(); }
    else { const n = e.target.closest('[data-ntf]'); if (n && !(T.device.hasPin && !L.face)) { L.open(); T.openNotification(T.data.notifications.find(i => i.id === n.dataset.ntf)); } else if (n || (mode === 'clock' && !k)) L.tryOpen(); }
  });
  let y0 = null; el.addEventListener('pointerdown', e => { y0 = e.clientY; }); addEventListener('pointerup', e => { if (y0 != null && y0 - e.clientY > 60 && L.locked && mode === 'clock') L.tryOpen(); y0 = null; });
  addEventListener('keydown', e => { if (!L.locked || !T.device.open || T.device.off) return; if (/^\d$/.test(e.key)) { if (mode === 'clock' && T.device.hasPin && !L.face) L.tryOpen(); L.key(e.key); } else if (e.key === 'Backspace') L.key('del'); else if (e.key === 'Enter' && mode === 'clock' && document.activeElement === document.body) L.tryOpen(); });
  T.on('notifications', () => mode === 'clock' && L.draw());
})();
