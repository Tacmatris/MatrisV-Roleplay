// Erzeugt die Feuerwerksgeräusche direkt im Browser, es werden keine Sounddateien gebraucht.
const MAX_STIMMEN = 16;
const SCHALL = 343; // m/s: weit entfernte Explosionen hört man später als man sie sieht

const ctx = new AudioContext();
const ausgang = ctx.createDynamicsCompressor();
ausgang.connect(ctx.destination);

function erzeuge(sekunden, funktion) {
    const puffer = ctx.createBuffer(1, Math.ceil(sekunden * ctx.sampleRate), ctx.sampleRate);
    const daten = puffer.getChannelData(0);
    funktion(daten, ctx.sampleRate);
    let spitze = 0;
    for (const wert of daten) spitze = Math.max(spitze, Math.abs(wert));
    for (let i = 0; i < daten.length; i++) daten[i] /= spitze || 1;
    return puffer;
}

// Dumpfer Knall, bei manchen Varianten mit anschließendem Knistern.
function knall(knistern) {
    return erzeuge(knistern ? 2.6 : 1.8, (daten, rate) => {
        const tonhoehe = 45 + Math.random() * 25;
        let tief = 0, phase = 0, funke = 0;
        for (let i = 0; i < daten.length; i++) {
            const t = i / rate;
            const rauschen = Math.random() * 2 - 1;
            tief += 0.06 * (rauschen - tief);
            phase += 2 * Math.PI * tonhoehe * (1 + 1.5 * Math.exp(-t * 25)) / rate;
            let wert = rauschen * 0.6 * Math.exp(-t * 60)
                + tief * 3 * Math.exp(-t * 4)
                + Math.sin(phase) * 0.8 * Math.exp(-t * 7);
            if (knistern && t > 0.35) {
                if (Math.random() < 90 / rate) funke = 0.5 * Math.random();
                wert += rauschen * funke * Math.exp(-(t - 0.35) * 1.5);
                funke *= Math.exp(-350 / rate);
            }
            daten[i] = wert * Math.min(1, (daten.length - i) / (0.1 * rate));
        }
    });
}

function pfeifen() {
    return erzeuge(1.5, (daten, rate) => {
        const basis = 900 + Math.random() * 500;
        let phase = 0;
        for (let i = 0; i < daten.length; i++) {
            const t = i / daten.length;
            phase += 2 * Math.PI * basis * (1 + 1.2 * t) / rate;
            daten[i] = (Math.sin(phase) * 0.6 + (Math.random() * 2 - 1) * 0.4) * Math.sin(Math.PI * t);
        }
    });
}

const klaenge = {
    knall: [knall(false), knall(false), knall(true), knall(true)],
    pfeifen: [pfeifen(), pfeifen(), pfeifen()],
};

let stimmen = 0;

window.addEventListener('message', ({ data }) => {
    const auswahl = klaenge[data.ton];
    if (!auswahl || stimmen >= MAX_STIMMEN) return;
    if (ctx.state === 'suspended') ctx.resume();

    const quelle = ctx.createBufferSource();
    quelle.buffer = auswahl[Math.floor(Math.random() * auswahl.length)];
    quelle.playbackRate.value = 0.85 + Math.random() * 0.3;

    const filter = ctx.createBiquadFilter();
    filter.type = 'lowpass';
    filter.frequency.value = data.drinnen ? 350 : 800 + 9000 * Math.exp(-data.distanz / 120);

    const laut = ctx.createGain();
    laut.gain.value = data.lautstaerke * (data.ton === 'pfeifen' ? 0.12 : 1)
        * (data.drinnen ? 0.4 : 1) / (1 + data.distanz / 120);

    const seite = ctx.createStereoPanner();
    seite.pan.value = Math.max(-1, Math.min(1, data.seite)) * 0.8;

    quelle.connect(filter).connect(laut).connect(seite).connect(ausgang);
    stimmen++;
    quelle.onended = () => { stimmen--; seite.disconnect(); };
    quelle.start(ctx.currentTime + data.distanz / SCHALL);
});
