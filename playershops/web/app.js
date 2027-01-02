'use strict';

const resource = window.GetParentResourceName ? GetParentResourceName() : 'playershops';
const $ = (id) => document.getElementById(id);

let data = null;
let images = '';
let view = 'start';
let search = '';
let group = '';
let goodsSearch = '';
let payFrom = 'shop';
let nearby = null;
let waiting = false;
let pending = false;
/** @type {Map<string, number>} Item -> Kartons */
const cart = new Map();

const money = (value) => `${Math.round(value).toLocaleString('de-DE')} $`;
const exact = (value) => `${value.toLocaleString('de-DE', { maximumFractionDigits: 2 })} $`;

/** Baut ein Element. Texte kommen immer als Text hinein, nie als HTML. */
function h(tag, props = {}, ...children) {
	const element = document.createElement(tag);

	for (const [key, value] of Object.entries(props)) {
		if (value === undefined || value === null || value === false) continue;
		if (key.startsWith('on')) element.addEventListener(key.slice(2), value);
		else if (key === 'class') element.className = value;
		else if (key === 'value' || key === 'checked' || key === 'disabled') element[key] = value;
		else element.setAttribute(key, value);
	}

	element.append(...children.flat().filter((child) => child !== null && child !== undefined && child !== false));

	return element;
}

const picture = (item) => h('img', { src: `${images}/${item}.png`, alt: '', onerror: (event) => event.target.classList.add('none') });

async function post(name, body = {}) {
	const response = await fetch(`https://${resource}/${name}`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) });

	return response.json();
}

let noteTimer;

function note(text, bad) {
	$('note').textContent = text;
	$('note').className = bad ? 'show bad' : 'show';
	clearTimeout(noteTimer);
	noteTimer = setTimeout(() => { $('note').className = ''; }, 3200);
}

/** Ruft eine Aktion auf dem Server auf und holt danach die neuen Zahlen. */
async function call(name, args = [], success) {
	if (waiting) return null;

	waiting = true;

	let answer;

	try {
		answer = await post('call', { name, args });
	} catch {
		answer = { ok: false };
	}

	waiting = false;

	if (!answer.ok) note(answer.message || 'Das hat nicht geklappt.', true);
	else if (success) note(success);

	await refresh(true);

	return answer;
}

let refreshing = false;

async function refresh(force) {
	if (!data || refreshing) return;

	refreshing = true;

	try {
		const answer = await post('call', { name: 'pc', args: [] });

		if (answer.ok && data) take(answer.data);
	} finally {
		refreshing = false;
	}

	// Wer gerade tippt, soll nicht unterbrochen werden
	if (!force && document.activeElement && document.activeElement.matches('input:not([type=radio]):not([type=checkbox])')) pending = true;
	else render();
}

/** Leere Listen kommen aus Lua manchmal als Objekt an. */
const list = (value) => (Array.isArray(value) ? value : Object.values(value || {}));

function take(next) {
	for (const key of ['goods', 'catalog', 'orders', 'staff', 'log']) next[key] = list(next[key]);
	for (const entry of next.catalog) entry.items = list(entry.items);
	for (const order of next.orders) order.due = Date.now() + order.seconds * 1000;

	next.goods.sort((a, b) => a.label.localeCompare(b.label, 'de'));
	data = next;
}

/** Zwei Klicks, damit nichts aus Versehen passiert. */
function sureButton(label, question, action, kind = 'danger') {
	const button = h('button', { class: kind }, label);

	button.addEventListener('click', () => {
		if (button.dataset.sure) return action();

		button.dataset.sure = '1';
		button.textContent = question;
		button.classList.add('sure');

		setTimeout(() => {
			delete button.dataset.sure;
			button.textContent = label;
			button.classList.remove('sure');
		}, 4000);
	});

	return button;
}

