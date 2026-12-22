/* Beispieldaten: rm_gangs_turf (Ansichten 'turf' und 'offer') - alle Namen erfunden */
(() => {
  const P = window.Preview;
  const now = P.now();
  const cfg = { max: 1000, claimMin: 250, warMin: 200, prep: 10, duration: 20 };
  const base = () => ({
    now, cfg,
    zones: [
      { id: 'valentine_south', label: 'Valentine – Viehhof', city: 'Valentine', stores: 1, owner: 'Die Krähen', mine: true, here: true, myInfluence: 640, cooldownUntil: 0,
        influence: [{ label: 'Die Krähen', points: 640, owner: true, mine: true }, { label: 'Lemoyne-Rebellen', points: 180 }] },
      { id: 'rhodes_east', label: 'Rhodes – Ostseite', city: 'Rhodes', stores: 1, owner: 'Lemoyne-Rebellen', mine: false, here: false, myInfluence: 260, cooldownUntil: 0,
        influence: [{ label: 'Lemoyne-Rebellen', points: 520, owner: true }, { label: 'Die Krähen', points: 260, mine: true }],
        war: { status: 'active', attacker: 'Die Krähen', defender: 'Lemoyne-Rebellen', score: { attacker: 11, defender: 9 }, startsAt: now - 600, endsAt: now + 840, side: 'attacker' } },
      { id: 'strawberry', label: 'Strawberry', city: 'Strawberry', stores: 1, owner: '', mine: false, here: false, myInfluence: 90, cooldownUntil: 0,
        influence: [{ label: 'Die Krähen', points: 90, mine: true }] },
      { id: 'blackwater_docks', label: 'Blackwater – Hafen', city: 'Blackwater', stores: 1, owner: 'Gebrüder Pike', mine: false, here: false, myInfluence: 0,
        cooldownUntil: now + 3600 * 9, influence: [{ label: 'Gebrüder Pike', points: 410, owner: true }] },
      { id: 'saint_denis_market', label: 'Saint Denis – Markt', city: 'Saint Denis', stores: 0, owner: '', mine: false, here: false, myInfluence: 0, cooldownUntil: 0, influence: [] },
    ],
    protection: {
      gang: [
        { id: 3, business: 'Smithfield-Saloon', zoneLabel: 'Valentine – Viehhof', amount: 12000, dueAt: now + 86400 * 3, paid: 36000, missed: 0 },
        { id: 5, business: 'Hufschmiede Valentine', zoneLabel: 'Valentine – Viehhof', amount: 8000, dueAt: now + 86400, paid: 8000, missed: 1 },
      ],
      business: [], businesses: [],
    },
  });
  let st = base();
  let mode = 'gang';
  const ov = () => {
    const d = P.clone(st);
    if (mode === 'gang') return Object.assign(d, { gang: { key: 'gang_crows', label: 'Die Krähen' }, isLaw: false, can: { claim: true, war: true, protect: true } });
    if (mode === 'law') {
      d.zones.forEach((z) => { z.myInfluence = 0; z.influence = []; z.mine = false; });
      return Object.assign(d, { gang: null, isLaw: true, can: {}, protection: { gang: [], business: [], businesses: [] } });
    }
    d.zones.forEach((z) => { z.myInfluence = 0; z.influence = []; z.mine = false; });
    return Object.assign(d, { gang: null, isLaw: false, can: {}, protection: { gang: [], businesses: [{ key: 'saloon_valentine', label: 'Smithfield-Saloon' }],
      business: [{ id: 3, gang: 'Die Krähen', zoneLabel: 'Valentine – Viehhof', amount: 12000, dueAt: now + 86400 * 3, paid: 36000, missed: 0 }] } });
  };
  const offer = { target: 31, name: 'Hattie Brennan', zone: 'Valentine – Viehhof', days: 7, min: 1000, max: 50000,
    businesses: [{ key: 'tailor_valentine', label: 'Schneiderei Valentine' }, { key: 'butcher_valentine', label: 'Metzgerei Valentine' }] };

  P.define({
    title: 'Banden-Reviere & Schutzgeld',
    errors: ['not_in_zone', 'not_enough_influence', 'not_leading', 'war_required', 'zone_cooldown', 'not_enough_rivals', 'quota_exhausted', 'declined'],
    scenes: [
      { label: 'Revierbuch (Bande)', view: 'turf', data: () => { st = base(); mode = 'gang'; return ov(); }, hint: 'gang.claim_turf, gang.turf_war, gang.collect_protection' },
      { label: 'Revierbuch (Sheriff)', view: 'turf', data: () => { st = base(); mode = 'law'; return ov(); } },
      { label: 'Revierbuch (Geschäftsinhaberin)', view: 'turf', data: () => { st = base(); mode = 'biz'; return ov(); }, hint: 'Reiter „Schutzgeld“: Verträge kündigen' },
      { label: 'Schutz anbieten', view: 'offer', data: () => P.clone(offer) },
    ],
    events: [
      { label: 'Fortschritt: Erpressung', run: () => P.work('Ladenbesitzer einschüchtern', 6) },
    ],
    calls: {
      claim(id) {
        const z = st.zones.find((x) => x.id === id);
        if (!z.here) return P.fail('not_in_zone');
        if (z.myInfluence < cfg.claimMin) return P.fail('not_enough_influence');
        z.owner = 'Die Krähen'; z.mine = true;
        return P.ok(ov());
      },
      declareWar(id) {
        const z = st.zones.find((x) => x.id === id);
        if (!z.here) return P.fail('not_in_zone');
        z.war = { status: 'prep', attacker: 'Die Krähen', defender: z.owner, score: { attacker: 0, defender: 0 }, startsAt: now + 600, endsAt: now + 1800, side: 'attacker' };
        return P.ok(ov());
      },
      cancelProtection(id) {
        st.protection.gang = st.protection.gang.filter((c) => c.id !== id);
        return P.ok(Object.assign(ov(), mode === 'biz' ? { protection: { gang: [], business: [], businesses: [{ key: 'saloon_valentine', label: 'Smithfield-Saloon' }] } } : {}));
      },
      async offer(o) {
        await P.sleep(1500);
        if (o.amount > 50000) return P.fail('amount_exceeds_limit');
        return P.ok(true);
      },
    },
  });
})();
