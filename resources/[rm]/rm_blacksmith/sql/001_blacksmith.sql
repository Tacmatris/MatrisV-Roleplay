-- rm_blacksmith :: Erfahrung, Hufbeschlag, Bestellungen (Treuhand), Preisliste, Tagesdeckel Ankauf

CREATE TABLE IF NOT EXISTS rm_smith_xp (
    cid         VARCHAR(64)  NOT NULL,
    xp          INT UNSIGNED NOT NULL DEFAULT 0,
    crafted     INT UNSIGNED NOT NULL DEFAULT 0,
    updated_at  INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (cid)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_smith_shoes (
    horse_id    BIGINT UNSIGNED NOT NULL,
    quality     VARCHAR(16)  NOT NULL DEFAULT 'good',
    days        SMALLINT UNSIGNED NOT NULL DEFAULT 14,
    shod_at     INT UNSIGNED NOT NULL,
    smith_cid   VARCHAR(64)  NOT NULL DEFAULT '',
    lame_sent   TINYINT(1)   NOT NULL DEFAULT 0,
    PRIMARY KEY (horse_id),
    KEY idx_lame (lame_sent, shod_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_smith_orders (
    id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    station     VARCHAR(32)  NOT NULL,
    recipe      VARCHAR(32)  NOT NULL,
    qty         SMALLINT UNSIGNED NOT NULL,
    price       INT UNSIGNED NOT NULL,
    buyer_cid   VARCHAR(64)  NOT NULL,
    buyer_name  VARCHAR(64)  NOT NULL DEFAULT '',
    note        VARCHAR(120) NOT NULL DEFAULT '',
    status      ENUM('open','ready','collected','refunded') NOT NULL DEFAULT 'open',
    items       TEXT         NULL,                 -- ausgelieferte Gegenstaende (Name, Anzahl, Metadaten)
    smith_cid   VARCHAR(64)  NOT NULL DEFAULT '',
    created_at  INT UNSIGNED NOT NULL,
    deadline    INT UNSIGNED NOT NULL,
    ready_at    INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (id),
    KEY idx_station (station, status),
    KEY idx_buyer (buyer_cid, status),
    KEY idx_deadline (status, deadline)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_smith_prices (
    recipe      VARCHAR(32)  NOT NULL,
    price       INT UNSIGNED NOT NULL,
    updated_by  VARCHAR(64)  NOT NULL DEFAULT '',
    updated_at  INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (recipe)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_smith_daily (
    cid         VARCHAR(64)  NOT NULL,
    day         CHAR(8)      NOT NULL,
    sold        INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (cid, day)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
