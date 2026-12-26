(() => {
  const U = T.ui, D = T.data;
  // Regenzellen ziehen über die Karte. t = Minuten in der Zukunft
  const cells = t => [[-2600 + t * 30, -1700 + t * 14, 900, '#2f9fd0'], [-2300 + t * 30, -1500 + t * 14, 520, '#e0b020'], [-2150 + t * 30, -1450 + t * 14, 240, '#d8432f'], [900 + t * 9, 5200 - t * 12, 1100, '#2f9fd0'], [1200 + t * 9, 5400 - t * 12, 480, '#e0b020'], [-3300 + t * 24, 1500 + t * 6, 700, '#2f9fd0']].map(([x, y, r, color]) => ({ x, y, r, color }));
  T.app({
    id: 'weather', name: 'Wetter', icon: 'cloud-sun', tint: 'linear-gradient(#3f9bd0,#1c62a0)', state: () => ({ tab: 'now', t: 0 }), open: c => c.every(700, () => { if (c.s.tab === 'radar' && c.s.play) { c.s.t = (c.s.t + 5) % 125; c.live(); } }),
    param: (c, p) => c.set(p),
    view: c => {
      const w = D.weather, x = T.wx(w.now), t = c.s.tab;
      const body = t === 'now' ? html`${w.warnings.map(a => html`<div class="warnbox l${a.level}">${T.icon('warning')}<div><b>${a.title}</b><p>${a.text}</p></div></div>`)}
        <div class="wx-hero ${T.sky(w.now)}"><div><span>${T.area(...D.me)}</span><b>${w.temp}°</b><span>${x[0]}, gefühlt ${w.feels}°</span></div><div class="wx-hours">${w.hours.map((h, i) => html`<div><span>${i ? T.pad((T.now().getHours() + i) % 24) + ' Uhr' : 'Jetzt'}</span>${T.icon(T.wx(h[1])[1])}<b>${h[2]}°</b></div>`)}</div></div>
        <div class="cols">${U.group('Regionen', w.areas.map(a => U.row({ icon: T.wx(a[1])[1], tint: '#3f7ea6', title: a[0], sub: T.wx(a[1])[0], val: a[2] + '°', strong: true })))}${U.group('Details', html`${U.row({ title: 'Wind', val: w.wind + ' km/h' })}${U.row({ title: 'Luftfeuchtigkeit', val: w.humidity + ' %' })}${U.row({ title: 'Fahrbahn', val: ['RAIN', 'THUNDER', 'SNOW', 'BLIZZARD'].includes(w.now) ? 'Rutschig' : 'Trocken' })}${U.row({ title: 'Flugwetter', val: w.wind > 40 ? 'Schlecht' : 'Gut' })}`)}</div>`
        : t === 'radar' ? html`<div class="radar">${T.mount('map', 'radar', { zones: cells(c.s.t), zoom: 1.15, center: [100, 1700] })}<div class="map-card glass">${U.ibtn(c.s.play ? 'ui:pause' : 'ui:play', c.s.play ? 'Anhalten' : 'Abspielen', { act: 'play' }, 'pri')}<input type="range" min="0" max="120" step="5" value="${c.s.t}" style="--v:${c.s.t / 1.2}%" data-input="time" aria-label="Zeit"><b style="width:6.4rem;text-align:right">${c.s.t ? `in ${c.s.t} Min.` : 'Jetzt'}</b></div></div>`
        : html`<div class="list">${D.events.map(e => html`<div class="row evt"><i class="sq" style="--tint:${e.zone ? '#c62832' : '#a9480f'}">${T.icon(e.icon)}</i><span class="t">${e.title}<small>${e.time}</small><small>${e.text}</small></span>${U.btn('Route', { act: 'go', id: e.id }, { icon: 'map-pin' })}</div>`)}</div>`;
      return U.page({ title: 'Wetter', sub: U.seg('tab', [['now', 'Übersicht'], ['radar', 'Radar'], ['events', 'Events']], t), body, flush: t === 'radar', scroll: t });
    },
    actions: { play: c => c.set({ play: !c.s.play }), time: (c, d) => { c.s.play = false; c.s.t = +d.value; clearTimeout(c._t); c._t = setTimeout(() => c.render(), 40); }, go: (c, d) => { const e = D.events.find(x => x.id === d.id); T.waypoint(e.x, e.y, e.title); } },
  });
})();
