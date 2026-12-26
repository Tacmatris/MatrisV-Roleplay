(() => {
  const U = T.ui, D = T.data; let nonce = '', until = 0;
  // Der Code wechselt alle 30 Sekunden, Screenshots sind dadurch wertlos
  const fresh = () => { if (Date.now() > until) { nonce = Math.random().toString(36).slice(2, 10).toUpperCase(); until = Date.now() + 3e4; } };
  const qr = text => { const q = qrcode(0, 'M'); q.addData(text); q.make(); const n = q.getModuleCount(); let d = ''; for (let y = 0; y < n; y++) for (let x = 0; x < n; x++) if (q.isDark(y, x)) d += `M${x} ${y}h1v1h-1z`; return T.raw(`<svg class="qr" viewBox="-2 -2 ${n + 4} ${n + 4}" shape-rendering="crispEdges" role="img" aria-label="QR-Code"><path fill="#fff" d="M-2 -2h${n + 4}v${n + 4}h-${n + 4}z"/><path d="${d}" fill="#0d1115"/></svg>`); };
  T.app({
    id: 'checkin', name: 'Check-in', icon: 'qr-code', tint: 'linear-gradient(#3c454e,#171c21)', state: () => ({ sel: '' }), open: c => c.every(1000, () => { const old = nonce; fresh(); if (old !== nonce) c.live(); const e = T.$('.qr-left', c.el); if (e) e.textContent = Math.max(0, Math.ceil((until - Date.now()) / 1000)) + ' Sek.'; }),
    view: c => {
      fresh(); const L = D.checkin, p = L.passes.find(x => x.id === c.s.sel) || L.passes[0];
      return U.split({ title: 'Check-in', side: html`<div class="passes">${L.passes.map(x => html`<button class="pass ${x === p ? 'on' : ''}" style="background:${x.color}" data-set="sel" data-val="${x.id}"><span>${x.kind}</span><b>${x.title}</b><small>${x.sub}</small></button>`)}</div>${U.group('Zuletzt', L.log.map(l => U.row({ icon: 'check-circle', tint: '#2f7a45', title: l.title, sub: T.when(l.date) })))}`,
        main: html`<div class="qrwrap">${qr(`MV|${p.id}|${D.profile.id}|${nonce}`)}<h2>${p.title}</h2><p class="muted">${p.sub}</p><p class="small muted">Neuer Code in <b class="qr-left">${Math.max(0, Math.ceil((until - Date.now()) / 1000))} Sek.</b></p><div class="btns">${U.btn('Per NFC einchecken', { act: 'nfc', id: p.id }, { kind: 'pri', icon: 'ui:contactless-payment' })}${U.btn('Am Stand bezahlen', { act: 'pay' }, { icon: 'coins' })}</div></div>`, mainTitle: p.kind, open: !!c.s.sel });
    },
    actions: {
      nfc: async (c, d) => { const p = D.checkin.passes.find(x => x.id === d.id); if (await T.run('checkin:nfc', { id: p.id, nonce }, `Eingecheckt: ${p.title}`)) { T.sound.ok(); D.checkin.log.unshift({ title: p.title, date: Date.now(), ok: true }); c.render(); } },
      pay: c => c.sheet('Am Stand bezahlen', () => html`<form data-submit="doPay">${U.field('Betrag in $', 'amount', { type: 'number', req: true, extra: ' min="1" step="1"' })}<p class="muted small" style="margin-bottom:1rem">Halte das Tablet nach dem Bestätigen an das Kassengerät.</p>${U.btn('Betrag freigeben', {}, { type: 'submit', kind: 'pri block' })}</form>`),
      doPay: async (c, d) => { const n = Math.floor(+d.amount); if (!(n > 0) || n > D.profile.accounts.bank) return T.toast('Der Betrag übersteigt dein Guthaben.', 'bad'); if (await T.run('checkin:pay', { amount: n }, `${T.money(n)} freigegeben`)) { D.profile.accounts.bank -= n; D.checkin.log.unshift({ title: `Zahlung, ${T.money(n)}`, date: Date.now(), ok: true }); c.closeSheet(); T.sound.ok(); T.emit('data'); } },
    },
  });
})();
