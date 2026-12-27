'use strict';

const $ = (id) => document.getElementById(id);
const resource = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'Personalmenu';

const ICONS = {
	actions: '<circle cx="10.5" cy="10.5" r="6"/><path d="m15 15 5.5 5.5"/>',
	wallet: '<path d="M4 7.5h15a1.5 1.5 0 0 1 1.5 1.5v9a1.5 1.5 0 0 1-1.5 1.5H5A1.5 1.5 0 0 1 3.5 18V6.5A2 2 0 0 1 5.5 4.5H17v3"/><path d="M16.5 13.5h.01"/>',
	accessories: '<circle cx="6.5" cy="14" r="3.5"/><circle cx="17.5" cy="14" r="3.5"/><path d="M10 13.5c1.2-1 2.8-1 4 0M3 13l2-6M21 13l-2-6"/>',
	vehicle: '<path d="M3.5 16.5v-4l2-5A1.5 1.5 0 0 1 7 6.5h10a1.5 1.5 0 0 1 1.5 1l2 5v4zM4 12h16M5.5 16.5v2.5M18.5 16.5v2.5"/>',
	boss: '<path d="M3.5 8.5h17v11h-17zM9 8.5v-3h6v3M3.5 13.5h17"/>',
	settings: '<path d="M4 7h9M17 7h3M4 17h3M11 17h9"/><circle cx="15" cy="7" r="2"/><circle cx="9" cy="17" r="2"/>',
	admin: '<path d="M12 3.5 19.5 6v6c0 4.5-3.2 7.2-7.5 8.5-4.3-1.3-7.5-4-7.5-8.5V6z"/><path d="m9 12 2.2 2.2L15.2 10"/>'
};

let menu = null;
let zone = 'rail';      // 'rail' = Bereiche links, 'content' = Zeilen rechts
let current = 0;        // gewählter Bereich
let focus = null;       // gewählte Zelle rechts: {row: Zeilen-ID, value}
let cells = [];         // auswählbare Zellen rechts als Zeilen: [[{row, value, el}]]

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

function activate(row, value) {
	post('action', {id: row, value});
}

/* ---------- Zeichnen ---------- */

function renderHead() {
	const {player, text} = menu;
	$('server').textContent = menu.server;
	$('player').textContent = `${player.name}, ${player.job} (${text.id} ${player.id})`;

	const money = $('money');
	money.replaceChildren();
	[[text.cash, menu.cash], [text.bank, menu.bank]].forEach(([name, value]) => {
		if (!value) return;
		const box = el('div');
		box.append(el('dt', '', name), el('dd', '', value));
		money.append(box);
	});

	const keys = $('keys');
	keys.replaceChildren();
	[['↑ ↓ ← →', text.navigate], ['Enter', text.select], ['Esc', text.back]].forEach(([key, label]) => {
		const hint = el('span');
		hint.append(el('kbd', '', key), label);
		keys.append(hint);
	});
}

function renderRail() {
	const rail = $('rail');
	rail.replaceChildren();

	menu.sections.forEach((section, index) => {
		const button = el('button');
		button.tabIndex = -1;
		// ICONS ist fester Inhalt aus dieser Datei, der Name wird als Text gesetzt
		button.innerHTML = `<svg viewBox="0 0 24 24">${ICONS[section.id] || ''}</svg>`;
		button.append(el('span', '', section.label));
		if (index === current) button.classList.add(zone === 'rail' ? 'focus' : 'current');
		button.addEventListener('click', () => {
			current = index;
			focus = null;
			zone = 'rail';
			render(true);
		});
		rail.append(button);
	});
}

function cell(node, row, value) {
	node.tabIndex = -1;
	node.addEventListener('click', () => {
		zone = 'content';
		focus = {row, value};
		paintFocus();
		activate(row, value);
	});
	return {row, value, el: node};
}

function renderRow(row) {
	if (row.type === 'heading') return el('div', 'row heading', row.label);

	if (row.type === 'info') {
		const node = el('div', 'row info');
		node.append(el('span', '', row.label), el('span', 'value', row.value));
		return node;
	}

	if (row.type === 'chips') {
		const node = el('div', 'row chips');
		const name = el('div', 'name', row.label);
		if (row.value) name.append(el('span', 'value', row.value));

		const options = el('div', row.id === 'door' || row.id === 'window' ? 'options by-seat' : 'options');
		cells.push(row.options.map((option) => {
			const chip = el('button', option.on ? 'chip on' : 'chip');
			if (typeof option.on === 'boolean') chip.append(el('i'));
			chip.append(option.label);
			options.append(chip);
			return cell(chip, row.id, option.value);
		}));

		node.append(name, options);
		return node;
	}

	const node = el('button', row.on ? 'row line on' : 'row line');
	node.append(el('span', '', row.label));
	if (row.type === 'toggle') node.append(el('span', 'switch'));
	cells.push([cell(node, row.id)]);
	return node;
}

