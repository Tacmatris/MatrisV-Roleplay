'use strict';

const $ = id => document.getElementById(id);
const RESOURCE = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'ms_blip';
const ICON_URL = 'https://docs.fivem.net/blips/';
const iconById = new Map(ICONS.map(icon => [icon[0], icon]));
const colorById = new Map(COLORS);

// Ausschnitt der Spielkarte: 2 x 3 Kacheln zu je 4500 Metern.
const WORLD = { left: -4140, top: 8400, tile: 4500, pxPerMeter: 0.1 };

const ERRORS = {
  label: 'Bitte einen Namen mit höchstens 80 Zeichen eingeben.',
  description: 'Die Beschreibung ist zu lang (höchstens 600 Zeichen).',
  image: 'Das Bild muss mit https:// beginnen oder unter images/ liegen.',
  coords: 'Die Position ist ungültig.',
  style: 'Symbol, Farbe oder Größe ist ungültig.',
  zone: 'Die Maße der Zone sind ungültig (1 bis 10000 Meter).',
  empty: 'Ohne Symbol braucht der Blip eine Zone.',
  jobs: 'Bitte mindestens einen Job auswählen.',
  symbol: 'Das eigene Symbol ist ungültig.',
  icon: 'Das Bild konnte nicht als Symbol gespeichert werden.',
  link: 'Bitte einen öffentlichen Link eingeben, der mit https:// beginnt.',
  download: 'Unter diesem Link war kein Bild erreichbar.',
  tooBig: 'Das Bild ist größer als 8 MB.',
  noImage: 'Der Link führt nicht direkt zu einem Bild (PNG, JPG, WebP oder GIF).',
  visibility: 'Die Sichtbarkeit ist ungültig.',
  missing: 'Diesen Blip gibt es nicht mehr.',
  permission: 'Dafür fehlt dir die Berechtigung.',
  write: 'Die Datei konnte auf dem Server nicht geschrieben werden. Die Änderung gilt nur bis zum Neustart.',
  timeout: 'Der Server hat nicht geantwortet. Gib im Chat /blipcheck ein, den Grund zeigt dann die F8-Konsole.',
  error: 'Auf dem Server ist ein Fehler aufgetreten. Details stehen in der Server-Konsole.',
};

let blips = [];
let jobs = [];
let player = { x: 0, y: 0, z: 30 };
let draft = null;       // Blip im Formular; ohne id = neu
let placing = false;
let foreign = [];           // Blips anderer Scripts
let picked = null;          // davon auf der Karte oder in der Liste angeklickt
let trash = [];
let iconIds = [];           // eigene Bilder auf dem Server
const ownIcons = new Map(); // davon schon geladen: id -> Data-URL
const view = { x: 0, y: 0, zoom: 1 };

// Antwortet immer: Kommt nichts zurück, gibt es `fallback`. Der Client bricht Anfragen an
// den Server nach 30 Sekunden selbst ab, die Grenze hier ist nur das letzte Netz.
async function post(name, data = {}, fallback = false) {
  try {
    const response = await fetch(`https://${RESOURCE}/${name}`, {
      method: 'POST', body: JSON.stringify(data), signal: AbortSignal.timeout(40000),
    });
    return await response.json();
  } catch {
    return fallback;
  }
}

const NO_ANSWER = { ok: false, result: 'timeout' };

function el(tag, props = {}, ...children) {
  const node = Object.assign(document.createElement(tag), props);
  node.append(...children);
  return node;
}

let toastTimer;
function toast(message, error = false) {
  // Offene Dialoge liegen über allem, deshalb muss die Meldung mit hinein.
  (document.querySelector('dialog[open]') || $('app')).append($('toast'));
  $('toast').textContent = message;
  $('toast').className = error ? 'error' : '';
  $('toast').hidden = false;
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => { $('toast').hidden = true; }, error ? 6000 : 2500);
}

for (const dialog of document.querySelectorAll('dialog')) dialog.addEventListener('close', () => $('app').append($('toast')));

async function act(name, data, success) {
  const answer = await post('action', { name, data }, NO_ANSWER);
  if (answer.ok) {
    toast(success);
  } else if (answer.result === 'import') {
    const where = answer.detail ? ` Eintrag ${answer.detail.index}: ${ERRORS[answer.detail.field] || 'ungültig'}` : '';
    toast(`Import abgebrochen, nichts wurde übernommen.${where}`, true);
  } else {
    toast(ERRORS[answer.result] || 'Das hat nicht geklappt.', true);
  }
  return answer;
}

// Symbole ---------------------------------------------------------------------

// Adresse des eigenen Bildes oder null, solange es noch lädt.
function ownIconUrl(symbol) {
  const id = symbol.match(/^icon:(\w+)$/)?.[1];
  return id ? ownIcons.get(id) || null : symbol;
}

async function loadOwnIcons() {
  const missing = iconIds.filter(id => !ownIcons.has(id));
  if (!missing.length) return;
  for (const [id, data] of Object.entries(await post('icons', { ids: missing }, {}))) ownIcons.set(id, data);
  redraw();
  if ($('icons').open) drawOwnIcons();
}

