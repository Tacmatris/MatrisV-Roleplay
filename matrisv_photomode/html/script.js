'use strict';

const $ = (id) => document.getElementById(id);
const app = $('app');
const inGame = typeof GetParentResourceName === 'function';
const resource = inGame ? GetParentResourceName() : 'matrisv_photomode';

function post(name, data = {}) {
    if (!inGame) return Promise.resolve();
    return fetch(`https://${resource}/${name}`, {
        method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(data),
    }).catch(() => {});
}
const action = (name, args) => post('action', { name, args });

function el(tag, props = {}, ...children) {
    const node = document.createElement(tag);
    for (const [key, value] of Object.entries(props)) {
        if (key.startsWith('on')) node.addEventListener(key.slice(2), value);
        else if (key in node) node[key] = value;
        else node.setAttribute(key, value);
    }
    node.append(...children.filter((c) => c !== null && c !== undefined));
    return node;
}

/* ------------------------------------------------------------------ Zustand */

// Diese Werte braucht das Spiel. Alle anderen Regler wirken nur im Shader.
const GAME_KEYS = new Set(['muzzle', 'muzzleSize', 'muzzlePos', 'fov', 'roll', 'dof', 'dofStrength', 'dofDist', 'focusLock', 'aeLock', 'shake', 'shakeAmt',
    'dolly', 'orbit', 'orbitSpeed', 'camSpeed', 'burst', 'autoTrigger', 'freeze', 'timeOn', 'hour', 'weather',
    'timecycle', 'tcStrength', 'hideSelf', 'hideVehicle', 'expression', 'headlights', 'neon', 'plateBlur']);

// Gehört nicht in ein Preset, weil es an der konkreten Szene hängt.
const NOT_IN_PRESET = new Set(['muzzle', 'muzzlePos', 'focusLock', 'aeLock', 'dolly', 'orbit', 'autoTrigger', 'freeze', 'hideSelf',
    'hideVehicle', 'expression', 'headlights', 'neon', 'privacy', 'autoUpload', 'livePreview', 'motion', 'smartBlur', 'dofDist']);

let S = {};
let cfg = {};
let lists = {};
let lights = [];
let keyframes = [];
let contest = null;
let staff = false;
let open = false;
let tab = 'camera';
let regions = {};
let target = null;
let selection = 0;
let gain = 1;
let meterReference = null;
let smart = null;
let clipOptions = { duration: 6, easing: 'inOut', recorder: 'shadowplay' };
let vertigo = { fov: 80, seconds: 4 };
let contestTag = '';
let bindings = {};   // Schlüssel -> Aktualisierungen der gerade sichtbaren Regler
let queue = {};
let queued = false;

function flush() {
    queued = false;
    const values = queue;
    queue = {};
    post('set', { values });
}

function refresh(key) { (bindings[key] || []).forEach((update) => update()); }

function set(key, value, fromGame = false) {
    S[key] = value;
    refresh(key);
    if (key === 'aeLock') { meterReference = null; if (!value) gain = 1; }
    if (key === 'guide' || key === 'safeZone') drawGuides();
    if (['frame', 'watermark', 'stamp'].includes(key)) drawOverlay();
    if (key === 'autoTrigger' || key === 'freeze') updateStatus();
    if (!fromGame && GAME_KEYS.has(key)) {
        queue[key] = value;
        if (!queued) { queued = true; requestAnimationFrame(flush); }
    }
}

/* ------------------------------------------------------------------ Bausteine */

function bind(key, update) { (bindings[key] = bindings[key] || []).push(update); update(); }

const number = (digits, unit = '') => (v) => `${v.toFixed(digits).replace('.', ',')}${unit}`;
const percent = (v) => `${Math.round(v * 100)} %`;
const signed = (v) => `${v > 0 ? '+' : ''}${Math.round(v * 100)}`;

function slider(label, min, max, step, format, get, change) {
    const output = el('output');
    const input = el('input', { type: 'range', min, max, step, 'aria-label': label });
    const update = () => {
        const value = get();
        input.value = value;
        input.style.setProperty('--fill', `${(value - min) / (max - min) * 100}%`);
        output.textContent = format(value);
    };
    input.addEventListener('input', () => { change(parseFloat(input.value)); update(); });
    const node = el('div', { className: 'range' }, el('span', { textContent: label }), output, input);
    node.update = update;
    update();
    return node;
}

function range(key, label, min, max, step, format) {
    const node = slider(label, min, max, step, format, () => S[key], (v) => set(key, v));
    // Doppelklick stellt den Startwert wieder her
    node.addEventListener('dblclick', () => set(key, cfg.defaults[key]));
    bind(key, node.update);
    return node;
}

function toggleInput(label, get, change) {
    const input = el('input', { type: 'checkbox', className: 'switch' });
    input.addEventListener('change', () => change(input.checked));
    const node = el('label', { className: 'row' }, el('span', { textContent: label }), input);
    node.update = () => { input.checked = get(); };
    node.update();
    return node;
}

function toggle(key, label) {
    const node = toggleInput(label, () => !!S[key], (v) => set(key, v));
    bind(key, node.update);
    return node;
}

function colorInput(label, get, change) {
    const input = el('input', { type: 'color', value: get(), 'aria-label': label });
    input.addEventListener('input', () => change(input.value));
    const node = el('label', { className: 'row' }, el('span', { textContent: label }), input);
    node.update = () => { input.value = get(); };
    return node;
}

function color(key, label) {
    const node = colorInput(label, () => S[key], (v) => set(key, v));
    bind(key, node.update);
    return node;
}

