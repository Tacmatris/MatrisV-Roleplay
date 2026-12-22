-- rm_saloon :: 001_saloon.sql
-- Bar-Bestand, Einstellungen (Preise, Tische), Kassenbuch, Blackjack-Runden (Treuhand) und Poker-Plaetze (Treuhand).

CREATE TABLE IF NOT EXISTS rm_saloon_stock (
    saloon      VARCHAR(32) NOT NULL,
    item        VARCHAR(64) NOT NULL,
    qty         INT UNSIGNED NOT NULL DEFAULT 0,
    updated_at  INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (saloon, item)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_saloon_settings (
    saloon      VARCHAR(32) NOT NULL,
    data        LONGTEXT    NOT NULL,
    changed_by  VARCHAR(64) NOT NULL DEFAULT '',
    changed_at  INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (saloon)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_saloon_ledger (
    id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    saloon      VARCHAR(32) NOT NULL,
    kind        VARCHAR(24) NOT NULL,
    amount      INT NOT NULL,
    cid         VARCHAR(64) NOT NULL DEFAULT '',
    note        VARCHAR(160) NOT NULL DEFAULT '',
    created_at  INT UNSIGNED NOT NULL,
    PRIMARY KEY (id),
    KEY idx_saloon_ledger (saloon, created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Offene Blackjack-Runde: Einsatz des Spielers und Reserve des Hauses. Nach einem Neustart wird beides erstattet.
CREATE TABLE IF NOT EXISTS rm_saloon_bj_rounds (
    id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    saloon      VARCHAR(32) NOT NULL,
    table_id    VARCHAR(32) NOT NULL,
    cid         VARCHAR(64) NOT NULL,
    stake       INT UNSIGNED NOT NULL,
    reserve     INT UNSIGNED NOT NULL,
    status      ENUM('open','done') NOT NULL DEFAULT 'open',
    result      VARCHAR(16) NOT NULL DEFAULT '',
    payout      INT UNSIGNED NOT NULL DEFAULT 0,
    created_at  INT UNSIGNED NOT NULL,
    PRIMARY KEY (id),
    KEY idx_bj_status (status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Poker-Stacks in Treuhand. Stand vor der laufenden Hand; nach einem Neustart wird er ausgezahlt.
CREATE TABLE IF NOT EXISTS rm_saloon_seats (
    table_id    VARCHAR(32) NOT NULL,
    cid         VARCHAR(64) NOT NULL,
    stack       INT UNSIGNED NOT NULL,
    updated_at  INT UNSIGNED NOT NULL,
    PRIMARY KEY (table_id, cid)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_saloon_hands (
    id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    table_id    VARCHAR(32) NOT NULL,
    pot         INT UNSIGNED NOT NULL,
    rake        INT UNSIGNED NOT NULL DEFAULT 0,
    winners     VARCHAR(255) NOT NULL DEFAULT '',
    detail      LONGTEXT NULL,
    created_at  INT UNSIGNED NOT NULL,
    PRIMARY KEY (id),
    KEY idx_hands_table (table_id, created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
