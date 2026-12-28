(() => {
  const U = T.ui, D = T.data, BOX = [['in', 'Eingang'], ['out', 'Gesendet'], ['archive', 'Archiv']];
  const compose = (c, o = {}) => c.sheet('Neue Mail', () => html`<form data-submit="send">${U.field('An', 'to', { value: o.to, req: true, ph: 'vorname.nachname@' + (D.profile.mail.split('@')[1] || 'ls-mail.sa') })}${U.field('Betreff', 'subject', { value: o.subject, req: true })}${U.field('Nachricht', 'body', { value: o.body, area: true, req: true })}${U.field('Anhang aus Dateien', 'file', { opts: [['', 'Kein Anhang'], ...D.files.map(f => [f.id, f.name])], value: o.file })}${U.btn('Senden', {}, { type: 'submit', kind: 'pri block', icon: 'paper-plane-tilt' })}</form>`, { wide: true });
  T.app({
    id: 'mail', name: 'Mail', icon: 'envelope-simple', tint: 'linear-gradient(#3f94e6,#1d5fc0)', needs: ['mails'], live: ['mail'], state: () => ({ box: 'in', sel: '', q: '' }), param: (c, p) => { if (p.compose) compose(c, p.compose); else c.set(p); },
    view: c => {
      const q = c.s.q.toLowerCase(), l = D.mails.filter(m => m.box === c.s.box && (!q || (m.from + m.subject + m.body).toLowerCase().includes(q))).sort((a, b) => b.date - a.date), m = l.find(x => x.id === c.s.sel) || (c.el.dataset.size === 'compact' ? null : l[0]);
      return U.split({ title: 'Mail', sideActions: U.ibtn('ui:pencil-simple', 'Neue Mail', { act: 'compose' }), sideSub: html`${U.seg('box', BOX, c.s.box)}${U.search('q', c.s.q, 'Mails durchsuchen')}`,
        side: l.length ? html`<div class="list">${l.map(x => U.row({ lead: html`<i class="unread ${x.read ? '' : 'on'}"></i>`, title: c.s.box === 'out' ? 'An ' + x.to : x.from, sub: x.subject, val: html`<span class="small">${T.when(x.date)}</span>`, sel: x === m, data: { act: 'read', id: x.id } }))}</div>` : U.empty('tray', 'Hier ist nichts', q ? 'Keine Mail passt zur Suche.' : 'Neue Mails landen im Eingang.'),
        mainTitle: '', open: !!c.s.sel, key: m?.id, mainActions: m && html`${U.ibtn('ui:arrow-bend-up-left', 'Antworten', { act: 'reply', id: m.id })}${U.ibtn(m.box === 'archive' ? 'tray' : 'archive', m.box === 'archive' ? 'In den Eingang' : 'Archivieren', { act: 'arch', id: m.id })}${U.ibtn('ui:trash', 'Löschen', { act: 'del', id: m.id }, 'danger')}`,
        main: m ? html`<article class="mailview"><h2>${m.subject}</h2><div class="row" style="padding-inline:0">${U.avatar(m.from)}<span class="t">${m.from}<small>${m.addr} an ${m.to}</small></span><span class="val small">${T.date(m.date)}, ${T.time(m.date)}</span></div><div class="text">${m.body}</div>${m.files.length > 0 && html`<div class="attach">${m.files.map((f, i) => html`<button data-act="keep" data-id="${m.id}" data-n="${i + 1}" title="In Dateien sichern">${T.icon(/\.pdf$/i.test(f) ? 'file-pdf' : 'ui:paperclip')}<span>${f}</span></button>`)}</div>`}</article>` : U.empty('envelope-simple', 'Keine Mail ausgewählt', 'Wähle links eine Nachricht aus.') });
    },
    actions: {
      read: (c, d) => { const m = D.mails.find(x => x.id === d.id); if (!m.read) { m.read = true; T.api('mail:read', { id: m.id }); T.emit('data'); } c.set({ sel: m.id }); }, compose: c => compose(c), reply: (c, d) => { const m = D.mails.find(x => x.id === d.id); compose(c, { to: m.addr, subject: /^AW:/.test(m.subject) ? m.subject : 'AW: ' + m.subject, body: `\n\n${m.from} schrieb:\n${m.body}` }); },
      arch: async (c, d) => { const m = D.mails.find(x => x.id === d.id), to = m.box === 'archive' ? 'in' : 'archive'; if (await T.run('mail:move', { id: m.id, box: to }, to === 'in' ? 'In den Eingang verschoben' : 'Archiviert')) { m.box = to; c.set({ sel: '' }); } },
      del: async (c, d) => { if (await T.run('mail:delete', { id: d.id }, 'Mail gelöscht')) { D.mails = D.mails.filter(x => x.id !== d.id); c.set({ sel: '' }); } },
      send: async (c, d) => { if (await T.run('mail:send', { to: d.to, subject: d.subject, body: d.body, file: d.file }, 'Mail gesendet')) c.closeSheet(); },
keep: async (c, d) => { const r = await T.run('mail:keep', { id: d.id, index: +d.n }, 'In Dateien gesichert'); if (r?.id) T.shell.open('files', { sel: r.id }); },
    },
  });
})();