function chipGroup(options, get, change) {
    const buttons = options.map(({ id, label }) => el('button', { type: 'button', textContent: label, onclick: () => { change(id); update(); } }));
    const update = () => buttons.forEach((b, i) => b.setAttribute('aria-pressed', String(options[i].id === get())));
    const node = el('div', { className: 'chips' }, ...buttons);
    node.update = update;
    update();
    return node;
}

function chips(key, options) {
    const node = chipGroup(options, () => S[key], (v) => set(key, v));
    bind(key, node.update);
    return node;
}

const button = (label, onclick, main = false) => el('button', { type: 'button', className: main ? 'btn main' : 'btn', textContent: label, onclick });
const buttons = (...items) => el('div', { className: 'btns' }, ...items);
const hint = (text) => el('p', { className: 'hint', textContent: text });
const section = (title, ...children) => el('section', {}, el('h2', { textContent: title }), ...children);

/** Inhalt nur bedienbar, wenn der Schalter an ist. */
function when(key, ...children) {
    const node = el('div', {}, ...children);
    bind(key, () => node.classList.toggle('off', !S[key]));
    return node;
}

/* ------------------------------------------------------------------ Seiten */

const PAGES = {
    camera: ['Kamera', () => [
        section('Objektiv',
            range('fov', 'Bildwinkel', cfg.minFov, cfg.maxFov, 0.5, number(0, '°')),
            range('roll', 'Neigung', -180, 180, 0.5, number(1, '°')),
            range('camSpeed', 'Kameratempo', 0.1, 3, 0.1, number(1, '×')),
            buttons(button('Horizont gerade', () => action('level')))),
        section('Fokus',
            el('div', { className: 'row' }, el('span', { textContent: 'Ziel' }), targetLabel()),
            buttons(button('Ziel im Fadenkreuz', () => action('pickTarget')), button('Eigene Figur', () => action('targetSelf')), button('Lösen', () => action('clearTarget'))),
            toggle('focusLock', 'Fokus auf Ziel halten'),
            toggle('dof', 'Tiefenunschärfe'),
            when('dof', range('dofStrength', 'Stärke', 0, 1, 0.01, percent), range('dofDist', 'Fokusdistanz', 0.2, 40, 0.1, number(1, ' m')))),
        section('Bewegung',
            toggle('shake', 'Handkamera'),
            when('shake', range('shakeAmt', 'Unruhe', 0.05, 1.5, 0.05, percent)),
            toggle('orbit', 'Um das Ziel kreisen'),
            when('orbit', range('orbitSpeed', 'Kreistempo', -60, 60, 1, number(0, '°/s'))),
            toggle('dolly', 'Dolly-Zoom'),
            when('dolly',
                hint('Beim Zoomen bleibt das Ziel gleich groß, der Hintergrund verändert sich.'),
                slider('Endwinkel', cfg.minFov, cfg.maxFov, 1, number(0, '°'), () => vertigo.fov, (v) => { vertigo.fov = v; }),
                slider('Dauer', 1, 12, 0.5, number(1, ' s'), () => vertigo.seconds, (v) => { vertigo.seconds = v; }),
                buttons(button('Abspielen', () => action('vertigo', vertigo))))),
        section('Presets', hint('Speichert Look, Linse, Rahmen und Wetter.'), presets()),
    ]],

    light: ['Licht', () => [
        section('3-Punkt-Licht',
            hint('Setzt Key, Fill und Rim passend zur aktuellen Kameraposition um das Ziel.'),
            buttons(button('Automatisch aufbauen', () => action('lightRig'), true), button('Auf Ziel zentrieren', () => action('lightCenter')))),
        ...lights.map((light, i) => {
            const send = (field) => (value) => { light[field] = value; action('light', { index: i + 1, field, value }); };
            const line = (field, label, min, max, step, format) => slider(label, min, max, step, format, () => light[field], send(field));
            return section(`${light.label}-Licht`,
                toggleInput('An', () => light.on, send('on')),
                colorInput('Farbe', () => light.color, send('color')),
                line('intensity', 'Intensität', 0, 30, 0.1, number(1)),
                line('range', 'Reichweite', 1, 20, 0.1, number(1, ' m')),
                line('angle', 'Winkel', 0, 360, 1, number(0, '°')),
                line('height', 'Höhe', -2, 6, 0.05, number(2, ' m')),
                line('distance', 'Abstand', 0.3, 12, 0.05, number(2, ' m')),
                toggleInput('Als Blitz beim Auslösen', () => light.strobe, send('strobe')),
                buttons(button('An Kameraposition setzen', () => action('lightHere', { index: i + 1 }))));
        }),
    ]],

    look: ['Look', () => [
        section('Belichtung',
            range('exposure', 'Belichtung', -3, 3, 0.05, (v) => `${v > 0 ? '+' : ''}${number(1, ' EV')(v)}`),
            toggle('aeLock', 'Belichtung auf Ziel festhalten'),
            hint('Hält die Helligkeit des Ziels konstant, auch im Gegenlicht.'),
            toggle('zebra', 'Überbelichtung anzeigen (Zebra)')),
        section('Farbe',
            range('brightness', 'Helligkeit', -1, 1, 0.01, signed),
            range('contrast', 'Kontrast', -1, 1, 0.01, signed),
            range('saturation', 'Sättigung', -1, 1, 0.01, signed)),
        section('Split-Toning',
            range('splitAmt', 'Stärke', 0, 1, 0.01, percent), color('splitShadow', 'Schatten'), color('splitLight', 'Lichter')),
        section('Spielfilter',
            chips('timecycle', [{ id: '', label: 'Keiner' }, ...lists.timecycles]),
            range('tcStrength', 'Filterstärke', 0, 1, 0.01, percent)),
    ]],

    lens: ['Linse', () => [
        section('Randabfall', range('vignette', 'Vignette', 0, 1, 0.01, percent), range('bokeh', 'Randunschärfe', 0, 1, 0.01, percent)),
        section('Film', range('grain', 'Filmkorn', 0, 1, 0.01, percent), range('halation', 'Halation', 0, 1, 0.01, percent), range('chroma', 'Farbsaum', 0, 1, 0.01, percent)),
        section('Anamorphotischer Lens-Flare', range('flare', 'Streifen', 0, 1, 0.01, percent), color('flareColor', 'Farbe')),
        section('Tilt-Shift',
            range('tilt', 'Stärke', 0, 1, 0.01, percent), range('tiltPos', 'Lage', 0, 1, 0.01, percent),
            range('tiltWidth', 'Schärfebereich', 0.02, 0.8, 0.01, percent), range('tiltAngle', 'Winkel', -90, 90, 1, number(0, '°'))),
        section('Bewegungsunschärfe',
            smart ? hint(`Beim Einfrieren gemessen: ${Math.round(smart.speed)} km/h`) : hint('Beim Einfrieren war nichts schnell genug für Smart-Blur.'),
            toggleInput('Smart-Blur', () => S.smartBlur, (v) => { set('smartBlur', v); set('motion', v && smart ? smart.amount : 0); }),
            range('motion', 'Stärke', 0, 1, 0.01, percent),
            chips('motionMode', [{ id: 'background', label: 'Hintergrund' }, { id: 'subject', label: 'Motiv' }])),
    ]],

    world: ['Welt', () => [
        section('Zeitstopp',
            chips('freeze', [{ id: 'full', label: 'Alles angehalten' }, ...(cfg.live ? [{ id: 'live', label: 'Zeit läuft' }] : []),
                ...(staff ? [{ id: 'only', label: 'Nur Auswahl' }, { id: 'except', label: 'Alles außer Auswahl' }] : [])]),
            buttons(button('Einen Moment weiter', () => action('step'))),
            staff ? hint('Auswahl: mit G ein Fahrzeug oder einen Passanten im Fadenkreuz markieren.') : null,
            staff ? el('div', { className: 'row' }, el('span', { textContent: `Ausgewählt: ${selection}` }), button('Auswahl leeren', () => action('clearSelection'))) : null),
        section('Tageszeit',
            toggle('timeOn', 'Eigene Tageszeit'),
            when('timeOn', range('hour', 'Uhrzeit', 0, 23.99, 0.05, (v) => `${String(Math.floor(v)).padStart(2, '0')}:${String(Math.floor(v % 1 * 60)).padStart(2, '0')}`)),
            hint('Zeit und Wetter siehst nur du.')),
        section('Wetter', chips('weather', [{ id: '', label: 'Server' }, ...lists.weather])),
    ]],

    scene: ['Szene', () => [
        section('Figur',
            toggle('hideSelf', 'Eigene Figur ausblenden'),
            chips('expression', [{ id: '', label: 'Standard' }, ...lists.expressions])),
        section('Mündungsfeuer',
            chips('muzzle', [{ id: 'game', label: 'Wie im Moment' }, { id: 'on', label: 'An' }, { id: 'off', label: 'Aus' }]),
            range('muzzleSize', 'Größe', 0.3, 2.5, 0.05, percent),
            range('muzzlePos', 'Abstand zur Waffe', -0.1, 0.5, 0.01, number(2, ' m')),
            hint('Nur für die Waffe deiner Figur. Beim Schalldämpfer den Abstand anpassen.')),
        section('Fahrzeug',
            toggle('hideVehicle', 'Eigenes Fahrzeug ausblenden'),
            toggle('headlights', 'Scheinwerfer'),
            toggle('neon', 'Unterbodenbeleuchtung'),
            toggle('plateBlur', 'Kennzeichen verpixeln'),
            hint('Scheinwerfer und Unterboden sehen auch andere. Beim Beenden wird der alte Zustand hergestellt.')),
    ]],

    path: ['Fahrt', () => [
        section('Keyframes',
            hint('Kamera ausrichten und mit K einen Punkt setzen. Zwei reichen für eine Fahrt.'),
            el('div', { className: 'list' }, ...keyframes.map((k, i) => el('div', {},
                el('span', { textContent: `${i + 1}. ${i === 0 ? 'Start' : i === keyframes.length - 1 ? 'Ende' : 'Mitte'} (${k.fov}°)` }),
                button('Ansehen', () => action('keyGoto', { index: i + 1 })),
                button('Löschen', () => action('keyRemove', { index: i + 1 }))))),
            buttons(button('Punkt setzen', () => action('keyAdd'), true), keyframes.length ? button('Alle löschen', () => action('keyClear')) : null)),
        section('Ablauf',
            slider('Dauer', 1, 60, 0.5, number(1, ' s'), () => clipOptions.duration, clipOption('duration')),
            chipGroup([{ id: 'linear', label: 'Gleichmäßig' }, { id: 'inOut', label: 'Weich' }, { id: 'cubic', label: 'Sehr weich' }, { id: 'in', label: 'Anfahren' }, { id: 'out', label: 'Abbremsen' }],
                () => clipOptions.easing, clipOption('easing')),
            buttons(button('Vorschau', () => action('keyPlay', { clip: false })))),
        section('Clip aufnehmen',
            hint('Countdown mit Hinweis zum Starten der Aufnahme, danach verschwindet die Oberfläche.'),
            chipGroup(lists.recorders, () => clipOptions.recorder, clipOption('recorder')),
            buttons(button('Aufnahme starten', () => action('keyPlay', { clip: true }), true))),
    ]],

    output: ['Ausgabe', () => [
        section('Hilfslinien',
            chips('guide', [{ id: 'none', label: 'Keine' }, { id: 'thirds', label: 'Drittel' }, { id: 'golden', label: 'Goldener Schnitt' }, { id: 'diagonal', label: 'Diagonale' }]),
            toggle('safeZone', 'Safe-Zone 9:16 (TikTok, Reels)'),
            toggle('peaking', 'Focus-Peaking'),
            hint('Hilfslinien, Peaking und Zebra erscheinen nie im Foto.')),
        section('Rahmen',
            chips('frame', [{ id: 'none', label: 'Ohne' }, { id: 'letterbox', label: '21:9' }, { id: 'polaroid', label: 'Polaroid' }]),
            toggle('watermark', 'Server-Wasserzeichen'), toggle('stamp', 'Datum und Uhrzeit')),
        section('Auslöser',
            toggle('autoTrigger', 'Automatischer Auslöser'),
            hint(`Löst einmal aus: beim nächsten Linksklick bei geschlossenem Menü${cfg.live ? ', bei laufender Zeit auch beim nächsten Schuss in der Nähe' : ''}.`),
            toggle('burst', 'Serie: Weitwinkel, Detail, Seite'),
            toggle('sound', 'Auslösegeräusch')),
        section('Galerie',
            cfg.privacyMode === 'player'
                ? chips('privacy', [{ id: 'name', label: 'Nur Name' }, { id: 'full', label: 'Mit Ort und Zeit' }])
                : hint(cfg.privacyMode === 'full' ? 'Veröffentlicht werden Name, Ort, Uhrzeit und Koordinaten.' : 'Veröffentlicht wird nur dein Charaktername.'),
            toggle('autoUpload', 'Fotos direkt veröffentlichen'),
            hint('Das Serverteam sieht bei jedem Upload zusätzlich Spieler, Kennung und Position.')),
        contestSection(),
        section('Leistung', toggle('livePreview', 'Effekte live anzeigen'), hint('Ausgeschaltet werden Effekte erst beim Foto berechnet.')),
    ]],
};

