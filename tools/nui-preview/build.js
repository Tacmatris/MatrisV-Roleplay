#!/usr/bin/env node
/*
  NUI-Vorschau :: build.js
  Baut aus den echten Oberflaechen (html/index.html, style.css, app.js, rm_theme.css, rm_ui.js) eigenstaendige
  HTML-Dateien mit Beispieldaten nach docs/ui-preview/. Schriften werden eingebettet, es gibt keinen Netzabruf.

  Aufruf (aus dem Repo-Root):  node tools/nui-preview/build.js
  Danach docs/ui-preview/index.html im Browser oeffnen.
*/
'use strict';
const fs = require('fs');
const path = require('path');
const { spawnSync } = require('child_process');

const ROOT = path.resolve(__dirname, '..', '..');
const OUT = path.join(ROOT, 'docs', 'ui-preview');
const TOOL = __dirname;

/** Oberflaechen in Anzeige-Reihenfolge. mock = tools/nui-preview/mocks/<id>.js */
const UIS = [
  { id: 'rm_job_creator', res: 'rm_job_creator', page: 'resources/[rm]/rm_job_creator/html/index.html', part: 'Teil 1', title: 'Job-Creator',
    desc: 'Meine Berufe, Chef-Ansicht (Personal, Kasse, Verträge), Freigaben und Admin-Editor für Jobs, Ränge und Capabilities.' },
  { id: 'notify', res: 'rm_core_bridge', page: 'resources/[rm]/rm_core_bridge/html/notify.html', part: 'Teil 1', title: 'Benachrichtigungen',
    desc: 'Die gemeinsamen Hinweise am Bildschirmrand (Info, Erfolg, Warnung, Fehler).' },
  { id: 'ox_target', res: 'ox_target', page: 'resources/[ox]/ox_target/web/index.html', part: 'Teil 1', title: 'Zielauswahl',
    desc: 'Das Messing-Auge und die Handlungsliste von ox_target im Western-Stil, mit Tastatur und Untermenüs.' },
  { id: 'rm_shops', res: 'rm_shops', page: 'resources/[rm]/rm_shops/html/index.html', part: 'Teil 2', title: 'Läden',
    desc: 'Gemischtwarenladen mit Warenkorb, Ankauf und Kassenbuch für den Ladenbetrieb.' },
  { id: 'rm_law', res: 'rm_law', page: 'resources/[rm]/rm_law/html/index.html', part: 'Teil 2', title: 'Gesetz',
    desc: 'Sheriff-Büro: Personenakte, Steckbriefe, Haftbefehle, Strafen, Kopfgelder; Strafzettel und Haftanzeige.' },
  { id: 'rm_doctor', res: 'rm_doctor', page: 'resources/[rm]/rm_doctor/html/index.html', part: 'Teil 2', title: 'Arzt',
    desc: 'Behandlungsmenü am Patienten, Praxis-Schreibtisch, Rechnungen, Atteste und Quarantäne.' },
  { id: 'rm_banking', res: 'rm_banking', page: 'resources/[rm]/rm_banking/html/index.html', part: 'Teil 3', title: 'Bank',
    desc: 'Konto, Überweisung, Schecks, Kredite, Schließfächer und Gemeinschaftskonten; Bankangestellten-Ansicht.' },
  { id: 'rm_government', res: 'rm_government', page: 'resources/[rm]/rm_government/html/index.html', part: 'Teil 3', title: 'Stadtverwaltung',
    desc: 'Stadtkasse, Steuersätze, Gewerbescheine, Schulden und Amtsblatt.' },
  { id: 'rm_civil_licenses', res: 'rm_civil_licenses', page: 'resources/[rm]/rm_civil_licenses/html/index.html', part: 'Teil 3', title: 'Bürgeramt',
    desc: 'Scheine mit Prüfung, Verleih, Gelegenheitsarbeit, Händler und Stadtführung.' },
  { id: 'rm_economy_jobs', res: 'rm_economy_jobs', page: 'resources/[rm]/rm_economy_jobs/html/index.html', part: 'Teil 3', title: 'Wirtschaft',
    desc: 'Warenbörse, Aufträge, Großhandel, Felder und Fracht der Betriebe.' },
  { id: 'rm_stables', res: 'rm_stables', page: 'resources/[rm]/rm_stables/html/index.html', part: 'Teil 4', title: 'Stall',
    desc: 'Meine Pferde und Wagen, Pferdekauf, Stall-Bestand, Betrieb, Dienst-Fuhrpark und Brandzeichen.' },
  { id: 'rm_vet_breeding', res: 'rm_vet_breeding', page: 'resources/[rm]/rm_vet_breeding/html/index.html', part: 'Teil 4', title: 'Tierarzt & Zucht',
    desc: 'Untersuchung mit Befund und Behandlung, Deckschein, Praxis mit Rechnungen, Fohlen und Praxis-Tierarzt.' },
  { id: 'rm_wrangler', res: 'rm_wrangler', page: 'resources/[rm]/rm_wrangler/html/index.html', part: 'Teil 4', title: 'Wildpferde-Koppel',
    desc: 'Gefangene Wildpferde zureiten, verkaufen, übernehmen oder freilassen.' },
  { id: 'rm_companions', res: 'rm_companions', page: 'resources/[rm]/rm_companions/html/index.html', part: 'Teil 4', title: 'Hundezwinger',
    desc: 'Eigene Hunde, Kauf, Verkauf und Spürhund-Ausgabe für das Gesetz.' },
  { id: 'rm_ballistics', res: 'rm_ballistics', page: 'resources/[rm]/rm_ballistics/html/index.html', part: 'Teil 5', title: 'Waffenregister & Ballistik',
    desc: 'Eigene Waffen, Eintragen am Schalter, Seriennummer-Abfrage und Labor mit Auswertung, Vergleich und Testschuss.' },
  { id: 'rm_aliases', res: 'rm_aliases', page: 'resources/[rm]/rm_aliases/html/index.html', part: 'Teil 5', title: 'Rufzeichen & Kopfgeld',
    desc: 'Eigenes Rufzeichen mit Ruchlosigkeit und Maske; Fahndungsbuch mit Steckbriefen für Kopfgeldjäger und Gesetz.' },
  { id: 'rm_justice_crime', res: 'rm_justice_crime', page: 'resources/[rm]/rm_justice_crime/html/index.html', part: 'Teil 5', title: 'Gericht & Justiz',
    desc: 'Eigene Verfahren, Akten, Anklage, Kaution, Urteil mit Strafrahmen und Gnadengesuche mit Gegenzeichnung.' },
  { id: 'rm_gangs_turf', res: 'rm_gangs_turf', page: 'resources/[rm]/rm_gangs_turf/html/index.html', part: 'Teil 5', title: 'Banden-Reviere',
    desc: 'Revierbuch mit Einfluss, Revierkriegen und Schutzverträgen; Schutz-Angebot an eine Geschäftsleitung.' },
  { id: 'rm_laundering', res: 'rm_laundering', page: 'resources/[rm]/rm_laundering/html/index.html', part: 'Teil 5', title: 'Geldwäsche & Firmen',
    desc: 'Briefkastenfirma gründen und verwalten, Schwarzgeld im Kontor waschen, Betriebsprüfung der Steuerbehörde.' },
  { id: 'rm_smuggler_tunnels', res: 'rm_smuggler_tunnels', page: 'resources/[rm]/rm_smuggler_tunnels/html/index.html', part: 'Teil 5', title: 'Schmuggler-Tunnel',
    desc: 'Tunnelbuch, Handlungen am Eingang (Durchgang, Abstützen, Versiegeln) und Schmuggelhandel mit Kisten.' },
  { id: 'rm_seasons', res: 'rm_seasons', page: 'resources/[rm]/rm_seasons/html/index.html', part: 'Teil 6', title: 'Almanach & Jahreszeiten',
    desc: 'Kalender mit Wetter und Ereignissen, Preis- und Ertragsfaktoren der Saison und Lieferungen an den Stadtbedarf.' },
  { id: 'rm_housing', res: 'rm_housing', page: 'resources/[rm]/rm_housing/html/index.html', part: 'Teil 6', title: 'Haus & Grundbuchamt',
    desc: 'Haustür (Schlüssel, Einbruch, Durchsuchung), eigene Immobilien mit Miete und Ausbau, Grundbuchamt für Bürger und Beamte.' },
  { id: 'rm_blacksmith', res: 'rm_blacksmith', page: 'resources/[rm]/rm_blacksmith/html/index.html', part: 'Teil 6', title: 'Schmiede',
    desc: 'Esse mit Hitze, Rezepte mit Qualität, Reparatur, Hufbeschlag, Bestellungen in Treuhand, Ankauf und Rechnung.' },
  { id: 'rm_hunting_tanning', res: 'rm_hunting_tanning', page: 'resources/[rm]/rm_hunting_tanning/html/index.html', part: 'Teil 6', title: 'Jagd & Gerberei',
    desc: 'Jagdbuch mit Schonzeiten und Quoten, Fallen, Gerberei, Metzger, Pelzhändler und Hehler sowie die Wildhut.' },
  { id: 'rm_immersion', res: 'rm_immersion', page: 'resources/[rm]/rm_immersion/html/index.html', part: 'Teil 6', title: 'Rollenspiel & Alltag',
    desc: 'Emotes allein und zu zweit, Bekanntschaften, Beschreibung, Pflege und Kälte, Lagerfeuer und Kochen; Ansicht /ansehen.' },
  { id: 'rm_railroad', res: 'rm_railroad', page: 'resources/[rm]/rm_railroad/html/index.html', part: 'Teil 7', title: 'Eisenbahn',
    desc: 'Fahrkarten mit Umstieg und Klassen, Bahnsteig, Frachtschalter, Bahndienst (Zug, Verladen, Kontrolle), Stellwerk und Fahrplan.' },
  { id: 'rm_postal_stagecoach', res: 'rm_postal_stagecoach', page: 'resources/[rm]/rm_postal_stagecoach/html/index.html', part: 'Teil 7', title: 'Post & Postkutsche',
    desc: 'Postfach, Briefe mit Poststempel, Telegramme, Pakete, Kutschfahrscheine, Telegraf, Zustellung, Postsack und Abschrift.' },
  { id: 'rm_steamboats', res: 'rm_steamboats', page: 'resources/[rm]/rm_steamboats/html/index.html', part: 'Teil 7', title: 'Flussdampfer & Hafen',
    desc: 'Dampferkarten, Anleger, Hafenkontor mit Ein- und Ausfuhr, Kapitänsdienst, Hafenamt mit Zollsatz und Hafenbuch.' },
  { id: 'rm_convoys', res: 'rm_convoys', page: 'resources/[rm]/rm_convoys/html/index.html', part: 'Teil 7', title: 'Trecks & Wagenzüge',
    desc: 'Treckbüro mit Routen und Beitritt, laufender Treck mit Wegpunkten und Ereignissen, Hehler und Treckbuch.' },
  { id: 'rm_cartography', res: 'rm_cartography', page: 'resources/[rm]/rm_cartography/html/index.html', part: 'Teil 7', title: 'Kartografie',
    desc: 'Entdeckerbuch mit Skizzenkarte (Raster), Landmarken, Regionen-Meilensteine, Erstentdecker und Zeichentisch.' },
  { id: 'rm_saloon', res: 'rm_saloon', page: 'resources/[rm]/rm_saloon/html/index.html', part: 'Teil 8', title: 'Saloon',
    desc: 'Tresen mit Karte, Bedienung und NPC-Wirt, Bestand und Preise, Kassenbuch; Siebzehn und Vier und Five Card Draw am Spieltisch.' },
  { id: 'rm_theater_boxing', res: 'rm_theater_boxing', page: 'resources/[rm]/rm_theater_boxing/html/index.html', part: 'Teil 8', title: 'Theater & Boxclub',
    desc: 'Spielplan, Eintrittskarten, Einlass, Trinkgeld und Bewertung, Intendanz mit Gage; Kampfkarte, Totalisator, Rangliste, Ringrichter und Promoter.' },
  { id: 'rm_fair_circus', res: 'rm_fair_circus', page: 'resources/[rm]/rm_fair_circus/html/index.html', part: 'Teil 8', title: 'Jahrmarkt & Zirkus',
    desc: 'Tagespass, spielbare Schießbude und Hau den Lukas (Seed vom Server), Wahrsagerin, Preisbude, Tombola, Manege und Direktion.' },
  { id: 'rm_tournaments', res: 'rm_tournaments', page: 'resources/[rm]/rm_tournaments/html/index.html', part: 'Teil 8', title: 'Turniere & Wettkämpfe',
    desc: 'Aushänge mit Anmeldung, Siegwetten und Live-Stand, Ergebnisse mit Preisen, Ranglisten Rennen und Zielschießen, Verbandsbüro.' },
  { id: 'rm_events_rush', res: 'rm_events_rush', page: 'resources/[rm]/rm_events_rush/html/index.html', part: 'Teil 8', title: 'Gold- & Edelsteinrausch',
    desc: 'Rausch-Gebiet mit Vorrat, Claim abstecken oder aufgeben, Schürfschein und Tagesgrenze; Probieramt mit Sättigungspreisen.' },
  { id: 'rm_photography', res: 'rm_photography', page: 'resources/[rm]/rm_photography/html/index.html', part: 'Teil 8', title: 'Fotografie & Zeitung',
    desc: 'Redaktion mit Dunkelkammer, Portrait, neuer Ausgabe und Presseausweisen; Zeitungsstand, Zeitung lesen und Fotoalbum.' },
  { id: 'rm_auctions', res: 'rm_auctions', page: 'resources/[rm]/rm_auctions/html/index.html', part: 'Teil 9', title: 'Auktionshaus & Händler',
    desc: 'Katalog mit Treuhand-Geboten und Sniping-Schutz, Einliefern, Saal-Auktion mit Auktionator und fahrender Händler mit Ankauf.' },
  { id: 'rm_player_markets', res: 'rm_player_markets', page: 'resources/[rm]/rm_player_markets/html/index.html', part: 'Teil 9', title: 'Marktstände',
    desc: 'Stand aufstellen (Sperrzonen, Marktschein, Standgeld), Kunde und Betreiber mit Ware und Kasse, Sheriff-Kontrolle und Marktmeister.' },
  { id: 'rm_elections', res: 'rm_elections', page: 'resources/[rm]/rm_elections/html/index.html', part: 'Teil 9', title: 'Wahlen',
    desc: 'Wahllokal mit Aufstellung, Wahlkampf und geheimer Abstimmung, Kandidatur, Ergebnis, Wahlausschuss, Anschlagtafel und Übersicht.' },
  { id: 'rm_church_legacy', res: 'rm_church_legacy', page: 'resources/[rm]/rm_church_legacy/html/index.html', part: 'Teil 9', title: 'Kirche & Nachlass',
    desc: 'Testament mit Erben und Beglaubigung, Depot, Erbstücke, Trauung und Scheidung, Kirchenladen, Nachlass-Amt und Friedhof.' },
  { id: 'rm_archives', res: 'rm_archives', page: 'resources/[rm]/rm_archives/html/index.html', part: 'Teil 9', title: 'Archiv & Tagebücher',
    desc: 'Register mit Suche, Lesesaal, Hinterlegung, Echtheitsprüfung, Memoiren-Druck, beglaubigte Abschrift; Tagebuch und Buch lesen.' },
];

