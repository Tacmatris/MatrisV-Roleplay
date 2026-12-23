-- Alle Tabellen werden beim Start automatisch angelegt, ein Import ist nicht nötig.
-- Die Tabelle faction_vault_points NICHT von Hand anlegen: Fehlt sie, übernimmt das
-- Script beim ersten Start die Punkte aus der config.lua.

CREATE TABLE IF NOT EXISTS faction_vault (
    faction VARCHAR(50) PRIMARY KEY,
    amount BIGINT NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS global_vault (
    id INT PRIMARY KEY,
    amount BIGINT NOT NULL DEFAULT 0
);
