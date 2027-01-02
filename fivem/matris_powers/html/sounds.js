// Erzeugt alle Sounds direkt im Browser (Web Audio), ganz ohne Audiodateien.
// Lautstärke nach Entfernung berechnet der Client (client/utils.lua, Sound).

// Rauschen als Grundlage für Donner, Wind, Feuer und Druckwellen
function noiseBuffer(ctx, seconds) {
  const buffer = ctx.createBuffer(1, Math.ceil(ctx.sampleRate * seconds), ctx.sampleRate);
  const data = buffer.getChannelData(0);
  for (let i = 0; i < data.length; i++) data[i] = Math.random() * 2 - 1;
  return buffer;
}

// Gefiltertes Rauschen mit Hüllkurve
function burst(ctx, out, o) {
  const at = ctx.currentTime + (o.delay || 0);
  const source = ctx.createBufferSource();
  source.buffer = noiseBuffer(ctx, o.length);
  const filter = ctx.createBiquadFilter();
  filter.type = o.type || 'lowpass';
  filter.Q.value = o.q || 0.7;
  filter.frequency.setValueAtTime(o.from, at);
  filter.frequency.exponentialRampToValueAtTime(o.to, at + o.length);
  const gain = ctx.createGain();
  gain.gain.setValueAtTime(0.0001, at);
  gain.gain.exponentialRampToValueAtTime(o.gain, at + (o.attack || 0.005));
  gain.gain.exponentialRampToValueAtTime(0.0001, at + o.length);
  source.connect(filter).connect(gain).connect(out);
  source.start(at);
  source.stop(at + o.length);
}

// Ton mit Tonhöhenverlauf
function tone(ctx, out, o) {
  const at = ctx.currentTime + (o.delay || 0);
  const osc = ctx.createOscillator();
  osc.type = o.type || 'sine';
  osc.frequency.setValueAtTime(o.from, at);
  osc.frequency.exponentialRampToValueAtTime(o.to, at + o.length);
  const gain = ctx.createGain();
  gain.gain.setValueAtTime(0.0001, at);
  gain.gain.exponentialRampToValueAtTime(o.gain, at + (o.attack || 0.005));
  gain.gain.exponentialRampToValueAtTime(0.0001, at + o.length);
  osc.connect(gain).connect(out);
  osc.start(at);
  osc.stop(at + o.length);
}

const ONESHOTS = {
  punch(ctx, out) {
    tone(ctx, out, { from: 160, to: 35, length: 0.35, gain: 0.9 });
    burst(ctx, out, { from: 2500, to: 120, length: 0.35, gain: 0.7 });
  },
  slam(ctx, out) {
    tone(ctx, out, { from: 90, to: 22, length: 1.1, gain: 1.0 });
    burst(ctx, out, { from: 1800, to: 60, length: 1.3, gain: 0.9 });
    burst(ctx, out, { from: 400, to: 80, length: 1.6, gain: 0.4, delay: 0.15, attack: 0.1 });
  },
  rock(ctx, out) {
    burst(ctx, out, { from: 900, to: 70, length: 0.45, gain: 0.6 });
  },
  boom(ctx, out) {
    tone(ctx, out, { from: 70, to: 20, length: 1.0, gain: 1.0 });
    burst(ctx, out, { from: 5000, to: 90, length: 1.2, gain: 0.8 });
    burst(ctx, out, { from: 3000, to: 80, length: 0.9, gain: 0.5, delay: 0.09 });
  },
  thunder(ctx, out) {
    burst(ctx, out, { type: 'highpass', from: 3500, to: 600, length: 0.25, gain: 0.8 });
    burst(ctx, out, { from: 4000, to: 120, length: 0.7, gain: 1.0, delay: 0.03 });
    for (let i = 0; i < 5; i++) { // nachrollendes Grollen
      burst(ctx, out, { from: 320 - i * 35, to: 45, length: 1.6, gain: 0.7 - i * 0.1, delay: 0.25 + i * 0.5 + Math.random() * 0.2, attack: 0.2 });
    }
  },
  fire(ctx, out) {
    burst(ctx, out, { from: 500, to: 2200, length: 0.25, gain: 0.5, attack: 0.1 });
    burst(ctx, out, { from: 1800, to: 200, length: 0.8, gain: 0.5, delay: 0.15, attack: 0.05 });
  },
  blink(ctx, out) {
    tone(ctx, out, { from: 1400, to: 120, length: 0.22, gain: 0.35 });
    burst(ctx, out, { type: 'bandpass', from: 4000, to: 250, length: 0.5, gain: 0.9 });
  },
  emp(ctx, out) {
    tone(ctx, out, { type: 'sawtooth', from: 40, to: 900, length: 0.3, gain: 0.25, attack: 0.15 });
    tone(ctx, out, { from: 220, to: 25, length: 1.6, gain: 0.9, delay: 0.28 });
    burst(ctx, out, { type: 'bandpass', q: 6, from: 6000, to: 150, length: 1.6, gain: 0.8, delay: 0.28 });
  },
  scream(ctx, out) {
    for (const f of [620, 655, 930, 1390]) {
      tone(ctx, out, { type: 'sawtooth', from: f, to: f * 0.55, length: 1.1, gain: 0.16, attack: 0.06 });
    }
    burst(ctx, out, { type: 'bandpass', q: 2, from: 2600, to: 500, length: 1.1, gain: 0.7, attack: 0.05 });
    tone(ctx, out, { from: 90, to: 30, length: 0.9, gain: 0.6 });
  },
  shield(ctx, out) {
    tone(ctx, out, { from: 1900, to: 700, length: 0.3, gain: 0.25 });
    tone(ctx, out, { type: 'triangle', from: 950, to: 420, length: 0.4, gain: 0.25 });
  },
  grip(ctx, out) {
    tone(ctx, out, { type: 'triangle', from: 90, to: 320, length: 0.45, gain: 0.5, attack: 0.12 });
    burst(ctx, out, { type: 'bandpass', q: 3, from: 300, to: 1400, length: 0.45, gain: 0.4, attack: 0.15 });
  },
};

