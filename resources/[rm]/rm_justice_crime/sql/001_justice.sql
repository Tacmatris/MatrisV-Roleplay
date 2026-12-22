-- rm_justice_crime :: Verfahren, Kautionen, Gnadengesuche, Ueberfall-Sperren

CREATE TABLE IF NOT EXISTS rm_court_cases (
    id                BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    court             VARCHAR(32)  NOT NULL,
    defendant_cid     VARCHAR(64)  NOT NULL,
    defendant_name    VARCHAR(64)  NOT NULL DEFAULT '',
    defendant_license VARCHAR(96)  NOT NULL DEFAULT '',
    prosecutor_cid    VARCHAR(64)  NOT NULL,
    prosecutor_name   VARCHAR(64)  NOT NULL DEFAULT '',
    defender_cid      VARCHAR(64)  NOT NULL DEFAULT '',
    defender_name     VARCHAR(64)  NOT NULL DEFAULT '',
    judge_cid         VARCHAR(64)  NOT NULL DEFAULT '',
    judge_name        VARCHAR(64)  NOT NULL DEFAULT '',
    charges           VARCHAR(512) NOT NULL,
    summary           VARCHAR(500) NOT NULL DEFAULT '',
    status            ENUM('filed','scheduled','closed','dismissed') NOT NULL DEFAULT 'filed',
    hearing_at        INT UNSIGNED NOT NULL DEFAULT 0,
    verdict           TEXT NULL,
    fine_total        INT UNSIGNED NOT NULL DEFAULT 0,
    jail_total        SMALLINT UNSIGNED NOT NULL DEFAULT 0,
    absentia          TINYINT(1)   NOT NULL DEFAULT 0,
    bail_amount       INT UNSIGNED NOT NULL DEFAULT 0,
    bail_status       ENUM('none','set','held','returned','forfeited') NOT NULL DEFAULT 'none',
    bail_payer_cid    VARCHAR(64)  NOT NULL DEFAULT '',
    created_at        INT UNSIGNED NOT NULL,
    closed_at         INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (id),
    KEY idx_court_def (defendant_cid, status),
    KEY idx_court_status (status, hearing_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_court_pardons (
    id                BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    cid               VARCHAR(64)  NOT NULL,
    name              VARCHAR(64)  NOT NULL DEFAULT '',
    case_id           BIGINT UNSIGNED NOT NULL DEFAULT 0,
    reason            VARCHAR(300) NOT NULL DEFAULT '',
    status            ENUM('requested','granted','denied') NOT NULL DEFAULT 'requested',
    decided_by        VARCHAR(64)  NOT NULL DEFAULT '',
    created_at        INT UNSIGNED NOT NULL,
    decided_at        INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (id),
    KEY idx_pardon (status, cid)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Sperren je Ueberfallziel (Laden/Bank) und Tagesbeute
CREATE TABLE IF NOT EXISTS rm_crime_targets (
    id                VARCHAR(48)  NOT NULL,
    last_at           INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_crime_robberies (
    id                BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    kind              ENUM('store','bank') NOT NULL,
    target            VARCHAR(48)  NOT NULL,
    cid               VARCHAR(64)  NOT NULL,
    job               VARCHAR(64)  NOT NULL DEFAULT '',
    payout            INT UNSIGNED NOT NULL DEFAULT 0,
    status            VARCHAR(16)  NOT NULL DEFAULT 'started',
    created_at        INT UNSIGNED NOT NULL,
    PRIMARY KEY (id),
    KEY idx_crime_rob (kind, created_at),
    KEY idx_crime_rob_cid (cid, created_at),
    KEY idx_crime_rob_job (job, created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
