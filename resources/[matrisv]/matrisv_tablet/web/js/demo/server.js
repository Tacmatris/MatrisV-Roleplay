/* Nur für die Vorschau im Browser: antwortet wie die Module in server/. Jede Funktion bekommt die Daten
   der Anfrage und gibt zurück, was der Server zurückgäbe. Ohne Rückgabe gilt die Aktion als geglückt. */
(() => {
  if (T.inGame) return;
  const D = T.data, now = () => Date.now(), uid = () => T.uid(), cut = (l, id) => { const i = l.findIndex(x => String(x.id) === String(id)); if (i >= 0) l.splice(i, 1); }, push = () => setTimeout(() => T.emit('data')), fail = message => ({ ok: false, message });
  const near = id => D.nearby.find(x => x.id === +id) || { name: 'Unbekannt' }, by = (l, id) => l.find(x => String(x.id) === String(id)), me = () => D.profile.name;
  const book = (who, amount) => { D.profile.accounts.bank += amount; D.finance.tx.unshift({ who, amount, date: now() }); return D.profile.accounts.bank; };
  const firm = (who, what, amount) => { D.business.balance += amount; D.business.log.unshift({ who, what, amount, date: now() }); };
  const img = p => { const x = by(D.photos, p); return x ? { img: x.img, scene: x.scene, t: x.t } : {}; };
  const person = id => { const p = by(T.demoPeople, id); return p && { ...p, records: D.profile.job.kind === 'ambulance' ? p.treats : p.records, evidence: ((l) => l.length ? l.map(evShort) : null)(T.demoEvidence.filter(e => e.who === p.id)) }; };
  const note = (id, what, info) => { const p = by(T.demoPeople, id); (D.profile.job.kind === 'ambulance' ? p.treats : p.records).unshift({ id: uid(), what, info, by: me(), date: now() }); return { person: person(id) }; };
  T.demoSay = (room, name, text) => { const m = { id: uid(), name, text, date: now() }; (T.demoChat[room] = T.demoChat[room] || []).push(m); T.emit('message', { room, m }); T.notify({ app: 'chat', icon: 'chat-circle', color: '#1c7a3c', title: name, text, param: { sel: room } }); };
  const help = () => { // Die Helferin fährt auf dich zu
    const j = D.rescue.job; if (!j) return; const u = D.rescue.units.find(x => x.type === (j.type === 'tow' ? 'mechanic' : j.type)) || D.rescue.units[0]; j.unit = { ...u }; T.emit('rescue');
    T.notify({ app: 'rescue', icon: 'truck', color: '#a9730f', title: `${u.name} ist unterwegs`, text: u.firm }); let n = 0; const step = [(D.me[0] - u.x) / 40, (D.me[1] - u.y) / 40];
    const tm = setInterval(() => { if (D.rescue.job !== j) return clearInterval(tm); j.unit.x += step[0]; j.unit.y += step[1]; if (++n === 40) { j.done = true; clearInterval(tm); T.notify({ app: 'rescue', icon: 'check-circle', color: '#13803f', title: 'Hilfe ist da', text: u.name }); } T.emit('rescue'); }, 900);
  };

  // Beweise in der Form, die server/modules/evidence.lua liefert
  const evShort = ({ lines, hits, who, caseId, ...e }) => { const k = by(T.demoCases, caseId); return { ...e, case: k && { id: k.id, no: k.no, title: k.title } }; };
  const evItem = id => { const e = by(T.demoEvidence, id), p = by(T.demoPeople, e.who); return { ...evShort(e), lines: e.lines, hits: e.hits.map(i => evShort(by(T.demoEvidence, i))), persons: p ? [{ id: p.id, name: p.name }] : [] }; };
  const evCase = id => ({ ...by(T.demoCases, id), evidence: T.demoEvidence.filter(e => e.caseId === String(id)).map(evShort) });

  T.demo = {
    'bank:lookup': p => { const r = D.bank.recent.find(x => x.account === p.account.replace(/\s/g, '').toUpperCase()); return r ? { name: r.name } : fail('Dieses Konto gibt es nicht.'); },
    'bank:transfer': p => { const name = p.account ? D.bank.recent.find(x => x.account === p.account.replace(/\s/g, '').toUpperCase()).name : near(p.target).name; return { bank: book(name + (p.why ? `, ${p.why}` : ''), -p.amount), name }; },
    'bills:pay': p => { const b = by(D.bills, p.id); return { bank: book(b.from, -b.amount) }; }, 'fines:pay': p => ({ bank: book('Bußgeld', -by(D.traffic.fines, p.id).amount) }),
    'offers:answer': p => { cut(D.offers, p.id); const q = by(D.mdt.quotes, p.id); if (q) q.state = p.yes ? 'Angenommen' : 'Abgelehnt'; },
    'loan:take': p => { const k = D.finance.credit, total = Math.round(p.amount * (1 + k.interest / 100)); D.finance.loans = [{ id: uid(), name: `Kredit über ${T.money(p.amount)}`, rest: total, total, rate: Math.ceil(total / k.instalments), left: k.instalments, due: now() + k.hours * 36e5 }]; book('Kredit', p.amount); push(); },
    'loan:repay': () => { const l = D.finance.loans[0]; if (l.rest > D.profile.accounts.bank) return fail('Auf deinem Konto ist nicht genug Geld.'); book('Kredit abgelöst', -l.rest); D.finance.loans = []; push(); },
    'market:trade': p => { const M = D.market, a = M.get(p.id), sum = p.qty * a.price, h = M.portfolio[a.id]; if (p.side === 'buy') { const cost = Math.ceil(sum * 1.01); if (cost > D.profile.accounts.bank) return fail('Auf deinem Konto ist nicht genug Geld.'); book(`Kauf ${a.name}`, -cost); const q = (h?.qty || 0) + p.qty; M.portfolio[a.id] = { qty: q, avg: ((h?.qty || 0) * (h?.avg || 0) + cost) / q }; push(); return { sum: cost }; } if (!h || h.qty < p.qty - .001) return fail('So viele Anteile besitzt du nicht.'); h.qty = Math.round((h.qty - p.qty) * 10) / 10; if (h.qty <= 0) delete M.portfolio[a.id]; const got = Math.floor(sum * .99); book(`Verkauf ${a.name}`, got); push(); return { sum: got }; },
    'market:alarm': () => ({ id: uid() }),

    'mail:send': p => { const f = p.file && by(D.files, p.file); D.mails.push({ id: uid(), box: 'out', from: me(), addr: D.profile.mail, to: p.to, subject: p.subject, body: p.body, date: now(), read: true, files: f ? [f.name] : [] }); push(); },
    'mail:keep': p => { const name = by(D.mails, p.id).files[p.index - 1], id = uid(); D.files.unshift({ id, name, kind: 'pdf', size: '64 KB', folder: 'Dokumente', date: now(), text: 'Anhang aus einer Mail.' }); return { id }; },
    'files:add': p => { const id = uid(); D.files.unshift({ id, name: p.name, url: p.url, kind: 'link', size: 'Link', folder: p.folder, date: now() }); return { id }; }, 'files:write': p => { const id = uid(); D.files.unshift({ id, name: p.name, text: p.text, kind: 'text', size: '1 KB', folder: p.folder, date: now() }); return { id }; },
    'files:photo': p => { const x = by(D.photos, p.id); D.files.unshift({ id: uid(), name: x.name, kind: 'image', size: '180 KB', folder: 'Beweise', date: now(), ...img(p.id) }); }, 'files:attach': p => { const f = by(D.files, p.file); by(T.demoPeople, p.person).files.unshift({ name: f.name, text: f.text, url: f.url, img: f.img, scene: f.scene, t: f.t, by: me(), date: now() }); },
    'photos:save': p => { D.photos.unshift({ id: uid(), name: p.name, album: p.album, img: p.img, date: now() }); push(); },
    'cameras:add': p => { D.cameras.push({ id: uid(), name: p.name, group: 'Meine Kameras', scene: 'street', info: p.team ? 'Für das Team' : 'Nur für dich', x: D.me[0], y: D.me[1], mine: true }); push(); }, 'cameras:remove': p => { cut(D.cameras, p.id); push(); },
    'calendar:save': p => { D.calendar = D.calendar.filter(k => k.id !== p.id); const id = p.id || uid(), { where, ...k } = p; D.calendar.push({ ...k, id, place: where }); return { id }; },

    'business:setGrade': p => { const s = by(D.business.staff, p.id); s.grade = p.grade; firm(me(), `Rang geändert: ${s.name}`, 0); push(); }, 'business:fire': p => { firm(me(), `${by(D.business.staff, p.id).name} gekündigt`, 0); cut(D.business.staff, p.id); push(); },
    'business:hire': p => { const n = near(p.target).name; D.business.staff.push({ id: uid(), name: n, grade: 0, online: true, duty: false, hours: 0 }); firm(me(), `${n} eingestellt`, 0); push(); }, 'business:deposit': p => { book('Einzahlung Firmenkasse', -p.amount); firm(me(), p.why, p.amount); push(); }, 'business:withdraw': p => { book('Auszahlung Firmenkasse', p.amount); firm(me(), p.why, -p.amount); push(); },
    'logistics:order': p => { const s = by(D.logistics.stock, p.item), sum = s.price * p.qty; if (sum > D.business.balance) return fail('In der Firmenkasse ist nicht genug Geld.'); s.coming += p.qty; firm(me(), `Bestellung ${p.qty} × ${s.name}`, -sum); D.logistics.orders.unshift({ id: `B-${1043 + D.logistics.orders.length}`, item: s.name, qty: p.qty, state: 0, eta: 15 }); push(); },
    'logistics:move': p => { by(D.logistics.stock, p.item).qty += p.out ? -p.qty : p.qty; push(); },

    'mdt:search': p => { const q = p.q.toLowerCase(); return { people: T.demoPeople.filter(x => (x.name + x.no + x.cars.join()).toLowerCase().includes(q)) }; }, 'mdt:person': p => ({ person: person(p.id) }), 'mdt:record': p => note(p.id, p.what, p.info),
    'mdt:unrecord': p => { const x = by(T.demoPeople, p.person); cut(x.records, p.id); cut(x.treats, p.id); return { person: person(p.person) }; }, 'mdt:medical': p => { by(T.demoPeople, p.id).med = { blood: p.blood, allergy: p.allergy }; return { person: person(p.id) }; },
    'mdt:evidence': p => { const q = p.q.toLowerCase(); return { list: T.demoEvidence.filter(e => [e.no, e.title, e.label, e.place, e.officer, ...e.lines].join(' ').toLowerCase().includes(q)).map(evShort) }; }, 'mdt:evidenceItem': p => ({ item: evItem(p.id) }), 'mdt:evidenceCase': p => { by(T.demoEvidence, p.id).caseId = p.case; return { item: evItem(p.id) }; },
    'mdt:cases': () => ({ list: T.demoCases.map(k => ({ ...k, count: evCase(k.id).evidence.length })) }), 'mdt:case': p => ({ case: evCase(p.id) }),
    'mdt:caseSave': p => { let k = p.id && by(T.demoCases, p.id); if (!k) { const n = T.demoCases.length + 1; T.demoCases.unshift(k = { id: String(n), no: 'F-' + String(n).padStart(4, '0'), officer: me(), date: now() }); } Object.assign(k, { title: p.title, note: p.note, closed: p.closed }); return { case: evCase(k.id) }; },
    'mdt:take': p => { const d = by(D.dispatch, p.id); d.mine = true; d.units.push(me()); T.emit('dispatch'); }, 'mdt:leave': p => { const d = by(D.dispatch, p.id); d.mine = false; d.units = d.units.filter(u => u !== me()); T.emit('dispatch'); }, 'mdt:finish': p => { cut(D.dispatch, p.id); T.emit('dispatch'); },
    'mdt:wanted': p => { D.mdt.wanted.unshift({ ...p, id: uid(), seen: 'Unbekannt', by: me(), date: now() }); push(); }, 'mdt:unwanted': p => { cut(D.mdt.wanted, p.id); push(); }, 'mdt:objection': p => { cut(D.mdt.objections, p.id); push(); },
    'mdt:fine': p => { const l = p.fines.map(i => D.mdt.fines[i]), sum = l.reduce((s, f) => s + f[1], 0), what = l.map(f => f[0]).join(', '); by(T.demoPeople, p.person)?.records.unshift({ id: uid(), what, info: `Bußgeld ${T.money(sum)}`, by: me(), date: now() }); D.mdt.issued.unshift({ id: uid(), who: by(T.demoPeople, p.person)?.name, what, sum, date: now() }); push(); return { sum }; },
    'mdt:quote': p => { const id = uid(); D.mdt.quotes.unshift({ id, no: `KV-${117 + D.mdt.quotes.length}`, customer: p.target ? near(p.target).name : 'Halter des Fahrzeugs', plate: p.plate.toUpperCase(), items: p.items, sum: p.items.reduce((s, i) => s + i[1], 0), state: 'Offen', date: now() }); return { id }; }, 'mdt:invoice': p => { by(D.mdt.quotes, p.id).state = 'Berechnet'; push(); },
    'rescue:request': p => { D.rescue.job = { type: p.type, unit: null }; T.emit('rescue'); setTimeout(help, 2500); }, 'rescue:end': () => { D.rescue.job = null; T.emit('rescue'); },
    'traffic:report': p => { D.traffic.jams.unshift({ id: uid(), road: p.road, state: p.state, x: D.me[0], y: D.me[1], r: p.radius, date: now(), mine: true }); push(); }, 'traffic:clear': p => { cut(D.traffic.jams, p.id); push(); },

    'news:publish': p => { const id = uid(), br = p.cat === 'Eilmeldung'; D.news.unshift({ id, title: p.title, cat: p.cat, body: p.body, author: me(), date: now(), breaking: br, mine: true, ...img(p.photo) }); if (br) T.notify({ app: 'news', icon: 'megaphone', color: '#c62832', title: 'Weazel News Eilmeldung', text: p.title, param: { sel: id } }); T.emit('news'); },
    'news:delete': p => { cut(D.news, p.id); push(); }, 'news:live': p => { if (p.url && !/^https:\/\//.test(p.url)) return fail('Der Link muss mit https:// beginnen.'); D.newsroom.live = p.url ? { url: p.url, title: p.title, by: me() } : null; T.emit('news'); },
    'ads:create': p => { const id = uid(); D.ads.unshift({ id, name: p.cat === 'jobs' && D.profile.job.boss ? D.profile.job.label : me(), cat: p.cat, title: p.title, text: p.text, price: p.price, date: now(), addr: D.profile.mail, own: true, mine: true, ...img(p.photo) }); return { id }; }, 'ads:delete': p => cut(D.ads, p.id),
    'chat:open': p => { T.demoRoom = p.room; return { messages: [...(T.demoChat[p.room] || [])] }; }, 'chat:remove': p => cut(D.chat, p.room),
    'chat:send': p => { const id = uid(); (T.demoChat[p.room] = T.demoChat[p.room] || []).push({ id, name: me(), text: p.text, date: now(), me: true }); if (p.room !== 'team') setTimeout(() => T.demoSay(p.room, by(D.chat, p.room)?.name || 'Unbekannt', 'Alles klar, danke dir!'), 2600); return { id }; },
    'chat:start': p => { const name = p.target ? near(p.target).name : p.address.split('@')[0].split('.').map(w => w[0]?.toUpperCase() + w.slice(1)).join(' '); if (!p.target && !/^[\w.-]+@[\w.-]+$/.test(p.address)) return fail('Diese Adresse gibt es nicht.'); let r = D.chat.find(x => x.name === name); if (!r) D.chat.push(r = { id: uid(), name, unread: 0 }); return { room: r.id }; },
    'game:score': p => { D.scores = [...D.scores.filter(s => !s[2]), [me(), p.score, true]].sort((a, b) => b[1] - a[1]).slice(0, 10); push(); },

    'race:join': p => { const r = by(D.races, p.id); r.joined = p.on; r.drivers += p.on ? 1 : -1; push(); }, 'race:cancel': p => { cut(D.races, p.id); push(); }, 'race:alias': p => { D.racer.alias = p.alias; const m = D.ranks.find(r => r[3]); if (m) m[0] = p.alias; push(); },
    'race:create': p => { const id = uid(); D.races.unshift({ ...p, id, by: D.racer.alias, at: now() + p.minutes * 6e4, drivers: 1, mine: true, joined: true }); return { id }; },
    'heist:create': p => { D.heists.unshift({ ...p, id: uid(), by: D.racer.alias, mine: true, open: true }); push(); }, 'heist:take': p => { Object.assign(by(D.heists, p.id), { taken: true, open: true }); push(); }, 'heist:close': p => { cut(D.heists, p.id); push(); },
    'store:redeem': p => p.code.trim().toUpperCase() === 'DEMO' ? { app: 'underground' } : fail('Dieser Code ist ungültig oder schon verbraucht.'),
    'checkin:nfc': p => { const x = by(D.checkin.passes, p.id); if (x.uses > 0 && --x.uses === 0) cut(D.checkin.passes, p.id); D.checkin.log.unshift({ title: x.title, date: now() }); push(); }, 'ticket:drop': p => { cut(D.checkin.passes, p.id); push(); },
    'device:lock': p => { by(D.devices, p.id).status = 'locked'; }, 'device:wipe': p => { by(D.devices, p.id).status = 'wiped'; },
  };
})();
