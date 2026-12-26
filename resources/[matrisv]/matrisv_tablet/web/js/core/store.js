/* Zustand, Ereignisse und gespeicherte Einstellungen */
(() => {
  const subs = {};
  T.on = (ev, fn) => { (subs[ev] = subs[ev] || new Set()).add(fn); return () => subs[ev].delete(fn); };
  T.emit = (ev, data) => { (subs[ev] || []).forEach(fn => fn(data)); };

  T.inGame = typeof window.GetParentResourceName === 'function';
  T.config = { demo: true };          // im Spiel aus config.lua überschrieben
  T.live = new Set();                 // Datenbereiche, die vom Server kommen
  // Darf dieser Bereich gezeigt werden? Im Live-Betrieb ohne Beispieldaten nur, was der Server liefert
  T.has = key => !T.inGame || T.config.demo || T.live.has(key);
  T.data = {};                        // Inhalte aller Apps

  T.defaults = {
    theme: 'auto', accent: 'pazifik', wallpaper: 'vinewood', wallpaperUrl: '', size: 100, clock24: true,
    brightness: 100, volume: 60, muted: false, dnd: false, ringtone: 'signal', reduceFx: false,
    saverAuto: true, saverAt: 15, saverManual: false, faceId: true, lockPreview: true, walkMode: 'hold',
    dock: ['maps', 'mail', 'photos', 'cars', 'mdt', 'settings'], removed: ['logistics'], extra: [],
    layout: ['w:clock', 'w:weather', 'w:balance', 'w:dispatch', 'w:stock', 'profile', 'billing', 'weather', 'traffic', 'rescue', 'finance', 'events', 'notes', 'calendar', 'files', 'cameras', 'stocks', 'news', 'browser', 'appstore', 'business', 'checkin'],
  };
  T.settings = { ...T.defaults };

  const KEY = 'mv_tablet_settings';
  let timer;
  T.loadSettings = saved => {
    if (!saved && !T.inGame) try { saved = JSON.parse(localStorage.getItem(KEY)); } catch { /* Speicher gesperrt */ }
    T.settings = { ...T.defaults, ...(saved || {}) };
    T.emit('settings');
  };
  T.set = patch => {
    Object.assign(T.settings, patch);
    T.emit('settings', patch);
    clearTimeout(timer);
    timer = setTimeout(() => {
      if (T.inGame) T.api('settings:save', T.settings);
      else try { localStorage.setItem(KEY, JSON.stringify(T.settings)); } catch { /* Speicher gesperrt */ }
    }, 600);
  };
  T.resetSettings = () => { T.set({ ...T.defaults, layout: [...T.defaults.layout], dock: [...T.defaults.dock], removed: [...T.defaults.removed], extra: [] }); };

  T.accents = {
    pazifik: ['Pazifik', '#0a7488', '#4fcbe0', '#0c7e94'], indigo: ['Indigo', '#4a46c4', '#a3a0ff', '#524dd1'], beere: ['Beere', '#a82a68', '#ff8fc0', '#b0306f'],
    rost: ['Rost', '#a9480f', '#ff9d5c', '#b34f14'], wald: ['Wald', '#2c6e3f', '#7fd494', '#2f7a45'], schiefer: ['Schiefer', '#47535f', '#b7c4d1', '#56636f'],
  };
})();
