-- rm_steamboats :: Hafenhandel (Besuche, Handel, Zollsaetze)

CREATE TABLE IF NOT EXISTS rm_harbor_ports (
    port            VARCHAR(32)      NOT NULL,
    duty_pct        TINYINT UNSIGNED NOT NULL DEFAULT 8,
    updated_by      VARCHAR(64)      NOT NULL DEFAULT '',
    updated_at      INT UNSIGNED     NOT NULL DEFAULT 0,
    ship_index      INT UNSIGNED     NOT NULL DEFAULT 0,
    PRIMARY KEY (port)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_harbor_visits (
    id              INT UNSIGNED     NOT NULL AUTO_INCREMENT,
    port            VARCHAR(32)      NOT NULL,
    ship            VARCHAR(32)      NOT NULL,
    arrives_at      INT UNSIGNED     NOT NULL,
    departs_at      INT UNSIGNED     NOT NULL,
    goods           LONGTEXT         NOT NULL,
    PRIMARY KEY (id),
    KEY idx_port (port, departs_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_harbor_trades (
    id              INT UNSIGNED     NOT NULL AUTO_INCREMENT,
    visit_id        INT UNSIGNED     NOT NULL,
    port            VARCHAR(32)      NOT NULL,
    cid             VARCHAR(64)      NOT NULL,
    name            VARCHAR(64)      NOT NULL DEFAULT '',
    direction       VARCHAR(8)       NOT NULL,
    item            VARCHAR(64)      NOT NULL,
    qty             INT UNSIGNED     NOT NULL,
    amount          INT UNSIGNED     NOT NULL,
    duty            INT UNSIGNED     NOT NULL DEFAULT 0,
    created_at      INT UNSIGNED     NOT NULL,
    PRIMARY KEY (id),
    KEY idx_visit (visit_id, cid, item, direction),
    KEY idx_port (port, created_at),
    KEY idx_cid_day (cid, direction, created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
