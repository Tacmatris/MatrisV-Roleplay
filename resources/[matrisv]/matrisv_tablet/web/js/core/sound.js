/* Töne werden erzeugt, es sind keine Audiodateien nötig. */
(() => {
  let ctx;
  const play = (notes, type = 'sine') => {
    const s = T.settings;
    if (s.muted || !s.volume) return;
    try {
      ctx = ctx || new (window.AudioContext || window.webkitAudioContext)();
      if (ctx.state === 'suspended') return void ctx.resume();
      const t0 = ctx.currentTime + .02;
      for (const [f, at, len] of notes) {
        const o = ctx.createOscillator(), g = ctx.createGain();
        o.type = type; o.frequency.value = f; o.connect(g); g.connect(ctx.destination);
        g.gain.setValueAtTime(0, t0 + at); g.gain.linearRampToValueAtTime(.16 * s.volume / 100, t0 + at + .015); g.gain.exponentialRampToValueAtTime(.0001, t0 + at + len);
        o.start(t0 + at); o.stop(t0 + at + len + .05);
      }
    } catch { /* Ton nicht verfügbar */ }
  };
  T.ringtones = {
    signal: ['Signal', [[880, 0, .18], [1175, .13, .3]]], welle: ['Welle', [[523, 0, .4], [659, .12, .4], [784, .24, .5]]],
    funk: ['Funk', [[1400, 0, .06], [1400, .1, .06], [1050, .2, .1]], 'square'], glas: ['Glas', [[1568, 0, .7], [2093, .06, .8]]],
  };
  T.sound = {
    ring: id => { const r = T.ringtones[id || T.settings.ringtone] || T.ringtones.signal; play(r[1], r[2]); },
    click: () => play([[660, 0, .05]]), ok: () => play([[784, 0, .1], [1047, .08, .18]]), error: () => play([[220, 0, .14], [180, .12, .2]], 'triangle'),
    shutter: () => play([[2400, 0, .03], [900, .05, .04]], 'square'), alarm: () => play([[880, 0, .2], [660, .22, .2], [880, .44, .2], [660, .66, .3]], 'triangle'),
  };
})();
