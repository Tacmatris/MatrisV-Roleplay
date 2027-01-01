/* Liest die Gesetzestexte ein. Schreibweise in den Dateien:
   # Abschnitt
   == schluessel | Überschrift des Paragrafen
   Jede Zeile ist ein Absatz und wird automatisch nummeriert.
   - Aufzählungspunkt zum Absatz darüber
   ! Tatbestand | Geldstrafe in $ | Haft in HE | Punkte | Zusatz
   Verweise: [[stgb.raub]] wird zu einem Link mit der richtigen Nummer. */
window.GESETZE = [];
window.gesetz = function (id, kurz, titel, info, text, zeichen) {
  const g = { id, kurz, titel, info, zeichen: zeichen || '§', teile: [], paragrafen: [] };
  let teil = null, p = null;
  text.split('\n').map(z => z.trim()).filter(Boolean).forEach(z => {
    if (z.startsWith('# ')) { teil = { titel: z.slice(2), paragrafen: [] }; g.teile.push(teil); return; }
    if (z.startsWith('== ')) {
      const [key, name] = z.slice(3).split('|').map(s => s.trim());
      p = { key, name, nr: g.paragrafen.length + 1, absaetze: [], strafen: [], gesetz: g };
      g.paragrafen.push(p); teil.paragrafen.push(p); return;
    }
    if (z.startsWith('- ')) { p.absaetze[p.absaetze.length - 1].liste.push(z.slice(2)); return; }
    if (z.startsWith('! ')) {
      const [name, geld, haft, punkte, zusatz] = z.slice(2).split('|').map(s => s.trim());
      p.strafen.push({ id: id + '.' + p.key + '.' + p.strafen.length, name, geld: +geld || 0, haft: +haft || 0, punkte: +punkte || 0, zusatz: zusatz || '', p });
      return;
    }
    p.absaetze.push({ text: z, liste: [] });
  });
  window.GESETZE.push(g);
};
