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
  visibility: 'Die Sichtbarkeit ist ungültig.',
  missing: 'Diesen Blip gibt es nicht mehr.',
  permission: 'Dafür fehlt dir die Berechtigung.',
  write: 'Die Datei blips.json konnte nicht geschrieben werden. Die Änderung gilt nur bis zum Neustart.',
  timeout: 'Der Server hat nicht geantwortet.',
};

let blips = [];
let jobs = [];
let player = { x: 0, y: 0, z: 30 };
let draft = null;       // Blip im Formular; ohne id = neu
let placing = false;
const view = { x: 0, y: 0, zoom: 1 };

async function post(name, data = {}) {
  const response = await fetch(`https://${RESOURCE}/${name}`, { method: 'POST', body: JSON.stringify(data) });
  return response.json();
}

function el(tag, props = {}, ...children) {
  const node = Object.assign(document.createElement(tag), props);
  node.append(...children);
  return node;
}

let toastTimer;
function toast(message, error = false) {
  $('toast').textContent = message;
  $('toast').className = error ? 'error' : '';
  $('toast').hidden = false;
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => { $('toast').hidden = true; }, error ? 6000 : 2500);
}

async function act(name, data, success) {
  const answer = await post('action', { name, data });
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

function loadTiles() {
  if ($('tiles').childElementCount) return;
  for (let row = 0; row < 3; row++) {
    for (let col = 0; col < 2; col++) {
      const name = `minimap_sea_${row}_${col}`;
      const img = el('img', { src: `https://nui-img/${name}/${name}`, alt: '', draggable: false });
      img.style.left = `${col * 450}px`;
      img.style.top = `${row * 450}px`;
      img.onerror = () => { img.hidden = true; };   // dann bleibt das Raster sichtbar
      $('tiles').append(img);
    }
  }
}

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
    if (blip.showIcon) marker.append(iconImage(blip.sprite));
    if (blip === draft) marker.classList.add('selected');
    marker.onclick = () => { if (blip !== draft) edit(blip); };
    markers.push(marker);
  }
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
  const coords = await post('position', { kind: 'map', ...at });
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
  $('card-photo').style.backgroundImage = /^(https:\/\/|images\/)/.test(image) ? `url("${image.replace(/["\\\s]/g, '')}")` : '';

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

// Liste ---------------------------------------------------------------------------------

function drawList() {
  const query = $('search').value.trim().toLowerCase();
  const matches = blips.filter(blip => blip.label.toLowerCase().includes(query));
  $('count').textContent = blips.length;
  $('blips').replaceChildren(...matches.map(blip => {
    const icon = el('span', { className: 'icon' });
    icon.style.setProperty('--c', color(blip.showIcon ? blip.color : blip.zone?.color));
    icon.append(blip.showIcon ? iconImage(blip.sprite) : '');
    const button = el('button', { type: 'button', className: draft && draft.id === blip.id ? 'selected' : '' },
      icon,
      el('span', { className: 'name', textContent: blip.label, title: blip.label }),
      el('span', { className: 'tag', textContent: { override: 'geändert', custom: 'eigener' }[blip.source] || '' }));
    button.onclick = () => { edit(blip); centerOn(blip.coords, Math.max(view.zoom, 2)); };
    return el('li', {}, button);
  }));
  if (!matches.length) {
    $('blips').append(el('li', { className: 'empty', textContent: query ? 'Kein Blip gefunden.' : 'Noch keine Blips angelegt.' }));
  }
}

// Formular --------------------------------------------------------------------------------

function defaults() {
  return {
    label: '', description: '', image: '', coords: { ...player },
    sprite: 1, color: 0, scale: 0.7, display: 4, shortRange: true, showIcon: true,
    zone: null, visibility: 'all', jobs: [],
  };
}

function edit(blip) {
  draft = { ...defaults(), ...structuredClone(blip) };
  draft.zone = draft.zone || null;
  draft.jobs = draft.jobs || [];
  setPlacing(!draft.id);
  fillForm();
  redraw();
}

function closeForm() {
  draft = null;
  setPlacing(false);
  $('form').hidden = true;
  redraw();
}

function redraw() {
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
    button.onclick = () => { pick(button.colorId); syncForm(); };
  }
}