function targetLabel() {
    const node = el('span', { className: 'hint' });
    bind('$target', () => { node.textContent = target || 'Keins'; });
    return node;
}

function clipOption(key) {
    return (value) => { clipOptions[key] = value; action('keyOptions', { [key]: value }); };
}

function contestSection() {
    if (!staff) return contest ? section('Fotowettbewerb', hint(`Läuft gerade: #${contest.tag}. Dein Upload nimmt automatisch teil.`)) : null;
    if (contest) {
        return section('Fotowettbewerb', hint(`Läuft gerade: #${contest.tag}`), buttons(button('Wettbewerb beenden', () => action('contest', { on: false }))));
    }
    const input = el('input', { type: 'text', maxLength: 30, value: contestTag || cfg.defaultTag, 'aria-label': 'Hashtag', oninput: () => { contestTag = input.value; } });
    return section('Fotowettbewerb', input, buttons(button('Wettbewerb starten', () => action('contest', { on: true, tag: input.value }))));
}

function presets() {
    const box = el('div', { className: 'list' });
    const draw = () => box.replaceChildren(...[1, 2, 3, 4, 5].map((slot) => {
        const raw = localStorage.getItem(`pm.preset.${slot}`);
        return el('div', {},
            el('span', { textContent: `Platz ${slot}${raw ? '' : ' (leer)'}` }),
            raw ? button('Laden', () => loadPreset(raw)) : null,
            button('Speichern', () => {
                const data = Object.fromEntries(Object.entries(S).filter(([k]) => !NOT_IN_PRESET.has(k)));
                localStorage.setItem(`pm.preset.${slot}`, JSON.stringify(data));
                draw();
            }));
    }));
    draw();
    return box;
}

