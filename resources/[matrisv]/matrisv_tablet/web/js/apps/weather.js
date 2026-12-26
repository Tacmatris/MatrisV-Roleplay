/* Wetter: Vorhersage aus dem Spielwetter (T.forecast), Radar und Events */
(() => {
  const U = T.ui, D = T.data;
  // Regenzellen ziehen über die Karte, t = Minuten in der Zukunft. Kommt der Regen erst, zieht er von Westen auf.
  const cells = (w, t) => {
    const now = T.isWet(w.now), next = T.isWet(w.next); if (!now && !next) return [];
    const off = now ? next ? 0 : t * 46 : Math.min(0, t * 60 - 5200);
    return [[-600, -1500, 1300, '#2f9fd0'], [-300, -1200, 800, '#e0b020'], [-100, -1100, 330, '#d8432f'], [900, 4600, 1500, '#2f9fd0'], [1200, 4900, 620, '#e0b020'], [1900, 2200, 1100, '#2f9fd0'], [-1900, 1500, 900, '#2f9fd0'], [2300, 2500, 420, '#e0b020']]
      .map(([x, y, r, color]) => ({ x: x + off + t * 9, y: y + t * 4, r, color }));
  };
  T.app({
    id: 'weather', name: 'Wetter', icon: 'cloud-sun', tint: 'linear-gradient(#3f9bd0,#1c62a0)', local: true, live: ['world'], state: () => ({ tab: 'now', t: 0 }), open: c => c.every(700, () => { if (c.s.tab === 'radar' && c.s.play) { c.s.t = (c.s.t + 5) % 125; c.live(); } }),
    param: (c, p) => c.set(p),
    view: c => {
      const w = T.forecast(), x = T.wx(w.now), t = c.s.tab, ce = t === 'radar' ? cells(w, +c.s.t) : [];
      const body = t === 'now' ? html`${D.warnings.map(a => html`<div class="warnbox l${a.level > 1 ? 2 : 1}">${T.icon('warning')}<div><b>${a.title}</b><p>${a.text}</p></div></div>`)}
        <div class="wx-hero ${T.sky(w.now)}"><div><span>${T.area(...D.me)}</span><b>${w.temp}°</b><span>${x[0]}, gefühlt ${w.feels}°</span></div><div class="wx-hours">${w.hours.map((h, i) => html`<div><span>${i ? T.pad(h[0]) + ' Uhr' : 'Jetzt'}</span>${T.icon(T.wx(h[1])[1])}<b>${h[2]}°</b></div>`)}</div></div>
        <div class="cols">${U.group('Regionen', w.areas.map(a => U.row({ icon: T.wx(a[1])[1], tint: '#3f7ea6', title: a[0], sub: T.wx(a[1])[0], val: a[2] + '°', strong: true })))}${U.group('Details', html`${U.row({ title: 'Als Nächstes', val: T.wx(w.next)[0] })}${U.row({ title: 'Wind', val: w.wind + ' km/h' })}${U.row({ title: 'Luftfeuchtigkeit', val: w.humidity + ' %' })}${U.row({ title: 'Fahrbahn', val: T.isWet(w.now) ? 'Rutschig' : 'Trocken' })}${U.row({ title: 'Flugwetter', val: w.wind > 40 || ['THUNDER', 'FOGGY', 'BLIZZARD'].includes(w.now) ? 'Schlecht' : 'Gut' })}`)}</div>`
        : t === 'radar' ? html`<div class="radar">${T.mount('map', 'radar', { zones: ce, zoom: 1.15, center: [100, 1700] })}<div class="map-card glass">${T.isWet(w.now) || T.isWet(w.next) ? html`${U.ibtn(c.s.play ? 'ui:pause' : 'ui:play', c.s.play ? 'Anhalten' : 'Abspielen', { act: 'play' }, 'pri')}<input type="range" min="0" max="120" step="5" value="${c.s.t}" style="--v:${c.s.t / 1.2}%" data-input="time" aria-label="Zeit"><b style="width:6.4rem;text-align:right">${c.s.t > 0 ? `in ${c.s.t} Min.` : 'Jetzt'}</b>` : html`<div><b>Kein Niederschlag</b><small>Auch das nächste Wetter bleibt trocken: ${T.wx(w.next)[0]}</small></div>`}</div></div>`
        : T.events().length ? html`<div class="list">${T.events().map(e => html`<div class="row evt"><i class="sq" style="--tint:${T.evKind(e)[2]}">${T.icon(T.evKind(e)[1])}</i><span class="t">${e.title}<small>${T.evTime(e)}</small><small>${e.text}</small></span>${U.btn('Route', { act: 'go', id: e.id }, { icon: 'map-pin' })}</div>`)}</div>` : U.empty('confetti', 'Keine Events', 'Neue Ankündigungen erscheinen hier und in der App Events.');
      return U.page({ title: 'Wetter', sub: U.seg('tab', [['now', 'Übersicht'], ['radar', 'Radar'], T.has('events') && ['events', 'Events']].filter(Boolean), t), body, flush: t === 'radar', scroll: t });
    },
    actions: { play: c => c.set({ play: !c.s.play }), time: (c, d) => { c.s.play = false; c.s.t = +d.value; clearTimeout(c._t); c._t = setTimeout(() => c.render(), 40); }, go: (c, d) => { const e = D.events.find(x => String(x.id) === d.id); T.waypoint(e.x, e.y, e.title); } },
  });
})();