// Dauer-Sounds: Rauschen und Töne, die bis zum Stopp laufen
const LOOPS = {
  laser: { noise: { type: 'bandpass', freq: 3200, q: 2, gain: 0.25 }, tones: [['sawtooth', 110, 0.14], ['sawtooth', 113, 0.14], ['square', 440, 0.04]] },
  ice: { noise: { type: 'highpass', freq: 2600, q: 0.7, gain: 0.5 }, tones: [] },
  grip: { noise: { type: 'bandpass', freq: 500, q: 4, gain: 0.25 }, tones: [['sine', 75, 0.4], ['triangle', 151, 0.12]] },
  wind: { noise: { type: 'bandpass', freq: 420, q: 0.6, gain: 0.5 }, tones: [] },
  windfast: { noise: { type: 'bandpass', freq: 1100, q: 0.5, gain: 1.0 }, tones: [['sine', 48, 0.3]] },
};

function startLoop(ctx, out, name) {
  const def = LOOPS[name];
  const gain = ctx.createGain();
  gain.gain.value = 0;
  gain.connect(out);
  const sources = [];

  const noise = ctx.createBufferSource();
  noise.buffer = noiseBuffer(ctx, 2);
  noise.loop = true;
  const filter = ctx.createBiquadFilter();
  filter.type = def.noise.type;
  filter.frequency.value = def.noise.freq;
  filter.Q.value = def.noise.q;
  const noiseGain = ctx.createGain();
  noiseGain.gain.value = def.noise.gain;
  noise.connect(filter).connect(noiseGain).connect(gain);
  sources.push(noise);

  for (const [type, freq, level] of def.tones) {
    const osc = ctx.createOscillator();
    osc.type = type;
    osc.frequency.value = freq;
    const toneGain = ctx.createGain();
    toneGain.gain.value = level;
    osc.connect(toneGain).connect(gain);
    sources.push(osc);
  }
  sources.forEach((s) => s.start());

  return {
    name,
    setVolume: (v) => gain.gain.setTargetAtTime(v, ctx.currentTime, 0.06),
    stop() {
      gain.gain.setTargetAtTime(0, ctx.currentTime, 0.05);
      sources.forEach((s) => s.stop(ctx.currentTime + 0.3));
    },
  };
}

// ---- Nachrichten vom Client ----

let audio = null;
const running = {};

// Erst beim ersten Sound anlegen und im Leerlauf schlafen legen, damit nichts Last erzeugt
let sleepTimer = null;
function context() {
  if (!audio) {
    audio = new AudioContext();
    audio.master = audio.createDynamicsCompressor(); // verhindert Übersteuern
    audio.master.connect(audio.destination);
  }
  if (audio.state !== 'running') audio.resume();
  clearTimeout(sleepTimer);
  sleepTimer = setTimeout(() => {
    if (Object.keys(running).length === 0) audio.suspend();
  }, 6000);
  return audio;
}

window.addEventListener('message', ({ data }) => {
  if (data.action === 'play' && ONESHOTS[data.name]) {
    const ctx = context();
    const out = ctx.createGain();
    out.gain.value = data.volume;
    out.connect(ctx.master);
    ONESHOTS[data.name](ctx, out);
    setTimeout(() => out.disconnect(), 6000);
  } else if (data.action === 'loop' && LOOPS[data.name]) {
    const ctx = context();
    if (running[data.id] && running[data.id].name !== data.name) {
      running[data.id].stop();
      delete running[data.id];
    }
    if (!running[data.id]) running[data.id] = startLoop(ctx, ctx.master, data.name);
    running[data.id].setVolume(data.volume);
  } else if (data.action === 'stop' && running[data.id]) {
    running[data.id].stop();
    delete running[data.id];
    context(); // Schlaf-Timer neu starten
  }
});
