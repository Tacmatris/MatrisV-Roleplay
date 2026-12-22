/*
  rm_immersion :: app.js
  Ansicht 'immersion' mit den Reitern Emotes, Bekannte, Beschreibung, Pflege und Feuer & Kochen.
  Ansicht 'look' zeigt eine Personenkarte. Alle Texte per textContent.
*/
(() => {
  'use strict';
  const U = window.RMUI;
  const { h, btn, badge, $ } = U;

  U.addReasons({
    cooldown: 'Nicht so schnell.', declined: 'Abgelehnt.', target_too_far: 'Die Person steht zu weit weg.', unknown_entry: 'Eintrag nicht gefunden.',
    not_at_bath: 'Du stehst in keinem Badehaus.', no_tub: 'Hier ist keine eigene Wanne.', missing_soap: 'Du brauchst Seife.',
    insufficient_funds: 'Nicht genug Geld.', no_fire: 'Kein Feuer und kein Herd in der Nähe.', missing_food: 'Davon hast du nicht genug.',
    missing_herbs: 'Dir fehlen Gewürzkräuter.', fire_out: 'Das Feuer ist ausgegangen.', unknown_fire: 'Hier brennt kein Feuer.',
    cannot_carry: 'Du kannst nicht mehr tragen.', moved: 'Abgebrochen: du hast dich bewegt.', cancelled: 'Abgebrochen.', busy: 'Du bist beschäftigt.',
  });

  const S = { view: null, data: null, busy: false, tab: 'emotes', prog: null };
  const app = $('app');
  const frame = $('frame');
  const content = $('content');
  const panel = (...kids) => h('section', { class: 'panel rm-parchment' }, ...kids);
  const side = (...kids) => h('section', { class: 'panel side rm-parchment' }, ...kids);
  const HYG = { clean: 'gepflegt', dusty: 'staubig', dirty: 'schmutzig', filthy: 'verdreckt' };

  function hide() {
    S.view = null;
    S.data = null;
    S.prog = null;
    U.closeModal(null);
    progressEl.classList.add('rm-hidden');
    app.classList.add('rm-hidden');
  }
  function close() {
    if (!S.view) return;
    if (S.prog) U.post('im:cancel', {});
    hide();
    U.post('im:close', {});
  }
  $('btn-close').addEventListener('click', close);
  function fill(...kids) { content.replaceChildren(...[].concat(...kids).filter(Boolean)); }

  const progLabel = h('div', { class: 'pg-label' });
  const progFill = h('div', { class: 'pg-fill' });
  const progressEl = h('div', { class: 'progress-ov rm-parchment rm-hidden' }, progLabel, h('div', { class: 'pg-track' }, progFill),
    h('div', { class: 'row-inline', style: 'justify-content:center;margin-top:6px' }, btn('Abbrechen', () => U.post('im:cancel', {}), 'ghost')));
  frame.appendChild(progressEl);
  function showProgress(p) {
    S.prog = { ends: Date.now() + p.seconds * 1000, total: p.seconds * 1000 };
    progLabel.textContent = p.label;
    progressEl.classList.remove('rm-hidden');
    const tick = () => {
      if (!S.prog) return;
      const left = Math.max(0, S.prog.ends - Date.now());
      progFill.style.width = `${100 - (left / S.prog.total) * 100}%`;
      if (left > 0) requestAnimationFrame(tick);
    };
    tick();
  }
  function endProgress() { S.prog = null; progressEl.classList.add('rm-hidden'); }

  async function refresh() {
    const r = await U.call('view');
    if (r && r.ok && S.view === 'immersion') {
      S.data = Object.assign(r.data, { emotes: S.data.emotes, pairs: S.data.pairs });
      render();
    }
  }

  async function run(promise, okMsg) {
    if (S.busy) return { ok: false };
    S.busy = true;
    const r = await U.act(promise, null);
    S.busy = false;
    if (r.ok && S.view) {
      const d = r.data && typeof r.data === 'object' ? r.data : {};
      if (d.result) U.toast([d.result.label, d.result.amount ? U.money(d.result.amount) : null].filter(Boolean).join(' · '), 'success');
      else if (okMsg) U.toast(okMsg, 'success');
      await refresh();
    }
    return r;
  }

  function tabs() {
    const d = S.data;
    const list = [['emotes', 'Emotes'], ['people', 'Bekannte'], ['profile', 'Beschreibung'], ['care', 'Pflege'], ['fire', 'Feuer & Kochen']];
    if (!list.find(([k]) => k === S.tab)) S.tab = 'emotes';
    $('tabs').replaceChildren(...list.map(([k, l]) => h('button', {
      class: 'rm-tab' + (S.tab === k ? ' active' : ''), role: 'tab', 'aria-selected': S.tab === k ? 'true' : 'false', type: 'button', text: l,
      onclick: () => { S.tab = k; render(); },
    })));
    return d;
  }

  // ---------------------------------------------------------------------------
  async function renderEmotes() {
    const d = S.data;
    const cats = {};
    for (const e of U.arr(d.emotes)) (cats[e.cat] = cats[e.cat] || []).push(e);
    const grid = [];
    for (const [cat, list] of Object.entries(cats)) {
      grid.push(h('div', { class: 'cat', text: cat }), h('div', { class: 'emotes' }, list.map((e) => btn(e.label, () => U.post('im:emote', { key: e.key }), 'ghost'))));
    }
    const pair = { key: U.arr(d.pairs)[0] && U.arr(d.pairs)[0].key, target: null };
    const people = h('div', { class: 'people' }, h('span', { class: 'small', text: 'Suche …' }));
    fill(panel(h('h2', { text: 'Emotes' }), grid, h('div', { class: 'small', text: '/stopp beendet jede Haltung.' })),
      side(h('h3', { text: 'Zu zweit' }), h('div', { class: 'form' },
        U.field('Geste', U.sel(U.arr(d.pairs).map((p) => ({ value: p.key, label: p.label })), pair.key, (v) => { pair.key = v; })),
        U.field('Mit', people),
        btn('Fragen', async () => {
          if (!pair.target) return U.toast('Wähle eine Person.', 'error');
          const r = await U.act(U.post('im:pair', { target: pair.target, key: pair.key }), null);
          if (r.ok) close();
        })), h('div', { class: 'note', text: 'Das Gegenüber muss zustimmen.' })));
    const r = await U.call('nearby');
    const list = r && r.ok ? U.arr(r.data) : [];
    const draw = () => people.replaceChildren(...(list.length ? list.map((p) => btn(p.name, () => { pair.target = p.id; draw(); }, pair.target === p.id ? 'on' : 'ghost'))
      : [h('span', { class: 'small', text: 'Niemand in der Nähe.' })]));
    draw();
  }

  async function renderPeople() {
    const box = h('div', null, h('span', { class: 'small', text: 'Lade …' }));
    fill(panel(h('h2', { text: 'Bekanntschaften' }), box),
      side(h('h3', { text: 'Vorstellen' }), h('div', { class: 'note', text: 'Stell dich mit /vorstellen [Name] der nächsten Person vor. Ohne Namen nennst du deinen echten.' }),
        h('div', { class: 'small', text: '/namen zeigt kurz die Namen der Leute um dich herum – so, wie du sie kennst.' })));
    const r = await U.call('acquaintances');
    const list = r && r.ok ? U.arr(r.data) : [];
    box.replaceChildren(list.length ? h('ul', { class: 'list' }, list.map((p) => h('li', null,
      h('span', null, h('div', { text: p.name }), h('div', { class: 'small', text: `bekannt seit ${U.fmtDate(p.since)}` })),
      h('span', { class: 'row-inline' }, p.online ? badge('in der Gegend', 'ok') : null,
        btn('Vergessen', async () => {
          if (!await U.confirm('Vergessen', `${p.name} aus deinen Bekanntschaften streichen?`, 'Vergessen', true)) return;
          if ((await U.act(U.call('forget', p.id), 'Vergessen.')).ok) renderPeople();
        }, 'ghost'))))) : h('div', { class: 'rm-empty', text: 'Noch niemand hat sich dir vorgestellt.' }));
  }

  function renderProfile() {
    const d = S.data;
    let text = d.description || '';
    const counter = h('div', { class: 'small' });
    const upd = () => { counter.textContent = `${new TextEncoder().encode(text).length} / ${d.maxDescription} Zeichen`; };
    upd();
    const area = h('textarea', { class: 'rm-input desc', maxlength: String(d.maxDescription), oninput: (e) => { text = e.target.value; upd(); } });
    area.value = text;
    fill(panel(h('h2', { text: 'Wie andere dich sehen' }), area, counter,
      h('div', { class: 'actions' },
        btn('Speichern', () => run(U.call('setDescription', text.trim() || false), 'Beschreibung gespeichert.')),
        btn('Leeren', () => run(U.call('setDescription', false), 'Beschreibung entfernt.'), 'ghost'))),
    side(h('h3', { text: 'Hinweise' }), h('div', { class: 'note', text: 'Beschreibe, was man sieht: Statur, Kleidung, Narben, Haltung. Keine Gedanken, keine Vorgeschichte.' }),
      h('div', { class: 'small', text: 'Andere lesen das mit /ansehen.' })));
  }

  function renderCare() {
    const d = S.data;
    const pl = d.place || {};
    fill(panel(h('h2', { text: 'Pflege & Befinden' }),
      h('div', { class: 'kv' }, h('span', { text: 'Sauberkeit' }), h('span', { text: `${d.hygieneLabel} (${d.hygiene} %)` })),
      h('div', { class: 'meter' }, h('i', { style: `width:${d.hygiene}%` })),
      h('div', { class: 'kv' }, h('span', { text: 'Auskühlung' }), h('span', { text: d.cold >= d.coldWarn ? 'Du frierst.' : (d.cold > 0 ? 'Etwas kühl.' : 'Warm genug.') })),
      h('div', { class: 'meter cold' }, h('i', { style: `width:${Math.min(100, (d.cold / d.coldSick) * 100)}%` })),
      h('div', { class: 'small', text: 'Wer zu lange ohne Feuer oder Dach in der Kälte bleibt, wird krank.' })),
    side(h('h3', { text: 'Waschen' }),
      pl.bath ? h('div', null, h('div', { text: pl.bath.label }), btn(`Baden (${U.money(pl.bath.fee)})`, () => run(U.callT(60000, 'bathe')))) : null,
      pl.tub ? btn(`Eigene Wanne (1 Seife, ${pl.soap} dabei)`, () => run(U.callT(60000, 'homeBath')), null, pl.soap > 0 ? {} : { disabled: true }) : null,
      !pl.bath && !pl.tub ? h('div', { class: 'small', text: 'Badehäuser gibt es in den größeren Orten. Seife aus dem Inventar wäscht das Gröbste ab.' }) : null));
  }

  function renderFire() {
    const pl = S.data.place || {};
    const parts = [h('h2', { text: 'Feuer & Kochen' })];
    if (pl.fire || pl.stove) {
      const ck = pl.cook || { list: [], herbs: 0, max: 10 };
      parts.push(h('div', { class: 'small', text: pl.stove && !pl.fire ? 'Am eigenen Herd.' : 'Am Lagerfeuer.' }),
        U.arr(ck.list).length ? h('ul', { class: 'list' }, U.arr(ck.list).map((x) => {
          let n = Math.min(x.have, ck.max);
          return h('li', null,
            h('span', null, h('div', { text: `${x.label} → ${x.out}` }), h('div', { class: 'small', text: `${x.have} dabei${x.kind === 'season' ? ` · braucht je 1 Kraut (${ck.herbs} dabei)` : ''}` })),
            h('span', { class: 'row-inline' },
              U.num(n, (v) => { n = Math.max(1, Math.min(ck.max, x.have, Math.round(Number(v) || 1))); }, { min: '1', max: String(Math.min(ck.max, x.have)), step: '1', style: 'width:56px' }),
              btn(x.kind === 'cook' ? 'Braten' : 'Würzen', () => run(U.callT(60000, 'cook', x.item, n)))));
        })) : h('div', { class: 'rm-empty', text: 'Nichts zum Braten oder Würzen dabei.' }));
    } else {
      parts.push(h('div', { class: 'rm-empty', text: 'Kein Feuer in der Nähe.' }));
    }
    fill(panel(...parts), side(h('h3', { text: 'Lagerfeuer' }),
      btn(`Feuer machen (${pl.kits || 0} Sets)`, () => U.post('im:placeFire', {}), null, (pl.kits || 0) > 0 ? {} : { disabled: true }),
      pl.fire ? btn('Feuer löschen', () => run(U.post('im:putOut', {}), 'Feuer gelöscht.'), 'ghost') : null,
      h('div', { class: 'note', text: 'Ein Feuer wärmt und brennt etwa eine halbe Stunde. In Ortschaften ist offenes Feuer verboten.' })));
  }

  function renderLook() {
    const d = S.data;
    frame.className = 'frame rm-leather';
    $('im-title').textContent = 'Ihr seht …';
    $('im-sub').replaceChildren();
    $('tabs').replaceChildren();
    const signs = [];
    if (d.masked) signs.push(badge('maskiert', 'warn'));
    if (d.hygieneKey && d.hygieneKey !== 'clean') signs.push(badge(HYG[d.hygieneKey] || d.hygiene, d.hygieneKey === 'filthy' ? 'err' : 'warn'));
    if (d.cold) signs.push(badge('friert', 'warn'));
    if (d.injured) signs.push(badge('wirkt verletzt', 'err'));
    if (d.dead) signs.push(badge('regungslos', 'err'));
    fill(panel(h('div', { class: 'look-card' }, h('div', { class: 'who', text: d.name }), h('div', { class: 'row-inline', style: 'justify-content:center' }, signs),
      h('div', { class: 'text', text: d.description || 'Nichts Auffälliges.' }))));
  }

  function render() {
    if (!S.view) return;
    if (S.view === 'look') return renderLook();
    const d = tabs();
    frame.className = 'frame rm-leather';
    $('im-title').textContent = d.name || 'Rollenspiel';
    $('im-sub').replaceChildren(...[badge(d.hygieneLabel), d.masked ? badge('maskiert', 'warn') : null].filter(Boolean));
    if (S.tab === 'people') renderPeople();
    else if (S.tab === 'profile') renderProfile();
    else if (S.tab === 'care') renderCare();
    else if (S.tab === 'fire') renderFire();
    else renderEmotes();
  }

  function open(view, data) {
    U.closeModal(null);
    S.view = view;
    S.data = data || {};
    S.busy = false;
    S.tab = S.data.tab || 'emotes';
    app.classList.remove('rm-hidden');
    render();
    setTimeout(() => content.focus(), 0);
  }

  U.installKeys({ isOpen: () => S.view !== null, close });
  U.onMessage({
    open: (m) => open(m.view, m.data),
    close: () => hide(),
    progress: (m) => showProgress(m.data || {}),
    progressEnd: () => endProgress(),
  });
})();