// ---------------------------------------------------------------------------
// Uebersicht
// ---------------------------------------------------------------------------
function remaining(order) {
	const seconds = Math.max(0, Math.round((order.due - Date.now()) / 1000));

	return seconds === 0 ? 'wird ausgeladen' : `noch ${Math.floor(seconds / 60)}:${String(seconds % 60).padStart(2, '0')}`;
}

function startView() {
	const low = data.goods.filter((entry) => !entry.off && entry.count <= 5).sort((a, b) => a.count - b.count);

	return [
		h('div', { class: 'figures' },
			h('div', {}, h('strong', {}, money(data.today.total)), h('span', {}, data.today.count === 1 ? 'heute mit 1 Einkauf' : `heute mit ${data.today.count} Einkäufen`)),
			h('div', {}, h('strong', {}, money(data.balance)), h('span', {}, 'in der Ladenkasse')),
			h('div', {}, h('strong', {}, data.stockTotal.toLocaleString('de-DE')), h('span', {}, `Teile im Laden, Platz für ${data.stockMax.toLocaleString('de-DE')}`))),
		h('div', { class: 'halves' },
			h('div', { class: 'panel' },
				h('h3', {}, 'Lieferungen'),
				data.orders.map((order) => h('div', { class: 'row' }, h('div', {}, h('strong', {}, `${order.cartons} ${order.cartons === 1 ? 'Karton' : 'Kartons'}`), h('p', {}, money(order.total))), h('span', { 'data-order': order.id }, remaining(order)))),
				data.crates > 0 && h('div', { class: 'row' }, h('div', {}, h('strong', {}, `${data.crates} ${data.crates === 1 ? 'Karton steht' : 'Kartons stehen'} am Lieferplatz`), h('p', {}, 'Tragt sie ins Lager, dann lässt sich die Ware verkaufen.'))),
				data.orders.length === 0 && data.crates === 0 && h('p', {}, 'Gerade ist nichts unterwegs.'),
				h('div', { class: 'fields' }, h('button', { onclick: () => go('order') }, 'Ware bestellen'))),
			h('div', { class: 'panel' },
				h('h3', {}, 'Fast leer'),
				low.slice(0, 6).map((entry) => h('div', { class: 'row' }, picture(entry.item), h('strong', { class: 'grow' }, entry.label), h('span', { class: entry.count === 0 ? 'low zero' : 'low' }, entry.count === 0 ? 'leer' : `noch ${entry.count}`))),
				low.length > 6 && h('p', {}, `und ${low.length - 6} weitere`),
				low.length === 0 && h('p', {}, data.goods.length ? 'Von allem ist genug da.' : 'Du hast noch keine Ware. Bestell die erste Lieferung.'),
				h('div', { class: 'fields' }, h('button', { class: 'quiet', onclick: () => post('arrange') }, 'Laden einräumen')))),
	];
}

// ---------------------------------------------------------------------------
// Bestellen
// ---------------------------------------------------------------------------
const cartonsInCart = () => [...cart.values()].reduce((sum, count) => sum + count, 0);

function findItem(name) {
	for (const entry of data.catalog) {
		const item = entry.items.find((other) => other.item === name);

		if (item) return item;
	}

	return null;
}

function change(name, step) {
	if (step > 0 && cartonsInCart() >= data.maxCartons) return note(`Mehr als ${data.maxCartons} Kartons passen nicht in den Lieferwagen.`, true);

	const count = Math.max(0, (cart.get(name) || 0) + step);

	if (count) cart.set(name, count); else cart.delete(name);

	render();
}

const stepper = (item) => h('div', { class: 'step' },
	h('button', { class: 'quiet', disabled: !cart.get(item.item), 'aria-label': `${item.label}: ein Karton weniger`, onclick: () => change(item.item, -1) }, '−'),
	h('output', {}, String(cart.get(item.item) || 0)),
	h('button', { 'aria-label': `${item.label}: ein Karton mehr`, onclick: () => change(item.item, 1) }, '+'));

