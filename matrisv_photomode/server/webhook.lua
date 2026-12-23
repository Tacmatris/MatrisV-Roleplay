--[[ Discord-Webhooks. Diese Datei bleibt auf dem Server und wird nicht an Spieler ausgeliefert.

     Discord: Kanal bearbeiten > Integrationen > Webhooks > Neuer Webhook > URL kopieren.
     Die URL zwischen die Anführungszeichen setzen, danach `restart matrisv_photomode`
     und in der Serverkonsole mit `photowebhook` testen.

     Wer die URL kennt, kann in den Kanal schreiben: Datei nicht öffentlich hochladen. ]]

Webhooks = {
    gallery = '',   -- hier landen die Fotos
    audit   = '',   -- optional: Team-Log mit Spieler, Kennung und Position
}
