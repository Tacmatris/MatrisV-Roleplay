/* Kontrollzentrum (oben rechts) und Mitteilungszentrale (oben links) */
(() => {
  const el = T.$('#panels'), I = T.icon;
  const ntf = (n, hidden) => { const app = T.apps[n.app]; return html`<button class="ntf glass" data-ntf="${n.id}">${app ? T.ui.appIcon(app) : html`<i class="app-ic" style="--tint:${n.color || '#59636e'}">${I(n.icon || 'bell')}</i>`}<div><strong>${hidden ? (app?.name || 'Mitteilung') : n.title}</strong><p>${hidden ? 'Zum Anzeigen entsperren' : n.text}</p></div><time>${T.when(n.date)}</time></button>`; };
  T.ntfHtml = ntf;
  const cc = () => {
    const s = T.settings, d = T.device, t = (key, icon, label, on, cls = '') => html`<button class="tile ${cls} ${on ? 'on' : ''}" data-t="${key}" aria-pressed="${on ? 'true' : 'false'}" aria-label="${label}" title="${label}">${I(icon)}</button>`, tm = T.timer.end;
    return html`<div class="panel cc">
      <div class="tile wide"><button data-t="find" class="on"><span class="dot">${I('ui:broadcast')}</span><span>Ortung<small>Tablet ist auffindbar</small></span></button><button data-t="settings"><span class="dot">${I('gear')}</span><span>Einstellungen<small>${T.device.serial}</small></span></button></div>
      <div class="tile wide"><button data-t="saver" class="${T.saverActive() ? 'on' : ''}"><span class="dot">${I(d.charging ? 'battery-charging' : 'battery-low')}</span><span>Akku ${d.battery} %<small>${d.charging ? 'Lädt' : T.saverActive() ? 'Stromsparmodus an' : 'Stromsparmodus aus'}</small></span></button><button data-t="theme" class="${T.isDark() ? 'on' : ''}"><span class="dot">${I(T.isDark() ? 'moon' : 'sun')}</span><span>${T.isDark() ? 'Dunkel' : 'Hell'}<small>${s.theme === 'auto' ? 'Nach Uhrzeit' : 'Fest eingestellt'}</small></span></button></div>
      ${t('dnd', 'moon', 'Nicht stören', s.dnd, 't-dnd')}${t('mute', s.muted ? 'speaker-slash' : 'bell', 'Stumm', s.muted, 't-mute')}
      <div class="tile vert" data-v="brightness" role="slider" tabindex="0" aria-label="Helligkeit" aria-valuenow="${s.brightness}" aria-valuemin="0" aria-valuemax="100" style="--v:${s.brightness}%"><i></i>${I('sun')}</div>
      <div class="tile vert" data-v="volume" role="slider" tabindex="0" aria-label="Lautstärke" aria-valuenow="${s.volume}" aria-valuemin="0" aria-valuemax="100" style="--v:${s.volume}%"><i></i>${I('speaker-high')}</div>
      ${t('torch', 'flashlight', 'Taschenlampe', d.torch, 't-torch')}${t('lock', 'lock', 'Sperren', false)}
      <div class="tile row-tile"><span>${I('timer')}${tm ? 'Timer läuft' : 'Timer'}</span>${tm ? html`<button data-t="tstop">Stoppen</button>` : [1, 5, 15].map(m => html`<button data-t="t${m}">${m} Min.</button>`)}</div></div>`;
  };
  const notif = () => { const l = T.data.notifications; return html`<div class="panel notif"><header><h2>Mitteilungen</h2>${l.length > 0 && html`<button data-t="clear">Alle löschen</button>`}</header>${l.length ? l.map(n => ntf(n)) : html`<p style="padding:0 .4rem">Keine neuen Mitteilungen.</p>`}</div>`; };
  const act = {
    find: () => T.shell.open('profile', { tab: T.data.devices.length ? 'find' : 'id' }), settings: () => T.shell.open('settings'), saver: () => T.set({ saverManual: !T.settings.saverManual }), theme: () => T.set({ theme: T.isDark() ? 'light' : 'dark' }),
    dnd: () => { T.set({ dnd: !T.settings.dnd }); }, mute: () => T.set({ muted: !T.settings.muted }), torch: () => { T.device.torch = !T.device.torch; T.client('torch', { on: T.device.torch }); T.emit('device'); }, lock: () => { P.close(); T.lock.show(); },
    t1: () => T.timer.start(1), t5: () => T.timer.start(5), t15: () => T.timer.start(15), tstop: () => T.timer.stop(), clear: () => { T.data.notifications.length = 0; T.emit('notifications'); },
  };
  const P = T.panels = {
    current: null,
    draw() { if (!this.current) return; const st = T.$('.panel', el)?.scrollTop || 0; el.innerHTML = html`<div class="shade"></div>${this.current === 'cc' ? cc() : notif()}`; T.$('.panel', el).scrollTop = st; },
    show(which, p = 1) { if (which === 'notif' && T.lock.locked) return; if (this.current !== which) { this.current = which; el.style.setProperty('--p', 0); this.draw(); el.offsetHeight; } el.classList.add('open'); el.classList.toggle('dragging', p < 1); el.style.setProperty('--p', p); },
    close() { this.current = null; el.classList.remove('open', 'dragging'); el.style.setProperty('--p', 0); },
  };
  el.addEventListener('click', e => {
    if (e.target.closest('.shade')) return P.close();
    const t = e.target.closest('[data-t]'); if (t) { const k = t.dataset.t; act[k]?.(); T.sound.click(); if (['find', 'settings'].includes(k)) P.close(); else P.draw(); return; }
    const n = e.target.closest('[data-ntf]'); if (n) { const x = T.data.notifications.find(i => i.id === n.dataset.ntf); P.close(); T.openNotification(x); }
  });
  T.openNotification = x => { if (!x) return; T.data.notifications = T.data.notifications.filter(i => i !== x); T.emit('notifications'); if (x.app) T.shell.open(x.app, x.param); };
  const setV = (t, v) => { v = T.clamp(Math.round(v), t.dataset.v === 'brightness' ? 10 : 0, 100); t.style.setProperty('--v', v + '%'); T.set({ [t.dataset.v]: v }); };
  el.addEventListener('pointerdown', e => { const t = e.target.closest('[data-v]'); if (!t) return; const go = ev => { const r = t.getBoundingClientRect(); setV(t, (r.bottom - ev.clientY) / r.height * 100); }; go(e); const up = () => { removeEventListener('pointermove', go); removeEventListener('pointerup', up); }; addEventListener('pointermove', go); addEventListener('pointerup', up); });
  el.addEventListener('keydown', e => { const t = e.target.closest('[data-v]'); if (t && /Arrow(Up|Down)/.test(e.key)) setV(t, T.settings[t.dataset.v] + (e.key === 'ArrowUp' ? 5 : -5)); });
  T.on('notifications', () => P.current === 'notif' && P.draw()); T.on('device', () => P.current === 'cc' && P.draw());
})();