function blipImage(blip) {
  const url = blip.symbol && ownIconUrl(blip.symbol);
  return url ? el('img', { src: url, alt: '', draggable: false }) : iconImage(blip.sprite);
}

function iconImage(sprite) {
  const icon = iconById.get(sprite);
  if (!icon) return document.createTextNode(sprite);
  const img = el('img', { src: ICON_URL + icon[2], alt: icon[1], loading: 'lazy', draggable: false });
  img.onerror = () => img.replaceWith(String(sprite));
  return img;
}

const color = id => colorById.get(id) || '#fefefe';

// Karte ---------------------------------------------------------------------------

const toWorldPx = (x, y) => [(x - WORLD.left) * WORLD.pxPerMeter, (WORLD.top - y) * WORLD.pxPerMeter];
const toScreen = (x, y) => {
  const [px, py] = toWorldPx(x, y);
  return [px * view.zoom + view.x, py * view.zoom + view.y];
};
const toCoords = (sx, sy) => ({
  x: (sx - view.x) / view.zoom / WORLD.pxPerMeter + WORLD.left,
  y: WORLD.top - (sy - view.y) / view.zoom / WORLD.pxPerMeter,
});

function setMapStyle(style) {
  $('tiles').src = `map/${style}.webp`;
  $('map').classList.toggle('satellite', style === 'satellite');
  for (const button of document.querySelectorAll('[data-style]')) button.classList.toggle('active', button.dataset.style === style);
}
for (const button of document.querySelectorAll('[data-style]')) button.onclick = () => setMapStyle(button.dataset.style);

// Alle Blips, wobei der gerade bearbeitete durch seinen Entwurf ersetzt wird.
function visibleBlips() {
  const all = blips.filter(blip => !draft || blip.id !== draft.id);
  return draft ? [...all, draft] : all;
}

function drawView() {
  $('world').style.transform = `translate(${view.x}px, ${view.y}px) scale(${view.zoom})`;
  for (const marker of $('markers').children) {
    const [x, y] = toScreen(marker.coords.x, marker.coords.y);
    marker.style.left = `${x}px`;
    marker.style.top = `${y}px`;
  }
}

function drawMap() {
  const zones = [], markers = [];
  for (const blip of visibleBlips()) {
    const { x, y } = blip.coords;
    if (!Number.isFinite(x) || !Number.isFinite(y)) continue;

    if (blip.zone) {
      const zone = el('div', { className: `zone ${blip.zone.shape}` });
      const circle = blip.zone.shape === 'circle';
      const [left, top] = toWorldPx(x, y);
      zone.style.left = `${left}px`;
      zone.style.top = `${top}px`;
      zone.style.width = `${(circle ? blip.zone.radius * 2 : blip.zone.width) * WORLD.pxPerMeter}px`;
      zone.style.height = `${(circle ? blip.zone.radius * 2 : blip.zone.height) * WORLD.pxPerMeter}px`;
      zone.style.background = color(blip.zone.color);
      zone.style.opacity = blip.zone.alpha / 255;
      if (!circle) zone.style.setProperty('--r', `${-blip.zone.rotation}deg`);
      zones.push(zone);
    }

    const marker = el('button', { type: 'button', className: 'marker', title: blip.label || 'Neuer Blip' });
    marker.coords = blip.coords;
    marker.style.setProperty('--c', color(blip.showIcon ? blip.color : blip.zone?.color));
    if (blip.showIcon) marker.append(blipImage(blip));
    marker.classList.toggle('own', !!(blip.showIcon && blip.symbol && ownIconUrl(blip.symbol)));
    if (blip === draft) marker.classList.add('selected');
    marker.onclick = () => { if (blip !== draft) edit(blip); };
    markers.push(marker);
  }
  for (const blip of foreign) {
    const marker = el('button', { type: 'button', className: 'marker foreign', title: foreignName(blip) });
    marker.coords = blip.coords;
    marker.style.setProperty('--c', color(blip.color));
    marker.classList.toggle('selected', blip.key === picked);
    marker.append(iconImage(blip.sprite));
    marker.onclick = () => pickForeign(blip);
    markers.unshift(marker);
  }

  const you = el('div', { id: 'you' });
  you.coords = player;
  markers.unshift(you);
  $('zones').replaceChildren(...zones);
  $('markers').replaceChildren(...markers);
  drawView();
}

function centerOn(coords, zoom = view.zoom) {
  const box = $('map').getBoundingClientRect();
  view.zoom = zoom;
  const [px, py] = toWorldPx(coords.x, coords.y);
  view.x = box.width / 2 - px * zoom;
  view.y = box.height / 2 - py * zoom;
  drawView();
}

function setPlacing(on) {
  placing = on;
  $('map').classList.toggle('placing', on);
  $('hint').hidden = !on;
  $('p-map').classList.toggle('active', on);
}

