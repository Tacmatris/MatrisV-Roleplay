/* Beispieldaten: rm_saloon (Ansichten 'bar', 'blackjack', 'poker') - alle Namen erfunden */
(() => {
  const P = window.Preview;
  const now = P.now();
  const menu = [
    { item: 'consumable_beer', label: 'Bier', price: 50, npcPrice: 63, stock: 42, base: 50, wholesale: 20 },
    { item: 'consumable_whiskey', label: 'Whiskey', price: 160, npcPrice: 188, stock: 17, base: 150, wholesale: 60 },
    { item: 'consumable_bourbon', label: 'Bourbon', price: 200, npcPrice: 250, stock: 0, base: 200, wholesale: 80 },
    { item: 'consumable_sarsaparilla', label: 'Sarsaparilla', price: 40, npcPrice: 50, stock: 25, base: 40, wholesale: 15 },
    { item: 'consumable_stew', label: 'Wildeintopf', price: 90, npcPrice: 100, stock: 8, base: 80, wholesale: 30 },
    { item: 'consumable_cigar', label: 'Zigarre', price: 120, npcPrice: 150, stock: 12, base: 120, wholesale: 50 },
  ];
  const tables = [
    { id: 'val_bj', kind: 'blackjack', label: 'Siebzehn und Vier', open: true, minBet: 100, maxBet: 2500, players: 1, seats: 3 },
    { id: 'val_poker', kind: 'poker', label: 'Pokertisch', open: true, smallBet: 50, bigBet: 100, players: 3, seats: 5, minStack: 610, rakeBp: 500 },
  ];
  const bar = (o) => Object.assign({
    saloon: { id: 'valentine', label: 'Saloon zum Goldenen Hufeisen', npc: false }, npcOpen: false, menu, maxQty: 5, cash: 4275,
    staff: [{ id: 11, name: 'Prudence Bellweather' }], tipMax: 2000, tables, isStaff: false, isManager: false, now,
  }, o || {});
  const staffView = () => bar({ isStaff: true, customers: [{ id: 21, name: 'Jeb Callister' }, { id: 22, name: 'Hattie Moss' }] });
  const managerView = () => bar({
    isStaff: true, isManager: true, customers: [{ id: 21, name: 'Jeb Callister' }], funds: 184500, priceRange: { min: 60, max: 250 },
    limits: { maxStock: 200, wholesaleMax: 50, bjMaxBetMax: 20000, maxRakeBp: 1000 },
    ledger: [
      { created_at: now - 300, kind: 'serve', note: '2x Whiskey an Jeb Callister', amount: 304 },
      { created_at: now - 1500, kind: 'poker_rake', note: 'Hand #88', amount: 45 },
      { created_at: now - 3600, kind: 'wholesale', note: '20x Bier', amount: -400 },
      { created_at: now - 7200, kind: 'blackjack', note: 'Haus gewinnt', amount: 500 },
    ],
  });
  const bjTable = { id: 'val_bj', label: 'Siebzehn und Vier', saloon: 'Saloon zum Goldenen Hufeisen', open: true, minBet: 100, maxBet: 2500, pays: [3, 2], hitSoft17: false,
    shoeLeft: 241, shoeTotal: 312, taken: 2, seats: 3 };
  const bj = (mine) => ({ table: bjTable, mine, others: [{ name: 'Hattie Moss', value: 18, stake: 500 }], cash: 4275, now: P.now() });
  const bjPlaying = () => bj({ status: 'playing', dealer: ['Kh', '??'], dealerValue: 10, cards: ['9d', '2c'], value: 11, stake: 500, doubled: false, canDouble: true, deadline: P.now() + 38 });
  const bjDone = () => bj({ status: 'done', dealer: ['Kh', '7s'], dealerValue: 17, cards: ['Ah', 'Kd'], value: 21, stake: 500, result: 'blackjack', back: 1250 });
  const pkTable = { id: 'val_poker', label: 'Pokertisch', saloon: 'Saloon zum Goldenen Hufeisen', open: true, ante: 10, smallBet: 50, bigBet: 100, maxRaises: 3, minStack: 610,
    buyInMin: 1000, buyInMax: 10000, rakeBp: 500, rakeCap: 300, dealer: false, maxDiscard: 3 };
  const seats = (phase) => [
    { n: 1, name: 'Ihr', me: true, stack: 2340, bet: phase === 'bet1' ? 50 : 0, inHand: true, isTurn: phase !== 'bet1', drew: phase === 'bet2' ? 2 : undefined },
    { n: 2, name: 'Silas Wren', stack: 4410, bet: 50, inHand: true, button: true, isTurn: phase === 'bet1', drew: phase === 'bet2' ? 1 : undefined },
    { n: 3, name: 'Odell Finch', stack: 980, folded: true },
    { n: 4, empty: true },
    { n: 5, name: 'Clementine Hart', stack: 300, sitOut: true },
  ];
  const poker = (phase) => {
    const mine = { cards: ['Qh', 'Qs', '7d', '3c', '9h'], handLabel: 'Ein Paar', stack: 2340, inHand: true };
    if (phase === 'draw') mine.canDraw = true;
    if (phase === 'bet2') { mine.actions = { check: true, bet: true }; mine.toCall = 0; mine.unit = 100; }
    return { table: pkTable, seats: seats(phase), hand: { phase, pot: 340, deadline: P.now() + 24, level: 0, unit: phase === 'bet2' ? 100 : 50 }, mine,
      last: { winners: ['Silas Wren'], pot: 820, rake: 41, label: 'Zwei Paare' }, cash: 1820, now: P.now() };
  };

  P.define({
    title: 'Saloon',
    errors: ['not_at_bar', 'out_of_stock', 'not_enough_money', 'price_out_of_range', 'house_broke', 'not_your_turn', 'invalid_discard', 'table_full'],
    scenes: [
      { label: 'Tresen: Karte (Gast)', view: 'bar', data: () => bar(), hint: 'Bedienung im Dienst: Gast bestellt bei ihr' },
      { label: 'Tresen: NPC-Wirt schenkt aus', view: 'bar', data: () => bar({ npcOpen: true, staff: [] }), hint: 'Ohne Bedienung: Aufschlag' },
      { label: 'Bedienung: Gast bedienen', view: 'bar', data: () => staffView(), hint: 'saloon.serve; Gast stimmt zu und zahlt bar' },
      { label: 'Wirt: Bestand, Preise, Tische, Kassenbuch', view: 'bar', data: () => managerView(), hint: 'saloon.manage' },
      { label: 'Blackjack: Hand läuft', view: 'blackjack', data: () => bjPlaying(), hint: 'Server teilt aus; Zeitlimit je Zug' },
      { label: 'Blackjack: Blackjack 3:2', view: 'blackjack', data: () => bjDone() },
      { label: 'Poker: Tauschen', view: 'poker', data: () => poker('draw'), hint: 'Karten anklicken, höchstens 3' },
      { label: 'Poker: 2. Setzrunde', view: 'poker', data: () => poker('bet2'), hint: 'Feste Limits, keine Nebentöpfe dank Mindest-Stack' },
    ],
    events: [
      { label: 'Tischzustand: Gegner am Zug', run: () => { const d = poker('bet1'); P.send('state', d); } },
    ],
    calls: {
      buy(item, qty) { return P.ok({ view: bar({ npcOpen: true, staff: [] }), result: { label: `${qty}x gekauft` } }); },
      tip() { return P.ok({ view: bar(), result: { label: 'Trinkgeld gegeben' } }); },
      serve() { return P.ok({ view: staffView(), result: { label: 'Der Gast hat angenommen und bezahlt' } }); },
      setPrice() { return P.ok({ view: managerView(), result: { label: 'Preis gesetzt' } }); },
      wholesale() { return P.ok({ view: managerView(), result: { label: 'Ware eingekauft' } }); },
      deposit() { return P.ok({ view: managerView(), result: { label: 'Eingelagert' } }); },
      setTable() { return P.ok({ view: managerView(), result: { label: 'Tisch gespeichert' } }); },
      bjDeal() { return P.ok(bjPlaying()); },
      bjHit() { const d = bjPlaying(); d.mine.cards.push('8s'); d.mine.value = 19; d.mine.canDouble = false; return P.ok(d); },
      bjStand() { const d = bjDone(); d.mine.cards = ['9d', '2c', '8s']; d.mine.value = 19; d.mine.result = 'win'; d.mine.back = 1000; return P.ok(d); },
      bjDouble() { const d = bjDone(); d.mine.cards = ['9d', '2c', 'Kc']; d.mine.value = 21; d.mine.stake = 1000; d.mine.doubled = true; d.mine.result = 'win'; d.mine.back = 2000; return P.ok(d); },
      bjLeave() { return P.ok({ left: true }); },
      pkSit() { return P.ok(poker('bet1')); },
      pkDraw() { return P.ok(poker('bet2')); },
      pkAct() { return P.ok(poker('bet2')); },
      pkRebuy() { return P.ok(poker('bet1')); },
      pkLeave() { return P.ok({ left: true, amount: 2340 }); },
    },
  });
})();