const normalize = (text) => text.toLowerCase().replace(/ä/g, 'ae').replace(/ö/g, 'oe').replace(/ü/g, 'ue').replace(/ß/g, 'ss');
const matches = (entry, query) => normalize(query).split(/\s+/).every((word) => normalize(`${entry.label} ${entry.item}`).includes(word));

function itemCards() {
	const shown = [];

	for (const entry of data.catalog) {
		if (search ? false : group && entry.key !== group) continue;

		for (const item of entry.items) if (!search || matches(item, search)) shown.push(item);
	}

	if (!shown.length) return [h('p', {}, search ? `Zu „${search}“ gibt es im Großhandel nichts.` : 'Für diesen Laden ist nichts zum Bestellen freigeschaltet.')];

	return shown.map((item) => h('article', { class: cart.get(item.item) ? 'item in' : 'item' },
		picture(item.item),
		h('div', {}, h('strong', {}, item.label), h('p', {}, `${item.size} Stück, je ${exact(item.price / item.size)}`), item.stock !== undefined && item.stock !== null && h('p', {}, `${item.stock} im Laden`), item.license && h('p', {}, `Kunden brauchen: ${item.license}`)),
		h('footer', {}, h('strong', {}, money(item.price)), stepper(item))));
}

function orderView() {
	const lines = [...cart.keys()].map(findItem).filter(Boolean);
	const total = lines.reduce((sum, item) => sum + item.price * cart.get(item.item), 0);
	const full = data.orders.length >= data.maxOpen;
	const items = h('div', { class: 'items', 'data-keep': 'items' }, itemCards());
	const radio = (value, label) => h('label', {}, h('input', { type: 'radio', name: 'from', checked: payFrom === value, onchange: () => { payFrom = value; } }), label);

	return [h('div', { class: 'order' },
		h('input', {
			class: 'search', type: 'search', placeholder: 'Ware suchen, zum Beispiel Cola', value: search, 'data-field': 'search',
			oninput: (event) => { search = event.target.value.trim(); items.replaceChildren(...itemCards()); },
		}),
		h('div', { class: 'groups', 'data-keep': 'groups' },
			h('button', { 'aria-pressed': String(!group), onclick: () => { group = ''; search = ''; render(); } }, 'Alles'),
			data.catalog.map((entry) => h('button', { 'aria-pressed': String(group === entry.key), onclick: () => { group = entry.key; search = ''; render(); } }, entry.label))),
		items,
		h('aside', { class: 'panel cart' },
			h('h3', {}, `Bestellung (${cartonsInCart()} von ${data.maxCartons} Kartons)`),
			h('div', { class: 'lines', 'data-keep': 'lines' },
				lines.map((item) => h('div', { class: 'row' }, h('div', {}, h('strong', {}, item.label), h('p', {}, `${cart.get(item.item) * item.size} Stück, ${money(item.price * cart.get(item.item))}`)), stepper(item))),
				!lines.length && h('p', {}, 'Noch leer. Mit + kommt ein Karton dazu.')),
			h('div', { class: 'total' }, h('span', {}, 'Zusammen'), h('strong', {}, money(total))),
			h('div', { class: 'pay' }, radio('shop', `Aus der Ladenkasse (${money(data.balance)})`), radio('bank', 'Von meinem Bankkonto')),
			h('button', {
				disabled: !lines.length || full,
				onclick: async () => {
					const answer = await call('order', [lines.map((item) => ({ item: item.item, cartons: cart.get(item.item) })), payFrom], 'Bestellt. Die Kartons stehen bald am Lieferplatz.');

					if (answer && answer.ok) { cart.clear(); render(); }
				},
			}, 'Jetzt bestellen'),
			h('p', { class: 'hint' }, full ? 'Es ist schon genug unterwegs. Warte auf die nächste Lieferung.' : `Lieferung in ${data.minutes[0]} bis ${data.minutes[1]} Minuten.`)))];
}