let drag = null;
$('map').addEventListener('pointerdown', event => {
  if (event.button !== 0 || event.target.closest('button')) return;
  drag = { x: event.clientX, y: event.clientY, viewX: view.x, viewY: view.y, moved: false };
  $('map').setPointerCapture(event.pointerId);
});
$('map').addEventListener('pointermove', event => {
  const box = $('map').getBoundingClientRect();
  const at = toCoords(event.clientX - box.left, event.clientY - box.top);
  $('cursor').textContent = `${at.x.toFixed(0)}, ${at.y.toFixed(0)}`;
  if (!drag) return;
  const dx = event.clientX - drag.x, dy = event.clientY - drag.y;
  if (!drag.moved && Math.hypot(dx, dy) < 4) return;
  drag.moved = true;
  $('map').classList.add('dragging');
  view.x = drag.viewX + dx;
  view.y = drag.viewY + dy;
  drawView();
});
$('map').addEventListener('pointerup', async event => {
  const wasClick = drag && !drag.moved;
  drag = null;
  $('map').classList.remove('dragging');
  if (!wasClick || !placing || !draft) return;

  const box = $('map').getBoundingClientRect();
  const at = toCoords(event.clientX - box.left, event.clientY - box.top);
  const target = draft;
  setPlacing(false);
  // Ohne Antwort bleibt die Stelle trotzdem gültig, nur die Höhe ist dann geschätzt.
  const coords = await post('position', { kind: 'map', ...at }, { ...at, z: 30 });
  if (coords && draft === target) setCoords(coords);
});
$('map').addEventListener('pointercancel', () => { drag = null; $('map').classList.remove('dragging'); });
$('map').addEventListener('wheel', event => {
  event.preventDefault();
  const box = $('map').getBoundingClientRect();
  const sx = event.clientX - box.left, sy = event.clientY - box.top;
  const zoom = Math.min(12, Math.max(0.4, view.zoom * (event.deltaY < 0 ? 1.2 : 1 / 1.2)));
  view.x = sx - (sx - view.x) * zoom / view.zoom;
  view.y = sy - (sy - view.y) * zoom / view.zoom;
  view.zoom = zoom;
  drawView();
}, { passive: false });

// Vorschau der Infokarte --------------------------------------------------------------

const TEXT_COLORS = { r: '#e03232', g: '#71cb71', b: '#5db6e5', y: '#eec64e', o: '#ff8555', p: '#8466e2', c: '#9b9b9b', m: '#646464', u: '#000', w: '#fff', s: '' };

function drawCard() {
  const text = draft?.description.trim() || '';
  const image = draft?.image.trim() || '';
  $('card').hidden = !draft || !draft.showIcon || (!text && !image);
  if ($('card').hidden) return;

  $('card-title').textContent = draft.label;
  const hasPhoto = /^(https:\/\/|images\/)/.test(image);
  $('card-photo').hidden = !hasPhoto;
  for (const layer of $('card-photo').children) {
    layer.style.backgroundImage = hasPhoto ? `url("${image.replace(/["\\\s]/g, '')}")` : '';
  }

  // Farbcodes wie ~r~ und Umbrüche ~n~ so darstellen wie das Spiel.
  const parts = [];
  let current = '';
  for (const [index, part] of text.split(/~(\w)~/).entries()) {
    if (index % 2 === 0) {
      const span = el('span', { textContent: part });
      span.style.color = current;
      parts.push(span);
    } else if (part === 'n') {
      parts.push('\n');
    } else if (part in TEXT_COLORS) {
      current = TEXT_COLORS[part];
    }
  }
  $('card-text').replaceChildren(...(text ? parts : []));
}

// Löschen ---------------------------------------------------------------------------------

// Erster Klick fragt nach, zweiter Klick innerhalb von drei Sekunden löscht.
function armDelete(button, question, run) {
  const label = button.textContent;
  let timer;
  const disarm = () => {
    clearTimeout(timer);
    button.classList.remove('sure');
    button.textContent = label;
  };
  button.onclick = () => {
    if (button.classList.contains('sure')) {
      disarm();
      run();
      return;
    }
    button.classList.add('sure');
    button.textContent = question;
    timer = setTimeout(disarm, 3000);
  };
  return disarm;
}

async function deleteBlip(id) {
  const answer = await act('delete', { id }, 'Blip gelöscht.');
  if (!answer.ok) return;
  blips = blips.filter(blip => blip.id !== id);
  if (draft?.id === id) closeForm();
  else redraw();
}

// Blips anderer Scripts ----------------------------------------------------------------------

// Den Namen gibt GTA nicht heraus, deshalb Symbol und Gegend.
function foreignName(blip) {
  if (blip.label) return blip.label;   // per Export angelegt, dann ist der Name bekannt
  const name = iconById.get(blip.sprite)?.[1].replaceAll('_', ' ') || `Symbol ${blip.sprite}`;
  return blip.place && blip.place !== 'NULL' ? `${name}, ${blip.place}` : name;
}

function pickForeign(blip) {
  if (!mayDiscard()) return false;
  if (draft) closeForm();
  picked = blip.key;
  $('search').value = '';
  redraw();
  $('blips').querySelector('.selected')?.scrollIntoView({ block: 'center' });
  return true;
}

async function deleteForeign(blip) {
  const { sprite, color: blipColor, coords } = blip;
  const answer = await act('removeForeign', { sprite, color: blipColor, x: coords.x, y: coords.y, label: foreignName(blip) }, 'Blip gelöscht.');
  if (!answer.ok) return;
  foreign = foreign.filter(other => other.key !== blip.key);
  redraw();
}

