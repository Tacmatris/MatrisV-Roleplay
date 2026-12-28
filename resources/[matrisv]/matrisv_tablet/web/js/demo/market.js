/* Nur für die Vorschau im Browser: Kurse als Zufallskurve mit Trend. Im Spiel rechnet der Server. */
(() => {
  if (T.inGame) return;
  let seed = 41; const rnd = () => (seed = seed * 16807 % 2147483647) / 2147483647, gauss = () => (rnd() + rnd() + rnd() + rnd() - 2) * 1.2;
  const mk = (id, name, kind, price, vol, factor, drift = 0) => { const pts = []; let p = price * .86; for (let i = 0; i < 180; i++) { p = Math.max(price * .3, p * (1 + gauss() * vol + drift + (price - p) / price * .012)); pts.push({ t: Date.now() - (180 - i) * 6e5, v: p }); } return { id, name, kind, vol, factor, price: p, pts }; };
  T.data.market = T.market({ fee: 1, assets: [mk('RON', 'RON Oil', 'Aktie', 84, .012, 'Ölpreis'), mk('LSC', 'Los Santos Customs', 'Aktie', 212, .009, 'Umsatz der Werkstätten'), mk('WZL', 'Weazel Media', 'Aktie', 46, .014, 'Leserzahlen'), mk('MAZ', 'Maze Bank', 'Aktie', 318, .006, 'Kontoumsätze'), mk('PHX', 'Pharmacore', 'Aktie', 129, .011, 'Behandlungen'), mk('BIT', 'Bitcrawl', 'Coin', 2840, .026, 'Zufallskurve'), mk('DGN', 'Dogengold', 'Coin', 3.4, .04, 'Zufallskurve')], portfolio: { LSC: { qty: 12, avg: 188.4 }, BIT: { qty: 1.5, avg: 2610 }, RON: { qty: 30, avg: 88.2 } }, alarms: [{ id: 'al1', asset: 'RON', dir: 'below', price: 70 }] });
  const push = (a, price) => {
    const M = T.data.market, before = a.price; M.set(a.id, price);
    M.alarms = M.alarms.filter(al => { if (al.asset !== a.id || !(al.dir === 'below' ? before > al.price && price <= al.price : before < al.price && price >= al.price)) return true; T.notify({ app: 'stocks', icon: al.dir === 'below' ? 'trend-down' : 'trend-up', color: al.dir === 'below' ? '#c62832' : '#13803f', title: `Preisalarm ${a.name}`, text: `Kurs steht bei ${T.money(price, true)}` }); return false; });
  };
  setInterval(() => { if (!T.device?.open) return; T.data.market.assets.forEach(a => push(a, Math.max(.01, a.price * (1 + gauss() * a.vol * .35)))); T.emit('market'); }, 5000);
  T.demoCrash = (id, pct) => { const a = T.data.market.get(id); push(a, a.price * (1 + pct / 100)); T.emit('market'); T.notify({ app: 'stocks', icon: pct < 0 ? 'trend-down' : 'trend-up', color: pct < 0 ? '#c62832' : '#13803f', title: `${a.name} ${pct < 0 ? 'fällt' : 'steigt'} um ${Math.abs(pct)} %`, text: `Neuer Kurs ${T.money(a.price, true)}` }); };
})();
