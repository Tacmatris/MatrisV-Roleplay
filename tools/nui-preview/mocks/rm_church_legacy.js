/* Beispieldaten: rm_church_legacy (Ansichten 'desk', 'grave') - alle Namen erfunden */
(() => {
  const P = window.Preview;
  const now = P.now();
  const D = 86400;
  const limits = { maxHeirs: 6, textMax: 1200, wishMax: 200, fee: 500, waitHours: 48, claimDays: 60, marriageFee: 2000, divorceFee: 3000, unilateral: true,
    donationMin: 100, donationMax: 500000, epitaphMax: 120, flowerHours: 12 };
  const valid = { id: 18, heirs: [{ name: 'Clara Hollis', share: 60 }, { name: 'Benjamin Hollis', share: 40 }], boxHeir: 'Clara Hollis', houseHeir: 'Benjamin Hollis',
    wish: 'Unter der alten Eiche, mit einem Lied von der Gemeinde.', certifiedBy: 'Pfarrer Ezekiel Moore', certifiedAt: now - 20 * D, serial: 'TS-4F21-88A0',
    text: 'Meiner Tochter Clara vermache ich die Taschenuhr meines Vaters. Mein Sohn Benjamin soll das Haus am Fluss erhalten und für seine Schwester ein Zimmer bereithalten.' };
  const desk = (o) => Object.assign({
    desk: 'valentine_church', label: 'Kirche Valentine', now, cash: 1850, deceased: false, limits, valid, draft: null,
    depot: { locked: false, maxStacks: 10, cash: 12000, items: [{ index: 1, count: 1, label: 'Taschenuhr (Gold)' }, { index: 2, count: 3, label: 'Silberbarren' }] },
    inventory: [{ slot: 2, count: 4, label: 'Goldnugget', allowed: true }, { slot: 6, count: 1, label: 'Familienbibel', allowed: true }, { slot: 9, count: 1, label: 'Revolver', allowed: false }],
    claims: [{ id: 5, from: 'Augustus Wren', items: '1x Taschenmesser, 2x Bibel', cash: 450, untilAt: now + 41 * D }],
    marriage: { partner: 'Ruth Hollis', since: now - 300 * D },
    shop: [{ item: 'provision_coffin', label: 'Sarg', price: 2500 }, { item: 'provision_flower_bouquet', label: 'Blumenstrauß', price: 150 }],
    can: { marry: false, divorce: false, execute: false }, official: null,
  }, o || {});
  const nearby = [{ id: 14, name: 'Ezekiel Moore' }, { id: 21, name: 'Hannah Brandt' }, { id: 22, name: 'Walter Reese' }];
  const clergy = () => desk({ can: { marry: true, divorce: true, execute: false },
    official: { estates: [{ cid: 'C-77', name: 'Augustus Wren', declaredAt: now - 3 * D, testament: true, spouse: false, manualAt: now - D, ready: true, status: 'declared' },
      { cid: 'C-81', name: 'Josiah Merrick', declaredAt: now - D / 2, testament: false, spouse: true, manualAt: now + 36 * 3600, ready: false, status: 'declared' }],
    unburied: [{ cid: 'C-81', name: 'Josiah Merrick', declaredAt: now - D / 2 }] } });
  const notary = () => Object.assign(clergy(), { can: { marry: false, divorce: true, execute: true }, label: 'Notariat Saint Denis', desk: 'saint_denis_notary', shop: [] });
  const graveFull = () => ({ plot: 'v2', cemetery: 'Friedhof Valentine', now, limits, flowerItem: 'Blumenstrauß', hasFlowers: true,
    grave: { name: 'Augustus Wren', died: now - 3 * D, buried: now - 2 * D, by: 'Pfarrer Ezekiel Moore', epitaph: 'Er pflanzte Bäume, deren Schatten er nie sah.', flowers: 4, canFlower: true } });
  const graveFree = () => ({ plot: 'v5', cemetery: 'Friedhof Valentine', now, limits, flowerItem: 'Blumenstrauß', hasFlowers: false, grave: null,
    funeral: { coffin: true, coffinItem: 'Sarg', unburied: [{ cid: 'C-81', name: 'Josiah Merrick', declaredAt: now - D / 2 }] } });

  P.define({
    title: 'Kirche & Nachlass',
    errors: ['shares_not_100', 'heir_as_witness', 'need_clergy', 'same_player', 'already_married', 'no_recorded_death', 'too_early', 'plot_taken', 'flower_cooldown', 'depot_changed'],
    scenes: [
      { label: 'Kirche: Bürger (Testament gültig)', view: 'desk', data: () => desk(), hint: 'Anteile müssen 100 % ergeben; Erben per Anwesenheit oder Kontonummer' },
      { label: 'Kirche: Entwurf beglaubigen', view: 'desk', data: () => desk({ valid: null, draft: Object.assign({}, valid, { id: 19, certifiedBy: null, serial: null }) }),
        hint: 'Notar oder zwei Zeugen (einer Geistlicher); alle werden gefragt' },
      { label: 'Kirche: Pfarrer (Trauung, Amt)', view: 'desk', data: () => clergy(), hint: 'church.marry, church.funeral; Trauung mit Zustimmung beider' },
      { label: 'Notariat: Nachlass eröffnen', view: 'desk', data: () => notary(), hint: 'justice.testament_certify; Fortschritt je Schritt, kein Doppel-Erbe' },
      { label: 'Verstorbener Charakter', view: 'desk', data: () => desk({ deceased: true, depot: { locked: true, maxStacks: 10, cash: 12000, items: [] } }) },
      { label: 'Grab mit Grabstein', view: 'grave', data: () => graveFull() },
      { label: 'Freie Grabstelle (Beisetzung)', view: 'grave', data: () => graveFree() },
    ],
    events: [],
    calls: {
      dNearby() { return P.ok(nearby); },
      tSave() { return P.ok({ view: desk({ draft: Object.assign({}, valid, { id: 19, certifiedBy: null, serial: null }) }), result: { label: 'Entwurf gespeichert' } }); },
      tDiscard() { return P.ok({ view: desk(), result: { label: 'Entwurf verworfen' } }); },
      tNotary() { return P.ok({ view: desk(), result: { label: 'Testament beglaubigt – Abschrift erhalten' } }); },
      tWitness() { return P.fail('need_clergy'); },
      tRevoke() { return P.ok({ view: desk({ valid: null }), result: { label: 'Testament widerrufen' } }); },
      pDeposit() { return P.ok({ view: desk(), result: { label: 'Eingelegt' } }); },
      pWithdraw() { return P.ok({ view: desk(), result: { label: 'Entnommen' } }); },
      cCollect() { return P.ok({ view: desk({ claims: [] }), result: { label: 'Erbstücke abgeholt' } }); },
      sBuy() { return P.ok({ view: desk({ cash: 1700 }), result: { label: 'Gekauft' } }); },
      sDonate() { return P.ok({ view: desk({ cash: 1350 }), result: { label: 'Vergelt’s Gott!' } }); },
      mMarry() { return P.ok({ view: clergy(), result: { label: 'Getraut – Urkunden ausgestellt' } }); },
      mDivorce() { return P.ok({ view: clergy(), result: { label: 'Geschieden' } }); },
      xExecute() { return P.ok({ view: notary(), result: { label: 'Nachlass verteilt' } }); },
      gFlower() { return P.ok({ view: Object.assign(graveFull(), { grave: Object.assign(graveFull().grave, { flowers: 5, canFlower: false }) }), result: { label: 'Blumen niedergelegt' } }); },
      gBury() { return P.ok({ view: Object.assign(graveFull(), { plot: 'v5', grave: Object.assign(graveFull().grave, { name: 'Josiah Merrick', flowers: 0, epitaph: 'Ruhe in Frieden' }) }), result: { label: 'Beigesetzt' } }); },
    },
  });
})();
