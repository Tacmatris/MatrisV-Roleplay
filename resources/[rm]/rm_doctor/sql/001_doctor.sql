-- rm_doctor :: 001_doctor.sql
-- Verletzungen (bleiben ueber Reconnect erhalten -> kein "Ausloggen statt Arzt")
CREATE TABLE IF NOT EXISTS rm_doctor_injuries (
    id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    cid         VARCHAR(64)  NOT NULL,
    kind        VARCHAR(24)  NOT NULL,
    severity    TINYINT UNSIGNED NOT NULL DEFAULT 1,
    bone        VARCHAR(16)  NOT NULL DEFAULT 'body',
    source      VARCHAR(32)  NOT NULL DEFAULT 'client',
    status      ENUM('active','healed') NOT NULL DEFAULT 'active',
    healed_by   VARCHAR(64)  NOT NULL DEFAULT '',
    created_at  TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    healed_at   INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (id),
    KEY idx_doctor_injuries (cid, status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Patientenakte
CREATE TABLE IF NOT EXISTS rm_doctor_records (
    id           BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    cid          VARCHAR(64)  NOT NULL,
    kind         VARCHAR(24)  NOT NULL,
    summary      VARCHAR(255) NOT NULL DEFAULT '',
    data         LONGTEXT     NULL,
    doctor_cid   VARCHAR(64)  NOT NULL DEFAULT '',
    doctor_name  VARCHAR(64)  NOT NULL DEFAULT '',
    job          VARCHAR(64)  NOT NULL DEFAULT '',
    created_at   TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_doctor_records (cid, created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_doctor_bills (
    id           BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    cid          VARCHAR(64)  NOT NULL,
    name         VARCHAR(64)  NOT NULL DEFAULT '',
    amount       INT UNSIGNED NOT NULL,
    reason       VARCHAR(255) NOT NULL DEFAULT '',
    job          VARCHAR(64)  NOT NULL,
    doctor_cid   VARCHAR(64)  NOT NULL DEFAULT '',
    doctor_name  VARCHAR(64)  NOT NULL DEFAULT '',
    status       ENUM('open','paid','cancelled') NOT NULL DEFAULT 'open',
    paid_at      INT UNSIGNED NOT NULL DEFAULT 0,
    created_at   TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_doctor_bills (cid, status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Sterbe-Register (Todesursache serverseitig ermittelt, Grundlage fuer Totenschein + Obduktion)
CREATE TABLE IF NOT EXISTS rm_doctor_deaths (
    id            BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    cid           VARCHAR(64)  NOT NULL,
    name          VARCHAR(64)  NOT NULL DEFAULT '',
    cause         VARCHAR(24)  NOT NULL DEFAULT 'unknown',
    weapon        VARCHAR(64)  NOT NULL DEFAULT '',
    killer_kind   VARCHAR(16)  NOT NULL DEFAULT 'unknown',
    killer_cid    VARCHAR(64)  NOT NULL DEFAULT '',
    x             FLOAT        NOT NULL DEFAULT 0,
    y             FLOAT        NOT NULL DEFAULT 0,
    z             FLOAT        NOT NULL DEFAULT 0,
    resolved      TINYINT(1)   NOT NULL DEFAULT 0,
    autopsy_by    VARCHAR(64)  NOT NULL DEFAULT '',
    certificate   VARCHAR(24)  NOT NULL DEFAULT '',
    created_at    TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_doctor_deaths (cid, created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Quarantaene: Restzeit nur online
CREATE TABLE IF NOT EXISTS rm_doctor_quarantine (
    cid           VARCHAR(64)  NOT NULL,
    name          VARCHAR(64)  NOT NULL DEFAULT '',
    clinic        VARCHAR(32)  NOT NULL,
    remaining_sec INT UNSIGNED NOT NULL,
    reason        VARCHAR(255) NOT NULL DEFAULT '',
    by_cid        VARCHAR(64)  NOT NULL DEFAULT '',
    created_at    TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (cid)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
