(() => {
  T.batteryIcon = () => { const d = T.device; return html`<span class="battery ${d.charging ? 'charging' : T.saverActive() ? 'saver' : d.battery < 15 ? 'low' : ''}"><b><i style="width:${Math.max(8, d.battery)}%"></i></b></span>`; };
  T.drawStatus = () => {
    const d = T.device, s = T.settings, n = T.now();
    T.$('#statusbar').innerHTML = html`<button data-panel="notif" aria-label="Mitteilungen öffnen"><span>${T.time(n)}</span><span>${n.toLocaleDateString('de-DE', { weekday: 'short', day: 'numeric', month: 'short' })}</span></button><button data-panel="cc" aria-label="Kontrollzentrum öffnen">${s.dnd && T.icon('moon')}${s.muted && T.icon('speaker-slash')}${T.icon('cell-signal-full')}${T.icon('wifi-high')}<span>${d.battery} %</span>${T.batteryIcon()}${d.charging && T.icon('lightning')}</button>`;
  };
  for (const e of ['settings', 'device']) T.on(e, () => T.drawStatus());
  // Klick öffnet, Ziehen nach unten zieht das Panel mit
  T.$('#statusbar').addEventListener('pointerdown', e => {
    const b = e.target.closest('[data-panel]'); if (!b) return; const which = b.dataset.panel, y0 = e.clientY, h = T.$('#screen').getBoundingClientRect().height * .45; let moved = 0;
    if (T.panels.current) { T.panels.close(); return; }
    const mv = ev => { moved = ev.clientY - y0; if (moved > 6) { T.panels.show(which, T.clamp(moved / h, 0, 1)); } };
    const up = () => { removeEventListener('pointermove', mv); removeEventListener('pointerup', up); removeEventListener('pointercancel', up); if (moved > 6 && moved < h * .3) T.panels.close(); else T.panels.show(which); };
    addEventListener('pointermove', mv); addEventListener('pointerup', up); addEventListener('pointercancel', up);
  });
  T.$('#statusbar').addEventListener('keydown', e => { const b = e.target.closest('[data-panel]'); if (b && (e.key === 'Enter' || e.key === ' ')) { e.preventDefault(); T.panels.current ? T.panels.close() : T.panels.show(b.dataset.panel); } });
})();
