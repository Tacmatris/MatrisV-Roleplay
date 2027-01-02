'use strict';

const $ = (id) => document.getElementById(id);
const resource = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'ms_aduty';

const ICONS = {
	vehicle: '<path d="M4.6 16.5H2.5v-3.8l3.5-1 3.2-4.2h5.9l4 4.2 2.4.9v3.9h-2.1M9.4 16.5h5.2M6 11.7h13.1M12 7.5v4.2"/><circle cx="7" cy="16.5" r="2.3"/><circle cx="17" cy="16.5" r="2.3"/>',
	outfit: '<path d="M8.5 4 3 7l2 4.5 2-1V20h10v-9.5l2 1L21 7l-5.5-3c-.8 2.4-6.2 2.4-7 0z"/>',
	blips: '<path d="M12 21c4.2-4.6 6.3-8.1 6.3-11a6.3 6.3 0 0 0-12.6 0c0 2.9 2.1 6.4 6.3 11z"/><circle cx="12" cy="10" r="2.3"/>',
	names: '<path d="M3.5 5h17v10h-6L12 18l-2.5-3h-6zM7 8.7h10M7 11.5h6"/>',
	lock: '<path d="M5.5 11h13v9h-13zM8.5 11V7.5a3.5 3.5 0 0 1 7 0V11"/>'
};

let menu = null;
let tile = 0;       // gewählte Kachel, eine hinter der letzten = "Dienst beenden"
let open = false;   // true = Liste der Kachel ist offen
let row = 0;        // gewählte Zeile in der Liste
let picked = {};    // bei Zeilen mit ‹ › die angezeigte Auswahl, nach Kachel und Zeile

function post(name, data) {
	return fetch(`https://${resource}/${name}`, {
		method: 'POST',
		headers: {'Content-Type': 'application/json; charset=UTF-8'},
		body: JSON.stringify(data || {})
	}).catch(() => {});
}

function el(tag, className, text) {
	const node = document.createElement(tag);
	if (className) node.className = className;
	if (text !== undefined && text !== null) node.textContent = text;
	return node;
}

// ICONS ist fester Inhalt aus dieser Datei, alle Texte werden als Text gesetzt
function icon(name) {
	const holder = el('div');
	holder.innerHTML = `<svg viewBox="0 0 24 24">${ICONS[name]}</svg>`;
	return holder.firstChild;
}

const key = () => `${tile}:${row}`;
const pickedOf = (item, index) => picked[`${tile}:${index}`] ?? item.default - 1;

/* ---------- Zeichnen ---------- */

function renderTile(item, index) {
	const node = el('div', index === tile ? 'tile selected' : 'tile');
	node.append(icon(item.icon), el('b', '', item.title), el('span', item.on ? 'on' : '', item.info));
	return node;
}

function renderRow(item, index) {
	const node = el('div', 'row');
	node.classList.toggle('selected', index === (open ? row : tile));
	node.classList.toggle('locked', item.locked === true);

	const text = item.options ? `‹ ${item.options[pickedOf(item, index)]} ›` : item.value || '';
	const right = el('div', item.on ? 'right on' : 'right', text);
	if (item.locked) right.append(icon('lock'));

	node.append(el('span', 'label', item.label), right);
	return node;
}

function render() {
	const level = open ? menu.tiles[tile] : menu;
	const list = open ? level.rows : [...menu.tiles, menu.footer];
	const index = open ? row : tile;
	const items = $('items');

	$('server').textContent = menu.server;
	$('title').textContent = level.title;
	$('count').textContent = `${list.length ? index + 1 : 0} / ${list.length}`;
	$('desc').textContent = (list[index] && list[index].desc) || '';

	const scroll = items.scrollTop;
	items.className = open ? 'rows' : 'tiles';
	items.replaceChildren(...list.map((item, i) => item.icon ? renderTile(item, i) : renderRow(item, i)));
	items.scrollTop = scroll;
	if (items.children[index]) items.children[index].scrollIntoView({block: 'nearest'});
}

/* ---------- Tastatur ---------- */

const wrap = (value, length) => length ? (value + length) % length : 0;

function move(step) {
	if (open) row = wrap(row + step, menu.tiles[tile].rows.length);
	else moveTile(step);
	render();
}

// Hoch und runter springt eine Reihe weiter, also zwei Kacheln. Unter den Kacheln steht "Dienst beenden".
function moveTile(step) {
	const last = menu.tiles.length;
	if (step > 0) tile = tile === last ? 0 : Math.min(tile + 2, last);
	else if (tile < 2) tile = last;
	else tile -= 2;
}

function change(step) {
	if (!open) {
		tile = wrap(tile + step, menu.tiles.length + 1);
		return render();
	}
	const item = menu.tiles[tile].rows[row];
	if (!item || !item.options) return;
	picked[key()] = wrap(pickedOf(item, row) + step, item.options.length);
	render();
}

function select() {
	if (!open) {
		const item = menu.tiles[tile] || menu.footer;
		if (!item.rows) return post('action', {id: item.id});
		open = true;
		row = 0;
		return render();
	}
	const item = menu.tiles[tile].rows[row];
	if (!item || item.locked) return;
	post('action', {id: item.id, index: item.index, value: item.options ? pickedOf(item, row) + 1 : undefined});
}

function back() {
	if (!open) return post('close');
	open = false;
	render();
}

// Gehaltene Tasten dürfen blättern, aber nichts auslösen. Sonst wählt das Enter aus dem Chat gleich die erste Kachel.
const KEYS = {
	ArrowUp: () => move(-1),
	ArrowDown: () => move(1),
	ArrowLeft: () => change(-1),
	ArrowRight: () => change(1),
	Enter: (event) => event.repeat || select(),
	Backspace: (event) => event.repeat || back(),
	Escape: (event) => event.repeat || back()
};

document.addEventListener('keydown', (event) => {
	if (!menu) return;
	if (KEYS[event.key]) {
		event.preventDefault();
		KEYS[event.key](event);
	} else if (event.key === 'Tab') {
		event.preventDefault();
	}
});

/* ---------- Nachrichten aus Lua ---------- */

function copy(text) {
	const field = el('textarea');
	field.value = text;
	document.body.append(field);
	field.select();
	document.execCommand('copy');
	field.remove();
}

/* ---------- Timer ---------- */

let timer = 0;

function startTimer(seconds, text) {
	stopTimer();
	const end = performance.now() + seconds * 1000;
	const draw = () => {
		const left = Math.max(0, end - performance.now());
		$('timer-left').textContent = Math.ceil(left / 1000);
		$('timer-bar').style.transform = `scaleX(${left / (seconds * 1000)})`;
	};
	$('timer-text').textContent = text;
	$('timer').hidden = false;
	draw();
	timer = setInterval(draw, 50);
}

function stopTimer() {
	clearInterval(timer);
	$('timer').hidden = true;
}

window.addEventListener('message', ({data}) => {
	if (data.action === 'open') {
		menu = data.menu;
		tile = row = 0;
		open = false;
		picked = {};
		$('menu').hidden = false;
		render();
	} else if (data.action === 'update' && menu) {
		menu = data.menu;
		// "Eigene Kleidung" und "Fahrzeug entfernen" verschwinden nach dem Auslösen
		if (open) row = Math.max(0, Math.min(row, menu.tiles[tile].rows.length - 1));
		render();
	} else if (data.action === 'close') {
		menu = null;
		$('menu').hidden = true;
	} else if (data.action === 'timer') {
		startTimer(data.seconds, data.text);
	} else if (data.action === 'timerEnd') {
		stopTimer();
	} else if (data.action === 'copy') {
		copy(data.text);
	}
});
