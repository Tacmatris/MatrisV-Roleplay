-- rm_ballistics :: Waffenregister, Beweise, Analysen

-- Geheimnis fuer das Riefenbild (nur falls kein Convar gesetzt ist)
CREATE TABLE IF NOT EXISTS rm_ballistics_kv (
    k             VARCHAR(32)  NOT NULL,
    v             VARCHAR(255) NOT NULL,
    PRIMARY KEY (k)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Registrierte Waffen (Seriennummer aus ox_inventory-Metadaten)
CREATE TABLE IF NOT EXISTS rm_ballistics_weapons (
    serial        VARCHAR(32)  NOT NULL,
    fp            VARCHAR(16)  NOT NULL,
    weapon        VARCHAR(64)  NOT NULL,
    label         VARCHAR(64)  NOT NULL DEFAULT '',
    owner_cid     VARCHAR(64)  NOT NULL,
    owner_name    VARCHAR(64)  NOT NULL DEFAULT '',
    status        ENUM('registered','stolen','seized','destroyed') NOT NULL DEFAULT 'registered',
    city          VARCHAR(32)  NOT NULL DEFAULT 'state',
    registered_by VARCHAR(64)  NOT NULL DEFAULT '',
    doc_serial    VARCHAR(64)  NOT NULL DEFAULT '',
    created_at    TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at    TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (serial),
    KEY idx_bal_fp (fp),
    KEY idx_bal_owner (owner_cid)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Halterwechsel und Statusaenderungen
CREATE TABLE IF NOT EXISTS rm_ballistics_history (
    id            BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    serial        VARCHAR(32)  NOT NULL,
    action        VARCHAR(24)  NOT NULL,
    owner_cid     VARCHAR(64)  NOT NULL DEFAULT '',
    by_cid        VARCHAR(64)  NOT NULL DEFAULT '',
    note          VARCHAR(160) NOT NULL DEFAULT '',
    created_at    TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_bal_hist (serial)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Beweise: Huelsen am Tatort (scene) und Projektile im Koerper (body); gesichert (collected), verwischt (wiped), verfallen (expired)
CREATE TABLE IF NOT EXISTS rm_ballistics_evidence (
    id            BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    kind          ENUM('casing','bullet') NOT NULL,
    fp            VARCHAR(16)  NOT NULL,
    weapon        VARCHAR(64)  NOT NULL,
    shooter_cid   VARCHAR(64)  NOT NULL DEFAULT '',
    victim_cid    VARCHAR(64)  NOT NULL DEFAULT '',
    city          VARCHAR(32)  NOT NULL DEFAULT 'state',
    x             FLOAT        NOT NULL DEFAULT 0,
    y             FLOAT        NOT NULL DEFAULT 0,
    z             FLOAT        NOT NULL DEFAULT 0,
    shots         SMALLINT UNSIGNED NOT NULL DEFAULT 1,
    status        ENUM('scene','body','collected','wiped','expired') NOT NULL,
    collected_by  VARCHAR(64)  NOT NULL DEFAULT '',
    created_at    INT UNSIGNED NOT NULL,
    last_at       INT UNSIGNED NOT NULL,
    PRIMARY KEY (id),
    KEY idx_bal_ev_status (status, created_at),
    KEY idx_bal_ev_fp (fp)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Laboranalysen (Protokoll)
CREATE TABLE IF NOT EXISTS rm_ballistics_analyses (
    id            BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    kind          VARCHAR(16)  NOT NULL,
    evidence_id   BIGINT UNSIGNED NOT NULL DEFAULT 0,
    fp            VARCHAR(16)  NOT NULL DEFAULT '',
    result        VARCHAR(255) NOT NULL DEFAULT '',
    analyst_cid   VARCHAR(64)  NOT NULL,
    analyst_name  VARCHAR(64)  NOT NULL DEFAULT '',
    office        VARCHAR(32)  NOT NULL DEFAULT '',
    created_at    TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_bal_an_fp (fp)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
