-- Discord-Webhooks fuer die Bodycam-Aufnahmen, einer pro Job.
--
-- Webhook erstellen: Discord-Kanal bearbeiten > Integrationen > Webhooks > Neuer Webhook > URL kopieren
-- und unten zwischen die Anfuehrungszeichen einfuegen.
--
-- Diese Datei liest nur der Server, Spieler bekommen sie nicht.
-- Die Webhooks deshalb NICHT in die config.lua schreiben und diese Datei nicht weitergeben.

Config.Webhooks = {
    police = '',
    lssd   = '',
    usms   = '',
    bp     = '',
    doj    = '',
    hls    = '',
}

-- Fuer alle Jobs, die oben leer sind. Leer lassen, wenn jeder Job einen eigenen hat.
Config.DefaultWebhook = ''
