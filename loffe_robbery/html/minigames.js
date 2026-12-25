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

    function counters(entries) {
        $('gameCounters').replaceChildren(...entries.map(([label, value]) =>
            element('span', {}, label, element('b', { textContent: value }))));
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

    /* Dietrich: Maus dreht den Dietrich, gedrückte Maustaste dreht das Schloss.
       Je näher am richtigen Winkel, desto weiter lässt es sich drehen. */
    function lockpick(rules) {
        let pickAngle = 0, turn = 0, stress = 0, stage = 0, picks = rules.picks;
        let holding = false, mustRelease = false, last = performance.now(), frame;
        let target = randomTarget();

        function randomTarget() { return Math.random() * 150 - 75; }

        const plug = svg('g', {},
            svg('circle', { cx: 155, cy: 155, r: 74, fill: '#d6aa54' }),
            svg('circle', { cx: 155, cy: 155, r: 66, fill: 'none', stroke: '#a37d35', 'stroke-width': 2 }),
            svg('path', { d: 'M155 116a17 17 0 0 1 9 31l5 44h-28l5-44a17 17 0 0 1 9-31z', fill: '#171a19' }),
            svg('path', { d: 'M151 186h8v40l34 34-6 6-36-37z', fill: '#a9bbb0' }));
        const pick = svg('path', { d: 'M152.5 158l1-104-4-9 5-3 5 12-1 104z', fill: '#efe8d4' });
        const root = svg('svg', { viewBox: '0 0 310 310' },
            svg('circle', { cx: 155, cy: 155, r: 104, fill: '#171a19' }),
            svg('path', { d: 'M37 155a118 118 0 0 1 236 0', fill: 'none', stroke: '#31493f', 'stroke-width': 3 }),
            plug, pick);
        $('stage').replaceChildren(root);

        const show = () => counters([[texts.ui_pins, `${stage}/${rules.stages}`], [texts.ui_picks, picks]]);
        $('gameStep').textContent = '';
        $('gameHelp').textContent = texts.ui_lockpick_help;
        show();

        const move = (event) => {
            const box = root.getBoundingClientRect();
            const x = event.clientX - (box.left + box.width / 2);
            const y = box.top + box.height / 2 - event.clientY;
            if (turn > 1) return; // unter Spannung sitzt der Dietrich fest
            const angle = Math.atan2(x, Math.max(y, 0)) * 180 / Math.PI;
            pickAngle = Math.max(-90, Math.min(90, angle || 0));
        };
        const down = (event) => { if (event.button === 0) holding = true; };
        const up = (event) => { if (event.button === 0) { holding = false; mustRelease = false; } };

        const loop = (now) => {
            const dt = Math.min(0.05, (now - last) / 1000);
            last = now;
            if (!game.done) {
                const off = Math.max(0, Math.abs(pickAngle - target) - rules.tolerance);
                const limit = 90 * Math.max(0.04, 1 - off / 55);
                let shake = 0;

                if (holding && !mustRelease) {
                    turn = Math.min(limit, turn + 190 * dt);
                    if (turn >= 90) {
                        stage++;
                        target = randomTarget();
                        mustRelease = true;
                        stress = 0;
                        sound.clunk();
                        replay(plug, 'flash');
                        show();
                        if (stage >= rules.stages) finish(true);
                    } else if (turn >= limit) {
                        stress += dt;
                        shake = Math.sin(now / 12) * 2.5;
                        if (stress > 0.6) {
                            stress = 0;
                            picks--;
                            mustRelease = true;
                            sound.snap();
                            wrong();
                            show();
                            if (picks <= 0) finish(false);
                        }
                    }
                } else {
                    turn = Math.max(0, turn - 420 * dt);
                    stress = Math.max(0, stress - dt * 0.5);
                }
                plug.setAttribute('transform', `rotate(${turn + shake} 155 155)`);
                pick.setAttribute('transform', `rotate(${pickAngle + shake} 155 155)`);
                pick.style.opacity = mustRelease && stage < rules.stages ? 0.35 : 1;
            }
            frame = requestAnimationFrame(loop);
        };

        window.addEventListener('mousemove', move);
        window.addEventListener('mousedown', down);
        window.addEventListener('mouseup', up);
        frame = requestAnimationFrame(loop);

        return {
            stop() {
                cancelAnimationFrame(frame);
                window.removeEventListener('mousemove', move);
                window.removeEventListener('mousedown', down);
                window.removeEventListener('mouseup', up);
            }
        };
    }

    /* Zahlenrad: abwechselnd rechts und links bis zum Klacken drehen, Richtungswechsel bestätigt die Zahl.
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
                x1: 155, x2: 155, y1: 30, y2: major ? 46 : i % 5 === 0 ? 41 : 37,
                stroke: '#efe8d4', 'stroke-width': major ? 2.4 : 1.2, transform: angle
            }));
            if (major) {
                const label = svg('text', { x: 155, y: 66, 'text-anchor': 'middle', 'font-size': 20, transform: angle });
                label.textContent = i;
                marks.append(label);
            }
        }
        const grip = svg('g');
        for (let i = 0; i < 24; i++) {
            grip.append(svg('rect', { x: 151, y: 88, width: 8, height: 12, rx: 2, fill: '#a37d35', transform: `rotate(${i * 15} 155 155)` }));
        }
        const wheel = svg('g', { class: 'dialWheel' },
            svg('circle', { cx: 155, cy: 155, r: 130, fill: '#171a19' }), marks, grip,
            svg('circle', { cx: 155, cy: 155, r: 60, fill: '#d6aa54' }),
            svg('circle', { cx: 155, cy: 155, r: 44, fill: 'none', stroke: '#a37d35', 'stroke-width': 2 }));
        const marker = svg('path', { d: 'M155 27l-10-19h20z', fill: '#d6aa54' });
        const root = svg('svg', { viewBox: '0 0 310 310' },
            svg('circle', { cx: 155, cy: 155, r: 140, fill: '#31493f' }), wheel, marker);
        $('stage').replaceChildren(root);

        $('gameHelp').textContent = `${texts.ui_dial_help} ${texts.ui_dial_last}`;
        $('handle').textContent = texts.ui_dial_handle;
        $('handle').hidden = false;

        function show() {
            $('gameStep').textContent = direction() === 1 ? texts.ui_dial_right : texts.ui_dial_left;
            const solved = code.map((n, i) => (i < step ? n : '?')).join('  ');
            counters([[texts.ui_dial_title, solved], [texts.ui_mistakes, attempts]]);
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

        let shown = 0; // angezeigte, stufenlose Stellung des Rads
        function rotate(amount) {
            if (game.done) return;
            shown += amount;
            while (!game.done && Math.round(shown) !== position) notch(Math.sign(Math.round(shown) - position));
            wheel.setAttribute('transform', `rotate(${shown * 3.6} 155 155)`);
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

        const pull = () => {
            if (game.done) return;
            if (isLast() && difference(numberAt(position), code[step]) <= rules.tolerance) finish(true);
            else fail();
        };

        wheel.addEventListener('mousedown', down);
        window.addEventListener('mousemove', move);
        window.addEventListener('mouseup', up);
        window.addEventListener('wheel', scroll);
        $('handle').onclick = pull;
        show();

        return {
            stop() {
                window.removeEventListener('mousemove', move);
                window.removeEventListener('mouseup', up);
                window.removeEventListener('wheel', scroll);
                $('handle').hidden = true;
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
            $('gameTitle').textContent = data.method === 'dial' ? texts.ui_dial_title : texts.ui_lockpick_title;
            $('gameCancel').textContent = texts.ui_cancel;
            $('minigame').hidden = false;
            game = data.method === 'dial' ? dial(data.rules) : lockpick(data.rules);
        } else if (data.action === 'closeMinigame') {
            close();
        }
    });
})();
