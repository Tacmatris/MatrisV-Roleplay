/* Events: ankündigen, ansehen, hinfahren. Alle Spieler bekommen dazu eine native Meldung (client/bridge.lua). */
(() => {
  const U = T.ui, D = T.data;
  // Arten von Events. Die Schlüssel prüft auch server/modules/events.lua
  T.evKinds = { party: ['Party', 'confetti', '#a82a68'], race: ['Rennen', 'flag-checkered', '#b34f14'], cars: ['Autotreffen', 'car-profile', '#0c6f86'], market: ['Markt und Verkauf', 'storefront', '#2f7a45'], sport: ['Wettkampf', 'trophy', '#8a6410'], info: ['Ankündigung', 'megaphone', '#5a57b0'], closed: ['Sperrzone', 'warning', '#c62832'] };
  T.evKind = e => T.evKinds[e.kind] || T.evKinds.info;
  T.evTime = e => {
    if (e.until) return `Bis ${T.time(e.until)}`;
    if (e.date <= Date.now()) return 'Läuft gerade';
    const day = T.dayKey(e.date), d = new Date(e.date);
    return `${day === T.dayKey(Date.now()) ? 'Heute' : day === T.dayKey(Date.now() + 864e5) ? 'Morgen' : `${d.toLocaleDateString('de-DE', { weekday: 'short' })} ${d.getDate()}.${d.getMonth() + 1}.`}, ${T.time(e.date)}`;
  };
  T.events = () => [...D.events].sort((a, b) => a.date - b.date);
  const find = id => D.events.find(e => String(e.id) === String(id));
  const pin = (e, sel) => ({ id: e.id, x: e.x, y: e.y, icon: T.evKind(e)[1], color: T.evKind(e)[2], label: e.title, sel });

  const form = c => html`<form data-submit="save"><div class="evform"><div>
      ${U.field('Name', 'title', { req: true, max: 50, ph: 'Zum Beispiel: Straßenfest Del Perro' })}
      ${U.field('Erklärung', 'text', { area: true, req: true, ph: 'Was passiert, was kostet es, was soll man mitbringen?' })}
      <div class="fields">${U.field('Art', 'kind', { full: true, opts: Object.entries(T.evKinds).filter(([k]) => k !== 'closed').map(([k, v]) => [k, v[0]]) })}${U.field('Datum', 'day', { type: 'date', value: c.s.day, req: true })}${U.field('Uhrzeit', 'time', { type: 'time', value: c.s.time, req: true })}</div></div>
      <div class="evplace"><div class="evmap">${T.mount('map', 'place', { center: c.s.pos, zoom: 5, onTap: (x, y) => { c.s.pos = [x, y]; c.s.picked = true; c.render(); }, pins: [{ id: 'p', x: c.s.pos[0], y: c.s.pos[1], icon: 'map-pin', color: '#a82a68', label: 'Treffpunkt', sel: true }] })}</div>
      <p class="muted small">${c.s.picked ? 'Treffpunkt auf der Karte gewählt.' : 'Treffpunkt ist dein Standort. Klick auf die Karte, um ihn zu ändern.'}</p>
      ${U.field('Ort', 'place', { max: 60, ph: T.area(...c.s.pos) })}</div></div>
    <p class="muted small" style="margin:.2rem 0 1rem">Alle Spieler auf dem Server bekommen sofort eine Nachricht.</p>${U.btn('Event ankündigen', {}, { type: 'submit', kind: 'pri block', icon: 'megaphone' })}</form>`;

  T.app({
    id: 'events', name: 'Events', icon: 'confetti', tint: 'linear-gradient(#d0508f,#8c2160)', state: () => ({ sel: '' }),
    param: (c, p) => c.set(p),
    view: c => {
      const l = T.events(), e = find(c.s.sel) || l[0], k = e && T.evKind(e), days = [];
      for (const x of l) { const n = x.until || x.date <= Date.now() ? 'Jetzt' : T.longDate(x.date); (days.find(d => d[0] === n) || days[days.push([n, []]) - 1])[1].push(x); }
      return U.split({
        title: 'Events', sideActions: U.ibtn('ui:plus', 'Event ankündigen', { act: 'add' }, 'pri'), open: !!c.s.sel, key: e?.id, mainTitle: '', flush: true, over: !!e,
        side: l.length ? days.map(([n, xs]) => U.group(n, xs.map(x => U.row({ icon: T.evKind(x)[1], tint: T.evKind(x)[2], title: x.title, sub: `${T.evTime(x)}, ${x.place}`, sel: x === e, data: { set: 'sel', val: x.id } })))) : U.empty('confetti', 'Noch keine Events', 'Plan etwas und lade die ganze Stadt ein.', U.btn('Event ankündigen', { act: 'add' }, { kind: 'pri' })),
        main: e ? html`<div class="evhero">${T.mount('map', 'ev', { center: [e.x, e.y], zoom: 6, me: true, focus: String(e.id), focusAt: [e.x, e.y], pins: [pin(e, true)] })}</div>
          <div class="evbody"><div class="evhead"><i class="sq" style="--tint:${k[2]}">${T.icon(k[1])}</i><div><h2>${e.title}</h2><p class="muted">${k[0]} von ${e.host}</p></div></div>
          <div class="btns">${U.btn('Route', { act: 'go', id: e.id }, { kind: 'pri', icon: 'ui:navigation-arrow' })}${e.mine && U.btn('Event absagen', { act: 'ask', id: e.id }, { kind: 'danger', icon: 'ui:trash' })}</div>
          <p class="evtext">${e.text}</p>
          <div class="list">${U.row({ icon: 'calendar-blank', tint: '#5a57b0', title: 'Wann', val: T.evTime(e), strong: true })}${U.row({ icon: 'map-pin', tint: '#2f7a45', title: 'Wo', val: `${e.place}, ${T.km(T.dist(D.me, [e.x, e.y]))} entfernt` })}</div></div>` : '',
      });
    },
    actions: {
      add: c => { const n = new Date(Date.now() + 36e5); n.setMinutes(0); c.s.pos = [...D.me]; c.s.picked = false; c.s.day = T.dayKey(n); c.s.time = `${T.pad(n.getHours())}:00`; c.sheet('Neues Event', () => form(c), { wide: true }); },
      save: async (c, d) => {
        if (c.s.busy) return;
        const date = new Date(`${d.day}T${d.time}`).getTime(), title = d.title.trim(), text = d.text.trim();
        if (!title || !text) return T.toast('Name und Erklärung dürfen nicht leer sein.', 'bad');
        if (!(date > Date.now() - 3e5)) return T.toast('Der Beginn liegt in der Vergangenheit.', 'bad');
        const e = { title, text, kind: d.kind, date, place: d.place.trim() || T.area(...c.s.pos), x: c.s.pos[0], y: c.s.pos[1], tz: new Date(date).getTimezoneOffset() };
        c.s.busy = true; const r = await T.run('events:create', e, 'Event angekündigt'); c.s.busy = false; if (!r) return;
        const id = r.id ?? T.uid();
        if (!find(id)) D.events.push({ ...e, id, host: D.profile.name, mine: true });
        if (r.demo) T.nativePreview?.('Neues Event', T.evTime(e), title, text);
        c.closeSheet(); c.s.sel = id; T.sound.ok(); T.emit('data'); c.render();
      },
      go: (c, d) => { const e = find(d.id); if (e) T.waypoint(e.x, e.y, e.title); },
      ask: (c, d) => { const e = find(d.id); c.sheet('Event absagen?', () => html`<p style="margin-bottom:1.2rem">„${e.title}“ verschwindet bei allen Spielern.</p>${U.btn('Event absagen', { act: 'del', id: e.id }, { kind: 'pri danger block' })}`); },
      del: async (c, d) => { if (!await T.run('events:delete', { id: d.id }, 'Event abgesagt')) return; D.events = D.events.filter(e => String(e.id) !== String(d.id)); c.closeSheet(); c.s.sel = ''; T.emit('data'); c.render(); },
    },
  });
})();
