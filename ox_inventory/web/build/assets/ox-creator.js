/* ==========================================================================
   OX-CREATOR  ·  Shops und Lager im Spiel erstellen (/invcreator)
   --------------------------------------------------------------------------
   Gegenstück zu ox_inventory/modules/creator/client.lua.

   Nachrichten vom Spiel   { action: 'oxCreator', data: { open, items, entries, jobs, licenses } }
                           { action: 'oxCreator', data: { visible: true | false } }
                           { action: 'oxCreator', data: { placed: { type, model, x, y, z, h, r } | false } }
   Rückmeldungen ans Spiel POST creatorSave { id, kind, data }   creatorDelete { id }
                           POST creatorPlace { type, models, index, heading }   creatorModels { props, peds }
                           POST creatorTeleport { x, y, z }   creatorClose {}
   Geprüft wird alles noch einmal auf dem Server (modules/creator/server.lua).
   ========================================================================== */
(function () {
  'use strict';

  var CHUNK = 120;         // so viele Items werden pro Scroll-Schritt gezeichnet

  var PEDS = [
    ['mp_m_shopkeep_01', 'Kioskverkäufer'], ['s_f_y_shop_low', 'Verkäuferin (einfach)'],
    ['s_f_y_shop_mid', 'Verkäuferin (Boutique)'], ['s_f_m_shop_high', 'Verkäuferin (Luxus)'],
    ['s_m_y_ammucity_01', 'Waffenhändler (Stadt)'], ['s_m_m_ammucountry', 'Waffenhändler (Land)'],
    ['s_m_m_autoshop_01', 'Mechaniker'], ['s_m_y_barman_01', 'Barkeeper'], ['s_f_y_bartender_01', 'Barkeeperin'],
    ['s_m_m_strvend_01', 'Straßenverkäufer'], ['s_m_m_linecook', 'Koch'], ['a_m_m_farmer_01', 'Farmer'],
    ['s_m_m_doctor_01', 'Arzt'], ['s_f_y_scrubs_01', 'Pflegerin'], ['s_m_y_cop_01', 'Polizist'],
    ['s_m_y_dealer_01', 'Dealer'], ['g_m_y_lost_01', 'Biker']
  ];
  var PROPS = [
    ['Theken und Kassen', [
      ['prop_till_01', 'Kasse'], ['prop_till_02', 'Kasse, alt'], ['prop_till_03', 'Kasse, flach'],
      ['prop_ff_counter_01', 'Imbiss-Theke'], ['prop_ff_counter_02', 'Imbiss-Theke 2'], ['prop_ff_counter_03', 'Imbiss-Theke 3'],
      ['prop_fib_counter', 'Empfangstheke'], ['prop_disp_cabinet_01', 'Vitrine'], ['prop_disp_cabinet_002', 'Vitrine 2']
    ]],
    ['Automaten', [
      ['prop_vend_soda_01', 'Getränkeautomat eCola'], ['prop_vend_soda_02', 'Getränkeautomat Sprunk'], ['prop_vend_water_01', 'Wasserautomat'],
      ['prop_vend_coffe_01', 'Kaffeeautomat'], ['prop_vend_snak_01', 'Snackautomat'], ['prop_vend_fags_01', 'Zigarettenautomat'],
      ['prop_vend_condom_01', 'Kondomautomat'], ['prop_atm_01', 'Geldautomat'], ['prop_fleeca_atm', 'Fleeca-Automat']
    ]],
    ['Stände', [
      ['prop_hotdogstand_01', 'Hotdog-Stand'], ['prop_burgerstand_01', 'Burger-Stand'], ['prop_food_van_01', 'Imbisswagen'],
      ['prop_food_van_02', 'Imbisswagen 2'], ['prop_fruit_stand_01', 'Obststand'], ['prop_fruit_stand_02', 'Obststand 2'],
      ['prop_fruit_stand_03', 'Obststand 3']
    ]],
    ['Lager und Tresore', [
      ['prop_ld_int_safe_01', 'Tresor'], ['h4_prop_h4_safe_01a', 'Tresor, groß'], ['bkr_prop_gunlocker_01a', 'Waffenschrank'],
      ['p_cs_locker_01', 'Spind'], ['prop_toolchest_01', 'Werkzeugwagen'], ['prop_toolchest_04', 'Werkzeugschrank'],
      ['prop_toolchest_05', 'Werkzeugbank'], ['prop_cabinet_01', 'Aktenschrank'], ['prop_box_wood01a', 'Holzkiste'],
      ['prop_mil_crate_01', 'Militärkiste'], ['prop_mil_crate_02', 'Militärkiste 2'], ['prop_gun_case_01', 'Waffenkoffer'],
      ['prop_container_01a', 'Container'], ['prop_fridge_01', 'Kühlschrank']
    ]],
    ['Tische und Geräte', [
      ['prop_table_03', 'Tisch'], ['prop_table_04', 'Tisch 2'], ['prop_tool_bench02', 'Werkbank'],
      ['prop_laptop_01a', 'Laptop'], ['prop_barrel_02a', 'Fass'], ['prop_barrel_01a', 'Fass 2'],
      ['prop_bbq_1', 'Grill']
    ]]
  ];
  var TYPES = { ped: 'NPC', prop: 'Prop', world: 'Vorhandenes Prop', point: 'Punkt' };
  var SCENARIOS = [
    ['', 'Steht einfach da'], ['WORLD_HUMAN_STAND_IMPATIENT', 'Wartet ungeduldig'], ['WORLD_HUMAN_CLIPBOARD', 'Klemmbrett'],
    ['WORLD_HUMAN_STAND_MOBILE', 'Am Handy'], ['WORLD_HUMAN_SMOKING', 'Raucht'], ['WORLD_HUMAN_LEANING', 'Lehnt an'],
    ['WORLD_HUMAN_GUARD_STAND', 'Hält Wache'], ['WORLD_HUMAN_HANG_OUT_STREET', 'Hängt herum'], ['WORLD_HUMAN_DRINKING', 'Trinkt']
  ];

  var root, listEl, tabsEl, formEl, footEl, msgEl, picker, grid, pickSearch, pickCount;
  var modelPicker, modelGrid, modelSearch, modelTitle;
  var state = {
    open: false, kind: 'shop', items: [], byName: {}, entries: [], jobs: [], licenses: [],
    draft: null, id: null, dirty: false, busy: false, filter: '', pickFilter: 'all', shown: 0, matches: [], discard: null,
    modelKind: 'prop', modelMatches: [], modelShown: 0, moving: null, models: null
  };

  /* ------------------------------------------------------------------------
     Helfer
     ------------------------------------------------------------------------ */
  function el(tag, cls, content) {
    var n = document.createElement(tag);
    if (cls) n.className = cls;
    if (content === undefined || content === null) return n;
    if (Array.isArray(content)) content.forEach(function (c) { if (c) n.appendChild(c); });
    else if (content.nodeType) n.appendChild(content);
    else n.textContent = content;
    return n;
  }
  function button(label, cls, onClick) {
    var b = el('button', cls || 'oxc-btn', label);
    b.type = 'button';
    b.addEventListener('click', onClick);
    return b;
  }
  function iconButton(symbol, title, onClick) {
    var b = button(symbol, 'oxc-icon', onClick);
    b.title = title;
    b.setAttribute('aria-label', title);
    return b;
  }
  function post(name, body) {
    var res = window.GetParentResourceName ? window.GetParentResourceName() : 'ox_inventory';
    return fetch('https://' + res + '/' + name, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json; charset=UTF-8' },
      body: JSON.stringify(body || {})
    }).then(function (r) { return r.json(); });
  }
  function clone(v) { return JSON.parse(JSON.stringify(v)); }
  function norm(v) { return String(v || '').toLowerCase(); }
  function clear(n) { while (n.firstChild) n.removeChild(n.firstChild); }
  function touch() { state.dirty = true; state.discard = null; message(''); }

  function message(text, kind) {
    if (!msgEl) return;
    msgEl.textContent = text || '';
    msgEl.className = 'oxc-msg' + (kind ? ' is-' + kind : '');
  }

  function image(item, name) {
    var box = el('div', 'oxc-img', (item ? item.label : name || '?').slice(0, 2).toUpperCase());
    if (item && item.image) {
      var img = el('img');
      img.loading = 'lazy';
      img.alt = '';
      img.addEventListener('load', function () { box.style.color = 'transparent'; });
      img.addEventListener('error', function () { img.remove(); });   // kein Bild vorhanden → Kürzel
      img.src = item.image;
      box.appendChild(img);
    }
    return box;
  }

  function field(label, input) { return el('label', 'oxc-field', [el('span', null, label), input]); }

  function input(type, value, onInput, opts) {
    var i = el('input');
    i.type = type;
    i.value = value === undefined || value === null ? '' : value;
    if (opts) Object.keys(opts).forEach(function (k) { i.setAttribute(k, opts[k]); });
    i.addEventListener('input', function () {
      var v = i.value;
      if (type === 'number') v = v === '' ? null : Number(v);
      onInput(v);
      touch();
    });
    return i;
  }

  function select(options, value, onChange) {
    var s = el('select');
    options.forEach(function (o) {
      var opt = el('option', null, o[1]);
      opt.value = o[0];
      s.appendChild(opt);
    });
    s.value = value || '';
    s.addEventListener('change', function () { onChange(s.value); touch(); });
    return s;
  }

  function check(label, value, onChange) {
    var i = el('input');
    i.type = 'checkbox';
    i.checked = !!value;
    i.addEventListener('change', function () { onChange(i.checked); touch(); });
    return el('label', 'oxc-check', [i, el('span', null, label)]);
  }

  function section(title, action) {
    return el('section', 'oxc-section', [el('header', null, [el('h3', null, title), action])]);
  }

  /* ------------------------------------------------------------------------
     Daten
     ------------------------------------------------------------------------ */
  function blank(kind) {
    return kind === 'shop'
      ? { label: '', items: [], locations: [], groups: {}, blip: { enabled: false, id: 59, colour: 69, scale: 0.6 } }
      : { label: '', slots: 50, weight: 100000, personal: false, perJob: false, locations: [], groups: {} };
  }

  function load(entry) {
    var draft = blank(entry.kind);
    var data = clone(entry.data);
    Object.keys(data).forEach(function (k) { if (data[k] !== null) draft[k] = data[k]; });
    // Leere Lua-Tabellen kommen als [] an
    if (Array.isArray(draft.groups)) draft.groups = {};
    draft.restricted = Object.keys(draft.groups).length > 0;
    state.draft = draft;
    state.id = entry.id;
    state.kind = entry.kind;
    state.dirty = false;
  }

  function missing() {
    var d = state.draft;
    if (!d.label.trim()) return 'Bitte einen Namen eintragen.';
    if (d.restricted && !Object.keys(d.groups).length) return 'Bitte mindestens einen Job auswählen.';
    if (!d.locations.length) return 'Es fehlt noch ein Standort. Stell zum Beispiel einen NPC oder ein Prop hin.';
    if (state.kind === 'shop') {
      if (!d.items.length) return 'Der Shop hat noch keine Items.';
      var bad = d.items.filter(function (i) { return !(i.price >= 0) || i.price === null; })[0];
      if (bad) return 'Bei "' + labelOf(bad.name) + '" fehlt der Preis.';
    } else {
      if (!(d.slots >= 1 && d.slots <= 500)) return 'Slots müssen zwischen 1 und 500 liegen.';
      if (!(d.weight >= 1000)) return 'Das Gewicht muss mindestens 1 kg betragen.';
    }
    return null;
  }

  function jobOf(name) { return state.jobs.filter(function (j) { return j.name === name; })[0]; }
  function jobLabel(name) { var job = jobOf(name); return job && job.label || name; }
  function gradesOf(name) { var job = jobOf(name); return job && Array.isArray(job.grades) ? job.grades : []; }
  function jobsOf(data) { return Object.keys(data.groups || {}).map(jobLabel).join(', '); }

  // Rang als Liste mit Namen, ohne bekannte Ränge als Zahl
  function gradeInput(grades, value, onChange, none) {
    if (!grades.length) return input('number', value, onChange, none ? { min: 1, placeholder: none } : { min: 0 });
    var options = grades.filter(function (g) { return !none || g.grade > 0; }).map(function (g) { return [String(g.grade), g.label + ' (' + g.grade + ')']; });
    if (none) options.unshift(['', none]);
    var current = value === undefined || value === null ? '' : String(value);
    if (!options.some(function (o) { return o[0] === current; })) options.push([current, 'Rang ' + current]);
    return select(options, current, function (v) { onChange(v === '' ? null : Number(v)); });
  }

  function labelOf(name) { return state.byName[name] ? state.byName[name].label : name; }

  /* ------------------------------------------------------------------------
     Aktionen
     ------------------------------------------------------------------------ */
  // Ungespeicherte Änderungen: erst beim zweiten Klick verwerfen
  function guard(key, action) {
    if (state.busy) return;
    if (state.dirty && state.discard !== key) {
      state.discard = key;
      return message('Nicht gespeicherte Änderungen. Zum Verwerfen noch einmal klicken.', 'error');
    }
    state.discard = null;
    action();
  }

  function create(kind) {
    state.kind = kind;
    state.id = null;
    state.draft = blank(kind);
    state.dirty = false;
    render();
    var first = formEl.querySelector('input');
    if (first) first.focus();
  }

  function save() {
    var problem = missing();
    if (problem) return message(problem, 'error');
    if (state.busy) return;

    state.busy = true;
    message('Wird gespeichert …');

    var data = clone(state.draft);
    if (!data.restricted) data.groups = {};

    post('creatorSave', { id: state.id, kind: state.kind, data: data }).then(function (res) {
      state.busy = false;
      if (res.error) return message(res.error, 'error');
      state.entries = res.result.entries;
      load(state.entries.filter(function (e) { return e.id === res.result.id; })[0]);
      render();
      message('Gespeichert und sofort im Spiel aktiv.', 'ok');
    }).catch(function () {
      state.busy = false;
      message('Keine Antwort vom Spiel. Bitte noch einmal versuchen.', 'error');
    });
  }

  function remove(btn) {
    if (state.busy) return;
    if (!btn.dataset.sure) {
      btn.dataset.sure = '1';
      btn.textContent = 'Wirklich löschen?';
      if (state.kind === 'stash') message('Der Inhalt des Lagers ist danach nicht mehr erreichbar.', 'error');
      return;
    }
    state.busy = true;
    post('creatorDelete', { id: state.id }).then(function (res) {
      state.busy = false;
      if (res.error) return message(res.error, 'error');
      state.entries = res.result.entries;
      state.draft = null;
      state.id = null;
      state.dirty = false;
      render();
    }).catch(function () {
      state.busy = false;
      message('Keine Antwort vom Spiel. Bitte noch einmal versuchen.', 'error');
    });
  }

  function close() {
    state.open = false;
    root.classList.remove('is-open');
    picker.classList.remove('is-open');
    modelPicker.classList.remove('is-open');
    post('creatorClose').catch(function () {});
  }

  /* ------------------------------------------------------------------------
     Liste
     ------------------------------------------------------------------------ */
  function renderList() {
    clear(tabsEl);
    [['shop', 'Shops'], ['stash', 'Lager']].forEach(function (t) {
      var count = state.entries.filter(function (e) { return e.kind === t[0]; }).length;
      tabsEl.appendChild(button(t[1] + ' (' + count + ')', 'oxc-tab' + (state.kind === t[0] ? ' is-active' : ''), function () {
        if (state.kind === t[0]) return;
        guard('tab-' + t[0], function () {
          state.kind = t[0];
          state.draft = null;
          state.id = null;
          state.dirty = false;
          render();
        });
      }));
    });

    clear(listEl);
    state.entries.filter(function (e) {
      return e.kind === state.kind && norm(e.data.label + ' ' + jobsOf(e.data)).indexOf(norm(state.filter)) !== -1;
    }).forEach(function (e) {
      var places = e.data.locations.length + (e.data.locations.length === 1 ? ' Standort' : ' Standorte');
      var info = e.kind === 'shop' ? (e.data.items.length + ' Items · ' + places) : (e.data.slots + ' Slots · ' + places);
      var b = button(null, 'oxc-entry' + (e.id === state.id ? ' is-active' : ''), function () {
        if (e.id === state.id) return;
        guard('entry-' + e.id, function () { load(e); render(); });
      });
      b.appendChild(el('b', null, e.data.label));
      b.appendChild(el('span', null, info));
      if (jobsOf(e.data)) b.appendChild(el('span', 'oxc-entry-jobs', 'Nur ' + jobsOf(e.data)));
      listEl.appendChild(b);
    });
  }

  /* ------------------------------------------------------------------------
     Formular
     ------------------------------------------------------------------------ */
  function basics(d) {
    var s = section(state.kind === 'shop' ? 'Shop' : 'Lager');
    s.appendChild(el('div', 'oxc-row', [
      field('Name', input('text', d.label, function (v) { d.label = v; }, { maxlength: 60, placeholder: state.kind === 'shop' ? 'z. B. Kiosk am Strand' : 'z. B. Lagerraum' }))
    ]));

    if (state.kind === 'stash') {
      s.appendChild(el('div', 'oxc-row', [
        field('Slots', input('number', d.slots, function (v) { d.slots = v; }, { min: 1, max: 500 })),
        field('Maximales Gewicht in kg', input('number', d.weight / 1000, function (v) { d.weight = v === null ? null : Math.round(v * 1000); }, { min: 1 }))
      ]));
      return s;
    }

    s.appendChild(check('Auf der Karte anzeigen', d.blip.enabled, function (v) { d.blip.enabled = v; renderForm(); }));
    if (d.blip.enabled) {
      var blip = el('div', 'oxc-row', [
        field('Symbol-Nummer', input('number', d.blip.id, function (v) { d.blip.id = v; }, { min: 1 })),
        field('Farbe', input('number', d.blip.colour, function (v) { d.blip.colour = v; }, { min: 0 })),
        field('Größe', input('number', d.blip.scale, function (v) { d.blip.scale = v; }, { min: 0.2, max: 2, step: 0.1 }))
      ]);
      blip.style.marginTop = '1.2vh';
      s.appendChild(blip);
    }
    return s;
  }

  function places(d) {
    var shop = state.kind === 'shop';
    var s = section('Standorte');
    s.appendChild(el('p', 'oxc-hint', (shop ? 'Der Shop öffnet sich' : 'Das Lager öffnet sich')
      + ', wenn man den NPC oder das Prop mit ox_target anschaut. Du kannst mehrere kombinieren, zum Beispiel eine Theke und einen Verkäufer.'));
    s.appendChild(el('div', 'oxc-row', [
      button('NPC hinstellen', 'oxc-btn', function () { openModels('ped'); }),
      button('Neues Prop hinstellen', 'oxc-btn', function () { openModels('prop'); }),
      button('Prop in der Umgebung wählen', 'oxc-btn', function () { place('world'); }),
      button('Nur einen Punkt setzen', 'oxc-btn', function () { place('point'); })
    ]));
    if (!d.locations.length) return s;

    var lines = el('div', 'oxc-lines');
    d.locations.forEach(function (loc, i) {
      var type = loc.type || 'point';
      var name = loc.model ? modelLabel(type, loc.model) : null;
      var coords = [loc.x, loc.y, loc.z].map(function (n) { return Number(n).toFixed(1); }).join(' · ');
      var line = el('div', 'oxc-line', [
        el('div', 'oxc-spot', [
          el('b', null, TYPES[type] + (name || loc.model ? ': ' + (name || loc.model) : '')),
          el('small', null, (name ? loc.model + '  |  ' : '') + coords)
        ])
      ]);
      if (type === 'ped') {
        var behaviour = select(SCENARIOS, loc.scenario, function (v) { loc.scenario = v; });
        behaviour.setAttribute('aria-label', 'Verhalten');
        line.appendChild(behaviour);
      }
      line.appendChild(button(type === 'world' ? 'Anderes wählen' : 'Versetzen', 'oxc-btn is-small', function () { move(loc, i); }));
      line.appendChild(button('Hinteleportieren', 'oxc-btn is-small', function () { post('creatorTeleport', loc).catch(function () {}); }));
      line.appendChild(iconButton('×', 'Standort entfernen', function () { d.locations.splice(i, 1); touch(); renderForm(); }));
      lines.appendChild(line);
    });
    s.appendChild(lines);
    return s;
  }

  // Wem gehört der Inhalt des Lagers?
  function contents(d, s) {
    var options = [['', 'Alle mit Zugriff teilen sich den Inhalt'], ['personal', 'Jeder Spieler hat seinen eigenen Inhalt']];
    if (d.restricted) options.push(['job', 'Jeder Job hat seinen eigenen Inhalt']);
    var value = d.personal ? 'personal' : d.restricted && d.perJob ? 'job' : '';
    s.appendChild(el('div', 'oxc-row', [field('Inhalt', select(options, value, function (v) {
      d.personal = v === 'personal';
      d.perJob = v === 'job';
    }))]));
    if (state.id) s.appendChild(el('p', 'oxc-hint', 'Wenn du das umstellst, startet das Lager leer. Der bisherige Inhalt ist wieder da, sobald du zurückstellst.'));
  }

  function access(d) {
    var s = section('Wer hat Zugriff?');
    var names = Object.keys(d.groups);
    var mode = el('div', 'oxc-tabs oxc-mode');
    [[false, 'Alle Spieler'], [true, 'Nur bestimmte Jobs']].forEach(function (m) {
      var active = !!d.restricted === m[0];
      var b = button(m[1], 'oxc-tab' + (active ? ' is-active' : ''), function () {
        if (active) return;
        d.restricted = m[0];
        touch();
        renderForm();
      });
      b.setAttribute('aria-pressed', String(active));
      mode.appendChild(b);
    });
    s.appendChild(mode);

    if (state.kind === 'stash') contents(d, s);
    if (!d.restricted) return s;

    s.appendChild(el('p', 'oxc-hint', state.kind === 'shop'
      ? 'Andere Spieler können den Shop nicht öffnen und sehen ihn auch nicht auf der Karte. Hingestellte NPCs und Props sehen alle.'
      : 'Andere Spieler können das Lager nicht öffnen. Hingestellte NPCs und Props sehen alle.'));

    if (names.length) {
      var lines = el('div', 'oxc-lines');
      names.forEach(function (name) {
        lines.appendChild(el('div', 'oxc-line', [
          el('span', null, jobLabel(name)),
          el('label', null, [el('span', null, 'ab Rang'), gradeInput(gradesOf(name), d.groups[name], function (v) { d.groups[name] = v || 0; })]),
          iconButton('×', 'Job entfernen', function () { delete d.groups[name]; touch(); renderForm(); })
        ]));
      });
      lines.style.marginBottom = '1.2vh';
      s.appendChild(lines);
    }

    var add = function (name) {
      name = (name || '').trim();
      if (!name || d.groups[name] !== undefined) return;
      d.groups[name] = 0;
      touch();
      renderForm();
    };

    if (state.jobs.length) {
      var options = [['', 'Job hinzufügen …']].concat(state.jobs.filter(function (j) { return d.groups[j.name] === undefined; })
        .map(function (j) { return [j.name, j.label || j.name]; }));
      s.appendChild(el('div', 'oxc-row', [field('Job', select(options, '', add))]));
    } else {
      var text = el('input');
      text.type = 'text';
      text.placeholder = 'Name des Jobs, z. B. police';
      s.appendChild(el('div', 'oxc-row', [text, button('Hinzufügen', 'oxc-btn', function () { add(text.value); })]));
      text.style.flex = '1';
    }
    return s;
  }

  function itemCard(d, entry) {
    var item = state.byName[entry.name];
    var jobs = d.restricted ? Object.keys(d.groups) : [];
    var more = !!(entry.currency || entry.license || (entry.grade && jobs.length));
    var card = el('div', 'oxc-card');
    var extra = el('div', 'oxc-card-more');
    extra.hidden = !more;
    extra.style.display = more ? '' : 'none';

    var toggle = iconButton('⋯', jobs.length ? 'Währung, Lizenz und Rang' : 'Währung und Lizenz', function () {
      var hidden = extra.style.display === 'none';
      extra.style.display = hidden ? '' : 'none';
      extra.hidden = !hidden;
      toggle.classList.toggle('is-active', hidden);
    });
    if (more) toggle.classList.add('is-active');

    card.appendChild(image(item, entry.name));
    card.appendChild(el('div', null, [
      el('div', 'oxc-card-head', [
        el('div', 'oxc-card-name', [el('b', null, item ? item.label : entry.name), el('small', null, entry.name)]),
        toggle,
        iconButton('×', 'Aus dem Shop entfernen', function () {
          d.items.splice(d.items.indexOf(entry), 1);
          touch();
          renderForm();
        })
      ]),
      el('div', 'oxc-card-fields', [
        field('Preis', input('number', entry.price, function (v) {
          entry.price = v;
          card.classList.toggle('is-error', !(v >= 0) || v === null);
        }, { min: 0, placeholder: 'Preis' })),
        field('Bestand', input('number', entry.count, function (v) { entry.count = v; }, { min: 1, placeholder: '∞' }))
      ])
    ]));

    var currency = input('text', entry.currency, function (v) { entry.currency = v.trim() || null; }, { placeholder: 'money', list: 'oxc-items' });
    extra.appendChild(field('Bezahlen mit (Item)', currency));
    extra.appendChild(field('Lizenz', select([['', 'Keine']].concat(state.licenses.map(function (l) { return [l.name, l.label || l.name]; }))
      .concat(entry.license && !state.licenses.some(function (l) { return l.name === entry.license; }) ? [[entry.license, entry.license]] : []),
      entry.license, function (v) { entry.license = v || null; })));
    // Ränge gibt es nur in Job-Shops. Bei mehreren Jobs gilt die Zahl für alle, deshalb dort ohne Namen.
    if (jobs.length) {
      extra.appendChild(field('Ab Rang', gradeInput(jobs.length === 1 ? gradesOf(jobs[0]) : [], entry.grade, function (v) { entry.grade = v || null; }, 'Alle Ränge')));
    }
    card.appendChild(extra);
    return card;
  }

  function goods(d) {
    var s = section('Items (' + d.items.length + ')', button('Items auswählen', 'oxc-btn is-small is-primary', openPicker));
    if (!d.items.length) {
      s.appendChild(el('p', 'oxc-hint', 'Wähle die Items aus und trage danach die Preise ein.'));
      return s;
    }
    s.appendChild(el('p', 'oxc-hint', 'Leerer Bestand bedeutet unbegrenzt. Ein begrenzter Bestand füllt sich beim Neustart wieder auf.'));
    var cards = el('div', 'oxc-cards');
    d.items.forEach(function (entry) { cards.appendChild(itemCard(d, entry)); });
    s.appendChild(cards);
    return s;
  }

  function renderForm() {
    var scroll = formEl.scrollTop;
    clear(formEl);
    clear(footEl);

    var d = state.draft;
    msgEl = el('div', 'oxc-msg');
    footEl.appendChild(msgEl);

    if (!d) {
      var shop = state.kind === 'shop';
      formEl.appendChild(el('div', 'oxc-empty', [
        el('p', null, shop ? 'Wähle links einen Shop aus oder erstelle einen neuen. Hier stehen nur Shops aus dem Creator, die aus data/shops.lua bleiben wie sie sind.'
          : 'Wähle links ein Lager aus oder erstelle ein neues. Hier stehen nur Lager aus dem Creator, die aus data/stashes.lua bleiben wie sie sind.'),
        button(shop ? 'Neuer Shop' : 'Neues Lager', 'oxc-btn is-primary', function () { create(state.kind); })
      ]));
      footEl.appendChild(button('Schließen', 'oxc-btn', close));
      return;
    }

    formEl.appendChild(basics(d));
    formEl.appendChild(access(d));
    formEl.appendChild(places(d));
    if (state.kind === 'shop') formEl.appendChild(goods(d));
    formEl.scrollTop = scroll;

    if (state.id) {
      var del = button('Löschen', 'oxc-btn is-danger', function () { remove(del); });
      footEl.appendChild(del);
    }
    footEl.appendChild(button('Schließen', 'oxc-btn', function () { guard('close', close); }));
    footEl.appendChild(button('Speichern', 'oxc-btn is-primary', save));
  }

  function render() { renderList(); renderForm(); }

  /* ------------------------------------------------------------------------
     Item-Auswahl
     ------------------------------------------------------------------------ */
  function openPicker() {
    picker.classList.add('is-open');
    pickSearch.value = '';
    updatePicker();
    pickSearch.focus();
  }

  function closePicker() {
    picker.classList.remove('is-open');
    renderForm();
  }

  function selected(name) { return state.draft.items.filter(function (i) { return i.name === name; })[0]; }

  function updateCount() {
    var n = state.draft.items.length;
    pickCount.textContent = n + (n === 1 ? ' Item im Shop' : ' Items im Shop');
  }

  function appendChunk() {
    state.matches.slice(state.shown, state.shown + CHUNK).forEach(function (item) {
      var b = button(null, 'oxc-pick' + (selected(item.name) ? ' is-active' : ''), function () {
        var entry = selected(item.name);
        if (entry) state.draft.items.splice(state.draft.items.indexOf(entry), 1);
        else state.draft.items.push({ name: item.name, price: null });
        b.classList.toggle('is-active', !entry);
        b.setAttribute('aria-pressed', String(!entry));
        touch();
        updateCount();
      });
      b.appendChild(image(item));
      b.appendChild(el('b', null, item.label));
      b.appendChild(el('small', null, item.name));
      grid.appendChild(b);
    });
    state.shown += CHUNK;
  }

  function updatePicker() {
    var q = norm(pickSearch.value).trim();
    state.matches = state.items.filter(function (i) {
      if (state.pickFilter === 'weapon' && i.kind !== 'weapon') return false;
      if (state.pickFilter === 'ammo' && i.kind !== 'ammo') return false;
      if (state.pickFilter === 'item' && i.kind) return false;
      return !q || norm(i.label).indexOf(q) !== -1 || norm(i.name).indexOf(q) !== -1;
    });
    state.shown = 0;
    clear(grid);
    grid.scrollTop = 0;
    if (!state.matches.length) grid.appendChild(el('p', 'oxc-hint', 'Kein Item gefunden.'));
    appendChunk();
    updateCount();
  }

  /* ------------------------------------------------------------------------
     NPC- und Prop-Auswahl
     ------------------------------------------------------------------------ */
  function curated(kind) {
    return kind === 'ped' ? [['Vorschläge', PEDS]] : PROPS;
  }

  function modelLabel(kind, model) {
    var found = null;
    curated(kind === 'ped' ? 'ped' : 'prop').forEach(function (g) {
      g[1].forEach(function (m) { if (m[0] === model) found = m[1]; });
    });
    return found;
  }

  // Nur Models anbieten, die es im Spiel wirklich gibt. Einmal pro Sitzung geprüft.
  function loadModels() {
    if (state.models) return;
    var all = window.oxCreatorModels || { props: [], peds: [] };
    state.models = { prop: all.props, ped: all.peds, missing: {} };
    post('creatorModels', { props: all.props, peds: all.peds }).then(function (missing) {
      if (!Array.isArray(missing) || !missing.length) return;
      var gone = state.models.missing;
      missing.forEach(function (name) { gone[name] = true; });
      ['prop', 'ped'].forEach(function (k) { state.models[k] = state.models[k].filter(function (n) { return !gone[n]; }); });
      if (modelPicker.classList.contains('is-open')) updateModels();
    }).catch(function () {});
  }

  function openModels(kind) {
    state.modelKind = kind;
    modelTitle.textContent = kind === 'ped' ? 'NPC auswählen' : 'Prop auswählen';
    modelSearch.placeholder = kind === 'ped' ? 'Suchen, z. B. shop, cop oder ein eigenes Model' : 'Suchen, z. B. counter, vend, safe oder ein eigenes Model';
    modelSearch.value = '';
    modelPicker.classList.add('is-open');
    loadModels();
    updateModels();
    modelSearch.focus();
  }

  function closeModels() { modelPicker.classList.remove('is-open'); }

  function updateModels() {
    var kind = state.modelKind;
    var q = norm(modelSearch.value).trim();
    var words = q.split(/\s+/);
    var list = [];
    var used = {};
    var hit = function (text) { return words.every(function (w) { return norm(text).indexOf(w) !== -1; }); };

    curated(kind).forEach(function (g) {
      g[1].forEach(function (m) {
        if (state.models.missing[m[0]] || !hit(m[0] + ' ' + m[1] + ' ' + g[0])) return;
        used[m[0]] = true;
        list.push({ model: m[0], label: m[1], group: g[0] });
      });
    });
    state.models[kind].forEach(function (name) {
      if (!used[name] && hit(name)) list.push({ model: name, group: kind === 'ped' ? 'Alle NPCs' : 'Alle Props' });
    });
    // Addon-Models stehen in keiner Liste
    if (q.length > 2 && /^[\w-]+$/.test(q) && !list.some(function (m) { return m.model === q; })) {
      list.push({ model: q, label: 'Eigenes Model', group: 'Eigenes Model' });
    }

    state.modelMatches = list;
    state.modelShown = 0;
    clear(modelGrid);
    modelGrid.scrollTop = 0;
    if (!list.length) modelGrid.appendChild(el('p', 'oxc-hint', 'Kein Model gefunden.'));
    appendModels();
  }

  function appendModels() {
    var list = state.modelMatches;
    var end = Math.min(state.modelShown + CHUNK * 2, list.length);
    for (var i = state.modelShown; i < end; i++) {
      if (!i || list[i].group !== list[i - 1].group) modelGrid.appendChild(el('h4', null, list[i].group));
      modelGrid.appendChild(modelCard(i));
    }
    state.modelShown = end;
  }

  function modelCard(i) {
    var m = state.modelMatches[i];
    var b = button(null, 'oxc-pick', function () {
      var start = Math.max(0, i - 200);
      var models = state.modelMatches.slice(start, i + 200).map(function (x) { return x.model; });
      closeModels();
      place(state.modelKind, models, i - start + 1);
    });
    b.appendChild(el('b', null, m.label || m.model));
    if (m.label) b.appendChild(el('small', null, m.model));
    return b;
  }

  function place(type, models, index, moving, heading) {
    if (state.busy) return;
    state.moving = moving === undefined ? null : moving;
    post('creatorPlace', { type: type, models: models || [], index: index || 1, heading: heading }).catch(function () {});
  }

  // Beim Versetzen stehen dieselben Vorschläge zum Durchblättern bereit
  function move(loc, i) {
    if (loc.type !== 'ped' && loc.type !== 'prop') return place(loc.type || 'point', [], 1, i);
    var models = [loc.model];
    curated(loc.type).forEach(function (g) { g[1].forEach(function (m) { if (m[0] !== loc.model) models.push(m[0]); }); });
    place(loc.type, models, 1, i, loc.h);
  }

  /* ------------------------------------------------------------------------
     Aufbau
     ------------------------------------------------------------------------ */
  function build() {
    if (root) return;
    root = el('div', 'oxc');

    tabsEl = el('div', 'oxc-tabs');
    listEl = el('div', 'oxc-list');
    formEl = el('div', 'oxc-form');
    footEl = el('div', 'oxc-foot');

    var search = el('input');
    search.type = 'text';
    search.placeholder = 'Suchen';
    search.addEventListener('input', function () { state.filter = search.value; renderList(); });

    var side = el('aside', 'oxc-side', [
      el('h2', 'oxc-title', 'Creator'), tabsEl, search, listEl,
      button('Neu erstellen', 'oxc-btn is-primary', function () { guard('new', function () { create(state.kind); }); })
    ]);

    pickSearch = el('input');
    pickSearch.type = 'text';
    pickSearch.placeholder = 'Item suchen';
    pickSearch.addEventListener('input', updatePicker);
    pickCount = el('span', 'oxc-msg');
    pickCount.style.flex = 'none';
    grid = el('div', 'oxc-grid');
    grid.addEventListener('scroll', function () {
      if (state.shown < state.matches.length && grid.scrollTop + grid.clientHeight > grid.scrollHeight - 400) appendChunk();
    });

    var filter = el('div', 'oxc-filter');
    [['all', 'Alle'], ['item', 'Items'], ['weapon', 'Waffen'], ['ammo', 'Munition & Aufsätze']].forEach(function (f) {
      var b = button(f[1], 'oxc-tab' + (f[0] === 'all' ? ' is-active' : ''), function () {
        state.pickFilter = f[0];
        Array.prototype.forEach.call(filter.children, function (c) { c.classList.toggle('is-active', c === b); });
        updatePicker();
      });
      b.style.padding = '0.8vh 1.2vh';
      filter.appendChild(b);
    });

    picker = el('div', 'oxc-picker', [
      el('header', null, [el('h3', null, 'Items auswählen'), pickSearch, filter, pickCount, button('Fertig', 'oxc-btn is-primary', closePicker)]),
      grid
    ]);

    modelSearch = el('input');
    modelSearch.type = 'text';
    modelSearch.addEventListener('input', updateModels);
    modelTitle = el('h3');
    modelGrid = el('div', 'oxc-grid oxc-models');
    modelGrid.addEventListener('scroll', function () {
      if (state.modelShown < state.modelMatches.length && modelGrid.scrollTop + modelGrid.clientHeight > modelGrid.scrollHeight - 400) appendModels();
    });
    modelPicker = el('div', 'oxc-picker', [
      el('header', null, [modelTitle, modelSearch, button('Abbrechen', 'oxc-btn', closeModels)]),
      el('p', 'oxc-hint oxc-picker-hint', 'Klick auf einen Namen, dann siehst du das Model direkt im Spiel. Mit den Pfeiltasten ← → blätterst du dort durch die Liste weiter.'),
      modelGrid
    ]);

    var datalist = el('datalist');
    datalist.id = 'oxc-items';

    root.appendChild(el('div', 'oxc-panel', [side, el('main', 'oxc-main', [formEl, footEl]), picker, modelPicker, datalist]));
    document.body.appendChild(root);
  }

  function open(d) {
    build();
    state.items = d.items || [];
    state.byName = {};
    var datalist = root.querySelector('#oxc-items');
    clear(datalist);
    state.items.forEach(function (i) {
      state.byName[i.name] = i;
      if (!i.kind) {
        var o = el('option', null, i.label);
        o.value = i.name;
        datalist.appendChild(o);
      }
    });
    state.entries = Array.isArray(d.entries) ? d.entries : [];
    state.jobs = Array.isArray(d.jobs) ? d.jobs : [];
    state.licenses = Array.isArray(d.licenses) ? d.licenses : [];
    state.draft = null;
    state.id = null;
    state.dirty = false;
    state.busy = false;
    state.open = true;
    render();
    root.classList.add('is-open');
  }

  window.addEventListener('message', function (e) {
    var m = e.data;
    if (!m || m.action !== 'oxCreator') return;
    var d = m.data || {};
    if (d.open) return open(d);
    if (!root || !state.open) return;
    if (d.visible !== undefined) root.classList.toggle('is-open', d.visible);
    if (d.placed && state.draft) {
      var moved = state.draft.locations[state.moving];
      if (moved) {
        if (d.placed.type === 'ped') d.placed.scenario = moved.scenario;
        state.draft.locations[state.moving] = d.placed;
      } else {
        state.draft.locations.push(d.placed);
      }
      touch();
      renderForm();
      message(moved ? 'Standort geändert. Speichern nicht vergessen.' : 'Standort hinzugefügt. Speichern nicht vergessen.');
    }
  });

  window.addEventListener('keydown', function (e) {
    if (!state.open || !root.classList.contains('is-open') || e.key !== 'Escape') return;
    e.preventDefault();
    e.stopPropagation();
    if (modelPicker.classList.contains('is-open')) closeModels();
    else if (picker.classList.contains('is-open')) closePicker();
    else guard('close', close);
  }, true);
})();
