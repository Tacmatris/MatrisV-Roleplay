/* Beispieldaten: rm_companions (Ansicht 'kennel') */
(() => {
  const P = window.Preview;
  const now = P.now();
  const unlockAt = { follow: 0, sit: 10, stay: 25, guard: 50 };
  const unlocked = (o) => Object.fromEntries(Object.entries(unlockAt).map(([k, v]) => [k, o >= v]));
  const AIL = { knocked_out: 'Bewusstlos', sick: 'Krank', worms: 'Wurmbefall', infection: 'Entzündung' };
  const dog = (o) => Object.assign({ stage: 'adult', here: true, kennelLabel: 'Hundezwinger Valentine', papers: true, ailments: [] }, o, {
    ailmentLabels: (o.ailments || []).map((k) => ({ label: AIL[k] })), unlocked: unlocked(o.obedience),
  });
  const st = {
    kennel: { key: 'valentine', label: 'Hundezwinger Valentine' }, cash: 9620,
    info: { maxDogs: 2, nameMin: 2, nameMax: 20, papersFee: 300, recoveryFee: 800, buybackLeft: 4200, p2pMax: 100000, unlock: unlockAt },
    dogs: [
      dog({ id: 31, name: 'Rusty', breedLabel: 'Bluetick Coonhound', genderLabel: 'Rüde', status: 'kennel', bond: 74, obedience: 38, hunger: 66, clean: 52,
        value: 4760, buyback: 1904 }),
      dog({ id: 36, name: 'Daisy', breedLabel: 'Collie', genderLabel: 'Hündin', stage: 'puppy', status: 'injured', here: false, kennelLabel: 'Hundezwinger Blackwater',
        bond: 30, obedience: 6, hunger: 15, clean: 20, ailments: ['knocked_out', 'worms'], value: 1620, buyback: 648, tooNew: true,
        recoverReady: false, recoverAt: now + 80 * 60, papers: false }),
    ],
    catalog: [
      { key: 'street', label: 'Straßenhund', price: 800, learn: 0.9 }, { key: 'poodle', label: 'Pudel', price: 2800, learn: 1.2 },
      { key: 'collie', label: 'Collie', price: 3000, learn: 1.2 }, { key: 'hound', label: 'Jagdhund', price: 3200, learn: 1.0 },
      { key: 'aussie', label: 'Australian Shepherd', price: 3500, learn: 1.15 }, { key: 'lab', label: 'Labrador', price: 3600, learn: 1.1 },
      { key: 'coonhound', label: 'Bluetick Coonhound', price: 4000, learn: 1.0 }, { key: 'husky', label: 'Husky', price: 5000, learn: 0.85 },
    ],
    k9: { mine: false, entries: [
      { label: 'Spürhund', job: 'sheriff', model: 'A_C_DogBluetickCoonhound_01', out: 0, maxOut: 1 },
      { label: 'Spürhund', job: 'marshal', model: 'A_C_DogHound_01', out: 1, maxOut: 1 },
    ] },
  };
  let nextId = 40;
  let showK9 = false;
  const ov = () => P.ok(Object.assign({}, st, { k9: showK9 ? st.k9 : null }));
  const find = (id) => st.dogs.find((d) => d.id === id);
  const validName = (n) => typeof n === 'string' && n.length >= 2 && n.length <= 20 && /^[\p{L}\d .'-]+$/u.test(n);

  P.define({
    title: 'Hundezwinger',
    errors: ['dog_limit', 'insufficient_funds', 'no_capability', 'not_at_kennel', 'daily_cap', 'k9_already_out'],
    scenes: [
      { label: 'Zwinger (mit Hunden)', view: 'kennel', data: () => { showK9 = false; return ov().data; } },
      { label: 'Zwinger (Deputy mit K9)', view: 'kennel', data: () => { showK9 = true; return ov().data; }, hint: 'Reiter „Spürhund“ nur mit law.k9 im Dienst' },
      { label: 'Zwinger (ohne Hund)', view: 'kennel', data: () => { showK9 = false; return Object.assign({}, st, { dogs: [], k9: null }); } },
    ],
    events: [
      { label: 'Fortschritt: Ausbildung', run: () => P.work('Ausbildung: Sitz', 6) },
    ],
    calls: {
      retrieve(id) { const d = find(id); d.status = 'out'; return P.ok(true); },
      store() { st.dogs.forEach((d) => { if (d.status === 'out') d.status = 'kennel'; }); return ov(); },
      recover(id) { const d = find(id); d.status = 'kennel'; d.ailments = []; d.ailmentLabels = []; st.cash -= st.info.recoveryFee; return ov(); },
      rename(id, n) { if (!validName(n)) return P.fail('invalid_name'); find(id).name = n; return ov(); },
      papers(id) { if (st.cash < st.info.papersFee) return P.fail('insufficient_funds'); st.cash -= st.info.papersFee; find(id).papers = true; return ov(); },
      sellNpc(id) { const d = find(id); st.cash += d.buyback; st.info.buybackLeft -= d.buyback; st.dogs = st.dogs.filter((x) => x.id !== id); return ov(); },
      async sellPlayer(id, target, price) {
        if (!target) return P.fail('invalid_target');
        await P.sleep(1400);
        st.cash += price - Math.floor(price * 0.05); st.dogs = st.dogs.filter((x) => x.id !== id); return ov();
      },
      buy(key, gender, name) {
        const b = st.catalog.find((x) => x.key === key);
        if (!validName(name)) return P.fail('invalid_name');
        if (st.dogs.length >= st.info.maxDogs) return P.fail('dog_limit');
        const tax = Math.floor(b.price * 0.05);
        if (st.cash < b.price + tax) return P.fail('insufficient_funds');
        st.cash -= b.price + tax;
        st.dogs.push(dog({ id: nextId++, name, breedLabel: b.label, genderLabel: gender === 'male' ? 'Rüde' : 'Hündin', status: 'kennel',
          bond: 0, obedience: 0, hunger: 100, clean: 100, value: b.price, buyback: Math.floor(b.price * 0.4), tooNew: true }));
        return ov();
      },
      k9Out(job, model) { const e = st.k9.entries.find((x) => x.job === job && x.model === model); e.out += 1; st.k9.mine = true; return P.ok(true); },
      k9Return() { st.k9.entries.forEach((e) => { if (e.job === 'sheriff') e.out = 0; }); st.k9.mine = false; return P.ok(true); },
      open() { return ov(); },
    },
  });
})();