function loadPreset(raw) {
    let data;
    try { data = JSON.parse(raw); } catch { return toast('Dieses Preset ist beschädigt.', 'error'); }
    for (const [key, value] of Object.entries(data)) {
        if (key in S && !NOT_IN_PRESET.has(key) && typeof value === typeof S[key]) set(key, value);
    }
}

function drawPage(keepScroll = false) {
    const page = $('page');
    const scroll = page.scrollTop;
    bindings = {};
    page.replaceChildren(...PAGES[tab][1]().filter(Boolean));
    page.scrollTop = keepScroll ? scroll : 0;
    [...$('tabs').children].forEach((b) => b.setAttribute('aria-selected', String(b.dataset.id === tab)));
}

function selectTab(id) {
    tab = id;
    action('tab', { id });
    drawPage();
}

$('tabs').append(...Object.entries(PAGES).map(([id, [label]]) => {
    const node = el('button', { type: 'button', textContent: label, role: 'tab', onclick: () => selectTab(id) });
    node.dataset.id = id;
    return node;
}));

/* ------------------------------------------------------------------ Sucher */

function updateStatus() {
    const live = S.freeze !== 'full';
    $('status').textContent = live ? 'Zeit läuft' : 'Zeit angehalten';
    $('status').classList.toggle('live', live);
    $('shutter').classList.toggle('armed', !!S.autoTrigger);
    $('shutterText').textContent = S.autoTrigger ? 'Scharf: wartet auf Klick' : `Auslösen mit ${cfg.spaceUp ? 'Enter' : 'Leertaste oder Enter'}`;
}

function drawKeys() {
    const keys = [['WASD', 'Bewegen'], [cfg.spaceUp ? 'Leertaste/Strg' : 'E/Q', 'Hoch/Runter'], ['Umschalt', 'Schneller'], ['Mausrad', 'Zoom'],
        ['←/→', 'Neigen'], ['F', 'Fokus'], ['K', 'Keyframe'], ['L', 'Clip'], ['Tab', 'Menü'], ['H', 'Ausblenden'], ['Esc', 'Beenden']];
    if (staff) keys.splice(6, 0, ['G', 'Auswählen']);
    $('keys').replaceChildren(...keys.map(([key, text]) => el('span', {}, el('b', { textContent: key }), text)));
}

