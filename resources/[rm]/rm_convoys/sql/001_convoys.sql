-- rm_convoys :: Treckbuch und Lohnbuch (Tagesgrenzen, Hehler)

CREATE TABLE IF NOT EXISTS rm_convoy_log (
    id              INT UNSIGNED     NOT NULL AUTO_INCREMENT,
    route           VARCHAR(32)      NOT NULL,
    leader_cid      VARCHAR(64)      NOT NULL,
    leader_name     VARCHAR(64)      NOT NULL DEFAULT '',
    status          VARCHAR(12)      NOT NULL,
    wagons          TINYINT UNSIGNED NOT NULL DEFAULT 0,
    riders          TINYINT UNSIGNED NOT NULL DEFAULT 0,
    arrived         TINYINT UNSIGNED NOT NULL DEFAULT 0,
    crates          SMALLINT UNSIGNED NOT NULL DEFAULT 0,
    paid            INT UNSIGNED     NOT NULL DEFAULT 0,
    events          TEXT             NULL,
    started_at      INT UNSIGNED     NOT NULL DEFAULT 0,
    finished_at     INT UNSIGNED     NOT NULL DEFAULT 0,
    created_at      INT UNSIGNED     NOT NULL,
    PRIMARY KEY (id),
    KEY idx_created (created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_convoy_ledger (
    id              INT UNSIGNED     NOT NULL AUTO_INCREMENT,
    cid             VARCHAR(64)      NOT NULL,
    convoy_id       INT UNSIGNED     NOT NULL DEFAULT 0,
    kind            VARCHAR(10)      NOT NULL,
    qty             INT UNSIGNED     NOT NULL DEFAULT 0,
    amount          INT UNSIGNED     NOT NULL DEFAULT 0,
    created_at      INT UNSIGNED     NOT NULL,
    PRIMARY KEY (id),
    KEY idx_cid (cid, kind, created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