// ---------------------------------------------------------------------------
// Ware und Preise
// ---------------------------------------------------------------------------
function goodsRows() {
	return data.goods.filter((entry) => !goodsSearch || matches(entry, goodsSearch)).map((entry) => {
		const price = h('input', { type: 'number', min: 1, max: entry.max, value: entry.price, 'aria-label': `Preis für ${entry.label}` });
		const profit = entry.cost ? entry.price - entry.cost : null;

		price.addEventListener('keydown', (event) => { if (event.key === 'Enter') price.blur(); });
		price.addEventListener('change', () => call('price', [entry.item, Number(price.value)], `${entry.label} kostet jetzt ${money(Number(price.value))}.`));

		return h('tr', { class: entry.off ? 'hidden' : undefined },
			h('td', {}, picture(entry.item)),
			h('td', {}, h('strong', {}, entry.label), h('p', {}, entry.pack > 1 ? `Packung mit ${entry.pack} Stück` : entry.usual ? `Üblich: ${money(entry.usual)}` : 'Eigene Ware')),
			h('td', { class: 'num' }, h('span', { class: entry.count === 0 ? 'low zero' : entry.count <= 5 ? 'low' : undefined }, String(entry.count))),
			h('td', { class: 'num' }, price),
			h('td', { class: 'num' }, profit === null ? '' : h('span', { class: profit < 0 ? 'minus' : 'plus' }, `${profit < 0 ? '−' : '+'}${exact(Math.abs(profit))}`)),
			h('td', {}, h('input', { type: 'checkbox', checked: !entry.off, 'aria-label': `${entry.label} verkaufen`, onchange: (event) => call('sellable', [entry.item, event.target.checked]) })),
			h('td', {}, entry.count === 0 && !entry.cost
				? h('button', { class: 'quiet', onclick: () => call('forget', [entry.item]) }, 'Streichen')
				: entry.cost ? h('button', { class: 'quiet', onclick: () => { change(entry.item, 1); go('order'); } }, 'Nachbestellen') : ''));
	});
}

function goodsView() {
	const body = h('tbody', {}, goodsRows());

	return [
		h('div', { class: 'top' },
			h('div', {}, h('h2', {}, 'Ware und Preise'), h('p', {}, 'Gewinn ist Verkaufspreis minus Einkauf, je Stück.')),
			h('input', { type: 'search', placeholder: 'Ware suchen', value: goodsSearch, 'data-field': 'goods', oninput: (event) => { goodsSearch = event.target.value.trim(); body.replaceChildren(...goodsRows()); } })),
		data.goods.length
			? h('table', {}, h('thead', {}, h('tr', {}, h('th', {}), h('th', {}, 'Ware'), h('th', { class: 'num' }, 'Bestand'), h('th', { class: 'num' }, 'Preis in $'), h('th', { class: 'num' }, 'Gewinn'), h('th', {}, 'Im Verkauf'), h('th', {}))), body)
			: h('p', {}, 'Du hast noch keine Ware. Bestell die erste Lieferung oder bring am Lager eigene Ware mit.'),
	];
}

// ---------------------------------------------------------------------------
// Nur fuer den Besitzer
// ---------------------------------------------------------------------------
async function findNearby() {
	const answer = await post('call', { name: 'nearby', args: [] });

	nearby = answer.ok ? list(answer.data) : [];
	render();
}

function staffView() {
	const known = new Set(data.staff.map((person) => person.name));

	return [
		h('h2', {}, 'Personal'),
		h('p', {}, 'Angestellte dürfen bestellen, einräumen, Preise ändern und den Laden öffnen. An die Ladenkasse kommen sie nur beim Bestellen.'),
		h('div', { class: 'halves', style: 'margin-top:1rem' },
			h('div', { class: 'panel' },
				h('h3', {}, `Angestellt (${data.staff.length} von ${data.maxStaff})`),
				data.staff.map((person) => h('div', { class: 'row' }, h('strong', {}, person.name), sureButton('Entlassen', 'Wirklich entlassen?', () => call('fire', [person.id], `${person.name} arbeitet nicht mehr hier.`)))),
				!data.staff.length && h('p', {}, 'Du arbeitest allein.')),
			h('div', { class: 'panel' },
				h('h3', {}, 'Einstellen'),
				h('p', {}, 'Die Person muss neben dir stehen.'),
				(nearby || []).filter((person) => !known.has(person.name)).map((person) => h('div', { class: 'row' }, h('strong', {}, person.name), h('button', { onclick: () => call('hire', [person.id], `${person.name} arbeitet jetzt hier.`) }, 'Einstellen'))),
				nearby && !nearby.length && h('p', { style: 'margin-top:.6rem' }, 'Niemand in der Nähe.'),
				h('div', { class: 'fields' }, h('button', { class: 'quiet', onclick: findNearby }, 'Nach Personen schauen')))),
	];
}