function drawTrash() {
  $('trash-open').textContent = `Papierkorb (${trash.length})`;
  $('trash-list').replaceChildren(...trash.map(blip => {
    const icon = el('span', { className: 'icon' }, iconImage(blip.sprite));
    icon.style.setProperty('--c', color(blip.color));
    const button = el('button', { type: 'button', textContent: 'Zurückholen' });
    button.onclick = () => act('restore', { id: blip.id }, 'Blip ist wieder da.');
    return el('li', {}, icon, el('span', { className: 'name', textContent: blip.label }),
      el('span', { className: 'tag', textContent: blip.foreign ? 'anderes Script' : 'config.lua' }), button);
  }));
  if (!trash.length) $('trash-list').append(el('li', { textContent: 'Der Papierkorb ist leer. Selbst angelegte Blips landen nicht hier, sie werden sofort gelöscht.' }));
}

// Liste ---------------------------------------------------------------------------------

function drawList() {
  const query = $('search').value.trim().toLowerCase();
  const matches = blips.filter(blip => blip.label.toLowerCase().includes(query));
  $('count').textContent = blips.length;
  $('blips').replaceChildren(...matches.map(blip => {
    const icon = el('span', { className: 'icon' });
    icon.style.setProperty('--c', color(blip.showIcon ? blip.color : blip.zone?.color));
    icon.append(blip.showIcon ? blipImage(blip) : '');
    const button = el('button', { type: 'button', className: draft && draft.id === blip.id ? 'selected' : '' },
      icon,
      el('span', { className: 'name', textContent: blip.label, title: blip.label }),
      el('span', { className: 'tag', textContent: { override: 'geändert', custom: 'eigener' }[blip.source] || '' }));
    button.onclick = () => { if (edit(blip)) centerOn(blip.coords, Math.max(view.zoom, 2)); };

    const remove = el('button', { type: 'button', className: 'remove', title: `„${blip.label}“ löschen`, ariaLabel: `${blip.label} löschen` });
    armDelete(remove, 'Löschen?', () => deleteBlip(blip.id));
    return el('li', {}, button, remove);
  }));
  if (!matches.length) {
    $('blips').append(el('li', { className: 'empty', textContent: query ? 'Kein eigener Blip gefunden.' : 'Noch keine Blips angelegt.' }));
  }

  const others = foreign.filter(blip => foreignName(blip).toLowerCase().includes(query));
  if (!others.length) return;
  $('blips').append(el('li', { className: 'section' }, 'Andere Scripts', el('span', { textContent: others.length })));
  $('blips').append(...others.map(blip => {
    const icon = el('span', { className: 'icon' }, iconImage(blip.sprite));
    icon.style.setProperty('--c', color(blip.color));
    const button = el('button', { type: 'button', className: blip.key === picked ? 'selected' : '' },
      icon, el('span', { className: 'name', textContent: foreignName(blip), title: foreignName(blip) }));
    button.onclick = () => { if (pickForeign(blip)) centerOn(blip.coords, Math.max(view.zoom, 2)); };
    const remove = el('button', { type: 'button', className: 'remove', title: 'Diesen Blip löschen', ariaLabel: `${foreignName(blip)} löschen` });
    armDelete(remove, 'Löschen?', () => deleteForeign(blip));
    return el('li', {}, button, remove);
  }));
}

// Formular --------------------------------------------------------------------------------

let untouched = '';     // Stand des Entwurfs beim Öffnen
let warnedAt = 0;

function defaults() {
  return {
    label: '', description: '', image: '', coords: { ...player },
    sprite: 1, symbol: '', color: 0, scale: 0.7, display: 4, shortRange: true, showIcon: true,
    zone: null, visibility: 'all', jobs: [],
  };
}

// Schützt ungespeicherte Eingaben: Der erste Versuch warnt, der zweite verwirft sie.
function mayDiscard() {
  if (!draft || JSON.stringify(draft) === untouched || Date.now() - warnedAt < 4000) {
    warnedAt = 0;
    return true;
  }
  warnedAt = Date.now();
  toast('Der Blip ist noch nicht gespeichert. Noch einmal klicken, um die Änderungen zu verwerfen.', true);
  return false;
}

function edit(blip) {
  if (!mayDiscard()) return false;
  picked = null;
  draft = { ...defaults(), ...structuredClone(blip) };
  draft.zone = draft.zone || null;
  draft.jobs = draft.jobs || [];
  untouched = JSON.stringify(draft);
  setPlacing(!draft.id);
  fillForm();
  redraw();
  return true;
}

function closeForm() {
  draft = null;
  setPlacing(false);
  $('form').hidden = true;
  redraw();
}

function redraw() {
  drawTrash();
  drawList();
  drawMap();
  drawCard();
}

function swatches(container, selected, pick) {
  const list = $(container);
  if (!list.childElementCount) {
    list.append(...COLORS.map(([id, hex]) => {
      const button = el('button', { type: 'button', className: 'swatch', title: `Farbe ${id}` });
      button.style.setProperty('--c', hex);
      button.colorId = id;
      return button;
    }));
  }
  for (const button of list.children) {
    button.classList.toggle('selected', button.colorId === selected);
    button.onclick = () => pick(button.colorId);
  }
}

