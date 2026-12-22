/* Beispieldaten: rm_smuggler_tunnels (Ansichten 'book', 'entrance', 'dealer') - alle Namen erfunden, keine Koordinaten */
(() => {
  const P = window.Preview;
  const now = P.now();
  const materials = [{ item: 'provision_wood_plank', count: 10, label: 'Holzbrett' }, { item: 'provision_stone', count: 6, label: 'Stein' }, { item: 'provision_rope', count: 2, label: 'Seil' }];
  const T = (o) => Object.assign({ owner: 'Die Krähen', usable: true }, o);
  const gangBook = () => ({ isLaw: false, materials, tunnels: [
    T({ id: 'rhodes_cellar', label: 'Weinkeller unter Rhodes', region: 'Scarlett Meadows', status: 'hidden', statusLabel: 'verborgen', condition: 74, role: 'builder', canKeys: true }),
    T({ id: 'valentine_mine', label: 'Alter Stollen bei Valentine', region: 'Heartlands', status: 'discovered', statusLabel: 'entdeckt', condition: 31, role: 'builder', canKeys: true }),
    T({ id: 'blackwater_culvert', label: 'Durchlass bei Blackwater', region: 'Great Plains', status: 'collapsed', statusLabel: 'eingestuerzt', condition: 0, role: 'builder',
      owner: null, usable: false, canKeys: false }),
  ] });
  const lawBook = () => ({ isLaw: true, materials, tunnels: [
    T({ id: 'valentine_mine', label: 'Alter Stollen bei Valentine', region: 'Heartlands', status: 'discovered', statusLabel: 'entdeckt', condition: 31, role: 'law' }),
    T({ id: 'saint_denis_sewer', label: 'Abwasserkanal Saint Denis', region: 'Bayou Nwa', status: 'sealed', statusLabel: 'versiegelt', condition: 88, role: 'law',
      owner: 'Lemoyne-Rebellen', usable: false }),
  ] });
  let book = gangBook();
  const entrance = (role) => {
    if (role === 'law') return { id: 'valentine_mine', label: 'Alter Stollen bei Valentine', region: 'Heartlands', status: 'discovered', statusLabel: 'entdeckt', condition: 31,
      owner: 'Die Krähen', role: 'law', side: 'a', materials, actions: { travel: false, repair: false, seal: true } };
    if (role === 'claim') return { id: 'blackwater_culvert', label: 'Durchlass bei Blackwater', region: 'Great Plains', status: 'collapsed', statusLabel: 'eingestuerzt', condition: 0,
      owner: null, role: 'builder', side: 'b', materials, actions: { travel: false, repair: true, seal: false } };
    return { id: 'rhodes_cellar', label: 'Weinkeller unter Rhodes', region: 'Scarlett Meadows', status: 'hidden', statusLabel: 'verborgen', condition: 74, owner: 'Die Krähen',
      role: role === 'key' ? 'key' : 'builder', side: 'a', materials, actions: { travel: true, repair: role !== 'key', seal: false } };
  };
  const dealer = (kind) => (kind === 'buyer'
    ? { buyer: { id: 'annesburg', label: 'Kohlenhändler in Annesburg', payout: 260 }, supplier: null, run: { crates: 3, startedAt: now - 14 * 60, usedTunnel: true },
      maxCrates: 4, minMinutes: 6, expireMinutes: 120, now, dirty: 85, crates: 3 }
    : { supplier: { id: 'bayou', label: 'Fischerhütte im Bayou', price: 120 }, buyer: null, run: null, maxCrates: 4, minMinutes: 6, expireMinutes: 120, now, dirty: 610, crates: 0 });

  P.define({
    title: 'Schmuggler-Tunnel',
    errors: ['no_access', 'not_usable', 'need_materials', 'not_your_tunnel', 'sealed_recently', 'cooldown', 'not_enough_rivals', 'too_fast', 'run_expired', 'run_open'],
    scenes: [
      { label: 'Tunnelbuch (Bande)', view: 'book', data: () => { book = gangBook(); return P.clone(book); }, hint: 'smuggle.tunnel_build; Eingänge nennt der Server nur Berechtigten' },
      { label: 'Tunnelbuch (Sheriff)', view: 'book', data: () => { book = lawBook(); return P.clone(book); }, hint: 'law.tunnel_seal' },
      { label: 'Eingang: eigener Tunnel', view: 'entrance', data: () => entrance('builder') },
      { label: 'Eingang: mit Schlüssel', view: 'entrance', data: () => entrance('key') },
      { label: 'Eingang: herrenlos, freilegen', view: 'entrance', data: () => entrance('claim') },
      { label: 'Eingang: Gesetz versiegelt', view: 'entrance', data: () => entrance('law') },
      { label: 'Händler: Kisten kaufen', view: 'dealer', data: () => dealer('supplier') },
      { label: 'Abnehmer: Ladung verkaufen', view: 'dealer', data: () => dealer('buyer') },
    ],
    events: [
      { label: 'Fortschritt: Durch den Tunnel', run: () => P.progress('Durch den Tunnel', 6) },
      { label: 'Fortschritt: Gelände absuchen', run: () => P.progress('Gelände absuchen', 6) },
    ],
    posts: {
      'tn:act': async (body) => {
        P.closeView();
        const labels = { travel: 'Durch den Tunnel', repair: 'Tunnel abstützen', seal: 'Tunnel versiegeln' };
        await P.progress(labels[body.action] || 'Arbeit', 5);
        return { ok: true };
      },
    },
    calls: {
      issueKey() { return P.ok(true); },
      revokeKeys() { return P.ok(true); },
      buy(n) { if (n * 120 > 610) return P.fail('not_enough_dirty'); return P.ok({ crates: n }); },
      sell() { return P.ok({ crates: 3, dollars: 780 }); },
    },
  });
})();
