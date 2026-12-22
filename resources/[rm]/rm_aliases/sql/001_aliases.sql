-- rm_aliases :: Rufzeichen, Ruchlosigkeit, Kopfgeld-Treuhand

CREATE TABLE IF NOT EXISTS rm_aliases (
    cid            VARCHAR(64)  NOT NULL,
    alias          VARCHAR(48)  NOT NULL,
    alias_key      VARCHAR(48)  NOT NULL,
    notoriety      INT UNSIGNED NOT NULL DEFAULT 0,
    regions        VARCHAR(512) NOT NULL DEFAULT '{}',
    revealed       TINYINT(1)   NOT NULL DEFAULT 0,
    revealed_by    VARCHAR(64)  NOT NULL DEFAULT '',
    revealed_how   VARCHAR(24)  NOT NULL DEFAULT '',
    last_region    VARCHAR(32)  NOT NULL DEFAULT '',
    last_seen_at   INT UNSIGNED NOT NULL DEFAULT 0,
    last_crime_at  INT UNSIGNED NOT NULL DEFAULT 0,
    last_decay_at  INT UNSIGNED NOT NULL DEFAULT 0,
    protect_until  INT UNSIGNED NOT NULL DEFAULT 0,
    changed_at     INT UNSIGNED NOT NULL DEFAULT 0,
    created_at     TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (cid),
    UNIQUE KEY uq_alias_key (alias_key),
    KEY idx_alias_noto (notoriety)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Kopfgeld-Treuhand je Rufzeichen (aus der Staatskasse)
CREATE TABLE IF NOT EXISTS rm_alias_bounties (
    cid            VARCHAR(64)  NOT NULL,
    escrow         INT UNSIGNED NOT NULL DEFAULT 0,
    paid_total     BIGINT UNSIGNED NOT NULL DEFAULT 0,
    updated_at     TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (cid)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Taten (maskiert = auf das Rufzeichen, sonst auf die Person)
CREATE TABLE IF NOT EXISTS rm_alias_events (
    id             BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    cid            VARCHAR(64)  NOT NULL,
    alias          VARCHAR(48)  NOT NULL DEFAULT '',
    kind           VARCHAR(24)  NOT NULL,
    points         SMALLINT UNSIGNED NOT NULL,
    region         VARCHAR(32)  NOT NULL DEFAULT '',
    masked         TINYINT(1)   NOT NULL DEFAULT 0,
    source         VARCHAR(48)  NOT NULL DEFAULT '',
    created_at     TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_alias_ev (cid, created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Ausgezahlte Kopfgelder
CREATE TABLE IF NOT EXISTS rm_alias_claims (
    id             BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    cid            VARCHAR(64)  NOT NULL,
    alias          VARCHAR(48)  NOT NULL DEFAULT '',
    hunter_cid     VARCHAR(64)  NOT NULL,
    hunter_name    VARCHAR(64)  NOT NULL DEFAULT '',
    amount         INT UNSIGNED NOT NULL,
    station        VARCHAR(32)  NOT NULL DEFAULT '',
    created_at     TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_alias_claims (cid)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