const CAR_PARTS = {
	hood: {row: 'flap', value: 4, svg: '<path class="part" d="M34 36q26-9 52 0l3 34q-29-9-58 0z"/>'},
	trunk: {row: 'flap', value: 5, svg: '<path class="part" d="M32 192q28 7 56 0l-3 23q-25 6-50 0z"/>'},
	door0: {row: 'door', value: 0, svg: '<rect class="part door-left" style="transform-origin:23px 84px" x="19" y="84" width="8" height="43" rx="2"/>'},
	door1: {row: 'door', value: 1, svg: '<rect class="part door-right" style="transform-origin:97px 84px" x="93" y="84" width="8" height="43" rx="2"/>'},
	door2: {row: 'door', value: 2, svg: '<rect class="part door-left" style="transform-origin:23px 131px" x="19" y="131" width="8" height="41" rx="2"/>'},
	door3: {row: 'door', value: 3, svg: '<rect class="part door-right" style="transform-origin:97px 131px" x="93" y="131" width="8" height="41" rx="2"/>'},
	window0: {row: 'window', value: 0, svg: '<rect class="pane" x="30" y="92" width="5" height="33" rx="2"/>'},
	window1: {row: 'window', value: 1, svg: '<rect class="pane" x="85" y="92" width="5" height="33" rx="2"/>'},
	window2: {row: 'window', value: 2, svg: '<rect class="pane" x="30" y="133" width="5" height="33" rx="2"/>'},
	window3: {row: 'window', value: 3, svg: '<rect class="pane" x="85" y="133" width="5" height="33" rx="2"/>'}
};

function renderCar(car) {
	const lamp = car.engine ? 'lamp lit' : 'lamp';
	const parts = car.parts || {};
	const box = el('div', 'car');

	box.innerHTML = `<svg viewBox="0 0 120 236">
		<path class="shell" d="M36 24q24-9 48 0 13 5 14 22l1 34v96l-2 32q-1 13-13 16-24 5-48 0-12-3-13-16l-2-32V80l1-34q1-17 14-22z"/>
		<path class="${lamp}" d="M27 40q2-9 11-12l2 5q-7 3-9 10zM93 40q-2-9-11-12l-2 5q7 3 9 10z"/>
		<path class="glass" d="M31 78q29-10 58 0l-6 18q-23-6-46 0zM37 170q23 5 46 0l5 15q-28 6-56 0z"/>
		${Object.keys(CAR_PARTS).filter((name) => name in parts).map((name) =>
			`<g data-row="${CAR_PARTS[name].row}" data-value="${CAR_PARTS[name].value}" data-part="${name}">${CAR_PARTS[name].svg}</g>`).join('')}
	</svg>`;

	box.querySelectorAll('[data-row]').forEach((group) => {
		group.firstElementChild.classList.toggle('open', parts[group.dataset.part] === true);
		group.addEventListener('click', () => {
			zone = 'content';
			focus = {row: group.dataset.row, value: Number(group.dataset.value)};
			paintFocus();
			activate(focus.row, focus.value);
		});
	});

	return box;
}

// Bei Updates den alten Wagen behalten, damit Türen sichtbar auf- und zuschwenken
function updateCar(box, car) {
	const same = Object.keys(CAR_PARTS).every((name) => (name in (car.parts || {})) === Boolean(box.querySelector(`[data-part="${name}"]`)));
	if (!same) return renderCar(car);

	box.querySelector('.lamp').classList.toggle('lit', car.engine === true);
	box.querySelectorAll('[data-part]').forEach((group) => {
		group.firstElementChild.classList.toggle('open', car.parts[group.dataset.part] === true);
	});
	return box;
}

function renderContent(resetScroll) {
	const content = $('content');
	const section = menu.sections[current];
	const scroll = resetScroll ? 0 : content.scrollTop;
	const oldCar = content.querySelector('.car');

	cells = [];
	const rows = el('div', 'rows');
	section.rows.forEach((row) => rows.append(renderRow(row)));

	content.classList.toggle('with-car', Boolean(section.car));
	if (!section.car) {
		content.replaceChildren(rows);
	} else if (oldCar) {
		const car = updateCar(oldCar, section.car);
		if (car !== oldCar) oldCar.replaceWith(car);
		content.querySelector('.rows').replaceWith(rows);
	} else {
		content.replaceChildren(renderCar(section.car), rows);
	}
	content.scrollTop = scroll;
}

