/*
  rm_fair_circus :: fairlogic.js
  Spiegel von shared/logic.lua (FairLogic) fuer die Anzeige: gleicher Zufall (xorshift32), gleiche Ziele, gleiches Pendel.
  Der Server rechnet jede Abgabe mit der Lua-Fassung nach; tests/test_teil8.lua vergleicht beide Fassungen ueber node.
*/
(function (root) {
  'use strict';

  function rng(seed) {
    let x = (Number(seed) >>> 0);
    if (x === 0) x = 0x9E3779B9;
    return function () {
      x ^= x << 13;
      x ^= x >>> 17;
      x ^= x << 5;
      x >>>= 0;
      return x / 4294967296;
    };
  }

  const wrap = (a, m) => a - Math.floor(a / m) * m;

  function galleryTargets(seed, g) {
    const r = rng(seed);
    const out = [];
    for (let i = 0; i < g.Targets; i++) {
      const lane = 1 + Math.floor(r() * g.Lanes.length);
      const speed = g.SpeedMin + r() * (g.SpeedMax - g.SpeedMin);
      const dir = r() < 0.5 ? -1 : 1;
      const x0 = r() * g.Width;
      const appear = Math.floor(r() * (g.DurationMs * 0.6));
      const life = g.LifeMinMs + Math.floor(r() * (g.LifeMaxMs - g.LifeMinMs));
      out.push({ lane, y: g.Lanes[lane - 1], value: g.LaneValues[lane - 1], speed, dir, x0, appear, life });
    }
    return out;
  }

  function targetPos(tg, t, g) {
    if (t < tg.appear || t > tg.appear + tg.life) return null;
    const span = g.Width + 2 * g.Radius;
    return { x: wrap(tg.x0 + tg.dir * tg.speed * (t - tg.appear), span) - g.Radius, y: tg.y };
  }

  function strengthParams(seed, s) {
    const r = rng(seed);
    const period = s.PeriodMinMs + Math.floor(r() * (s.PeriodMaxMs - s.PeriodMinMs));
    return { period, phase: r() };
  }

  function strengthValue(p, t) {
    const q = wrap(t / p.period + p.phase, 1);
    const v = q < 0.5 ? q * 2 : 2 - q * 2;
    return Math.floor(v * 100);
  }

  const api = { rng, wrap, galleryTargets, targetPos, strengthParams, strengthValue };
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
  else root.FairLogic = api;
})(typeof window !== 'undefined' ? window : this);
