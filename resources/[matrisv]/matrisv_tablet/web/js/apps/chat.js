/* Chat: ein Raum für das eigene Team und Einzelchats über die Mailadresse */
(() => {
  const U = T.ui, D = T.data, msgs = {}; let app = null;
  const room = id => D.chat.find(r => r.id === id), dom = () => D.profile.mail.split('@')[1] || 'ls-mail.sa', seen = id => app && !T.lock.locked && app.s.sel === id;
  const load = async (c, id) => { const r = await T.api('chat:open', { room: id }); if (!r.ok) return T.toast(r.message || 'Der Chat lässt sich nicht öffnen.', 'bad'); msgs[id] = Object.values(r.messages || []); const x = room(id); if (x) x.unread = 0; T.emit('data'); };
  // Neue Nachricht vom Server, auch wenn die App zu ist
  T.on('message', ({ room: id, m }) => {
    let r = room(id); if (!r) D.chat.push(r = { id, name: m.name, unread: 0 });
    Object.assign(r, { last: m.text, by: m.name, date: m.date }); if (msgs[id]) msgs[id].push(m);
    if (seen(id)) T.api('chat:open', { room: id }); else r.unread = (r.unread || 0) + 1; T.emit('data');
  });
  T.app({
    id: 'chat', name: 'Chat', icon: 'chat-circle', tint: 'linear-gradient(#45b566,#1c7a3c)', state: () => ({ sel: '' }),
    // Wer den Chat gerade liest, braucht keine Meldung dazu
    mute: n => seen(n.param?.sel),
    open: c => { app = c; if (c.s.sel) load(c, c.s.sel); }, close: () => { app = null; },
    param: (c, p) => { if (p.address) c.def.actions.start(c, { address: p.address }); else if (p.sel) c.def.actions.pick(c, { id: p.sel }); },
    view: c => {
      const l = [...D.chat].sort((a, b) => (b.team || 0) - (a.team || 0) || (b.date || 0) - (a.date || 0)), r = room(c.s.sel), m = msgs[c.s.sel]; let last = 0;
      return U.split({ title: 'Chat', sideActions: U.ibtn('ui:pencil-simple', 'Neuer Chat', { act: 'new' }), open: !!r, key: 'm' + c.s.sel, mainTitle: r?.name || '', mainActions: r && !r.team && U.ibtn('ui:trash', 'Chat entfernen', { act: 'ask', id: r.id }), flush: !!r, stack: !!r,
        side: l.length ? html`<div class="list">${l.map(x => U.row({ lead: x.team ? html`<i class="sq" style="--tint:#1c7a3c">${T.icon('users-three')}</i>` : U.avatar(x.name), title: x.name, sub: x.last ? (x.team && x.by ? `${x.by}: ${x.last}` : x.last) : 'Noch keine Nachrichten', right: x.unread > 0 ? html`<b class="badge in">${x.unread}</b>` : x.date && html`<small class="muted">${T.when(x.date)}</small>`, sel: x === r, data: { act: 'pick', id: x.id } }))}</div>` : U.empty('chat-circle', 'Noch keine Chats', 'Schreib jemandem, den du kennst.', U.btn('Neuer Chat', { act: 'new' }, { kind: 'pri' })),
        main: r ? html`<div class="chatlog" data-scroll="log${r.id}">${!m ? '' : m.length ? m.map((x, i) => { const day = i === 0 || T.dayKey(x.date) !== T.dayKey(m[i - 1].date), head = !x.me && r.team && (day || m[i - 1].name !== x.name || m[i - 1].me); return html`${day && html`<p class="cday">${T.longDate(x.date)}</p>`}<div class="msg ${x.me ? 'me' : ''}">${head && html`<small>${x.name}</small>`}<p>${x.text}</p><time>${T.time(x.date)}</time></div>`; }) : html`<p class="cday">Schreib die erste Nachricht.</p>`}</div><form class="chatbar" data-submit="send"><input class="inp" name="text" placeholder="Nachricht" aria-label="Nachricht" autocomplete="off" maxlength="500"><button class="btn pri icon" aria-label="Senden" title="Senden">${T.icon('paper-plane-tilt')}</button></form>` : U.empty('chat-circle', 'Kein Chat ausgewählt', 'Wähle links einen Chat aus.') });
    },
    after: c => { const e = T.$('.chatlog', c.root), n = (msgs[c.s.sel] || []).length, k = c.s.sel + n; if (e && c._k !== k) { c._k = k; e.scrollTop = e.scrollHeight; } },
    actions: {
      pick: (c, d) => { c._k = ''; const i = T.$('input[name=text]', c.root); if (i && c.s.sel !== d.id) i._dirty = false; c.set({ sel: d.id }); load(c, d.id); },
      send: async (c, d) => { const text = d.text.trim(), id = c.s.sel; if (!text) return; const i = T.$('input[name=text]', c.root); i.value = ''; i._dirty = false; const r = await T.run('chat:send', { room: id, text }); if (!r) { const j = T.$('input[name=text]', c.root); if (j && !j.value) { j.value = text; j._dirty = true; } return; } const m = { id: r.id, name: D.profile.name, text, date: Date.now(), me: true }; (msgs[id] = msgs[id] || []).push(m); Object.assign(room(id) || {}, { last: text, by: m.name, date: m.date }); c.render(); },
      new: c => c.sheet('Neuer Chat', () => html`<form data-submit="start">${U.field('Mailadresse', 'address', { req: true, ph: 'vorname.nachname@' + dom() })}${U.btn('Chat öffnen', {}, { type: 'submit', kind: 'pri block' })}</form>${D.nearby.length > 0 && html`<h3 style="margin:1.3rem 0 .6rem">In deiner Nähe</h3>${U.people({ act: 'near' })}`}`),
      start: async (c, d) => { const r = await T.run('chat:start', { address: d.address, target: d.target }); if (r) { c.closeSheet(); c.def.actions.pick(c, { id: r.room }); } }, near: (c, d) => c.def.actions.start(c, { address: '', target: +d.id }),
      ask: (c, d) => c.sheet('Chat entfernen?', () => html`<p style="margin-bottom:1.2rem">Der Chat verschwindet aus deiner Liste. Schreibt ihr euch wieder, taucht er wieder auf.</p>${U.btn('Entfernen', { act: 'remove', id: d.id }, { kind: 'pri danger block' })}`), remove: async (c, d) => { if (await T.run('chat:remove', { room: d.id }, 'Chat entfernt')) { c.closeSheet(); c.set({ sel: '' }); } },
    },
  });
})();
