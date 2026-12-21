/* Beispieldaten: ox_target (Zielauge und Handlungsmenue im 1889-Stil) */
(() => {
  const P = window.Preview;
  const MENUS = {
    horse: { back: false, options: [
      { id: 1, label: 'Satteltaschen öffnen', icon: 'fa-solid fa-bag-shopping' },
      { id: 2, label: 'Pferd striegeln', icon: 'fa-solid fa-broom' },
      { id: 3, label: 'Füttern', icon: 'fa-solid fa-wheat-awn', iconColor: '#d8b25a' },
      { id: 4, label: 'Brandzeichen prüfen', icon: 'fa-solid fa-stamp' },
      { id: 5, label: 'Untersuchen (Tierarzt)', icon: 'fa-solid fa-stethoscope', iconColor: '#8fb87a' },
    ] },
    person: { back: false, options: [
      { id: 11, label: 'Ausweis verlangen', icon: 'fa-solid fa-id-card' },
      { id: 12, label: 'Abtasten', icon: 'fa-solid fa-hand' },
      { id: 13, label: 'Fesseln', icon: 'fa-solid fa-link', iconColor: '#c9a46a' },
      { id: 14, label: 'Bußgeld ausstellen', icon: 'fa-solid fa-file-signature' },
      { id: 15, label: 'Dienstbuch', icon: 'fa-solid fa-book', submenu: true },
      { id: 16, label: 'Behandeln (Arzt)', icon: 'fa-solid fa-kit-medical', iconColor: '#b54a3c' },
    ] },
    book: { back: true, backLabel: 'Zurück', options: [
      { id: 21, label: 'Akte öffnen', icon: 'fa-solid fa-folder-open' },
      { id: 22, label: 'Zur Fahndung ausschreiben', icon: 'fa-solid fa-scroll', iconColor: '#b54a3c' },
      { id: 23, label: 'Haftbefehl beantragen', icon: 'fa-solid fa-gavel' },
    ] },
    door: { back: false, options: [
      { id: 31, label: 'Aufschließen', icon: 'fa-solid fa-key' },
      { id: 32, label: 'Anklopfen', icon: 'fa-solid fa-hand-back-fist' },
    ] },
  };
  let current = null;
  const show = (hint) => P.raw({ action: 'show', hint: hint || '[ALT] halten · Linksklick: Auswahl' });
  const menu = (key, focus) => {
    current = key;
    const m = MENUS[key];
    show();
    P.raw({ action: 'eye', state: true });
    P.raw({ action: 'options', options: m.options, back: m.back, backLabel: m.backLabel });
    P.raw({ action: 'focus', state: !!focus });
    P.setStatus(focus ? 'open' : 'idle');
  };
  const hide = () => { current = null; P.raw({ action: 'hide' }); };

  P.define({
    title: 'Zielauge (ox_target)',
    scenes: [
      { label: 'Zielauge (nichts im Blick)', run() { current = null; show(); P.raw({ action: 'eye', state: false }); P.raw({ action: 'options', options: [] }); P.raw({ action: 'focus', state: false }); P.setStatus('idle'); } },
      { label: 'Pferd im Blick', run: () => menu('horse', false) },
      { label: 'Person anvisiert, Menü aktiv', run: () => menu('person', true) },
      { label: 'Untermenü „Dienstbuch“', run: () => menu('book', true) },
      { label: 'Tür (Menü aktiv)', run: () => menu('door', true) },
    ],
    events: [
      { label: 'Linksklick: Menü greifen', run: () => { if (current) { P.raw({ action: 'focus', state: true }); P.setStatus('open'); } } },
      { label: 'ALT losgelassen', run: () => { hide(); P.setStatus('closed'); } },
    ],
    posts: {
      select(body) {
        const all = Object.values(MENUS).flatMap((m) => m.options);
        const o = all.find((x) => x.id === body.id);
        if (o && o.submenu) { setTimeout(() => menu('book', true), 120); return { ok: true }; }
        setTimeout(() => { hide(); P.setStatus('closed'); }, 150);
        return { ok: true };
      },
      back() { setTimeout(() => menu('person', true), 120); return { ok: true }; },
      close() { setTimeout(hide, 50); return { ok: true }; },
    },
  });
})();
