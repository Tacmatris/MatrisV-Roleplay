window.INHALTE = {
  rechte: [
    ['Du darfst schweigen', 'Du musst nur deinen Namen nennen und dich ausweisen. Zum Vorwurf selbst musst du nichts sagen, und dein Schweigen darf nicht gegen dich gewertet werden.', 'verfassung.fair'],
    ['Du darfst den Grund erfahren', 'Frag ruhig nach, warum du angehalten oder festgenommen wirst. Der Anlass muss dir genannt werden.', 'stpo.identitaet'],
    ['Du darfst einen Anwalt verlangen', 'Ab diesem Moment ruht die Befragung. Auf deinen Anwalt wird 15 Minuten gewartet.', 'stpo.anwaltrecht'],
    ['Du wirst medizinisch versorgt', 'Verletzungen gehen vor. Erst die Behandlung, dann die Befragung.', 'stpo.belehrung'],
    ['Deine Wohnung ist geschützt', 'Lass dir den Beschluss zeigen. Ohne Beschluss muss Gefahr im Verzug vorliegen und begründet werden.', 'stpo.durchsuchung'],
    ['Du darfst vor Gericht', 'Du musst eine Strafe nach Katalog nicht hinnehmen und kannst stattdessen eine Verhandlung verlangen.', 'stpo.bescheid'],
    ['Du darfst dich beschweren', 'Hat sich jemand im Dienst falsch verhalten, prüft das DOJ den Fall. Dir darf daraus kein Nachteil entstehen.', 'dienst.beschwerde']
  ],
  verfahren: [
    ['Festnahme', 'Die Beamten nennen den Grund und sichern die Lage.', 'stpo.festnahme', 'sofort'],
    ['Belehrung', 'Du erfährst Vorwurf und Rechte. Ohne Belehrung zählt deine Aussage nicht.', 'stpo.belehrung', 'vor der ersten Frage'],
    ['Anwalt und Befragung', 'Du kannst reden, schweigen oder auf deinen Anwalt warten.', 'stpo.anwaltrecht', '15 Minuten Wartezeit'],
    ['Entscheidung', 'Strafe nach Katalog, Freilassung oder Abgabe an die Staatsanwaltschaft.', 'stpo.bescheid', 'binnen 60 Minuten'],
    ['Anklage', 'Bei Verhandlung gehen Anklage und Beweise an deine Verteidigung.', 'stpo.anklage', '48 Stunden vor Termin'],
    ['Verhandlung und Urteil', 'Beide Seiten tragen vor, du hast das letzte Wort.', 'stpo.ablauf', 'am Gerichtstermin'],
    ['Berufung', 'Ein anderer Richter prüft das Urteil neu.', 'stpo.rechtsmittel', 'binnen 7 Tagen']
  ],
  formulare: [
    { id: 'termin', name: 'Termin vereinbaren', info: 'Gespräch mit Richter, Staatsanwaltschaft oder Verwaltung', felder: [['Name', 'text'], ['Telefon', 'text'], ['Gesprächspartner', 'wahl', ['Richter', 'Staatsanwaltschaft', 'Verwaltung']], ['Wunschtermin', 'text'], ['Anliegen', 'lang']] },
    { id: 'anzeige', name: 'Anzeige erstatten', info: 'Eine Straftat melden', felder: [['Name', 'text'], ['Telefon', 'text'], ['Tatzeit und Ort', 'text'], ['Beschuldigte Person, falls bekannt', 'text'], ['Was ist passiert?', 'lang'], ['Zeugen und Beweise', 'lang']] },
    { id: 'klage', name: 'Zivilklage einreichen', info: 'Geld, Herausgabe oder Unterlassung fordern', felder: [['Kläger', 'text'], ['Beklagter', 'text'], ['Forderung', 'text'], ['Begründung', 'lang'], ['Beweise', 'lang']] },
    { id: 'berufung', name: 'Berufung oder Einspruch', info: 'Gegen ein Urteil oder Bußgeld vorgehen', felder: [['Name', 'text'], ['Aktenzeichen', 'text'], ['Datum der Entscheidung', 'text'], ['Warum ist sie falsch?', 'lang'], ['Neue Beweise', 'lang']] },
    { id: 'beschwerde', name: 'Beschwerde über Beamte', info: 'Fehlverhalten im Dienst melden', felder: [['Name', 'text'], ['Behörde und Dienstnummer', 'text'], ['Zeit und Ort', 'text'], ['Was ist passiert?', 'lang']] },
    { id: 'beschluss', name: 'Beschluss beantragen', info: 'Nur für Behörden', felder: [['Antragsteller und Dienstnummer', 'text'], ['Art', 'wahl', ['Durchsuchung', 'Haftbefehl', 'Sicherstellung']], ['Person oder Ort', 'text'], ['Verdacht und Beweise', 'lang'], ['Umfang', 'lang']] }
  ],
  glossar: [
    ['Anklage', 'Schriftlicher Vorwurf der Staatsanwaltschaft, über den ein Gericht entscheidet.'],
    ['Belehrung', 'Hinweis auf Vorwurf und Rechte vor der ersten Befragung.'],
    ['Beschluss', 'Richterliche Erlaubnis, etwa für eine Durchsuchung.'],
    ['Gefahr im Verzug', 'Warten würde Menschen gefährden oder Beweise vernichten.'],
    ['HE', 'Hafteinheit. Eine HE entspricht einer Minute Spielzeit.'],
    ['Kaution', 'Geld als Sicherheit, damit jemand bis zum Prozess frei bleibt.'],
    ['Mandant', 'Person, die von einem Anwalt vertreten wird.'],
    ['Plädoyer', 'Schlussvortrag von Anklage oder Verteidigung.'],
    ['Regelstrafe', 'Üblicher Wert aus dem Katalog. Gerichte dürfen abweichen.'],
    ['Verjährung', 'Zeitpunkt, ab dem eine Tat nicht mehr verfolgt wird.'],
    ['Vorsatz', 'Jemand will die Tat oder nimmt sie bewusst in Kauf.']
  ]
};