function drawGuides() {
    const svg = $('guides');
    const w = innerWidth, h = innerHeight;
    svg.setAttribute('viewBox', `0 0 ${w} ${h}`);
    const line = (x1, y1, x2, y2) => `<line x1="${x1 * w}" y1="${y1 * h}" x2="${x2 * w}" y2="${y2 * h}"/>`;
    const grid = (a) => line(a, 0, a, 1) + line(1 - a, 0, 1 - a, 1) + line(0, a, 1, a) + line(0, 1 - a, 1, 1 - a);
    let out = '';
    if (S.guide === 'thirds') out += grid(1 / 3);
    if (S.guide === 'golden') out += grid(0.381966);
    if (S.guide === 'diagonal') out += line(0, 0, 1, 1) + line(0, 1, 1, 0) + line(0.5, 0, 0, 0.5) + line(0.5, 0, 1, 0.5) + line(0, 0.5, 0.5, 1) + line(1, 0.5, 0.5, 1);
    if (S.safeZone) {
        const zw = Math.min(h * 9 / 16, w), x = (w - zw) / 2;
        out += `<rect class="zone" x="0" y="0" width="${x}" height="${h}"/><rect class="zone" x="${x + zw}" y="0" width="${x}" height="${h}"/>`;
        // Bereiche, die TikTok und Reels mit eigener Oberfläche überdecken
        out += `<rect class="warn" x="${x}" y="0" width="${zw}" height="${h * 0.1}"/><rect class="warn" x="${x}" y="${h * 0.8}" width="${zw}" height="${h * 0.2}"/>`;
        out += `<rect class="warn" x="${x + zw * 0.86}" y="${h * 0.42}" width="${zw * 0.14}" height="${h * 0.38}"/><rect x="${x}" y="0" width="${zw}" height="${h}"/>`;
    }
    svg.innerHTML = out;
}

/* ------------------------------------------------------------------ Rahmen (Vorschau und Export) */

const logo = new Image();
logo.onload = () => { if (open) drawOverlay(); };
logo.src = 'logo.svg';

function paintFrame(ctx, w, h) {
    let left = 0, bottom = h, right = w;
    const unit = h / 100;

    if (S.frame === 'letterbox') {
        const bar = Math.max(0, (h - w / (21 / 9)) / 2);
        ctx.fillStyle = '#000';
        ctx.fillRect(0, 0, w, bar);
        ctx.fillRect(0, h - bar, w, bar);
        bottom = h - bar;
    } else if (S.frame === 'polaroid') {
        const side = unit * 4, foot = unit * 15;
        ctx.fillStyle = '#f4f1ea';
        ctx.fillRect(0, 0, w, side);
        ctx.fillRect(0, 0, side, h);
        ctx.fillRect(w - side, 0, side, h);
        ctx.fillRect(0, h - foot, w, foot);
        ctx.strokeStyle = 'rgba(0,0,0,.18)';
        ctx.lineWidth = Math.max(1, unit * 0.12);
        ctx.strokeRect(side, side, w - side * 2, h - side - foot);
        left = side; right = w - side; bottom = h - foot;
    }

    const pad = unit * 2.6;
    ctx.save();
    ctx.shadowColor = 'rgba(0,0,0,.55)';
    ctx.shadowBlur = unit * 0.7;
    ctx.textBaseline = 'middle';
    if (S.watermark) {
        const size = unit * 3.4, y = bottom - pad - size / 2;
        ctx.globalAlpha = 0.82;
        ctx.fillStyle = '#fff';
        ctx.font = `600 ${unit * 2.1}px Bahnschrift, "Segoe UI", sans-serif`;
        ctx.textAlign = 'right';
        ctx.fillText(cfg.serverName, right - pad, y);
        const text = ctx.measureText(cfg.serverName).width;
        if (logo.complete && logo.naturalWidth) ctx.drawImage(logo, right - pad - text - size - unit * 0.9, y - size / 2, size, size);
    }
    if (S.stamp) {
        ctx.globalAlpha = 0.92;
        ctx.fillStyle = '#ff9a3d';
        ctx.font = `${unit * 2.2}px Consolas, monospace`;
        ctx.textAlign = 'left';
        const text = new Date().toLocaleString('de-DE', { day: '2-digit', month: '2-digit', year: 'numeric', hour: '2-digit', minute: '2-digit' }).replace(',', '');
        ctx.fillText(text, left + pad, bottom - pad - unit * 1.7);
    }
    ctx.restore();
}

function drawOverlay() {
    const canvas = $('frame');
    canvas.width = innerWidth;
    canvas.height = innerHeight;
    paintFrame(canvas.getContext('2d'), canvas.width, canvas.height);
}

/* ------------------------------------------------------------------ Live-Vorschau */

const EFFECTS = ['exposure', 'brightness', 'contrast', 'saturation', 'splitAmt', 'vignette', 'bokeh', 'grain', 'halation', 'chroma', 'flare', 'tilt', 'motion'];
let fxReady = false;
let gameView = null;     // null = ungeprüft, false = Spielbild nicht verfügbar
let viewStart = 0;
let lastMeter = 0;

function effectsActive() {
    return EFFECTS.some((k) => S[k] !== 0) || S.peaking || S.zebra || Math.abs(gain - 1) > 0.01 || (regions.plates || []).length > 0;
}

