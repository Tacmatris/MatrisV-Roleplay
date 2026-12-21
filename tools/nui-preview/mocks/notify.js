/* Beispieldaten: Hinweise (rm_core_bridge notify.html) */
(() => {
  const P = window.Preview;
  const note = (msg, type, duration) => P.raw({ action: 'notify', msg, type, duration: duration || 5000 });
  P.define({
    title: 'Hinweise',
    autoScene: false,
    events: [
      { label: 'Info', run: () => note('Der Postkutscher erreicht Valentine in 2 Minuten.', 'info') },
      { label: 'Erfolg', run: () => note('Gewerbeschein „Coles Kurzwaren“ erteilt.', 'success') },
      { label: 'Warnung', run: () => note('Dein Pferd ist erschöpft – gönn ihm eine Pause.', 'warning') },
      { label: 'Fehler', run: () => note('Nicht genug Bargeld (fehlt: $3,40).', 'error') },
      { label: 'Stapel (5 Hinweise)', run: () => {
        const list = [['Dienst begonnen: Sheriff-Büro New Hanover.', 'success'], ['Neue Gegenzeichnung wartet.', 'info'],
          ['Steuerschuld überfällig: $8,80.', 'warning'], ['Zu weit entfernt.', 'error'], ['Lohn erhalten: $36,00.', 'success']];
        list.forEach(([m, t], i) => setTimeout(() => note(m, t, 7000), i * 350));
      } },
      { label: 'Langer Text', run: () => note('Die Bank von Valentine hat dein Gemeinschaftskonto „Ranch Kasse“ auf Anordnung von Sheriff Malloy vorläufig gesperrt. Auszahlungen sind bis zur Klärung nicht möglich.', 'warning', 9000) },
    ],
  });
})();
