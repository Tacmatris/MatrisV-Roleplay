// Oberfläche vom /stationcreator, aufgebaut wie der /invcreator. Gegenstück: client/creator.lua.
// Vom Spiel: { type: 'creator', open | visible | placed }. Ans Spiel: creatorSend, creatorPlace, creatorModels, creatorVehicles, creatorTeleport, creatorPreview, creatorClose.
// Jede Änderung geht sofort an den Server, geprüft wird alles dort.
(() => {
    'use strict';

    const CHUNK = 240;       // so viele Modelle werden pro Scroll-Schritt gezeichnet
    const TYPES = { npc: 'NPC', object: 'Prop', vehicle: 'Fahrzeug', world: 'Vorhandenes Prop', point: 'Punkt' };
    const EMPTY = { stations: [], bma: [], vehicles: [] };
    // Die Reiter links: Name, wo die Einträge stehen, was im leeren Fenster steht, die Tasten zum Anlegen und Löschen
    const TABS = {
        station: { label: 'Wachen', key: 'stations', empty: 'Wähle links eine Wache aus oder leg eine neue an.', add: 'Neue Wache', remove: 'Wache löschen', action: 'deleteStation' },
        vehicle: { label: 'Fahrzeuge', key: 'vehicles', empty: 'Wähle links ein Fahrzeug aus oder nimm ein neues in die Liste auf. Sie gilt für alle Garagen.', add: 'Neues Fahrzeug', remove: 'Fahrzeug löschen', action: 'deleteVehicle' },
        bma: { label: 'Brandmelder', key: 'bma', empty: 'Wähle links eine Brandmeldeanlage aus oder leg eine neue an.', add: 'Neue Anlage', remove: 'Anlage löschen', action: 'deleteBMA' },
    };

    const s = {
        open: false, tab: 'station', id: null, draft: null, dirty: false, busy: false, discard: null, zone: 'garages', data: EMPTY,
        kinds: [], groups: [], npcs: [], objects: [], poses: [], jobs: [], trucks: {}, preview: false, unit: null, job: null,
        models: null, cars: null, missing: new Set(), modelKind: 'object', picked: null, matches: [], drawn: 0,
    };
    let root, tabs, list, form, foot, msg, previewButton, picker, pickerTitle, pickerHint, search, grid;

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
    const entries = () => array(s.data[TABS[s.tab].key]);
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
        if (s.tab === 'station') s.draft = { label: entry?.label || '', group: entry?.group || s.defaultGroup };
        else if (s.tab === 'bma') s.draft = { label: entry?.label || '', radius: entry?.radius || 25 };
        else {
            const tank = entry?.truck || s.trucks[entry?.model];
            s.draft = {
                model: entry?.model || '', label: entry?.label || '', price: entry?.price || 0, grade: entry?.grade || 0, livery: entry?.livery ?? NaN,
                pump: !!tank, water: tank?.water ?? 2000, foam: tank?.foam ?? 200,
            };
        }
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
        if (s.tab === 'vehicle') {
            if (!s.draft.model) return 'Bitte zuerst ein Modell auswählen.';
            if (!(s.draft.price >= 0 && s.draft.grade >= 0)) return 'Preis und Rang dürfen nicht leer oder negativ sein.';
            if (s.draft.pump && !(s.draft.water >= 100 && s.draft.water <= 50000 && s.draft.foam >= 0 && s.draft.foam <= 20000)) return 'Wasser: 100 bis 50.000 Liter, Schaummittel: 0 bis 20.000 Liter.';
        }
        return null;
    }

    function saveDraft(options) {
        const problem = checkDraft();
        if (problem) return message(problem, 'error');
        if (s.tab === 'bma') return send('saveBMA', { id: s.id, label: s.draft.label, radius: s.draft.radius }, 'Gespeichert.');
        if (s.tab === 'vehicle') {
            const d = s.draft;
            return send('saveVehicle', {
                id: s.id, model: d.model, label: d.label, price: d.price, grade: d.grade, livery: Number.isFinite(d.livery) ? d.livery : undefined,
                truck: d.pump ? { water: d.water, foam: d.foam } : undefined,
            }, s.id ? 'Gespeichert.' : 'Fahrzeug ist in der Liste.');
        }
        if (s.id) return send('editStation', { id: s.id, label: s.draft.label, group: s.draft.group }, 'Gespeichert.', options);
        send('addStation', { label: s.draft.label, group: s.draft.group }, 'Wache angelegt. Als Nächstes: Garage einrichten.', { here: true });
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
        if (kind === 'vehicle') return place('vehicle', { slot, models: [p.look.model], index: 1, heading: p.h });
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
    // Links: Wachen, Fahrzeuge und Anlagen
    // -----------------------------------------------------------------------
    function renderList() {
        tabs.replaceChildren(...Object.entries(TABS).map(([key, tab]) =>
            button(`${tab.label} (${array(s.data[tab.key]).length})`, 'fc-tab' + (s.tab === key ? ' is-active' : ''), () => {
                if (s.tab === key) return;
                guard('tab', () => openTab(key));
            })));
        list.replaceChildren(...entries().map(entry => {
            const info = s.tab === 'vehicle' ? `${entry.model} · ${entry.price ? money(entry.price) : 'kostenlos'} · ab Rang ${entry.grade}` : s.tab === 'station' ? `${s.groups.find(g => g.key === entry.group)?.label || ''} · ${s.kinds.reduce((n, k) => n + array(entry[k.key]).length, 0)} Punkte` : `${entry.radius} m Umkreis`;
            const node = button(null, 'fc-entry' + (entry.id === s.id ? ' is-active' : ''), () => {
                if (entry.id !== s.id) guard('entry' + entry.id, () => { edit(entry); render(); });
            });
            node.append(el('b', null, entry.label), el('span', null, info));
            return node;
        }));
        previewButton.textContent = s.preview ? 'Punkte im Spiel ausblenden' : 'Punkte im Spiel einblenden';
    }

    function openTab(key, entry) {
        s.tab = key;
        s.id = s.draft = null;
        s.dirty = false;
        if (entry) edit(entry);
        render();
    }

    const money = n => Number(n).toLocaleString('de-DE') + ' $';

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

    // Ein Fahrzeug der Liste
    function vehicleForm(entry) {
        const d = s.draft, known = s.trucks[d.model];
        const pump = select([['', 'Nein'], ['1', 'Ja, mit Pumpe und Abgängen']], d.pump ? '1' : '', v => { touch('pump', !!v); renderForm(true); });
        pump.disabled = !!known;
        return el('section', 'fc-section', [
            el('h3', null, 'Fahrzeug'),
            el('div', 'fc-row', [
                el('div', 'fc-field', [el('span', null, 'Modell'), el('div', 'fc-model', [el('b', null, d.model || 'Noch keins ausgewählt'), button(d.model ? 'Anderes Modell' : 'Modell auswählen', 'fc-btn', () => pickVehicle())])]),
                field('Name', input('text', d.label, v => touch('label', v), { maxLength: 60, placeholder: 'z. B. HLF 20' })),
            ]),
            el('div', 'fc-row', [
                field(s.data.units ? 'Kaufpreis in $ (Fraktionskasse)' : 'Kaufpreis in $ (Fuhrpark ist aus)', input('number', d.price, v => touch('price', v), { min: 0 })),
                field('Fahren ab Rang', input('number', d.grade, v => touch('grade', v), { min: 0 })),
                field('Lackierung (Livery-Nummer, leer = Standard)', input('number', Number.isFinite(d.livery) ? d.livery : '', v => touch('livery', v), { min: 0 })),
            ]),
            el('div', 'fc-row', [
                field('Löschfahrzeug', pump),
                d.pump && field('Wasser in Litern', input('number', d.water, v => touch('water', v), { min: 100, max: 50000 })),
                d.pump && field('Schaummittel in Litern', input('number', d.foam, v => touch('foam', v), { min: 0, max: 20000 })),
            ]),
            el('p', 'fc-hint', known ? 'Dieses Modell steht als Löschfahrzeug in der config.lua, dort sind auch Abgänge und Drehleiter eingestellt.' : 'Bei einem Löschfahrzeug sitzen Pumpe und Schlauchabgänge am Heck.'),
            el('div', 'fc-row', [
                button('Speichern', 'fc-btn is-primary', () => saveDraft()),
                entry && array(s.data.stations).length > 0 && button('Weiter zur Garage', 'fc-btn', () => guard('garage', () => {
                    s.zone = 'garages';
                    s.unit = entry.id;
                    openTab('station', s.data.stations.find(x => x.id === s.lastStation) || s.data.stations[0]);
                })),
            ]),
            el('p', 'fc-hint', s.data.units ? 'Die Leitung kauft Fahrzeuge aus dieser Liste an der Garage. Unter Wachen, Garagen kannst du sie auch direkt und ohne Bezahlung hineinstellen.'
                : 'Jedes Fahrzeug aus dieser Liste steht in jeder Garage sofort bereit.'),
        ]);
    }

    // Was in der Garage dieser Wache steht. Ohne Fuhrpark ist es überall die ganze Liste.
    function garageUnits(station) {
        const cars = array(s.data.vehicles), box = [el('h4', null, 'Fahrzeuge in dieser Garage')];
        const toList = button('Fahrzeugliste bearbeiten', 'fc-btn', () => guard('list', () => openTab('vehicle')));
        if (!s.data.units) {
            box.push(el('p', 'fc-hint', cars.length ? `Alle ${cars.length} Fahrzeuge aus der Liste stehen hier bereit: ${cars.map(v => v.label).join(', ')}` : 'Die Fahrzeugliste ist leer.'), el('div', 'fc-row', [toList]));
            return box;
        }
        if (!cars.some(v => v.id === s.unit)) s.unit = cars[0]?.id;
        if (!s.jobs.includes(s.job)) s.job = s.jobs[0];
        const row = el('div', 'fc-row');
        if (cars.length) {
            const car = select(cars.map(v => [v.id, `${v.label} (${v.model})`]), s.unit, v => { s.unit = v; });
            car.setAttribute('aria-label', 'Fahrzeug');
            row.append(car);
            if (s.jobs.length > 1) {
                const job = select(s.jobs.map(j => [j, 'Job ' + j]), s.job, v => { s.job = v; });
                job.setAttribute('aria-label', 'Job');
                row.append(job);
            }
            row.append(button('Fahrzeug einsetzen', 'fc-btn', () => send('addUnit', { id: station.id, vehicle: s.unit, job: s.job }, 'Fahrzeug steht in der Garage.', { keepDraft: true })));
        }
        row.append(toList);
        row.classList.add('fc-inline');
        // Fahrzeuge einer gelöschten Wache tauchen überall auf
        const here = array(s.data.units).filter(u => u.station === station.id || !array(s.data.stations).some(x => x.id === u.station));
        box.push(row, here.length ? el('div', 'fc-lines', here.map(u => {
            const line = el('div', 'fc-line', [el('div', 'fc-spot', [
                el('b', null, `${u.label}, ${u.plate}`),
                el('small', null, `${u.model}  |  ab Rang ${u.grade}${s.jobs.length > 1 ? '  |  Job ' + u.job : ''}${u.out ? '  |  unterwegs' : ''}`),
            ])]);
            const remove = danger('Entfernen', 'fc-btn is-small is-danger', () => send('deleteUnit', { unit: u.id }, 'Fahrzeug entfernt.', { keepDraft: true }));
            remove.disabled = u.out;
            line.append(remove);
            return line;
        })) : el('p', 'fc-hint', 'Hier steht noch kein Fahrzeug.'));
        return box;
    }

    // Garage und Ausparkpunkte gehören zusammen: was fehlt, steht oben
    function garageSetup(station) {
        const garages = array(station.garages).length, spawns = array(station.spawnPoints).length;
        if (!garages) return [
            el('p', 'fc-todo', 'Diese Wache hat noch keine Garage. Du setzt zuerst den Punkt, an dem man sie öffnet, und danach die Stellen, an denen die Fahrzeuge erscheinen.'),
            el('div', 'fc-row', [button('Garage einrichten', 'fc-btn is-primary', () => place('point', { spawns: true }))]),
        ];
        return [
            !spawns && el('p', 'fc-todo', 'Es fehlt noch ein Ausparkpunkt. Ohne ihn kommt kein Fahrzeug heraus.'),
            el('div', 'fc-row', [button(spawns ? `Weitere Ausparkpunkte setzen (${spawns} vorhanden)` : 'Ausparkpunkte setzen', spawns ? 'fc-btn' : 'fc-btn is-primary', () => place(undefined, { spawns: true }))]),
        ];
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
        if (zone.pick === 'vehicle') add.push(button('Eine Stelle setzen', 'fc-btn', () => place('point')), button('Mehrere nacheinander setzen', 'fc-btn', () => place(undefined, { spawns: true })));
        else {
            add.push(button('NPC hinstellen', 'fc-btn', () => openPicker('npc')), button('Neues Prop hinstellen', 'fc-btn', () => openPicker('object')));
            if (zone.pick === 'decor') add.push(button('Fahrzeug hinstellen', 'fc-btn', () => openPicker('vehicle')), button('Aus der Umgebung kopieren', 'fc-btn', () => place('world')));
            else add.push(button('Prop in der Umgebung wählen', 'fc-btn', () => place('world')), button('Nur einen Punkt setzen', 'fc-btn', () => place('point')));
        }
        return el('section', 'fc-section', [
            el('h3', null, 'Zonen'), chips, el('p', 'fc-hint', zone.hint), ...(zone.key === 'garages' ? garageSetup(station) : []), el('div', 'fc-row', add),
            points.length ? el('div', 'fc-lines', points.map((p, i) => line(zone, p, i + 1))) : el('p', 'fc-hint', 'Hier ist noch nichts eingerichtet.'),
            ...(zone.key === 'garages' ? garageUnits(station) : []),
        ]);
    }

    function line(zone, p, slot) {
        const look = p.look;
        const type = look?.kind === 'world' && !look.model ? 'point' : look?.kind || 'point';
        const label = look?.model && (type === 'vehicle' ? s.cars || [] : suggestions(type === 'npc' ? 'npc' : 'object')).find(m => m.model === look.model)?.label;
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

    function renderForm(keepMessage) {
        const scroll = form.scrollTop, station = s.tab === 'station', tab = TABS[s.tab];
        foot.replaceChildren(msg);
        if (!keepMessage) message('');
        if (!s.draft) {
            form.replaceChildren(el('div', 'fc-empty', [
                el('p', null, tab.empty),
                button(tab.add, 'fc-btn is-primary', create),
            ]));
            foot.append(button('Schließen', 'fc-btn', () => guard('close', close)));
            return;
        }
        const entry = current();
        if (station && entry) s.lastStation = entry.id;
        form.replaceChildren(...(s.tab === 'vehicle' ? [vehicleForm(entry)] : [basics(entry), ...(station ? entry ? [zones(entry)] : [] : [panelPlace(entry)])]));
        form.scrollTop = scroll;
        if (entry) foot.append(danger(tab.remove, 'fc-btn is-danger', () => {
            s.dirty = false;
            send(tab.action, { id: s.id }, 'Gelöscht.');
        }));
        foot.append(button('Schließen', 'fc-btn', () => guard('close', close)));
    }

    function render() { renderList(); renderForm(); }

    function create() {
        guard('new', () => {
            edit(null);
            render();
            if (s.tab === 'vehicle') pickVehicle();
            else form.querySelector('input').focus();
        });
    }

    // -----------------------------------------------------------------------
    // Auswahl der Modelle
    // -----------------------------------------------------------------------
    function suggestions(kind) { return kind === 'npc' ? s.npcs : kind === 'vehicle' ? s.cars || [] : s.objects; }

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

    // Fahrzeuge meldet das Spiel selbst, da sind auch die eigenen dabei
    async function loadCars() {
        if (s.cars) return;
        try {
            s.cars = array(await call('creatorVehicles'));
            if (picker.classList.contains('is-open') && s.modelKind === 'vehicle') updatePicker();
        } catch { s.cars = null; }
    }

    // Modell für die Fahrzeugliste, hier wird nichts hingestellt
    function pickVehicle() {
        openPicker('vehicle', m => {
            const tank = s.trucks[m.model], label = s.draft.label.trim();
            // Einen selbst geschriebenen Namen behalten
            if (!label || label === s.autoLabel) s.draft.label = s.autoLabel = m.group === 'Eigenes Modell' ? m.model : m.label || m.model;
            Object.assign(s.draft, { model: m.model, livery: NaN, pump: !!tank }, tank);
            s.dirty = true;
            renderForm();
        });
    }

    function openPicker(kind, picked) {
        s.modelKind = kind;
        s.picked = picked || null;
        pickerTitle.textContent = kind === 'npc' ? 'NPC auswählen' : kind === 'vehicle' ? 'Fahrzeug auswählen' : 'Prop auswählen';
        pickerHint.textContent = picked ? 'Hier stehen alle Fahrzeuge vom Server, auch eure eigenen. Klick auf eins, danach stellst du Name, Preis und Rang ein.'
            : 'Klick auf einen Namen, dann siehst du das Modell direkt im Spiel. Mit ← → blätterst du dort durch die Liste weiter.';
        search.placeholder = kind === 'vehicle' ? 'Suchen, z. B. fire, ambulance oder ein eigenes Modell' : kind === 'npc' ? 'Suchen, z. B. fireman, cop oder ein eigenes Modell' : 'Suchen, z. B. locker, hose, table oder ein eigenes Modell';
        search.value = '';
        picker.classList.add('is-open');
        if (kind === 'vehicle') loadCars();
        else loadModels();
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
        for (const model of s.models?.[kind] || []) if (!used.has(model) && !s.missing.has(model) && hit(model)) found.push({ model, group: kind === 'npc' ? 'Alle NPCs' : 'Alle Props' });
        // Eigene Addon-Modelle stehen in keiner Liste
        if (query.length > 2 && /^[\w.-]+$/.test(query) && !found.some(m => m.model === query)) found.push({ model: query, label: 'Eigenes Modell', group: 'Eigenes Modell' });
        s.matches = found;
        s.drawn = 0;
        grid.replaceChildren();
        grid.scrollTop = 0;
        if (!found.length) grid.append(el('p', 'fc-hint', kind === 'vehicle' && !s.cars ? 'Fahrzeuge werden geladen …' : 'Kein Modell gefunden.'));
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
                if (s.picked) return s.picked(m);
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
        tabs = el('div', 'fc-tabs');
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
            pickerHint = el('p', 'fc-hint'),
            grid,
        ]);
        root = el('div', 'fc', el('div', 'fc-panel', [side, el('main', 'fc-main', [form, foot]), picker]));
        document.body.append(root);
    }

    function open(d) {
        build();
        for (const key of ['kinds', 'groups', 'npcs', 'objects', 'poses', 'jobs']) s[key] = array(d[key]);
        Object.assign(s, { open: true, busy: false, data: d.data || EMPTY, trucks: d.trucks || {}, defaultGroup: d.defaultGroup, preview: d.preview === true });
        // Zuletzt bearbeitete Wache wieder zeigen, bei nur einer gleich diese
        if (s.tab !== 'station' && !current()) s.tab = 'station';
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
