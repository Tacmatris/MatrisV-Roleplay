// Spielt das Feuergeraeusch pro Fahrzeug als durchgehende Schleife ab.
// Lautstaerke und Richtung kommen laufend vom Client-Script.
// Die Feueraufnahme ist leiser ausgesteuert als ein gleichmaessiges Rauschen, das gleicht dieser Faktor aus
const BOOST = 1.5;

const ctx = new (window.AudioContext || window.webkitAudioContext)();
const buffers = {};
const voices = new Map();

const load = async (name) => {
    const res = await fetch(`sounds/${name}.ogg`);
    buffers[name] = await ctx.decodeAudioData(await res.arrayBuffer());
};
load('flame_loop').catch(console.error);
load('flame_start').catch(console.error);

function start(id) {
    const gain = ctx.createGain();
    const pan = ctx.createStereoPanner();
    gain.gain.value = 0;
    gain.connect(pan).connect(ctx.destination);

    const loop = ctx.createBufferSource();
    loop.buffer = buffers.flame_loop;
    loop.loop = true;
    loop.connect(gain);
    loop.start(0, Math.random() * loop.buffer.duration);

    if (buffers.flame_start) {
        const ignite = ctx.createBufferSource();
        ignite.buffer = buffers.flame_start;
        const level = ctx.createGain();
        level.gain.value = 1.5;
        ignite.connect(level).connect(gain);
        ignite.start();
    }

    const voice = { gain, pan, loop, seen: 0 };
    voices.set(id, voice);
    return voice;
}

function stop(id) {
    const voice = voices.get(id);
    if (!voice) return;
    voices.delete(id);
    voice.gain.gain.setTargetAtTime(0, ctx.currentTime, 0.08);
    voice.loop.stop(ctx.currentTime + 0.5);
    voice.loop.onended = () => voice.pan.disconnect();
}

window.addEventListener('message', ({ data }) => {
    if (data.action === 'flame') {
        if (!buffers.flame_loop) return;
        if (ctx.state === 'suspended') ctx.resume();
        const voice = voices.get(data.id) || start(data.id);
        voice.seen = performance.now();
        voice.gain.gain.setTargetAtTime(data.volume * BOOST, ctx.currentTime, 0.03);
        voice.pan.pan.setTargetAtTime(data.pan, ctx.currentTime, 0.05);
    } else if (data.action === 'flameStop') {
        stop(data.id);
    }
});

// Sicherheitsnetz: kommt nichts mehr vom Client, Ton beenden
setInterval(() => {
    const now = performance.now();
    for (const [id, voice] of voices) if (now - voice.seen > 1000) stop(id);
}, 500);
