/* Diagramme: Linie/Fläche und gruppierte Balken, jeweils mit Ablesehilfe beim Überfahren */
(() => {
  const nice = (min, max, n = 4) => { const span = max - min || 1, step0 = span / n, mag = 10 ** Math.floor(Math.log10(step0)), step = [1, 2, 2.5, 5, 10].map(m => m * mag).find(s => s >= step0), a = Math.floor(min / step) * step, out = []; for (let v = a; v <= max + step * .999; v += step) out.push(+v.toFixed(6)); return out; };
  class Chart {
    constructor(el, o) {
      this.el = el; el.classList.add('chart'); el.style.height = o.h || '14rem'; this.hover = null;
      el.addEventListener('pointermove', e => { this.hover = (e.clientX - el.getBoundingClientRect().left) / this.k(); this.draw(); });
      el.addEventListener('pointerleave', () => { this.hover = null; this.draw(); });
      this.ro = new ResizeObserver(() => this.draw()); this.ro.observe(el); this.update(o);
    }
    k() { return this.el.getBoundingClientRect().width / this.el.clientWidth || 1; }
    update(o) { this.o = o; this.el.classList.add('chart'); this.draw(); }
    destroy() { this.ro.disconnect(); }
    draw() {
      const w = this.el.clientWidth, h = this.el.clientHeight; if (w < 20 || h < 10) return;
      this.el.innerHTML = this.o.type === 'bars' ? this.bars(w, h) : this.line(w, h);
    }
    line(w, h) {
      const { points, fmt = T.num, label, color = 'var(--accent)', spark } = this.o, rem = parseFloat(getComputedStyle(document.documentElement).fontSize);
      if (!points || points.length < 2) return '';
      const vs = points.map(p => p.v), ticks = spark ? null : nice(Math.min(...vs), Math.max(...vs)), lo = ticks ? ticks[0] : Math.min(...vs), hi = ticks ? ticks[ticks.length - 1] : Math.max(...vs);
      const L = 0, R = spark ? 0 : rem * 4.2, Tp = rem * .5, B = spark ? rem * .2 : rem * 1.7, X = i => L + i / (points.length - 1) * (w - L - R), Y = v => Tp + (1 - (v - lo) / (hi - lo || 1)) * (h - Tp - B);
      const d = 'M' + points.map((p, i) => X(i).toFixed(1) + ' ' + Y(p.v).toFixed(1)).join('L'), id = 'g' + Math.round(w) + Math.round(h);
      let s = `<svg height="${h}" viewBox="0 0 ${w} ${h}" role="img" aria-label="${T.esc(this.o.title || 'Verlauf')}"><defs><linearGradient id="${id}" x1="0" y1="0" x2="0" y2="1"><stop stop-color="${color}" stop-opacity=".24"/><stop offset="1" stop-color="${color}" stop-opacity="0"/></linearGradient></defs>`;
      if (ticks) { s += ticks.map(t => `<line class="grid" x1="0" x2="${w - R}" y1="${Y(t)}" y2="${Y(t)}"/><text x="${w}" y="${Y(t) + rem * .28}" text-anchor="end">${T.esc(fmt(t))}</text>`).join(''); const n = 4; for (let k = 0; k <= n; k++) { const i = Math.round(k / n * (points.length - 1)); s += `<text x="${X(i)}" y="${h - rem * .1}" text-anchor="${k === 0 ? 'start' : k === n ? 'end' : 'middle'}">${T.esc(label(points[i], i))}</text>`; } }
      s += `<path d="${d}L${X(points.length - 1)} ${h - B}L${L} ${h - B}Z" fill="url(#${id})"/><path d="${d}" fill="none" stroke="${color}" stroke-width="2" stroke-linejoin="round"/>`;
      let tip = '';
      if (this.hover != null && !spark) { const i = T.clamp(Math.round((this.hover - L) / (w - L - R) * (points.length - 1)), 0, points.length - 1), p = points[i]; s += `<line x1="${X(i)}" x2="${X(i)}" y1="${Tp}" y2="${h - B}" stroke="var(--ink-3)"/><circle cx="${X(i)}" cy="${Y(p.v)}" r="5" fill="${color}" stroke="var(--surface)" stroke-width="2"/>`; tip = `<div class="tip" style="left:${T.clamp(X(i), rem * 4, w - rem * 4)}px;top:${Math.max(rem * 2.4, Y(p.v) - rem * .8)}px">${T.esc(fmt(p.v))}<span>${T.esc(label(p, i))}</span></div>`; }
      return s + '</svg>' + tip;
    }
    bars(w, h) {
      const { groups, series, fmt = T.num } = this.o, rem = parseFloat(getComputedStyle(document.documentElement).fontSize), max = Math.max(100, ...groups.flatMap(g => g.v)), ticks = nice(0, max, 3), hi = ticks[ticks.length - 1];
      const R = rem * 4.2, Tp = rem * .5, B = rem * 1.7, gw = (w - R) / groups.length, bw = Math.min(rem * 1.5, gw * .7 / series.length), Y = v => Tp + (1 - v / hi) * (h - Tp - B), act = this.hover == null ? -1 : Math.floor(this.hover / gw);
      let s = `<svg height="${h}" viewBox="0 0 ${w} ${h}" role="img" aria-label="${T.esc(this.o.title || 'Vergleich')}">` + ticks.map(t => `<line class="grid" x1="0" x2="${w - R}" y1="${Y(t)}" y2="${Y(t)}"/><text x="${w}" y="${Y(t) + rem * .28}" text-anchor="end">${T.esc(fmt(t))}</text>`).join('');
      groups.forEach((g, i) => { const x0 = gw * i + gw / 2 - (bw * series.length + 2 * (series.length - 1)) / 2; g.v.forEach((v, j) => { const x = x0 + j * (bw + 2), y = Y(v), bh = h - B - y, r = Math.min(4, bh, bw / 2); if (bh > .5) s += `<path d="M${x} ${h - B}V${y + r}Q${x} ${y} ${x + r} ${y}H${x + bw - r}Q${x + bw} ${y} ${x + bw} ${y + r}V${h - B}Z" fill="${series[j].color}" opacity="${act < 0 || act === i ? 1 : .4}"/>`; }); s += `<text x="${gw * i + gw / 2}" y="${h - rem * .1}" text-anchor="middle">${T.esc(g.label)}</text>`; });
      const g = groups[act];
      return s + '</svg>' + (g ? `<div class="tip" style="left:${T.clamp(gw * act + gw / 2, rem * 5, w - rem * 5)}px;top:${Math.max(rem * (1.6 + series.length * 1.3), Y(Math.max(...g.v)) - rem * .4)}px">${g.v.map((v, j) => T.esc(series[j].name + ' ' + fmt(v))).join('<br>')}</div>` : '');
    }
  }
  T.mounts.chart = (el, o) => new Chart(el, o);
  T.ui.legend = series => html`<div class="legend">${series.map(s => html`<span><i style="background:${s.color}"></i>${s.name}</span>`)}</div>`;
})();
