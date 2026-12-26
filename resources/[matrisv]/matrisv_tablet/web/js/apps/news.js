(() => {
  const U = T.ui, D = T.data, img = a => a.src || T.sceneImage(a.scene || 'news', a.t || 20);
  T.app({
    id: 'news', name: 'Weazel News', icon: 'newspaper', tint: 'linear-gradient(#d8323c,#8f1420)', live: ['news'], state: () => ({ sel: '', live: false }), param: (c, p) => c.set(p),
    view: c => {
      const l = [...D.news].sort((a, b) => b.date - a.date), a = l.find(x => x.id === c.s.sel), rep = D.profile.job.name === 'reporter', top = l[0];
      const acts = html`${U.btn('Livestream', { act: 'live' }, { icon: 'broadcast' })}${rep && U.btn('Artikel schreiben', { act: 'write' }, { kind: 'pri', icon: 'ui:pencil-simple' })}`;
      if (c.s.live) return html`<div class="pane"><header class="nav"><button class="back" style="display:flex" data-act="live" aria-label="Zurück">${T.icon('ui:caret-left')}</button><h1>Weazel Live</h1></header><div class="body">${T.mount('feed', 'live', { scene: 'news', name: 'Weazel News Live', info: 'Drohne über Downtown' })}<h2 style="margin:1.2rem 0 .3rem">Trackday-Vorbericht aus der Luft</h2><p class="muted">Am Mikrofon: Selma Ruiz</p></div></div>`;
      if (a) return html`<div class="pane"><header class="nav"><button class="back" style="display:flex" data-set="sel" data-val="" aria-label="Zurück">${T.icon('ui:caret-left')}</button><h1></h1></header><div class="body" data-scroll="${a.id}"><article class="story"><p class="cat">${a.cat}</p><h2>${a.title}</h2><p class="muted">${a.author}, ${T.date(a.date)} um ${T.time(a.date)}</p><img src="${img(a)}" alt=""><div class="text">${a.body}</div></article></div></div>`;
      return U.page({ title: 'Weazel News', actions: acts, body: html`${l.some(x => x.breaking) && html`<div class="ticker"><b>Eilmeldung</b><span>${l.find(x => x.breaking).title}</span></div>`}<div class="newsgrid"><button class="top" data-set="sel" data-val="${top.id}"><img src="${img(top)}" alt=""><span class="cat">${top.cat}</span><h2>${top.title}</h2><p>${top.body.split('\n')[0]}</p><small>${top.author}, ${T.when(top.date)}</small></button><div>${l.slice(1).map(x => html`<button class="nitem" data-set="sel" data-val="${x.id}"><img src="${img(x)}" alt=""><div><span class="cat">${x.cat}</span><h3>${x.title}</h3><small>${T.when(x.date)}</small></div></button>`)}</div></div>` });
    },
    actions: {
      live: c => c.set({ live: !c.s.live }),
      write: c => c.sheet('Artikel schreiben', () => html`<form data-submit="publish">${U.field('Überschrift', 'title', { req: true })}<div class="fields">${U.field('Ressort', 'cat', { opts: ['Stadt', 'Wirtschaft', 'Sport', 'Eilmeldung'] })}${U.field('Foto', 'photo', { opts: D.photos.map(p => [p.id, p.name]) })}</div>${U.field('Text', 'body', { area: true, req: true })}<p class="muted small" style="margin-bottom:1rem">Eilmeldungen gehen sofort als Meldung an alle Tablets.</p>${U.btn('Veröffentlichen', {}, { type: 'submit', kind: 'pri block' })}</form>`, { wide: true }),
      publish: async (c, d) => { const p = D.photos.find(x => x.id === d.photo), a = { id: T.uid(), title: d.title, cat: d.cat, body: d.body, author: D.profile.name, date: Date.now(), breaking: d.cat === 'Eilmeldung', src: p && T.photoSrc(p) }; if (!await T.run('news:publish', { title: d.title, cat: d.cat, body: d.body, photo: d.photo }, 'Veröffentlicht')) return; if (a.breaking) { D.news.forEach(x => { x.breaking = false; }); T.notify({ app: 'news', icon: 'megaphone', color: '#c62832', title: 'Weazel News Eilmeldung', text: a.title, param: { sel: a.id } }); } D.news.unshift(a); c.closeSheet(); c.render(); },
    },
  });
})();
