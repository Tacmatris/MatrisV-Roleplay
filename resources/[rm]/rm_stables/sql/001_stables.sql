-- rm_stables :: 001_stables.sql
-- Pferde, Wagen, Handelsprotokoll, Ankaufs-Kappen. Geld in Cent, Zeiten als Unix-Sekunden.

CREATE TABLE IF NOT EXISTS rm_horses (
    id              INT UNSIGNED     NOT NULL AUTO_INCREMENT,
    owner_cid       VARCHAR(64)      NOT NULL,
    name            VARCHAR(32)      NOT NULL,
    breed           VARCHAR(32)      NOT NULL,
    model           VARCHAR(64)      NOT NULL,
    gender          VARCHAR(10)      NOT NULL DEFAULT 'mare',
    birth_at        INT UNSIGNED     NOT NULL,
    stable          VARCHAR(32)      NOT NULL,
    status          VARCHAR(16)      NOT NULL DEFAULT 'stabled',
    stats           VARCHAR(255)     NOT NULL DEFAULT '{}',
    bond            TINYINT UNSIGNED NOT NULL DEFAULT 0,
    hunger          TINYINT UNSIGNED NOT NULL DEFAULT 100,
    clean           TINYINT UNSIGNED NOT NULL DEFAULT 100,
    care_at         INT UNSIGNED     NOT NULL DEFAULT 0,
    ailments        VARCHAR(255)     NOT NULL DEFAULT '[]',
    sale_price      INT UNSIGNED     NOT NULL DEFAULT 0,
    sire_id         INT UNSIGNED     NULL,
    dam_id          INT UNSIGNED     NULL,
    generation      TINYINT UNSIGNED NOT NULL DEFAULT 0,
    papers_serial   VARCHAR(24)      NOT NULL DEFAULT '',
    origin          VARCHAR(16)      NOT NULL DEFAULT 'catalog',
    stolen          TINYINT(1)       NOT NULL DEFAULT 0,
    transfer_at     INT UNSIGNED     NOT NULL DEFAULT 0,
    recover_at      INT UNSIGNED     NOT NULL DEFAULT 0,
    renamed_at      INT UNSIGNED     NOT NULL DEFAULT 0,
    acquired_at     INT UNSIGNED     NOT NULL,
    created_at      INT UNSIGNED     NOT NULL,
    PRIMARY KEY (id),
    KEY idx_owner (owner_cid, status),
    KEY idx_stable (stable, status),
    KEY idx_papers (papers_serial)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_wagons (
    id              INT UNSIGNED     NOT NULL AUTO_INCREMENT,
    owner_cid       VARCHAR(64)      NOT NULL,
    model           VARCHAR(48)      NOT NULL,
    name            VARCHAR(32)      NOT NULL,
    stable          VARCHAR(32)      NOT NULL,
    status          VARCHAR(16)      NOT NULL DEFAULT 'stabled',
    papers_serial   VARCHAR(24)      NOT NULL DEFAULT '',
    transfer_at     INT UNSIGNED     NOT NULL DEFAULT 0,
    acquired_at     INT UNSIGNED     NOT NULL,
    created_at      INT UNSIGNED     NOT NULL,
    PRIMARY KEY (id),
    KEY idx_owner (owner_cid, status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_stable_trades (
    id              INT UNSIGNED     NOT NULL AUTO_INCREMENT,
    kind            VARCHAR(16)      NOT NULL,
    horse_id        INT UNSIGNED     NULL,
    wagon_id        INT UNSIGNED     NULL,
    from_cid        VARCHAR(64)      NOT NULL DEFAULT '',
    to_cid          VARCHAR(64)      NOT NULL DEFAULT '',
    price           INT UNSIGNED     NOT NULL DEFAULT 0,
    tax             INT UNSIGNED     NOT NULL DEFAULT 0,
    stable          VARCHAR(32)      NOT NULL DEFAULT '',
    created_at      INT UNSIGNED     NOT NULL,
    PRIMARY KEY (id),
    KEY idx_horse (horse_id),
    KEY idx_from (from_cid, created_at),
    KEY idx_to (to_cid, created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_stable_caps (
    cid             VARCHAR(64)      NOT NULL,
    bucket          VARCHAR(32)      NOT NULL,
    window_start    INT UNSIGNED     NOT NULL,
    amount          INT UNSIGNED     NOT NULL DEFAULT 0,
    PRIMARY KEY (cid, bucket)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