function moneyView() {
	const amount = h('input', { type: 'number', min: 1, placeholder: 'Betrag in $', 'data-field': 'amount' });
	const move = (kind, text) => {
		const value = Math.floor(Number(amount.value));

		if (!(value > 0)) return note('Gib einen Betrag ein.', true);

		return call('money', [kind, value], `${money(value)} ${text}`);
	};

	return [
		h('div', { class: 'halves' },
			h('div', { class: 'panel' },
				h('h3', {}, 'Ladenkasse'),
				h('div', { class: 'total' }, h('strong', { style: 'font-size:2rem' }, money(data.balance))),
				h('div', { class: 'fields' }, amount),
				h('div', { class: 'fields' }, h('button', { onclick: () => move('withdraw', 'sind auf deinem Konto.') }, 'Auf mein Konto'), h('button', { class: 'quiet', onclick: () => move('deposit', 'sind in der Ladenkasse.') }, 'Einzahlen'))),
			h('div', { class: 'panel' },
				h('h3', {}, 'Letzte Buchungen'),
				data.log.map((entry) => h('div', { class: 'row' },
					h('div', {}, entry.text, h('p', {}, new Date(entry.at * 1000).toLocaleString('de-DE', { day: '2-digit', month: '2-digit', hour: '2-digit', minute: '2-digit' }))),
					entry.amount !== 0 && h('strong', { class: entry.amount < 0 ? 'num minus' : 'num plus' }, `${entry.amount < 0 ? '−' : '+'}${money(Math.abs(entry.amount))}`))),
				!data.log.length && h('p', {}, 'Noch nichts gebucht.'))),
	];
}

function shopView() {
	const name = h('input', { value: data.title, maxlength: 40, 'aria-label': 'Name des Ladens', 'data-field': 'name' });
	const price = h('input', { type: 'number', min: 0, placeholder: 'Preis in $', 'data-field': 'price' });

	return [
		h('div', { class: 'panel' },
			h('h3', {}, 'Name'),
			h('p', {}, 'So heißt der Laden auf der Karte.'),
			h('div', { class: 'fields' }, name, h('button', { onclick: () => call('rename', [name.value], 'Der neue Name gilt.') }, 'Umbenennen'))),
		h('div', { class: 'panel' },
			h('h3', {}, 'An eine andere Person verkaufen'),
			h('p', {}, 'Mit Ware, Ladenkasse und Angestellten. Die Person muss neben dir stehen und das Angebot annehmen.'),
			h('div', { class: 'fields' }, price, h('button', { class: 'quiet', onclick: findNearby }, 'Nach Personen schauen')),
			(nearby || []).map((person) => h('div', { class: 'row' }, h('strong', {}, person.name), h('button', {
				onclick: () => {
					if (price.value === '') return note('Gib erst den Preis ein.', true);

					note(`Angebot an ${person.name} verschickt.`);

					return call('transfer', [person.id, Math.floor(Number(price.value))], 'Der Laden ist verkauft.').then((answer) => { if (answer && answer.ok) post('close'); });
				},
			}, 'Anbieten'))),
			nearby && !nearby.length && h('p', { style: 'margin-top:.6rem' }, 'Niemand in der Nähe.')),
		h('div', { class: 'panel' },
			h('h3', {}, 'An den Staat verkaufen'),
			h('p', {}, `Du bekommst ${money(data.sellBack)} und den Inhalt der Ladenkasse. Die Ware ist weg.`),
			h('div', { class: 'fields' }, sureButton('Laden verkaufen', `Wirklich für ${money(data.sellBack)} verkaufen?`, () => call('sell')))),
	];
}