const read = (p) => fs.readFileSync(p, 'utf8');
const exists = (p) => { try { return fs.statSync(p).isFile(); } catch (e) { return false; } };
const SKIP_FONTS = /fa-brands-400|fa-v4compatibility/;
const MIME = { '.woff2': 'font/woff2', '.woff': 'font/woff', '.ttf': 'font/ttf', '.png': 'image/png', '.svg': 'image/svg+xml', '.jpg': 'image/jpeg' };

/** cfx-nui-<res>/<pfad> -> Datei im Repo */
function resolveRef(ref, baseDir) {
  const m = /^https:\/\/cfx-nui-([^/]+)\/(.+)$/.exec(ref);
  if (m) {
    for (const group of fs.readdirSync(path.join(ROOT, 'resources'))) {
      const p = path.join(ROOT, 'resources', group, m[1], m[2]);
      if (exists(p)) return p;
    }
    throw new Error('nicht gefunden: ' + ref);
  }
  return path.join(baseDir, ref);
}

/**
 * url(...) in CSS: lokale Dateien als data:-URI einbetten. Jede Datei nur beim ersten Vorkommen:
 * Font Awesome verweist fuer v4/v5-Kompatibilitaet mehrfach auf dieselben Schriften (sonst ~1 MB je Seite).
 */
