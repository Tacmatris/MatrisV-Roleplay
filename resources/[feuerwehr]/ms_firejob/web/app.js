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

function play(name, volume) {
    if (!SOUNDS[name]) return;
    audio();
    SOUNDS[name](gain(volume == null ? 1 : volume), ctx.currentTime + .03);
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
    else if (data.type === 'loop') loop(data.name, data.volume);
    else if (data.type === 'hide') $('hud').classList.toggle('off', data.state);
});
