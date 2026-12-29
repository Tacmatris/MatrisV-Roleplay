// Anzeige und Geräusche. Alle Töne entstehen hier mit WebAudio, es gibt keine Sounddateien.
const $ = id => document.getElementById(id);

// ------------------------------------------------------------------ Anzeige
function showAir({ bar, full, warn }) {
    const panel = $('air');
    panel.hidden = bar == null;
    const low = bar != null && bar <= warn;
    whistle(low && bar > 0);
    if (bar == null) return;
    $('airBar').textContent = Math.round(bar);
    $('airArc').style.strokeDashoffset = 100 - Math.max(0, Math.min(1, bar / full)) * 100;
    panel.classList.toggle('warn', low);
    $('airState').textContent = bar <= 0 ? 'Flasche leer!' : low ? 'Rückzug!' : 'Atemluft';
}

function showHose(d) {
    const panel = $('hose');
    panel.hidden = !d;
    if (!d) return;
    $('bar').textContent = d.bar.toFixed(1).replace('.', ',') + ' bar';
    $('water').style.width = d.water * 100 + '%';
    $('foam').style.width = d.foam * 100 + '%';
    $('foamRow').hidden = d.foam <= 0;
    const problem = !d.on ? 'Pumpe steht' : d.water <= 0.001 ? 'Tank leer!' : d.bar < 1.5 ? 'Zu wenig Druck' : null;
    panel.classList.toggle('warn', problem !== null);
    $('hoseState').textContent = problem || (d.mode === 'spray' ? 'Sprühstrahl' : 'Vollstrahl') + (d.medium === 'foam' ? ', Schaum' : ', Wasser');
}

// Tafel der Atemschutzüberwachung. Namen kommen von Spielern, deshalb nur textContent.
const NOTES = { alarm: 'MAYDAY', pre: 'bewegt sich nicht', empty: 'Flasche leer', low: 'Rückzug nötig', lost: 'kein Funk' };

function el(className, text) {
    const node = document.createElement('div');
    node.className = className;
    if (text != null) node.textContent = text;
    return node;
}

function showBoard({ rows, full }) {
    $('board').hidden = !rows;
    if (!rows) return;
    // Der Server sortiert nach Dringlichkeit, der Rest steht im Menü
    const all = Object.values(rows), list = all.slice(0, 8).map(r => {
        const person = el('person ' + r.state), top = el('top'), track = el('track'), fill = el('fill'), info = el('info');
        top.append(el('who', r.name), el('pressure', r.bar + ' bar'));
        fill.style.width = Math.min(100, r.bar / full * 100) + '%';
        track.append(fill);
        const time = `noch ${r.left} min, seit ${r.used} min`;
        info.append(el('', [r.team, r.state === 'alarm' ? r.distance + ' m entfernt' : time].filter(Boolean).join(', ')), el('note', NOTES[r.state] || ''));
        person.append(top, track, info);
        return person;
    });
    if (all.length > 8) list.push(el('more', `und ${all.length - 8} weitere`));
    $('rows').replaceChildren(...(list.length ? list : [el('nobody', 'Niemand unter Atemschutz')]));
}

// ------------------------------------------------------------------ Töne
let ctx, master, noiseBuffer;
function audio() {
    if (!ctx) {
        ctx = new AudioContext();
        master = ctx.createGain();
        master.gain.value = 0.5;
        master.connect(ctx.destination);
        noiseBuffer = ctx.createBuffer(1, ctx.sampleRate * 2, ctx.sampleRate);
        const data = noiseBuffer.getChannelData(0);
        for (let i = 0; i < data.length; i++) data[i] = Math.random() * 2 - 1;
    }
    if (ctx.state === 'suspended') ctx.resume();
    return ctx;
}

function gain(value, target) {
    const g = ctx.createGain();
    g.gain.value = value;
    g.connect(target || master);
    return g;
}

// Ton mit Ein- und Ausklang
function tone(out, type, freq, start, length, level, decay) {
    const osc = ctx.createOscillator(), g = gain(0, out);
    osc.type = type;
    osc.frequency.value = freq;
    osc.connect(g);
    g.gain.setValueAtTime(0, start);
    g.gain.linearRampToValueAtTime(level, start + 0.01);
    if (decay) g.gain.exponentialRampToValueAtTime(0.001, start + length);
    else { g.gain.setValueAtTime(level, start + length - 0.03); g.gain.linearRampToValueAtTime(0, start + length); }
    osc.start(start);
    osc.stop(start + length + 0.05);
}

