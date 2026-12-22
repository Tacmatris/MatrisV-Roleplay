-- rm_auctions :: Lose, Gebote (Geld-Treuhand), Haendler-Verkaeufe und -Ankaeufe

CREATE TABLE IF NOT EXISTS rm_auction_lots (
    id             INT UNSIGNED NOT NULL AUTO_INCREMENT,
    house          VARCHAR(32)  NOT NULL,
    kind           ENUM('timed','live') NOT NULL DEFAULT 'timed',
    status         ENUM('queued','open','settling','sold','unsold','cancelled') NOT NULL DEFAULT 'open',
    seller_kind    ENUM('player','npc','house','resource') NOT NULL DEFAULT 'player',
    seller_cid     VARCHAR(64)  NOT NULL DEFAULT '',
    seller_name    VARCHAR(64)  NOT NULL DEFAULT '',
    source_ref     VARCHAR(64)  NULL,                       -- eindeutig fuer Haendler-Raritaeten und Neuversteigerungen
    items          LONGTEXT     NOT NULL,                   -- RM.Cargo-Liste (Treuhand)
    summary        VARCHAR(255) NOT NULL DEFAULT '',
    note           VARCHAR(160) NOT NULL DEFAULT '',
    start_price    INT UNSIGNED NOT NULL,
    reserve_price  INT UNSIGNED NOT NULL DEFAULT 0,
    fee            INT UNSIGNED NOT NULL DEFAULT 0,
    high_bid       INT UNSIGNED NOT NULL DEFAULT 0,
    high_bid_id    INT UNSIGNED NULL,
    high_cid       VARCHAR(64)  NOT NULL DEFAULT '',
    high_name      VARCHAR(64)  NOT NULL DEFAULT '',
    bid_count      INT UNSIGNED NOT NULL DEFAULT 0,
    extensions     TINYINT UNSIGNED NOT NULL DEFAULT 0,
    hours          SMALLINT UNSIGNED NOT NULL DEFAULT 24,
    created_at     INT UNSIGNED NOT NULL,
    ends_at        INT UNSIGNED NOT NULL DEFAULT 0,
    settled_at     INT UNSIGNED NOT NULL DEFAULT 0,
    final_price    INT UNSIGNED NOT NULL DEFAULT 0,
    commission     INT UNSIGNED NOT NULL DEFAULT 0,
    tax            INT UNSIGNED NOT NULL DEFAULT 0,
    seller_paid    TINYINT(1)   NOT NULL DEFAULT 0,
    pickup_cid     VARCHAR(64)  NOT NULL DEFAULT '',
    pickup_status  ENUM('none','pending','done','forfeit') NOT NULL DEFAULT 'none',
    pickup_at      INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (id),
    UNIQUE KEY uq_auction_source (source_ref),
    KEY idx_auction_status (status, ends_at),
    KEY idx_auction_house (house, status),
    KEY idx_auction_seller (seller_cid, status),
    KEY idx_auction_pickup (pickup_cid, pickup_status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_auction_bids (
    id          INT UNSIGNED NOT NULL AUTO_INCREMENT,
    lot_id      INT UNSIGNED NOT NULL,
    cid         VARCHAR(64)  NOT NULL,
    name        VARCHAR(64)  NOT NULL DEFAULT '',
    amount      INT UNSIGNED NOT NULL,
    funds       ENUM('cash','bank') NOT NULL DEFAULT 'cash',
    status      ENUM('held','refunded','won') NOT NULL DEFAULT 'held',
    created_at  INT UNSIGNED NOT NULL,
    settled_at  INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (id),
    KEY idx_auction_bid_lot (lot_id, status),
    KEY idx_auction_bid_cid (cid, status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_auction_merchant_sales (
    merchant  VARCHAR(32)  NOT NULL,
    stay      INT UNSIGNED NOT NULL,
    item      VARCHAR(64)  NOT NULL,
    sold      INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (merchant, stay, item)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_auction_merchant_buys (
    cid       VARCHAR(64)  NOT NULL,
    merchant  VARCHAR(32)  NOT NULL,
    period    VARCHAR(24)  NOT NULL,                  -- 'd:<Tag>' je Charakter, 's:<Aufenthalt>' gesamt (cid = '*')
    total     INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (cid, merchant, period)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
