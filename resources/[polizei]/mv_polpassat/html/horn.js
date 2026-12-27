// Martinhorn als Zweiklang (a' 440 Hz / d'' 585 Hz), direkt erzeugt: keine fremden Sounddateien noetig.
const LOW = 440, HIGH = 585, STEP = 0.75;
let ctx;
const voices = new Map();

function makeVoice(mode) {
  const out = ctx.createGain(), pan = ctx.createStereoPanner(), filter = ctx.createBiquadFilter();
  out.gain.value = 0;
  filter.type = 'lowpass';
  filter.frequency.value = mode === 2 ? 5200 : 3200; // Landhorn schaerfer (Pressluft), Stadthorn weicher
  filter.connect(out); out.connect(pan); pan.connect(ctx.destination);
  const base = mode === 3 ? [420, 505] : [LOW, LOW * 1.004];
  const oscs = base.map(f => {
    const o = ctx.createOscillator(), g = ctx.createGain();
    o.type = 'sawtooth'; o.frequency.value = f; g.gain.value = 0.5;
    o.connect(g); g.connect(filter); o.start();
    return o;
  });
  return { mode, out, pan, oscs, next: ctx.currentTime, high: false };
}

function stop(id) {
  const v = voices.get(id);
  if (!v) return;
  voices.delete(id);
  v.out.gain.cancelScheduledValues(ctx.currentTime);
  v.out.gain.setTargetAtTime(0, ctx.currentTime, 0.03);
  v.oscs.forEach(o => o.stop(ctx.currentTime + 0.25));
  setTimeout(() => v.pan.disconnect(), 400);
}

setInterval(() => {
  if (!ctx) return;
  for (const v of voices.values()) {
    if (v.mode === 3) continue;
    if (v.next < ctx.currentTime) v.next = ctx.currentTime;
    while (v.next < ctx.currentTime + 0.3) {
      const f = v.high ? HIGH : LOW;
      v.oscs[0].frequency.setValueAtTime(f, v.next);
      v.oscs[1].frequency.setValueAtTime(f * 1.004, v.next);
      v.high = !v.high;
      v.next += STEP;
    }
  }
}, 100);

window.addEventListener('message', ({ data }) => {
  if (data.type !== 'horn') return;
  if (!ctx) ctx = new AudioContext();
  if (ctx.state === 'suspended') ctx.resume();
  const active = new Set();
  for (const s of data.sources || []) {
    active.add(s.id);
    if (voices.has(s.id) && voices.get(s.id).mode !== s.mode) stop(s.id);
    if (!voices.has(s.id)) voices.set(s.id, makeVoice(s.mode));
    const v = voices.get(s.id);
    v.out.gain.setTargetAtTime(s.vol, ctx.currentTime, 0.05);
    v.pan.pan.setTargetAtTime(Math.max(-1, Math.min(1, s.pan)) * 0.8, ctx.currentTime, 0.05);
  }
  for (const id of [...voices.keys()]) if (!active.has(id)) stop(id);
});
