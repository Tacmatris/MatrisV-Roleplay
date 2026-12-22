/* Beispieldaten: rm_cartography (Ansicht 'carto') - alle Namen erfunden */
(() => {
  const P = window.Preview;
  const now = P.now();
  const DAY = 86400;
  const grid = { cols: 50, rows: 35, cell: 200, minX: -6400, minY: -4200, maxX: 3600, maxY: 2800 };
  const total = grid.cols * grid.rows;
  // Erkundete Zellen: Reitwege um Valentine, Rhodes und Saint Denis (Mittelpunkt + Radius in Zellen)
  const blobs = [[-250, 750, 5], [1300, -1300, 4], [2600, -1200, 4], [-800, -1200, 3], [500, 200, 3], [-1700, -300, 2], [-1400, 1300, 2]];
  const bytes = new Uint8Array(Math.ceil(total / 8));
  for (let i = 0; i < total; i++) {
    const cx = i % grid.cols, cy = Math.floor(i / grid.cols);
    const x = grid.minX + (cx + 0.5) * grid.cell, y = grid.minY + (cy + 0.5) * grid.cell;
    if (blobs.some(([bx, by, r]) => Math.hypot((x - bx) / grid.cell, (y - by) / grid.cell) <= r + ((cx * 7 + cy * 3) % 3) * 0.4)) bytes[i >> 3] |= 1 << (i & 7);
  }
  const cells = Array.from(bytes, (b) => b.toString(16).padStart(2, '0')).join('');
  const count = Array.from(bytes).reduce((n, b) => { let c = 0; while (b) { c += b & 1; b >>= 1; } return n + c; }, 0);
  const landmarks = [
    { id: 'cumberland_falls', label: 'Cumberland-Wasserfall', x: 400, y: 700, region: 'new_hanover', regionLabel: 'New Hanover', source: 'found' },
    { id: 'emerald_ranch', label: 'Emerald Ranch', x: 1400, y: 300, region: 'lemoyne', regionLabel: 'Lemoyne', source: 'found' },
    { id: 'flat_iron_lake', label: 'Flat Iron Lake', x: -500, y: -1100, region: 'west_elizabeth', regionLabel: 'West Elizabeth', source: 'found' },
    { id: 'bluewater_marsh', label: 'Bluewater Marsh', x: 1900, y: -400, region: 'lemoyne', regionLabel: 'Lemoyne', source: 'learned' },
    { id: 'mount_shann', label: 'Mount Shann', x: -1400, y: 1300, region: 'ambarino', regionLabel: 'Ambarino', source: 'found' },
    { id: 'strawberry_falls', label: 'Wasserfall bei Strawberry', x: -1650, y: -250, region: 'west_elizabeth', regionLabel: 'West Elizabeth', source: 'learned' },
  ];
  const ms = (done) => [{ pct: 10, reward: 500, done: done >= 10 }, { pct: 25, reward: 1500, done: done >= 25 }, { pct: 40, reward: 3000, done: done >= 40 }];
  const regions = [
    { key: 'ambarino', label: 'Ambarino', pct: 6, cells: 21, total: 340, landmarks: 1, landmarksTotal: 6, milestones: ms(6) },
    { key: 'lemoyne', label: 'Lemoyne', pct: 27, cells: 92, total: 340, landmarks: 2, landmarksTotal: 6, milestones: ms(27) },
    { key: 'new_austin', label: 'New Austin', pct: 0, cells: 0, total: 520, landmarks: 0, landmarksTotal: 6, milestones: ms(0) },
    { key: 'new_hanover', label: 'New Hanover', pct: 22, cells: 61, total: 280, landmarks: 1, landmarksTotal: 3, milestones: ms(22) },
    { key: 'west_elizabeth', label: 'West Elizabeth', pct: 14, cells: 38, total: 270, landmarks: 2, landmarksTotal: 6, milestones: ms(14) },
  ];
  const view = (atTable) => ({
    grid, cells, cellCount: count, totalCells: total, landmarks, landmarksTotal: 28, regions,
    rewards: { landmark: 150, first: 1000 }, compass: true,
    firsts: [
      { label: 'Emerald Ranch', region: 'Lemoyne', name: 'Ada Quill', at: now - 2 * DAY, mine: true },
      { label: 'Mount Shann', region: 'Ambarino', name: 'Ezra Holloway', at: now - 3 * DAY },
      { label: 'Flat Iron Lake', region: 'West Elizabeth', name: 'Hettie Larkspur', at: now - 5 * DAY },
    ],
    table: atTable ? { id: 'saint_denis', label: 'Geographische Gesellschaft Saint Denis', minCoverage: 20, paper: 2, ink: 1, quill: true, needPaper: 1, needInk: 1,
      maps: [
        { slot: 9, status: 'valid', statusLabel: 'gültig', region: 'lemoyne', regionLabel: 'Lemoyne', coverage: 31, landmarks: 4, author: 'Cornelius Pike', at: now - DAY },
        { slot: 10, status: 'forged', statusLabel: 'gefälscht', region: 'new_austin', regionLabel: 'New Austin', coverage: 80, landmarks: 6, author: 'Unbekannt', at: now - 4 * DAY },
      ] } : null,
  });
  let table = false;

  P.define({
    title: 'Kartografie',
    errors: ['coverage_too_low', 'need_quill', 'need_materials', 'map_forged', 'not_at_table', 'cannot_carry'],
    scenes: [
      { label: 'Entdeckerbuch: Skizzenkarte', view: 'carto', data: () => { table = false; return Object.assign(view(false), { tab: 'map' }); }, hint: 'Raster füllt der Server aus der Position; Maus über Punkte zeigt Namen' },
      { label: 'Landmarken', view: 'carto', data: () => { table = false; return Object.assign(view(false), { tab: 'landmarks' }); } },
      { label: 'Regionen & Meilensteine', view: 'carto', data: () => { table = false; return Object.assign(view(false), { tab: 'regions' }); } },
      { label: 'Tafel der Erstentdecker', view: 'carto', data: () => { table = false; return Object.assign(view(false), { tab: 'firsts' }); } },
      { label: 'Zeichentisch', view: 'carto', data: () => { table = true; return Object.assign(view(true), { tab: 'table' }); }, hint: 'Karte zeichnen ab 20 % Abdeckung; gefälschte Karten lehren nichts' },
    ],
    events: [
      { label: 'Fortschritt: Karte zeichnen', run: () => P.progress('Karte zeichnen', 6) },
      { label: 'Fortschritt beendet', run: () => P.send('progressEnd') },
      { label: 'Aktualisieren', run: () => P.send('refresh') },
    ],
    calls: {
      view() { return P.ok(view(table)); },
      async draw() { await P.progress('Karte zeichnen', 3); return P.ok({ view: view(true), result: { label: 'Karte von Lemoyne gezeichnet' } }); },
      async study() { await P.progress('Karte studieren', 2); return P.ok({ view: view(true), result: { label: '2 Landmarke(n) gelernt' } }); },
    },
  });
})();