function inlineCssUrls(css, cssFile) {
  const seen = new Set();
  return css.replace(/url\(\s*(['"]?)([^'")]+)\1\s*\)/g, (all, q, ref) => {
    if (/^(data:|https?:|#)/.test(ref)) return all;
    const file = path.join(path.dirname(cssFile), ref.split(/[?#]/)[0]);
    if (SKIP_FONTS.test(file) || !exists(file) || seen.has(file)) return 'url(data:,)';
    seen.add(file);
    const mime = MIME[path.extname(file).toLowerCase()] || 'application/octet-stream';
    return `url(data:${mime};base64,${fs.readFileSync(file).toString('base64')})`;
  });
}
const cssBlock = (file) => `<style>/* ${path.relative(ROOT, file)} */\n${inlineCssUrls(read(file), file).replace(/<\/style/gi, '<\\/style')}\n</style>`;
const jsBlock = (code, label) => `<script>/* ${label} */\n${code.replace(/<\/script/gi, '<\\/script')}\n</script>`;

/**
 * Daten aus echten Konfigurationen: gen/<id>.lua erzeugt mocks/<id>.data.js (falls lua5.4 vorhanden),
 * sonst wird die eingecheckte Datei verwendet.
 */
function dataBlocks(ui) {
  const gen = path.join(TOOL, 'gen', ui.id + '.lua');
  const dataFile = path.join(TOOL, 'mocks', ui.id + '.data.js');
  if (exists(gen)) {
    const r = spawnSync('lua5.4', [path.relative(ROOT, gen)], { cwd: ROOT, encoding: 'utf8', maxBuffer: 16 * 1024 * 1024 });
    if (r.status === 0 && r.stdout) fs.writeFileSync(dataFile, r.stdout);
    else console.warn(`  Hinweis: ${path.relative(ROOT, gen)} nicht ausgefuehrt (${r.error ? r.error.code : (r.stderr || '').trim()}) - nutze vorhandene Daten`);
  }
  return exists(dataFile) ? [jsBlock(read(dataFile), 'tools/nui-preview/mocks/' + ui.id + '.data.js')] : [];
}

function buildUi(ui) {
  const pageFile = path.join(ROOT, ui.page);
  const baseDir = path.dirname(pageFile);
  const mockFile = path.join(TOOL, 'mocks', ui.id + '.js');
  let html = read(pageFile);
  html = html.replace(/<link\s+rel="stylesheet"\s+href="([^"]+)"\s*\/?>/g, (all, ref) => cssBlock(resolveRef(ref, baseDir)));
  html = html.replace(/<script\s+src="([^"]+)"\s*><\/script>/g, (all, ref) => {
    const f = resolveRef(ref, baseDir);
    return jsBlock(read(f), path.relative(ROOT, f));
  });
  const head = [
    `<meta name="viewport" content="width=device-width, initial-scale=1">`,
    `<script>window.__PV_RES = ${JSON.stringify(ui.res)};</script>`,
    jsBlock(read(path.join(TOOL, 'harness.js')), 'tools/nui-preview/harness.js'),
    cssBlock(path.join(TOOL, 'harness.css')),
  ].join('\n');
  html = html.replace(/<head>/i, () => '<head>\n' + head);
  html = html.replace(/<title>([^<]*)<\/title>/i, (all, t) => `<title>Vorschau · ${ui.title} (${t})</title>`);
  const tail = [
    ...dataBlocks(ui),
    jsBlock(read(mockFile), 'tools/nui-preview/mocks/' + ui.id + '.js'),
    '<script>Preview.start();</script>',
  ].join('\n');
  html = html.replace(/<\/body>/i, () => tail + '\n</body>');
  const banner = `<!-- Erzeugt von tools/nui-preview/build.js aus ${ui.page} - nicht von Hand bearbeiten. -->\n`;
  fs.writeFileSync(path.join(OUT, ui.id + '.html'), html.replace(/^<!DOCTYPE html>\s*/i, () => '<!DOCTYPE html>\n' + banner));
}

function buildIndex(built) {
  const theme = path.join(ROOT, 'resources', '[rm]', 'rm_core_bridge', 'html', 'rm_theme.css');
  const esc = (s) => String(s).replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
  const parts = [...new Set(built.map((u) => u.part))];
  const sections = parts.map((p) => `
    <section class="part">
      <h2 class="rm-title">${esc(p)}</h2>
      <div class="grid">${built.filter((u) => u.part === p).map((u) => `
        <a class="tile rm-parchment" href="${esc(u.id)}.html">
          <span class="t">${esc(u.title)}</span>
          <span class="r">${esc(u.res)}</span>
          <span class="d">${esc(u.desc)}</span>
        </a>`).join('')}
      </div>
    </section>`).join('');
  const html = `<!DOCTYPE html>
<!-- Erzeugt von tools/nui-preview/build.js - nicht von Hand bearbeiten. -->
<html lang="de">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>MatrisV · NUI-Vorschau</title>
<meta name="claude:search" content="Galerie interaktiver Vorschauen der Spiel-Oberflächen eines RedM-Rollenspielservers im Western-Stil mit Pergament, Messing und Leder. Jede Karte öffnet ein Spielfenster wie Bank, Sheriff-Büro, Stall oder Job-Creator, das sich mit Maus und Tastatur bedienen lässt. Beispieldaten und nachgestellte Server-Antworten, mit Steuerleiste für Ansichten und Ereignisse.">
${cssBlock(theme)}
<style>
  html, body { margin: 0; min-height: 100%; }
  body { background: radial-gradient(ellipse at top, #4d3423, #1b120c 70%); color: var(--rm-parchment-100); font-family: var(--rm-font-body); }
  .wrap { max-width: 1180px; margin: 0 auto; padding: 32px 20px 60px; }
  header.top { display: flex; flex-direction: column; gap: 6px; margin-bottom: 18px; }
  header.top h1 { margin: 0; font-size: 34px; }
  header.top p { margin: 0; color: var(--rm-parchment-300); font-size: 17px; max-width: 820px; }
  .part h2 { font-size: 22px; margin: 26px 0 10px; color: var(--rm-brass-light); }
  .grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(250px, 1fr)); gap: 14px; }
  .tile { display: flex; flex-direction: column; gap: 4px; padding: 14px 16px; text-decoration: none; color: var(--rm-ink); border-radius: var(--rm-radius);
    transition: transform .12s ease, box-shadow .12s ease; }
  .tile:hover, .tile:focus-visible { transform: translateY(-2px); box-shadow: 0 10px 24px rgba(0,0,0,.55); outline: none; }
  .tile .t { font-family: var(--rm-font-title); font-size: 20px; }
  .tile .r { font-family: ui-monospace, Menlo, Consolas, monospace; font-size: 12px; color: var(--rm-ink-soft); }
  .tile .d { font-size: 15px; line-height: 1.3; }
  .howto { margin-top: 30px; padding: 14px 18px; border: 1px solid var(--rm-brass-dark); border-radius: var(--rm-radius); background: rgba(0,0,0,.25); font-size: 16px; }
  .howto b { color: var(--rm-brass-light); }
  code { font-family: ui-monospace, Menlo, Consolas, monospace; font-size: 13px; }
</style>
</head>
<body>
<div class="wrap">
  <header class="top">
    <h1 class="rm-title">MatrisV · Spiel-Oberflächen</h1>
    <p>Interaktive Vorschau aller NUI-Fenster mit Beispieldaten. Es ist der echte Code der Ressourcen; nur das Spiel und der Server sind nachgestellt.</p>
  </header>
  ${sections}
  <div class="howto">
    <b>So geht's:</b> Eine Oberfläche öffnen und wie im Spiel bedienen (Maus, Zifferntasten für Reiter, ESC oder Rücktaste zum Schließen).
    Die Leiste unten links öffnet weitere Ansichten, löst Spielereignisse aus (Fortschritt, Zustimmungen), erzwingt Server-Fehler
    und zeigt jeden Aufruf, den die Oberfläche an den Server schickt. Neu bauen: <code>node tools/nui-preview/build.js</code>.
  </div>
</div>
</body>
</html>
`;
  fs.writeFileSync(path.join(OUT, 'index.html'), html);
}

function main() {
  fs.mkdirSync(OUT, { recursive: true });
  const only = process.argv.slice(2);
  const built = [];
  for (const ui of UIS) {
    if (!exists(path.join(TOOL, 'mocks', ui.id + '.js'))) continue;
    if (only.length && !only.includes(ui.id)) { built.push(ui); continue; }
    buildUi(ui);
    built.push(ui);
    const kb = Math.round(fs.statSync(path.join(OUT, ui.id + '.html')).size / 1024);
    console.log(`  ${ui.id}.html (${kb} KB)`);
  }
  buildIndex(built);
  console.log(`  index.html (${built.length} Oberflächen) -> ${path.relative(ROOT, OUT)}`);
}
main();