/** Regelt die Verstärkung so, dass das Ziel seine beim Sperren gemessene Helligkeit behält. */
function meter(time) {
    if (!S.aeLock || !regions.meter || !fxReady || time - lastMeter < 100) return;
    lastMeter = time;
    const value = FX.measure(regions.meter);
    if (value === null || gameView === false) return;
    if (meterReference === null) { meterReference = Math.max(value, 0.02); return; }
    const wanted = Math.min(4, Math.max(0.25, meterReference / Math.max(value, 0.01)));
    gain += (wanted - gain) * 0.35;
}

function tick(time) {
    if (!open) return;
    requestAnimationFrame(tick);
    if (!fxReady) return;
    meter(time);

    const show = S.livePreview && gameView !== false && effectsActive();
    if (show && gameView === null) {
        // Die Textur braucht nach dem Binden einige Frames. Danach zählt, ob ein Bild ankommt.
        if (!viewStart) viewStart = time;
        if (FX.hasGame()) gameView = true;
        else if (time - viewStart > 1500) {
            gameView = false;
            toast('Live-Vorschau der Effekte ist hier nicht verfügbar. Im Foto sind sie enthalten.', 'info');
        }
    }
    const visible = show && gameView === true;
    $('fx').hidden = !visible;
    if (visible) FX.render('game', innerWidth, innerHeight, S, { gain, regions, preview: true });
}

/* ------------------------------------------------------------------ Aufnahme */

let shots = [];
let shotId = 0;
let audio = null;

function click() {
    if (!S.sound) return;
    audio = audio || new AudioContext();
    // Zwei kurze Rauschimpulse: Verschluss auf, Verschluss zu
    for (const [delay, level] of [[0, 0.10], [0.07, 0.06]]) {
        const length = Math.floor(audio.sampleRate * 0.03);
        const buffer = audio.createBuffer(1, length, audio.sampleRate);
        const data = buffer.getChannelData(0);
        for (let i = 0; i < length; i++) data[i] = (Math.random() * 2 - 1) * Math.pow(1 - i / length, 6);
        const source = audio.createBufferSource();
        const filter = audio.createBiquadFilter();
        const volume = audio.createGain();
        source.buffer = buffer;
        filter.type = 'bandpass';
        filter.frequency.value = 2600;
        volume.gain.value = level;
        source.connect(filter).connect(volume).connect(audio.destination);
        source.start(audio.currentTime + delay);
    }
}

function loadImage(url) {
    return new Promise((resolve, reject) => {
        const image = new Image();
        image.onload = () => resolve(image);
        image.onerror = () => reject(new Error('Bild konnte nicht gelesen werden'));
        image.src = url;
    });
}

/** Rechnet Effekte und Rahmen in das Rohbild. Ohne Rohbild dient das Spielbild der NUI als Quelle. */
async function develop(url, shotRegions) {
    const image = url ? await loadImage(url) : null;
    let w = image ? image.naturalWidth : innerWidth;
    let h = image ? image.naturalHeight : innerHeight;
    const scale = Math.min(1, cfg.maxWidth / w);
    w = Math.round(w * scale); h = Math.round(h * scale);

    const out = document.createElement('canvas');
    out.width = w; out.height = h;
    const ctx = out.getContext('2d');
    if (fxReady) {
        if (image) FX.setImage(image);
        else if (!FX.hasGame()) throw new Error('Kein Spielbild verfügbar');
        FX.render(image ? 'image' : 'game', w, h, S, { gain, regions: shotRegions, preview: false });
        ctx.drawImage($('fx'), 0, 0);
        FX.clearImage();
    } else if (image) {
        ctx.drawImage(image, 0, 0, w, h);
    } else {
        throw new Error('Keine Bildquelle verfügbar');
    }
    paintFrame(ctx, w, h);
    return out.toDataURL('image/jpeg', cfg.quality);
}

async function onShot(message) {
    try {
        const result = await develop(message.image, message.regions || {});
        if (message.index === 1) {
            click();
            $('flash').classList.remove('on');
            void $('flash').offsetWidth; // Animation neu starten
            $('flash').classList.add('on');
            shots.unshift({ id: ++shotId, images: [], meta: message.meta, state: 'ready' });
            shots = shots.slice(0, 3);
        }
        shots[0].images.push(result);
        drawTray();
        if (message.index === message.total && S.autoUpload) upload(shots[0]);
    } catch (error) {
        console.error('[photomode]', error);
        toast('Das Foto konnte nicht aufgenommen werden.', 'error');
    }
    post('shotDone', { index: message.index });
}

// Fotos gehen nacheinander raus. Wer schnell knipst, verliert keins.
const waiting = [];
let sending = null;

function upload(shot) {
    if (shot.state !== 'ready') return;
    if (waiting.length >= 10) { toast('Zu viele Fotos warten auf den Upload.', 'error'); return; }
    shot.state = 'waiting';
    waiting.push(shot);
    nextUpload();
}

/** Kleinere Fassung für Discord. FiveM überträgt nur rund 100 KB pro Sekunde zum Server. */
async function compact(url) {
    const image = await loadImage(url);
    const scale = Math.min(1, cfg.uploadWidth / image.naturalWidth);
    const canvas = document.createElement('canvas');
    canvas.width = Math.round(image.naturalWidth * scale);
    canvas.height = Math.round(image.naturalHeight * scale);
    canvas.getContext('2d').drawImage(image, 0, 0, canvas.width, canvas.height);
    let data = '';
    for (const quality of [0.9, 0.82, 0.74, 0.65, 0.55, 0.45]) {
        data = canvas.toDataURL('image/jpeg', quality);
        data = data.slice(data.indexOf(',') + 1);
        if (data.length * 0.75 <= cfg.uploadBytes) break;
    }
    return data;
}

