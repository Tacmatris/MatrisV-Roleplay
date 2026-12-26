/* Kamerabilder. Im Spiel zeigt GameFeed das echte Spielbild, client/camera.lua stellt dafür die Kamera ein.
   Im Browser zeichnet Feed kleine 3D-Szenen auf ein Canvas. */
(() => {
  const shade = ([h, s, l], f) => `hsl(${h},${s}%,${T.clamp(l * f, 0, 96)}%)`;
  class Cam {
    constructor(w, h, pos, at, fov) {
      this.w = w; this.h = h; this.p = pos; const sub = (a, b) => [a[0] - b[0], a[1] - b[1], a[2] - b[2]], nrm = v => { const l = Math.hypot(...v) || 1; return v.map(x => x / l); }, cross = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
      this.f = nrm(sub(at, pos)); this.r = nrm(cross(this.f, [0, 0, 1])); this.u = cross(this.r, this.f); this.k = w / 2 / Math.tan(fov * Math.PI / 360);
    }
    to(v) { const d = [v[0] - this.p[0], v[1] - this.p[1], v[2] - this.p[2]], dot = a => d[0] * a[0] + d[1] * a[1] + d[2] * a[2], z = dot(this.f); return z < .25 ? null : [this.w / 2 + dot(this.r) / z * this.k, this.h / 2 - dot(this.u) / z * this.k, z]; }
  }
  const quad = (g, cam, pts, fill, stroke) => { const p = pts.map(v => cam.to(v)); if (p.some(x => !x)) return; g.beginPath(); p.forEach((q, i) => i ? g.lineTo(q[0], q[1]) : g.moveTo(q[0], q[1])); g.closePath(); g.fillStyle = fill; g.fill(); g.strokeStyle = stroke || fill; g.lineWidth = .8; g.stroke(); };
  const box = (x, y, w, d, h, c, z = 0, extra = {}) => ({ x, y, z, w, d, h, c, ...extra });
  const drawBox = (g, cam, b, light) => {
    const { x, y, z, w, d, h, c } = b, X = [x - w / 2, x + w / 2], Y = [y - d / 2, y + d / 2], Z = [z, z + h], P = cam.p;
    const side = (pts, f) => { quad(g, cam, pts, shade(c, f * light)); };
    if (P[0] > X[1]) side([[X[1], Y[0], Z[0]], [X[1], Y[1], Z[0]], [X[1], Y[1], Z[1]], [X[1], Y[0], Z[1]]], .72); if (P[0] < X[0]) side([[X[0], Y[0], Z[0]], [X[0], Y[1], Z[0]], [X[0], Y[1], Z[1]], [X[0], Y[0], Z[1]]], .62);
    if (P[1] < Y[0]) side([[X[0], Y[0], Z[0]], [X[1], Y[0], Z[0]], [X[1], Y[0], Z[1]], [X[0], Y[0], Z[1]]], .88); if (P[1] > Y[1]) side([[X[0], Y[1], Z[0]], [X[1], Y[1], Z[0]], [X[1], Y[1], Z[1]], [X[0], Y[1], Z[1]]], .55);
    if (P[2] > Z[1]) side([[X[0], Y[0], Z[1]], [X[1], Y[0], Z[1]], [X[1], Y[1], Z[1]], [X[0], Y[1], Z[1]]], 1.12);
    if (b.goods) for (let i = 0; i < 3; i++) for (let j = 0; j < 16; j++) { const u = Y[0] + .15 + j * (d - .3) / 16, v = .22 + i * .5, sx = P[0] > X[1] ? X[1] + .01 : X[0] - .01; quad(g, cam, [[sx, u, v], [sx, u + .26, v], [sx, u + .26, v + .34], [sx, u, v + .34]], shade([(j * 47 + i * 90 + b.goods * 60) % 360, 46, 52], light * .8)); }
    if (b.win) { // beleuchtete Fenster
      const rows = Math.min(9, Math.floor(h / 3.2)), n = 4;
      for (const [on, mk] of [[P[1] < Y[0], (u, v) => [X[0] + w * u, Y[0] - .02, z + v]], [P[0] < X[0], (u, v) => [X[0] - .02, Y[0] + d * u, z + v]], [P[0] > X[1], (u, v) => [X[1] + .02, Y[0] + d * u, z + v]]]) if (on) for (let i = 0; i < rows; i++) for (let j = 0; j < n; j++) if (((i * 7 + j * 13 + Math.round(x * 3 + y)) % 10 + 10) % 10 < b.win) { const u = .12 + j * .2, v = 1.4 + i * (h - 2) / rows; quad(g, cam, [mk(u, v), mk(u + .12, v), mk(u + .12, v + 1.3), mk(u, v + 1.3)], b.wc || 'rgba(255,214,140,.75)'); }
    }
  };
  const person = (g, cam, p, light) => {
    const a = cam.to([p.x, p.y, 0]), h = cam.to([p.x, p.y, 1.72]); if (!a || !h) return; const s = Math.abs(a[1] - h[1]) || 1, topdown = Math.abs(cam.f[2]) > .8, w = s * .3;
    g.fillStyle = 'rgba(0,0,0,.32)'; g.beginPath(); g.ellipse(a[0], a[1], w * .8, w * .3, 0, 0, 7); g.fill();
    const sw = Math.sin(p.ph * 7) * w * .28 * (p.move ? 1 : 0); g.lineCap = 'round'; g.strokeStyle = shade([220, 14, 20], light); g.lineWidth = w * .36;
    for (const k of [1, -1]) { g.beginPath(); g.moveTo(a[0] + k * w * .14, a[1] - s * .46); g.lineTo(a[0] + k * w * .16 + k * sw, a[1] - s * .03); g.stroke(); }
    g.strokeStyle = shade(p.c, light); g.lineWidth = w * .82; g.beginPath(); g.moveTo(a[0], a[1] - s * .52); g.lineTo(h[0], h[1] + s * .3); g.stroke();
    g.fillStyle = shade([24, 36, 52], light); g.beginPath(); g.arc(h[0], h[1] + s * .08, w * .34, 0, 7); g.fill(); if (p.hair) { g.fillStyle = shade(p.hair, light); g.beginPath(); g.arc(h[0], h[1] + s * .055, w * .35, 3, 6.4); g.fill(); }
  };
  const car = (x, y, c, ax = 'y', dir = 1) => ({ car: 1, x, y, c, ax, dir });
  const drawCar = (g, cam, v, light, night) => {
    const L = 4.4, W = 1.9, y = v.ax === 'y', w = y ? W : L, d = y ? L : W;
    quad(g, cam, [[v.x - w / 2 - .25, v.y - d / 2 - .25, .01], [v.x + w / 2 + .25, v.y - d / 2 - .25, .01], [v.x + w / 2 + .25, v.y + d / 2 + .25, .01], [v.x - w / 2 - .25, v.y + d / 2 + .25, .01]], 'rgba(0,0,0,.35)');
    drawBox(g, cam, box(v.x, v.y, w, d, .8, v.c, .25), light); drawBox(g, cam, box(v.x - (y ? 0 : .25 * v.dir), v.y - (y ? .25 * v.dir : 0), w * (y ? .84 : .5), d * (y ? .5 : .84), .6, [205, 22, 26], 1.05), light); drawBox(g, cam, box(v.x - (y ? 0 : .25 * v.dir), v.y - (y ? .25 * v.dir : 0), w * (y ? .78 : .42), d * (y ? .42 : .78), .06, v.c, 1.65), light);
    for (const k of [-.62, .62]) for (const e of [1, -1]) { if ((y ? cam.p[1] - v.y : cam.p[0] - v.x) * e * v.dir < L / 2) continue; const q = cam.to(y ? [v.x + k, v.y + e * (L / 2 + .04) * v.dir, .75] : [v.x + e * (L / 2 + .04) * v.dir, v.y + k, .75]); if (q) { const r = cam.k / q[2] * (night ? .2 : .1); g.fillStyle = e > 0 ? 'rgba(255,244,205,.95)' : 'rgba(255,52,44,.92)'; g.beginPath(); g.arc(q[0], q[1], r, 0, 7); g.fill(); if (night && e > 0) { const h = g.createRadialGradient(q[0], q[1], 0, q[0], q[1], r * 6); h.addColorStop(0, 'rgba(255,240,190,.4)'); h.addColorStop(1, 'rgba(255,240,190,0)'); g.fillStyle = h; g.beginPath(); g.arc(q[0], q[1], r * 6, 0, 7); g.fill(); } } }
    if (v.siren) { const q = cam.to([v.x, v.y, 1.85]); if (q) { g.fillStyle = Math.floor(v.siren * 5) % 2 ? 'rgba(80,130,255,.9)' : 'rgba(255,60,60,.9)'; g.beginPath(); g.arc(q[0], q[1], cam.k / q[2] * .4, 0, 7); g.fill(); g.globalAlpha = .18; g.beginPath(); g.arc(q[0], q[1], cam.k / q[2] * 2.6, 0, 7); g.fill(); g.globalAlpha = 1; } }
  };
  const walk = (pts, speed, t, c, hair) => { const seg = pts.map((p, i) => { const q = pts[(i + 1) % pts.length]; return Math.hypot(q[0] - p[0], q[1] - p[1]) / speed + 3; }), tot = seg.reduce((a, b) => a + b, 0); let k = t % tot, i = 0; while (k > seg[i]) k -= seg[i++]; const p = pts[i], q = pts[(i + 1) % pts.length], f = T.clamp((k - 3) / (seg[i] - 3), 0, 1); return { person: 1, x: p[0] + (q[0] - p[0]) * f, y: p[1] + (q[1] - p[1]) * f, c, hair, ph: t, move: f > 0 && f < 1 }; };
  const room = (w, d, floor, wall, h = 3.4) => ({ w, d, floor, wall, h });
  const CITY = (() => { const out = []; let s = 7; const r = () => (s = (s * 16807) % 2147483647) / 2147483647; for (let i = -4; i < 5; i++) for (let j = -4; j < 6; j++) { const n = r() < .5 ? 1 : 2; for (let k = 0; k < n; k++) out.push([i * 34 + 17 + (n > 1 ? (k ? 6 : -6) : 0), j * 34 + 17, n > 1 ? 10 : 20 + r() * 3, 21, 7 + r() * r() * 44, [[32, 14], [212, 10], [18, 18], [44, 10], [205, 16]][Math.floor(r() * 5)].concat(36 + r() * 24)]); } return out; })();
  const SCENES = {
    jewel: t => ({ cam: [[6.6, -5.6, 3.3], [-1.2, 1.6, .5], 74], room: room(14, 12, [32, 14, 46], [38, 16, 40]), light: 1, items: [box(-3.6, -1.5, 3.2, 1, 1, [195, 30, 62]), box(.8, -1.5, 3.2, 1, 1, [195, 30, 62]), box(-3.6, 1.8, 3.2, 1, 1, [195, 30, 62]), box(.8, 1.8, 3.2, 1, 1, [195, 30, 62]), box(-1.4, 5, 8, .8, 1.1, [24, 34, 28]), box(-6.7, 0, .4, 7, 2, [24, 30, 30]), box(4.6, 4.8, 1, 1, 1.8, [100, 26, 30]), walk([[-1.4, .2], [3.2, .2], [3.2, -3.4], [-1.4, -3.4]], 1.1, t, [350, 42, 40], [28, 40, 16]), walk([[-3, 4.2], [1, 4.2]], .7, t, [220, 20, 24], [30, 20, 10]), walk([[-5.4, -3.2], [-5.4, 3.4], [-5.4, .1]], .9, t + 9, [44, 24, 58], [40, 50, 42])], glint: [[-3.6, -1.5], [.8, -1.5], [-3.6, 1.8], [.8, 1.8]] }),
    bank: t => ({ cam: [[-7.4, -6.6, 3.9], [1.4, 1.6, .4], 72], room: room(16, 14, [36, 10, 58], [34, 18, 52], 4.2), light: 1, items: [box(1, 4.4, 11, .9, 1.2, [24, 38, 30]), box(1, 4.4, 11, .08, 1, [195, 30, 70], 1.2), box(-3, 6.6, 2.6, .3, 2.8, [210, 8, 42]), box(-1.6, .4, .1, 4, .9, [0, 40, 34]), box(1.2, .4, .1, 4, .9, [0, 40, 34]), box(5.8, -2.4, 1.6, 1.6, .5, [205, 24, 32]), box(5.8, .6, 1.6, 1.6, .5, [205, 24, 32]), box(7.4, 3, .8, .8, 2, [210, 30, 42]), walk([[-.2, -2], [-.2, 3.2], [3, 3.2], [4, -4]], 1, t, [205, 40, 38], [20, 30, 12]), walk([[-4, -3], [-4, 2]], .5, t, [220, 26, 18], [0, 0, 8]), walk([[0, 5.4], [4.4, 5.4]], .6, t + 4, [0, 0, 80], [28, 60, 30]), walk([[3, -2], [3, 1]], .4, t + 20, [150, 22, 34], [30, 20, 14])] }),
    store: t => ({ cam: [[6.4, -5.2, 3.1], [-1.4, 1.2, .5], 76], room: room(14, 11, [48, 8, 60], [140, 12, 56]), light: 1.02, items: [box(-4.4, 0, .9, 6, 1.7, [30, 6, 42], 0, { goods: 1 }), box(-2, 0, .9, 6, 1.7, [30, 6, 42], 0, { goods: 2 }), box(.4, 0, .9, 6, 1.7, [30, 6, 42], 0, { goods: 3 }), box(-3, 5.1, 8, .6, 2.3, [195, 34, 66]), box(4.2, 3.2, 1, 3.6, 1.1, [140, 30, 30]), box(4.2, 2.2, .5, .5, .5, [0, 0, 16], 1.1), walk([[5.5, 3], [5.5, 3.8]], .3, t, [140, 50, 32], [30, 30, 12]), walk([[3, -3.6], [-.8, -3.6], [-.8, 3.6], [2.8, 3.4]], 1, t, [258, 24, 40], [40, 10, 12])] }),
    garage: t => ({ cam: [[-8.6, -8, 3.7], [2, 3, .3], 74], room: room(20, 18, [210, 5, 38], [210, 5, 44], 3.9), light: .92, items: [box(-3.4, 3, .6, .6, 3.9, [44, 48, 48]), box(3.4, 3, .6, .6, 3.9, [44, 48, 48]), car(-6, 6, [354, 58, 38], 'y', -1), car(0, 6, [210, 34, 30], 'y', -1), car(6, 6, [40, 6, 72], 'y', -1), car(6.4, -3, [92, 24, 30], 'x', 1), walk([[-3, 0], [3.4, 0], [3, -4]], 1, t, [28, 70, 48], [20, 20, 10])], lines: 1 }),
    house: t => ({ cam: [[11, -12, 5.4], [-1, 2, .8], 62], ground: [104, 20, 26], sky: ['#070b16', '#1d2846'], light: .55, night: 1, items: [box(-2, 8, 15, 7, 4.2, [32, 20, 52], 0, { win: 7 }), box(4, 8.4, 5, 7.8, 3, [32, 16, 44]), box(4.2, -3.6, 4, 15, .04, [220, 5, 38]), box(-6, -4, 6, 3.6, .1, [190, 64, 54]), box(-9.6, 1, 1, 1, 2.6, [120, 28, 22]), box(8.8, 2, 1, 1, 2.2, [120, 28, 22]), car(4.2, -1, [212, 50, 36], 'y', -1), walk([[1.4, -7], [1.4, 3.4], [-4, 3.4], [-4, -1]], .9, t, [0, 0, 18], [0, 0, 6])] }),
    street: t => { const n = [-1, 1].flatMap(s => [0, 1, 2, 3, 4].map(i => box(s * 17, 6 + i * 16, 12, 14, 9 + ((i * 7 + s * 3 + 9) % 5) * 5, [28 + i * 34, 12, 42], 0, { win: 6 }))); const L = 84, c = (o, v, x, col, dir) => car(x, dir > 0 ? (t * v + o) % L - 10 : L - 10 - (t * v + o) % L, col, 'y', dir); return { cam: [[-8.6, -11, 6.2], [1.4, 12, .4], 64], ground: [214, 6, 27], sky: ['#0c1526', '#66506a'], light: .66, night: 1, road: 1, items: [...n, box(-9.2, 34, 3, 90, .16, [34, 6, 48]), box(9.2, 34, 3, 90, .16, [34, 6, 48]), c(0, 9, 2.2, [0, 60, 42], 1), c(40, 9, 2.2, [210, 10, 62], 1), c(18, 11, -2.2, [46, 74, 48], -1), c(62, 11, -2.2, [220, 34, 28], -1), walk([[8.8, 2], [8.8, 26]], 1.2, t, [190, 36, 38], [20, 40, 14]), walk([[-8.8, 20], [-8.8, 6]], 1, t + 8, [340, 34, 42], [40, 60, 40])] }; },
    police: t => { const y = (t * 13) % 300 - 130, a = t * .05; return { cam: [[9 + Math.sin(a) * 7, y - 30, 78], [0, y + 5, 0], 40], ground: [214, 6, 24], light: .56, night: 1, city: 1, items: [...CITY.filter(b => Math.abs(b[1] - y) < 105).map(b => box(...b, 0, { win: 5 })), { ...car(1.8, y + 6, [0, 0, 82], 'y', 1), target: 1 }, { ...car(1.8, y - 9, [220, 14, 12], 'y', 1), siren: t }, { ...car(-1.6, y - 17, [220, 14, 12], 'y', 1), siren: t + .1 }, car(-2, 200 - (t * 9) % 330, [40, 60, 48], 'y', -1)], y } },
    news: t => { const a = t * .035; return { cam: [[Math.sin(a) * 96, -Math.cos(a) * 96, 58], [0, 8, 9], 52], ground: [44, 12, 45], sky: ['#6fb0c6', '#f2dcb6'], light: 1.08, city: 1, items: [...CITY.map(b => box(...b)), car(1.8, (t * 9) % 300 - 140, [0, 70, 46]), car(-1.8, 140 - (t * 8) % 300, [210, 20, 70], 'y', -1), car((t * 8) % 300 - 140, 1.8, [48, 80, 52], 'x', 1)] }; },
  };
  T.drawScene = (g, w, h, name, t) => {
    const s = (SCENES[name] || SCENES.street)(t), cam = new Cam(w, h, ...s.cam), L = s.light;
    if (s.sky) { const gr = g.createLinearGradient(0, 0, 0, h * .6); gr.addColorStop(0, s.sky[0]); gr.addColorStop(1, s.sky[1]); g.fillStyle = gr; } else g.fillStyle = '#0b0d10'; g.fillRect(0, 0, w, h);
    if (s.ground) { const R = s.city ? 200 : 90, st = s.city ? 20 : 10; for (let x = -R; x < R; x += st) for (let y = -R; y < R; y += st) quad(g, cam, [[x, y, 0], [x + st, y, 0], [x + st, y + st, 0], [x, y + st, 0]], shade(s.ground, L)); }
    if (s.city) for (let i = -4; i < 6; i++) { for (let k = -150; k < 190; k += 10) { quad(g, cam, [[i * 34 - .12, k, .02], [i * 34 + .12, k, .02], [i * 34 + .12, k + 4, .02], [i * 34 - .12, k + 4, .02]], 'rgba(255,236,180,.4)'); quad(g, cam, [[k, i * 34 - .12, .02], [k + 4, i * 34 - .12, .02], [k + 4, i * 34 + .12, .02], [k, i * 34 + .12, .02]], 'rgba(255,236,180,.4)'); } }
    if (s.road) for (let y = -8; y < 80; y += 6) quad(g, cam, [[-.1, y, .02], [.1, y, .02], [.1, y + 3, .02], [-.1, y + 3, .02]], 'rgba(255,236,190,.7)');
    if (s.room) { const { w: W, d: D, floor, wall, h: H } = s.room, P = cam.p; for (let x = 0; x < W; x++) for (let y = 0; y < D; y++) quad(g, cam, [[x - W / 2, y - D / 2, 0], [x + 1 - W / 2, y - D / 2, 0], [x + 1 - W / 2, y + 1 - D / 2, 0], [x - W / 2, y + 1 - D / 2, 0]], shade(floor, (x + y) % 2 ? .96 : 1.02)); const sx = P[0] > 0 ? -1 : 1; for (let x = 0; x < W; x++) quad(g, cam, [[x - W / 2, D / 2, 0], [x + 1 - W / 2, D / 2, 0], [x + 1 - W / 2, D / 2, H], [x - W / 2, D / 2, H]], shade(wall, .82)); for (let y = 0; y < D; y++) quad(g, cam, [[sx * W / 2, y - D / 2, 0], [sx * W / 2, y + 1 - D / 2, 0], [sx * W / 2, y + 1 - D / 2, H], [sx * W / 2, y - D / 2, H]], shade(wall, .66)); if (s.lines) for (const x of [-9, -3, 3, 9]) quad(g, cam, [[x - .06, 3, .02], [x + .06, 3, .02], [x + .06, 8.6, .02], [x - .06, 8.6, .02]], '#c9b45a'); }
    s.items.map(o => [o, Math.hypot(o.x - cam.p[0], o.y - cam.p[1], (o.z || 0) - cam.p[2]) - (o.h < .3 ? -50 : 0)]).sort((a, b) => b[1] - a[1]).forEach(([o]) => o.person ? person(g, cam, o, L) : o.car ? drawCar(g, cam, o, L + .12, s.night) : drawBox(g, cam, o, L));
    if (s.glint) s.glint.forEach(([x, y], i) => { for (let k = 0; k < 5; k++) { const q = cam.to([x - 1.2 + k * .6, y, 1.03]), a = .4 + .6 * Math.abs(Math.sin(t * 1.7 + k * 2 + i)); if (q) { g.fillStyle = `rgba(255,250,220,${a})`; g.fillRect(q[0] - 1.2, q[1] - 1.2, 2.6, 2.6); } } });
    if (name === 'police') { const o = s.items.find(i => i.target), q = cam.to([o.x, o.y, .8]); if (q) { g.strokeStyle = '#ffce4a'; g.lineWidth = w / 420; const r = w * .042; for (const [i, j] of [[-1, -1], [1, -1], [1, 1], [-1, 1]]) { g.beginPath(); g.moveTo(q[0] + i * r, q[1] + j * r * .45); g.lineTo(q[0] + i * r, q[1] + j * r); g.lineTo(q[0] + i * r * .45, q[1] + j * r); g.stroke(); } } }
    const v = g.createRadialGradient(w / 2, h / 2, h * .4, w / 2, h / 2, w * .66); v.addColorStop(0, 'rgba(0,0,0,0)'); v.addColorStop(1, 'rgba(0,0,0,.42)'); g.fillStyle = v; g.fillRect(0, 0, w, h);
  };
  const cache = {};
  T.sceneImage = (name, t) => { const k = name + '|' + t; if (!cache[k]) { const c = document.createElement('canvas'); c.width = 640; c.height = 400; T.drawScene(c.getContext('2d'), 640, 400, name, t); cache[k] = c.toDataURL('image/jpeg', .85); } return cache[k]; };

  // opts: { scene, name, info, clean (ohne Einblendungen), cam (Kameradaten für das Spiel) }
  class Feed {
    constructor(el, o) { this.el = el; el.classList.add('feed'); this.cv = document.createElement('canvas'); this.osd = T.el(''); el.append(this.cv, this.osd); this.g = T.inGame ? null : this.cv.getContext('2d'); this.t0 = Math.random() * 40; this.update(o); this.loop(); }
    update(o) { const ch = this.o && this.o.scene !== o.scene; this.o = o; this.el.classList.add('feed'); if (ch) this.sw = performance.now(); this.text(); this.frame(); }
    text() { const n = new Date(); this.osd.innerHTML = this.o.clean ? '' : html`<div class="osd top"><span>${this.o.name}</span><span class="rec">Live</span></div><div class="osd bot"><span>${T.date(n)} ${T.pad(n.getHours())}:${T.pad(n.getMinutes())}:${T.pad(n.getSeconds())}</span><span>${this.o.info}</span></div>`; }
    now() { return performance.now() / 1000 + this.t0; }
    frame() {
      const small = this.o.small, w = small ? 420 : 860, h = Math.round(w * 9 / 16); if (this.cv.width !== w) { this.cv.width = w; this.cv.height = h; }
      T.drawScene(this.g, w, h, this.o.scene, this.now());
      if (!this.o.clean) { this.g.fillStyle = 'rgba(0,0,0,.08)'; for (let y = 0; y < h; y += 3) this.g.fillRect(0, y, w, 1); }
      const sw = performance.now() - (this.sw || -1e4); if (sw < 260) for (let i = 0; i < 46; i++) { this.g.fillStyle = `rgba(${200 * Math.random()},${210 * Math.random()},${220 * Math.random()},.6)`; this.g.fillRect(0, Math.random() * h, w, Math.random() * h * .06); }
    }
    loop() { let n = 0; this.tm = setInterval(() => { const slow = document.documentElement.dataset.fx === 'low'; n++; if (!this.el.isConnected || !this.el.clientWidth) return; if (n % (slow ? 5 : this.o.small ? 2 : 1) === 0) this.frame(); if (n % 12 === 0) this.text(); }, 84); }
    snapshot() { return this.cv.toDataURL('image/jpeg', .85); }
    destroy() { clearInterval(this.tm); }
  }

  /* Das Spielbild als WebGL-Textur. FiveM erkennt eine 1x1-Textur an dieser Folge von
     Wrap-Einstellungen und blendet dort das Bild des Spiels ein (ohne die Oberfläche selbst). */
  class GameFeed extends Feed {
    constructor(el, o) {
      super(el, o); this.start();
      el.addEventListener('pointerdown', e => { if (e.target.closest('button')) return; let x = e.clientX, y = e.clientY; el.setPointerCapture(e.pointerId); const mv = ev => { const k = 90 / el.clientWidth / this.zoom; T.client('camTurn', { dx: -(ev.clientX - x) * k, dy: -(ev.clientY - y) * k, zoom: this.zoom }); x = ev.clientX; y = ev.clientY; }, up = () => { el.removeEventListener('pointermove', mv); }; el.addEventListener('pointermove', mv); el.addEventListener('pointerup', up, { once: true }); el.addEventListener('pointercancel', up, { once: true }); });
      el.addEventListener('wheel', e => { e.preventDefault(); this.zoom = T.clamp(this.zoom * (e.deltaY < 0 ? 1.15 : 1 / 1.15), .8, 5); T.client('camTurn', { dx: 0, dy: 0, zoom: this.zoom }); }, { passive: false });
    }
    start() { this.zoom = 1; T.client('cam', this.o.cam); }
    update(o) { const old = this.o && JSON.stringify(this.o.cam); this.o = o; this.el.classList.add('feed', 'game'); this.text(); if (old && old !== JSON.stringify(o.cam)) this.start(); }
    gl() {
      if (this.c) return this.c; const c = this.cv.getContext('webgl', { antialias: false, depth: false, stencil: false, alpha: false, desynchronized: true }); if (!c) return null;
      const sh = (type, src) => { const s = c.createShader(type); c.shaderSource(s, src); c.compileShader(s); return s; }, p = c.createProgram();
      c.attachShader(p, sh(c.VERTEX_SHADER, 'attribute vec2 a_position;attribute vec2 a_texcoord;varying vec2 v;void main(){gl_Position=vec4(a_position,0.,1.);v=a_texcoord;}'));
      c.attachShader(p, sh(c.FRAGMENT_SHADER, 'precision mediump float;varying vec2 v;uniform sampler2D t;void main(){gl_FragColor=vec4(texture2D(t,v).rgb,1.);}'));
      c.linkProgram(p); c.useProgram(p);
      const X = c.TEXTURE_2D; c.bindTexture(X, c.createTexture()); c.texImage2D(X, 0, c.RGBA, 1, 1, 0, c.RGBA, c.UNSIGNED_BYTE, new Uint8Array([12, 16, 20, 255]));
      c.texParameterf(X, c.TEXTURE_MAG_FILTER, c.NEAREST); c.texParameterf(X, c.TEXTURE_MIN_FILTER, c.NEAREST); c.texParameterf(X, c.TEXTURE_WRAP_S, c.CLAMP_TO_EDGE);
      for (const w of [c.CLAMP_TO_EDGE, c.MIRRORED_REPEAT, c.REPEAT, c.CLAMP_TO_EDGE]) c.texParameterf(X, c.TEXTURE_WRAP_T, w);
      const buf = (name, data) => { const l = c.getAttribLocation(p, name); c.bindBuffer(c.ARRAY_BUFFER, c.createBuffer()); c.bufferData(c.ARRAY_BUFFER, new Float32Array(data), c.STATIC_DRAW); c.vertexAttribPointer(l, 2, c.FLOAT, false, 0, 0); c.enableVertexAttribArray(l); };
      // Breitbild oder 4:3 so beschneiden, dass 16:9 unverzerrt bleibt
      const a = innerWidth / innerHeight / (16 / 9), u = a > 1 ? (1 - 1 / a) / 2 : 0, v = a < 1 ? (1 - a) / 2 : 0;
      buf('a_position', [-1, -1, 1, -1, -1, 1, 1, 1]); buf('a_texcoord', [u, v, 1 - u, v, u, 1 - v, 1 - u, 1 - v]);
      return this.c = c;
    }
    frame() { if (this.cv.width !== 960) { this.cv.width = 960; this.cv.height = 540; } const c = this.gl(); if (!c) return; c.viewport(0, 0, 960, 540); c.drawArrays(c.TRIANGLE_STRIP, 0, 4); c.finish(); }
    loop() { let last = 0; const go = t => { if (this.dead) return; this.raf = requestAnimationFrame(go); if (t - last < (document.documentElement.dataset.fx === 'low' ? 90 : 32) || !this.el.isConnected || !this.el.clientWidth) return; last = t; this.frame(); }; this.raf = requestAnimationFrame(go); this.tm = setInterval(() => this.text(), 1000); }
    // Verkleinert, damit das Hochladen schnell geht
    snapshot() { this.frame(); const s = document.createElement('canvas'); s.width = 720; s.height = 405; s.getContext('2d').drawImage(this.cv, 0, 0, 720, 405); let q = .7, d; do { d = s.toDataURL('image/jpeg', q); q -= .15; } while (d.length > 180000 && q > .2); return d; }
    destroy() { this.dead = true; cancelAnimationFrame(this.raf); clearInterval(this.tm); this.c?.getExtension('WEBGL_lose_context')?.loseContext(); T.client('camStop'); }
  }
  T.mounts.feed = (el, o) => T.inGame ? new GameFeed(el, o) : new Feed(el, o);
})();
