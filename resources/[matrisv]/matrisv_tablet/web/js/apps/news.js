/* Weazel News: Artikel, Eilmeldungen und Livestream der Redaktion */
(() => {
  const U = T.ui, D = T.data, pic = a => T.hasImage(a) ? html`<img src="${T.photoSrc(a)}" alt="">` : html`<div class="nopic" aria-hidden="true">${T.icon('newspaper')}</div>`;
  T.app({
    id: 'news', name: 'Weazel News', icon: 'newspaper', tint: 'linear-gradient(#d8323c,#8f1420)', live: ['news'], state: () => ({ sel: '' }), param: (c, p) => c.set({ sel: p.sel || '' }),
    view: c => {
      const l = [...D.news].sort((a, b) => b.date - a.date), a = l.find(x => x.id === c.s.sel), N = D.newsroom, top = l[0], br = l.find(x => x.breaking);
      if (a) return html`<div class="pane"><header class="nav"><button class="back" style="display:flex" data-set="sel" data-val="" aria-label="Zurück">${T.icon('ui:caret-left')}</button><h1></h1>${a.mine && html`<div class="acts">${U.ibtn('ui:trash', 'Artikel löschen', { act: 'del', id: a.id }, 'danger')}</div>`}</header><div class="body" data-scroll="${a.id}"><article class="story"><p class="cat">${a.cat}</p><h2>${a.title}</h2><p class="muted">${a.author}, ${T.date(a.date)} um ${T.time(a.date)}</p>${T.hasImage(a) && pic(a)}<div class="text">${a.body}</div></article></div></div>`;
      return U.page({ title: 'Weazel News', actions: N.reporter && html`${U.btn(N.live ? 'Livestream beenden' : 'Live gehen', { act: N.live ? 'end' : 'live' }, { icon: 'broadcast', kind: N.live ? 'danger' : '' })}${U.btn('Artikel schreiben', { act: 'write' }, { kind: 'pri', icon: 'ui:pencil-simple' })}`,
        body: html`${N.live && html`<div class="ticker live">${T.icon('broadcast')}<b>Live</b><span>${N.live.title}, mit ${N.live.by}</span>${U.btn('Ansehen', { act: 'watch' })}</div>`}${br && html`<div class="ticker"><b>Eilmeldung</b><span>${br.title}</span></div>`}
          ${top ? html`<div class="newsgrid"><button class="top" data-set="sel" data-val="${top.id}">${pic(top)}<span class="cat">${top.cat}</span><h2>${top.title}</h2><p>${top.body.split('\n')[0]}</p><small>${top.author}, ${T.when(top.date)}</small></button><div>${l.slice(1).map(x => html`<button class="nitem" data-set="sel" data-val="${x.id}">${pic(x)}<div><span class="cat">${x.cat}</span><h3>${x.title}</h3><small>${T.when(x.date)}</small></div></button>`)}</div></div>` : U.empty('newspaper', 'Noch keine Artikel', N.reporter ? 'Schreib den ersten Artikel für die Stadt.' : 'Sobald die Redaktion etwas schreibt, steht es hier.')}` });
    },
    actions: {
      watch: () => T.shell.open('browser', { url: D.newsroom.live.url }),
      live: c => c.sheet('Live gehen', () => html`<form data-submit="goLive">${U.field('Link zum Stream', 'url', { req: true, max: 300, ph: 'https://www.twitch.tv/dein-kanal' })}${U.field('Titel', 'title', { req: true, max: 80, ph: 'Worum geht es?' })}<p class="muted small" style="margin-bottom:1rem">Alle Tablets bekommen eine Meldung. Der Stream öffnet sich im Browser des Tablets.</p>${U.btn('Live gehen', {}, { type: 'submit', kind: 'pri block', icon: 'broadcast' })}</form>`),
      goLive: async (c, d) => { if (await T.run('news:live', { url: d.url.trim(), title: d.title }, 'Ihr seid live')) c.closeSheet(); }, end: () => T.run('news:live', {}, 'Livestream beendet'),
      write: c => c.sheet('Artikel schreiben', () => html`<form data-submit="publish">${U.field('Überschrift', 'title', { req: true, max: 120 })}<div class="fields">${U.field('Ressort', 'cat', { opts: ['Stadt', 'Wirtschaft', 'Sport', 'Eilmeldung'] })}${T.photoField()}</div>${U.field('Text', 'body', { area: true, req: true })}<p class="muted small" style="margin-bottom:1rem">Eilmeldungen gehen sofort als Meldung an alle Tablets.</p>${U.btn('Veröffentlichen', {}, { type: 'submit', kind: 'pri block' })}</form>`, { wide: true }),
      publish: async (c, d) => { if (await T.run('news:publish', { title: d.title, cat: d.cat, body: d.body, photo: d.photo }, 'Veröffentlicht')) c.closeSheet(); },
      del: (c, d) => c.sheet('Artikel löschen?', () => html`<p style="margin-bottom:1.2rem">Der Artikel verschwindet bei allen Lesern.</p>${U.btn('Löschen', { act: 'doDel', id: d.id }, { kind: 'pri danger block' })}`), doDel: async (c, d) => { if (await T.run('news:delete', { id: d.id }, 'Artikel gelöscht')) { c.closeSheet(); c.set({ sel: '' }); } },
    },
  });
})();
