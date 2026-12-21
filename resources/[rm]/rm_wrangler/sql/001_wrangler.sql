-- rm_wrangler :: 001_wrangler.sql
-- Gefangene Wildpferde vom Fang bis zum Verkauf. Geld in Cent, Zeiten als Unix-Sekunden.
-- status: leading (am Halfter) -> corral (auf der Koppel) -> broken (zugeritten) -> sold | kept | released; escaped = entlaufen

CREATE TABLE IF NOT EXISTS rm_wrangler_horses (
    id              INT UNSIGNED     NOT NULL AUTO_INCREMENT,
    job             VARCHAR(48)      NOT NULL,
    captor_cid      VARCHAR(64)      NOT NULL,
    captor_name     VARCHAR(64)      NOT NULL DEFAULT '',
    model           VARCHAR(64)      NOT NULL,
    tier            VARCHAR(16)      NOT NULL DEFAULT 'common',
    gender          VARCHAR(12)      NOT NULL,
    stats           VARCHAR(255)     NOT NULL DEFAULT '{}',
    zone            VARCHAR(32)      NOT NULL DEFAULT '',
    corral          VARCHAR(32)      NULL,
    status          VARCHAR(12)      NOT NULL DEFAULT 'leading',
    progress        TINYINT UNSIGNED NOT NULL DEFAULT 0,
    sessions        SMALLINT UNSIGNED NOT NULL DEFAULT 0,
    last_session    INT UNSIGNED     NOT NULL DEFAULT 0,
    seller_cid      VARCHAR(64)      NULL,
    sold_to         VARCHAR(64)      NULL,
    price           INT UNSIGNED     NOT NULL DEFAULT 0,
    tax             INT UNSIGNED     NOT NULL DEFAULT 0,
    horse_id        INT UNSIGNED     NULL,
    captured_at     INT UNSIGNED     NOT NULL,
    closed_at       INT UNSIGNED     NOT NULL DEFAULT 0,
    PRIMARY KEY (id),
    KEY idx_corral (corral, status),
    KEY idx_status (status),
    KEY idx_sales (sold_to, job, closed_at),
    KEY idx_seller (seller_cid, sold_to, closed_at),
    KEY idx_captor (captor_cid, captured_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