async function nextUpload() {
    if (sending || !waiting.length) { drawTray(); return; }
    const shot = sending = waiting.shift();
    shot.state = 'sending';
    drawTray();
    try {
        const images = [];
        for (const url of shot.images) images.push(await compact(url));
        post('upload', { group: shot.id, images, privacy: S.privacy, meta: shot.meta });
    } catch (error) {
        console.error('[photomode]', error);
        toast('Das Foto konnte nicht für den Upload vorbereitet werden.', 'error');
        shot.state = 'ready';
        sending = null;
        nextUpload();
    }
}

const SHOT_STATE = { waiting: 'Wartet auf Upload …', sending: 'Wird hochgeladen, dauert einige Sekunden …', done: 'Veröffentlicht' };

function drawTray() {
    $('tray').replaceChildren(...shots.map((shot) => el('div', { className: 'shot' },
        el('div', { className: 'pics' }, ...shot.images.map((src) => el('img', { src, alt: 'Aufgenommenes Foto' }))),
        shot.state === 'ready'
            ? el('div', { className: 'btns' }, button('Veröffentlichen', () => upload(shot), true), button('Löschen', () => { shots = shots.filter((s) => s !== shot); drawTray(); }))
            : el('p', { textContent: SHOT_STATE[shot.state] }))));
}

/* ------------------------------------------------------------------ Meldungen und Clip-Marker */

function toast(text, kind = 'info') {
    const node = el('p', { className: kind, textContent: text });
    $('toasts').append(node);
    while ($('toasts').children.length > 4) $('toasts').firstChild.remove();
    setTimeout(() => node.remove(), 5000);
}

let clipTimer = null;

function clip({ phase, seconds, recorder }) {
    clearInterval(clipTimer);
    const box = $('clip');
    const info = (lists.recorders || []).find((r) => r.id === recorder);
    const text = info ? `${info.label} (${info.hotkey})` : '';
    box.hidden = phase === 'run' || phase === 'off';
    if (phase === 'countdown') {
        let left = seconds;
        const draw = () => box.replaceChildren(el('strong', { textContent: left }), el('span', {}, el('em', { textContent: '● ' }), `Aufnahme jetzt starten: ${text}`));
        draw();
        clipTimer = setInterval(() => { if (--left <= 0) { clearInterval(clipTimer); box.hidden = true; } else draw(); }, 1000);
    } else if (phase === 'stop') {
        box.replaceChildren(el('span', {}, `Fahrt beendet. Aufnahme stoppen: ${text}`));
        clipTimer = setTimeout(() => { box.hidden = true; }, 3500);
    }
}

/* ------------------------------------------------------------------ Nachrichten aus dem Spiel */

const HANDLERS = {
    open(m) {
        S = { ...m.settings };
        cfg = { ...m.config, defaults: { ...m.settings } };
        lists = m.lists;
        lights = m.lights;
        staff = m.staff;
        contest = m.contest || null;
        smart = m.smart || null;
        keyframes = []; regions = {}; target = null; selection = 0; gain = 1; meterReference = null; viewStart = 0;
        if (gameView === false) gameView = null;
        if (S.smartBlur && smart) S.motion = smart.amount;
        if (!fxReady) fxReady = FX.init($('fx'));
        open = true;
        app.hidden = false;
        app.className = '';
        $('clip').hidden = true;
        resetKeys();
        action('keyOptions', clipOptions);
        action('tab', { id: tab });
        drawPage(); drawKeys(); drawGuides(); drawOverlay(); drawTray(); updateStatus();
        requestAnimationFrame(tick);
    },
    close() {
        open = false;
        releaseKeys();
        app.hidden = true;
        clearInterval(clipTimer);
        FX.releaseGame(); // sonst kopiert FiveM weiterhin jedes Bild
    },
    cursor(m) { cursorOn = m.on; drag = null; pointer = null; app.classList.toggle('no-cursor', !m.on); if (!m.on && document.activeElement) document.activeElement.blur(); },
    hidden(m) { app.classList.toggle('hide-ui', m.on); },
    values(m) { for (const [k, v] of Object.entries(m.values)) set(k, v, true); },
    cam(m) {
        regions = m.regions || {};
        for (const key of ['fov', 'roll', 'dofDist']) if (Math.abs(S[key] - m[key]) > 0.01) { S[key] = m[key]; refresh(key); }
        $('readout').textContent = `${Math.round(12 / Math.tan(m.fov * Math.PI / 360))} mm \u00b7 Fokus ${m.dofDist.toFixed(1).replace('.', ',')} m${m.range > 0.95 ? ' \u00b7 Reichweite erreicht' : ''}`;
    },
    target(m) { target = m.label || null; $('reticle').classList.toggle('locked', !!target); refresh('$target'); },
    lights(m) { lights = m.lights; if (tab === 'light') drawPage(true); },
    keyframes(m) { keyframes = Array.isArray(m.list) ? m.list : []; if (tab === 'path') drawPage(true); else toast(`Keyframes: ${keyframes.length}`); },
    selection(m) { selection = m.count; if (tab === 'world') drawPage(true); },
    contest(m) { contest = m.contest || null; if (open && tab === 'output') drawPage(true); },
    staff(m) { if (staff === m.on && cfg.live === m.live) return; staff = m.on; cfg.live = m.live; drawPage(true); drawKeys(); },
    shot: onShot,
    clip,
    capture() {},
    toast(m) { toast(m.text, m.kind); },
    upload(m) {
        if (!sending || sending.id !== m.group) return;
        sending.state = m.ok ? 'done' : 'ready';
        sending = null;
        nextUpload();
    },
};

addEventListener('message', ({ data }) => {
    const handler = data && HANDLERS[data.action];
    if (handler) handler(data);
});

