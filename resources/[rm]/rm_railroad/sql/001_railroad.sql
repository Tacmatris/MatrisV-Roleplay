-- rm_railroad :: Sendungen, Streckensperren, Betriebsbuch

CREATE TABLE IF NOT EXISTS rm_rail_consignments (
    id              INT UNSIGNED     NOT NULL AUTO_INCREMENT,
    shipper_cid     VARCHAR(64)      NOT NULL,
    shipper_name    VARCHAR(64)      NOT NULL DEFAULT '',
    from_station    VARCHAR(32)      NOT NULL,
    to_station      VARCHAR(32)      NOT NULL,
    route_minutes   SMALLINT UNSIGNED NOT NULL,
    items           LONGTEXT         NOT NULL,
    summary         VARCHAR(200)     NOT NULL DEFAULT '',
    weight          INT UNSIGNED     NOT NULL DEFAULT 0,
    fee             INT UNSIGNED     NOT NULL DEFAULT 0,
    mode            VARCHAR(8)       NOT NULL DEFAULT 'train',
    status          VARCHAR(12)      NOT NULL DEFAULT 'pending',
    at_station      VARCHAR(32)      NOT NULL,
    train_net       INT UNSIGNED     NOT NULL DEFAULT 0,
    waybill         VARCHAR(24)      NOT NULL DEFAULT '',
    eta             INT UNSIGNED     NOT NULL DEFAULT 0,
    paid_out        TINYINT UNSIGNED NOT NULL DEFAULT 0,
    created_at      INT UNSIGNED     NOT NULL,
    updated_at      INT UNSIGNED     NOT NULL,
    PRIMARY KEY (id),
    KEY idx_status (status, at_station),
    KEY idx_shipper (shipper_cid, status),
    KEY idx_train (train_net, status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_rail_closures (
    line            VARCHAR(32)      NOT NULL,
    until_at        INT UNSIGNED     NOT NULL,
    reason          VARCHAR(120)     NOT NULL DEFAULT '',
    actor_cid       VARCHAR(64)      NOT NULL DEFAULT '',
    PRIMARY KEY (line)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_rail_log (
    id              INT UNSIGNED     NOT NULL AUTO_INCREMENT,
    kind            VARCHAR(16)      NOT NULL,
    line            VARCHAR(32)      NOT NULL DEFAULT '',
    station         VARCHAR(32)      NOT NULL DEFAULT '',
    actor_cid       VARCHAR(64)      NOT NULL DEFAULT '',
    text            VARCHAR(200)     NOT NULL DEFAULT '',
    amount          INT              NOT NULL DEFAULT 0,
    created_at      INT UNSIGNED     NOT NULL,
    PRIMARY KEY (id),
    KEY idx_created (created_at),
    KEY idx_kind (kind, created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