function findFocus() {
	if (focus) {
		for (let r = 0; r < cells.length; r++) {
			const c = cells[r].findIndex((item) => item.row === focus.row && item.value === focus.value);
			if (c !== -1) return [r, c];
		}
	}
	return cells.length ? [0, 0] : null;
}

function paintFocus() {
	document.querySelectorAll('#content .focus').forEach((node) => node.classList.remove('focus'));
	document.querySelectorAll('#rail button').forEach((node, index) => {
		node.classList.toggle('focus', index === current && zone === 'rail');
		node.classList.toggle('current', index === current && zone === 'content');
	});

	const active = zone === 'content' && findFocus();
	if (!active) return;

	const item = cells[active[0]][active[1]];
	focus = {row: item.row, value: item.value};
	item.el.classList.add('focus');
	item.el.scrollIntoView({block: 'nearest'});
}

function render(resetScroll) {
	renderHead();
	renderRail();
	renderContent(resetScroll);
	paintFocus();
}

/* ---------- Tastatur ---------- */

function move(dx, dy) {
	if (zone === 'rail') {
		if (dy) {
			current = (current + dy + menu.sections.length) % menu.sections.length;
			focus = null;
			render(true);
		} else if (dx > 0) {
			enterContent();
		}
		return;
	}

	const position = findFocus();
	if (!position) return;
	let [r, c] = position;

	if (dy) {
		r = (r + dy + cells.length) % cells.length;
		c = Math.min(c, cells[r].length - 1);
	} else if (dx < 0 && c === 0) {
		zone = 'rail';
		paintFocus();
		return;
	} else {
		c = Math.min(c + dx, cells[r].length - 1);
	}

	focus = {row: cells[r][c].row, value: cells[r][c].value};
	paintFocus();
}

function enterContent() {
	if (!cells.length) return;
	zone = 'content';
	paintFocus();
}

function back() {
	if (zone === 'content') {
		zone = 'rail';
		paintFocus();
	} else {
		post('close');
	}
}

const KEYS = {
	ArrowUp: () => move(0, -1),
	ArrowDown: () => move(0, 1),
	ArrowLeft: () => move(-1, 0),
	ArrowRight: () => move(1, 0),
	Backspace: back,
	Escape: back,
	Enter(event) {
		if (event.repeat) return;
		if (zone === 'rail') return enterContent();
		const position = findFocus();
		if (position) activate(cells[position[0]][position[1]].row, cells[position[0]][position[1]].value);
	}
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

// Angeklickte Knöpfe sollen keinen Tastaturfokus behalten, sonst löst die Leertaste (Handbremse) sie erneut aus
document.addEventListener('mousedown', (event) => {
	if (event.target.id !== 'prompt-input') event.preventDefault();
});

/* ---------- Eingabe ---------- */

function showPrompt(data) {
	const input = $('prompt-input');
	$('prompt-title').textContent = data.title;
	$('prompt-cancel').textContent = menu.text.cancel;
	$('prompt-confirm').textContent = menu.text.confirm;
	input.value = '';
	input.placeholder = data.placeholder || '';
	input.maxLength = data.maxLength;
	input.dataset.numeric = data.numeric ? '1' : '';
	$('prompt').hidden = false;
	input.focus();
}

function answerPrompt(value) {
	if ($('prompt').hidden) return;
	$('prompt').hidden = true;
	document.activeElement.blur();
	post('prompt', {value: value || false});
}

$('prompt-input').addEventListener('input', (event) => {
	if (event.target.dataset.numeric) event.target.value = event.target.value.replace(/\D/g, '');
});
$('prompt-form').addEventListener('submit', (event) => {
	event.preventDefault();
	answerPrompt($('prompt-input').value.trim());
});
$('prompt-cancel').addEventListener('click', () => answerPrompt(null));

/* ---------- Nachrichten aus Lua ---------- */

window.addEventListener('message', ({data}) => {
	if (data.action === 'open') {
		menu = data.menu;
		zone = 'rail';
		current = 0;
		focus = null;
		$('prompt').hidden = true;
		$('menu').hidden = false;
		$('content').replaceChildren();
		render(true);
	} else if (data.action === 'update' && menu) {
		// Der Bereich kann verschwinden, z.B. "Fahrzeug" nach dem Aussteigen
		const id = menu.sections[current].id;
		menu = data.menu;
		const index = menu.sections.findIndex((section) => section.id === id);
		current = index === -1 ? 0 : index;
		if (index === -1) {
			zone = 'rail';
			focus = null;
		}
		render(index === -1);
	} else if (data.action === 'prompt' && menu) {
		showPrompt(data);
	} else if (data.action === 'close') {
		menu = null;
		$('prompt').hidden = true;
		$('menu').hidden = true;
	}
});
