/* Beispieldaten: rm_justice_crime (Ansicht 'court') - alle Namen erfunden */
(() => {
  const P = window.Preview;
  const now = P.now();
  const PEN = {
    theft: { label: 'Diebstahl', fine: [1000, 10000], jail: [0, 15] }, robbery: { label: 'Raub', fine: [5000, 30000], jail: [10, 45] },
    store_robbery: { label: 'Ladenüberfall', fine: [10000, 50000], jail: [20, 60] }, bank_robbery: { label: 'Banküberfall', fine: [25000, 200000], jail: [60, 180] },
    assault: { label: 'Körperverletzung', fine: [2000, 15000], jail: [0, 20] }, homicide: { label: 'Totschlag', fine: [20000, 150000], jail: [60, 240] },
    smuggling: { label: 'Schmuggel', fine: [5000, 50000], jail: [0, 45] }, laundering: { label: 'Geldwäsche', fine: [10000, 200000], jail: [15, 90] },
  };
  const charges = (codes) => codes.map((c) => Object.assign({ code: c }, PEN[c]));
  const STATUS = { filed: 'Anklage erhoben', scheduled: 'Termin angesetzt', closed: 'Abgeschlossen', dismissed: 'Eingestellt' };
  const BAIL = { none: '', set: 'festgesetzt', held: 'hinterlegt', returned: 'zurückgezahlt', forfeit: 'verfallen' };
  const mk = (o) => {
    const c = Object.assign({ courtLabel: 'Bezirksgericht Saint Denis', defender: '', judge: '', hearingAt: 0, present: false, isDefendant: false, isProsecutor: false,
      isDefender: false, summary: '', verdict: null, bail: { status: 'none', amount: 0 } }, o);
    c.statusLabel = STATUS[c.status];
    c.bail.label = BAIL[c.bail.status];
    return c;
  };
  const base = () => ({
    cfg: { minHearing: 10, maxHearingDays: 14, bailMin: 1000, bailMax: 2000000, maxCharges: 8 },
    penal: Object.entries(PEN).map(([code, p]) => ({ code, label: p.label })),
    mine: [
      mk({ id: 41, ref: 'AZ 1899/0041', status: 'scheduled', defendant: 'Ezra Holloway', prosecutor: 'Cornelius Bright', defender: 'Ada Pennington',
        hearingAt: now + 3600 * 2, charges: charges(['store_robbery', 'assault']), bail: { status: 'set', amount: 15000 },
        summary: 'Überfall auf den Gemischtwarenladen Rhodes, ein Verkäufer leicht verletzt. Zwei Zeugen.', isDefendant: true }),
      mk({ id: 33, ref: 'AZ 1899/0033', status: 'closed', defendant: 'Ezra Holloway', prosecutor: 'Cornelius Bright', judge: 'Richterin Opal Vance',
        charges: charges(['theft']), verdict: { lines: [{ label: 'Diebstahl', guilty: true, fine: 4000, jail: 5 }], fine: 4000, jail: 5, judge: 'Richterin Opal Vance' }, isDefendant: true }),
    ],
    cases: [
      mk({ id: 44, ref: 'AZ 1899/0044', status: 'scheduled', defendant: 'Jonah Reeve', prosecutor: 'Cornelius Bright', hearingAt: now + 240, present: true,
        charges: charges(['bank_robbery', 'homicide']), bail: { status: 'held', amount: 250000 }, summary: 'Sprengung des Tresors der Bank von Saint Denis; ein Wachmann getötet.' }),
      mk({ id: 45, ref: 'AZ 1899/0045', status: 'filed', defendant: 'Lottie Kerr', prosecutor: 'Cornelius Bright', charges: charges(['smuggling']),
        summary: 'Vier Kisten Schmuggelware im Wagen, Herkunft Bayou.' }),
      mk({ id: 46, ref: 'AZ 1899/0046', status: 'scheduled', defendant: 'Wade Tolliver', prosecutor: 'Cornelius Bright', defender: 'Ada Pennington',
        hearingAt: now - 1200, present: false, charges: charges(['laundering']), bail: { status: 'held', amount: 50000 },
        summary: 'Waschgeschäfte über die Briefkastenfirma „Tolliver Frachtkontor“.' }),
    ],
    pardons: [{ id: 7, name: 'Abel Doyle', created_at: now - 86400, case_id: 29, reason: 'Habe meine Strafe zur Hälfte abgesessen und arbeite seither auf der Farm meines Bruders.' }],
    myPardon: null,
  });
  let st = base();
  let mode = 'judge';
  const ROLES = {
    citizen: {}, judge: { judge: true, bail: true, clerk: true, pardon: true },
    prosecutor: { prosecute: true }, lawyer: { defend: true },
  };
  const ov = () => Object.assign(P.clone(st), { court: mode === 'away' ? null : { key: 'saint_denis', label: 'Bezirksgericht Saint Denis' }, roles: ROLES[mode === 'away' ? 'citizen' : mode] });
  const find = (id) => st.cases.find((c) => c.id === id) || st.mine.find((c) => c.id === id);
  let nextId = 47;

  P.define({
    title: 'Gericht & Justiz',
    errors: ['no_capability', 'role_conflict', 'self_case', 'too_early', 'defendant_absent', 'amount_exceeds_limit', 'minutes_exceeds_limit', 'signoff_requested'],
    scenes: [
      { label: 'Angeklagter (unterwegs)', view: 'court', data: () => { st = base(); mode = 'away'; return ov(); } },
      { label: 'Angeklagter in der Kanzlei', view: 'court', data: () => { st = base(); mode = 'citizen'; return ov(); } },
      { label: 'Oberrichterin (Akten, Urteil, Gnade)', view: 'court', data: () => { st = base(); mode = 'judge'; return ov(); }, hint: 'justice.judge, justice.bail, justice.pardon' },
      { label: 'Staatsanwalt (Anklage erheben)', view: 'court', data: () => { st = base(); mode = 'prosecutor'; return ov(); }, hint: 'justice.prosecute' },
      { label: 'Anwältin', view: 'court', data: () => { st = base(); mode = 'lawyer'; return ov(); }, hint: 'justice.defend' },
    ],
    events: [
      { label: 'Zündschnur (Banküberfall)', run: () => P.send('fuse', { seconds: 30 }) },
      { label: 'Fortschritt: Ladenkasse ausräumen', run: () => P.work('Kasse ausräumen', 6) },
    ],
    calls: {
      search(q) {
        const all = [{ cid: 'C-1101', name: 'Lottie Kerr' }, { cid: 'C-1102', name: 'Jonah Reeve' }, { cid: 'C-1103', name: 'Josiah Kettle' }];
        return P.ok(all.filter((p) => p.name.toLowerCase().includes(String(q || '').toLowerCase())));
      },
      file(f) {
        st.cases.unshift(mk({ id: nextId, ref: `AZ 1899/00${nextId}`, status: 'filed', defendant: 'Lottie Kerr', prosecutor: 'Cornelius Bright', charges: charges(f.charges), summary: f.summary }));
        nextId += 1;
        return P.ok(ov());
      },
      schedule(id, m) { const c = find(id); c.status = 'scheduled'; c.statusLabel = STATUS.scheduled; c.hearingAt = now + m * 60; return P.ok(ov()); },
      defend(id) { const c = find(id); c.defender = 'Ada Pennington'; return P.ok(ov()); },
      setBail(id, amount) { if (amount > 500000 && mode === 'judge') return P.fail('amount_exceeds_limit'); const c = find(id); c.bail = { status: 'set', amount, label: BAIL.set }; return P.ok(ov()); },
      payBail(id) { const c = find(id); c.bail.status = 'held'; c.bail.label = BAIL.held; return P.ok(ov()); },
      dismiss(id, reason) { const c = find(id); Object.assign(c, { status: 'dismissed', statusLabel: STATUS.dismissed, verdict: { dismissed: true, reason } }); return P.ok(ov()); },
      verdict(id, items) {
        const c = find(id);
        if (!c.present && c.hearingAt > now - 900) return P.fail('defendant_absent');
        let fine = 0; let jail = 0;
        const lines = c.charges.map((x) => { const i = items[x.code] || {}; if (i.guilty) { fine += i.fine; jail += i.jail; } return { label: x.label, guilty: !!i.guilty, fine: i.fine, jail: i.jail }; });
        if (jail > 60) return P.fail('minutes_exceeds_limit');
        Object.assign(c, { status: 'closed', statusLabel: STATUS.closed, judge: 'Richterin Opal Vance', verdict: { lines, fine, jail, judge: 'Richterin Opal Vance', absentia: !c.present } });
        if (c.bail.status === 'held') { c.bail.status = c.present ? 'returned' : 'forfeit'; c.bail.label = BAIL[c.bail.status]; }
        return P.ok(ov());
      },
      pardonRequest() { st.myPardon = { status: 'requested' }; return P.ok(ov()); },
      pardonDecide(id, yes) {
        st.pardons = st.pardons.filter((p) => p.id !== id);
        return yes ? P.fail('signoff_requested') : P.ok(ov());
      },
    },
  });
})();
