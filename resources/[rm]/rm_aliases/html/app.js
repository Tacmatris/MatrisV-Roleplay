/*
  rm_aliases :: app.js
  Ansichten 'self' (eigenes Rufzeichen, Maske, Ruchlosigkeit, Kopfgeld) und 'board' (Fahndungsbuch fuer Gesetz und Kopfgeldjaeger),
  dazu die Masken-Anzeige und der Fortschrittsbalken ohne Fokus. Alle Texte per textContent; der Server prueft alles erneut.
*/
(() => {
  'use strict';
  const U = window.RMUI;
  const { h, btn, money, badge, $ } = U;

  U.addReasons({
    invalid_alias: 'Rufzeichen: 3–28 Buchstaben (auch Umlaute), Leerzeichen, Punkt, Bindestrich oder Apostroph.',
    alias_reserved: 'Dieses Rufzeichen ist nicht erlaubt.', alias_taken: 'Dieses Rufzeichen trägt schon jemand.', same_alias: 'Das ist schon dein Rufzeichen.',
    alias_hot: 'Solange dein Rufzeichen gesucht wird, kannst du es nicht ablegen.', alias_cooldown: 'Ein neues Rufzeichen erst nach Ablauf der Sperrfrist.',
    unmask_first: 'Nimm zuerst die Maske ab.', no_alias: 'Wähle zuerst ein Rufzeichen.', no_mask: 'Du brauchst ein Halstuch zum Maskieren.',
    cuffed: 'Gefesselt geht das nicht.', no_capability: 'Dazu bist du nicht befugt.', cooldown: 'Bitte kurz warten.', not_found: 'Nicht mehr im Fahndungsbuch.',
    cannot_carry: 'Du kannst den Steckbrief nicht tragen.', not_ready: 'Gleich verfügbar.',
  });

  const S = { view: null, data: null, busy: false, sel: null };
  const app = $('app');
  const frame = $('frame');
  const content = $('content');
  const panel = (...kids) => h('section', { class: 'panel rm-parchment' }, ...kids);
  const side = (...kids) => h('section', { class: 'panel side rm-parchment' }, ...kids);
  const kv = (pairs) => h('div', { class: 'kv' }, pairs.filter(Boolean).map(([k, v]) => [h('span', { text: k }), h('span', null, v)]));
  const meter = (v, max) => h('div', { class: 'meter' }, h('div', { style: `width:${Math.max(0, Math.min(100, (Number(v) || 0) * 100 / (Number(max) || 1)))}%` }));

  function hide() {
    S.view = null;
    S.data = null;
    U.closeModal(null);
    app.classList.add('rm-hidden');
  }
  function close() {
    if (!S.view) return;
    hide();
    U.post('al:close', {});
  }
  $('btn-close').addEventListener('click', close);
  function fill(...kids) { content.replaceChildren(...[].concat(...kids).filter(Boolean)); }

  async function run(promise, okMsg) {
    if (S.busy) return { ok: false };
    S.busy = true;
    const r = await U.act(promise, okMsg);
    S.busy = false;
    if (r.ok && r.data && typeof r.data === 'object' && S.view) { S.data = r.data; render(); }
    return r;
  }

  // ---------------------------------------------------------------------------
  // Eigenes Rufzeichen
  // ---------------------------------------------------------------------------
  function renderSelf() {
    const d = S.data;
    frame.className = 'frame medium rm-leather';
    $('al-title').textContent = 'Rufzeichen';
    $('al-sub').replaceChildren(...[d.masked ? badge('maskiert', 'warn') : badge('unmaskiert'), d.revealed ? badge('enttarnt', 'err') : null].filter(Boolean));
    $('tabs').replaceChildren();
    let name = d.alias || '';
    const main = [];
    if (d.hasAlias) {
      main.push(h('div', { class: 'poster' },
        h('div', { class: 'wanted', text: d.bounty > 0 ? 'GESUCHT' : 'BEKANNT ALS' }),
        h('div', { class: 'alias', text: `„${d.alias}“` }),
        d.bounty > 0 ? h('div', { class: 'bounty', text: `Kopfgeld ${money(d.bounty)}` }) : h('div', { class: 'small', text: 'Kein Kopfgeld ausgesetzt' })),
      h('h3', { text: `Ruchlosigkeit: ${d.level} (${d.notoriety} / ${d.max})` }), meter(d.notoriety, d.max),
      U.arr(d.regions).length ? h('ul', { class: 'list' }, U.arr(d.regions).slice(0, 5).map((r) => h('li', null, h('span', { text: r.label }), h('span', { text: String(r.points) }))))
        : h('div', { class: 'small', text: 'Noch nirgends bekannt.' }),
      d.revealed ? h('div', { class: 'note warn', text: 'Das Gesetz kennt dein Gesicht hinter diesem Rufzeichen.' }) : null);
    } else {
      main.push(h('div', { class: 'note', text: 'Ein Rufzeichen ist dein Name unter der Maske. Taten, die du maskiert begehst, machen das Rufzeichen berüchtigt – nicht dich.' }));
    }
    const nameInput = U.inp(name, (v) => { name = v; }, { maxlength: d.maxLen || 28, 'aria-label': 'Rufzeichen' });
    const controls = side(h('h2', { text: d.hasAlias ? 'Rufzeichen ändern' : 'Rufzeichen wählen' }),
      d.canChange
        ? h('div', { class: 'form' }, U.field(`Rufzeichen (${d.minLen}–${d.maxLen} Zeichen)`, nameInput),
          btn(d.hasAlias ? 'Ändern' : 'Wählen', () => {
            const n = String(name || '').trim();
            if (n.length < (d.minLen || 3)) return U.toast(U.reason('invalid_alias'), 'error');
            run(U.call('setAlias', n), 'Rufzeichen gespeichert.');
          }))
        : h('div', { class: 'note', text: d.changeWaitDays > 0 ? `Wechsel frühestens in ${d.changeWaitDays} Tag(en).` : 'Erst wenn dein Rufzeichen vergessen ist (keine Ruchlosigkeit, kein Kopfgeld).' }),
      h('h3', { text: 'Maske' }),
      d.masked
        ? btn('Maske abnehmen', () => run(U.call('mask', false), 'Maske abgenommen.'), 'ghost')
        : btn('Maskieren', () => run(U.call('mask', true), 'Maskiert.'), '', d.hasAlias && d.hasMask ? {} : { disabled: true, title: d.hasMask ? 'Erst ein Rufzeichen wählen' : 'Halstuch fehlt' }),
      h('div', { class: 'note warn', text: 'Wer sich kurz nach einer Tat vor den Augen des Gesetzes demaskiert, wird erkannt. Gefesselt kann dir das Gesetz die Maske abnehmen.' }),
      h('div', { class: 'small', text: 'Ohne Maske landen Taten als Fahndung auf deinem echten Namen.' }));
    fill(panel(...main), controls);
  }

  // ---------------------------------------------------------------------------
  // Fahndungsbuch
  // ---------------------------------------------------------------------------
  function renderBoard() {
    const d = S.data;
    const list = U.arr(d.list);
    frame.className = 'frame rm-leather';
    $('al-title').textContent = 'Fahndungsbuch';
    $('al-sub').replaceChildren(...[badge(`${list.length} Rufzeichen`), d.canClaim ? badge('Kopfgeldjagd', 'ok') : null, d.canPoster ? badge('Steckbriefe', 'ok') : null].filter(Boolean));
    $('tabs').replaceChildren();
    const sel = list.find((x) => x.ref === S.sel) || null;
    const table = list.length ? h('table', { class: 'board' },
      h('thead', null, h('tr', null, ['Rufzeichen', 'Stufe', 'Gegend', 'Zuletzt', 'Kopfgeld'].map((t) => h('th', { text: t })))),
      h('tbody', null, list.map((x) => h('tr', { class: S.sel === x.ref ? 'sel' : '', tabindex: '0', onclick: () => { S.sel = x.ref; render(); },
        onkeydown: (e) => { if (e.key === 'Enter') { S.sel = x.ref; render(); } } },
      h('td', null, h('strong', { text: `„${x.alias}“` }), x.revealed ? h('div', { class: 'small', text: `= ${x.name || '?'}` }) : null),
      h('td', { text: x.level }), h('td', { text: x.region }), h('td', { text: `${x.seen} (${x.lastRegion})` }),
      h('td', { class: 'td-right', text: x.bounty > 0 ? money(x.bounty) : '–' })))))
      : h('div', { class: 'rm-empty', text: 'Niemand ist derzeit berüchtigt.' });
    const detail = sel ? [h('div', { class: 'poster' },
      h('div', { class: 'wanted', text: 'GESUCHT' }), h('div', { class: 'alias', text: `„${sel.alias}“` }),
      sel.revealed ? h('div', { text: `alias ${sel.name || '?'}` }) : h('div', { class: 'small', text: 'Identität unbekannt' }),
      h('div', { class: 'bounty', text: sel.bounty > 0 ? `Kopfgeld ${money(sel.bounty)}` : 'kein Kopfgeld' })),
    kv([['Stufe', `${sel.level} (${sel.notoriety})`], ['Bekannt in', sel.region], ['Zuletzt', `${sel.seen}, ${sel.lastRegion}`]]),
    sel.protected ? h('div', { class: 'note', text: 'Gerade erst ausgeliefert – vorerst kein neues Kopfgeld.' }) : null,
    d.canPoster ? btn('Steckbrief drucken', () => run(U.call('poster', sel.ref), 'Steckbrief gedruckt.')) : null]
      : [h('div', { class: 'small', text: 'Eintrag auswählen.' })];
    const hints = [];
    if (d.canClaim) hints.push(h('div', { class: 'note', text: 'Ausliefern: Gesuchte Person fesseln, in eine Dienststelle bringen, /kopfgeld. Maskiert oder enttarnt – sonst ist nicht bewiesen, wer es ist.' }));
    if (d.canUnmask) hints.push(h('div', { class: 'note', text: 'Gefesselten Maskierten mit /demaskieren die Maske abnehmen: Das Rufzeichen ist damit zugeordnet.' }));
    fill(panel(h('h2', { text: 'Bekannte Rufzeichen' }), table), side(...detail, ...hints));
  }

  function render() {
    if (S.view === 'self') renderSelf();
    else if (S.view === 'board') renderBoard();
  }
  function open(view, data) {
    U.closeModal(null);
    S.view = view;
    S.data = data || {};
    S.busy = false;
    S.sel = null;
    app.classList.remove('rm-hidden');
    render();
    setTimeout(() => content.focus(), 0);
  }

  // ---------------------------------------------------------------------------
  // Ohne Fokus
  // ---------------------------------------------------------------------------
  function maskShow(alias) {
    const el = $('maskbadge');
    if (alias) { el.textContent = `Maskiert: „${alias}“`; el.classList.remove('rm-hidden'); } else el.classList.add('rm-hidden');
  }
  let pgTimer = null;
  function progressShow(d) {
    const total = Math.max(1, Number(d.seconds) || 1) * 1000;
    const start = Date.now();
    $('pg-label').textContent = d.label || 'Arbeit';
    const bar = $('pg-fill');
    clearInterval(pgTimer);
    const tick = () => { bar.style.width = Math.min(100, ((Date.now() - start) * 100) / total) + '%'; };
    tick();
    pgTimer = setInterval(tick, 100);
    $('progress').classList.remove('rm-hidden');
  }
  function progressHide() {
    clearInterval(pgTimer);
    pgTimer = null;
    $('progress').classList.add('rm-hidden');
  }

  U.installKeys({ isOpen: () => S.view !== null, close });
  U.onMessage({
    open: (m) => open(m.view, m.data),
    close: () => hide(),
    mask: (m) => maskShow(m.data && m.data.alias),
    progress: (m) => progressShow(m.data || {}),
    progressEnd: () => progressHide(),
  });
})();