// Versteht 12.5 und 12,5. Kein gültiger Wert ergibt NaN, den Fehler meldet dann der Server.
const toNumber = value => value.trim() ? Number(value.trim().replace(',', '.')) : NaN;
const rounded = value => Number.isFinite(value) ? Math.round(value * 100) / 100 : '';

const ZONE_FIELDS = {
  'z-radius': ['radius', 150], 'z-width': ['width', 200], 'z-height': ['height', 200],
  'z-rotation': ['rotation', 0], 'z-alpha': ['alpha', 100],
};

// Jedes Feld ändert genau seinen Wert. Was niemand anfasst, bleibt wie gespeichert,
// auch wenn ein Regler den Wert gar nicht anzeigen kann.
const FIELDS = {
  'f-label': input => { draft.label = input.value; },
  'f-description': input => { draft.description = input.value; },
  'f-image': input => { draft.image = input.value; },
  'f-x': input => { draft.coords.x = toNumber(input.value); },
  'f-y': input => { draft.coords.y = toNumber(input.value); },
  'f-z': input => { draft.coords.z = toNumber(input.value); },
  'f-icon': input => { draft.showIcon = input.checked; },
  'f-scale': input => { draft.scale = Number(input.value); },
  'f-display': input => { draft.display = Number(input.value); },
  'f-short': input => { draft.shortRange = input.checked; },
  'f-visibility': input => { draft.visibility = input.value; },
  'f-zone': input => { draft.zone = input.value ? newZone(input.value) : null; },
};
for (const [id, [key]] of Object.entries(ZONE_FIELDS)) {
  FIELDS[id] = input => { draft.zone[key] = toNumber(input.value) || 0; };
}

// Beim Wechsel der Form bleiben Farbe, Deckkraft und passende Maße erhalten.
function newZone(shape) {
  const zone = { shape, color: draft.zone?.color ?? draft.color };
  for (const [key, fallback] of Object.values(ZONE_FIELDS)) zone[key] = draft.zone?.[key] ?? fallback;
  return zone;
}

function fillForm() {
  $('form').hidden = false;
  $('f-label').value = draft.label;
  $('f-description').value = draft.description;
  $('f-image').value = draft.image;
  $('f-icon').checked = draft.showIcon;
  $('f-scale').value = draft.scale;
  // Werte, die nur in der config.lua vorkommen, als eigene Auswahl anbieten.
  if (![...$('f-display').options].some(option => Number(option.value) === draft.display)) {
    $('f-display').append(new Option(`Wert ${draft.display}`, draft.display));
  }
  $('f-display').value = draft.display;
  $('f-short').checked = draft.shortRange;
  $('f-zone').value = draft.zone?.shape || '';
  $('f-visibility').value = draft.visibility;
  fillCoords();
  fillZone();
  fillJobs();

  $('delete').hidden = !draft.id;
  $('reset').hidden = draft.source !== 'override';
  disarmDelete();
  $('form').querySelector('.fields').scrollTop = 0;
  updateForm();
}

function fillCoords() {
  for (const axis of ['x', 'y', 'z']) $(`f-${axis}`).value = rounded(draft.coords[axis]);
}

function fillZone() {
  for (const [id, [key, fallback]] of Object.entries(ZONE_FIELDS)) $(id).value = draft.zone?.[key] ?? fallback;
}

function fillJobs() {
  const known = new Set(jobs.map(job => job.name));
  const all = [...jobs, ...draft.jobs.filter(name => !known.has(name)).map(name => ({ name, label: name }))];
  $('jobs').replaceChildren(...all.map(job => {
    const input = el('input', { type: 'checkbox', checked: draft.jobs.includes(job.name) });
    input.onchange = () => {
      draft.jobs = input.checked ? [...draft.jobs, job.name] : draft.jobs.filter(name => name !== job.name);
    };
    return el('label', { className: 'check' }, input, job.label);
  }));
  if (!all.length) $('jobs').append('Der Server hat keine Jobs gemeldet.');
}

function setCoords({ x, y, z }) {
  draft.coords = { x, y, z };
  fillCoords();
  drawMap();
}

// Zeichnet alles neu, was vom Entwurf abhängt.
function updateForm() {
  const zone = draft.zone;
  $('f-left').textContent = `${600 - draft.description.length} Zeichen übrig`;
  $('scale-value').textContent = draft.scale.toFixed(2);
  $('icon-fields').hidden = !draft.showIcon;
  $('zone-fields').hidden = !zone;
  $('jobs').hidden = draft.visibility !== 'jobs';
  for (const node of document.querySelectorAll('[data-shape]')) node.hidden = node.dataset.shape !== zone?.shape;
  if (zone) {
    $('rotation-value').textContent = `${zone.rotation ?? 0}°`;
    $('alpha-value').textContent = `${Math.round(zone.alpha / 2.55)} %`;
    swatches('zone-colors', zone.color, id => { draft.zone.color = id; updateForm(); });
  }

  const icon = iconById.get(draft.sprite);
  $('icon-preview').replaceChildren(blipImage(draft));
  $('symbol-note').hidden = !draft.symbol;
  $('icon-name').textContent = draft.symbol ? 'Eigenes Bild' : icon ? `${icon[1]} (${icon[0]})` : `Symbol ${draft.sprite}`;
  swatches('colors', draft.color, id => { draft.color = id; updateForm(); });

  drawMap();
  drawCard();
}