function noise(out, type, freq, q) {
    const src = ctx.createBufferSource(), filter = ctx.createBiquadFilter();
    src.buffer = noiseBuffer;
    src.loop = true;
    filter.type = type;
    filter.frequency.value = freq;
    filter.Q.value = q || 1;
    src.connect(filter).connect(out);
    return src;
}

function burst(out, type, freq, start, length, level, q) {
    const g = gain(0, out), src = noise(g, type, freq, q);
    g.gain.setValueAtTime(0, start);
    g.gain.linearRampToValueAtTime(level, start + 0.02);
    g.gain.exponentialRampToValueAtTime(0.001, start + length);
    src.start(start);
    src.stop(start + length + 0.05);
}

// Glockenschlag: Grundton mit schwebenden Obertönen
function bell(out, freq, start, level) {
    [[1, 1], [2.01, .5], [2.8, .3], [4.1, .15]].forEach(([mult, part]) => tone(out, 'sine', freq * mult, start, 2.2, level * part, true));
}

const SOUNDS = {
    gong(out, t) { [659, 523, 392].forEach((f, i) => bell(out, f, t + i * .7, .5)); },
    gong_all(out, t) {
        for (let r = 0; r < 3; r++) { bell(out, 784, t + r * 1.2, .5); bell(out, 587, t + r * 1.2 + .5, .5); }
    },
    pager(out, t) { for (let i = 0; i < 9; i++) tone(out, 'square', i % 3 === 2 ? 1900 : 2500, t + i * .16, .11, .12); },
    board(out, t) { [0, .2].forEach(d => tone(out, 'sine', 1200, t + d, .14, .3)); },
    withdraw(out, t) { for (let i = 0; i < 4; i++) { tone(out, 'square', 700, t + i * .5, .22, .15); tone(out, 'square', 520, t + i * .5 + .25, .22, .15); } },
    mayday(out, t) { for (let i = 0; i < 6; i++) tone(out, 'square', i % 2 ? 1500 : 2000, t + i * .22, .2, .18); },
    cough(out, t) { [0, .35].forEach(d => { burst(out, 'bandpass', 700, t + d, .18, .7, 1.2); burst(out, 'lowpass', 300, t + d, .22, .6); }); },
    spreader(out, t) {
        const g = gain(.16, out), osc = ctx.createOscillator();
        osc.type = 'sawtooth';
        osc.frequency.setValueAtTime(70, t);
        osc.frequency.linearRampToValueAtTime(105, t + 4);
        osc.connect(g);
        osc.start(t);
        osc.stop(t + 6);
        g.gain.setValueAtTime(.16, t + 5.5);
        g.gain.linearRampToValueAtTime(0, t + 6);
        [2.2, 3.6, 5].forEach(d => burst(out, 'bandpass', 1800, t + d, .5, .5, 4));
    },
    chainsaw(out, t) {
        const g = gain(0, out), osc = ctx.createOscillator(), f = osc.frequency;
        osc.type = 'sawtooth';
        f.setValueAtTime(55, t);
        for (let i = 0; i < 4; i++) { f.linearRampToValueAtTime(150, t + i * 2 + .5); f.linearRampToValueAtTime(105, t + i * 2 + 1.7); }
        g.gain.linearRampToValueAtTime(.22, t + .2);
        g.gain.setValueAtTime(.22, t + 7.6);
        g.gain.linearRampToValueAtTime(0, t + 8.2);
        osc.connect(g);
        osc.start(t);
        osc.stop(t + 8.3);
        burst(out, 'highpass', 2500, t + .5, 7, .12);
    },
};

function play(name, volume, at) {
    if (!SOUNDS[name]) return;
    audio();
    SOUNDS[name](gain(volume == null ? 1 : volume), at || ctx.currentTime + .03);
}

// Durchsagen: erst der Signalton, dann die Sprachdateien. Mehrere Alarme kurz nacheinander warten aufeinander.
const LEAD = { gong: 2.9, gong_all: 4.2, pager: 1.7 };
const files = {};
let queue = Promise.resolve(), freeAt = 0;

function clip(name) {
    if (!files[name]) files[name] = fetch(`voice/${name}.ogg`)
        .then(r => { if (!r.ok) throw new Error(r.status); return r.arrayBuffer(); })
        .then(data => ctx.decodeAudioData(data))
        .catch(e => { console.log(`[ms_firejob] Durchsage ${name}: ${e.message}`); return null; });
    return files[name];
}

