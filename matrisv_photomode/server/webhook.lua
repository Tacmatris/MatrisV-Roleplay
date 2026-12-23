--[[ Discord-Webhooks. Diese Datei bleibt auf dem Server und wird nicht an Spieler ausgeliefert.

     Discord: Kanal bearbeiten > Integrationen > Webhooks > Neuer Webhook > URL kopieren.

     Am einfachsten in der Serverkonsole, das übersteht auch ein Update dieses Ordners:
         photowebhook gallery "https://discord.com/api/webhooks/..."

     Oder die URL unten zwischen die Anführungszeichen setzen, `restart matrisv_photomode`
     eingeben und mit `photowebhook` testen. Ein Eintrag hier hat Vorrang.

     Wer die URL kennt, kann in den Kanal schreiben: Datei nicht öffentlich hochladen. ]]

Webhooks = {
    gallery = '',   -- hier landen die Fotos
    audit   = '',   -- optional: Team-Log mit Spieler, Kennung und Position
}