$('form').addEventListener('input', event => {
  const change = FIELDS[event.target.id];
  if (!change) return;
  change(event.target);
  if (event.target.id === 'f-zone') fillZone();
  updateForm();
});

$('form').addEventListener('submit', async event => {
  event.preventDefault();
  const target = draft;
  const { source, rev, zone, ...data } = draft;
  $('save').disabled = true;
  const answer = await act('save', { ...data, zone: zone || undefined }, 'Blip gespeichert.');
  $('save').disabled = false;
  if (answer.ok && draft === target) closeForm();
});

const disarmDelete = armDelete($('delete'), 'Wirklich löschen?', () => deleteBlip(draft.id));
$('reset').onclick = async () => {
  const target = draft;
  const answer = await act('reset', { id: target.id }, 'Blip auf den Stand der config.lua gesetzt.');
  if (answer.ok && draft === target) closeForm();
};
$('cancel').onclick = closeForm;
$('new').onclick = () => edit(defaults());
$('trash-open').onclick = () => $('trash').showModal();
$('search').oninput = drawList;

// Position ------------------------------------------------------------------------------------

$('p-map').onclick = () => setPlacing(!placing);

async function takePosition(kind, problem) {
  const target = draft;
  setPlacing(false);
  const coords = await post('position', { kind });
  if (draft !== target) return;
  if (!coords) return toast(problem, true);
  setCoords(coords);
  centerOn(coords);
}
$('p-player').onclick = () => takePosition('player', 'Deine Position war nicht abrufbar.');
$('p-waypoint').onclick = () => takePosition('waypoint', 'Setze zuerst einen Wegpunkt auf der Karte.');

$('p-aim').onclick = async () => {
  setPlacing(false);
  $('app').hidden = true;
  if (await post('aim')) return;
  $('app').hidden = false;
  toast('Anvisieren ist gerade nicht möglich.', true);
};

// Dialoge ------------------------------------------------------------------------------------

function drawIcons() {
  const query = $('icon-search').value.trim().toLowerCase();
  const matches = ICONS.filter(([id, name]) => name.toLowerCase().includes(query) || String(id) === query);
  $('icon-grid').replaceChildren(...matches.map(icon => {
    const button = el('button', { type: 'button', title: icon[1], className: !draft.symbol && draft.sprite === icon[0] ? 'selected' : '' },
      iconImage(icon[0]), el('span', { textContent: `${icon[0]} ${icon[1]}` }));
    button.onclick = () => { draft.sprite = icon[0]; draft.symbol = ''; $('icons').close(); updateForm(); };
    return button;
  }));
  if (!matches.length) $('icon-grid').append('Kein Symbol gefunden.');
}
$('icon-open').onclick = () => {
  $('icon-search').value = '';
  $('own-edit').hidden = true;
  $('own-link').value = '';
  showTab(draft.symbol ? 'own' : 'game');
  drawIcons();
  drawOwnIcons();
  $('icons').showModal();
  $('icon-grid').querySelector('.selected')?.scrollIntoView({ block: 'center' });
};
$('icon-search').oninput = drawIcons;

function showTab(name) {
  for (const tab of ['game', 'own']) {
    $(`tab-${tab}`).classList.toggle('active', tab === name);
    $(`page-${tab}`).hidden = tab !== name;
  }
}
$('tab-game').onclick = () => showTab('game');
$('tab-own').onclick = () => showTab('own');

function useSymbol(symbol) {
  draft.symbol = symbol;
  $('icons').close();
  updateForm();
}

function drawOwnIcons() {
  const ready = iconIds.filter(id => ownIcons.has(id));
  $('own-grid').replaceChildren(...ready.map(id => {
    const symbol = `icon:${id}`;
    const button = el('button', { type: 'button', className: draft.symbol === symbol ? 'selected' : '', title: 'Dieses Bild verwenden' },
      el('img', { src: ownIcons.get(id), alt: 'Eigenes Bild' }));
    button.onclick = () => useSymbol(symbol);
    return button;
  }));
  if (!ready.length) $('own-grid').append(el('p', { textContent: 'Noch keine eigenen Bilder. Füge oben einen Link ein und klicke auf Laden.' }));
}

// Bilder automatisch anpassen ----------------------------------------------------------------

const SYMBOL_SIZE = 128;   // Auflösung eines fertigen Symbols
const WORK_SIZE = 512;     // größte Auflösung, mit der weitergearbeitet wird

function canvasOf(width, height) {
  const canvas = el('canvas', { width: Math.max(1, Math.round(width)), height: Math.max(1, Math.round(height)) });
  const ctx = canvas.getContext('2d', { willReadFrequently: true });
  ctx.imageSmoothingQuality = 'high';
  return [canvas, ctx];
}

