/* Rechnungen bezahlen, Angebote der Werkstatt beantworten, selbst Rechnungen schreiben */
(() => {
  const U = T.ui, D = T.data, sum = l => l.reduce((s, b) => s + b.amount, 0);
  T.app({
    id: 'billing', name: 'Rechnungen', icon: 'receipt', tint: 'linear-gradient(#3a9a63,#1d6b40)', needs: ['bills'], state: () => ({ tab: 'open' }), param: (c, p) => c.set(p),
    view: c => {
      const open = D.bills.filter(b => !b.paid), paid = D.bills.filter(b => b.paid).sort((a, b) => b.paid - a.paid), total = sum(open), late = open.filter(b => b.due && b.due < Date.now()), of = D.offers, t = c.s.tab === 'offers' && !of.length ? 'open' : c.s.tab;
      return U.page({ title: 'Rechnungen', sub: U.seg('tab', [['open', `Offen (${open.length})`], of.length && ['offers', `Angebote (${of.length})`], ['paid', 'Bezahlt']].filter(Boolean), t), scroll: t,
        actions: html`${D.invoicing.max > 0 && U.btn('Rechnung schreiben', { act: 'write' }, { icon: 'ui:pencil-simple' })}${t === 'open' && open.length > 1 && U.btn('Alle bezahlen', { act: 'all' }, { kind: 'pri' })}`,
        body: t === 'open' ? (open.length ? html`${U.stats([['Offen', T.money(total)], late.length ? ['Überfällig', late.length, T.money(sum(late)), 'bad'] : ['Rechnungen', open.length], ['Bankkonto', T.money(D.profile.accounts.bank)]])}<div class="list">${open.map(b => html`<div class="row bill"><span class="t">${b.reason}<small>${b.from}${b.date ? `, ${T.when(b.date)}` : ''}${b.due && b.due < Date.now() ? html`, <span class="bad">überfällig</span>` : ''}</small></span><span class="val strong">${T.money(b.amount)}</span>${U.btn('Bezahlen', { act: 'pay', id: b.id }, { kind: 'pri' })}</div>`)}</div>` : U.empty('seal-check', 'Alles bezahlt', 'Neue Rechnungen erscheinen hier und in der Dynamic Island.'))
          : t === 'offers' ? of.map(o => html`<div class="card"><h3>${o.from}${U.plate(o.plate)}</h3>${U.table([['Position'], ['Betrag', 1]], [...o.items.map(i => [i[0], T.money(i[1])]), [html`<b>Summe</b>`, html`<b>${T.money(o.sum)}</b>`]])}<p class="muted small" style="margin:.8rem 0">${o.no}, ${T.when(o.date)}. Nach der Zusage repariert die Werkstatt und schickt dir die Rechnung.</p><div class="btns">${U.btn('Annehmen', { act: 'answer', id: o.id, yes: 1 }, { kind: 'pri' })}${U.btn('Ablehnen', { act: 'answer', id: o.id }, { kind: 'danger' })}</div></div>`)
          : U.table([['Rechnung'], ['Von'], ['Bezahlt am'], ['Betrag', 1]], paid.map(b => [b.reason, b.from, T.date(b.paid), T.money(b.amount)]), 'Noch keine bezahlten Rechnungen') });
    },
    actions: {
      pay: async (c, d) => { const b = D.bills.find(x => String(x.id) === d.id), a = D.profile.accounts; if (!b) return; if (a.bank < b.amount) return T.toast(`Auf dem Konto fehlen ${T.money(b.amount - a.bank)}.`, 'bad'); const r = await T.run('bills:pay', { id: b.id }, `${T.money(b.amount)} bezahlt`); if (!r) return false; b.paid = Date.now(); a.bank = r.bank ?? a.bank - b.amount; T.sound.ok(); T.emit('data'); return true; },
      all: c => { const o = D.bills.filter(b => !b.paid); c.sheet('Alle Rechnungen bezahlen?', () => html`<p style="margin-bottom:1.2rem">${o.length} Rechnungen, zusammen <b>${T.money(sum(o))}</b> vom Bankkonto.</p>${U.btn('Alle bezahlen', { act: 'doAll' }, { kind: 'pri block' })}`); },
      doAll: async c => { c.closeSheet(); for (const b of D.bills.filter(x => !x.paid)) if (!await c.def.actions.pay(c, { id: String(b.id) })) break; },
      answer: async (c, d) => { const ids = d.id; if (await T.run('offers:answer', { id: ids, yes: !!d.yes }, d.yes ? 'Angebot angenommen' : 'Angebot abgelehnt')) c.render(); },
      write: c => c.sheet('Rechnung schreiben', () => D.nearby.length ? html`<form data-submit="send">${U.person('An', 'target')}${U.field('Grund', 'label', { req: true, ph: 'Zum Beispiel: Personenschutz, 2 Stunden' })}${U.field('Betrag in $', 'amount', { type: 'number', req: true, extra: ` min="1" max="${D.invoicing.max}" step="1"` })}${D.invoicing.company && html`<div class="list" style="margin-bottom:1rem">${U.check(`Für ${D.invoicing.company}`, 'company', 'Das Geld landet in der Firmenkasse.', true)}</div>`}${U.btn('Rechnung senden', {}, { type: 'submit', kind: 'pri block' })}</form>` : U.empty('user', 'Niemand in der Nähe', 'Der Empfänger muss neben dir stehen.')),
      send: async (c, d) => { if (await T.run('bills:write', { target: +d.target, label: d.label, amount: Math.floor(+d.amount), company: !!d.company }, 'Rechnung gesendet')) c.closeSheet(); },
    },
  });
})();
