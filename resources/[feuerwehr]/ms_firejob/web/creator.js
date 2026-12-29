// Oberfläche vom /stationcreator, aufgebaut wie der /invcreator. Gegenstück: client/creator.lua.
// Vom Spiel: { type: 'creator', open | visible | placed }. Ans Spiel: creatorSend, creatorPlace, creatorModels, creatorTeleport, creatorPreview, creatorClose.
// Jede Änderung geht sofort an den Server, geprüft wird alles dort.
(() => {
    'use strict';

    const CHUNK = 240;       // so viele Modelle werden pro Scroll-Schritt gezeichnet
    const TYPES = { npc: 'NPC', object: 'Prop', world: 'Vorhandenes Prop', point: 'Punkt' };
    const EMPTY = { stations: [], bma: [] };

    const s = {
        open: false, tab: 'station', id: null, draft: null, dirty: false, busy: false, discard: null, zone: 'garages', data: EMPTY,
        kinds: [], groups: [], npcs: [], objects: [], poses: [], preview: false,
        models: null, missing: new Set(), modelKind: 'object', matches: [], drawn: 0,
    };
    let root, tabs, list, form, foot, msg, previewButton, picker, pickerTitle, search, grid;

    // -----------------------------------------------------------------------
    // Helfer
    // -----------------------------------------------------------------------
    function el(tag, cls, content) {
        const node = document.createElement(tag);
        if (cls) node.className = cls;
        if (Array.isArray(content)) node.append(...content.filter(Boolean));
        else if (content instanceof Node) node.append(content);
        else if (content !== undefined && content !== null) node.textContent = content;
        return node;
    }

    function button(label, cls, onClick) {
        const node = el('button', cls || 'fc-btn', label);
        node.type = 'button';
        node.addEventListener('click', onClick);
        return node;
    }

    // Löschen erst beim zweiten Klick
    function danger(label, cls, onClick) {
        const node = button(label, cls, () => {
            if (node.dataset.sure) return onClick();
            node.dataset.sure = '1';
            node.textContent = 'Wirklich löschen?';
            node.addEventListener('blur', () => { delete node.dataset.sure; node.textContent = label; }, { once: true });
            node.focus();
        });
        return node;
    }

    function field(label, input) { return el('label', 'fc-field', [el('span', null, label), input]); }

    function input(type, value, onInput, options) {
        const node = el('input');
        node.type = type;
        node.value = value ?? '';
        Object.assign(node, options);
        node.addEventListener('input', () => onInput(type === 'number' ? node.valueAsNumber : node.value));
        return node;
    }

    function select(options, value, onChange) {
        const node = el('select', null, options.map(([key, label]) => {
            const option = el('option', null, label);
            option.value = key;
            return option;
        }));
        node.value = value ?? '';
        node.addEventListener('change', () => onChange(node.value));
        return node;
    }

    function call(name, body) {
        const resource = window.GetParentResourceName ? window.GetParentResourceName() : 'ms_firejob';
        return fetch(`https://${resource}/${name}`, { method: 'POST', headers: { 'Content-Type': 'application/json; charset=UTF-8' }, body: JSON.stringify(body || {}) }).then(r => r.json());
    }

    function message(text, kind) {
        msg.textContent = text || '';
        msg.className = 'fc-msg' + (kind ? ' is-' + kind : '');
    }

    // Leere Lua-Tabellen kommen als [] oder {} an
    const array = value => Array.isArray(value) ? value : [];
    const entries = () => array(s.tab === 'station' ? s.data.stations : s.data.bma);
    const current = () => entries().find(e => e.id === s.id);
    const zoneOf = key => s.kinds.find(k => k.key === key);
    const lower = value => String(value ?? '').toLowerCase();

    // -----------------------------------------------------------------------
    // Aktionen
    // -----------------------------------------------------------------------
    // Nicht gespeicherte Eingaben: erst beim zweiten Klick verwerfen
    function guard(key, action) {
        if (s.busy) return;
        if (s.dirty && s.discard !== key) {
            s.discard = key;
            return message('Name oder Einstellung noch nicht gespeichert. Zum Verwerfen noch einmal klicken.', 'error');
        }
        s.discard = null;
        action();
    }

    function edit(entry) {
        s.id = entry ? entry.id : null;
        s.dirty = false;
        s.draft = s.tab === 'station' ? { label: entry?.label || '', group: entry?.group || s.defaultGroup } : { label: entry?.label || '', radius: entry?.radius || 25 };
    }

    function apply(result, text, keepDraft) {
        s.busy = false;
        if (result.data) s.data = result.data;
        if (!result.ok) {
            render();
            return message(result.error || 'Das hat nicht geklappt.', 'error');
        }
        if (typeof result.id === 'string') s.id = result.id;
        if (!current()) { s.id = s.draft = null; s.dirty = false; }
        else if (!keepDraft) edit(current());
        render();
        message(text, 'ok');
    }

    async function send(action, data, text, options = {}) {
        if (s.busy) return;
        s.busy = true;
        message('Wird gespeichert …');
        try {
            apply(await call('creatorSend', { action, data, here: options.here }), text, options.keepDraft);
        } catch {
            s.busy = false;
            message('Keine Antwort vom Spiel. Bitte noch einmal versuchen.', 'error');
        }
    }

    function checkDraft() {
        if (!s.draft.label.trim()) return 'Bitte zuerst einen Namen eintragen.';
        if (s.tab === 'bma' && !(s.draft.radius >= 3 && s.draft.radius <= 150)) return 'Der Umkreis muss zwischen 3 und 150 Metern liegen.';
        return null;
    }

    function saveDraft(options) {
        const problem = checkDraft();
        if (problem) return message(problem, 'error');
        if (s.tab === 'bma') return send('saveBMA', { id: s.id, label: s.draft.label, radius: s.draft.radius }, 'Gespeichert.');
        if (s.id) return send('editStation', { id: s.id, label: s.draft.label, group: s.draft.group }, 'Gespeichert.', options);
        send('addStation', { label: s.draft.label, group: s.draft.group }, 'Wache angelegt. Wähle jetzt oben eine Zone und stell dort etwas hin.', { here: true });
    }

    // Fenster geht zu, im Spiel wird gezielt, danach kommt { placed }
    function place(type, more) {
        if (s.busy) return;
        const body = { type, ...more };
        if (s.tab === 'bma') {
            const problem = checkDraft();
            if (problem) return message(problem, 'error');
            body.bma = { id: s.id, label: s.draft.label, radius: s.draft.radius };
        } else Object.assign(body, { id: s.id, kind: s.zone });
        s.busy = true;
        s.placedText = body.slot ? 'Geändert und gespeichert.' : 'Hinzugefügt und gespeichert.';
        call('creatorPlace', body).catch(() => { s.busy = false; });
    }

    // Beim Versetzen stehen die Vorschläge zum Durchblättern bereit
    function move(p, slot) {
        const kind = p.look?.kind;
        if (kind !== 'npc' && kind !== 'object') return place(kind === 'world' && p.look.model ? 'world' : 'point', { slot, heading: p.h });
        const models = [p.look.model, ...suggestions(kind).map(m => m.model).filter(m => m !== p.look.model)];
        place(kind, { slot, models, index: 1, heading: p.h, scenario: p.look.scenario || (kind === 'npc' ? '' : undefined) });
    }

    function close() {
        s.open = false;
        root.classList.remove('is-open');
        picker.classList.remove('is-open');
        call('creatorClose').catch(() => {});
    }

    // -----------------------------------------------------------------------
    // Links: Wachen und Anlagen
    // -----------------------------------------------------------------------
    function renderList() {
        tabs.replaceChildren(...[['station', 'Wachen', s.data.stations], ['bma', 'Brandmelder', s.data.bma]].map(([key, label, all]) =>
            button(`${label} (${array(all).length})`, 'fc-tab' + (s.tab === key ? ' is-active' : ''), () => {
                if (s.tab === key) return;
                guard('tab', () => { s.tab = key; s.id = s.draft = null; s.dirty = false; render(); });
            })));
        list.replaceChildren(...entries().map(entry => {
            const info = s.tab === 'station' ? `${s.groups.find(g => g.key === entry.group)?.label || ''} · ${s.kinds.reduce((n, k) => n + array(entry[k.key]).length, 0)} Punkte` : `${entry.radius} m Umkreis`;
            const node = button(null, 'fc-entry' + (entry.id === s.id ? ' is-active' : ''), () => {
                if (entry.id !== s.id) guard('entry' + entry.id, () => { edit(entry); render(); });
            });
            node.append(el('b', null, entry.label), el('span', null, info));
            return node;
        }));
        previewButton.textContent = s.preview ? 'Punkte im Spiel ausblenden' : 'Punkte im Spiel einblenden';
    }

    // -----------------------------------------------------------------------
    // Rechts: Formular
    // -----------------------------------------------------------------------
    function touch(key, value) {
        s.draft[key] = value;
        s.dirty = true;
        s.discard = null;
        message('');
    }

    function basics(entry) {
        const station = s.tab === 'station';
        const box = el('section', 'fc-section', [
            el('h3', null, station ? 'Wache' : 'Brandmeldeanlage'),
            el('div', 'fc-row', [
                field('Name', input('text', s.draft.label, v => touch('label', v), { maxLength: station ? 50 : 60, placeholder: station ? 'z. B. Feuerwache 1' : 'z. B. Krankenhaus' })),
                station ? field('Löschzug', select(s.groups.map(g => [g.key, g.label]), s.draft.group, v => touch('group', v)))
                    : field('Überwachter Umkreis in Metern', input('number', s.draft.radius, v => touch('radius', v), { min: 3, max: 150 })),
            ]),
        ]);
        const row = el('div', 'fc-row');
        if (entry) row.append(button('Speichern', 'fc-btn is-primary', () => saveDraft()));
        else if (station) row.append(button('Wache an meiner Position anlegen', 'fc-btn is-primary', () => saveDraft()));
        if (entry && station) row.append(button('An meine Position versetzen', 'fc-btn', () => send('editStation', { id: s.id }, 'Wache versetzt.', { here: true, keepDraft: true })));
        if (entry) row.append(button('Hinteleportieren', 'fc-btn', () => teleport(entry)));
        if (row.children.length) box.append(row);
        return box;
    }

    function teleport(p) { call('creatorTeleport', { x: p.x, y: p.y, z: p.z, h: p.h }).catch(() => {}); }

    function coords(p) { return [p.x, p.y, p.z].map(n => Number(n).toFixed(1)).join(' · '); }

    function zones(station) {
        const zone = zoneOf(s.zone) || s.kinds[0];
        const points = array(station[zone.key]);
        const chips = el('div', 'fc-tabs fc-zones', s.kinds.map(k => button(`${k.many} (${array(station[k.key]).length})`, 'fc-tab' + (k === zone ? ' is-active' : ''), () => {
            s.zone = k.key;
            renderForm();
        })));
        const add = [];
        if (zone.pick === 'vehicle') add.push(button('Stelle setzen', 'fc-btn', () => place('point')));
        else {
            add.push(button('NPC hinstellen', 'fc-btn', () => openPicker('npc')), button('Neues Prop hinstellen', 'fc-btn', () => openPicker('object')));
            if (zone.pick === 'decor') add.push(button('Aus der Umgebung kopieren', 'fc-btn', () => place('world')));
            else add.push(button('Prop in der Umgebung wählen', 'fc-btn', () => place('world')), button('Nur einen Punkt setzen', 'fc-btn', () => place('point')));
        }
        return el('section', 'fc-section', [
            el('h3', null, 'Zonen'), chips, el('p', 'fc-hint', zone.hint), el('div', 'fc-row', add),
            points.length ? el('div', 'fc-lines', points.map((p, i) => line(zone, p, i + 1))) : el('p', 'fc-hint', 'Hier ist noch nichts eingerichtet.'),
        ]);
    }

    function line(zone, p, slot) {
        const look = p.look;
        const type = look?.kind === 'world' && !look.model ? 'point' : look?.kind || 'point';
        const label = look?.model && suggestions(type === 'npc' ? 'npc' : 'object').find(m => m.model === look.model)?.label;
        const what = zone.pick === 'vehicle' ? 'Ausparkpunkt' : TYPES[type];
        const row = el('div', 'fc-line', [el('div', 'fc-spot', [
            el('b', null, `${slot}. ${what}${look?.model ? ': ' + (label || look.model) : ''}`),
            el('small', null, (label ? look.model + '  |  ' : '') + coords(p)),
        ])]);
        if (type === 'npc') {
            const pose = select([['', 'Steht einfach da'], ...s.poses.map(o => [o.scenario, o.label])], look.scenario || '', v =>
                send('setPoint', { id: s.id, kind: zone.key, index: slot, coords: p, look: { ...look, scenario: v || undefined } }, 'Verhalten geändert.', { keepDraft: true }));
            pose.setAttribute('aria-label', 'Verhalten');
            row.append(pose);
        }
        row.append(
            button(type === 'world' ? 'Anderes wählen' : 'Versetzen', 'fc-btn is-small', () => move(p, slot)),
            button('Hinteleportieren', 'fc-btn is-small', () => teleport(p)),
            danger('Löschen', 'fc-btn is-small is-danger', () => send('deletePoint', { id: s.id, kind: zone.key, index: slot }, 'Gelöscht.', { keepDraft: true })),
        );
        return row;
    }

    function panelPlace(entry) {
        return el('section', 'fc-section', [
            el('h3', null, 'Bedienfeld'),
            el('p', 'fc-hint', 'Hier liest die Feuerwehr die Anlage aus und stellt sie zurück. Nimm ein Prop, das schon da ist, oder setz einen Punkt an die Wand.'),
            el('div', 'fc-row', [
                button('Prop in der Umgebung wählen', 'fc-btn', () => place('world', { slot: entry && 1 })),
                button('Nur einen Punkt setzen', 'fc-btn', () => place('point', { slot: entry && 1 })),
            ]),
            entry && el('p', 'fc-hint', 'Steht bei ' + coords(entry)),
        ]);
    }

    function renderForm() {
        const scroll = form.scrollTop, station = s.tab === 'station';
        foot.replaceChildren(msg);
        message('');
        if (!s.draft) {
            form.replaceChildren(el('div', 'fc-empty', [
                el('p', null, station ? 'Wähle links eine Wache aus oder leg eine neue an.' : 'Wähle links eine Brandmeldeanlage aus oder leg eine neue an.'),
                button(station ? 'Neue Wache' : 'Neue Anlage', 'fc-btn is-primary', create),
            ]));
            foot.append(button('Schließen', 'fc-btn', () => guard('close', close)));
            return;
        }
        const entry = current();
        form.replaceChildren(basics(entry), ...(station ? entry ? [zones(entry)] : [] : [panelPlace(entry)]));
        form.scrollTop = scroll;
        if (entry) foot.append(danger(station ? 'Wache löschen' : 'Anlage löschen', 'fc-btn is-danger', () => {
            s.dirty = false;
            send(station ? 'deleteStation' : 'deleteBMA', { id: s.id }, 'Gelöscht.');
        }));
        foot.append(button('Schließen', 'fc-btn', () => guard('close', close)));
    }

    function render() { renderList(); renderForm(); }

    function create() {
        guard('new', () => {
            edit(null);
            render();
            form.querySelector('input').focus();
        });
    }

    // -----------------------------------------------------------------------
    // Auswahl der Modelle
    // -----------------------------------------------------------------------
    function suggestions(kind) { return kind === 'npc' ? s.npcs : s.objects; }

    // Die lange Liste erst laden, wenn sie gebraucht wird, und nur anbieten, was es im Spiel gibt
    function loadModels() {
        if (s.models) return;
        s.models = { npc: [], object: [] };
        const script = el('script');
        script.src = 'models.js';
        script.onload = async () => {
            s.models = window.fireModels;
            updatePicker();
            try {
                const own = kind => suggestions(kind).map(m => m.model);
                s.missing = new Set(array(await call('creatorModels', { npc: [...own('npc'), ...s.models.npc], object: [...own('object'), ...s.models.object] })));
                if (s.missing.size) updatePicker();
            } catch { /* dann bleibt die Liste ungeprüft, das Spiel prüft beim Hinstellen noch einmal */ }
        };
        document.head.append(script);
    }

    function openPicker(kind) {
        s.modelKind = kind;
        pickerTitle.textContent = kind === 'npc' ? 'NPC auswählen' : 'Prop auswählen';
        search.placeholder = kind === 'npc' ? 'Suchen, z. B. fireman, cop oder ein eigenes Modell' : 'Suchen, z. B. locker, hose, table oder ein eigenes Modell';
        search.value = '';
        picker.classList.add('is-open');
        loadModels();
        updatePicker();
        search.focus();
    }

    function updatePicker() {
        const kind = s.modelKind, query = lower(search.value).trim(), words = query.split(/\s+/);
        const hit = text => words.every(w => lower(text).includes(w));
        const found = [], used = new Set();
        for (const m of suggestions(kind)) {
            used.add(m.model);
            if (!s.missing.has(m.model) && hit(`${m.model} ${m.label} ${m.group || ''}`)) found.push({ model: m.model, label: m.label, group: m.group || 'Vorschläge' });
        }
        for (const model of s.models[kind]) if (!used.has(model) && !s.missing.has(model) && hit(model)) found.push({ model, group: kind === 'npc' ? 'Alle NPCs' : 'Alle Props' });
        // Eigene Addon-Modelle stehen in keiner Liste
        if (query.length > 2 && /^[\w.-]+$/.test(query) && !found.some(m => m.model === query)) found.push({ model: query, label: 'Eigenes Modell', group: 'Eigenes Modell' });
        s.matches = found;
        s.drawn = 0;
        grid.replaceChildren();
        grid.scrollTop = 0;
        if (!found.length) grid.append(el('p', 'fc-hint', 'Kein Modell gefunden.'));
        drawModels();
    }

    function drawModels() {
        const end = Math.min(s.drawn + CHUNK, s.matches.length);
        for (let i = s.drawn; i < end; i++) {
            const m = s.matches[i];
            if (!i || m.group !== s.matches[i - 1].group) grid.append(el('h4', null, m.group));
            const card = button(null, 'fc-pick', () => {
                const start = Math.max(0, i - 200);
                picker.classList.remove('is-open');
                place(s.modelKind, { models: s.matches.slice(start, i + 200).map(x => x.model), index: i - start + 1 });
            });
            card.append(el('b', null, m.label || m.model));
            if (m.label) card.append(el('small', null, m.model));
            grid.append(card);
        }
        s.drawn = end;
    }

    // -----------------------------------------------------------------------
    // Aufbau
    // -----------------------------------------------------------------------
    function build() {
        if (root) return;
        tabs = el('div', 'fc-tabs fc-two');
        list = el('div', 'fc-list');
        form = el('div', 'fc-form');
        foot = el('div', 'fc-foot');
        msg = el('div', 'fc-msg');
        msg.setAttribute('role', 'status');
        previewButton = button('', 'fc-btn', () => {
            s.preview = !s.preview;
            call('creatorPreview', { on: s.preview }).catch(() => {});
            renderList();
        });
        const side = el('aside', 'fc-side', [el('h2', null, 'Feuerwachen'), tabs, list, previewButton, button('Neu erstellen', 'fc-btn is-primary', create)]);

        pickerTitle = el('h3');
        search = input('text', '', updatePicker);
        grid = el('div', 'fc-grid');
        grid.addEventListener('scroll', () => { if (s.drawn < s.matches.length && grid.scrollTop + grid.clientHeight > grid.scrollHeight - 400) drawModels(); });
        picker = el('div', 'fc-picker', [
            el('header', null, [pickerTitle, search, button('Abbrechen', 'fc-btn', () => picker.classList.remove('is-open'))]),
            el('p', 'fc-hint', 'Klick auf einen Namen, dann siehst du das Modell direkt im Spiel. Mit ← → blätterst du dort durch die Liste weiter.'),
            grid,
        ]);
        root = el('div', 'fc', el('div', 'fc-panel', [side, el('main', 'fc-main', [form, foot]), picker]));
        document.body.append(root);
    }

    function open(d) {
        build();
        for (const key of ['kinds', 'groups', 'npcs', 'objects', 'poses']) s[key] = array(d[key]);
        Object.assign(s, { open: true, busy: false, data: d.data || EMPTY, defaultGroup: d.defaultGroup, preview: d.preview === true });
        // Zuletzt bearbeitete Wache wieder zeigen, bei nur einer gleich diese
        const entry = current() || (entries().length === 1 ? entries()[0] : null);
        s.id = s.draft = null;
        s.dirty = false;
        if (entry) edit(entry);
        picker.classList.remove('is-open');
        root.classList.add('is-open');
        render();
    }

    window.addEventListener('message', ({ data: d }) => {
        if (d?.type !== 'creator') return;
        if (d.open) return open(d);
        if (!root || !s.open) return;
        if (d.visible !== undefined) root.classList.toggle('is-open', d.visible);
        if (d.placed === false) s.busy = false;
        else if (d.placed) apply(d.placed, s.placedText, s.tab === 'station');
    });

    window.addEventListener('keydown', e => {
        if (!s.open || e.key !== 'Escape' || !root.classList.contains('is-open')) return;
        e.preventDefault();
        if (picker.classList.contains('is-open')) picker.classList.remove('is-open');
        else guard('close', close);
    });
})();
