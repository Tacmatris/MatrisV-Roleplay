(() => {
    let game = null; // { stop, done } des laufenden Minispiels
    let texts = {};
    let mistakes = 0;

    // Geräusche werden direkt erzeugt, es werden keine Sounddateien gebraucht
    const sound = (() => {
        let context;
        const play = (duration, volume, fill) => {
            context = context || new AudioContext();
            const length = Math.floor(context.sampleRate * duration);
            const buffer = context.createBuffer(1, length, context.sampleRate);
            const samples = buffer.getChannelData(0);
            for (let i = 0; i < length; i++) samples[i] = fill(i / context.sampleRate) * (1 - i / length) ** 3 * volume;
            const source = context.createBufferSource();
            source.buffer = buffer;
            source.connect(context.destination);
            source.start();
        };
        const noise = () => Math.random() * 2 - 1;
        const tone = (hz) => (t) => Math.sin(2 * Math.PI * hz * t);
        return {
            tick: () => play(0.012, 0.12, noise),
            clunk: () => play(0.13, 0.6, (t) => tone(95)(t) + noise() * 0.25),
            snap: () => play(0.09, 0.35, (t) => noise() * 0.7 + tone(1900)(t) * 0.4),
            wrong: () => play(0.22, 0.35, tone(140)),
            open: () => play(0.5, 0.6, (t) => tone(70)(t) + tone(210)(t) * 0.4 + noise() * 0.1)
        };
    })();

    function svg(tag, attributes = {}, ...children) {
        const node = document.createElementNS('http://www.w3.org/2000/svg', tag);
        for (const [key, value] of Object.entries(attributes)) node.setAttribute(key, value);
        node.append(...children);
        return node;
    }

    function replay(node, className) {
        node.classList.remove(className);
        void node.getBoundingClientRect();
        node.classList.add(className);
    }

    function status(text, detail) {
        $('gameText').textContent = text;
        $('gameDetail').textContent = detail;
    }

    function finish(success) {
        if (!game || game.done) return;
        game.done = true;
        const current = game;
        if (success) {
            sound.open();
            $('minigame').classList.add('open');
        }
        setTimeout(() => {
            if (game === current) post('minigameResult', { success, mistakes });
        }, success ? 700 : 400);
    }

    function close() {
        if (game) game.stop();
        game = null;
        $('minigame').hidden = true;
        $('minigame').classList.remove('open', 'wrong');
        $('stage').replaceChildren();
    }

    function wrong() {
        mistakes++;
        replay($('minigame'), 'wrong');
    }

    /* Dietrich: Maus seitlich wählt den Stift, Maus hoch hebt ihn an. Auf der richtigen Höhe zittert er,
       ein Klick setzt ihn dann fest. Klick auf falscher Höhe bricht den Dietrich ab. */
    function lockpick(rules) {
        const LEFT = 477, SPACING = 37.5, REST = 148, TRAVEL = 30, OUTLINE = { stroke: '#111', 'stroke-width': 2 };
        const width = (rules.pins - 1) * SPACING + 38;
        const right = LEFT - 19 + width;
        let picks = rules.picks, tipX = LEFT, lift = 0, active = null, inside = false, last = performance.now(), frame;

        const pins = Array.from({ length: rules.pins }, (_, i) => ({
            x: LEFT + i * SPACING,
            target: 9 + Math.random() * (TRAVEL - 12),
            lift: 0,
            set: false,
            node: svg('rect', { x: LEFT + i * SPACING - 6, y: REST - 61, width: 12, height: 61, rx: 5, fill: '#c4c4c4', ...OUTLINE })
        }));

        const channels = pins.map((pin) => svg('path', {
            d: `M${pin.x - 9} 126V24a9 9 0 0 1 18 0V126z`, fill: '#858585', ...OUTLINE
        }));
        const pick = svg('g', {},
            svg('path', { d: 'M305 160L537 161Q549 160 550 149L555 147Q560 170 544 171L305 177z', fill: '#a9a9a9', ...OUTLINE }),
            svg('rect', { x: 15, y: 154, width: 297, height: 28, rx: 12, fill: '#9a9a9a', ...OUTLINE }),
            svg('circle', { cx: 31, cy: 168, r: 5, fill: '#333' }),
            svg('circle', { cx: 294, cy: 168, r: 5, fill: '#333' }));
        const root = svg('svg', { class: 'lock', viewBox: `-65 0 ${right + 95} 206` },
            svg('rect', { x: LEFT - 19, y: 94, width: width + 4, height: 89, fill: '#565656', ...OUTLINE }),
            svg('path', { d: `M${right + 4} 94h10l12 9v71l-12 9h-10z`, fill: '#8d8d8d', ...OUTLINE }),
            svg('rect', { x: LEFT - 19, y: 2, width, height: 93, fill: '#b2b2b2', ...OUTLINE }),
            svg('rect', { x: LEFT - 19, y: 95, width, height: 31, fill: '#3f3f3f', ...OUTLINE }),
            ...channels,
            pick,
            ...pins.map((pin) => pin.node),
            svg('rect', { x: LEFT - 19, y: 183, width, height: 20, fill: '#b2b2b2', ...OUTLINE }),
            svg('path', { d: `M${LEFT - 41} 71l22-15v147l-22-15z`, fill: '#b2b2b2', ...OUTLINE }));
        $('stage').replaceChildren(root);

        const show = () => status(texts.ui_lockpick_help, `${texts.ui_picks}: ${picks}`);
        show();

        const fits = (pin) => Math.abs(pin.lift - pin.target) <= rules.tolerance;

        const move = (event) => {
            if (game.done) return;
            const box = root.getBoundingClientRect();
            const scale = root.viewBox.baseVal.width / box.width;
            const x = (event.clientX - box.left) * scale - 65;
            const up = (box.top + REST / scale - event.clientY) * 0.25;

            // Ein angehobener Stift hält den Dietrich fest, bis man ihn wieder senkt
            if (!active || up < 3) {
                tipX = Math.max(LEFT - 14, Math.min(pins[pins.length - 1].x, x));
                active = pins.find((pin) => !pin.set && Math.abs(pin.x - tipX) <= 13) || null;
            }
            if (active) tipX = active.x;
            lift = Math.max(0, Math.min(active ? TRAVEL : 0, up));
            if (active) active.lift = lift;

            const now = !!active && fits(active);
            if (now && !inside) sound.tick();
            inside = now;
        };

        const down = (event) => {
            if (event.button !== 0 || game.done || !active || lift < 3) return;
            const pin = active;
            active = null;
            inside = false;
            lift = 0;
            if (fits(pin)) {
                pin.set = true;
                pin.lift = pin.target;
                pin.node.setAttribute('fill', '#0c8a26');
                sound.clunk();
                if (pins.every((other) => other.set)) finish(true);
            } else {
                picks--;
                sound.snap();
                wrong();
                show();
                if (picks <= 0) finish(false);
            }
        };

        const loop = (now) => {
            const dt = Math.min(0.05, (now - last) / 1000);
            last = now;
            for (const pin of pins) {
                if (!pin.set && pin !== active) pin.lift = Math.max(0, pin.lift - 160 * dt);
                const shake = pin === active && inside ? Math.sin(now / 14) * 1.1 : 0;
                pin.node.setAttribute('transform', `translate(${shake} ${-pin.lift})`);
            }
            pick.setAttribute('transform', `translate(${tipX - 553} ${-lift})`);
            frame = requestAnimationFrame(loop);
        };

        window.addEventListener('mousemove', move);
        window.addEventListener('mousedown', down);
        frame = requestAnimationFrame(loop);

        return {
            stop() {
                cancelAnimationFrame(frame);
                window.removeEventListener('mousemove', move);
                window.removeEventListener('mousedown', down);
            }
        };
    }

    /* Zahlenrad: abwechselnd rechts und links bis zum Klacken drehen. Der Richtungswechsel bestätigt die Zahl,
       bei der letzten reicht es, kurz stehen zu bleiben.
       position zählt Skalenstriche im Uhrzeigersinn, oben steht dann die Zahl -position mod 100. */
    function dial(rules) {
        const REVERSE = 3;  // so viele Striche zurück gelten als Richtungswechsel
        const MIN_TRAVEL = 5;
        const numberAt = (value) => ((-Math.round(value) % 100) + 100) % 100;
        const difference = (a, b) => { const d = Math.abs(a - b) % 100; return Math.min(d, 100 - d); };

        const code = [];
        while (code.length < rules.numbers) {
            const candidate = Math.floor(Math.random() * 100);
            if (difference(candidate, code.length ? code[code.length - 1] : 0) >= 12) code.push(candidate);
        }

        let position = 0, step = 0, start = 0, extreme = 0, attempts = rules.mistakes;
        const direction = () => (step % 2 === 0 ? 1 : -1);
        const isLast = () => step === code.length - 1;

        const marks = svg('g');
        for (let i = 0; i < 100; i++) {
            const major = i % 10 === 0;
            const angle = `rotate(${i * 3.6} 155 155)`;
            marks.append(svg('line', {
                x1: 155, x2: 155, y1: 30, y2: major ? 42 : i % 5 === 0 ? 39 : 35,
                stroke: '#1b1d1e', 'stroke-width': major ? 2.4 : 1.3, transform: angle
            }));
            if (major) {
                const label = svg('text', { x: 155, y: 60, 'text-anchor': 'middle', 'font-size': 18, transform: angle });
                label.textContent = i;
                marks.append(label);
            }
        }
        const rim = svg('circle', { cx: 155, cy: 155, r: 73, fill: 'none', stroke: '#6d777b', 'stroke-width': 3, 'stroke-dasharray': '2 3.73' });
        const wheel = svg('g', {}, marks, rim);
        const marker = svg('line', { x1: 155, x2: 155, y1: 9, y2: 25, stroke: '#fff', 'stroke-width': 3 });
        const gradient = (id, x2, stops) => svg('linearGradient', { id, x1: 0, y1: 0, x2, y2: 1 },
            ...stops.map(([offset, color]) => svg('stop', { offset, 'stop-color': color })));
        const root = svg('svg', { class: 'dial', viewBox: '0 0 310 310' },
            svg('defs', {},
                gradient('silver', 0.35, [[0, '#ffffff'], [0.4, '#dfe5e7'], [0.7, '#a9b4b8'], [1, '#e3e9eb']]),
                gradient('hub', 0.3, [[0, '#4a4d4f'], [0.6, '#1a1b1c'], [1, '#0c0d0d']])),
            svg('circle', { cx: 155, cy: 155, r: 153, fill: '#c9cfd1' }),
            svg('circle', { cx: 155, cy: 155, r: 148, fill: '#17191a' }),
            svg('circle', { cx: 155, cy: 155, r: 128, fill: 'url(#silver)' }),
            wheel,
            svg('circle', { cx: 155, cy: 155, r: 69, fill: 'url(#silver)', stroke: '#8b969a' }),
            svg('circle', { cx: 155, cy: 155, r: 60, fill: 'url(#hub)' }),
            marker);
        $('stage').replaceChildren(root);

        function show() {
            const solved = code.map((n, i) => (i < step ? n : '?')).join('  ');
            status(direction() === 1 ? texts.ui_dial_right : texts.ui_dial_left, `${solved}     ${texts.ui_mistakes}: ${attempts}`);
        }

        function fail() {
            attempts--;
            step = 0;
            start = extreme = position;
            sound.wrong();
            wrong();
            show();
            if (attempts <= 0) finish(false);
        }

        // Ein Skalenstrich in Richtung way (+1 rechts, -1 links)
        function notch(way) {
            position += way;
            const dir = direction();
            const travelled = dir * position;

            if (travelled > dir * extreme) {
                extreme = position;
                if (numberAt(position) === code[step] && dir * (position - start) >= MIN_TRAVEL) {
                    sound.clunk();
                    replay(marker, 'flash');
                    return;
                }
            } else if (dir * extreme - travelled >= REVERSE) {
                const turned = dir * (extreme - start) >= MIN_TRAVEL;
                if (!turned || isLast()) {
                    start = extreme = position;
                } else if (difference(numberAt(extreme), code[step]) <= rules.tolerance) {
                    step++;
                    start = extreme;
                    extreme = position;
                    show();
                } else {
                    fail();
                }
            }
            sound.tick();
        }

        // Nach jeder Bewegung neu starten: Steht das Rad auf der letzten Zahl still, geht der Tresor auf
        let hold;
        function checkLast() {
            clearTimeout(hold);
            const turned = direction() * (position - start) >= MIN_TRAVEL;
            if (isLast() && turned && difference(numberAt(position), code[step]) <= rules.tolerance) {
                hold = setTimeout(() => finish(true), 600);
            }
        }

        let shown = 0; // angezeigte, stufenlose Stellung des Rads
        function rotate(amount) {
            if (game.done) return;
            shown += amount;
            const before = position;
            while (!game.done && Math.round(shown) !== position) notch(Math.sign(Math.round(shown) - position));
            wheel.setAttribute('transform', `rotate(${shown * 3.6} 155 155)`);
            if (position !== before) checkLast();
        }

        let dragAngle = null;
        const angleOf = (event) => {
            const box = root.getBoundingClientRect();
            return Math.atan2(event.clientY - box.top - box.height / 2, event.clientX - box.left - box.width / 2) * 180 / Math.PI;
        };
        const down = (event) => { dragAngle = angleOf(event); };
        const move = (event) => {
            if (dragAngle === null) return;
            const angle = angleOf(event);
            const delta = ((angle - dragAngle + 540) % 360) - 180;
            dragAngle = angle;
            rotate(delta / 3.6);
        };
        const up = () => { dragAngle = null; };
        const scroll = (event) => { if (event.deltaY) rotate(event.deltaY > 0 ? 1 : -1); };

        root.addEventListener('mousedown', down);
        window.addEventListener('mousemove', move);
        window.addEventListener('mouseup', up);
        window.addEventListener('wheel', scroll);
        show();

        return {
            stop() {
                window.removeEventListener('mousemove', move);
                window.removeEventListener('mouseup', up);
                window.removeEventListener('wheel', scroll);
                clearTimeout(hold);
            }
        };
    }

    window.addEventListener('keydown', (event) => {
        if (event.key === 'Escape' && game) finish(false);
    });

    window.addEventListener('message', ({ data }) => {
        if (data.action === 'startMinigame') {
            close();
            texts = data.texts;
            mistakes = 0;
            $('gameCancel').textContent = texts.ui_cancel;
            $('minigame').hidden = false;
            game = data.method === 'dial' ? dial(data.rules) : lockpick(data.rules);
        } else if (data.action === 'closeMinigame') {
            close();
        }
    });
})();