/* ------------------------------------------------------------------ Eingabe */

let cursorOn = true;
let drag = null;
let pointer = null;     // letzte Mausposition bei geschlossenem Menü
let look = { dx: 0, dy: 0 };
let lookQueued = false;

function turn(dx, dy, free) {
    look.dx += dx;
    look.dy += dy;
    if (lookQueued) return;
    lookQueued = true;
    requestAnimationFrame(() => { lookQueued = false; action('look', { ...look, free }); look = { dx: 0, dy: 0 }; });
}

/** Am Bildschirmrand kommt keine Mausbewegung mehr an, deshalb dreht die Kamera dort weiter. */
function turnAtEdge() {
    if (open && !cursorOn && pointer) {
        const side = (v, max) => (v <= 1 ? -1 : v >= max - 2 ? 1 : 0);
        const dx = side(pointer.x, innerWidth), dy = side(pointer.y, innerHeight);
        if (dx || dy) turn(dx * 8, dy * 8, true);
    }
}
setInterval(turnAtEdge, 16);

$('viewport').addEventListener('pointerdown', (e) => {
    if (document.activeElement) document.activeElement.blur();
    if (!cursorOn) {
        if (e.button === 0) { action('key', { name: 'click', on: true }); action('key', { name: 'click', on: false }); }
        return;
    }
    drag = { x: e.clientX, y: e.clientY };
    $('viewport').setPointerCapture(e.pointerId);
});
$('viewport').addEventListener('pointermove', (e) => {
    const last = cursorOn ? drag : pointer;
    const now = { x: e.clientX, y: e.clientY };
    if (cursorOn) { if (drag) drag = now; } else pointer = now;
    if (last) turn(now.x - last.x, now.y - last.y, !cursorOn);
});
for (const type of ['pointerup', 'pointercancel']) $('viewport').addEventListener(type, () => { drag = null; });
$('viewport').addEventListener('wheel', (e) => { if (e.deltaY) action('zoom', { dir: Math.sign(e.deltaY) }); }, { passive: true });
addEventListener('contextmenu', (e) => e.preventDefault());

$('shutter').addEventListener('click', () => action('shoot'));

/* Tastatur: Die NUI hat den vollen Fokus, das Spiel und andere Scripts bekommen keine Taste.
   Nur die Tasten aus Config.Controls gehen als Kamerabefehl an Lua. */

const KEY_CODES = { 9: 'Tab', 13: 'Enter', 16: 'ShiftLeft', 17: 'ControlLeft', 27: 'Escape', 32: 'Space', 37: 'ArrowLeft', 38: 'ArrowUp', 39: 'ArrowRight', 40: 'ArrowDown' };
const pressed = new Map(); // KeyboardEvent.code -> Name aus Config.Controls
let keyNames = {};      // KeyboardEvent.code -> Name aus Config.Controls
let toggleCode = '';
let toggleSeen = 0;

function codeOf(e) {
    if (e.code) return e.code;
    const k = e.keyCode;
    if (k >= 65 && k <= 90) return `Key${String.fromCharCode(k)}`;
    if (k >= 112 && k <= 123) return `F${k - 111}`;
    return KEY_CODES[k] || '';
}

/** Name der Kamerataste, notfalls über den Tastencode von Windows, falls e.code nicht passt. */
function nameOf(e, code) {
    return keyNames[code] || keyNames[codeOf({ keyCode: e.keyCode })];
}

function labelToCode(label) {
    if (/^[A-Z]$/i.test(label)) return `Key${label.toUpperCase()}`;
    if (/^\d$/.test(label)) return `Digit${label}`;
    return label;
}

function resetKeys() {
    pressed.clear();
    keyNames = {};
    for (const [name, code] of Object.entries(cfg.controls || {})) keyNames[code] = name;
    toggleCode = labelToCode(cfg.toggleKey || 'F9');
    toggleSeen = performance.now(); // die Taste zum Öffnen ist jetzt meist noch gedrückt
}

function releaseKeys() {
    for (const name of pressed.values()) if (name) action('key', { name, on: false });
    pressed.clear();
}

const isText = (node) => node && node.matches && node.matches('input[type=text]');
addEventListener('focusin', (e) => { if (isText(e.target)) releaseKeys(); });
addEventListener('blur', (e) => { if (e.target === window) releaseKeys(); });

addEventListener('keydown', (e) => {
    if (isText(e.target)) {
        if (e.key === 'Enter' || e.key === 'Escape') e.target.blur();
        return;
    }
    e.preventDefault(); // sonst würde z. B. die Leertaste zusätzlich den zuletzt geklickten Knopf drücken
    const code = codeOf(e);
    if (!open || pressed.has(code)) return;
    if (code === toggleCode) {
        if (e.altKey) return; // Alt+F9 startet und stoppt ShadowPlay
        const repeat = performance.now() - toggleSeen < 1100;
        toggleSeen = performance.now();
        if (repeat) return;
    }
    const name = nameOf(e, code);
    pressed.set(code, name);
    // Beenden wirkt beim Loslassen, sonst bekäme das Spiel den Rest des Tastendrucks.
    if (name && name !== 'exit') action('key', { name, on: true });
});

addEventListener('keyup', (e) => {
    if (isText(e.target)) return;
    e.preventDefault();
    const code = codeOf(e);
    if (code === toggleCode) toggleSeen = -Infinity;
    const name = pressed.get(code);
    if (!pressed.delete(code) || !open) return;
    if (code === toggleCode) { action('exit'); return; }
    if (!name) return;
    if (name === 'exit') action('key', { name: 'exit', on: true });
    action('key', { name, on: false });
});
addEventListener('resize', () => { if (open) { drawGuides(); drawOverlay(); } });
