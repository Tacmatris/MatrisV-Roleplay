const $ = (id) => document.getElementById(id);
const resourceName = window.GetParentResourceName ? GetParentResourceName() : 'loffe_robbery';

async function post(name, data = {}) {
    const response = await fetch(`https://${resourceName}/${name}`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(data)
    });
    return response.json();
}

function element(tag, props = {}, ...children) {
    const node = Object.assign(document.createElement(tag), props);
    node.append(...children);
    return node;
}

(() => {
    let stores = [];
    let names = { item: [], weapon: [] };
    let models = [];
    let draft = null;
    let dirty = false;
    let armed = null; // Aktion, die auf einen zweiten Klick wartet

    const LOOT_LABELS = { money: 'Bargeld', black_money: 'Schwarzgeld', item: 'Item', weapon: 'Waffe' };
    const DEFAULT_AMOUNTS = { money: [1000, 5000], black_money: [1000, 5000], item: [1, 1], weapon: [30, 30] };
    const PLACE_LABELS = {
        ped: ['Hinstellen', 'Neu hinstellen', 'Noch nicht platziert'],
        register: ['Auswählen', 'Andere wählen', 'Noch keine Kasse gewählt'],
        safe: ['Hinstellen', 'Neu hinstellen', 'Noch nicht platziert']
    };

    const clone = (value) => JSON.parse(JSON.stringify(value));
    const newSafe = () => ({ model: models[0]?.model, method: 'choice', difficulty: 'medium', loot: [] });
    const newDraft = () => ({
        name: '', blip: true, cops: 2, cooldown: 30, money: { min: 5000, max: 15000 },
        ped: null, register: null, safe: null
    });

    // Tresordaten bleiben beim Aus- und wieder Einschalten erhalten
    let safeDraft = null;

    function setStatus(text = '', isError = false) {
        $('status').textContent = text;
        $('status').classList.toggle('error', isError);
    }

    function disarm() {
        armed = null;
        $('delete').textContent = 'Laden löschen';
        $('delete').classList.remove('armed');
    }

    function changed() {
        dirty = true;
        disarm();
        setStatus();
    }

    // Bei ungespeicherten Änderungen erst nach einem zweiten Klick fortfahren
    function confirmDiscard(key, action) {
        if (dirty && armed !== key) {
            disarm();
            armed = key;
            setStatus('Nicht gespeichert. Klicke noch einmal, um die Änderungen zu verwerfen.', true);
            return;
        }
        disarm();
        action();
    }

    function open(store) {
        draft = store ? clone(store) : newDraft();
        safeDraft = draft.safe || newSafe();
        safeDraft.loot = Array.isArray(safeDraft.loot) ? safeDraft.loot : [];
        dirty = false;
        disarm();
        setStatus();
        render();
        $('fields').scrollTop = 0;
    }

    function renderList() {
        $('storeList').replaceChildren(...stores.map((store) => {
            const button = element('button', { type: 'button', textContent: store.name, title: store.name });
            button.setAttribute('aria-current', store.id === draft?.id);
            button.onclick = () => confirmDiscard(`store${store.id}`, () => open(store));
            return button;
        }));
        if (!stores.length) $('storeList').append(element('p', { textContent: 'Noch keine Läden angelegt.' }));
    }

    function renderSpot(kind, position) {
        const row = $(`spot-${kind}`);
        const [first, again, missing] = PLACE_LABELS[kind];
        const placed = position && typeof position.x === 'number';
        row.classList.toggle('missing', !placed);
        row.querySelector('span').textContent = placed
            ? [position.x, position.y, position.z].map((v) => v.toFixed(1)).join('  ')
            : (kind === 'register' && draft.id ? 'Automatisch: nächste Kasse' : missing);
        row.querySelector('[data-place]').textContent = placed ? again : first;
    }

    function renderSegments(id, value) {
        for (const button of $(id).children) button.setAttribute('aria-checked', button.dataset.value === value);
    }

    function renderSafe() {
        $('safeOn').checked = !!draft.safe;
        $('safeFields').hidden = !draft.safe;
        $('safeModel').replaceChildren(...models.map((m) => element('option', { value: m.model, textContent: m.label })));
        $('safeModel').value = safeDraft.model;
        renderSpot('safe', safeDraft);
        renderSegments('method', safeDraft.method);
        renderSegments('difficulty', safeDraft.difficulty);
        renderLoot();
    }

    function render() {
        $('formTitle').textContent = draft.id ? draft.name : 'Neuer Laden';
        $('name').value = draft.name;
        $('blip').checked = draft.blip;
        $('moneyMin').value = draft.money.min;
        $('moneyMax').value = draft.money.max;
        $('cops').value = draft.cops;
        $('cooldown').value = draft.cooldown;
        $('teleport').hidden = !draft.id;
        $('delete').hidden = !draft.id;
        renderSpot('ped', draft.ped);
        renderSpot('register', draft.register);
        renderSafe();
        renderList();
    }

    function numberInput(entry, key, label, min, max) {
        const input = element('input', { type: 'number', value: entry[key] ?? '', min });
        if (max) input.max = max;
        input.setAttribute('aria-label', label);
        input.oninput = () => { entry[key] = readNumber(input); changed(); };
        return input;
    }

    // Eigene Vorschlagsliste, weil <datalist> in der FiveM-UI nicht angezeigt wird
    function nameCell(entry) {
        const cell = element('div', { className: 'nameCell' });
        if (!names[entry.type]) {
            cell.append(element('span', { className: 'none', textContent: 'Geld' }));
            return cell;
        }

        const input = element('input', { type: 'text', value: entry.name || '', placeholder: 'Suchen', maxLength: 60 });
        input.setAttribute('aria-label', 'Name');
        const list = element('div', { className: 'suggestions', hidden: true });
        let active = 0;

        const pick = (option) => {
            input.value = entry.name = option.name;
            list.hidden = true;
            changed();
        };
        const update = () => {
            const search = input.value.trim().toLowerCase();
            const matches = names[entry.type]
                .filter((o) => o.name.toLowerCase().includes(search) || o.label.toLowerCase().includes(search))
                .slice(0, 40);
            active = 0;
            list.replaceChildren(...matches.map((option, index) => {
                const button = element('button', { type: 'button', tabIndex: -1, className: index === 0 ? 'active' : '' },
                    option.label, element('small', { textContent: option.name }));
                button.option = option;
                button.onmousedown = (event) => { event.preventDefault(); pick(option); };
                return button;
            }));
            list.hidden = !matches.length;
        };

        input.oninput = () => { entry.name = input.value; changed(); update(); };
        input.onfocus = update;
        input.onblur = () => { list.hidden = true; };
        input.onkeydown = (event) => {
            if (list.hidden) return;
            if (event.key === 'ArrowDown' || event.key === 'ArrowUp') {
                event.preventDefault();
                list.children[active].className = '';
                active = (active + (event.key === 'ArrowDown' ? 1 : -1) + list.children.length) % list.children.length;
                list.children[active].className = 'active';
                list.children[active].scrollIntoView({ block: 'nearest' });
            } else if (event.key === 'Enter') {
                event.preventDefault();
                pick(list.children[active].option);
            } else if (event.key === 'Escape') {
                event.stopPropagation();
                list.hidden = true;
            }
        };
        cell.append(input, list);
        return cell;
    }

    function renderLoot() {
        $('loot').replaceChildren(...safeDraft.loot.map((entry, index) => {
            const type = element('select', {}, ...Object.entries(LOOT_LABELS).map(([value, textContent]) =>
                element('option', { value, textContent })));
            type.value = entry.type;
            type.setAttribute('aria-label', 'Art');
            type.onchange = () => {
                entry.type = type.value;
                entry.name = '';
                [entry.min, entry.max] = DEFAULT_AMOUNTS[entry.type];
                changed();
                renderLoot();
            };

            const remove = element('button', { type: 'button', className: 'remove', textContent: '×' });
            remove.setAttribute('aria-label', 'Beute entfernen');
            remove.onclick = () => { safeDraft.loot.splice(index, 1); changed(); renderLoot(); };

            const unit = entry.type === 'weapon' ? 'Munition' : 'Menge';
            const row = element('div', { className: 'loot' }, type, nameCell(entry),
                numberInput(entry, 'min', `${unit} von`, 0), numberInput(entry, 'max', `${unit} bis`, 0),
                numberInput(entry, 'chance', 'Chance in Prozent', 1, 100), remove);
            return row;
        }));
        $('weaponNote').hidden = !safeDraft.loot.some((entry) => entry.type === 'weapon');
    }

    const readNumber = (input) => (input.value.trim() === '' ? null : Math.floor(Number(input.value)));

    $('name').oninput = () => { draft.name = $('name').value; changed(); };
    $('blip').onchange = () => { draft.blip = $('blip').checked; changed(); };
    $('moneyMin').oninput = () => { draft.money.min = readNumber($('moneyMin')); changed(); };
    $('moneyMax').oninput = () => { draft.money.max = readNumber($('moneyMax')); changed(); };
    $('cops').oninput = () => { draft.cops = readNumber($('cops')); changed(); };
    $('cooldown').oninput = () => { draft.cooldown = readNumber($('cooldown')); changed(); };
    $('safeOn').onchange = () => { draft.safe = $('safeOn').checked ? safeDraft : null; changed(); renderSafe(); };
    $('safeModel').onchange = () => { safeDraft.model = $('safeModel').value; changed(); };
    $('addLoot').onclick = () => {
        safeDraft.loot.push({ type: 'money', name: '', min: 1000, max: 5000, chance: 100 });
        changed();
        renderLoot();
    };
    for (const id of ['method', 'difficulty']) {
        $(id).onclick = ({ target }) => {
            if (!target.dataset.value) return;
            safeDraft[id] = target.dataset.value;
            changed();
            renderSegments(id, safeDraft[id]);
        };
    }

    for (const button of document.querySelectorAll('[data-place]')) {
        button.onclick = () => post('place', { kind: button.dataset.place, model: safeDraft.model });
    }
    $('teleport').onclick = () => draft.ped && post('teleport', draft.ped);
    $('newStore').onclick = () => confirmDiscard('new', () => open(null));

    const close = () => confirmDiscard('close', () => {
        $('creator').hidden = true;
        draft = null;
        post('closeCreator');
    });
    $('close').onclick = close;

    $('delete').onclick = async () => {
        if (armed !== 'delete') {
            disarm();
            armed = 'delete';
            $('delete').textContent = 'Wirklich löschen?';
            $('delete').classList.add('armed');
            return;
        }
        const result = await post('deleteStore', { id: draft.id });
        if (result.error) { disarm(); setStatus(result.error, true); return; }
        stores = Array.isArray(result.stores) ? result.stores : [];
        open(stores[0]);
        setStatus('Laden gelöscht.');
    };

    $('form').onsubmit = async (event) => {
        event.preventDefault();
        $('save').disabled = true;
        const result = await post('saveStore', draft).catch(() => ({ error: 'Der Server hat nicht geantwortet. Versuche es noch einmal.' }));
        $('save').disabled = false;
        disarm();
        if (result.error) { setStatus(result.error, true); return; }
        stores = result.stores;
        const scroll = $('fields').scrollTop;
        open(stores.find((store) => store.id === result.id));
        $('fields').scrollTop = scroll;
        setStatus('Laden gespeichert und zurückgesetzt.');
    };

    window.addEventListener('keydown', (event) => {
        if (event.key === 'Escape' && !$('creator').hidden) close();
    });

    window.addEventListener('message', ({ data }) => {
        if (data.action === 'openCreator') {
            stores = Array.isArray(data.stores) ? data.stores : [];
            names = {
                item: Array.isArray(data.items) ? data.items : [],
                weapon: Array.isArray(data.weapons) ? data.weapons : []
            };
            models = data.models;
            // Den nächstgelegenen Laden vorauswählen, wenn der Admin gerade darin steht
            const distance = (s) => Math.hypot(s.ped.x - data.player.x, s.ped.y - data.player.y, s.ped.z - data.player.z);
            const near = stores.filter((s) => distance(s) < 30).sort((a, b) => distance(a) - distance(b))[0];
            open(near);
            $('creator').hidden = false;
        } else if (data.action === 'hideCreator') {
            $('creator').hidden = true;
        } else if (data.action === 'showCreator') {
            $('creator').hidden = false;
        } else if (data.action === 'hint') {
            $('hint').hidden = !data.lines;
            if (data.lines) {
                const [title, ...rest] = data.lines;
                $('hint').replaceChildren(element('strong', { textContent: title }),
                    ...rest.map((textContent) => element('span', { textContent })));
            }
        } else if (data.action === 'placed' && data.result) {
            if (data.kind === 'safe') Object.assign(safeDraft, data.result);
            else draft[data.kind] = data.result;
            changed();
            renderSpot(data.kind, data.kind === 'safe' ? safeDraft : draft[data.kind]);
        }
    });
})();
