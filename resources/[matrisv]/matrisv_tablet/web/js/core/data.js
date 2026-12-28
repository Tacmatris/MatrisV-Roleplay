/* Daten aller Apps. Jeder Bereich heißt wie der Router.provide-Name auf dem Server.
   Im Spiel starten alle Bereiche leer und kommen beim Entsperren. Im Browser füllt sie demo/data.js. */
(() => {
  // Börse: Rohdaten vom Server um die Rechenwege ergänzen, die Widget und App brauchen
  T.market = raw => {
    const M = { assets: raw.assets || [], portfolio: { ...(raw.portfolio || {}) }, alarms: raw.alarms || [], fee: raw.fee || 0 };
    M.assets.forEach(a => { if (typeof a.pts[0] === 'number') { const n = a.pts.length; a.pts = a.pts.map((v, i) => ({ t: a.last - (n - 1 - i) * a.step, v })); a.pts.push({ t: Date.now(), v: a.price }); } });
    M.get = id => M.assets.find(a => a.id === id);
    M.change = a => { const p = a.pts[Math.max(0, a.pts.length - 145)]; return p ? (a.price / p.v - 1) * 100 : 0; };
    M.value = () => Object.entries(M.portfolio).reduce((s, [id, p]) => s + (M.get(id)?.price || 0) * p.qty, 0);
    // Der letzte Punkt ist immer der aktuelle Kurs. Alle zehn Minuten kommt ein neuer dazu.
    M.set = (id, price) => { const a = M.get(id); if (!a) return; const l = a.pts[a.pts.length - 1], b = a.pts[a.pts.length - 2]; a.price = price; if (l && b && Date.now() - b.t < 1.2e6) { l.v = price; l.t = Date.now(); } else a.pts.push({ t: Date.now(), v: price }); if (a.pts.length > 220) a.pts.shift(); };
    return M;
  };

  const blank = () => ({
    me: [0, 0], world: { weather: 'CLEAR', nextWeather: 'CLEAR', wind: 0, inVehicle: false, street: '' },
    profile: { name: '', firstname: '', lastname: '', dob: '', height: 0, sex: '', nationality: '', id: '', phone: '', mail: '', job: { name: '', label: '', gradeLabel: '' }, accounts: { bank: 0, money: 0, black: 0 }, licenses: [] },
    nearby: [], devices: [], bills: [], offers: [], invoicing: {}, warnings: [], events: [], traffic: { fines: [], tolls: [], jams: [], toll: false }, rescue: { units: [], job: null },
    finance: { months: [], budget: [], tx: [], loans: [] }, bank: { account: '', recent: [], max: 0 }, links: { canAdd: false, list: [] }, checkin: { passes: [], log: [] }, notes: [], calendar: [], mails: [], photos: [], files: [], cars: [], cameras: [],
    business: { balance: 0, account: false, staff: [], grades: [], week: [], log: [] }, logistics: { stock: [], orders: [], canOrder: false }, dispatch: [], mdt: { people: [], wanted: [], fines: [], issued: [], objections: [], quotes: [], evidence: false },
    news: [], newsroom: { reporter: false, live: null }, market: T.market({}), races: [], ranks: [], heists: [], racer: { alias: '' }, ads: [], chat: [], scores: [], notifications: [], store: [], waypoint: null,
  });

  T.data = blank();
  // Ein anderes Tablet liegt in der Hand: nichts vom vorigen darf stehen bleiben
  T.resetData = () => { Object.assign(T.data, blank()); T.live.clear(); Object.values(T.apps).forEach(a => { a._state = null; }); };

  // Lua kennt nur eine Sorte Tabelle. Leere kommen je nach Server als [] oder {} an, hier gilt immer [].
  T.tidy = v => {
    if (!v || typeof v !== 'object') return v;
    const keys = Object.keys(v); if (!keys.length) return [];
    for (const k of keys) v[k] = T.tidy(v[k]);
    return v;
  };

  // false vom Server heißt: Dieser Spieler sieht den Bereich nicht
  T.mergeData = data => {
    if (T.inGame) T.tidy(data);
    const fresh = blank(), chat = data.message; let any = false;
    for (const [k, v] of Object.entries(data)) {
      if (k === 'message') continue;
      if (k === 'ticks') { for (const [id, p] of Object.entries(v)) T.data.market.set(id, p); T.emit('market'); continue; }
      any = true;
      if (v === false || v == null) { T.data[k] = fresh[k]; T.live.delete(k); continue; }
      // Leere Lua-Tabellen kommen immer als [] an, auch wenn ein Objekt gemeint ist
      const list = Array.isArray(v), obj = fresh[k] && !Array.isArray(fresh[k]);
      T.data[k] = k === 'market' ? T.market(v) : obj ? (list ? fresh[k] : { ...fresh[k], ...v }) : Array.isArray(fresh[k]) && !list ? [] : v;
      T.live.add(k);
    }
    if (chat) T.emit('message', chat);
    if (any) T.emit('data');
  };

  /* Fotos liegen auf dem Server und werden erst geladen, wenn sie zu sehen sind.
     p kann ein Foto, Artikel oder Inserat sein: img = Bildnummer, src = fertige Adresse, scene = Szene im Browser */
  const EMPTY = 'data:image/gif;base64,R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7', images = new Map(); let soon;
  T.image = id => {
    if (images.has(id)) return images.get(id);
    images.set(id, EMPTY); if (images.size > 160) images.delete(images.keys().next().value);
    T.api('image:get', { id }).then(r => { if (!r.ok || !r.src) return; images.set(id, r.src); clearTimeout(soon); soon = setTimeout(() => T.emit('data'), 60); });
    return EMPTY;
  };
  T.photoSrc = p => p.src || (p.img ? T.image(p.img) : p.scene ? T.sceneImage(p.scene, p.t) : EMPTY);
  T.hasImage = p => !!(p.src || p.img || p.scene);
  // Lädt ein Bild hoch und gibt seine Nummer zurück, null bei einem Fehler
  T.upload = async src => { const r = T.inGame ? await T.post('image', { data: src }) : { ok: true, id: T.uid() }; if (!r.ok) { T.toast(r.message || 'Das Foto ließ sich nicht speichern.', 'bad'); return null; } images.set(r.id, src); return r.id; };
})();
