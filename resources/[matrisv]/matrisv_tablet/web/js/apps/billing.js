(() => {
  const U = T.ui, D = T.data;
  T.app({
    id: 'billing', name: 'Rechnungen', icon: 'receipt', tint: 'linear-gradient(#3a9a63,#1d6b40)', needs: ['bills'], state: () => ({ tab: 'open' }),
    view: c => {
      const open = D.bills.filter(b => !b.paid), paid = D.bills.filter(b => b.paid).sort((a, b) => b.paid - a.paid), sum = open.reduce((s, b) => s + b.amount, 0), late = open.filter(b => b.due && b.due < Date.now());
      return U.page({ title: 'Rechnungen', sub: U.seg('tab', [['open', `Offen (${open.length})`], ['paid', 'Bezahlt']], c.s.tab), actions: open.length > 1 && U.btn(`Alle bezahlen`, { act: 'all' }, { kind: 'pri' }),
        body: c.s.tab === 'open' ? (open.length ? html`${U.stats([['Offen', T.money(sum)], ['Überfällig', late.length, late.length ? T.money(late.reduce((s, b) => s + b.amount, 0)) : 'Alles im Rahmen', late.length ? 'bad' : ''], ['Bankkonto', T.money(D.profile.accounts.bank)]])}<div class="list">${open.map(b => html`<div class="row bill"><span class="t">${b.reason}<small>${b.from}${b.due ? html`, <span class="${b.due < Date.now() ? 'bad' : ''}">${b.due < Date.now() ? 'überfällig seit ' : 'fällig am '}${T.date(b.due)}</span>` : ''}</small></span><span class="val strong">${T.money(b.amount)}</span>${U.btn('Bezahlen', { act: 'pay', id: b.id }, { kind: 'pri' })}</div>`)}</div>` : U.empty('seal-check', 'Alles bezahlt', 'Neue Rechnungen erscheinen hier und in der Dynamic Island.'))
          : U.table([['Rechnung'], ['Von'], ['Bezahlt am'], ['Betrag', 1]], paid.map(b => [b.reason, b.from, T.date(b.paid), T.money(b.amount)]), 'Noch keine bezahlten Rechnungen') });
    },
    actions: {
      pay: async (c, d) => { const b = D.bills.find(x => String(x.id) === d.id), a = D.profile.accounts; if (a.bank < b.amount) return T.toast(`Auf dem Konto fehlen ${T.money(b.amount - a.bank)}.`, 'bad'); const r = await T.run('bills:pay', { id: b.id }, `${T.money(b.amount)} bezahlt`); if (!r) return; b.paid = Date.now(); a.bank = r.bank ?? a.bank - b.amount; T.sound.ok(); T.emit('data'); },
      all: c => { const o = D.bills.filter(b => !b.paid); c.sheet('Alle Rechnungen bezahlen?', () => html`<p style="margin-bottom:1.2rem">${o.length} Rechnungen, zusammen <b>${T.money(o.reduce((s, b) => s + b.amount, 0))}</b> vom Bankkonto.</p>${U.btn('Alle bezahlen', { act: 'doAll' }, { kind: 'pri block' })}`); },
      doAll: async c => { c.closeSheet(); for (const b of D.bills.filter(x => !x.paid)) await c.def.actions.pay(c, { id: String(b.id) }); },
    },
  });
})();
