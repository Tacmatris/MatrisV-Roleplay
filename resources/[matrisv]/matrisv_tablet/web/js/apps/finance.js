(() => {
  const U = T.ui, D = T.data, S = [{ name: 'Einnahmen', color: 'var(--s1)' }, { name: 'Ausgaben', color: 'var(--s2)' }];
  T.app({
    id: 'finance', name: 'Finanzen', icon: 'chart-pie-slice', tint: 'linear-gradient(#5f6fd1,#33408f)', state: () => ({}),
    view: () => {
      const f = D.finance, m = f.months[f.months.length - 1], spent = f.budget.reduce((s, b) => s + b[1], 0), l = f.loans[0];
      return U.page({ title: 'Finanzen', body: html`${U.stats([['Einnahmen im Dezember', T.money(m[1])], ['Ausgaben', T.money(m[2])], ['Übrig', T.money(m[1] - m[2]), null, m[1] >= m[2] ? 'good' : 'bad'], ['Vermögen', T.money(D.profile.accounts.bank + D.profile.accounts.money + D.market.value()), 'Konto, Bargeld, Aktien']])}
        <div class="cols main-side"><div class="card"><h3>Letzte sechs Monate${U.legend(S)}</h3>${T.mount('chart', 'm', { type: 'bars', h: '15rem', title: 'Einnahmen und Ausgaben je Monat', fmt: T.money, series: S, groups: f.months.map(x => ({ label: x[0], v: [x[1], x[2]] })) })}</div>
        <div class="card"><h3>Budget Dezember<span class="muted small">${T.money(spent)}</span></h3>${f.budget.map(([n, v, max]) => html`<div class="budget"><span>${n}</span><span class="muted">${T.money(v)} von ${T.money(max)}</span>${U.meter(v / max * 100, v / max > .95 ? 'bad' : v / max > .8 ? 'warn' : 'good')}</div>`)}</div></div>
        <div class="cols">${U.group('Umsätze', f.tx.map(t => U.row({ title: t.who, sub: T.when(t.date), val: html`<span class="${t.amount > 0 ? 'good' : ''}">${t.amount > 0 ? '+' : ''}${T.money(t.amount)}</span>`, strong: true })))}<div>${U.group('Steuern', html`${U.row({ title: 'Steuersatz', val: f.tax.rate + ' %' })}${U.row({ title: 'Nächste Abbuchung', sub: T.date(f.tax.next), val: T.money(f.tax.due), strong: true })}`)}${U.group('Kredite', html`<div class="row"><span class="t">${l.name}<small>${T.money(l.rate)} im Monat, noch ${l.left} Raten</small><span style="margin-top:.6rem">${U.meter((1 - l.rest / l.total) * 100, 'good')}</span></span><span class="val strong">${T.money(l.rest)}</span></div>`)}</div></div>` });
    },
  });
})();
