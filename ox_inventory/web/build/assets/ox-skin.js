/* ==========================================================================
   OX-SKIN  ·  Begleit-Script für ox-skin.css
   --------------------------------------------------------------------------
   Was dieses Script macht (und warum es nötig ist):
   Das ox_inventory-UI ist in React gebaut. Viele Informationen – z. B. die
   Haltbarkeit eines Items oder welches Item in einem Slot liegt – stehen nur
   als Inline-Style im HTML (Balkenbreite in %, Bild-URL). CSS allein kann
   damit nicht rechnen. Dieses Script liest diese Werte aus und schreibt sie
   als Daten-Attribute an die Elemente, z. B.:

     <div class="inventory-slot"
          data-oxs-item="weapon_pistol"   ← Item-Name (aus der Bild-URL)
          data-oxs-cat="weapon"           ← Kategorie (siehe CATEGORIES unten)
          data-oxs-kind="weapon"          ← weapon | equipment
          data-oxs-dura="critical">       ← good | worn | critical | broken

   Auf diese Attribute reagiert ox-skin.css. Außerdem baut das Script das
   Bearbeitungsmenü (Zahnrad oder Befehl /invconfig), über das Spieler Theme,
   Größe, Layout, Kompaktmodus und alle Farben selbst wählen. Die Auswahl wird pro Spieler lokal
   gespeichert (localStorage der NUI) und bleibt nach Reconnect erhalten.

   Du musst NICHTS neu bauen (kein npm, kein yarn). Datei einfach neben die
   CSS legen und in index.html einbinden – siehe ANLEITUNG.md.
   ========================================================================== */