function announce({ sound, clips, volume = 1, radio }) {
    audio();
    queue = queue.then(async () => {
        const buffers = (await Promise.all(Object.values(clips || {}).map(clip))).filter(Boolean);
        let at = Math.max(ctx.currentTime + .03, freeAt), out = gain(volume);
        play(sound, 1, at);
        if (radio) {
            const high = ctx.createBiquadFilter(), low = ctx.createBiquadFilter();
            high.type = 'highpass';
            high.frequency.value = 500;
            low.type = 'lowpass';
            low.frequency.value = 2800;
            out = high;
            high.connect(low).connect(gain(volume * .7));
        }
        at += LEAD[sound] || 0;
        for (const buffer of buffers) {
            const src = ctx.createBufferSource();
            src.buffer = buffer;
            src.connect(out);
            src.start(at);
            at += buffer.duration + .22;
        }
        freeAt = at + .4;
    }).catch(e => console.log(`[ms_firejob] Durchsage: ${e.message}`));
}

// Dauergeräusche: einmal aufbauen, danach nur die Lautstärke ändern
const LOOPS = {
    water(out) { return [noise(out, 'bandpass', 1500, .5)]; },
    fan(out) {
        const osc = ctx.createOscillator();
        osc.type = 'triangle';
        osc.frequency.value = 92;
        osc.connect(gain(.35, out));
        return [noise(out, 'lowpass', 500), osc];
    },
    motor(out) {
        const osc = ctx.createOscillator();
        osc.type = 'sawtooth';
        osc.frequency.value = 120;
        osc.connect(gain(.25, out));
        return [osc];
    },
    siren(out) {
        const osc = ctx.createOscillator(), lfo = ctx.createOscillator(), depth = ctx.createGain();
        osc.type = 'square';
        osc.frequency.value = 850;
        lfo.type = 'sawtooth';
        lfo.frequency.value = 1;
        depth.gain.value = 250;
        lfo.connect(depth).connect(osc.frequency);
        osc.connect(gain(.25, out));
        return [osc, lfo];
    },
    // Totmannwarner: schnell auf und ab
    pass(out) {
        const osc = ctx.createOscillator(), lfo = ctx.createOscillator(), depth = ctx.createGain();
        osc.type = 'square';
        osc.frequency.value = 2700;
        lfo.type = 'triangle';
        lfo.frequency.value = 5;
        depth.gain.value = 600;
        lfo.connect(depth).connect(osc.frequency);
        osc.connect(gain(.22, out));
        return [osc, lfo];
    },
    // Voralarm: Ton, der an- und ausgeht
    prealarm(out) {
        const osc = ctx.createOscillator(), lfo = ctx.createOscillator(), depth = ctx.createGain(), gate = gain(.12, out);
        osc.type = 'square';
        osc.frequency.value = 2200;
        lfo.type = 'square';
        lfo.frequency.value = 2;
        depth.gain.value = .12;
        lfo.connect(depth).connect(gate.gain);
        osc.connect(gate);
        return [osc, lfo];
    },
    whistle(out) {
        const osc = ctx.createOscillator(), trill = ctx.createOscillator(), depth = ctx.createGain();
        osc.frequency.value = 2900;
        trill.frequency.value = 24;
        depth.gain.value = 120;
        trill.connect(depth).connect(osc.frequency);
        osc.connect(out);
        return [osc, trill];
    },
};
const running = {};

function loop(name, volume) {
    if (!LOOPS[name]) return;
    let l = running[name];
    if (!l) {
        if (volume <= 0) return;
        audio();
        const g = gain(0);
        l = running[name] = { g, nodes: LOOPS[name](g) };
        l.nodes.forEach(n => n.start());
    }
    clearTimeout(l.stop);
    l.g.gain.setTargetAtTime(volume, ctx.currentTime, .12);
    if (volume <= 0) l.stop = setTimeout(() => {
        l.nodes.forEach(n => n.stop());
        l.g.disconnect();
        delete running[name];
    }, 900);
}

function whistle(on) { loop('whistle', on ? .12 : 0); }

window.addEventListener('message', ({ data }) => {
    if (data.type === 'air') showAir(data);
    else if (data.type === 'hose') showHose(data.data);
    else if (data.type === 'sound') play(data.name, data.volume);
    else if (data.type === 'announce') announce(data);
    else if (data.type === 'loop') loop(data.name, data.volume);
    else if (data.type === 'board') showBoard(data);
    else if (data.type === 'hide') ['hud', 'board'].forEach(id => $(id).classList.toggle('off', data.state));
});
