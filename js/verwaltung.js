/* Verwaltung des Anwaltsregisters (#/verwaltung).
   Die Seite selbst kennt kein Passwort. Gespeichert wird über GitHub, und GitHub
   lehnt jeden ab, dessen Schlüssel keine Schreibrechte auf das Repository hat. */
window.VERWALTUNG = function (main, h) {
  'use strict';
  const { E, esc, kopfteil, melde } = h;
  const DATEI = 'js/anwaelte.js', FACH = 'doj-schluessel';
  const api = 'https://api.github.com/repos/' + E.repo;
  const $ = s => main.querySelector(s);
  const lies = () => { try { return sessionStorage.getItem(FACH) || localStorage.getItem(FACH) || ''; } catch (_) { return ''; } };
  const vergiss = () => { try { sessionStorage.removeItem(FACH); localStorage.removeItem(FACH); } catch (_) {} };
  let token = lies(), liste = [], sha = '', offen = -1, laeuft = false;

  const zuB64 = s => { let r = ''; new TextEncoder().encode(s).forEach(b => { r += String.fromCharCode(b); }); return btoa(r); };
  const vonB64 = s => new TextDecoder().decode(Uint8Array.from(atob(s.replace(/\s/g, '')), c => c.charCodeAt(0)));
  const alsDatei = l => 'window.ANWAELTE = ' + JSON.stringify(l, null, 2).replace(/</g, '\\u003c') + ';\n';
  const ausDatei = t => JSON.parse(t.replace(/^\s*window\.ANWAELTE\s*=\s*/, '').replace(/;\s*$/, ''));

  async function ruf(url, opt) {
    let r;
    try { r = await fetch(url, Object.assign({ cache: 'no-store', headers: { Authorization: 'Bearer ' + token, Accept: 'application/vnd.github+json' } }, opt)); }
    catch (_) { throw new Error('GitHub ist nicht erreichbar. Prüf deine Internetverbindung.'); }
    if (r.ok) return r.json();
    const f = new Error({
      401: 'Der Schlüssel ist falsch oder abgelaufen.',
      403: 'Dieser Schlüssel darf nicht speichern. Er braucht für dieses Repository das Recht "Contents: Read and write".',
      404: 'Das Register wurde auf dem Zweig "' + E.zweig + '" nicht gefunden, oder der Schlüssel hat keinen Zugriff.',
      409: 'Das Register wurde inzwischen woanders geändert. Es wurde neu geladen, bitte wiederhole deine Änderung.'
    }[r.status] || 'GitHub meldet Fehler ' + r.status + '.');
    f.status = r.status; throw f;
  }
  async function lade() {
    const d = await ruf(api + '/contents/' + DATEI + '?ref=' + encodeURIComponent(E.zweig));
    let l; try { l = ausDatei(vonB64(d.content)); } catch (_) { throw new Error('Die Datei ' + DATEI + ' ist beschädigt und kann nicht gelesen werden.'); }
    if (!Array.isArray(l)) throw new Error('Die Datei ' + DATEI + ' hat ein unerwartetes Format.');
    liste = l; sha = d.sha;
  }
  async function speichere(neu, grund) {
    const d = await ruf(api + '/contents/' + DATEI, { method: 'PUT', body: JSON.stringify({ message: grund, content: zuB64(alsDatei(neu)), sha, branch: E.zweig }) });
    liste = neu; sha = d.content.sha; window.ANWAELTE = neu;
  }

  function anmeldung(fehler) {
    main.innerHTML = kopfteil('Verwaltung', 'Nur für die Leitung. Zum Ändern des Anwaltsregisters brauchst du deinen GitHub-Schlüssel.') +
      `${fehler ? `<p class="warnung fehler" role="alert">${esc(fehler)}</p>` : ''}<form class="eingabe"><label>GitHub-Schlüssel<input type="password" name="t" autocomplete="off" required></label>
      <label class="haken"><input type="checkbox" name="m">Auf diesem Gerät merken</label><p class="leise">Nur auf deinem eigenen Gerät ankreuzen. Der Schlüssel geht ausschließlich an GitHub.</p><div class="reihe"><button class="knopf">Anmelden</button></div></form>`;
    $('form').onsubmit = e => {
      e.preventDefault(); token = e.target.t.value.trim(); const merken = e.target.m.checked;
      start(() => { try { (merken ? localStorage : sessionStorage).setItem(FACH, token); } catch (_) {} });
    };
  }
  function zeichne(fehler) {
    const a = liste[offen] || {};
    main.innerHTML = kopfteil('Anwaltsregister verwalten', 'Änderungen sind nach wenigen Minuten für alle sichtbar.') +
      `${fehler ? `<p class="warnung fehler" role="alert">${esc(fehler)}</p>` : ''}<div class="verwaltung"><section><h2>Eingetragen (${liste.length})</h2>${liste.length ? `<ul class="eintraege">${liste.map((x, i) => `<li><div><b>${esc(x.name)}</b><small>${esc([x.kanzlei, x.schwerpunkt, x.telefon].filter(Boolean).join(', ') || 'Keine weiteren Angaben')}</small></div><div><button data-auf="${i}">Bearbeiten</button><button class="weg" data-weg="${i}">Entfernen</button></div></li>`).join('')}</ul>` : '<p class="leise">Noch niemand eingetragen.</p>'}<div class="reihe"><button class="knopf leicht" id="raus">Abmelden</button></div></section>
      <form class="eingabe"><h2>${offen < 0 ? 'Anwalt hinzufügen' : 'Anwalt bearbeiten'}</h2>${[['name', 'Name'], ['kanzlei', 'Kanzlei'], ['schwerpunkt', 'Schwerpunkt'], ['telefon', 'Telefon']].map(f => `<label>${f[1]}<input type="text" name="${f[0]}" maxlength="80" value="${esc(a[f[0]] || '')}" ${f[0] === 'name' ? 'required' : ''}></label>`).join('')}<label class="haken"><input type="checkbox" name="frei" ${offen < 0 || a.frei ? 'checked' : ''}>Nimmt neue Mandate an</label><div class="reihe"><button class="knopf">Speichern</button>${offen < 0 ? '' : '<button type="button" class="knopf leicht" id="ab">Abbrechen</button>'}</div></form></div>`;
    $('#raus').onclick = () => { vergiss(); token = ''; liste = []; anmeldung(); };
    if ($('#ab')) $('#ab').onclick = () => { offen = -1; zeichne(); };
    main.querySelectorAll('[data-auf]').forEach(b => { b.onclick = () => { offen = +b.dataset.auf; zeichne(); $('[name=name]').focus(); }; });
    main.querySelectorAll('[data-weg]').forEach(b => { b.onclick = () => { const i = +b.dataset.weg; if (confirm(liste[i].name + ' aus dem Register entfernen?')) sichere(liste.filter((_, k) => k !== i), 'Anwaltsregister: Eintrag entfernt', 'Entfernt'); }; });
    $('form').onsubmit = e => {
      e.preventDefault(); const f = e.target, x = {};
      ['name', 'kanzlei', 'schwerpunkt', 'telefon'].forEach(k => { x[k] = f[k].value.trim(); }); x.frei = f.frei.checked;
      if (!x.name) { f.name.value = ''; f.reportValidity(); return; }
      const neu = offen < 0 ? [...liste, x] : liste.map((y, i) => i === offen ? x : y);
      sichere(neu, 'Anwaltsregister: Eintrag ' + (offen < 0 ? 'hinzugefügt' : 'geändert'), 'Gespeichert');
    };
  }
  const aktiv = () => location.hash.startsWith('#/verwaltung');
  async function sichere(neu, grund, ok) {
    if (laeuft) return; laeuft = true;
    main.querySelectorAll('button').forEach(b => { b.disabled = true; }); melde('Wird gespeichert');
    let fehler = '';
    try { await speichere(neu, grund); offen = -1; melde(ok); }
    catch (e) { fehler = e.message; if (e.status === 409) { offen = -1; try { await lade(); } catch (x) { fehler = x.message; } } }
    laeuft = false; if (aktiv()) zeichne(fehler);
  }
  async function start(danach) {
    main.innerHTML = kopfteil('Verwaltung', 'Register wird geladen.');
    try { await lade(); if (danach) danach(); if (aktiv()) zeichne(); }
    catch (e) { if (e.status === 401) vergiss(); if (aktiv()) anmeldung(e.message); }
  }
  if (token) start(); else anmeldung();
};
