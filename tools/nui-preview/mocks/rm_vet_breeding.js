/* Beispieldaten: rm_vet_breeding (Ansichten 'exam' und 'clinic') */
(() => {
  const P = window.Preview;
  const now = P.now();
  const stats = (h, s, sp, a) => ({ health: h, stamina: s, speed: sp, accel: a });
  const records = [
    { created_at: now - 6 * 86400, kind: 'treat', note: 'Kolik behandelt', vet_name: 'Dr. Ellis Monroe' },
    { created_at: now - 3 * 86400, kind: 'bill', note: 'Rechnung Nr. 88 über $25,00', vet_name: 'Dr. Ellis Monroe' },
    { created_at: now - 86400, kind: 'npc_treat', note: 'Entwurmt', vet_name: null },
  ];
  const examVet = () => ({
    netId: 4410, name: 'Rotfuchs', species: 'horse', breedLabel: 'Tennessee Walker', gender: 'mare', stage: 'adult', own: false, isVet: true,
    ownerName: 'Arthur Callahan', ownerSrc: 7, atPractice: true, bond: 81, hunger: 34, clean: 18, stats: stats(48, 50, 51, 49),
    ailments: [
      { key: 'lame', label: 'Lahmt', treat: 'Bein bandagieren', item: 'vet_bandage', itemLabel: 'Bandage', have: 3 },
      { key: 'infection', label: 'Entzündung', treat: 'Wunde desinfizieren', item: 'vet_antiseptic', itemLabel: 'Desinfektion', have: 0 },
    ],
    records, canGeld: false, canBill: true, canBreed: true,
  });
  const examStallion = () => Object.assign(examVet(), { netId: 4420, name: 'Donnerhuf', gender: 'stallion', breedLabel: 'Ungarisches Halbblut',
    stats: stats(66, 64, 58, 57), ailments: [], canGeld: true, canBreed: false, bond: 55, hunger: 80, clean: 70 });
  const examOwner = () => Object.assign(examVet(), { isVet: false, own: true, ailments: examVet().ailments.map((a) => Object.assign({}, a, { have: 0 })) });
  const examDog = () => ({
    netId: 5120, name: 'Rusty', species: 'dog', breedLabel: 'Bluetick Coonhound', gender: 'male', stage: 'adult', isVet: true, ownerName: 'Abigail Hayes', ownerSrc: 12,
    atPractice: false, downed: true, bond: 70, hunger: 45, clean: 60,
    ailments: [{ key: 'knocked_out', label: 'Niedergestreckt', treat: 'Wiederbeleben', item: 'tonic_dog_medicine', itemLabel: 'Hundemedizin', have: 2 }],
    records: [], canBill: true,
  });
  const examPregnant = () => Object.assign(examVet(), { name: 'Black Bess', breedLabel: 'Kentucky Saddler', ailments: [], canBreed: true,
    pregnancy: { sireName: 'Donnerhuf', due: false, dueAt: now + 31 * 3600 } });

  const clinic = {
    practice: { label: 'Tierarztpraxis Valentine' }, cash: 21480,
    bills: [
      { id: 91, reason: 'Behandlung Rotfuchs (Lahmheit)', vet_name: 'Dr. Ellis Monroe', created_at: now - 7200, amount: 2500 },
      { id: 94, reason: 'Deckschein-Beratung', vet_name: 'Dr. Ruth Calder', created_at: now - 1800, amount: 1200 },
    ],
    pregnancies: [
      { id: 12, damName: 'Black Bess', dueAt: now - 3600, due: true },
      { id: 15, damName: 'Salbei', dueAt: now + 40 * 3600, due: false },
    ],
    npc: { available: true, vets: 0, animals: [
      { id: 1188, species: 'horse', name: 'Rotfuchs', label: 'Tennessee Walker', here: true, ailments: [{ label: 'Lahmt' }, { label: 'Kolik' }], fee: 5000 },
      { id: 31, species: 'dog', name: 'Rusty', label: 'Bluetick Coonhound', here: false, ailments: [{ label: 'Wurmbefall' }], fee: 2500 },
    ] },
  };
  const clinicVet = () => Object.assign({}, clinic, {
    npc: { available: false, vets: 2, animals: clinic.npc.animals },
    patients: [
      { id: 1188, name: 'Rotfuchs', status: 'injured', breedLabel: 'Tennessee Walker', ownerName: 'Arthur Callahan', ailments: [
        { key: 'lame', label: 'Lahmt', treat: 'Bein bandagieren', item: 'vet_bandage', itemLabel: 'Bandage', have: 3 },
        { key: 'colic', label: 'Kolik', treat: 'Kolik behandeln', item: 'tonic_horse_medicine', itemLabel: 'Pferdemedizin', have: 0 }] },
      { id: 877, name: 'Donner', status: 'stabled', breedLabel: 'Shire', ownerName: 'Martha Greene', ailments: [
        { key: 'worms', label: 'Wurmbefall', treat: 'Entwurmen', item: 'vet_dewormer', itemLabel: 'Wurmkur', have: 1 }] },
    ],
  });

  const work = async (label, sec) => { await P.sleep(300); await P.progress(label, sec); };

  P.define({
    title: 'Tierarzt & Zucht',
    errors: ['no_capability', 'not_on_duty', 'self_approval', 'insufficient_funds', 'animal_moved', 'declined'],
    scenes: [
      { label: 'Untersuchung (Tierarzt)', view: 'exam', data: examVet },
      { label: 'Hengst (Legen)', view: 'exam', data: examStallion },
      { label: 'Untersuchung (Besitzer)', view: 'exam', data: examOwner },
      { label: 'Hund am Boden', view: 'exam', data: examDog },
      { label: 'Trächtige Stute', view: 'exam', data: examPregnant },
      { label: 'Praxis (Besitzer)', view: 'clinic', data: () => clinic },
      { label: 'Praxis (Tierarzt)', view: 'clinic', data: clinicVet },
    ],
    events: [
      { label: 'Fortschritt: Behandlung', run: () => P.work('Bein bandagieren', 6) },
      { label: 'Fortschritt: Hengst legen', run: () => P.work('Hengst legen', 6) },
    ],
    calls: {
      async treat(netId, key) { await work(key === 'lame' ? 'Bein bandagieren' : 'Behandlung', 4); return P.ok(true); },
      async geld() { await P.sleep(1200); await work('Hengst legen', 4); return P.ok(true); },
      async bill(src, amount, reason) {
        if (!amount || amount < 100) return P.fail('invalid_amount');
        if (amount > 10000) return P.fail('amount_exceeds_limit');
        await P.sleep(1500);
        return P.ok({ id: 97, paid: amount <= 2500, reason });
      },
      breedCandidates() {
        return P.ok({
          mare: { netId: 4410, name: 'Rotfuchs', breedLabel: 'Tennessee Walker', stats: stats(48, 50, 51, 49) },
          maxStudFee: 200000, certifyFee: 3000,
          stallions: [
            { netId: 4420, name: 'Donnerhuf', breedLabel: 'Ungarisches Halbblut', stats: stats(66, 64, 58, 57), ok: true },
            { netId: 4425, name: 'Sturmlauf', breedLabel: 'Nokota', stats: stats(62, 61, 57, 60), ok: true, sameOwner: true },
            { netId: 4431, name: 'Kiesel', breedLabel: 'Mustang', stats: stats(61, 66, 58, 60), ok: false, why: 'stallion_cooldown' },
            { netId: 4440, name: 'Fohlen von Salbei', breedLabel: 'Appaloosa', stats: stats(40, 42, 44, 41), ok: false, why: 'too_young' },
          ],
        });
      },
      async certify() { await P.sleep(1500); await work('Deckakt beurkunden', 4); return P.ok(true); },
      billPay(id) {
        const b = clinic.bills.find((x) => x.id === id);
        if (clinic.cash < b.amount) return P.fail('insufficient_funds');
        clinic.cash -= b.amount; clinic.bills = clinic.bills.filter((x) => x.id !== id); return P.ok(clinic);
      },
      claimFoal(id) { clinic.pregnancies = clinic.pregnancies.filter((p) => p.id !== id); return P.ok(clinic); },
      async npcTreat(species, id) {
        const a = clinic.npc.animals.find((x) => x.id === id);
        await work('Praxis-Tierarzt behandelt', 4);
        clinic.cash -= a.fee; clinic.npc.animals = clinic.npc.animals.filter((x) => x.id !== id);
        return P.ok(true);
      },
      async treatStabled(id, key) { await work('Stall-Patient: ' + key, 4); return P.ok(true); },
    },
    posts: {
      'vet:hide': () => ({ ok: true }),
    },
  });
})();