function fillForm() {
  $('form').hidden = false;
  $('f-label').value = draft.label;
  $('f-description').value = draft.description;
  $('f-image').value = draft.image;
  $('f-icon').checked = draft.showIcon;
  $('f-scale').value = draft.scale;
  // Werte, die nur in der config.lua vorkommen, nicht stillschweigend ändern.
  if (![...$('f-display').options].some(option => +option.value === draft.display)) {
    $('f-display').append(new Option(`Wert ${draft.display}`, draft.display));
  }
  $('f-display').value = draft.display;
  $('f-short').checked = draft.shortRange;
  $('f-zone').value = draft.zone?.shape || '';
  $('f-visibility').value = draft.visibility;
  for (const [input, key, fallback] of ZONE_INPUTS) $(input).value = draft.zone?.[key] ?? fallback;

  const known = new Set(jobs.map(job => job.name));
  const all = [...jobs, ...draft.jobs.filter(name => !known.has(name)).map(name => ({ name, label: name }))];
  $('jobs').replaceChildren(...all.map(job => {
    const input = el('input', { type: 'checkbox', checked: draft.jobs.includes(job.name) });
    input.onchange = () => {
      draft.jobs = input.checked ? [...draft.jobs, job.name] : draft.jobs.filter(name => name !== job.name);
    };
    return el('label', { className: 'check' }, input, job.label);
  }));

  $('delete').hidden = !draft.id;
  $('reset').hidden = draft.source !== 'override';
  disarmDelete();
  fillCoords();
  syncForm();
}

function fillCoords() {
  for (const axis of ['x', 'y', 'z']) $(`f-${axis}`).value = Math.round(draft.coords[axis] * 100) / 100;
}

function setCoords({ x, y, z }) {
  draft.coords = { x, y, z };
  fillCoords();
  drawMap();
}

const ZONE_INPUTS = [
  ['z-radius', 'radius', 150], ['z-width', 'width', 200], ['z-height', 'height', 200],
  ['z-rotation', 'rotation', 0], ['z-alpha', 'alpha', 100],
];

// Übernimmt alle Felder in den Entwurf und zeichnet die abhängigen Teile neu.
function syncForm() {
  draft.label = $('f-label').value;
  draft.description = $('f-description').value;
  draft.image = $('f-image').value;
  draft.showIcon = $('f-icon').checked;
  draft.scale = +$('f-scale').value;
  draft.display = +$('f-display').value;
  draft.shortRange = $('f-short').checked;
  draft.visibility = $('f-visibility').value;

  const shape = $('f-zone').value;
  if (shape) {
    draft.zone = { shape, color: draft.zone?.color ?? draft.color };
    for (const [input, key] of ZONE_INPUTS) draft.zone[key] = +$(input).value;
  } else {
    draft.zone = null;
  }

  $('f-left').textContent = `${600 - draft.description.length} Zeichen übrig`;
  $('scale-value').textContent = draft.scale.toFixed(2);
  $('icon-fields').hidden = !draft.showIcon;
  $('zone-fields').hidden = !shape;
  $('jobs').hidden = draft.visibility !== 'jobs';
  for (const node of document.querySelectorAll('[data-shape]')) node.hidden = node.dataset.shape !== shape;
  $('rotation-value').textContent = `${$('z-rotation').value}°`;
  $('alpha-value').textContent = `${Math.round($('z-alpha').value / 2.55)} %`;

  const icon = iconById.get(draft.sprite);
  $('icon-img').src = icon ? ICON_URL + icon[2] : '';
  $('icon-img').hidden = !icon;
  $('icon-name').textContent = icon ? `${icon[1]} (${icon[0]})` : `Symbol ${draft.sprite}`;
  swatches('colors', draft.color, id => { draft.color = id; });
  swatches('zone-colors', draft.zone?.color, id => { draft.zone.color = id; });

  drawMap();
  drawCard();
}

$('form').addEventListener('input', event => {
  if (/^f-[xyz]$/.test(event.target.id)) {
    const value = event.target.valueAsNumber;
    if (Number.isFinite(value)) draft.coords[event.target.id.slice(2)] = value;
  }
  syncForm();
});

$('form').addEventListener('submit', async event => {
  event.preventDefault();
  const target = draft;
  const { id, label, description, image, coords, sprite, color, scale, display, shortRange, showIcon, zone, visibility, jobs } = draft;
  $('save').disabled = true;
  const answer = await act('save',
    { id, label, description, image, coords, sprite, color, scale, display, shortRange, showIcon, zone: zone || undefined, visibility, jobs },
    'Blip gespeichert.');
  $('save').disabled = false;
  if (answer.ok && draft === target) closeForm();
});

