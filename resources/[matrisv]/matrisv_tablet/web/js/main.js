/* Start, Nachrichten aus Lua, Tasten, Sekundentakt */
(() => {
  // Serverdaten ersetzen den gleichnamigen Beispielbereich
  T.mergeData = data => { for (const [k, v] of Object.entries(data)) { T.data[k] = v; T.live.add(k); } T.emit('data'); T.emit('notifications'); };

  T.openTablet = p => {
    const d = T.device; Object.assign(d, { open: true, off: false }, p?.device); if (p?.config) Object.assign(T.config, p.config);
    if (p?.settings || T.inGame) T.loadSettings(p?.settings);
    if (T.inGame && !T.config.demo && !T.live.has('notifications')) T.data.notifications = [];
    if (p?.data) T.mergeData(p.data);
    T.$('#off').hidden = true; const t = T.$('#tablet'); t.classList.remove('closing', 'walk'); t.hidden = false; d.walk = false;
    T.applyDevice(); T.drawStatus(); T.home.draw(); T.lock.show(); T.emit('device');
  };
  T.closeTablet = fromLua => {
    if (!T.device.open) return; T.device.open = false; T.panels.close(); T.shell.home(); T.island.clear(); if (T.device.torch) { T.device.torch = false; T.client('torch', { on: false }); }
    const t = T.$('#tablet'); t.classList.add('closing'); setTimeout(() => { if (!T.device.open) t.hidden = true; }, 280); if (!fromLua) T.client('close', { battery: T.device.battery }); T.emit('device');
  };

  const lua = {
    open: m => T.openTablet(m), close: () => T.closeTablet(true), walk: m => T.walk(m.on), notify: m => T.notify(m.data), data: m => T.mergeData(m.data), battery: m => T.setBattery(m.pct, m.charging), registerApp: m => { T.registerApp(m.app); T.emit('settings'); },
    world: m => { Object.assign(T.data.world, m.data); if (m.data.pos) T.data.me = m.data.pos; if (m.data.weather) T.data.weather.now = m.data.weather; T.drawStatus(); },
  };
  addEventListener('message', e => {
    const m = e.data; if (!m || typeof m !== 'object') return;
    // Eingebettete Seiten dürfen nur Mitteilungen senden, und nur als registrierte App
    const f = T.$$('iframe').find(i => i.contentWindow === e.source);
    if (f) { if (f._app && m.type === 'tablet:notify') T.notify({ app: f._app, title: String(m.title || '').slice(0, 80), text: String(m.text || '').slice(0, 200) }); return; }
    // Lua schickt über das Hauptfenster. Fenster innerhalb einer fremden Seite dürfen nichts.
    if (e.source && e.source !== window && e.source !== window.parent) return;
    if (T.inGame && Object.prototype.hasOwnProperty.call(lua, m.type)) lua[m.type](m);
  });

  const typing = () => /INPUT|TEXTAREA|SELECT/.test(document.activeElement?.tagName);
  addEventListener('keydown', e => {
    if (!T.device.open) return;
    if (e.key === 'Escape') { e.preventDefault(); if (typing()) return document.activeElement.blur(); if (!T.shell.back()) T.closeTablet(); }
    else if (e.key === 'Alt' && !typing()) { e.preventDefault(); if (e.repeat || T.device.off) return; const on = T.settings.walkMode === 'toggle' ? !T.device.walk : true; T.walk(on); if (on) T.client('walk', { mode: T.settings.walkMode }); }
  });
  // Im Spiel übernimmt Lua ab dem Drücken von Alt die Tastatur und meldet das Loslassen zurück
  addEventListener('keyup', e => { if (e.key === 'Alt') { e.preventDefault(); if (!T.inGame && T.settings.walkMode === 'hold' && T.device.walk) T.walk(false); } });

  let minute = -1;
  setInterval(() => {
    T.timer.tick(); if (!T.device.open) return; T.island.tick(); T.lock.tick(); if (!T.shell.wins.length) T.home.tick();
    const m = T.now().getMinutes(); if (m !== minute) { minute = m; T.applyDevice(); T.drawStatus(); T.home.draw(); T.remind(); }
  }, 1000);
  if (!T.inGame) setInterval(() => { if (T.device.open) T.data.market.tick(); }, 3000);

  T.loadSettings(); T.settings.extra.forEach(id => { const s = T.data.store.find(x => x.id === id); if (s) T.registerApp(s); });
  if (T.inGame) T.client('ready'); else { document.body.classList.add('proto'); T.simulator(); T.device.hasPin = true; T.device.demoPin = '1234'; T.openTablet(); }
})();
