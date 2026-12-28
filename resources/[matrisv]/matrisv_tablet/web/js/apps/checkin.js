/* QR-Codes: Webseiten der Fraktionen (server/modules/links.lua) und Tickets.
   Der Code einer Webseite enthält nur ihre Adresse. Jede echte Handykamera öffnet sie. */
(() => {
  const U = T.ui, D = T.data; let nonce = '', until = 0;
  // Der Code eines Tickets wechselt alle 30 Sekunden, Screenshots sind dadurch wertlos
  const fresh = () => { if (Date.now() > until) { nonce = Math.random().toString(36).slice(2, 10).toUpperCase(); until = Date.now() + 3e4; } };
  T.qr = text => { const q = qrcode(0, 'M'); q.addData(text); q.make(); const n = q.getModuleCount(), m = 4, s = n + 2 * m; let d = ''; for (let y = 0; y < n; y++) for (let x = 0; x < n; x++) if (q.isDark(y, x)) d += `M${x} ${y}h1v1h-1z`; return T.raw(`<svg class="qr" viewBox="-${m} -${m} ${s} ${s}" shape-rendering="crispEdges" role="img" aria-label="QR-Code"><path fill="#fff" d="M-${m} -${m}h${s}v${s}h-${s}z"/><path d="${d}" fill="#0d1115"/></svg>`); };
  const secs = () => Math.max(0, Math.ceil((until - Date.now()) / 1000)) + ' Sek.';
  const canAdd = () => D.links.canAdd, PASS = { Ticket: '#a9480f', VIP: '#7a2563', Termin: '#2b5a7d', Ausweis: '#2f6b48' };
  const find = id => D.links.list.find(l => String(l.id) === String(id));

  const form = l => html`<form data-submit="save" data-id="${l?.id ?? ''}">${U.field('Name', 'title', { req: true, max: 40, value: l?.title, ph: 'Zum Beispiel: Getränkekarte' })}${U.field('Adresse', 'url', { req: true, max: 300, value: l?.url, ph: 'https://deine-seite.de' })}<p class="muted small" style="margin:.2rem 0 1rem">Alle Spieler sehen den Code hier und auf matrisv.org.</p>${U.btn(l ? 'Speichern' : 'QR-Code erstellen', {}, { type: 'submit', kind: 'pri block' })}</form>`;

  T.app({
    id: 'checkin', name: 'QR-Codes', icon: 'qr-code', tint: 'linear-gradient(#3c454e,#171c21)', needs: ['links'], state: () => ({ sel: '' }),
    param: (c, p) => c.set(p),
    open: c => c.every(1000, () => { const old = nonce; fresh(); if (old !== nonce) c.live(); const e = T.$('.qr-left', c.el); if (e) e.textContent = secs(); }),
    view: c => {
      fresh(); const L = D.links.list, P = D.checkin;
      const p = P.passes.find(x => 't' + x.id === c.s.sel), l = p ? null : find(c.s.sel) || L[0], add = html`${T.has('checkin') && U.ibtn('ticket', 'Ticket ausstellen', { act: 'issue' })}${canAdd() && U.ibtn('ui:plus', 'Webseite hinzufügen', { act: 'add' }, 'pri')}`;
      const main = p ? html`<div class="qrwrap">${T.qr(`MV|${p.id}|${D.profile.id}|${nonce}`)}<h2>${p.title}</h2><p class="muted">${p.sub}</p>${p.uses > 0 && html`<p class="small muted">Noch ${p.uses}-mal gültig</p>`}<p class="small muted">Neuer Code in <b class="qr-left">${secs()}</b></p><div class="btns">${U.btn('Per NFC einchecken', { act: 'nfc', id: p.id }, { kind: 'pri', icon: 'ui:contactless-payment' })}${U.btn('Wegwerfen', { act: 'drop', id: p.id }, { icon: 'ui:trash', kind: 'danger' })}</div></div>`
        : l ? html`<div class="qrwrap">${T.qr(l.url)}<h2>${l.title}</h2><p class="muted">${T.host(l.url)}</p><p class="small muted">Scanne den Code mit deinem echten Handy.</p><div class="btns">${U.btn('Im Tablet öffnen', { act: 'visit', id: l.id }, { kind: 'pri', icon: 'compass' })}${U.btn('Am PC öffnen', { act: 'ext', id: l.id }, { icon: 'ui:arrow-square-out' })}</div>${l.mine && html`<div class="btns">${U.btn('Bearbeiten', { act: 'edit', id: l.id }, { icon: 'ui:pencil-simple' })}${U.btn('Löschen', { act: 'ask', id: l.id }, { kind: 'danger', icon: 'ui:trash' })}</div>`}</div>` : '';
      return U.split({ title: 'QR-Codes', sideActions: add, open: !!c.s.sel, main, mainTitle: p ? p.kind : l?.label || '',
        side: html`${L.length ? U.group('Webseiten', L.map(x => U.row({ lead: U.avatar(x.label), title: x.title, sub: x.label, sel: x === l, data: { set: 'sel', val: x.id } }))) : U.empty('qr-code', 'Noch keine Webseiten', canAdd() ? 'Hinterlege den Link deiner Fraktion.' : 'Fraktionen können hier ihre Webseiten hinterlegen.', canAdd() && U.btn('Webseite hinzufügen', { act: 'add' }, { kind: 'pri' }))}
          ${P.passes.length > 0 && html`<section class="group"><h3>Tickets</h3><div class="passes">${P.passes.map(x => html`<button class="pass ${x === p ? 'on' : ''}" style="background:${PASS[x.kind] || PASS.Ticket}" data-set="sel" data-val="t${x.id}"><span>${x.kind}</span><b>${x.title}</b><small>${x.sub}</small></button>`)}</div></section>`}
          ${P.log.length > 0 && U.group('Zuletzt eingecheckt', P.log.map(x => U.row({ icon: 'check-circle', tint: '#2f7a45', title: x.title, sub: T.when(x.date) })))}` });
    },
    actions: {
      add: c => c.sheet('Neue Webseite', () => form()),
      edit: (c, d) => { const l = find(d.id); c.sheet('Webseite bearbeiten', () => form(l)); },
      save: async (c, d) => {
        if (c.s.busy) return;
        const title = d.title.trim(); let url = d.url.trim(); if (!/^\w+:\/\//.test(url)) url = 'https://' + url;
        try { const u = new URL(url); if (u.protocol !== 'https:' || !/^[a-z0-9][a-z0-9.-]*\.[a-z][a-z0-9-]*[a-z0-9]$/.test(u.hostname)) throw 0; url = u.href; } catch { return T.toast('Trag eine Adresse mit https:// ein, zum Beispiel https://deine-seite.de.', 'bad'); }
        if (!title) return T.toast('Der Name fehlt.', 'bad');
        c.s.busy = true; const r = await T.run('links:save', { id: d.id || null, title, url }, d.id ? 'Webseite gespeichert' : 'QR-Code erstellt'); c.s.busy = false; if (!r) return;
        const id = r.id ?? (d.id || T.uid()), l = find(id);
        if (l) Object.assign(l, { title, url }); else D.links.list.push({ id, title, url, label: D.profile.job.label, mine: true });
        c.closeSheet(); c.s.sel = String(id); T.sound.ok(); T.emit('data'); c.render();
      },
      ask: (c, d) => { const l = find(d.id); c.sheet('Webseite löschen?', () => html`<p style="margin-bottom:1.2rem">„${l.title}“ verschwindet bei allen Spielern. Der Link selbst bleibt im Internet bestehen.</p>${U.btn('Löschen', { act: 'del', id: l.id }, { kind: 'pri danger block' })}`); },
      del: async (c, d) => { if (!await T.run('links:delete', { id: d.id }, 'Webseite gelöscht')) return; D.links.list = D.links.list.filter(l => String(l.id) !== String(d.id)); c.closeSheet(); c.s.sel = ''; T.emit('data'); c.render(); },
      visit: (c, d) => T.shell.open('browser', { url: find(d.id).url }),
      ext: (c, d) => T.openExternal(find(d.id).url),
      nfc: async (c, d) => { const p = D.checkin.passes.find(x => x.id === d.id); if (await T.run('checkin:nfc', { id: p.id }, `Eingecheckt: ${p.title}`)) T.sound.ok(); },
      drop: async (c, d) => { if (await T.run('ticket:drop', { id: d.id }, 'Ticket weggeworfen')) c.set({ sel: '' }); },
      issue: c => c.sheet('Ticket ausstellen', () => D.nearby.length ? html`<form data-submit="send"><div class="fields">${U.person('Für', 'target')}${U.field('Art', 'kind', { opts: Object.keys(PASS) })}</div>${U.field('Titel', 'title', { req: true, max: 60, ph: 'Zum Beispiel: Trackday am Flughafen' })}<div class="fields">${U.field('Zusatz', 'sub', { max: 80, ph: 'Zum Beispiel: Startnummer 27' })}${U.field('Gültig für', 'uses', { opts: [[1, 'Einmal einchecken'], [5, '5-mal einchecken'], [10, '10-mal einchecken'], [0, 'Unbegrenzt oft']] })}</div><p class="muted small" style="margin-bottom:1rem">Am Einlass muss jemand von euch in der Nähe stehen, dann checkt der Gast per NFC ein.</p>${U.btn('Ticket ausstellen', {}, { type: 'submit', kind: 'pri block' })}</form>` : U.empty('user', 'Niemand in der Nähe', 'Der Gast muss neben dir stehen.')),
      send: async (c, d) => { if (await T.run('ticket:issue', { target: +d.target, kind: d.kind, title: d.title, sub: d.sub, uses: +d.uses }, 'Ticket ausgestellt')) c.closeSheet(); },
    },
  });
})();
