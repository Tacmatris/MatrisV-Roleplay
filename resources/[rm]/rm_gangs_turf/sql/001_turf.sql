-- rm_gangs_turf :: Reviere, Kriege, Schutzgeld

CREATE TABLE IF NOT EXISTS rm_turf_zones (
    id             VARCHAR(48)  NOT NULL,
    owner_job      VARCHAR(64)  NOT NULL DEFAULT '',
    influence      TEXT         NULL,
    claimed_at     INT UNSIGNED NOT NULL DEFAULT 0,
    last_war_at    INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_turf_wars (
    id             BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    zone           VARCHAR(48)  NOT NULL,
    attacker       VARCHAR(64)  NOT NULL,
    defender       VARCHAR(64)  NOT NULL,
    declared_by    VARCHAR(64)  NOT NULL DEFAULT '',
    status         ENUM('prep','active','done','cancelled') NOT NULL DEFAULT 'prep',
    starts_at      INT UNSIGNED NOT NULL,
    ends_at        INT UNSIGNED NOT NULL,
    score          VARCHAR(255) NOT NULL DEFAULT '{}',
    winner         VARCHAR(64)  NOT NULL DEFAULT '',
    created_at     INT UNSIGNED NOT NULL,
    PRIMARY KEY (id),
    KEY idx_turf_war (status, zone)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_turf_protection (
    id             BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    zone           VARCHAR(48)  NOT NULL,
    business_job   VARCHAR(64)  NOT NULL,
    gang_job       VARCHAR(64)  NOT NULL,
    amount         INT UNSIGNED NOT NULL,
    period_start   INT UNSIGNED NOT NULL,
    status         ENUM('active','cancelled','ended') NOT NULL DEFAULT 'active',
    paid_total     BIGINT UNSIGNED NOT NULL DEFAULT 0,
    missed         SMALLINT UNSIGNED NOT NULL DEFAULT 0,
    agreed_by      VARCHAR(64)  NOT NULL DEFAULT '',
    offered_by     VARCHAR(64)  NOT NULL DEFAULT '',
    created_at     INT UNSIGNED NOT NULL,
    PRIMARY KEY (id),
    KEY idx_turf_prot (status, gang_job),
    KEY idx_turf_prot_biz (business_job, status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_turf_extortions (
    store          VARCHAR(64)  NOT NULL,
    last_at        INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (store)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_turf_log (
    id             BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    zone           VARCHAR(48)  NOT NULL,
    kind           VARCHAR(24)  NOT NULL,
    job            VARCHAR(64)  NOT NULL DEFAULT '',
    detail         VARCHAR(255) NOT NULL DEFAULT '',
    created_at     INT UNSIGNED NOT NULL,
    PRIMARY KEY (id),
    KEY idx_turf_log (zone, created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
