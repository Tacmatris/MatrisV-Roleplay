-- rm_tournaments :: 001_tournaments.sql
-- Turniere, Anmeldungen (Startgeld-Treuhand), Ranglisten je Disziplin.

CREATE TABLE IF NOT EXISTS rm_tournaments (
    id            INT UNSIGNED NOT NULL AUTO_INCREMENT,
    title         VARCHAR(48)  NOT NULL,
    discipline    ENUM('race','shooting') NOT NULL,
    course        VARCHAR(32)  NOT NULL,
    fee           INT UNSIGNED NOT NULL DEFAULT 0,
    max_entrants  TINYINT UNSIGNED NOT NULL,
    min_entrants  TINYINT UNSIGNED NOT NULL,
    split         VARCHAR(16)  NOT NULL,
    sponsor       INT UNSIGNED NOT NULL DEFAULT 0,
    sponsor_held  TINYINT(1)   NOT NULL DEFAULT 0,
    cut_bp        INT UNSIGNED NOT NULL DEFAULT 0,
    starts_at     INT UNSIGNED NOT NULL,
    status        ENUM('open','running','review','done','cancelled') NOT NULL DEFAULT 'open',
    referee_cid   VARCHAR(64)  NOT NULL DEFAULT '',
    created_by    VARCHAR(64)  NOT NULL DEFAULT '',
    results       LONGTEXT     NULL,
    created_at    INT UNSIGNED NOT NULL,
    finished_at   INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (id),
    KEY idx_tourn_status (status, starts_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_tourn_entries (
    id             INT UNSIGNED NOT NULL AUTO_INCREMENT,
    tournament_id  INT UNSIGNED NOT NULL,
    cid            VARCHAR(64)  NOT NULL,
    name           VARCHAR(96)  NOT NULL DEFAULT '',
    fee            INT UNSIGNED NOT NULL DEFAULT 0,
    status         ENUM('paid','refunded','settled') NOT NULL DEFAULT 'paid',
    rank_no        TINYINT UNSIGNED NOT NULL DEFAULT 0,
    result         INT NULL,
    detail         VARCHAR(255) NOT NULL DEFAULT '',
    payout         INT UNSIGNED NOT NULL DEFAULT 0,
    created_at     INT UNSIGNED NOT NULL,
    PRIMARY KEY (id),
    UNIQUE KEY uq_entry (tournament_id, cid),
    KEY idx_entry_cid (cid)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_tourn_ratings (
    cid         VARCHAR(64)  NOT NULL,
    discipline  ENUM('race','shooting') NOT NULL,
    name        VARCHAR(96)  NOT NULL DEFAULT '',
    rating      INT NOT NULL DEFAULT 1000,
    events      INT UNSIGNED NOT NULL DEFAULT 0,
    wins        INT UNSIGNED NOT NULL DEFAULT 0,
    best        INT NULL,
    updated_at  INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (cid, discipline),
    KEY idx_rating (discipline, rating)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
