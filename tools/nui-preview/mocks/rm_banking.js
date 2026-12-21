/* Beispieldaten: rm_banking (Ansicht 'bank') */
(() => {
  const P = window.Preview;
  const now = P.now();
  const D = 86400;
  const st = {
    bank: { key: 'valentine', label: 'Bank von Valentine' }, cash: 18450, tellerPresent: true,
    me: { cid: 'char:2001', name: 'Arthur Callahan' },
    flags: { teller: true, loanApprove: true, manage: true, freeze: true, vault: true },
    limits: { maxDeposit: 500000, withdrawDaily: 200000, withdrawUsed: 35000, transferMax: 1000000, transferFeeBp: 50, transferFeeMin: 25, transferFeeMax: 2500,
      transfersLeft: 18, maxShared: 2, chequeMin: 500, chequeMax: 500000, chequeFee: 50 },
    accounts: [
      { number: 'MV-10482231', label: 'Girokonto', kind: 'personal', role: 'owner', balance: 284730, canWithdraw: true, salaryToBank: true },
      { number: 'MV-55102977', label: 'Ranch Kasse', kind: 'shared', role: 'owner', balance: 912000, canWithdraw: true, members: [
        { cid: 'char:2001', name: 'Arthur Callahan', role: 'owner', canWithdraw: true, online: true },
        { cid: 'char:2002', name: 'Mary-Beth Gaskill', role: 'member', canWithdraw: true, online: false },
        { cid: 'char:2003', name: 'Lenny Summers', role: 'member', canWithdraw: false, online: true }] },
      { number: 'MV-77310045', label: 'Saloon-Stammtisch', kind: 'shared', role: 'member', balance: 4100, canWithdraw: false, frozen: true, frozenReason: 'Anordnung Sheriff Malloy (Az. 89-112)' },
    ],
    cheques: [
      { slot: 5, amount: 12500, issuer: 'Leopold Strauss', payee: 'Arthur Callahan', from: 'MV-30018822', validUntil: now + 6 * D, status: 'valid' },
      { slot: 6, amount: 4000, issuer: 'Arthur Callahan', payee: null, from: 'MV-10482231', validUntil: now - D, status: 'expired', mine: true },
      { slot: 8, amount: 50000, issuer: 'Cornwall Kerosene', payee: null, from: 'MV-00000001', validUntil: now + D, status: 'forged' },
    ],
    loans: {
      score: 64, installmentDays: 7, lateFeeBp: 500, defaultAfter: 3, bankerOnDuty: true,
      products: [
        { key: 'small', label: 'Kleinkredit', min: 5000, max: 50000, minWeeks: 2, maxWeeks: 8, rateBp: 150, minScore: 30, npc: true },
        { key: 'farm', label: 'Landwirtschaftskredit', min: 50000, max: 300000, minWeeks: 6, maxWeeks: 20, rateBp: 90, minScore: 55 },
      ],
      list: [
        { id: 31, label: 'Kleinkredit', principal: 30000, paid: 12600, total: 33600, due: 4200, nextDue: now + 3 * D, status: 'active', missed: 0 },
        { id: 34, label: 'Landwirtschaftskredit', principal: 150000, paid: 0, total: 170250, due: 0, status: 'pending' },
        { id: 22, label: 'Kleinkredit', principal: 10000, paid: 10900, total: 10900, status: 'repaid' },
      ],
    },
    boxes: { enabled: true, rent: 1500, maxWeeks: 4, graceDays: 3, here: { id: 7, state: 'grace', paidUntil: now - D },
      list: [{ id: 7, bankLabel: 'Bank von Valentine', paidUntil: now - D, state: 'grace' }, { id: 12, bankLabel: 'Bank von Saint Denis', paidUntil: now + 9 * D, state: 'active' }] },
  };
  const rows = [
    { id: 120, at: now - 600, kind: 'transfer_out', memo: 'Pacht März', counter: 'MV-90011223', delta: -25000, balance: 284730 },
    { id: 119, at: now - 600, kind: 'fee', memo: 'Überweisungsgebühr', delta: -125, balance: 309730 },
    { id: 118, at: now - 3 * 3600, kind: 'salary', memo: 'Lohn Mietstall Valentine', delta: 11000, balance: 309855 },
    { id: 117, at: now - D, kind: 'cash_in', memo: '', delta: 50000, balance: 298855 },
    { id: 116, at: now - 2 * D, kind: 'loan_payment', memo: 'Kredit #31', delta: -4200, balance: 248855 },
    { id: 115, at: now - 3 * D, kind: 'cheque_in', memo: 'Scheck von L. Strauss', counter: 'MV-30018822', delta: 7500, balance: 253055 },
  ];
  const ov = () => P.ok(st);
  const acc = (n) => st.accounts.find((a) => a.number === n);
  const fee = (a) => Math.min(st.limits.transferFeeMax, Math.max(st.limits.transferFeeMin, Math.floor(a * st.limits.transferFeeBp / 10000)));

  P.define({
    title: 'Bank',
    errors: ['insufficient_funds', 'account_frozen', 'daily_limit', 'unknown_account', 'no_capability', 'signoff_requested'],
    scenes: [
      { label: 'Kunde mit Personalrechten', view: 'bank', data: () => st },
      { label: 'Kunde (ohne Personal)', view: 'bank', data: () => Object.assign({}, st, { flags: {}, tellerPresent: false }) },
      { label: 'Neukunde', view: 'bank', data: () => Object.assign({}, st, { flags: {}, accounts: [st.accounts[0]], cheques: [],
        loans: Object.assign({}, st.loans, { list: [] }), boxes: Object.assign({}, st.boxes, { here: null, list: [] }) }) },
    ],
    calls: {
      deposit(n, amount) {
        if (amount > st.cash) return P.fail('insufficient_funds');
        st.cash -= amount; acc(n).balance += amount; return ov();
      },
      withdraw(n, amount) {
        const a = acc(n);
        if (a.frozen) return P.fail('account_frozen');
        if (amount > a.balance) return P.fail('insufficient_funds');
        if (st.limits.withdrawUsed + amount > st.limits.withdrawDaily) return P.fail('daily_limit');
        a.balance -= amount; st.cash += amount; st.limits.withdrawUsed += amount; return ov();
      },
      setSalary(v) { st.accounts[0].salaryToBank = !!v; return ov(); },
      transfer(from, to, amount) {
        if (!/^MV-\d{8}$/.test(String(to))) return P.fail('unknown_account');
        const a = acc(from);
        if (a.balance < amount + fee(amount)) return P.fail('insufficient_funds');
        a.balance -= amount + fee(amount); st.limits.transfersLeft -= 1;
        rows.unshift({ id: rows[0].id + 1, at: P.now(), kind: 'transfer_out', memo: '', counter: to, delta: -amount, balance: a.balance });
        return ov();
      },
      statement(n) { return P.ok({ number: n, rows: n === 'MV-10482231' ? rows : rows.slice(0, 2), more: false }); },
      sharedCreate(label) {
        if (!label || label.trim().length < 3) return P.fail('invalid_input');
        st.accounts.push({ number: 'MV-6' + String(Date.now()).slice(-7), label: label.trim(), kind: 'shared', role: 'owner', balance: 0, canWithdraw: true,
          members: [{ cid: st.me.cid, name: st.me.name, role: 'owner', canWithdraw: true, online: true }] });
        return ov();
      },
      async sharedAdd(n, id, cw) {
        await P.sleep(1200);
        acc(n).members.push({ cid: 'char:2010', name: 'Sadie Adler', role: 'member', canWithdraw: !!cw, online: true });
        return ov();
      },
      sharedRemove(n, cid) {
        const a = acc(n);
        if (cid === st.me.cid) st.accounts = st.accounts.filter((x) => x.number !== n);
        else a.members = a.members.filter((m) => m.cid !== cid);
        return ov();
      },
      sharedClose(n) { if (acc(n).balance !== 0) return P.fail('balance_not_zero'); st.accounts = st.accounts.filter((x) => x.number !== n); return ov(); },
      chequeRedeem(slot) {
        const c = st.cheques.find((x) => x.slot === slot);
        st.accounts[0].balance += c.amount; st.cheques = st.cheques.filter((x) => x.slot !== slot); return ov();
      },
      chequeWrite(from, amount, payee) {
        const a = acc(from);
        if (amount < st.limits.chequeMin || amount > st.limits.chequeMax) return P.fail('invalid_amount');
        if (a.balance < amount + st.limits.chequeFee) return P.fail('insufficient_funds');
        a.balance -= amount + st.limits.chequeFee;
        st.cheques.unshift({ slot: 20 + st.cheques.length, amount, issuer: st.me.name, payee: payee ? 'Sadie Adler' : null, from, validUntil: P.now() + 7 * D, status: 'valid', mine: true });
        return ov();
      },
      loanQuote(product, amount, weeks) {
        const p = st.loans.products.find((x) => x.key === product);
        if (amount < p.min || amount > p.max) return P.fail('invalid_amount');
        if (weeks < p.minWeeks || weeks > p.maxWeeks) return P.fail('invalid_weeks');
        if (st.loans.score < p.minScore) return P.fail('score_too_low');
        const interest = Math.floor(amount * p.rateBp * weeks / 10000);
        return P.ok({ principal: amount, interest, total: amount + interest, installment: Math.ceil((amount + interest) / weeks), weeks });
      },
      loanApply(product, amount, weeks) {
        const p = st.loans.products.find((x) => x.key === product);
        const interest = Math.floor(amount * p.rateBp * weeks / 10000);
        if (p.npc) {
          st.loans.list.unshift({ id: 40, label: p.label, principal: amount, paid: 0, total: amount + interest, due: Math.ceil((amount + interest) / weeks), nextDue: P.now() + 7 * D, status: 'active', missed: 0 });
          st.accounts[0].balance += amount;
          return { ok: true, data: st, extra: 'approved' };
        }
        st.loans.list.unshift({ id: 40, label: p.label, principal: amount, paid: 0, total: amount + interest, due: 0, status: 'pending' });
        return { ok: true, data: st, extra: 'pending' };
      },
      loanCancel(id) { st.loans.list.find((l) => l.id === id).status = 'cancelled'; return ov(); },
      loanRepay(id, cents) {
        const l = st.loans.list.find((x) => x.id === id);
        if (st.accounts[0].balance < cents) return P.fail('insufficient_funds');
        st.accounts[0].balance -= cents; l.paid = Math.min(l.total, l.paid + cents); l.due = Math.max(0, l.due - cents);
        if (l.paid >= l.total) l.status = 'repaid';
        return ov();
      },
      boxRent(weeks) { st.accounts[0].balance -= weeks * st.boxes.rent; st.boxes.here = { id: 7, state: 'active', paidUntil: P.now() + weeks * 7 * D }; return ov(); },
      boxClose() { st.boxes.here = null; st.boxes.list = st.boxes.list.filter((b) => b.id !== 7); return ov(); },
      loanQueue() {
        return P.ok({ reserve: 4825000, list: [
          { id: 34, applicant: 'Arthur Callahan', online: true, label: 'Landwirtschaftskredit', principal: 150000, weeks: 12, score: 64, repaid: 1, defaults: 0, status: 'pending', purpose: 'Zuchtstuten und Zaun' },
          { id: 29, applicant: 'Josiah Trelawny', online: false, label: 'Kleinkredit', principal: 40000, weeks: 6, score: 31, repaid: 0, defaults: 1, status: 'default', missed: 3, purpose: 'Geschäftsidee' },
        ] });
      },
      reserve() {
        return P.ok({ balance: 4825000, deposits: 12904000, accounts: 87, loansOpen: 640000, loans: 9, rows: [
          { at: now - 600, reason: 'transfer_fee:MV-10482231', delta: 125 },
          { at: now - 2 * D, reason: 'loan_payout:31', delta: -30000 },
          { at: now - D, reason: 'loan_payment:31', delta: 4200 },
        ] });
      },
      loanDecide(id, approve) { return approve ? P.fail('signoff_requested') : P.ok(true); },
      lookup(n) {
        const a = acc(String(n).trim());
        if (!a) return P.fail('unknown_account');
        return P.ok({ number: a.number, label: a.label, kind: a.kind, members: (a.members || [1]).length, balance: a.balance, frozen: !!a.frozen, frozenReason: a.frozenReason });
      },
      freeze(n, flag, why) { const a = acc(n); a.frozen = !!flag; a.frozenReason = why; return P.ok(true); },
    },
    posts: {
      'bank:closest': () => ({ ok: true, data: 12 }),
      'bank:stash': () => ({ ok: true }),
    },
  });
})();
