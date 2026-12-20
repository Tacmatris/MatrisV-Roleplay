-- rm_law :: 001_law.sql
-- Personen-Index (Name zum Zeitpunkt des letzten Logins; frameworkunabhaengig)
CREATE TABLE IF NOT EXISTS rm_law_people (
    cid         VARCHAR(64)  NOT NULL,
    name        VARCHAR(64)  NOT NULL,
    last_seen   TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (cid),
    KEY idx_law_people_name (name)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Personenakte: jede Amtshandlung
CREATE TABLE IF NOT EXISTS rm_law_records (
    id            BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    cid           VARCHAR(64)  NOT NULL,
    kind          VARCHAR(24)  NOT NULL,
    summary       VARCHAR(255) NOT NULL DEFAULT '',
    data          LONGTEXT     NULL,
    officer_cid   VARCHAR(64)  NOT NULL DEFAULT '',
    officer_name  VARCHAR(64)  NOT NULL DEFAULT '',
    job           VARCHAR(64)  NOT NULL DEFAULT '',
    created_at    TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_law_records_cid (cid, created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_law_fines (
    id            BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    cid           VARCHAR(64)  NOT NULL,
    name          VARCHAR(64)  NOT NULL DEFAULT '',
    amount        INT UNSIGNED NOT NULL,
    reason        VARCHAR(255) NOT NULL DEFAULT '',
    city          VARCHAR(32)  NOT NULL DEFAULT 'state',
    job           VARCHAR(64)  NOT NULL DEFAULT '',
    officer_cid   VARCHAR(64)  NOT NULL DEFAULT '',
    officer_name  VARCHAR(64)  NOT NULL DEFAULT '',
    status        ENUM('open','paid','cancelled','overdue') NOT NULL DEFAULT 'open',
    due_at        INT UNSIGNED NOT NULL,
    paid_at       INT UNSIGNED NOT NULL DEFAULT 0,
    created_at    TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_law_fines_cid (cid, status),
    KEY idx_law_fines_due (status, due_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_law_wanted (
    id            BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    cid           VARCHAR(64)  NOT NULL,
    name          VARCHAR(64)  NOT NULL DEFAULT '',
    reason        VARCHAR(255) NOT NULL DEFAULT '',
    level         TINYINT UNSIGNED NOT NULL DEFAULT 1,
    status        ENUM('active','cleared') NOT NULL DEFAULT 'active',
    job           VARCHAR(64)  NOT NULL DEFAULT '',
    created_by    VARCHAR(64)  NOT NULL DEFAULT '',
    cleared_by    VARCHAR(64)  NOT NULL DEFAULT '',
    created_at    TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    cleared_at    INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (id),
    KEY idx_law_wanted (status, cid)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_law_warrants (
    id            BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    cid           VARCHAR(64)  NOT NULL,
    name          VARCHAR(64)  NOT NULL DEFAULT '',
    wtype         ENUM('arrest','search') NOT NULL,
    reason        VARCHAR(255) NOT NULL DEFAULT '',
    job           VARCHAR(64)  NOT NULL DEFAULT '',
    issued_by     VARCHAR(64)  NOT NULL DEFAULT '',
    serial        VARCHAR(24)  NOT NULL DEFAULT '',
    status        ENUM('active','executed','revoked','expired') NOT NULL DEFAULT 'active',
    expires_at    INT UNSIGNED NOT NULL,
    created_at    TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_law_warrants (status, cid)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Kopfgelder: Betrag liegt treuhaenderisch ausserhalb der Job-Kasse (Escrow)
CREATE TABLE IF NOT EXISTS rm_law_bounties (
    id            BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    cid           VARCHAR(64)  NOT NULL,
    name          VARCHAR(64)  NOT NULL DEFAULT '',
    amount        INT UNSIGNED NOT NULL,
    reason        VARCHAR(255) NOT NULL DEFAULT '',
    job           VARCHAR(64)  NOT NULL,
    posted_by     VARCHAR(64)  NOT NULL DEFAULT '',
    status        ENUM('open','claimed','cancelled') NOT NULL DEFAULT 'open',
    claimed_by    VARCHAR(64)  NOT NULL DEFAULT '',
    created_at    TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    closed_at     INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (id),
    KEY idx_law_bounties (status, cid)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Haft: Restzeit zaehlt nur online (bleibt ueber Reconnect/Neustart erhalten)
CREATE TABLE IF NOT EXISTS rm_law_jail (
    cid           VARCHAR(64)  NOT NULL,
    name          VARCHAR(64)  NOT NULL DEFAULT '',
    station       VARCHAR(32)  NOT NULL,
    cell          TINYINT UNSIGNED NOT NULL DEFAULT 1,
    remaining_sec INT UNSIGNED NOT NULL,
    reason        VARCHAR(255) NOT NULL DEFAULT '',
    officer_cid   VARCHAR(64)  NOT NULL DEFAULT '',
    confiscated   TINYINT(1)   NOT NULL DEFAULT 0,
    jailed_at     TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (cid)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Dienst-Ausruestung: je Charakter und Gegenstand hoechstens eine ausgegebene Einheit
CREATE TABLE IF NOT EXISTS rm_law_equipment (
    id            BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    cid           VARCHAR(64)  NOT NULL,
    job           VARCHAR(64)  NOT NULL,
    item          VARCHAR(64)  NOT NULL,
    serial        VARCHAR(32)  NOT NULL,
    status        ENUM('issued','returned','lost') NOT NULL DEFAULT 'issued',
    issued_at     TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    closed_at     INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (id),
    UNIQUE KEY uq_law_equipment_serial (serial),
    KEY idx_law_equipment (cid, status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