// ---------------------------------------------------------------------------
// Rahmen
// ---------------------------------------------------------------------------
const VIEWS = {
	start: { label: 'Übersicht', build: startView },
	order: { label: 'Bestellen', build: orderView, badge: cartonsInCart },
	goods: { label: 'Ware und Preise', build: goodsView },
	staff: { label: 'Personal', build: staffView, owner: true },
	money: { label: 'Ladenkasse', build: moneyView, owner: true },
	shop: { label: 'Laden', build: shopView, owner: true },
};

function go(name) {
	view = name;
	$('view').scrollTop = 0;
	render();
}

function render() {
	if (!data) return;

	pending = false;

	// Ein Neuaufbau soll weder Eingaben noch die Stelle beim Scrollen verlieren
	const fields = {}, scrolls = {};
	const active = document.activeElement?.dataset?.field;
	const top = $('view').scrollTop;

	for (const field of document.querySelectorAll('[data-field]')) fields[field.dataset.field] = field.value;
	for (const box of document.querySelectorAll('[data-keep]')) scrolls[box.dataset.keep] = box.scrollTop;

	if (VIEWS[view].owner && data.role !== 'owner') view = 'start';

	$('title').textContent = data.title;
	$('who').textContent = data.role === 'owner' ? 'Dein Laden' : `Du arbeitest für ${data.owner}`;
	$('state').replaceChildren(
		h('span', { class: data.open ? 'pill on' : 'pill off' }, data.open ? 'Geöffnet' : 'Geschlossen'),
		h('button', { class: data.open ? 'quiet' : undefined, onclick: () => call('open', [!data.open], data.open ? 'Der Laden ist zu.' : 'Der Laden ist offen.') }, data.open ? 'Laden schließen' : 'Laden öffnen'));

	$('nav').replaceChildren(...Object.entries(VIEWS).filter(([, entry]) => !entry.owner || data.role === 'owner').map(([name, entry]) => {
		const badge = entry.badge ? entry.badge() : 0;

		return h('button', { 'aria-current': name === view ? 'page' : undefined, onclick: () => go(name) }, entry.label, badge > 0 && h('b', {}, String(badge)));
	}));

	$('view').replaceChildren(...VIEWS[view].build());
	$('view').scrollTop = top;

	for (const field of document.querySelectorAll('[data-field]')) {
		const name = field.dataset.field;

		if (name in fields && name !== 'search' && name !== 'goods') field.value = fields[name];
		if (name === active) field.focus();
	}

	for (const box of document.querySelectorAll('[data-keep]')) box.scrollTop = scrolls[box.dataset.keep] || 0;
}

document.addEventListener('focusout', () => setTimeout(() => { if (pending) render(); }, 50));

setInterval(() => {
	if (!data) return;

	for (const order of data.orders) {
		const element = document.querySelector(`[data-order="${Number(order.id)}"]`);

		if (element) element.textContent = remaining(order);
	}
}, 1000);

$('close').addEventListener('click', () => post('close'));
document.addEventListener('keydown', (event) => { if (event.key === 'Escape' && data) post('close'); });

window.addEventListener('message', ({ data: message }) => {
	if (message.action === 'open') {
		images = message.images;
		view = 'start';
		search = group = goodsSearch = '';
		nearby = null;
		cart.clear();
		$('view').replaceChildren();
		take(message.data);
		$('app').hidden = false;
		render();
	} else if (message.action === 'close') {
		data = null;
		$('app').hidden = true;
	} else if (message.action === 'refresh') {
		refresh(false);
	}
});
