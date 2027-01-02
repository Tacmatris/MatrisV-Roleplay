const $ = id => document.getElementById(id);

// Kompassband: 0,55 vh pro Grad, dreimal hintereinander, damit der Übergang bei Norden glatt ist
const names = { 0: 'N', 45: 'NO', 90: 'O', 135: 'SO', 180: 'S', 225: 'SW', 270: 'W', 315: 'NW' };
for (let d = -360; d <= 720; d += 15) {
  const s = document.createElement('span');
  const a = (d + 360) % 360;
  s.textContent = names[a] ?? a;
  if (!names[a]) s.className = 'minor';
  s.style.left = d * 0.55 + 'vh';
  $('tape').append(s);
}

// Alle Klänge werden hier erzeugt, es gibt keine Audiodateien
let ctx, noise;
function audio() {
  if (!ctx) {
    ctx = new AudioContext();
    noise = ctx.createBuffer(1, ctx.sampleRate * 2, ctx.sampleRate);
    const d = noise.getChannelData(0);
    for (let i = 0; i < d.length; i++) d[i] = Math.random() * 2 - 1;
  }
  return ctx;
}

function tone(type, f1, f2, dur, vol, at = 0) {
  const c = audio(), t = c.currentTime + at, o = c.createOscillator(), g = c.createGain();
  o.type = type;
  o.frequency.setValueAtTime(f1, t);
  o.frequency.exponentialRampToValueAtTime(f2, t + dur);
  g.gain.setValueAtTime(vol, t);
  g.gain.exponentialRampToValueAtTime(0.0001, t + dur);
  o.connect(g).connect(c.destination);
  o.start(t); o.stop(t + dur);
}

function hiss(f1, f2, dur, vol, at = 0) {
  const c = audio(), t = c.currentTime + at, s = c.createBufferSource(), f = c.createBiquadFilter(), g = c.createGain();
  s.buffer = noise; s.loop = true;
  f.type = 'bandpass'; f.Q.value = 0.8;
  f.frequency.setValueAtTime(f1, t);
  f.frequency.exponentialRampToValueAtTime(f2, t + dur);
  g.gain.setValueAtTime(vol, t);
  g.gain.exponentialRampToValueAtTime(0.0001, t + dur);
  s.connect(f).connect(g).connect(c.destination);
  s.start(t); s.stop(t + dur);
}

const sounds = {
  pulse: v => { tone('triangle', 720, 90, 0.22, 0.3 * v); hiss(2600, 300, 0.2, 0.25 * v); },
  rocket: v => hiss(400, 2400, 0.7, 0.4 * v),
  blade: v => { hiss(900, 4200, 0.18, 0.3 * v); tone('sawtooth', 190, 120, 0.25, 0.08 * v); },
  push: v => { tone('sine', 150, 32, 0.5, 0.55 * v); hiss(700, 120, 0.45, 0.3 * v); },
  slam: v => { tone('sine', 95, 26, 0.8, 0.7 * v); hiss(900, 70, 0.7, 0.45 * v); },
  emp: v => { tone('sawtooth', 1400, 40, 0.9, 0.18 * v); tone('sine', 60, 30, 1.1, 0.5 * v); },
  charge: v => tone('triangle', 110, 880, 0.8, 0.16 * v),
  lock: v => tone('square', 1250, 1250, 0.06, 0.06 * v),
  switch: v => { tone('triangle', 420, 640, 0.07, 0.15 * v); tone('triangle', 640, 960, 0.08, 0.12 * v, 0.06); },
  empty: v => tone('square', 170, 110, 0.14, 0.07 * v),
  boot: () => [220, 277, 330, 440].forEach((f, i) => tone('triangle', f, f, 0.5, 0.12, i * 0.13)),
  shutter: () => { hiss(300, 1500, 0.4, 0.2); tone('sine', 120, 45, 0.25, 0.35, 0.42); },
};

const loops = {};
function loop(name, on) {
  if (!on) {
    const l = loops[name];
    if (!l) return;
    l.gain.gain.setTargetAtTime(0, ctx.currentTime, 0.12);
    setTimeout(() => l.src.stop(), 700);
    delete loops[name];
    return;
  }
  if (loops[name]) return;
  const c = audio(), src = c.createBufferSource(), f = c.createBiquadFilter(), gain = c.createGain();
  src.buffer = noise; src.loop = true;
  f.type = name === 'beam' ? 'bandpass' : 'lowpass';
  f.frequency.value = name === 'beam' ? 1100 : 260;
  gain.gain.value = 0;
  gain.gain.setTargetAtTime(name === 'beam' ? 0.3 : 0.22, c.currentTime, 0.15);
  src.connect(f).connect(gain).connect(c.destination);
  src.start();
  loops[name] = { src, f, gain };
}

const modes = ['Am Boden', 'Schwebeflug', 'Schub'], visions = ['', 'Nachtsicht', 'Wärmebild'];
let noteTimer, keyTimer;

const actions = {
  hud(d) {
    $('hud').classList.toggle('on', d.show);
    if (!d.show || d.energy === undefined) return;
    $('speed').textContent = d.speed;
    $('alt').textContent = d.altitude;
    $('mode').textContent = modes[d.fly];
    $('sub').textContent = [visions[d.vision], d.targets ? `${d.targets} ${d.targets === 1 ? 'Ziel' : 'Ziele'}` : ''].filter(Boolean).join(', ');
    $('energy').style.transform = `scaleX(${d.energy / 100})`;
    $('energy').classList.toggle('low', d.energy < 15);
    $('health').style.transform = `scaleX(${Math.min(100, d.health) / 100})`;
    $('tape').style.transform = `translateX(${-d.heading * 0.55}vh)`;
    [...$('weapons').children].forEach((e, i) => e.classList.toggle('on', i + 1 === d.weapon));
    if (loops.thrust) loops.thrust.f.frequency.setTargetAtTime(260 + d.speed * 2.2, ctx.currentTime, 0.2);
  },
  boot(d) {
    $('weapons').replaceChildren(...d.weapons.map((name, i) => {
      const e = document.createElement('div'), n = document.createElement('em');
      n.textContent = i + 1;
      e.append(n, name);
      return e;
    }));
    sounds.boot();
    $('keys').classList.add('on');
    clearTimeout(keyTimer);
    keyTimer = setTimeout(() => $('keys').classList.remove('on'), 14000);
  },
  shutter(d) {
    $('shutter').classList.toggle('closed', d.closed);
    if (d.closed) sounds.shutter();
  },
  note(d) {
    $('note').textContent = d.text;
    $('note').classList.add('on');
    clearTimeout(noteTimer);
    noteTimer = setTimeout(() => $('note').classList.remove('on'), 2600);
  },
  sound: d => sounds[d.name]?.(d.volume),
  loop: d => loop(d.name, d.on),
};

addEventListener('message', e => actions[e.data.action]?.(e.data));
