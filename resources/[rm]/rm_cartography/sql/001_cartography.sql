-- rm_cartography :: Entdeckungen, Landmarken, Meilensteine

CREATE TABLE IF NOT EXISTS rm_carto_profiles (
    cid             VARCHAR(64)      NOT NULL,
    cells           TEXT             NOT NULL,
    cell_count      INT UNSIGNED     NOT NULL DEFAULT 0,
    updated_at      INT UNSIGNED     NOT NULL,
    PRIMARY KEY (cid)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_carto_discoveries (
    cid             VARCHAR(64)      NOT NULL,
    landmark        VARCHAR(32)      NOT NULL,
    source          VARCHAR(8)       NOT NULL,
    rewarded        INT UNSIGNED     NOT NULL DEFAULT 0,
    created_at      INT UNSIGNED     NOT NULL,
    PRIMARY KEY (cid, landmark)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_carto_first (
    landmark        VARCHAR(32)      NOT NULL,
    cid             VARCHAR(64)      NOT NULL,
    name            VARCHAR(64)      NOT NULL DEFAULT '',
    created_at      INT UNSIGNED     NOT NULL,
    PRIMARY KEY (landmark)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_carto_milestones (
    cid             VARCHAR(64)      NOT NULL,
    region          VARCHAR(32)      NOT NULL,
    pct             TINYINT UNSIGNED NOT NULL,
    rewarded        INT UNSIGNED     NOT NULL DEFAULT 0,
    created_at      INT UNSIGNED     NOT NULL,
    PRIMARY KEY (cid, region, pct)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
