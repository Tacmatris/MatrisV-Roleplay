/* Gerätezustand: Akku, Stromsparen, Theme, Helligkeit, Walk-Mode, Mitteilungen, Timer */
(() => {
  const root = document.documentElement;
  T.device = { battery: 78, charging: false, owner: true, hasPin: false, lost: null, serial: T.inGame ? '' : 'MV-7F3A-21', signal: 4, open: false, off: false, demoPin: null };
  T.now = () => { const d = new Date(), c = T.data.world.clock; if (c) d.setHours(c[0], c[1]); return d; };

  T.saverActive = () => { const s = T.settings, d = T.device; return s.saverManual || (s.saverAuto && d.battery < s.saverAt && !d.charging); };
  T.isDark = () => { const s = T.settings; if (s.theme !== 'auto') return s.theme === 'dark'; const h = T.now().getHours(); return h >= 19 || h < 7; };
  T.wallpaperUrl = (id, dark) => id === 'custom' ? T.safeUrl(T.settings.wallpaperUrl) : `assets/wallpapers/${id}-${dark ? 'night' : 'day'}.svg`;

  T.applyDevice = () => {
    const s = T.settings, dark = T.isDark(), saver = T.saverActive(), a = T.accents[s.accent] || T.accents.pazifik;
    root.dataset.theme = dark ? 'dark' : 'light';
    root.dataset.fx = saver || s.reduceFx ? 'low' : 'full';
    root.style.setProperty('--accent', dark ? a[2] : a[1]); root.style.setProperty('--on-accent', dark ? '#0c1115' : '#fff'); root.style.setProperty('--accent-fill', a[3]);
    root.style.setProperty('--scale', s.size / 100);
    const wp = `url("${T.wallpaperUrl(s.wallpaper, dark)}")`;
    for (const id of ['#wallpaper', '#lock']) T.$(id).style.backgroundImage = wp;
    T.$('#dim').style.opacity = T.clamp((100 - s.brightness) / 100 * .7 + (saver ? .18 : 0), 0, .8);
  };

  let wasLow = false;
  T.setBattery = (pct, charging = T.device.charging) => {
    const d = T.device; d.battery = T.clamp(Math.round(pct), 0, 100); d.charging = charging;
    const low = T.settings.saverAuto && d.battery < T.settings.saverAt && !charging;
    if (low && !wasLow) T.notify({ app: 'settings', icon: 'battery-low', color: '#c62832', title: `Akku bei ${d.battery} %`, text: 'Stromsparmodus ist an. Laden im Fahrzeug oder an einer Ladestation.', silent: true });
    if (!low && wasLow && charging) T.notify({ app: 'settings', icon: 'battery-charging', color: '#13803f', title: 'Tablet lädt', text: 'Alle Effekte sind wieder an.', silent: true });
    wasLow = low; if (d.battery === 0 && !charging) T.power(false);
    T.applyDevice(); T.emit('device');
  };
  T.power = on => {
    T.device.off = !on; const o = T.$('#off'); o.hidden = on; T.client('power', { on });
    if (!on) { T.shell.home(); T.lock.show(true); o.innerHTML = html`<button>${T.icon('ui:power')}<span>${T.device.battery === 0 && !T.device.charging ? 'Akku leer' : 'Einschalten'}</span></button>`; o.firstChild.onclick = () => { if (T.device.battery === 0 && !T.device.charging) return; T.power(true); }; }
  };
  T.walk = on => { if (!T.device.open) return; T.device.walk = on; T.$('#tablet').classList.toggle('walk', on); if (on) document.activeElement?.blur(); T.emit('device'); };

  /* Mitteilung: Dynamic Island + Mitteilungszentrale + Sperrbildschirm.
     { app, title, text, icon, color, actions:[{label, app|waypoint|run, pri}], critical, silent } */
  T.notify = n => {
    if (T.apps[n.app]?.mute?.(n)) return;
    n = { id: T.uid(), date: Date.now(), ...n };
    T.data.notifications.unshift(n); if (T.data.notifications.length > 40) T.data.notifications.pop();
    T.emit('notifications');
    if (T.settings.dnd && !n.critical) return;
    if (!n.silent) n.critical ? T.sound.alarm() : T.sound.ring();
    T.island.alert(n);
  };
  T.badges = () => { const D = T.data; return { mail: D.mails.filter(m => m.box === 'in' && !m.read).length, billing: D.bills.filter(b => !b.paid).length + D.offers.length, traffic: D.traffic.fines.filter(f => !f.paid && !f.dropped).length, chat: D.chat.reduce((s, r) => s + (r.unread || 0), 0), rescue: 0 }; };

  T.timer = {
    end: 0,
    start(mins, label = 'Timer') { this.end = Date.now() + mins * 6e4; this.total = mins * 6e4; this.label = label; T.island.activity('timer', { icon: 'timer', color: '#ffb547', left: label, right: () => { const s = Math.max(0, Math.ceil((this.end - Date.now()) / 1000)); return `${Math.floor(s / 60)}:${T.pad(s % 60)}`; }, app: 'clock', param: { tab: 'timer' } }); T.emit('device'); },
    stop() { this.end = 0; T.island.activity('timer', null); T.emit('device'); },
    tick() { if (this.end && Date.now() >= this.end) { const l = this.label; this.stop(); T.notify({ app: 'clock', icon: 'timer', color: '#b86e00', title: `${l} abgelaufen`, text: 'Die Zeit ist um.', critical: true }); } },
  };
  // Kalender-Erinnerungen
  const told = new Set();
  T.remind = () => T.data.calendar.forEach(k => { const at = k.date - (k.remind || 0) * 6e4; if (k.remind && !told.has(k.id + k.date) && Date.now() >= at && Date.now() < k.date) { told.add(k.id + k.date); T.notify({ app: 'calendar', icon: 'calendar-check', color: k.color, title: k.title, text: `${T.time(k.date)} Uhr${k.place ? ', ' + k.place : ''}` }); } });
  T.on('settings', () => { T.applyDevice(); });
})();
