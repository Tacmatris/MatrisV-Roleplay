/* Beispieldaten: rm_laundering (Ansicht 'launder') - alle Namen erfunden */
(() => {
  const P = window.Preview;
  const now = P.now();
  const cfg = { nameMin: 3, nameMax: 40, fee: 25000, minDollars: 50, washFee: 25, mature: [120, 360] };
  const fronts = [
    { value: 'saloon', label: 'Saloon' }, { value: 'freight', label: 'Fuhrbetrieb' }, { value: 'general', label: 'Gemischtwaren' },
    { value: 'tailor', label: 'Schneiderei' }, { value: 'laundry', label: 'Wäscherei' }, { value: 'hotel', label: 'Hotel' },
  ];
  const company0 = () => ({ id: 12, name: 'Tolliver Frachtkontor', status: 'active', front: 'Fuhrbetrieb', city: 'Saint Denis', owner: 'Wade Tolliver',
    created: now - 86400 * 9, washed: 1845000, heat: 'erhöht',
    pending: [{ matures_at: now + 3600 * 2, payout: 71250 }, { matures_at: now + 3600 * 5, payout: 35625 }] });
  let st = {};
  const reset = (scene) => {
    st = { place: 'registry', placeLabel: 'Handelsregister Saint Denis', city: 'Saint Denis', now, cfg, fronts, company: company0(), wash: null, audit: null };
    if (scene === 'none') st.company = null;
    if (scene === 'office') {
      Object.assign(st, { place: 'office', placeLabel: 'Hinterzimmer im Bastille-Saloon' });
      st.wash = { allowed: true, have: 1320, capDollars: 5000, charLeft: 180000,
        companies: [{ id: 12, name: 'Tolliver Frachtkontor', front: 'Fuhrbetrieb', city: 'Saint Denis' }, { id: 15, name: 'Wäscherei Fontaine', front: 'Wäscherei', city: 'Saint Denis' }] };
    }
    if (scene === 'audit') {
      Object.assign(st, { company: null, placeLabel: 'Handelsregister Saint Denis' });
      st.audit = { cooldownHours: 24, companies: [
        { id: 12, name: 'Tolliver Frachtkontor', front: 'Fuhrbetrieb', owner: 'Wade Tolliver', created: now - 86400 * 9, auditedAt: 0 },
        { id: 15, name: 'Wäscherei Fontaine', front: 'Wäscherei', owner: 'Celeste Fontaine', created: now - 86400 * 30, auditedAt: now - 3600 * 3 },
        { id: 18, name: 'Hotel Belle Rive', front: 'Hotel', owner: 'Augustin Marchand', created: now - 86400 * 2, auditedAt: 0 },
      ] };
    }
  };
  reset('own');
  const ov = () => P.clone(st);

  P.define({
    title: 'Geldwäsche & Briefkastenfirmen',
    errors: ['name_taken', 'insufficient_funds', 'company_daily_cap', 'char_daily_cap', 'not_enough_dirty', 'audit_cooldown', 'pending_batches', 'declined'],
    scenes: [
      { label: 'Handelsregister: eigene Firma', view: 'launder', data: () => { reset('own'); return ov(); } },
      { label: 'Handelsregister: Firma gründen', view: 'launder', data: () => { reset('none'); return ov(); } },
      { label: 'Kontor: Bücher frisieren', view: 'launder', data: () => { reset('office'); return ov(); }, hint: 'Recht launder.operate' },
      { label: 'Steuerbehörde: Betriebsprüfung', view: 'launder', data: () => { reset('audit'); return ov(); }, hint: 'Recht economy.audit_company' },
    ],
    events: [
      { label: 'Fortschritt: Bücher prüfen', run: () => P.work('Bücher prüfen', 8) },
    ],
    posts: {
      'lnd:closest': () => ({ ok: true, data: 31 }),
    },
    calls: {
      found(f) {
        if (/tolliver/i.test(f.name)) return P.fail('name_taken');
        const fr = fronts.find((x) => x.value === f.front);
        st.company = { id: 20, name: f.name, status: 'active', front: fr ? fr.label : f.front, city: 'Saint Denis', owner: 'Du', created: now, washed: 0, heat: 'unauffällig', pending: [] };
        return P.ok(ov());
      },
      async transfer() { await P.sleep(1500); return P.fail('declined'); },
      dissolve() { return st.company && st.company.pending.length ? P.fail('pending_batches') : (st.company = null, P.ok(ov())); },
      async wash(id, n) {
        await P.sleep(1800);
        if (n > st.wash.have) return P.fail('not_enough_dirty');
        const gross = n * 100;
        const fee = Math.floor(gross * cfg.washFee / 100);
        const tax = Math.floor((gross - fee) * 5 / 100);
        st.wash.have -= n;
        st.wash.charLeft -= gross;
        return P.ok({ payout: gross - fee - tax, matures: now + 3600 * 3, data: ov() });
      },
      async audit(id) {
        await P.sleep(2000);
        const c = st.audit.companies.find((x) => x.id === id);
        c.auditedAt = now;
        const found = id === 12;
        return P.ok({ found, name: c.name, seized: found ? 106875 : 0, fine: found ? 53437 : 0, data: ov() });
      },
    },
  });
})();
