/* Beispieldaten: rm_wrangler (Ansicht 'corral') */
(() => {
  const P = window.Preview;
  const now = P.now();
  const stats = (h, s, sp, a) => ({ health: h, stamina: s, speed: sp, accel: a });
  const prices = (v) => ({ npc: Math.floor(v * 0.4), stables: Math.floor(v * 0.6), keep: Math.floor(v * 0.7) });
  const st = {
    corral: { key: 'emerald', label: 'Koppel Emerald Ranch', max: 8 },
    onDuty: true, cash: 13250, canBreak: true, canCapture: true, canOwnMore: true, stablesEnabled: true, breakSeconds: 25,
    npcLeftJob: 61400, npcLeftChar: 18200, npcMax: 30000,
    leading: { id: 58, label: 'Mustang (Graubraun)', left: 9 * 60 + 12 },
    horses: [
      { id: 51, breedLabel: 'Mustang', gender: 'stallion', tierLabel: 'gewöhnlich', captorName: 'Jeb Whitaker', capturedAt: now - 5400,
        progress: 36, sessions: 2, status: 'corral', rest: 0, stats: stats(58, 66, 57, 55), value: 9100 },
      { id: 53, breedLabel: 'Nokota', gender: 'mare', tierLabel: 'selten', captorName: 'Abigail Hayes', capturedAt: now - 3000,
        progress: 72, sessions: 3, status: 'corral', rest: 214, stats: stats(63, 60, 58, 62), value: 13600 },
      { id: 47, breedLabel: 'Appaloosa', gender: 'mare', tierLabel: 'selten', captorName: 'Jeb Whitaker', capturedAt: now - 86400,
        progress: 100, sessions: 5, status: 'broken', rest: 0, stats: stats(59, 57, 60, 56), value: 13800 },
      { id: 44, breedLabel: 'Araber', gender: 'stallion', tierLabel: 'sehr selten', captorName: 'Abigail Hayes', capturedAt: now - 2 * 86400,
        progress: 100, sessions: 6, status: 'broken', rest: 0, stats: stats(70, 74, 86, 83), value: 124500 },
    ],
  };
  st.horses.forEach((x) => { x.prices = prices(x.value); });
  const ov = () => P.ok(st);
  const horse = (id) => st.horses.find((x) => x.id === id);

  P.define({
    title: 'Wildpferde-Koppel',
    errors: ['no_capability', 'not_on_duty', 'not_at_corral', 'daily_cap', 'too_valuable', 'horse_tired', 'corral_full'],
    scenes: [
      { label: 'Koppel (Zureiter)', view: 'corral', data: () => st },
      { label: 'Koppel (Fänger, Rang 0)', view: 'corral', data: () => Object.assign({}, st, { canBreak: false, leading: null }) },
      { label: 'Leere Koppel', view: 'corral', data: () => Object.assign({}, st, { horses: [], leading: null }) },
    ],
    events: [
      { label: 'Fortschritt: Zureiten', run: () => P.work('Zureiten', 6) },
    ],
    calls: {
      async breakIn(id) {
        const x = horse(id);
        await P.sleep(300);
        await P.progress('Zureiten: ' + x.breedLabel, 4);
        const success = Math.random() < 0.7;
        x.progress = Math.min(100, x.progress + (success ? 24 : 4));
        x.sessions += 1;
        x.rest = 300;
        if (x.progress >= 100) { x.status = 'broken'; x.rest = 0; }
        return P.ok({ result: { label: x.breedLabel, progress: x.progress, success, broken: x.status === 'broken' } });
      },
      sellNpc(id) {
        const x = horse(id);
        if (x.prices.npc > st.npcMax) return P.fail('too_valuable');
        if (x.prices.npc > Math.min(st.npcLeftJob, st.npcLeftChar)) return P.fail('daily_cap');
        st.npcLeftJob -= x.prices.npc; st.npcLeftChar -= x.prices.npc;
        st.horses = st.horses.filter((h) => h.id !== id);
        st.result = { text: `${x.breedLabel} an den Pferdehändler verkauft: ${(x.prices.npc / 100).toFixed(2).replace('.', ',')} $ in die Betriebskasse.` };
        return ov();
      },
      sellStables(id) {
        const x = horse(id);
        st.horses = st.horses.filter((h) => h.id !== id);
        st.result = { text: `${x.breedLabel} an den Mietstall Valentine verkauft. Es steht jetzt im Stall-Bestand.` };
        return ov();
      },
      keep(id, name) {
        const x = horse(id);
        if (st.cash < x.prices.keep) return P.fail('insufficient_funds');
        st.cash -= x.prices.keep;
        st.horses = st.horses.filter((h) => h.id !== id);
        st.result = { text: `${name} gehört jetzt dir und steht im Mietstall Valentine. Die Papiere sind in deiner Tasche.` };
        return ov();
      },
      release(id) {
        const x = horse(id);
        st.horses = st.horses.filter((h) => h.id !== id);
        st.result = { text: `${x.breedLabel} (Nr. ${x.id}) galoppiert davon.` };
        return ov();
      },
      deliver() {
        if (!st.leading) return P.fail('not_leading');
        st.horses.push({ id: st.leading.id, breedLabel: 'Mustang', gender: 'mare', tierLabel: 'gewöhnlich', captorName: 'Du', capturedAt: P.now(),
          progress: 0, sessions: 0, status: 'corral', rest: 0, stats: stats(60, 62, 59, 58), value: 9000, prices: prices(9000) });
        st.leading = null;
        return P.ok(true);
      },
      open() { return ov(); },
    },
  });
})();