// Sucht den eigentlichen Inhalt: ohne durchsichtigen oder einfarbigen Rand.
// Ergebnis in Anteilen von 0 bis 1, dazu ob das Bild durchsichtige Stellen hat.
function findContent(image, width, height) {
  const scale = Math.min(1, 256 / Math.max(width, height));
  const [canvas, ctx] = canvasOf(width * scale, height * scale);
  const w = canvas.width, h = canvas.height;
  ctx.drawImage(image, 0, 0, w, h);
  const { data } = ctx.getImageData(0, 0, w, h);

  const differs = (a, b) => {
    if (data[a + 3] < 16 && data[b + 3] < 16) return false;
    return [0, 1, 2, 3].some(channel => Math.abs(data[a + channel] - data[b + channel]) > 24);
  };
  const corners = [0, w - 1, (h - 1) * w, h * w - 1].map(index => index * 4);
  const plainBorder = corners.every(corner => !differs(corners[0], corner));

  let left = w, top = h, right = -1, bottom = -1, clear = 0;
  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) {
      const at = (y * w + x) * 4;
      if (data[at + 3] < 128) clear++;
      if (plainBorder ? differs(corners[0], at) : data[at + 3] >= 16) {
        left = Math.min(left, x); right = Math.max(right, x);
        top = Math.min(top, y); bottom = Math.max(bottom, y);
      }
    }
  }
  const transparent = clear > w * h * 0.02;
  if (right < 0) return { x: 0, y: 0, width: 1, height: 1, transparent };
  return { x: left / w, y: top / h, width: (right - left + 1) / w, height: (bottom - top + 1) / h, transparent };
}

// Schneidet leere Ränder ab und verkleinert große Bilder schrittweise, damit sie scharf bleiben.
function prepareImage(image) {
  const { naturalWidth: width, naturalHeight: height } = image;
  if (!width || !height) throw new Error('Bild ohne Größe');
  const content = findContent(image, width, height);

  let source = image;
  let sx = content.x * width, sy = content.y * height;
  let sw = content.width * width, sh = content.height * height;
  for (;;) {
    const longest = Math.max(sw, sh);
    const scale = longest > WORK_SIZE ? Math.max(0.5, WORK_SIZE / longest) : 1;
    const [canvas, ctx] = canvasOf(sw * scale, sh * scale);
    ctx.drawImage(source, sx, sy, sw, sh, 0, 0, canvas.width, canvas.height);
    if (Math.max(canvas.width, canvas.height) <= WORK_SIZE) return { canvas, transparent: content.transparent };
    [source, sx, sy, sw, sh] = [canvas, 0, 0, canvas.width, canvas.height];
  }
}

async function loadImage(source) {
  const image = new Image();
  image.src = source;
  await image.decode();
  return prepareImage(image);
}

function drawFitted(ctx, picture, cx, cy, box, fill = false) {
  const { width, height } = picture;
  const scale = box / (fill ? Math.min(width, height) : Math.max(width, height));
  ctx.drawImage(picture, cx - width * scale / 2, cy - height * scale / 2, width * scale, height * scale);
}

// Für Dateien aus der config.lua: beliebige Größe hinein, fertiges Symbol heraus.
async function normalizeSymbol(symbol) {
  let data = false;
  try {
    const { canvas: picture } = await loadImage(symbol);
    const [canvas, ctx] = canvasOf(SYMBOL_SIZE, SYMBOL_SIZE);
    drawFitted(ctx, picture, SYMBOL_SIZE / 2, SYMBOL_SIZE / 2, SYMBOL_SIZE);
    data = canvas.toDataURL('image/png');
  } catch { /* data bleibt false, der Client meldet die Datei */ }
  post('normalized', { symbol, data });
}

// Zuschneiden: Bild, Rahmen und Farbe werden zu einem Symbol mit 128 x 128 Pixeln.
const own = { image: null, frame: 'pin', color: '#e03232', zoom: 1, dark: true };

function drawOwn() {
  const canvas = $('own-canvas'), ctx = canvas.getContext('2d');
  const { image, frame, zoom } = own;
  ctx.clearRect(0, 0, 128, 128);
  ctx.imageSmoothingQuality = 'high';
  ctx.save();

  const cx = 64, cy = frame === 'pin' ? 48 : 64, radius = frame === 'pin' ? 44 : 60;
  if (frame !== 'none') {
    ctx.beginPath();
    if (frame === 'pin') {
      const spread = Math.PI * 0.2;   // Öffnung des Kreises zur Spitze hin
      ctx.moveTo(64, 126);
      ctx.arc(cx, cy, radius, Math.PI / 2 + spread, Math.PI / 2 - spread);
      ctx.closePath();
    } else {
      ctx.arc(cx, cy, radius, 0, Math.PI * 2);
    }
    ctx.fillStyle = own.color;
    ctx.fill();
    ctx.beginPath();
    ctx.arc(cx, cy, radius - 7, 0, Math.PI * 2);
    ctx.fillStyle = own.dark ? '#14181c' : '#ffffff';
    ctx.fill();
    ctx.clip();
  }

  // Fotos füllen den Rahmen ganz aus, freigestellte Logos passen vollständig hinein.
  const fill = frame !== 'none' && !own.transparent;
  const box = frame === 'none' ? 128 : (radius - 7) * (fill ? 2 : 1.5);
  drawFitted(ctx, image, cx, cy, box * zoom, fill);
  ctx.restore();

  for (const button of document.querySelectorAll('[data-frame]')) button.classList.toggle('active', button.dataset.frame === frame);
  $('own-colors').hidden = $('own-dark').parentElement.hidden = frame === 'none';
  swatches('own-colors', own.colorId, id => { own.colorId = id; own.color = color(id); drawOwn(); });
}
for (const button of document.querySelectorAll('[data-frame]')) button.onclick = () => { own.frame = button.dataset.frame; drawOwn(); };
$('own-zoom').oninput = () => { own.zoom = +$('own-zoom').value; drawOwn(); };
$('own-dark').onchange = () => { own.dark = $('own-dark').checked; drawOwn(); };

