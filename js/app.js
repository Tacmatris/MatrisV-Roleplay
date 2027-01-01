(function () {
  'use strict';
  const E = window.EINSTELLUNGEN, G = window.GESETZE, I = window.INHALTE;
  const $ = (s, r) => (r || document).querySelector(s);
  const esc = s => String(s).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const geld = n => n.toLocaleString('de-DE') + ' $';
  const nurWeb = u => /^https:\/\//.test(u || '') ? u : '';
  const main = $('#inhalt');
  const paras = G.flatMap(g => g.paragrafen);
  const taten = paras.flatMap(p => p.strafen);
  const finde = ref => { const [g, k] = ref.split('.'); return paras.find(p => p.gesetz.id === g && p.key === k); };
  const nummer = p => p.gesetz.zeichen + ' ' + p.nr;
  const zitat = p => nummer(p) + ' ' + p.gesetz.kurz;
  const pfad = p => '#/gesetz/' + p.gesetz.id + '/' + p.key;
  const link = ref => { const p = finde(ref); return p ? `<a href="${pfad(p)}">${esc(zitat(p))}</a>` : ''; };
  const text = s => esc(s).replace(/\[\[([\w.]+)\]\]/g, (_, r) => link(r));
  const klar = s => s.replace(/\[\[([\w.]+)\]\]/g, (_, r) => finde(r) ? zitat(finde(r)) : '');

  let uhr;
  function melde(t) { const m = $('#meldung'); m.textContent = t; m.classList.add('an'); clearTimeout(uhr); uhr = setTimeout(() => m.classList.remove('an'), 2400); }
  function kopiere(t) {
    const ersatz = () => { const a = document.createElement('textarea'); a.value = t; document.body.append(a); a.select(); const ok = document.execCommand('copy'); a.remove(); melde(ok ? 'In die Zwischenablage kopiert' : 'Kopieren nicht möglich, bitte von Hand markieren'); };
    if (navigator.clipboard && window.isSecureContext) navigator.clipboard.writeText(t).then(() => melde('In die Zwischenablage kopiert'), ersatz); else ersatz();
  }
  const kopfteil = (h, t) => `<h1>${h}</h1>${t ? `<p class="einleitung">${t}</p>` : ''}`;
  const verzeichnis = () => `<ul class="verzeichnis">${G.map(g => `<li><a href="#/gesetz/${g.id}"><b>${esc(g.kurz)}</b><span>${esc(g.titel)}<small>${esc(g.info)}</small></span><i>${g.paragrafen.length} ${g.zeichen === '§' ? 'Paragrafen' : 'Artikel'}</i></a></li>`).join('')}</ul>`;
  const tabelle = (liste, mitQuelle) => `<div class="rahmen"><table><thead><tr><th>Tatbestand</th><th class="zahl">Geldstrafe</th><th class="zahl">Haft</th><th class="zahl">Punkte</th></tr></thead><tbody>${liste.map(t => `<tr><td>${esc(t.name)}${mitQuelle ? `<small><a href="${pfad(t.p)}">${esc(zitat(t.p))}</a></small>` : ''}${t.zusatz ? `<small>${esc(t.zusatz)}</small>` : ''}</td><td class="zahl">${geld(t.geld)}</td><td class="zahl">${t.haft ? t.haft + ' HE' : 'keine'}</td><td class="zahl">${t.punkte || '0'}</td></tr>`).join('')}</tbody></table></div>`;

  /* ---------- Seiten ---------- */
  const S = {};
  S[''] = () => {
    main.innerHTML = `<div class="start"><div>${kopfteil('Recht in ' + esc(E.ort) + ', verständlich erklärt', 'Alle Gesetze, Strafen und Anträge von ' + esc(E.server) + ' an einem Ort.')}
      <form class="suche" role="search"><input type="search" name="q" aria-label="Gesetze durchsuchen" placeholder="Zum Beispiel: Raub, Durchsuchung, Lizenz"><button class="knopf">Suchen</button></form></div>
      <aside class="hinweis"><h2>Gerade festgenommen?</h2><ol><li>Bleib ruhig und weise dich aus.</li><li>Frag nach dem Vorwurf.</li><li>Sag, dass du einen Anwalt möchtest.</li><li>Zur Sache musst du nichts sagen.</li></ol><a href="#/rechte">Alle Rechte ansehen</a></aside></div>
      <section class="abschnitt"><h2>Gesetze</h2>${verzeichnis()}</section>
      <section class="abschnitt"><h2>Bürgerservice</h2><div class="dienste">
      <div><h3><a href="#/rechner">Strafe berechnen</a></h3><p>Taten auswählen, Summe ablesen, Akte kopieren.</p></div>
      <div><h3><a href="#/formulare/termin">Termin vereinbaren</a></h3><p>Gespräch mit dem DOJ vorbereiten.</p></div>
      <div><h3><a href="#/formulare/anzeige">Anzeige erstatten</a></h3><p>Eine Straftat vollständig melden.</p></div>
      <div><h3><a href="#/anwaelte">Anwalt finden</a></h3><p>Register der zugelassenen Anwälte.</p></div></div></section>
      ${E.personal.length ? `<section class="abschnitt"><h2>Besetzung</h2><div class="dienste">${E.personal.map(x => `<div><h3>${esc(x.name)}</h3><p>${esc(x.amt)}</p></div>`).join('')}</div></section>` : ''}`;
    $('.suche').onsubmit = e => { e.preventDefault(); const q = e.target.q.value.trim(); if (q) location.hash = '#/suche/' + encodeURIComponent(q); };
  };
  S.gesetze = () => { main.innerHTML = kopfteil('Gesetze', 'Fassung ' + esc(E.stand) + '. Jeder Paragraf hat einen eigenen Link zum Teilen.') + verzeichnis(); };
  S.gesetz = (id, key) => {
    const g = G.find(x => x.id === id); if (!g) return S.fehlt();
    main.innerHTML = `<div class="gesetz"><nav class="inhaltsliste" aria-label="Inhalt des Gesetzes"><a href="#/gesetze">Alle Gesetze</a><details ${window.innerWidth > 992 ? 'open' : ''}><summary>Inhalt</summary>${g.teile.map(t => `<strong>${esc(t.titel)}</strong>${t.paragrafen.map(p => `<a href="${pfad(p)}">${nummer(p)} ${esc(p.name)}</a>`).join('')}`).join('')}</details></nav>
      <article>${kopfteil(esc(g.titel), esc(g.info) + '. Fassung ' + esc(E.stand) + '.')}<div class="reihe"><button class="knopf leicht" id="druck">Drucken</button></div>
      ${g.teile.map(t => `<h2 class="teil">${esc(t.titel)}</h2>${t.paragrafen.map(p => `<section class="para" id="p-${p.key}"><h3><a href="${pfad(p)}">${nummer(p)}</a>${esc(p.name)}</h3><ol class="text${p.absaetze.length === 1 ? ' einzeln' : ''}">${p.absaetze.map(a => `<li>${text(a.text)}${a.liste.length ? `<ul>${a.liste.map(l => `<li>${text(l)}</li>`).join('')}</ul>` : ''}</li>`).join('')}</ol>${p.strafen.length ? tabelle(p.strafen) : ''}</section>`).join('')}`).join('')}</article></div>`;
    $('#druck').onclick = () => window.print();
    const ziel = key && document.getElementById('p-' + key);
    if (ziel) { ziel.classList.add('ziel'); ziel.scrollIntoView({ behavior: 'instant' }); return true; }
  };
  S.katalog = () => {
    const quellen = G.filter(g => taten.some(t => t.p.gesetz === g));
    main.innerHTML = kopfteil('Strafenkatalog', 'Regelstrafen für alle Taten. Gerichte dürfen mit Begründung abweichen.') +
      `<div class="filter"><input type="search" id="kq" aria-label="Katalog filtern" placeholder="Tat suchen"><select id="kg" aria-label="Gesetz wählen"><option value="">Alle Gesetze</option>${quellen.map(g => `<option value="${g.id}">${esc(g.kurz)}</option>`).join('')}</select></div><div id="kt"></div>`;
    const zeig = () => { const q = $('#kq').value.trim().toLowerCase(), g = $('#kg').value; const l = taten.filter(t => (!g || t.p.gesetz.id === g) && (t.name + ' ' + t.p.name).toLowerCase().includes(q)); $('#kt').innerHTML = l.length ? tabelle(l, true) : '<p>Keine Tat gefunden. Versuch es mit einem anderen Begriff.</p>'; };
    $('#kq').oninput = zeig; $('#kg').onchange = zeig; zeig();
  };

  /* ---------- Strafrechner (Regeln: StGB, Strafzumessung) ---------- */
  const akte = { posten: [], um: {} };
  const UM = [['gestaendnis', 'Geständnis', -25], ['hilfe', 'Hilfe bei der Aufklärung', -15], ['rueckfall', 'Gleichartige Tat in den letzten 14 Tagen', 25]];
  const MAX_HE = 120;
  function berechne(posten, um) {
    const w = posten.map(x => ({ g: x.t.geld * (x.versuch ? .5 : 1), h: x.t.haft * (x.versuch ? .5 : 1), p: x.t.punkte }));
    const h = w.map(x => x.h).sort((a, b) => b - a);
    const f = 1 + UM.reduce((s, u) => s + (um[u[0]] ? u[2] : 0), 0) / 100;
    const haftRoh = Math.round(h.reduce((s, x, i) => s + (i ? x / 2 : x), 0) * f);
    return { geld: Math.round(w.reduce((s, x) => s + x.g, 0) * f), haft: Math.min(MAX_HE, haftRoh), gekappt: haftRoh > MAX_HE, punkte: w.reduce((s, x) => s + x.p, 0), gericht: posten.some(x => /Gericht/.test(x.t.zusatz)) };
  }
  window.DOJ = { berechne, taten, paras, finde };
  S.rechner = () => {
    main.innerHTML = kopfteil('Strafrechner', `Die höchste Haftstrafe zählt voll, jede weitere zur Hälfte. Grundlage sind ${link('stgb.mehrere')} und ${link('stgb.milderung')}.`) +
      `<div class="rechner"><section><h2>Taten auswählen</h2><input type="search" id="rq" style="margin-top:.8rem" aria-label="Tat suchen" placeholder="Tat suchen"><ul class="taten" id="rl"></ul></section><section class="akte" aria-label="Akte" id="ra"></section></div>`;
    const liste = () => { const q = $('#rq').value.trim().toLowerCase(); const l = taten.filter(t => (t.name + ' ' + t.p.gesetz.kurz).toLowerCase().includes(q)); $('#rl').innerHTML = l.map(t => `<li><button data-id="${t.id}"><span>${esc(t.name)}<small>${esc(zitat(t.p))}</small></span><span class="zahl">${geld(t.geld)}<small>${t.haft ? t.haft + ' HE' : 'keine Haft'}</small></span></button></li>`).join('') || '<li style="padding:1rem">Keine Tat gefunden.</li>'; };
    const zeichne = () => {
      const e = berechne(akte.posten, akte.um);
      $('#ra').innerHTML = `<h2>Akte</h2>` + (akte.posten.length ? `<ul>${akte.posten.map((x, i) => `<li>${esc(x.t.name)}<div><label class="haken"><input type="checkbox" data-versuch="${i}" ${x.versuch ? 'checked' : ''}>Nur versucht</label><button data-weg="${i}" aria-label="${esc(x.t.name)} entfernen">Entfernen</button></div></li>`).join('')}</ul>
        <h3>Umstände</h3>${UM.map(u => `<label class="haken"><input type="checkbox" data-um="${u[0]}" ${akte.um[u[0]] ? 'checked' : ''}>${u[1]} (${u[2] > 0 ? '+' : '−'}${Math.abs(u[2])} %)</label>`).join('')}
        <dl class="summe"><div><dt>Geldstrafe</dt><dd>${geld(e.geld)}</dd></div><div><dt>Haft</dt><dd>${e.haft} HE</dd></div><div><dt>Punkte</dt><dd>${e.punkte}</dd></div></dl>
        ${e.gekappt ? `<p class="warnung">Auf ${MAX_HE} HE begrenzt. Mehr darf nur ein Gericht verhängen.</p>` : ''}${e.gericht ? '<p class="warnung">Mindestens eine Tat muss vor Gericht entschieden werden.</p>' : ''}
        <div class="reihe"><button class="knopf" id="rk">Akte kopieren</button><button class="knopf leicht" id="rn">Leeren</button></div>` : '<p class="einleitung" style="font-size:1rem">Noch keine Tat ausgewählt. Tippe links auf einen Eintrag.</p>');
      if (!akte.posten.length) return;
      $('#rk').onclick = () => kopiere(['AKTE | ' + E.behoerde, '', ...akte.posten.map(x => `- ${x.t.name}${x.versuch ? ' (Versuch)' : ''}, ${zitat(x.t.p)}`), ...UM.filter(u => akte.um[u[0]]).map(u => 'Umstand: ' + u[1]), '', 'Geldstrafe: ' + geld(e.geld), 'Haft: ' + e.haft + ' HE', 'Punkte: ' + e.punkte, ...(e.gericht ? ['Entscheidung durch ein Gericht erforderlich'] : [])].join('\n'));
      $('#rn').onclick = () => { akte.posten = []; akte.um = {}; zeichne(); };
    };
    $('#rq').oninput = liste;
    $('#rl').onclick = ev => { const b = ev.target.closest('button'); if (!b) return; akte.posten.push({ t: taten.find(t => t.id === b.dataset.id), versuch: false }); zeichne(); melde('Zur Akte hinzugefügt'); };
    $('#ra').onclick = ev => { const i = ev.target.dataset.weg; if (i !== undefined) { akte.posten.splice(+i, 1); zeichne(); } };
    $('#ra').onchange = ev => { const d = ev.target.dataset; if (d.um) akte.um[d.um] = ev.target.checked; if (d.versuch !== undefined) akte.posten[+d.versuch].versuch = ev.target.checked; zeichne(); };
    liste(); zeichne();
  };
  S.rechte = () => {
    main.innerHTML = kopfteil('Deine Rechte', 'Das gilt bei jeder Kontrolle und jeder Festnahme, egal was dir vorgeworfen wird.') +
      `<ul class="rechte">${I.rechte.map(r => `<li><h3>${r[0]}</h3><p>${r[1]}</p>${link(r[2])}</li>`).join('')}</ul><section class="abschnitt"><h2>So läuft ein Verfahren ab</h2><ol class="ablauf">${I.verfahren.map(v => `<li><div><h3>${v[0]}</h3><p>${v[1]} ${link(v[2])}</p></div><em>${v[3]}</em></li>`).join('')}</ol></section>`;
  };
  S.formulare = id => {
    const f = I.formulare.find(x => x.id === id) || I.formulare[0];
    const d = nurWeb(E.discord);
    main.innerHTML = kopfteil('Formulare', 'Ausfüllen, kopieren und beim DOJ einreichen. Die Seite speichert und versendet nichts.') +
      `<div class="formular"><nav aria-label="Formulare">${I.formulare.map(x => `<a href="#/formulare/${x.id}" ${x === f ? 'aria-current="page"' : ''}>${x.name}<small>${x.info}</small></a>`).join('')}</nav><form><h2>${f.name}</h2>${f.felder.map((x, i) => `<label>${x[0]}${x[1] === 'lang' ? `<textarea name="f${i}" rows="4"></textarea>` : x[1] === 'wahl' ? `<select name="f${i}">${x[2].map(o => `<option>${o}</option>`).join('')}</select>` : `<input type="text" name="f${i}">`}</label>`).join('')}<div class="reihe"><button class="knopf">Text kopieren</button>${d ? `<a class="knopf leicht" href="${esc(d)}" target="_blank" rel="noopener">Discord öffnen</a>` : ''}</div></form></div>`;
    $('.formular form').onsubmit = e => { e.preventDefault(); kopiere('**' + f.name + '**\n\n' + f.felder.map((x, i) => `**${x[0]}:** ${e.target['f' + i].value.trim() || '-'}`).join('\n')); };
  };
  S.anwaelte = () => {
    main.innerHTML = kopfteil('Anwaltsregister', 'Nur wer hier steht, darf vor Gericht vertreten. Geregelt in ' + link('anwalt.zulassung') + '.') +
      (E.anwaelte.length ? `<div class="rahmen" style="margin-top:2rem"><table><thead><tr><th>Name</th><th>Kanzlei</th><th>Schwerpunkt</th><th>Telefon</th><th>Neue Mandate</th></tr></thead><tbody>${E.anwaelte.map(a => `<tr><td><b>${esc(a.name)}</b></td><td>${esc(a.kanzlei || '-')}</td><td>${esc(a.schwerpunkt || '-')}</td><td>${esc(a.telefon || '-')}</td><td>${a.frei ? 'Ja' : 'Nein'}</td></tr>`).join('')}</tbody></table></div>` : '<p class="warnung" style="margin-top:2rem;max-width:42rem">Zurzeit ist kein Anwalt eingetragen. Wende dich für einen Pflichtverteidiger direkt an das DOJ.</p>') +
      `<section class="abschnitt"><h2>Anwalt werden</h2><p class="einleitung">Voraussetzung ist eine bestandene Prüfung beim DOJ. <a href="#/formulare/termin">Prüfungstermin anfragen</a></p></section>`;
  };
  S.glossar = () => { main.innerHTML = kopfteil('Begriffe erklärt') + `<dl class="glossar">${I.glossar.map(x => `<dt>${x[0]}</dt><dd>${x[1]}</dd>`).join('')}</dl>`; };
  S.suche = roh => {
    const q = (roh || '').trim(), w = q.toLowerCase().split(/\s+/).filter(Boolean);
    const tr = w.length ? paras.map(p => { const inh = [...p.absaetze.flatMap(a => [a.text, ...a.liste]).map(klar), ...p.strafen.map(s => s.name)], alles = (p.name + ' ' + zitat(p) + ' ' + inh.join(' ')).toLowerCase(); if (!w.every(x => alles.includes(x))) return null; return { p, s: w.some(x => p.name.toLowerCase().includes(x)) ? 2 : p.strafen.some(s => w.some(x => s.name.toLowerCase().includes(x))) ? 1 : 0, z: inh.find(z => w.some(x => z.toLowerCase().includes(x))) || inh[0] }; }).filter(Boolean).sort((a, b) => b.s - a.s) : [];
    const re = w.length ? new RegExp('(' + w.map(x => x.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')).join('|') + ')', 'ig') : null;
    const hervor = s => re ? s.split(re).map((t, i) => i % 2 ? `<mark>${esc(t)}</mark>` : esc(t)).join('') : esc(s);
    main.innerHTML = kopfteil('Suche') + `<form class="suche" role="search"><input type="search" name="q" aria-label="Gesetze durchsuchen" value="${esc(q)}"><button class="knopf">Suchen</button></form><p class="einleitung">${tr.length === 1 ? '1 Treffer' : tr.length + ' Treffer'}${tr.length ? '' : '. Versuch es mit einem kürzeren Begriff.'}</p><ul class="treffer">${tr.map(t => `<li><h3><a href="${pfad(t.p)}">${esc(zitat(t.p))}</a> ${hervor(t.p.name)}</h3><p>${hervor(t.z)}</p></li>`).join('')}</ul>`;
    $('.suche').onsubmit = e => { e.preventDefault(); location.hash = '#/suche/' + encodeURIComponent(e.target.q.value.trim()); };
  };
  S.fehlt = () => { main.innerHTML = kopfteil('Seite nicht gefunden', 'Der Link ist veraltet oder falsch. <a href="#/">Zur Startseite</a>'); };

  let erst = true;
  function route() {
    const teile = location.hash.replace(/^#\/?/, '').split('/').map(x => { try { return decodeURIComponent(x); } catch (_) { return x; } });
    const name = teile[0];
    const gescrollt = (Object.prototype.hasOwnProperty.call(S, name) ? S[name] : S.fehlt)(...teile.slice(1));
    if (!gescrollt) window.scrollTo({ top: 0, behavior: 'instant' });
    document.querySelectorAll('#nav a').forEach(a => { const z = a.getAttribute('href').slice(2); (z === name || (z === 'gesetze' && name === 'gesetz')) ? a.setAttribute('aria-current', 'page') : a.removeAttribute('aria-current'); });
    $('#nav').classList.remove('offen'); $('#menue').setAttribute('aria-expanded', 'false');
    const h = $('h1', main); document.title = (name && h ? h.textContent + ' | ' : '') + E.behoerde + ' | ' + E.server;
    if (!erst) main.focus({ preventScroll: true }); erst = false;
  }
  $('#m-behoerde').textContent = E.behoerde; $('#m-server').textContent = E.server;
  $('#f-text').textContent = 'Fiktive Behörde des Roleplay-Projekts ' + E.server + '. Kein echtes Recht, keine Rechtsberatung.';
  if (nurWeb(E.discord)) $('#f-discord').innerHTML = `<a href="${esc(E.discord)}" target="_blank" rel="noopener">Discord</a>`;
  $('.sprung').onclick = e => { e.preventDefault(); main.focus(); };
  $('#menue').onclick = () => { const o = $('#nav').classList.toggle('offen'); $('#menue').setAttribute('aria-expanded', o); };
  window.addEventListener('hashchange', route); route();
})();
