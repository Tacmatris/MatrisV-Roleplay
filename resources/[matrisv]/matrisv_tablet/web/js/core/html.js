/* Sichere HTML-Vorlagen: html`...` maskiert jeden eingesetzten Wert.
   Nur andere html`...`-Ergebnisse und T.raw() kommen unmaskiert durch.
   Wichtig, weil Mails, Notizen und Namen von anderen Spielern stammen. */
window.T = window.T || {};
(() => {
  class Raw { constructor(s) { this.s = s; } toString() { return this.s; } }
  const MAP = { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' };
  T.esc = v => String(v).replace(/[&<>"']/g, m => MAP[m]);
  T.raw = s => new Raw(String(s));
  const val = v => v == null || v === false || v === true ? '' : v instanceof Raw ? v.s : Array.isArray(v) ? v.map(val).join('') : T.esc(v);
  window.html = (parts, ...vals) => new Raw(parts.reduce((out, p, i) => out + p + (i < vals.length ? val(vals[i]) : ''), ''));
  T.icon = (name, cls = '') => {
    if (!T.iconPaths[name]) { console.warn('Icon fehlt:', name); return T.raw(''); }
    return T.raw(`<svg class="ic ${cls}" viewBox="0 0 256 256" aria-hidden="true">${T.iconPaths[name]}</svg>`);
  };
  // data-Attribute aus einem Objekt
  T.data$ = o => T.raw(Object.entries(o || {}).filter(([, v]) => v != null && v !== false).map(([k, v]) => ` data-${k}="${T.esc(v)}"`).join(''));
  T.el = (markup, tag = 'div', cls = '') => { const e = document.createElement(tag); e.className = cls; e.innerHTML = markup; return e; };
  T.$ = (s, r = document) => r.querySelector(s);
  T.$$ = (s, r = document) => [...r.querySelectorAll(s)];
  // Nur echte Web-Adressen in src/href/CSS zulassen
  T.safeUrl = u => { try { const x = new URL(u, location.href); return ['https:', 'http:', 'data:', 'nui:', 'file:'].includes(x.protocol) && !(x.protocol === 'data:' && !/^data:image\//.test(u)) ? x.href.replace(/["'()\\]/g, encodeURIComponent) : ''; } catch { return ''; } };

  // Formatierung
  const nf = new Intl.NumberFormat('de-DE', { maximumFractionDigits: 0 }), nf2 = new Intl.NumberFormat('de-DE', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
  const pad = n => String(n).padStart(2, '0');
  T.pad = pad;
  T.num = n => nf.format(n);
  T.money = (n, dec) => (n < 0 ? '−' : '') + (dec ? nf2 : nf).format(Math.abs(n)) + '\u00a0$';
  T.pct = n => (n > 0 ? '+' : n < 0 ? '−' : '') + nf2.format(Math.abs(n)) + '\u00a0%';
  T.time = d => { d = new Date(d); if (T.settings && !T.settings.clock24) { const h = d.getHours(); return `${h % 12 || 12}:${pad(d.getMinutes())}\u00a0${h < 12 ? 'AM' : 'PM'}`; } return `${pad(d.getHours())}:${pad(d.getMinutes())}`; };
  T.date = d => { d = new Date(d); return `${pad(d.getDate())}.${pad(d.getMonth() + 1)}.${d.getFullYear()}`; };
  T.dayKey = d => { d = new Date(d); return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`; };
  T.longDate = d => new Date(d).toLocaleDateString('de-DE', { weekday: 'long', day: 'numeric', month: 'long' });
  T.when = d => { const diff = (Date.now() - d) / 6e4; if (diff < 1) return 'jetzt'; if (diff < 60) return `vor ${Math.floor(diff)} Min.`; if (T.dayKey(d) === T.dayKey(Date.now())) return T.time(d); if (T.dayKey(d) === T.dayKey(Date.now() - 864e5)) return 'Gestern'; return T.date(d); };
  T.uid = () => Date.now().toString(36) + Math.random().toString(36).slice(2, 7);
  T.clamp = (v, a, b) => Math.min(b, Math.max(a, v));
})();