(function () {
  'use strict';

  /* ------------------------------------------------------------------------
     1) SERVER-EINSTELLUNGEN  –  hier passt du als Server-Owner alles an
     ------------------------------------------------------------------------ */
  var CONFIG = {
    // Standardwerte für Spieler, die noch nichts eingestellt haben.
    // Alle weiteren Optionen (und ihre möglichen Werte) stehen weiter unten
    // in BASE_DEFAULTS – du kannst jede davon hier eintragen, z. B.
    //   bgOpacity: 0.6, font: 'inter', shape: 'round', cols: 6
    defaults: {
      theme: 'sunset',    // 'sunset' | 'cyber' | 'minimal' | 'glass'
      scale: 1,           // 0.7 – 1.4  (1 = Originalgröße)
      layout: 'dual',     // 'dual' (zweiseitig) | 'single' (einseitig)
      compact: false,     // Minimalist-Modus: kleinere Slots, keine Namen
      focus: true,        // andere Slots abdunkeln, wenn man über ein Item fährt
      categories: true,   // farbige Kategorie-Akzente
      bgOpacity: 1,       // Deckkraft der Inventar-Fläche: 1 = deckend, 0 = unsichtbar
      slotOpacity: 1      // Deckkraft der Slots
    },

    // false = Spieler können nichts ändern (kein Zahnrad, /invconfig ohne Wirkung)
    allowPlayerSettings: true,

    // Zahnrad-Button im Inventar anzeigen? (false = Menü nur über /invconfig)
    showGearButton: true,

    // Grenzen der Größen-Regler im Menü
    scaleMin: 0.7,
    scaleMax: 1.4,

    // Haltbarkeit in %: ab wann gilt ein Item als "abgenutzt" / "kritisch"
    durability: { worn: 50, critical: 20 },

    // Gewicht in % der Maximallast: ab wann Warnstufe / hohe Stufe
    weight: { warn: 60, high: 85 },

    // Einstellungen auf dem Server (Datenbank) speichern? Dafür muss
    // oxskin_server.lua geladen sein. false = nur lokal im FiveM des Spielers.
    serverSync: true,

    // Lokaler Zwischenspeicher (sorgt für sofortiges Laden ohne Flackern)
    storageKey: 'oxs-settings-v1',

    // Design-Version. ERHÖHEN = alle Spieler bekommen einmalig wieder das Standard-Design
    // (Theme + eigene Farben werden zurückgesetzt, übrige Einstellungen bleiben).
    rev: 2
  };

  /* ------------------------------------------------------------------------
     2) ITEM-KATEGORIEN
     ------------------------------------------------------------------------
     So funktionieren die Einträge (Groß/Klein egal):
       'bandage'      → genau dieses Item
       'weapon_*'     → alles, was mit "weapon_" BEGINNT
       '*_cooked'     → alles, was mit "_cooked" ENDET
       '*burger*'     → alles, was "burger" irgendwo ENTHÄLT
     Die Reihenfolge zählt: Die erste passende Kategorie gewinnt.
     Die Farben stehen in ox-skin.css unter "--oxs-cat-…".
     ------------------------------------------------------------------------ */
  var OVERRIDES = {
    // Einzelne Items fest einer Kategorie zuweisen (schlägt alle Regeln)
    casino_coke: 'food', casino_luckypotion: 'food',
    water_can: 'tool', water_canister: 'tool', water_bottle: 'food',
    fishingrod: 'tool', fishing_rod: 'tool', premium_fishing_rod: 'tool', basic_rod: 'tool',
    ice: 'food', icecube: 'food', icetea: 'food', eis: 'food',
    cleaning_spray: 'tool', cleaning_alcohol: 'tool',
    coke_table: 'tool', meth_table: 'tool', weed_table: 'tool', chem_table: 'tool',
    meth_oven: 'tool', coke_oven: 'tool', meth_cooking_table: 'tool', methlab: 'tool', moonlab: 'tool',
    drug_test_kit: 'tool', advanced_drug_test_kit: 'tool', hackfleisch: 'food',
    // 'none' = bewusst KEINE Kategorie
    goldfish: 'none', packaged_plank: 'none', burgerstand: 'none', hotdogstand: 'none'
  };

  var CATEGORIES = [
    ['weapon', [
      'weapon_*', 'waffe_*', 'ammo-*', 'ammo_*', 'box_ammo_*', 'weapon_parts', 'mag_*', 'speedloader_*',
      'c4', 'bomb', 'explosive_charge', 'thermite_charge', 'thermal_charge',
      'riotshield*', '*_riot_shield', 'spikes', 'spike_strips'
    ]],
    ['medical', [
      'bandage', 'medikit', 'pflaster', 'gauze', 'tourniquet', 'quickclot', 'splint',
      '*_bandage', '*brace', 'spritze*', 'syringe', 'ibuprofen', 'voltaren', 'morphin*',
      'oxycodon', 'epinephrine', 'schmerzmittel', 'heilsalbe', 'antidepressiva', 'beruhigung',
      'bp_medication', 'glucose', '*_infusion', 'oxygen_mask', 'bag_valve_mask', 'fiebermesser',
      'skalpell', 'xray', 'kruecke', 'crutch', 'rollstuhl', 'wheelchair', 'stretcher',
      'rescue_*', 'pulse_*', 'blood_pressure', 'glucose_meter', 'cast_*', 'plant_medicine',
      'reizdarm', 'abfuhrmittel', 'babypille', 'anesthetic'
    ]],
    ['drug', [
      '*weed*', '*joint*', '*coke*', '*meth*', '*heroin*', '*opium*', '*lsd*', '*ecstasy*',
      'crack*', '*ketamine*', '*fentanyl*', 'lean', 'lean_*', 'drug_*', '*_bud', '*_trimmed_bud',
      'mountain_coca*', 'coca_leaf', 'desert_ephedra*', 'ephedra_leaf', 'blue_spore*',
      'herbal_stimulant*', 'mushroom_powder', 'mushroom_chocolate', 'mushrooms', 'dried_mushroom', 'mushroom_baggy',
      'poppy_*', 'purple_poppy*', 'cocaine*', 'baggies', 'empty_baggy', 'mushroom_seed',
      'radioactive_*', 'acapulcogold*', 'og_kush*', 'white_widow*',
      'purple_haze*', 'blue_dream*', 'gelato*', 'amnesia*', 'sourdiesel*', 'stinger*'
    ]],
    ['document', [
      'weaponlic', 'drivinglic', 'identitycard', 'id_card*', 'badge', 'badge_*', 'contract', 'document', 'paper_blank',
      'newspaper', 'businesscard', 'search_warrant', 'code_list', 'schatzkarte', 'book',
      'dealer_guide_book', 'gym_membership', 'mbaticket_*', '*keycard*', 'keys_*', 'car_key',
      'secure_card', 'scard_*', 'sim_card', 'scratchcard', 'printer_paper', 'evidence_bag'
    ]],
    ['valuable', [
      'moneybag', 'dufflebag_*', 'cashcase',
      'money', 'black_money', 'um_money', 'bag_blackmoney', '*_cent', '1_dollar', 'goldcoin',
      'gold*', 'silver*', 'platin*', 'diamond*', 'ruby*', 'emerald*', 'jewels', '*ring',
      'crowex*', 'piraten*', '*_ore', 'iron', 'copper', 'aluminium', 'iron_bar', 'casino_*chip*',
      'casino_chips', 'matris_coin', 'old_coin', 'ancient_relic', 'gold_watch', 'share*'
    ]],
    ['food', [
      // Essen
      '*burger*', '*pizza*', '*sandwich*', '*semmel*', '*donut*', '*hotdog*', '*waffel*',
      '*sushi*', '*steak*', '*_cooked', 'cooked_*', 'packaged_*', 'bread', 'brezel', 'toastbrot',
      'fladenbrot', 'bun', 'hdbun', '*chocolate*', 'chips', 'croissant', '*cookie*', 'churro',
      'tiramisu', 'schokotor', 'sahnetor', 'erdbeertor', 'eis*', 'icecream_*', 'apfel', 'apple', 'banan*', 'ananas', 'pfirsich',
      'avocado', 'melone', 'mango', 'kirschen', 'orange', 'tomato', 'cheese', 'salami', 'ham',
      'wurst', 'mre_*', 'pancake', 'pasta', 'nudeln', 'noodles', 'reis', 'doner', 'pide', 'durum',
      'salat', 'schnitzel', 'pommes', 'fr_fries', 'cupcake', 'burek', 'cevapi', 'sarma',
      'pljeskavica', 'grilplata', 'fishandchips', 'dinofishsticks', 'seafood', 'shrimp*',
      'smore', 'zwiebelringe', 'bruschetta', 'chickennuggets', 'grillhaenchen', 'sportlunch',
      'xmascookie*', 'candy*', 'phatc_*', 'ps_qs', 'erdbeere', 'lime', 'dragonfruit', 'jogurt',
      'raw_beef', 'raw_chicken', 'meat', 'ketchup', 'senf', 'zucker', 'sugar', 'caramel', 'cream',
      'gurken', 'zwiebel', 'potato', 'weintrauben*', 'raspberry', 'tomatenpassiert', 'semmelbroesel',
      'cornflakes', 'instantnudeln', '*suppe', '*dose', 'dosenravioli', 'eier_pack', 'obstmix', 'gummibaerchen', '*_riegel',
      'kaugummi', 'kekse', 'erdnuesse', 'muesliriegel',
      // Getränke
      'mineralwasser', 'limo_flasche', 'kakao', 'pisswasser',
      'water', 'cola', 'ecola', 'sprunk', 'coffe*', 'coffee_*', 'espresso', 'cappuccino', 'latte',
      'americano', 'mocha', 'macchiato', 'frappe', 'irish_coffee', 'milk', 'milkshake*', '*saft',
      'smoothie', '*beer*', '*wine*', 'wine_*', 'whisk*', 'vodka*', 'tequila', 'gin', 'gintonic',
      'cocktail_*', 'rumcola', 'pinacolada', 'absynthe', 'moonshine', 'schaumwein', 'radler',
      'xrade*', 'protein_shake', 'drpepper', 'reddoge', 'limunada', 'cedevita', 'cockta',
      'skycola', 'kahva', 'eggnog', 'hotchoc', 'orangotang', 'ejunk', 'xeon', 'pulsar', 'sprite',
      'bb_*', 'bg_*', 'bs_*', 'cb_*', 'cg_*', 'rb_*', 'tb_*', 'tg_*', 'ts_*', 'vb_*', 'vg_*',
      'vs_*', 'wb_*', 'wg_*', 'ws_*', 'rwine', 'wwine', 'casino_beer', 'casino_burger',
      'casino_coffee', 'casino_donut', 'casino_sandwitch', 'casino_sprite', 'casino_psqs',
      'casino_ego_chaser', 'coffee_cup'
    ]],
    ['tool', [
      'lockpick', 'advanced_lockpick', 'bobbypin', 'drill*', 'laptop*', 'kabelschneider',
      'wire_cutter', 'bolt_cutters', 'schere', 'schraubenzieher*', 'screwdriverset', 'crowbar',
      'blowtorch', 'welder', 'fixtool', 'fix_kit', 'repair_kit', 'toolbox', 'lug_wrench',
      'jumper_cable', 'spare_tire', 'pickaxe', 'shovel', 'schaufel', 'small_shovel', 'trowel',
      'metal_detector', 'binoculars', 'radio', 'phone', 'burner_phone', 'phone_burner',
      '*_phone', 'tablet', '*_tablet', 'mdt', 'hack*', 'signal_*', 'gps_tracker', 'lighter',
      'handcuff*', 'zipties', 'cable_tie', 'rope', 'kabel', 'powerbank', 'ladeakku',
      'flashlight', 'underwater_torch', 'sonar', 'camera_*', 'spray*', 'fire_*', 'glas_hammer',
      'hydrualic_spreader', 'hedge_trimmer', 'garden_scissors', 'trimming_shears',
      'precision_scissors', 'digital_scale', 'scale', 'grinder', 'breathalyzer', 'ethylotest',
      '*_scanner', '*analyzer', 'metal_detector', 'worklight', '*_kit', '*kit'
    ]]
  ];

  /* Ausrüstung = bekommt den Cyan-Glow (Waffen bekommen automatisch Gold) */
  var EQUIPMENT = [
    'armor', 'armour', 'bodyarmor_*', 'kevlar', 'armor_plating', 'parachute', 'fallschirm*',
    'backpack', 'rescue_backpack', 'gas_mask', 'scuba_gear', 'divingsuit', '*_goggles',
    'bodycam', 'radio', 'phone', 'gloves', 'fire_protective_mask', 'fire_air_bottle'
  ];

  /* ========================================================================
     AB HIER: Technik. Normalerweise musst du darunter nichts ändern.
     ======================================================================== */

  var html = document.documentElement;
  var hasOwn = Object.prototype.hasOwnProperty;

  /* --- Wildcard-Muster → RegExp ------------------------------------------ */
  function toRegex(pattern) {
    var esc = String(pattern).toLowerCase().replace(/[.+?^${}()|[\]\\]/g, '\\$&').replace(/\*/g, '.*');
    return new RegExp('^' + esc + '$');
  }
  var CAT_RULES = CATEGORIES.map(function (c) { return [c[0], c[1].map(toRegex)]; });
  var EQUIP_RULES = EQUIPMENT.map(toRegex);
  var classifyCache = {};

  function anyMatch(rules, name) {
    for (var i = 0; i < rules.length; i++) if (rules[i].test(name)) return true;
    return false;
  }

  function classify(name) {
    if (hasOwn.call(classifyCache, name)) return classifyCache[name];
    var cat = hasOwn.call(OVERRIDES, name) ? OVERRIDES[name] : '';
    for (var i = 0; !cat && i < CAT_RULES.length; i++) {
      if (anyMatch(CAT_RULES[i][1], name)) cat = CAT_RULES[i][0];
    }
    if (cat === 'none') cat = '';
    var isWeapon = /^weapon_/.test(name) && !/^weapon_(parts|clean_kit)$/.test(name);
    var kind = isWeapon ? 'weapon' : (anyMatch(EQUIP_RULES, name) ? 'equipment' : '');
    return (classifyCache[name] = { cat: cat, kind: kind });
  }

  /* --- kleine Helfer ----------------------------------------------------- */
  // Attribut nur schreiben, wenn es sich ändert (verhindert Endlosschleifen)
  function setAttr(el, attr, value) {
    if (value === null || value === undefined || value === '') {
      if (el.hasAttribute(attr)) el.removeAttribute(attr);
    } else if (el.getAttribute(attr) !== String(value)) {
      el.setAttribute(attr, value);
    }
  }
  function setVar(el, prop, value) {
    if (el.style.getPropertyValue(prop) !== String(value)) el.style.setProperty(prop, value);
  }
  function clamp(v, a, b) { return Math.min(b, Math.max(a, v)); }
  function percentOf(bar) {
    var inner = bar && bar.firstElementChild;
    if (!inner) return null;
    var p = parseFloat(inner.style.width);
    return isNaN(p) ? null : p;
  }

  /* --- Item-Name aus der Hintergrund-Bild-URL lesen ---------------------- */
  function itemNameFromSlot(slot) {
    var bg = slot.style.backgroundImage || '';
    var m = bg.match(/\/([^\/"')]+?)\.(?:png|webp|jpe?g|gif)/i);
    if (!m) return '';
    try { return decodeURIComponent(m[1]).toLowerCase(); } catch (e) { return m[1].toLowerCase(); }
  }

  /* --- einen Slot dekorieren --------------------------------------------- */
  function decorateSlot(slot) {
    var filled = !!slot.firstElementChild;
    var name = filled ? itemNameFromSlot(slot) : '';
    var info = name ? classify(name) : { cat: '', kind: '' };

    setAttr(slot, 'data-oxs-item', name);
    setAttr(slot, 'data-oxs-cat', info.cat);
    setAttr(slot, 'data-oxs-kind', info.kind);

    // Drag-Ziel erkennen (React setzt dann einen gestrichelten Inline-Rahmen)
    setAttr(slot, 'data-oxs-over', /dashed/.test(slot.style.border || '') ? '1' : '');

    // Haltbarkeit
    var bar = filled ? slot.querySelector('.durability-bar') : null;
    var p = percentOf(bar);
    if (p === null) {
      setAttr(slot, 'data-oxs-dura', '');
      return;
    }
    var tier = p <= 0 ? 'broken'
      : p < CONFIG.durability.critical ? 'critical'
      : p < CONFIG.durability.worn ? 'worn' : 'good';
    setAttr(slot, 'data-oxs-dura', tier);
    // Farbton für den Balken: 0 = Rot, ~60 = Gelb, ~130 = Grün
    var hue = p < CONFIG.durability.critical ? 0 : Math.round(20 + (clamp(p, 20, 100) - 20) / 80 * 110);
    setVar(bar, '--oxs-hue', hue);
  }

  /* --- Inventar-Panel (Spieler oder Zweitinventar) dekorieren ------------ */
  function decoratePanel(panel, role) {
    setAttr(panel, 'data-oxs-role', role);

    var bar = panel.querySelector('.weight-bar');
    var p = percentOf(bar);
    if (p === null) p = 0;
    var level = p > 100 ? 'over'
      : p >= 99.5 ? 'full'
      : p >= CONFIG.weight.high ? 'high'
      : p >= CONFIG.weight.warn ? 'warn' : 'ok';
    setAttr(panel, 'data-oxs-weight', level);
    // 130 (Grün) → 60 (Gelb) → 0 (Rot)
    setVar(panel, '--oxs-weight-hue', Math.round(130 - clamp(p, 0, 100) * 1.3));

    var anyItem = panel.querySelector('.inventory-slot > .item-slot-wrapper');
    setAttr(panel, 'data-oxs-empty', anyItem ? '' : '1');
  }

  /* --- Gesamt-Scan (gebündelt per requestAnimationFrame) ----------------- */
  var scheduled = false;
  var wasOpen = false;
  function schedule() {
    if (scheduled) return;
    scheduled = true;
    (window.requestAnimationFrame || setTimeout)(scan);
  }

  function scan() {
    scheduled = false;
    var wrapper = document.querySelector('.inventory-wrapper');

    if (wrapper) {
      var panels = wrapper.querySelectorAll(':scope > .inventory-grid-wrapper');
      for (var i = 0; i < panels.length; i++) decoratePanel(panels[i], i === 0 ? 'player' : 'secondary');
    }

    var slots = document.querySelectorAll('.inventory-slot, .hotbar-item-slot');
    for (var j = 0; j < slots.length; j++) decorateSlot(slots[j]);

    setAttr(html, 'data-oxs-open', wrapper ? '1' : '');
    // Inventar wurde geschlossen → Bearbeitungsmenü ebenfalls schließen
    if (wasOpen && !wrapper && ui) closeMenu();
    wasOpen = !!wrapper;
    setAttr(html, 'data-oxs-dragging', document.querySelector('.item-drag-preview') ? '1' : '');
    if (!wrapper) clearFocus();
  }

  /* --- Fokus-Abdunklung: merkt sich, ob man gerade über einem Item ist --- */
  var focusWrapper = null;
  function clearFocus() {
    if (focusWrapper) { focusWrapper.removeAttribute('data-oxs-focus'); focusWrapper = null; }
  }
  document.addEventListener('mouseover', function (e) {
    var t = e.target;
    var slot = t && t.closest ? t.closest('.inventory-slot') : null;
    if (slot && slot.firstElementChild) {
      var w = slot.closest('.inventory-wrapper');
      if (w && w !== focusWrapper) { clearFocus(); focusWrapper = w; }
      if (w) w.setAttribute('data-oxs-focus', '1');
    } else {
      clearFocus();
    }
  }, true);

  /* --- NUI-Nachrichten mitlesen ------------------------------------------ */
  window.addEventListener('message', function (e) {
    var msg = e.data;
    if (!msg || typeof msg !== 'object') return;

    // Typ des Zweitinventars (trunk, stash, drop …)
    if (msg.action === 'setupInventory' && msg.data && msg.data.rightInventory) {
      setAttr(html, 'data-oxs-secondary', String(msg.data.rightInventory.type || ''));
    }

    // Befehle aus Lua (oxskin_client.lua → /invconfig):
    //   { openMenu = true, tab = 'colors' }   Menü öffnen (design|layout|display|colors)
    //   { move = true }                       direkt den Verschiebe-Modus starten
    //   { reset = true }                      alles zurücksetzen
    //   { theme = 'glass', scale = 0.9 }      Werte setzen
    if (msg.action === 'oxSkin' && msg.data && typeof msg.data === 'object') {
      var d = msg.data;
      if (d.reset) { apply(defaultSettings(), true); return; }
      if (hasOwn.call(d, 'load')) { receiveServerSettings(d.load); return; }
      var patch = {}, k, changed = false;
      for (k in d) if (hasOwn.call(d, k) && ['openMenu', 'tab', 'move'].indexOf(k) < 0 && d[k] !== null && d[k] !== undefined) {
        patch[k] = d[k]; changed = true;
      }
      if (changed) apply(merge(settings, patch), true);
      if (d.openMenu) openMenu(d.tab);
      if (d.move) { openMenu('layout'); startMove(); }
    }
  });

  /* ========================================================================
     EINSTELLUNGEN laden / speichern / anwenden
     ======================================================================== */
  function merge(a, b) {
    var o = {}, k;
    for (k in a) if (hasOwn.call(a, k)) o[k] = a[k];
    for (k in b) if (hasOwn.call(b, k)) o[k] = b[k];
    return o;
  }
  function clone(o) { return JSON.parse(JSON.stringify(o)); }

  /* Alle Optionen mit ihren Standardwerten. CONFIG.defaults überschreibt
     diese Werte – dort trägst du als Server-Owner deine Wünsche ein.        */
  var BASE_DEFAULTS = {
    theme: 'sunset', scale: 1, layout: 'dual', compact: false, focus: true, categories: true,
    // Design
    font: 'theme',        // theme | rajdhani | inter | outfit | roboto | chakra | exo | montserrat | orbitron | mono
    fontScale: 1,         // 0.85 – 1.3
    shape: 'theme',       // theme | square | soft | round | xround
    border: 'thin',       // none | thin | thick
    glow: 1,              // 0 – 1.5
    pattern: 'none',      // none | grid | dots | lines | scan | carbon | aurora
    motion: 'full',       // full | reduced | off
    bgOpacity: 1,         // Deckkraft der Inventar-Flächen 0 – 1
    slotOpacity: 1,       // Deckkraft der Slots 0 – 1
    // Layout
    swap: false,          // Spieler rechts, Zweitinventar links
    anchor: 'mc',         // tl tc tr · ml mc mr · bl bc br
    panelGap: 1,          // Abstand zwischen den Inventaren (Faktor)
    cols: 5, rows: 5,     // Spalten / sichtbare Reihen
    gap: 1,               // Slot-Abstand (Faktor)
    iconSize: 0.68,       // Icon-Größe im Slot
    hotbarPos: 'bottom',  // bottom | bottom-left | bottom-right | top | left | right
    offsets: { player: { x: 0, y: 0 }, control: { x: 0, y: 0 }, secondary: { x: 0, y: 0 } },
    // Anzeige
    labels: 'show',       // show | hover | hide
    showWeight: true,
    showDurability: true,
    badge: true,
    badgeText: '',
    colors: {}
  };

  function defaultSettings() { return merge(clone(BASE_DEFAULTS), clone(CONFIG.defaults)); }

  // Alte Spielereinstellungen (anderes Theme / eigene Farben) einmalig auf das aktuelle Standard-Design setzen
  function migrate(s) {
    if (s.rev === CONFIG.rev) return false;
    s.rev = CONFIG.rev;
    s.theme = CONFIG.defaults.theme;
    s.colors = {};
    s.font = BASE_DEFAULTS.font;
    s.pattern = BASE_DEFAULTS.pattern;
    return true;
  }

  function load() {
    var s = defaultSettings();
    if (!CONFIG.allowPlayerSettings) return s;
    try {
      var raw = window.localStorage.getItem(CONFIG.storageKey);
      if (raw) s = merge(s, JSON.parse(raw));
    } catch (e) { /* ignorieren */ }
    migrate(s);
    return s;
  }
  function saveLocal(s) {
    try { window.localStorage.setItem(CONFIG.storageKey, JSON.stringify(s)); } catch (e) { /* ignorieren */ }
  }
  function save(s) {
    if (!CONFIG.allowPlayerSettings) return;
    saveLocal(s);
    queueServerSave();
  }

  /* ------------------------------------------------------------------------
     SERVER-SPEICHERUNG
     Ablauf: Beim Start fragt das UI den Server (oxskin_client.lua → Datenbank)
     nach den gespeicherten Einstellungen. Erst danach werden Änderungen
     hochgeladen – so überschreibt ein frischer PC nie die Server-Daten.
     ------------------------------------------------------------------------ */
  var serverReady = false;     // Server-Daten wurden geladen
  var serverLoading = false;
  var serverTimer = 0;
  var hadLocal = (function () {
    try { return !!window.localStorage.getItem(CONFIG.storageKey); } catch (e) { return false; }
  })();

  function canSync() { return CONFIG.serverSync && CONFIG.allowPlayerSettings && !!window.GetParentResourceName; }

  function nuiPost(name, body) {
    return fetch('https://' + window.GetParentResourceName() + '/' + name, {
      method: 'POST', headers: { 'Content-Type': 'application/json; charset=UTF-8' },
      body: JSON.stringify(body || {})
    });
  }

  function queueServerSave() {
    if (!canSync() || !serverReady) return;
    clearTimeout(serverTimer);
    serverTimer = setTimeout(function () {
      nuiPost('oxSkinSave', { settings: JSON.stringify(settings) }).catch(function () {});
    }, 800);
  }

  function receiveServerSettings(raw) {
    serverLoading = false;
    var obj = null;
    if (typeof raw === 'string' && raw.length) { try { obj = JSON.parse(raw); } catch (e) { obj = null; } }
    else if (raw && typeof raw === 'object') obj = raw;

    serverReady = true;
    if (obj && typeof obj === 'object') {
      // Server-Stand gewinnt → anwenden und lokal zwischenspeichern
      var fromServer = merge(defaultSettings(), obj);
      var migrated = migrate(fromServer);
      apply(fromServer, false);
      saveLocal(settings);
      hadLocal = true;
      if (migrated) queueServerSave();
    } else if (hadLocal) {
      // Noch nichts in der Datenbank, aber lokal vorhanden → einmalig hochladen
      queueServerSave();
    }
  }

  function requestServerSettings() {
    if (!canSync() || serverLoading) return;
    serverLoading = true;
    nuiPost('oxSkinLoad')
      .then(function (r) { return r.json(); })
      .then(function (res) { receiveServerSettings(res && res.settings); })
      .catch(function () { serverLoading = false; /* später erneut versuchen */ });
  }

  var THEMES = ['sunset', 'cyber', 'minimal', 'glass'];
  var settings = load();

  /* --- Schriftarten (werden in index.html von Google Fonts geladen) ------- */
  var FONTS = {
    theme:      { label: 'Theme',       stack: null },
    rajdhani:   { label: 'Rajdhani',    stack: '"Rajdhani", "Roboto", sans-serif' },
    inter:      { label: 'Inter',       stack: '"Inter", "Roboto", sans-serif' },
    outfit:     { label: 'Outfit',      stack: '"Outfit", "Roboto", sans-serif' },
    roboto:     { label: 'Roboto',      stack: '"Roboto", "Segoe UI", Arial, sans-serif' },
    chakra:     { label: 'Chakra',      stack: '"Chakra Petch", "Roboto", sans-serif' },
    exo:        { label: 'Exo 2',       stack: '"Exo 2", "Roboto", sans-serif' },
    montserrat: { label: 'Montserrat',  stack: '"Montserrat", "Roboto", sans-serif' },
    orbitron:   { label: 'Orbitron',    stack: '"Orbitron", "Roboto", sans-serif' },
    mono:       { label: 'Terminal',    stack: '"Share Tech Mono", Consolas, monospace' }
  };
  var SHAPES = { square: '0.15vh', soft: '0.55vh', round: '1.1vh', xround: '1.9vh' };

  /* --- Stil-Vorlagen: komplette Looks mit einem Klick -------------------- */
  var LOOKS = [
    { name: 'Sunset', dots: ['#f86a66', '#300e2d'], s: { theme: 'sunset', font: 'outfit', shape: 'theme', border: 'thin', glow: 0.9, pattern: 'none', bgOpacity: 1, slotOpacity: 1, labels: 'show', colors: {} } },
    { name: 'Cyber Neon', dots: ['#ff2a8d', '#00f0ff'], s: { theme: 'cyber', font: 'rajdhani', shape: 'theme', border: 'thin', glow: 1.2, pattern: 'grid', bgOpacity: 1, slotOpacity: 1, labels: 'show', colors: {} } },
    { name: 'Clean Pro', dots: ['#f4f4f5', '#71717a'], s: { theme: 'minimal', font: 'inter', shape: 'square', border: 'thin', glow: 0, pattern: 'none', bgOpacity: 0.95, slotOpacity: 1, labels: 'show', colors: {} } },
    { name: 'Klares Glas', dots: ['#96c8ff', '#cdaaff'], s: { theme: 'glass', font: 'outfit', shape: 'round', border: 'thin', glow: 0.8, pattern: 'aurora', bgOpacity: 0.55, slotOpacity: 0.75, labels: 'show', colors: {} } },
    { name: 'Unsichtbar', dots: ['#ffffff', '#3a3a42'], s: { theme: 'minimal', font: 'inter', shape: 'soft', border: 'thin', glow: 0.4, pattern: 'none', bgOpacity: 0, slotOpacity: 0.4, labels: 'hover', colors: {} } },
    { name: 'Terminal', dots: ['#33ff66', '#0b2a12'], s: { theme: 'minimal', font: 'mono', shape: 'square', border: 'thin', glow: 1, pattern: 'scan', bgOpacity: 0.95, slotOpacity: 1, labels: 'show',
      colors: { accent: h('#33ff66'), accent2: h('#9dffb5'), player: h('#33ff66'), hotbar: h('#33ff66'), text: h('#b8ffcb'), panel: h('#03170a', 0.95), slot: h('#062611', 1) } } },
    { name: 'Militär', dots: ['#c2b280', '#5b6b3a'], s: { theme: 'minimal', font: 'exo', shape: 'square', border: 'thick', glow: 0.2, pattern: 'carbon', bgOpacity: 0.95, slotOpacity: 1, labels: 'show',
      colors: { accent: h('#c2b280'), accent2: h('#a3b36b'), player: h('#c2b280'), hotbar: h('#a3b36b'), text: h('#e9e4cf'), panel: h('#1b1e13', 0.95), slot: h('#262a1b', 1) } } },
    { name: 'Luxus', dots: ['#d4af37', '#f5e6b3'], s: { theme: 'minimal', font: 'montserrat', shape: 'soft', border: 'thin', glow: 0.6, pattern: 'none', bgOpacity: 0.96, slotOpacity: 1, labels: 'show',
      colors: { accent: h('#d4af37'), accent2: h('#f5e6b3'), player: h('#d4af37'), hotbar: h('#d4af37'), text: h('#f7f1de'), panel: h('#0e0c08', 0.96), slot: h('#17140d', 1) } } },
    { name: 'Arcade', dots: ['#ffe600', '#ff00e5'], s: { theme: 'cyber', font: 'orbitron', shape: 'xround', border: 'thick', glow: 1.5, pattern: 'dots', bgOpacity: 1, slotOpacity: 1, labels: 'show',
      colors: { accent: h('#ff00e5'), accent2: h('#ffe600'), player: h('#ffe600'), hotbar: h('#00f0ff') } } }
  ];
  function h(hex, a) { var c = hexToRgb(hex); if (a !== undefined) c.a = a; return c; }

  /* ========================================================================
     FARBEN
     ======================================================================== */
  var SWATCHES = [
    '#ff2a8d', '#ff3b3b', '#ff7a1a', '#ffc94d', '#c6ff3d', '#3ddc84',
    '#00e0b0', '#00f0ff', '#4da3ff', '#5b6bff', '#9b5cff', '#e05cff',
    '#ffffff', '#c8c8d0', '#7a7a85', '#3a3a42', '#1a1a20', '#000000'
  ];
  var PRESETS = [
    { name: 'Neon',    c: { accent: '#ff2a8d', accent2: '#00f0ff', player: '#ff2a8d', hotbar: '#00f0ff' } },
    { name: 'Toxic',   c: { accent: '#39ff14', accent2: '#b6ff00', player: '#39ff14', hotbar: '#b6ff00' } },
    { name: 'Sunset',  c: { accent: '#ff6b2b', accent2: '#ffc14d', player: '#ff6b2b', hotbar: '#ffc14d' } },
    { name: 'Ozean',   c: { accent: '#2f80ff', accent2: '#4de2ff', player: '#2f80ff', hotbar: '#4de2ff' } },
    { name: 'Royal',   c: { accent: '#9b5cff', accent2: '#ffd166', player: '#9b5cff', hotbar: '#ffd166' } },
    { name: 'Blut',    c: { accent: '#ff2340', accent2: '#ff8a8a', player: '#ff2340', hotbar: '#ff8a8a' } },
    { name: 'Eis',     c: { accent: '#a8d8ff', accent2: '#e8f4ff', player: '#a8d8ff', hotbar: '#e8f4ff' } },
    { name: 'Mono',    c: { accent: '#f4f4f5', accent2: '#a1a1aa', player: '#f4f4f5', hotbar: '#d4d4d8' } }
  ];
  var COLOR_GROUPS = [
    { title: 'Akzente', items: [
      { key: 'accent',  label: 'Akzentfarbe',             type: 'rgb', vars: ['--oxs-accent'] },
      { key: 'accent2', label: 'Hover & Auswahl',         type: 'rgb', vars: ['--oxs-accent-2'] },
      { key: 'player',  label: 'Rahmen eigenes Inventar', type: 'rgb', vars: ['--oxs-player'] },
      { key: 'hotbar',  label: 'Schnellzugriff 1–5',      type: 'rgb', vars: ['--oxs-hotbar'] }
    ]},
    { title: 'Flächen & Schrift', items: [
      { key: 'panel', label: 'Inventar-Hintergrund', type: 'panel', alpha: true },
      { key: 'slot',  label: 'Slot-Hintergrund',     type: 'slot',  alpha: true },
      { key: 'text',  label: 'Schrift',              type: 'text' }
    ]},
    { title: 'Hervorhebungen', items: [
      { key: 'weapon', label: 'Waffen-Glow',        type: 'rgb', vars: ['--oxs-weapon-glow'] },
      { key: 'equip',  label: 'Ausrüstungs-Glow',   type: 'rgb', vars: ['--oxs-equip-glow'] },
      { key: 'broken', label: 'Defekt / Warnung',   type: 'rgb', vars: ['--oxs-broken'] }
    ]},
    { title: 'Kategorien', items: [
      { key: 'cat-weapon',   label: 'Waffen & Munition', type: 'rgb', vars: ['--oxs-cat-weapon'] },
      { key: 'cat-food',     label: 'Essen & Trinken',   type: 'rgb', vars: ['--oxs-cat-food'] },
      { key: 'cat-medical',  label: 'Medizin',           type: 'rgb', vars: ['--oxs-cat-medical'] },
      { key: 'cat-tool',     label: 'Werkzeuge',         type: 'rgb', vars: ['--oxs-cat-tool'] },
      { key: 'cat-document', label: 'Dokumente',         type: 'rgb', vars: ['--oxs-cat-document'] },
      { key: 'cat-drug',     label: 'Drogen & Pflanzen', type: 'rgb', vars: ['--oxs-cat-drug'] },
      { key: 'cat-valuable', label: 'Wertsachen',        type: 'rgb', vars: ['--oxs-cat-valuable'] }
    ]}
  ];
  var COLOR_DEFS = {};
  COLOR_GROUPS.forEach(function (g) { g.items.forEach(function (it) { COLOR_DEFS[it.key] = it; }); });

  var DERIVED_VARS = {
    panel: ['--oxs-panel-bg', '--oxs-player-bg', '--oxs-pop-bg', '--oxs-control-bg'],
    slot:  ['--oxs-slot-rgb', '--oxs-slot-a', '--oxs-slot-hover-rgb', '--oxs-slot-hover-a', '--oxs-label-rgb', '--oxs-label-a'],
    text:  ['--oxs-text', '--oxs-text-dim', '--oxs-label-text']
  };
  var THEME_HINTS = {
    sunset:  { panel: { r: 48, g: 14, b: 45, a: 0.96 }, slot: { r: 14, g: 6, b: 15, a: 0.62 }, text: { r: 255, g: 243, b: 238 } },
    cyber:   { panel: { r: 22, g: 17, b: 34, a: 0.95 }, slot: { r: 26, g: 21, b: 41, a: 1 }, text: { r: 236, g: 230, b: 255 } },
    minimal: { panel: { r: 14, g: 14, b: 16, a: 0.92 }, slot: { r: 27, g: 27, b: 30, a: 1 }, text: { r: 244, g: 244, b: 245 } },
    glass:   { panel: { r: 200, g: 215, b: 255, a: 0.1 }, slot: { r: 255, g: 255, b: 255, a: 0.085 }, text: { r: 255, g: 255, b: 255 } }
  };

  /* --- Farb-Umrechnung --------------------------------------------------- */
  function hexToRgb(hex) {
    var m = String(hex).trim().replace('#', '');
    if (m.length === 3) m = m.replace(/(.)/g, '$1$1');
    if (!/^[0-9a-f]{6}$/i.test(m)) return null;
    return { r: parseInt(m.slice(0, 2), 16), g: parseInt(m.slice(2, 4), 16), b: parseInt(m.slice(4, 6), 16) };
  }
  function rgbToHex(c) {
    return '#' + [c.r, c.g, c.b].map(function (v) { return ('0' + Math.round(v).toString(16)).slice(-2); }).join('');
  }
  function rgbToHsl(c) {
    var r = c.r / 255, g = c.g / 255, b = c.b / 255;
    var max = Math.max(r, g, b), min = Math.min(r, g, b), hh = 0, s = 0, l = (max + min) / 2;
    if (max !== min) {
      var d = max - min;
      s = l > 0.5 ? d / (2 - max - min) : d / (max + min);
      hh = max === r ? (g - b) / d + (g < b ? 6 : 0) : max === g ? (b - r) / d + 2 : (r - g) / d + 4;
      hh *= 60;
    }
    return { h: hh, s: s * 100, l: l * 100 };
  }
  function hslToRgb(hh, s, l) {
    s /= 100; l /= 100;
    var k = function (n) { return (n + hh / 30) % 12; };
    var a = s * Math.min(l, 1 - l);
    var f = function (n) { return l - a * Math.max(-1, Math.min(k(n) - 3, Math.min(9 - k(n), 1))); };
    return { r: Math.round(f(0) * 255), g: Math.round(f(8) * 255), b: Math.round(f(4) * 255) };
  }
  function shade(c, amt) {
    var t = amt < 0 ? 0 : 255, p = Math.abs(amt);
    return { r: Math.round(c.r + (t - c.r) * p), g: Math.round(c.g + (t - c.g) * p), b: Math.round(c.b + (t - c.b) * p) };
  }
  function trip(c) { return c.r + ', ' + c.g + ', ' + c.b; }
  function rgba(c, a) { return 'rgba(' + trip(c) + ', ' + (Math.round(a * 1000) / 1000) + ')'; }
  function parseTriplet(str) {
    var p = String(str || '').split(',').map(function (v) { return parseFloat(v); });
    return p.length >= 3 && !p.some(isNaN) ? { r: p[0], g: p[1], b: p[2] } : null;
  }

  function currentColor(key) {
    var own = settings.colors[key];
    if (own) return own;
    var def = COLOR_DEFS[key], hint = THEME_HINTS[settings.theme] || THEME_HINTS.sunset;
    if (def.type === 'rgb') {
      var c = parseTriplet(getComputedStyle(html).getPropertyValue(def.vars[0]));
      return c ? merge(c, { a: 1 }) : { r: 255, g: 255, b: 255, a: 1 };
    }
    return merge(hint[def.type], { a: hint[def.type].a !== undefined ? hint[def.type].a : 1 });
  }

  function applyColors(colors) {
    var st = html.style, key, def, c;
    for (key in COLOR_DEFS) if (hasOwn.call(COLOR_DEFS, key)) {
      def = COLOR_DEFS[key];
      (def.vars || DERIVED_VARS[def.type] || []).forEach(function (v) { st.removeProperty(v); });
    }
    for (key in colors) if (hasOwn.call(colors, key) && hasOwn.call(COLOR_DEFS, key)) {
      def = COLOR_DEFS[key]; c = colors[key];
      if (!c || isNaN(c.r)) continue;
      var a = c.a === undefined ? 1 : clamp(c.a, 0, 1);
      if (def.type === 'rgb') {
        def.vars.forEach(function (v) { st.setProperty(v, trip(c)); });
      } else if (def.type === 'text') {
        st.setProperty('--oxs-text', 'rgb(' + trip(c) + ')');
        st.setProperty('--oxs-label-text', 'rgb(' + trip(c) + ')');
        st.setProperty('--oxs-text-dim', rgba(c, 0.62));
      } else if (def.type === 'panel') {
        st.setProperty('--oxs-panel-bg', 'linear-gradient(160deg, ' + rgba(shade(c, 0.06), a) + ', ' + rgba(shade(c, -0.25), Math.min(1, a + 0.03)) + ')');
        st.setProperty('--oxs-player-bg', 'linear-gradient(160deg, ' + rgba(shade(c, 0.12), a) + ', ' + rgba(shade(c, -0.2), Math.min(1, a + 0.03)) + ')');
        st.setProperty('--oxs-pop-bg', rgba(shade(c, -0.15), Math.max(a, 0.94)));
        st.setProperty('--oxs-control-bg', rgba(shade(c, 0.08), Math.max(a, 0.85)));
      } else if (def.type === 'slot') {
        st.setProperty('--oxs-slot-rgb', trip(c));
        st.setProperty('--oxs-slot-a', String(a));
        st.setProperty('--oxs-slot-hover-rgb', trip(shade(c, 0.12)));
        st.setProperty('--oxs-slot-hover-a', String(Math.min(1, a + 0.08)));
        st.setProperty('--oxs-label-rgb', trip(shade(c, -0.45)));
        st.setProperty('--oxs-label-a', String(Math.max(0.55, a * 0.85)));
      }
    }
  }

  /* ========================================================================
     ANWENDEN: Einstellungen → CSS-Variablen & Attribute am <html>
     ======================================================================== */
  function oneOf(v, list, fallback) { return list.indexOf(v) >= 0 ? v : fallback; }
  function num(v, min, max, fallback) { v = Number(v); return isNaN(v) ? fallback : clamp(v, min, max); }
  function cssString(t) { return '"' + String(t).replace(/["\\\n\r]/g, '').slice(0, 32) + '"'; }

  function apply(s, persist) {
    var D = BASE_DEFAULTS;
    s.theme = oneOf(s.theme, THEMES, CONFIG.defaults.theme || 'sunset');
    s.scale = num(s.scale, CONFIG.scaleMin, CONFIG.scaleMax, 1);
    s.layout = s.layout === 'single' ? 'single' : 'dual';
    s.font = hasOwn.call(FONTS, s.font) ? s.font : 'theme';
    s.fontScale = num(s.fontScale, 0.85, 1.3, 1);
    s.shape = oneOf(s.shape, ['theme', 'square', 'soft', 'round', 'xround'], 'theme');
    s.border = oneOf(s.border, ['none', 'thin', 'thick'], 'thin');
    s.glow = num(s.glow, 0, 1.5, 1);
    s.pattern = oneOf(s.pattern, ['none', 'grid', 'dots', 'lines', 'scan', 'carbon', 'aurora'], 'none');
    s.motion = oneOf(s.motion, ['full', 'reduced', 'off'], 'full');
    s.bgOpacity = num(s.bgOpacity, 0, 1, 1);
    s.slotOpacity = num(s.slotOpacity, 0, 1, 1);
    s.anchor = oneOf(s.anchor, ['tl', 'tc', 'tr', 'ml', 'mc', 'mr', 'bl', 'bc', 'br'], 'mc');
    s.panelGap = num(s.panelGap, 0, 3, 1);
    s.cols = Math.round(num(s.cols, 4, 8, 5));
    s.rows = Math.round(num(s.rows, 3, 8, 5));
    s.gap = num(s.gap, 0, 2.5, 1);
    s.iconSize = num(s.iconSize, 0.5, 0.9, D.iconSize);
    s.hotbarPos = oneOf(s.hotbarPos, ['bottom', 'bottom-left', 'bottom-right', 'top', 'left', 'right'], 'bottom');
    s.labels = oneOf(s.labels, ['show', 'hover', 'hide'], 'show');
    s.badgeText = String(s.badgeText || '').slice(0, 32);
    if (!s.colors || typeof s.colors !== 'object') s.colors = {};
    if (!s.offsets || typeof s.offsets !== 'object') s.offsets = clone(D.offsets);
    ['player', 'control', 'secondary'].forEach(function (k) {
      var o = s.offsets[k] || {};
      s.offsets[k] = { x: num(o.x, -100, 100, 0), y: num(o.y, -100, 100, 0) };
    });
    settings = s;

    var st = html.style;
    html.classList.add('oxs');
    html.setAttribute('data-oxs-theme', s.theme);
    html.setAttribute('data-oxs-layout', s.layout);
    html.setAttribute('data-oxs-pattern', s.pattern);
    html.setAttribute('data-oxs-motion', s.motion);
    html.setAttribute('data-oxs-anchor', s.anchor);
    html.setAttribute('data-oxs-hotbar', s.hotbarPos);
    html.setAttribute('data-oxs-labels', s.labels);
    html.setAttribute('data-oxs-border', s.border);
    html.classList.toggle('oxs-compact', !!s.compact);
    html.classList.toggle('oxs-focus', !!s.focus);
    html.classList.toggle('oxs-cats', !!s.categories);
    html.classList.toggle('oxs-swap', !!s.swap);
    html.classList.toggle('oxs-noweight', !s.showWeight);
    html.classList.toggle('oxs-nodura', !s.showDurability);
    html.classList.toggle('oxs-nobadge', !s.badge);
    html.classList.toggle('oxs-ghost-slots', s.slotOpacity < 0.5);

    st.setProperty('--oxs-scale', String(s.scale));
    st.setProperty('--oxs-font-scale', String(s.fontScale));
    st.setProperty('--oxs-glow-mult', String(s.glow));
    st.setProperty('--oxs-bg-opacity', String(s.bgOpacity));
    st.setProperty('--oxs-slot-opacity', String(s.slotOpacity));
    st.setProperty('--oxs-panel-gap-mult', String(s.panelGap));
    st.setProperty('--oxs-cols', String(s.cols));
    st.setProperty('--oxs-rows', String(s.rows));
    st.setProperty('--oxs-gap-mult', String(s.gap));
    if (s.iconSize !== D.iconSize) st.setProperty('--oxs-icon-ratio', String(s.iconSize)); else st.removeProperty('--oxs-icon-ratio');
    if (FONTS[s.font].stack) st.setProperty('--oxs-font', FONTS[s.font].stack); else st.removeProperty('--oxs-font');
    if (SHAPES[s.shape]) st.setProperty('--oxs-radius', SHAPES[s.shape]); else st.removeProperty('--oxs-radius');
    if (s.badgeText) st.setProperty('--oxs-text-player-badge', cssString(s.badgeText)); else st.removeProperty('--oxs-text-player-badge');
    ['player', 'control', 'secondary'].forEach(function (k) {
      st.setProperty('--oxs-off-' + k + '-x', s.offsets[k].x + 'vh');
      st.setProperty('--oxs-off-' + k + '-y', s.offsets[k].y + 'vh');
    });
    applyColors(s.colors);

    if (persist) save(s);
    syncPanel();
  }

  function setOpt(key, value) { var s = merge(settings, {}); s[key] = value; apply(s, true); }

  function setColor(key, c) {
    var s = merge(settings, {});
    s.colors = merge(settings.colors, {});
    if (c) s.colors[key] = c; else delete s.colors[key];
    apply(s, true);
  }

  /* ========================================================================
     BEARBEITUNGSMENÜ  ·  Zahnrad unten rechts oder Befehl /invconfig
     ======================================================================== */
  var ui = null;
  var syncers = [];

  function el(tag, attrs, children) {
    var n = document.createElement(tag);
    for (var k in attrs) if (hasOwn.call(attrs, k)) {
      if (k === 'text') n.textContent = attrs[k];
      else if (k.indexOf('on') === 0) n.addEventListener(k.slice(2), attrs[k]);
      else n.setAttribute(k, attrs[k]);
    }
    (children || []).forEach(function (c) { if (c) n.appendChild(typeof c === 'string' ? document.createTextNode(c) : c); });
    return n;
  }
  function field(label, control, extraLabel) {
    return el('div', { 'class': 'oxs-field' }, [el('span', { 'class': 'oxs-label' }, [label, extraLabel || null]), control]);
  }

  /* Knopfgruppe – eine Option aus mehreren */
  function choice(key, options, cls) {
    var wrap = el('div', { 'class': cls || 'oxs-seg', 'data-key': key }, options.map(function (o) {
      var b = el('button', { type: 'button', 'data-value': String(o[0]), text: o[1], onclick: function () { setOpt(key, o[0]); } });
      if (o[2]) b.setAttribute('style', o[2]);
      return b;
    }));
    syncers.push(function () {
      var btns = wrap.querySelectorAll('button');
      for (var i = 0; i < btns.length; i++) btns[i].setAttribute('aria-pressed', btns[i].getAttribute('data-value') === String(settings[key]) ? 'true' : 'false');
    });
    return wrap;
  }

  /* Schieberegler – factor: Anzeige = Wert × factor */
  function range(key, label, min, max, step, factor, suffix) {
    var out = el('output', { 'class': 'oxs-scale-out' });
    var input = el('input', { type: 'range', min: String(min), max: String(max), step: String(step),
      oninput: function (e) { setOpt(key, Number(e.target.value) / factor); } });
    syncers.push(function () {
      var v = Math.round(settings[key] * factor);
      if (document.activeElement !== input) input.value = String(v);
      out.textContent = v + (suffix || '');
    });
    return field(label + ' ', input, out);
  }

  function toggle(key, label, hint) {
    var input = el('input', { type: 'checkbox', onchange: function (e) { setOpt(key, e.target.checked); } });
    syncers.push(function () { input.checked = !!settings[key]; });
    return el('label', { 'class': 'oxs-toggle' }, [
      el('span', { 'class': 'oxs-toggle-text' }, [el('span', { text: label }), hint ? el('small', { text: hint }) : null]),
      input,
      el('span', { 'class': 'oxs-switch', 'aria-hidden': 'true' })
    ]);
  }

  function section(title) { return el('div', { 'class': 'oxs-section', text: title }); }

  /* Spiel-Tasten abschalten, solange in einem Textfeld getippt wird */
  function nuiTyping(on) {
    if (!window.GetParentResourceName) return;
    try {
      fetch('https://' + window.GetParentResourceName() + '/oxSkinTyping', {
        method: 'POST', headers: { 'Content-Type': 'application/json; charset=UTF-8' },
        body: JSON.stringify({ typing: !!on })
      }).catch(function () {});
    } catch (e) { /* ignorieren */ }
  }
  function textInput(attrs) {
    var input = el('input', merge({ type: 'text', spellcheck: 'false' }, attrs));
    input.addEventListener('focus', function () { nuiTyping(true); });
    input.addEventListener('blur', function () { nuiTyping(false); });
    input.addEventListener('keydown', function (e) { e.stopPropagation(); if (e.key === 'Enter') input.blur(); });
    return input;
  }

  /* --- Farbwähler -------------------------------------------------------- */
  var openEditorKey = null;

  function colorRow(def) {
    var chip = el('span', { 'class': 'oxs-chip' });
    var resetBtn = el('button', {
      type: 'button', 'class': 'oxs-row-reset', title: 'Theme-Farbe wiederherstellen', 'aria-label': 'Zurücksetzen', text: '↺',
      onclick: function (e) { e.stopPropagation(); setColor(def.key, null); refreshEditor(def.key); }
    });
    var head = el('button', { type: 'button', 'class': 'oxs-row-head', onclick: function () { toggleEditor(def.key); } }, [
      chip, el('span', { 'class': 'oxs-row-label', text: def.label }), resetBtn,
      el('span', { 'class': 'oxs-row-caret', 'aria-hidden': 'true', text: '▾' })
    ]);
    var body = el('div', { 'class': 'oxs-row-body' });
    var row = el('div', { 'class': 'oxs-color-row', 'data-key': def.key }, [head, body]);
    ui.rows[def.key] = { row: row, chip: chip, body: body, def: def };
    return row;
  }

  function cslider(cls, label, max, oninput) {
    var input = el('input', { type: 'range', min: '0', max: String(max), step: '1', 'class': 'oxs-cslider ' + cls, oninput: oninput });
    return { wrap: el('label', { 'class': 'oxs-cfield' }, [el('span', { text: label }), input]), input: input };
  }

  function buildEditor(key) {
    var r = ui.rows[key], def = r.def;
    var c = currentColor(key);
    var hsl = rgbToHsl(c), alpha = c.a === undefined ? 1 : c.a;

    function commit() {
      var rgb = hslToRgb(hsl.h, hsl.s, hsl.l);
      if (def.alpha) rgb.a = alpha;
      setColor(key, rgb);
      paint(rgb);
    }
    function paint(rgb) {
      var base = 'hsl(' + Math.round(hsl.h) + ', ';
      sh.input.style.background = 'linear-gradient(90deg,' + base + '0%,' + hsl.l + '%),' + base + '100%,' + hsl.l + '%))';
      sl.input.style.background = 'linear-gradient(90deg,#000,' + base + hsl.s + '%,50%),#fff)';
      if (sa) sa.input.style.setProperty('--oxs-a-color', rgbToHex(rgb));
      if (document.activeElement !== hex) hex.value = rgbToHex(rgb).toUpperCase();
      preview.style.background = rgba(rgb, def.alpha ? alpha : 1);
    }
    function setAll(rgb, a) { hsl = rgbToHsl(rgb); if (a !== undefined) alpha = a; sync(); commit(); }
    function sync() {
      hh.input.value = Math.round(hsl.h); sh.input.value = Math.round(hsl.s); sl.input.value = Math.round(hsl.l);
      if (sa) sa.input.value = Math.round(alpha * 100);
      paint(hslToRgb(hsl.h, hsl.s, hsl.l));
    }

    var swatches = el('div', { 'class': 'oxs-swatches' }, SWATCHES.map(function (hx) {
      return el('button', { type: 'button', 'class': 'oxs-swatch', style: 'background:' + hx, title: hx, onclick: function () { setAll(hexToRgb(hx)); } });
    }));
    var hh = cslider('oxs-hue', 'Farbton', 360, function (e) { hsl.h = +e.target.value; commit(); });
    var sh = cslider('oxs-sat', 'Sättigung', 100, function (e) { hsl.s = +e.target.value; commit(); });
    var sl = cslider('oxs-light', 'Helligkeit', 100, function (e) { hsl.l = +e.target.value; commit(); });
    var sa = def.alpha ? cslider('oxs-alpha', 'Deckkraft', 100, function (e) { alpha = +e.target.value / 100; commit(); }) : null;

    var preview = el('span', { 'class': 'oxs-preview' });
    var hex = textInput({ 'class': 'oxs-hex', maxlength: '7', 'aria-label': 'Hex-Farbcode' });
    hex.addEventListener('blur', function () { if (!hexToRgb(hex.value)) sync(); });
    hex.addEventListener('input', function () { var rgb = hexToRgb(hex.value); if (rgb && hex.value.replace('#', '').length === 6) setAll(rgb); });

    r.body.innerHTML = '';
    [swatches, hh.wrap, sh.wrap, sl.wrap, sa ? sa.wrap : null, el('div', { 'class': 'oxs-hexrow' }, [preview, hex])]
      .forEach(function (n) { if (n) r.body.appendChild(n); });
    sync();
  }

  function toggleEditor(key) {
    if (openEditorKey && ui.rows[openEditorKey]) ui.rows[openEditorKey].row.removeAttribute('data-open');
    if (openEditorKey === key) { openEditorKey = null; return; }
    openEditorKey = key;
    buildEditor(key);
    ui.rows[key].row.setAttribute('data-open', '');
  }
  function refreshEditor(key) { if (key && openEditorKey === key) buildEditor(key); }

  /* --- Reiter ------------------------------------------------------------ */
  function buildDesignTab() {
    var looks = el('div', { 'class': 'oxs-presets' }, LOOKS.map(function (lk) {
      return el('button', { type: 'button', 'class': 'oxs-preset', title: lk.name,
        onclick: function () { var s = merge(settings, clone(lk.s)); apply(s, true); refreshEditor(openEditorKey); } }, [
        el('span', { 'class': 'oxs-preset-dots' }, lk.dots.map(function (d) { return el('i', { style: 'background:' + d }); })),
        el('span', { text: lk.name })
      ]);
    }));
    var fonts = choice('font', Object.keys(FONTS).map(function (k) {
      return [k, FONTS[k].label, FONTS[k].stack ? 'font-family:' + FONTS[k].stack : ''];
    }), 'oxs-grid oxs-grid-5');

    return el('div', { 'class': 'oxs-tab', 'data-tab': 'design' }, [
      field('Stil-Vorlagen', looks),
      field('Theme', choice('theme', [['sunset', 'Sunset'], ['cyber', 'Cyber'], ['minimal', 'Minimal'], ['glass', 'Glas']])),
      section('Hintergrund'),
      field('Inventar-Fläche', choice('bgOpacity', [[1, 'Deckend'], [0.6, 'Halb'], [0.25, 'Leicht'], [0, 'Aus']])),
      range('bgOpacity', 'Deckkraft Fläche', 0, 100, 5, 100, ' %'),
      range('slotOpacity', 'Deckkraft Slots', 0, 100, 5, 100, ' %'),
      field('Muster', choice('pattern', [['none', 'Keins'], ['grid', 'Raster'], ['dots', 'Punkte'], ['lines', 'Linien'],
        ['scan', 'Scanlines'], ['carbon', 'Carbon'], ['aurora', 'Aurora']], 'oxs-grid oxs-grid-4')),
      section('Form & Effekte'),
      field('Slot-Form', choice('shape', [['theme', 'Theme'], ['square', 'Eckig'], ['soft', 'Leicht'], ['round', 'Rund'], ['xround', 'Sehr rund']], 'oxs-grid oxs-grid-5')),
      field('Rahmen', choice('border', [['none', 'Aus'], ['thin', 'Dünn'], ['thick', 'Dick']])),
      range('glow', 'Glow-Stärke', 0, 150, 10, 100, ' %'),
      field('Animationen', choice('motion', [['full', 'Voll'], ['reduced', 'Reduziert'], ['off', 'Aus']])),
      section('Schrift'),
      field('Schriftart', fonts),
      range('fontScale', 'Schriftgröße', 85, 130, 5, 100, ' %')
    ]);
  }

  function buildLayoutTab() {
    var anchors = el('div', { 'class': 'oxs-anchor', 'data-key': 'anchor' }, ['tl', 'tc', 'tr', 'ml', 'mc', 'mr', 'bl', 'bc', 'br'].map(function (a) {
      return el('button', { type: 'button', 'data-value': a, 'aria-label': 'Position ' + a, onclick: function () { setOpt('anchor', a); } }, [el('i')]);
    }));
    syncers.push(function () {
      var b = anchors.querySelectorAll('button');
      for (var i = 0; i < b.length; i++) b[i].setAttribute('aria-pressed', b[i].getAttribute('data-value') === settings.anchor ? 'true' : 'false');
    });

    return el('div', { 'class': 'oxs-tab', 'data-tab': 'layout' }, [
      range('scale', 'Gesamtgröße', Math.round(CONFIG.scaleMin * 100), Math.round(CONFIG.scaleMax * 100), 5, 100, ' %'),
      field('Aufteilung', choice('layout', [['dual', 'Zweiseitig'], ['single', 'Einseitig']])),
      toggle('swap', 'Seiten tauschen', 'Eigenes Inventar rechts statt links'),
      section('Position'),
      el('div', { 'class': 'oxs-pos-row' }, [
        anchors,
        el('div', { 'class': 'oxs-pos-actions' }, [
          el('button', { type: 'button', 'class': 'oxs-btn oxs-btn-accent', text: '✥ Frei verschieben', onclick: startMove }),
          el('small', { text: 'Ziehe Inventar, Steuerung und Zweitinventar einzeln mit der Maus.' }),
          el('button', { type: 'button', 'class': 'oxs-btn', text: 'Verschiebung zurücksetzen', onclick: resetOffsets })
        ])
      ]),
      range('panelGap', 'Abstand zwischen Inventaren', 0, 300, 10, 100, ' %'),
      section('Raster'),
      range('cols', 'Spalten', 4, 8, 1, 1, ''),
      range('rows', 'Sichtbare Reihen', 3, 8, 1, 1, ''),
      range('gap', 'Slot-Abstand', 0, 250, 10, 100, ' %'),
      range('iconSize', 'Icon-Größe', 50, 90, 2, 100, ' %'),
      section('Schnellzugriff-Leiste (TAB)'),
      field('Position', choice('hotbarPos', [['bottom', 'Unten'], ['bottom-left', 'Unten links'], ['bottom-right', 'Unten rechts'],
        ['top', 'Oben'], ['left', 'Links'], ['right', 'Rechts']], 'oxs-grid oxs-grid-3'))
    ]);
  }

  function buildDisplayTab() {
    var badgeInput = textInput({ 'class': 'oxs-hex oxs-text-input', maxlength: '32', placeholder: 'PERSÖNLICHES INVENTAR' });
    badgeInput.addEventListener('input', function () { setOpt('badgeText', badgeInput.value.replace(/["\\]/g, '')); });
    syncers.push(function () { if (document.activeElement !== badgeInput) badgeInput.value = settings.badgeText || ''; });

    return el('div', { 'class': 'oxs-tab', 'data-tab': 'display' }, [
      field('Item-Namen', choice('labels', [['show', 'Immer'], ['hover', 'Beim Hovern'], ['hide', 'Aus']])),
      toggle('showWeight', 'Gewicht in Slots', 'z. B. „1.50kg“ oben rechts'),
      toggle('showDurability', 'Haltbarkeitsbalken', '„Defekt“-Warnung bleibt immer sichtbar'),
      toggle('categories', 'Kategorie-Farben', 'Waffen, Essen, Medizin …'),
      toggle('focus', 'Fokus-Abdunklung', 'Andere Slots beim Hovern dimmen'),
      toggle('compact', 'Kompaktmodus', 'Kleinere Slots, nur Icons & Zahlen'),
      section('Abzeichen'),
      toggle('badge', 'Abzeichen anzeigen', 'Zeile über deinem Inventar-Titel'),
      field('Eigener Text', badgeInput)
    ]);
  }

  function buildColorsTab() {
    var presets = el('div', { 'class': 'oxs-presets' }, PRESETS.map(function (p) {
      return el('button', {
        type: 'button', 'class': 'oxs-preset', title: p.name,
        onclick: function () {
          var s = merge(settings, {}); s.colors = merge(settings.colors, {});
          for (var k in p.c) if (hasOwn.call(p.c, k)) s.colors[k] = hexToRgb(p.c[k]);
          apply(s, true); refreshEditor(openEditorKey);
        }
      }, [
        el('span', { 'class': 'oxs-preset-dots' }, [el('i', { style: 'background:' + p.c.accent }), el('i', { style: 'background:' + p.c.accent2 })]),
        el('span', { text: p.name })
      ]);
    }));
    var blocks = [field('Farbschemata', presets)];
    COLOR_GROUPS.forEach(function (g) {
      blocks.push(el('div', { 'class': 'oxs-field oxs-color-group' }, [el('span', { 'class': 'oxs-label', text: g.title })].concat(g.items.map(colorRow))));
    });
    blocks.push(el('button', { type: 'button', 'class': 'oxs-btn', text: 'Nur Farben zurücksetzen',
      onclick: function () { var s = merge(settings, {}); s.colors = {}; apply(s, true); refreshEditor(openEditorKey); } }));
    return el('div', { 'class': 'oxs-tab', 'data-tab': 'colors' }, blocks);
  }

  var TAB_ALIASES = { design: 'design', aussehen: 'design', general: 'design', allgemein: 'design',
    layout: 'layout', position: 'layout', display: 'display', anzeige: 'display', colors: 'colors', farben: 'colors' };

  function buildPanel() {
    if (!CONFIG.allowPlayerSettings || ui) return;
    ui = { rows: {} };

    var tabs = el('div', { 'class': 'oxs-tabs', role: 'tablist' }, [['design', 'Design'], ['layout', 'Layout'], ['display', 'Anzeige'], ['colors', 'Farben']].map(function (t) {
      return el('button', { type: 'button', role: 'tab', 'data-tab': t[0], text: t[1], onclick: function () { showTab(t[0]); } });
    }));

    var panel = el('div', { 'class': 'oxs-panel', role: 'dialog', 'aria-label': 'Inventar bearbeiten' }, [
      el('div', { 'class': 'oxs-panel-head' }, [
        el('strong', { text: 'Inventar bearbeiten' }),
        el('button', { type: 'button', 'class': 'oxs-close', 'aria-label': 'Schließen', text: '×', onclick: closeMenu })
      ]),
      tabs,
      el('div', { 'class': 'oxs-panel-scroll' }, [buildDesignTab(), buildLayoutTab(), buildDisplayTab(), buildColorsTab()]),
      el('div', { 'class': 'oxs-panel-foot' }, [
        el('button', { type: 'button', 'class': 'oxs-btn', text: 'Alles auf Standard',
          onclick: function () { apply(defaultSettings(), true); refreshEditor(openEditorKey); } })
      ])
    ]);

    var gear = el('button', {
      type: 'button', 'class': 'oxs-gear', 'aria-label': 'Inventar bearbeiten', title: 'Inventar bearbeiten (/invconfig)',
      onclick: function () { if (host.hasAttribute('data-open')) closeMenu(); else openMenu(); }
    });
    gear.innerHTML = '<svg viewBox="0 0 24 24" width="22" height="22" aria-hidden="true"><path fill="currentColor" d="M19.4 13a7.6 7.6 0 0 0 0-2l2-1.6-2-3.4-2.4 1a7.4 7.4 0 0 0-1.7-1L15 3.5h-4l-.4 2.5a7.4 7.4 0 0 0-1.7 1l-2.4-1-2 3.4L6.6 11a7.6 7.6 0 0 0 0 2l-2 1.6 2 3.4 2.4-1a7.4 7.4 0 0 0 1.7 1l.4 2.5h4l.4-2.5a7.4 7.4 0 0 0 1.7-1l2.4 1 2-3.4zM13 15.5a3.5 3.5 0 1 1 0-7 3.5 3.5 0 0 1 0 7z" transform="translate(-1 0)"/></svg>';
    if (!CONFIG.showGearButton) gear.style.display = 'none';

    var host = el('div', { 'class': 'oxs-settings' }, [panel, gear]);
    ['mousedown', 'click', 'contextmenu', 'keydown'].forEach(function (t) {
      host.addEventListener(t, function (e) { e.stopPropagation(); });
    });
    document.body.appendChild(host);
    ui.host = host;
    showTab('design');
    syncPanel();
  }

  function showTab(name) {
    if (!ui) return;
    ui.host.setAttribute('data-last-tab', name);
    var tabs = ui.host.querySelectorAll('[data-tab]');
    for (var i = 0; i < tabs.length; i++) {
      var on = tabs[i].getAttribute('data-tab') === name;
      if (tabs[i].getAttribute('role') === 'tab') tabs[i].setAttribute('aria-selected', on ? 'true' : 'false');
      else tabs[i].style.display = on ? '' : 'none';
    }
    var sc = ui.host.querySelector('.oxs-panel-scroll');
    if (sc) sc.scrollTop = 0;
  }
  function openMenu(tab) {
    if (!ui) return;
    if (!serverReady) requestServerSettings();
    ui.host.setAttribute('data-open', '');
    html.setAttribute('data-oxs-menu', '');
    showTab(TAB_ALIASES[String(tab || '').toLowerCase()] || ui.host.getAttribute('data-last-tab') || 'design');
  }
  function closeMenu() {
    if (!ui) return;
    stopMove(false);
    ui.host.removeAttribute('data-open');
    html.removeAttribute('data-oxs-menu');
    if (document.activeElement && document.activeElement.blur) document.activeElement.blur();
  }

  function syncPanel() {
    if (!ui) return;
    syncers.forEach(function (fn) { fn(); });
    for (var k in ui.rows) if (hasOwn.call(ui.rows, k)) {
      var r = ui.rows[k], c = currentColor(k);
      r.chip.style.background = rgba(c, r.def.alpha ? Math.max(c.a === undefined ? 1 : c.a, 0.15) : 1);
      if (settings.colors[k]) r.row.setAttribute('data-custom', ''); else r.row.removeAttribute('data-custom');
    }
  }

  /* ========================================================================
     FREI VERSCHIEBEN
     Über jedes Element (Inventar, Steuerung, Zweitinventar) wird ein
     Griff gelegt. Ziehen ändert --oxs-off-…-x/y (in vh, damit es auf jeder
     Auflösung gleich aussieht). Gespeichert wird beim Loslassen.
     ======================================================================== */
  var MOVE_TARGETS = [
    { key: 'player',    label: 'Mein Inventar', sel: '.inventory-wrapper > .inventory-grid-wrapper:first-child' },
    { key: 'control',   label: 'Steuerung',     sel: '.inventory-wrapper > .inventory-control' },
    { key: 'secondary', label: 'Zweitinventar', sel: '.inventory-wrapper > .inventory-control ~ .inventory-grid-wrapper' }
  ];
  var mover = null;

  function startMove() {
    if (!ui || mover) return;
    var layer = el('div', { 'class': 'oxs-move-layer' });
    var handles = MOVE_TARGETS.map(function (t) {
      var hnd = el('div', { 'class': 'oxs-move-handle', 'data-key': t.key }, [el('span', { text: '✥ ' + t.label })]);
      hnd.addEventListener('mousedown', function (e) { beginDrag(e, t); });
      layer.appendChild(hnd);
      return { t: t, el: hnd };
    });
    var bar = el('div', { 'class': 'oxs-move-bar' }, [
      el('span', { text: 'Verschiebe-Modus · Felder mit der Maus ziehen' }),
      el('button', { type: 'button', 'class': 'oxs-btn', text: 'Zurücksetzen', onclick: resetOffsets }),
      el('button', { type: 'button', 'class': 'oxs-btn oxs-btn-accent', text: 'Fertig', onclick: function () { stopMove(true); } })
    ]);
    layer.appendChild(bar);
    ['mousedown', 'click', 'contextmenu'].forEach(function (t) { layer.addEventListener(t, function (e) { e.stopPropagation(); }); });
    document.body.appendChild(layer);
    html.setAttribute('data-oxs-moving', '');
    mover = { layer: layer, handles: handles, drag: null, raf: 0 };

    (function loop() {
      if (!mover) return;
      mover.handles.forEach(function (hd) {
        var node = document.querySelector(hd.t.sel);
        if (!node) { hd.el.style.display = 'none'; return; }
        var r = node.getBoundingClientRect();
        hd.el.style.display = '';
        hd.el.style.left = r.left + 'px'; hd.el.style.top = r.top + 'px';
        hd.el.style.width = r.width + 'px'; hd.el.style.height = r.height + 'px';
      });
      mover.raf = requestAnimationFrame(loop);
    })();
  }

  function beginDrag(e, t) {
    e.preventDefault();
    var vh = window.innerHeight / 100;
    var start = { mx: e.clientX, my: e.clientY, x: settings.offsets[t.key].x, y: settings.offsets[t.key].y };
    var last = { x: start.x, y: start.y };
    var node = document.querySelector(t.sel);
    mover.drag = t.key;
    mover.layer.setAttribute('data-dragging', t.key);

    function onMove(ev) {
      var nx = Math.round((start.x + (ev.clientX - start.mx) / vh) * 10) / 10;
      var ny = Math.round((start.y + (ev.clientY - start.my) / vh) * 10) / 10;
      html.style.setProperty('--oxs-off-' + t.key + '-x', nx + 'vh');
      html.style.setProperty('--oxs-off-' + t.key + '-y', ny + 'vh');
      // nicht komplett aus dem Bild schieben (mind. 60 px sichtbar)
      var r = node && node.getBoundingClientRect();
      if (r && (r.right < 60 || r.left > window.innerWidth - 60 || r.bottom < 60 || r.top > window.innerHeight - 60)) {
        html.style.setProperty('--oxs-off-' + t.key + '-x', last.x + 'vh');
        html.style.setProperty('--oxs-off-' + t.key + '-y', last.y + 'vh');
      } else { last = { x: nx, y: ny }; }
    }
    function onUp() {
      window.removeEventListener('mousemove', onMove, true);
      window.removeEventListener('mouseup', onUp, true);
      if (!mover) return;
      mover.drag = null;
      mover.layer.removeAttribute('data-dragging');
      var s = merge(settings, {}); s.offsets = clone(settings.offsets);
      s.offsets[t.key] = { x: last.x, y: last.y };
      apply(s, true);
    }
    window.addEventListener('mousemove', onMove, true);
    window.addEventListener('mouseup', onUp, true);
  }

  function stopMove(closeAfter) {
    if (!mover) return;
    cancelAnimationFrame(mover.raf);
    mover.layer.remove();
    mover = null;
    html.removeAttribute('data-oxs-moving');
    if (closeAfter) closeMenu();
  }

  function resetOffsets() { var s = merge(settings, {}); s.offsets = clone(BASE_DEFAULTS.offsets); apply(s, true); }

  /* ========================================================================
     START
     ======================================================================== */
  apply(settings, false);

  function start() {
    buildPanel();
    var root = document.getElementById('root') || document.body;
    new MutationObserver(schedule).observe(root, {
      subtree: true, childList: true, attributes: true, attributeFilter: ['style']
    });
    new MutationObserver(schedule).observe(document.body, { childList: true });
    schedule();
    requestServerSettings();
  }

  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', start);
  else start();

  // F8/DevTools-Konsole: oxSkin.set({ theme: 'glass' }) · oxSkin.open('farben') · oxSkin.move()
  window.oxSkin = {
    get: function () { return clone(settings); },
    set: function (patch) { apply(merge(settings, patch || {}), true); },
    reset: function () { apply(defaultSettings(), true); },
    open: openMenu,
    close: closeMenu,
    move: function () { openMenu('layout'); startMove(); },
    classify: classify
  };
})();
