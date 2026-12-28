'use strict';

const $ = (id) => document.getElementById(id);
const resource = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'Personalmenu';

const ICONS = {
	actions: '<circle cx="10.5" cy="10.5" r="6"/><path d="m15 15 5.5 5.5"/>',
	wallet: '<path d="M3.5 7h17v12.5h-17zM3.5 7l12-3v3M16.5 13.2h.01"/>',
	info: '<path d="M3 5.5h18v13H3z"/><circle cx="8.5" cy="10.5" r="2"/><path d="M5.5 16c.6-2.2 5.4-2.2 6 0M14.5 10h4M14.5 14h4"/>',
	accessories: '<circle cx="6.5" cy="14" r="3.5"/><circle cx="17.5" cy="14" r="3.5"/><path d="M10 13.5c1.2-1 2.8-1 4 0M3 13l2-6M21 13l-2-6"/>',
	vehicle: '<path d="M3.5 16.5v-4l2-5q.4-1 1.5-1h10q1.1 0 1.5 1l2 5v4zM4 12h16M5.5 16.5v2.5M18.5 16.5v2.5"/>',
	boss: '<path d="M3.5 8.5h17v11h-17zM9 8.5v-3h6v3M3.5 13.5h17"/>',
	settings: '<path d="M4 7h9M17 7h3M4 17h3M11 17h9"/><circle cx="15" cy="7" r="2"/><circle cx="9" cy="17" r="2"/>',
	admin: '<path d="M12 3.5 19.5 6v6c0 4.5-3.2 7.2-7.5 8.5-4.3-1.3-7.5-4-7.5-8.5V6z"/>'
};

let menu = null;
let path = [];      // geöffnete Untermenüs als Zeilen-IDs, leer = Hauptmenü
let selected = [];  // gewählte Zeile je Ebene, letzte Stelle = sichtbares Menü
let picked = {};    // bei Zeilen mit ‹ › die gerade angezeigte Option, nach Zeilen-ID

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

/* ---------- Zustand ---------- */

function currentLevel() {
	let level = menu;
	for (const id of path) level = level.rows.find((row) => row.id === id).menu;
	return level;
}

function selectedIndex(level) {
	const index = level.rows.findIndex((row) => row.id === selected[path.length]);
	return index === -1 ? 0 : index;
}

function pickedIndex(row) {
	const index = row.options.findIndex((option) => option.value === picked[row.id]);
	return index === -1 ? row.index || 0 : index;
}

// Nach einem Update kann ein geöffnetes Untermenü fehlen, z.B. "Fahrzeug" nach dem Aussteigen
function repairPath() {
	let level = menu;
	for (let i = 0; i < path.length; i++) {
		const row = level.rows.find((item) => item.id === path[i] && item.menu);
		if (!row) {
			path = path.slice(0, i);
			selected = selected.slice(0, i + 1);
			return;
		}
		level = row.menu;
	}
}

/* ---------- Zeichnen ---------- */

function renderRow(row, isSelected) {
	const node = el('div', isSelected ? 'row selected' : 'row');
	const label = el('div', 'label');
	// ICONS ist fester Inhalt aus dieser Datei, alle Texte werden als Text gesetzt
	if (ICONS[row.icon]) label.innerHTML = `<svg viewBox="0 0 24 24">${ICONS[row.icon]}</svg>`;
	label.append(el('span', '', row.label));
	if (row.amount) label.append(el('b', '', row.amount));

	let right = row.value || '';
	let on = row.on === true;
	if (row.type === 'list') {
		const option = row.options[pickedIndex(row)];
		right = `‹ ${option.label}${option.state ? `, ${option.state}` : ''} ›`;
		on = option.on === true;
	} else if (row.type === 'menu') {
		right = `${right} ›`;
	}

	node.append(label, el('span', on ? 'right on' : 'right', right));
	return node;
}