let deleteTimer;
function disarmDelete() {
  clearTimeout(deleteTimer);
  $('delete').classList.remove('sure');
  $('delete').textContent = 'Löschen';
}
$('delete').onclick = async () => {
  if (!$('delete').classList.contains('sure')) {
    $('delete').classList.add('sure');
    $('delete').textContent = 'Wirklich löschen?';
    deleteTimer = setTimeout(disarmDelete, 3000);
    return;
  }
  disarmDelete();
  if ((await act('delete', { id: draft.id }, 'Blip gelöscht.')).ok) closeForm();
};
$('reset').onclick = async () => {
  if ((await act('reset', { id: draft.id }, 'Blip auf den Stand der config.lua gesetzt.')).ok) closeForm();
};
$('cancel').onclick = closeForm;
$('new').onclick = () => edit(defaults());
$('restore').onclick = () => act('restoreDeleted', {}, 'Gelöschte Config-Blips sind wieder da.');
$('search').oninput = drawList;

$('p-map').onclick = () => setPlacing(!placing);
$('p-player').onclick = async () => {
  setPlacing(false);
  setCoords(await post('position', { kind: 'player' }));
  centerOn(draft.coords);
};
$('p-waypoint').onclick = async () => {
  const coords = await post('position', { kind: 'waypoint' });
  if (!coords) return toast('Setze zuerst einen Wegpunkt auf der Karte.', true);
  setPlacing(false);
  setCoords(coords);
  centerOn(draft.coords);
};
$('p-aim').onclick = () => {
  setPlacing(false);
  $('app').hidden = true;
  post('aim');
};

// Dialoge ------------------------------------------------------------------------------------

function drawIcons() {
  const query = $('icon-search').value.trim().toLowerCase();
  const matches = ICONS.filter(([id, name]) => name.toLowerCase().includes(query) || String(id) === query);
  $('icon-grid').replaceChildren(...matches.map(icon => {
    const button = el('button', { type: 'button', title: icon[1], className: draft.sprite === icon[0] ? 'selected' : '' },
      iconImage(icon[0]), el('span', { textContent: `${icon[0]} ${icon[1]}` }));
    button.onclick = () => { draft.sprite = icon[0]; $('icons').close(); syncForm(); };
    return button;
  }));
  if (!matches.length) $('icon-grid').append('Kein Symbol gefunden.');
}
$('icon-open').onclick = () => {
  $('icon-search').value = '';
  drawIcons();
  $('icons').showModal();
  $('icon-grid').querySelector('.selected')?.scrollIntoView({ block: 'center' });
};
$('icon-search').oninput = drawIcons;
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
$('export').onclick = () => {
  const list = blips.map(({ id, source, rev, ...blip }) => blip);
  openTransfer('Blips exportieren', 'Alle Blips als Text zum Sichern oder Weitergeben.', JSON.stringify({ blips: list }, null, 2), 'Kopieren', () => {
    $('transfer-text').select();
    document.execCommand('copy');   // navigator.clipboard ist in FiveM gesperrt
    toast('In die Zwischenablage kopiert.');
  });
};
$('import').onclick = () => {
  openTransfer('Blips importieren', 'Exportierten Text einfügen. Die Blips kommen zu den vorhandenen dazu.', '', 'Importieren', async () => {
    let data;
    try { data = JSON.parse($('transfer-text').value); } catch { return toast('Der Text ist kein gültiger Export.', true); }
    if ((await act('import', { blips: data?.blips }, 'Blips importiert.')).ok) $('transfer').close();
  });
};

// Verbindung zum Spiel ---------------------------------------------------------------------------

function closeApp() {
  for (const dialog of document.querySelectorAll('dialog[open]')) dialog.close();
  closeForm();
  $('app').hidden = true;
  post('close');
}
$('close').onclick = closeApp;
window.addEventListener('keydown', event => {
  if (event.key !== 'Escape' || $('app').hidden || document.querySelector('dialog[open]')) return;
  if (placing && draft?.id) setPlacing(false);
  else closeApp();
});

window.addEventListener('message', ({ data }) => {
  if (data.action === 'open') {
    ({ blips, jobs, player } = data);
    draft = null;
    $('app').hidden = false;
    $('form').hidden = true;
    $('search').value = '';
    setPlacing(false);
    loadTiles();
    redraw();
    centerOn(player, 1.5);
  } else if (data.action === 'list') {
    blips = data.blips;
    if (!$('app').hidden) redraw();
  } else if (data.action === 'aimed') {
    $('app').hidden = false;
    if (data.coords && draft) {
      setCoords(data.coords);
      centerOn(draft.coords);
    }
  }
});
