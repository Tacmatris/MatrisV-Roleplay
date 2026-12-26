(() => {
  const U = T.ui, D = T.data, get = c => D.notes.find(n => n.id === c.s.sel) || D.notes[0];
  const save = n => { n.date = Date.now(); clearTimeout(n._t); n._t = setTimeout(() => T.api('notes:save', { id: n.id, title: n.title, body: n.body, list: n.list }), 900); };
  T.app({
    id: 'notes', name: 'Notizen', icon: 'note-pencil', tint: 'linear-gradient(#f0bb3a,#c98a0c)', needs: ['notes'], state: () => ({ sel: '', q: '' }),
    view: c => {
      const q = c.s.q.toLowerCase(), l = D.notes.filter(n => !q || (n.title + n.body + n.list.map(i => i.t).join()).toLowerCase().includes(q)).sort((a, b) => b.date - a.date), n = get(c);
      return U.split({ title: 'Notizen', sideActions: U.ibtn('ui:pencil-simple', 'Neue Notiz', { act: 'add' }), sideSub: U.search('q', c.s.q, 'Notizen durchsuchen'), side: html`<div class="list">${l.map(x => U.row({ title: x.title || 'Ohne Titel', sub: `${T.when(x.date)}, ${x.body.split('\n')[0] || (x.list.length ? `${x.list.filter(i => i.done).length} von ${x.list.length} erledigt` : 'leer')}`, sel: x === n, data: { set: 'sel', val: x.id } }))}</div>`,
        mainTitle: '', mainActions: n && html`${U.ibtn('calendar-check', 'Checkliste ergänzen', { act: 'item' })}${U.ibtn('ui:trash', 'Notiz löschen', { act: 'del' }, 'danger')}`, open: !!c.s.sel, key: n?.id,
        main: n ? html`<div class="editor"><input name="t-${n.id}" value="${n.title}" placeholder="Titel" maxlength="80" data-input="title"><p class="muted small">${T.date(n.date)}, ${T.time(n.date)}</p>${n.list.map((i, k) => html`<div class="check ${i.done ? 'done' : ''}"><button data-act="tick" data-i="${k}" aria-label="Erledigt">${T.icon(i.done ? 'check-circle' : 'ui:circle')}</button><input name="l-${n.id}-${k}-${n.list.length}" value="${i.t}" placeholder="Eintrag" maxlength="120" data-input="ltext" data-i="${k}"><button data-act="rmitem" data-i="${k}" aria-label="Eintrag entfernen">${T.icon('ui:x')}</button></div>`)}<textarea name="b-${n.id}" placeholder="Schreib los" maxlength="8000" data-input="body">${n.body}</textarea></div>` : U.empty('note-pencil', 'Keine Notizen', 'Halte Kennzeichen, Absprachen und Aufgaben fest.', U.btn('Neue Notiz', { act: 'add' }, { kind: 'pri' })) });
    },
    actions: {
      add: c => { const n = { id: T.uid(), title: '', body: '', date: Date.now(), list: [] }; D.notes.unshift(n); c.set({ sel: n.id, q: '' }); T.$('.editor input', c.el)?.focus(); }, title: (c, d) => { const n = get(c); n.title = d.value; save(n); }, body: (c, d) => { const n = get(c); n.body = d.value; save(n); },
      item: c => { const n = get(c); n.list.push({ t: '', done: false }); save(n); c.render(); T.$$('.check input', c.el).pop()?.focus(); }, ltext: (c, d) => { const n = get(c); n.list[d.i].t = d.value; save(n); }, tick: (c, d) => { const n = get(c); n.list[d.i].done = !n.list[d.i].done; save(n); c.render(); }, rmitem: (c, d) => { const n = get(c); n.list.splice(d.i, 1); save(n); c.render(); },
      del: async c => { const n = get(c); if (!await T.run('notes:delete', { id: n.id }, 'Notiz gelöscht')) return; clearTimeout(n._t); D.notes = D.notes.filter(x => x !== n); c.set({ sel: '' }); },
    },
  });
})();
