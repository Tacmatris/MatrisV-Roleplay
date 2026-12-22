-- rm_seasons :: Ereignisse, Stadtbedarf, Tagesdeckel (Kalenderzustand liegt in rm_kv, Namensraum 'seasons')

CREATE TABLE IF NOT EXISTS rm_season_events (
    id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    ev_key      VARCHAR(32)  NOT NULL,
    region      VARCHAR(32)  NOT NULL DEFAULT '',
    status      ENUM('active','ended') NOT NULL DEFAULT 'active',
    started_by  VARCHAR(64)  NOT NULL DEFAULT '',
    started_at  INT UNSIGNED NOT NULL,
    ends_at     INT UNSIGNED NOT NULL,
    PRIMARY KEY (id),
    KEY idx_status (status, ends_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_season_demand (
    id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    year        SMALLINT UNSIGNED NOT NULL,
    season      VARCHAR(16)  NOT NULL,
    city        VARCHAR(32)  NOT NULL,
    item        VARCHAR(64)  NOT NULL,
    qty         INT UNSIGNED NOT NULL,
    delivered   INT UNSIGNED NOT NULL DEFAULT 0,
    unit_price  INT UNSIGNED NOT NULL,
    created_at  INT UNSIGNED NOT NULL,
    PRIMARY KEY (id),
    UNIQUE KEY uq_slot (year, season, city, item),
    KEY idx_period (year, season)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_season_daily (
    cid         VARCHAR(64)  NOT NULL,
    day         INT UNSIGNED NOT NULL,
    paid        BIGINT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (cid, day)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_season_deliveries (
    id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    demand_id   BIGINT UNSIGNED NOT NULL,
    cid         VARCHAR(64)  NOT NULL,
    qty         INT UNSIGNED NOT NULL,
    amount      INT UNSIGNED NOT NULL,
    created_at  INT UNSIGNED NOT NULL,
    PRIMARY KEY (id),
    KEY idx_cid (cid, created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