$('own-form').onsubmit = async event => {
  event.preventDefault();
  const link = $('own-link').value.trim();
  if (!link) return toast('Bitte zuerst einen Link einfügen.', true);
  const target = draft;
  $('own-load').disabled = true;
  try {
    let source = link;
    if (!/^images\/[\w.-]+$/.test(link)) {
      const answer = await post('action', { name: 'fetchImage', data: { url: link } }, NO_ANSWER);
      if (!answer.ok) return toast(ERRORS[answer.result] || ERRORS.download, true);
      source = answer.result;
    }
    let picture;
    try { picture = await loadImage(source); } catch { return toast(ERRORS.noImage, true); }
    if (!draft || draft !== target) return;
    Object.assign(own, { image: picture.canvas, transparent: picture.transparent, zoom: 1, colorId: draft.color, color: color(draft.color) });
    $('own-zoom').value = 1;
    $('own-dark').checked = own.dark;
    $('own-edit').hidden = false;
    drawOwn();
  } finally {
    $('own-load').disabled = false;
  }
};

$('own-save').onclick = async () => {
  const data = $('own-canvas').toDataURL('image/png');
  const target = draft;
  $('own-save').disabled = true;
  const answer = await act('addIcon', { image: data }, 'Symbol gespeichert.');
  $('own-save').disabled = false;
  if (!answer.ok) return;
  ownIcons.set(answer.result, data);
  if (!iconIds.includes(answer.result)) iconIds.push(answer.result);
  if (draft === target) useSymbol(`icon:${answer.result}`);
};

for (const button of document.querySelectorAll('[data-close]')) button.onclick = () => button.closest('dialog').close();

function openTransfer(title, help, text, action, run) {
  $('transfer-title').textContent = title;
  $('transfer-help').textContent = help;
  $('transfer-text').value = text;
  $('transfer-text').readOnly = !!text;
  $('transfer-ok').textContent = action;
  $('transfer-ok').onclick = run;
  $('transfer').showModal();
  $('transfer-text').select();
}
function usedIcons(list) {
  const ids = list.map(blip => blip.symbol?.match(/^icon:(\w+)$/)?.[1]).filter(id => ownIcons.has(id));
  return Object.fromEntries(ids.map(id => [id, ownIcons.get(id)]));
}
$('export').onclick = () => {
  const list = blips.map(({ id, source, rev, ...blip }) => blip);
  openTransfer('Blips exportieren', 'Alle Blips als Text zum Sichern oder Weitergeben.', JSON.stringify({ blips: list, icons: usedIcons(list) }, null, 2), 'Kopieren', () => {
    $('transfer-text').select();
    document.execCommand('copy');   // navigator.clipboard ist in FiveM gesperrt
    toast('In die Zwischenablage kopiert.');
  });
};
$('import').onclick = () => {
  openTransfer('Blips importieren', 'Exportierten Text einfügen. Die Blips kommen zu den vorhandenen dazu.', '', 'Importieren', async () => {
    let data;
    try { data = JSON.parse($('transfer-text').value); } catch { return toast('Der Text ist kein gültiger Export.', true); }
    if ((await act('import', { blips: data?.blips, icons: data?.icons }, 'Blips importiert.')).ok) $('transfer').close();
  });
};

// Verbindung zum Spiel ---------------------------------------------------------------------------

function closeApp() {
  for (const dialog of document.querySelectorAll('dialog[open]')) dialog.close();
  closeForm();
  $('app').hidden = true;
  post('close');
}
$('close').onclick = () => { if (mayDiscard()) closeApp(); };
window.addEventListener('keydown', event => {
  if (event.key !== 'Escape' || $('app').hidden || document.querySelector('dialog[open]')) return;
  if (placing && draft?.id) setPlacing(false);
  else if (mayDiscard()) closeApp();
});

window.addEventListener('message', ({ data }) => {
  if (data.action === 'open') {
    ({ blips, jobs, player, foreign, trash } = data);
    picked = null;
    iconIds = data.icons;
    draft = null;
    $('app').hidden = false;
    $('form').hidden = true;
    $('search').value = '';
    setPlacing(false);
    if (!$('tiles').getAttribute('src')) setMapStyle('original');
    redraw();
    centerOn(player, 1.5);
    loadOwnIcons();
  } else if (data.action === 'list') {
    ({ blips, foreign, trash } = data);
    iconIds = data.icons;
    if (!$('app').hidden) redraw();
    loadOwnIcons();
  } else if (data.action === 'normalize') {
    normalizeSymbol(data.symbol);
  } else if (data.action === 'aimed') {
    $('app').hidden = false;
    if (data.coords && draft) {
      setCoords(data.coords);
      centerOn(draft.coords);
    }
  }
});
