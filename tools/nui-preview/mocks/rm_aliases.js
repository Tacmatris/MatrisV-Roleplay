/* Beispieldaten: rm_aliases (Ansichten 'self' und 'board') - alle Namen erfunden */
(() => {
  const P = window.Preview;
  const self0 = {
    hasAlias: true, alias: 'Der Graue Reiter', masked: false, revealed: false, hasMask: true, bounty: 42500, level: 'Gesetzloser', notoriety: 214, max: 1000,
    regions: [{ label: 'Heartlands', points: 120 }, { label: 'Scarlett Meadows', points: 64 }, { label: 'Big Valley', points: 30 }],
    canChange: false, changeWaitDays: 0, minLen: 3, maxLen: 28,
  };
  const fresh = { hasAlias: false, alias: '', masked: false, revealed: false, hasMask: true, bounty: 0, level: 'Unbekannt', notoriety: 0, max: 1000, regions: [],
    canChange: true, changeWaitDays: 0, minLen: 3, maxLen: 28 };
  let st = P.clone(self0);
  const board = {
    canPoster: true, canClaim: true, canUnmask: true,
    list: [
      { ref: 'a1', alias: 'Der Graue Reiter', level: 'Gesetzloser', notoriety: 214, region: 'Heartlands', seen: 'heute', lastRegion: 'Valentine', bounty: 42500, revealed: false },
      { ref: 'a2', alias: 'Kupfer-Kate', level: 'Berüchtigt', notoriety: 460, region: 'Bayou Nwa', seen: 'vor unter einer Stunde', lastRegion: 'Saint Denis', bounty: 115000,
        revealed: true, name: 'Kathleen Marsh' },
      { ref: 'a3', alias: 'Stiller Hank', level: 'Taugenichts', notoriety: 70, region: 'Great Plains', seen: 'diese Woche', lastRegion: 'Blackwater', bounty: 0, revealed: false,
        protected: true },
    ],
  };
  const validAlias = (n) => typeof n === 'string' && n.length >= 3 && n.length <= 28 && /^[A-Za-zÄÖÜäöüß .'-]+$/.test(n) && !/sheriff|marshal|richter/i.test(n);

  P.define({
    title: 'Rufzeichen & Kopfgeld',
    errors: ['alias_taken', 'alias_reserved', 'unmask_first', 'no_mask', 'cooldown', 'no_capability', 'not_found'],
    scenes: [
      { label: 'Eigenes Rufzeichen (berüchtigt)', view: 'self', data: () => { st = P.clone(self0); return P.clone(st); } },
      { label: 'Erstes Rufzeichen wählen', view: 'self', data: () => { st = P.clone(fresh); return P.clone(st); } },
      { label: 'Fahndungsbuch (Kopfgeldjäger)', view: 'board', data: () => P.clone(board), hint: 'Rechte bounty.hunt / law.identify_alias' },
    ],
    events: [
      { label: 'Maske auf (Anzeige ohne Fokus)', run: () => P.send('mask', { alias: st.alias || 'Der Graue Reiter' }) },
      { label: 'Maske ab', run: () => P.send('mask', { alias: null }) },
      { label: 'Fortschritt: Maske abnehmen', run: () => P.work('Maske abnehmen', 4) },
    ],
    calls: {
      setAlias(n) {
        if (!validAlias(n)) return P.fail(/sheriff|marshal|richter/i.test(n) ? 'alias_reserved' : 'invalid_alias');
        Object.assign(st, { hasAlias: true, alias: n, canChange: false, changeWaitDays: 7 });
        return P.ok(P.clone(st));
      },
      mask(on) {
        if (on && !st.hasAlias) return P.fail('no_alias');
        st.masked = !!on;
        P.send('mask', { alias: on ? st.alias : null });
        return P.ok(P.clone(st));
      },
      poster(ref) { return board.list.some((x) => x.ref === ref) ? P.ok(P.clone(board)) : P.fail('not_found'); },
    },
  });
})();