function render() {
	const level = currentLevel();
	const index = selectedIndex(level);
	const row = level.rows[index];
	selected[path.length] = row && row.id;

	$('server').textContent = menu.server;
	$('title').textContent = level.title;
	$('count').textContent = `${level.rows.length ? index + 1 : 0} / ${level.rows.length}`;
	$('desc').textContent = (row && row.desc) || '';

	const rows = $('rows');
	const scroll = rows.scrollTop;
	rows.replaceChildren(...level.rows.map((item, i) => renderRow(item, i === index)));
	rows.scrollTop = scroll;
	if (rows.children[index]) rows.children[index].scrollIntoView({block: 'nearest'});
}

/* ---------- Tastatur ---------- */

function move(step) {
	const level = currentLevel();
	if (!level.rows.length) return;
	const index = (selectedIndex(level) + step + level.rows.length) % level.rows.length;
	selected[path.length] = level.rows[index].id;
	render();
}

function change(step) {
	const level = currentLevel();
	const row = level.rows[selectedIndex(level)];
	if (!row || row.type !== 'list') return;
	const index = (pickedIndex(row) + step + row.options.length) % row.options.length;
	picked[row.id] = row.options[index].value;
	render();
}

function select() {
	const level = currentLevel();
	const row = level.rows[selectedIndex(level)];
	if (!row) return;

	if (row.type === 'menu') {
		path.push(row.id);
		selected[path.length] = undefined;
		render();
	} else if (row.type === 'list') {
		post('action', {id: row.id, value: row.options[pickedIndex(row)].value});
	} else if (row.type === 'action') {
		post('action', {id: row.id});
	}
}

function back() {
	if (!path.length) {
		post('close');
		return;
	}

	// Nicht bestätigte Auswahl verwerfen, damit beim nächsten Öffnen der echte Stand da steht
	currentLevel().rows.forEach((row) => delete picked[row.id]);
	selected.length = path.length;
	path.pop();
	render();
}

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

	if (!$('prompt').hidden) {
		if (event.key === 'Escape') {
			event.preventDefault();
			answerPrompt(null);
		} else if (event.key === 'Enter' && event.repeat) {
			// Das noch gehaltene Enter, das die Eingabe geöffnet hat, darf sie nicht gleich abschicken
			event.preventDefault();
		}
		return;
	}

	if (KEYS[event.key]) {
		event.preventDefault();
		KEYS[event.key](event);
	} else if (event.key === 'Tab' || event.key === 'F5') {
		event.preventDefault();
	}
});

/* ---------- Eingabe ---------- */

function showPrompt(data) {
	const input = $('prompt-input');
	$('prompt-title').textContent = data.title;
	$('prompt-hint').textContent = data.hint;
	input.value = '';
	input.placeholder = data.placeholder || '';
	input.maxLength = data.maxLength;
	input.dataset.numeric = data.numeric ? '1' : '';
	$('desc').hidden = true;
	$('prompt').hidden = false;
	input.focus();
}

function hidePrompt() {
	$('prompt').hidden = true;
	$('desc').hidden = false;
	$('prompt-input').blur();
}

function answerPrompt(value) {
	if ($('prompt').hidden) return;
	hidePrompt();
	post('prompt', {value: value || false});
}

$('prompt-input').addEventListener('input', (event) => {
	if (event.target.dataset.numeric) event.target.value = event.target.value.replace(/\D/g, '');
});
$('prompt').addEventListener('submit', (event) => {
	event.preventDefault();
	answerPrompt($('prompt-input').value.trim());
});

/* ---------- Nachrichten aus Lua ---------- */

window.addEventListener('message', ({data}) => {
	if (data.action === 'open') {
		menu = data.menu;
		path = [];
		selected = [];
		picked = {};
		hidePrompt();
		$('menu').hidden = false;
		render();
	} else if (data.action === 'update' && menu) {
		menu = data.menu;
		repairPath();
		render();
	} else if (data.action === 'prompt' && menu) {
		showPrompt(data);
	} else if (data.action === 'close') {
		menu = null;
		hidePrompt();
		$('menu').hidden = true;
	}
});
