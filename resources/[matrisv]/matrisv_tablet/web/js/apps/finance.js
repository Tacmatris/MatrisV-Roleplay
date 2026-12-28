/* Finanzen: Einnahmen, Ausgaben, Budgets, Steuern und Kredite */
(() => {
  const U = T.ui, D = T.data, S = [{ name: 'Einnahmen', color: 'var(--s1)' }, { name: 'Ausgaben', color: 'var(--s2)' }];
  T.txRow = t => U.row({ title: t.who, sub: T.when(t.date), val: html`<span class="${t.amount > 0 ? 'good' : ''}">${t.amount > 0 ? '+' : ''}${T.money(t.amount)}</span>`, strong: true });
  T.app({
    id: 'finance', name: 'Finanzen', icon: 'chart-pie-slice', tint: 'linear-gradient(#5f6fd1,#33408f)', live: ['market'], state: () => ({}),
    view: () => {
      const f = D.finance, m = f.months[f.months.length - 1] || ['', 0, 0], spent = f.budget.reduce((s, b) => s + b[1], 0), l = f.loans[0], cr = f.credit, a = D.profile.accounts;
      const loans = cr && U.group('Kredit', l ? html`<div class="row"><span class="t">${l.name}<small>${T.money(l.rate)} je Rate, noch ${l.left} ${l.left === 1 ? 'Rate' : 'Raten'}, nächste ${T.date(l.due)} um ${T.time(l.due)}</small><span style="margin-top:.6rem">${U.meter((1 - l.rest / l.total) * 100, 'good')}</span></span><span class="val strong">${T.money(l.rest)}</span></div><div class="row"><span class="t muted">Restbetrag auf einmal zahlen</span>${U.btn('Ablösen', { act: 'repay', id: l.id })}</div>` : html`<div class="row"><span class="t">Bis zu ${T.money(cr.max)}<small>${cr.interest} % Zinsen, ${cr.instalments} Raten, alle ${cr.hours} Stunden eine</small></span>${U.btn('Beantragen', { act: 'loan' }, { kind: 'pri' })}</div>`);
      return U.page({ title: 'Finanzen', actions: T.allowed(T.apps.bank) && U.btn('Überweisen', { act: '$open', app: 'bank' }, { icon: 'paper-plane-tilt' }), body: html`${U.stats([[`Einnahmen im ${m[0]}`, T.money(m[1])], ['Ausgaben', T.money(m[2])], ['Übrig', T.money(m[1] - m[2]), null, m[1] >= m[2] ? 'good' : 'bad'], ['Vermögen', T.money(a.bank + a.money + D.market.value()), 'Konto, Bargeld, Aktien']])}
        <div class="cols main-side"><div class="card"><h3>Letzte sechs Monate${U.legend(S)}</h3>${T.mount('chart', 'm', { type: 'bars', h: '15rem', title: 'Einnahmen und Ausgaben je Monat', fmt: T.money, series: S, groups: f.months.map(x => ({ label: x[0], v: [x[1], x[2]] })) })}</div>
        <div class="card"><h3>Budget ${m[0]}<span class="muted small">${T.money(spent)}</span></h3>${f.budget.map(([n, v, max]) => html`<button class="budget" data-act="budget" data-cat="${n}" title="Grenze ändern"><span>${n}</span><span class="muted">${T.money(v)}${max ? ` von ${T.money(max)}` : ''}</span>${max ? U.meter(v / max * 100, v / max > .95 ? 'bad' : v / max > .8 ? 'warn' : 'good') : html`<small class="muted">Grenze festlegen</small>`}</button>`)}</div></div>
        <div class="${f.tax || cr ? 'cols' : ''}">${U.group('Umsätze', f.tx.length ? f.tx.map(T.txRow) : html`<div class="row"><span class="t muted">Noch keine Umsätze</span></div>`)}${(f.tax || cr) && html`<div>${f.tax && U.group('Steuern', html`${U.row({ title: 'Steuersatz auf Gehalt', val: f.tax.rate + ' %' })}${U.row({ title: 'Diesen Monat bezahlt', val: T.money(f.tax.paid), strong: true })}`)}${loans}</div>`}</div>` });
    },
    actions: {
      budget: (c, d) => { const b = D.finance.budget.find(x => x[0] === d.cat); c.sheet(`Budget ${b[0]}`, () => html`<form data-submit="saveBudget" data-cat="${b[0]}">${U.field('Grenze im Monat in $', 'amount', { type: 'number', value: b[2] || '', extra: ' min="0" step="1"' })}<p class="muted small" style="margin-bottom:1rem">Leer oder 0 heißt: keine Grenze.</p>${U.btn('Speichern', {}, { type: 'submit', kind: 'pri block' })}</form>`); },
      saveBudget: async (c, d) => { const n = Math.floor(+d.amount) || 0; if (await T.run('finance:budget', { cat: d.cat, amount: n }, 'Budget gespeichert')) { D.finance.budget.find(x => x[0] === d.cat)[2] = n; c.closeSheet(); c.render(); } },
      loan: c => { const k = D.finance.credit; c.sheet('Kredit beantragen', () => html`<form data-submit="takeLoan">${U.field(`Betrag, höchstens ${T.money(k.max)}`, 'amount', { type: 'number', req: true, extra: ` min="1000" max="${k.max}" step="1"` })}<p class="muted small" style="margin-bottom:1rem">Zurück zahlst du den Betrag plus ${k.interest} % in ${k.instalments} Raten. Die Bank bucht alle ${k.hours} Stunden eine Rate ab.</p>${U.btn('Kredit aufnehmen', {}, { type: 'submit', kind: 'pri block' })}</form>`); },
      takeLoan: async (c, d) => { if (await T.run('loan:take', { amount: Math.floor(+d.amount) }, 'Der Kredit ist auf deinem Konto')) { T.sound.ok(); c.closeSheet(); } },
      repay: async (c, d) => { await T.run('loan:repay', { id: d.id }, 'Kredit abgelöst'); },
    },
  });
})();
