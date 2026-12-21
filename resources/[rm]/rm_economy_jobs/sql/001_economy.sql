-- rm_economy_jobs: Warenboerse, Auftraege, Felder, Verdienst-Kappen, Handelsprotokoll
-- Benoetigt MySQL >= 8.0.16 bzw. MariaDB >= 10.2 (CHECK-Bedingungen)

CREATE TABLE IF NOT EXISTS rm_eco_market (
    item        VARCHAR(64)  NOT NULL,
    stock       DOUBLE       NOT NULL DEFAULT 0,
    updated_at  INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (item),
    CONSTRAINT chk_eco_market_stock CHECK (stock >= 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_eco_orders (
    id              INT UNSIGNED NOT NULL AUTO_INCREMENT,
    job_key         VARCHAR(48)  NOT NULL,
    item            VARCHAR(64)  NOT NULL,
    quantity        INT UNSIGNED NOT NULL,
    delivered       INT UNSIGNED NOT NULL DEFAULT 0,
    unit_price      INT UNSIGNED NOT NULL,
    escrow_left     BIGINT       NOT NULL DEFAULT 0,
    status          ENUM('open','done','cancelled','expired') NOT NULL DEFAULT 'open',
    created_by      VARCHAR(64)  NOT NULL,
    created_license VARCHAR(96)  NOT NULL DEFAULT '',
    created_at      INT UNSIGNED NOT NULL,
    expires_at      INT UNSIGNED NOT NULL,
    closed_at       INT UNSIGNED NULL,
    PRIMARY KEY (id),
    KEY idx_eco_orders_status (status, expires_at),
    KEY idx_eco_orders_job (job_key, status),
    CONSTRAINT chk_eco_orders_qty CHECK (delivered <= quantity),
    CONSTRAINT chk_eco_orders_escrow CHECK (escrow_left >= 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_eco_fields (
    id          VARCHAR(48)  NOT NULL,
    crop        VARCHAR(32)  NOT NULL DEFAULT '',
    sown_at     INT UNSIGNED NOT NULL DEFAULT 0,
    ready_at    INT UNSIGNED NOT NULL DEFAULT 0,
    sown_by     VARCHAR(64)  NOT NULL DEFAULT '',
    PRIMARY KEY (id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_eco_caps (
    cid           VARCHAR(64)  NOT NULL,
    bucket        VARCHAR(48)  NOT NULL,
    window_start  INT UNSIGNED NOT NULL,
    amount        BIGINT       NOT NULL DEFAULT 0,
    PRIMARY KEY (cid, bucket)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_eco_trades (
    id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    cid         VARCHAR(64)  NOT NULL,
    job_key     VARCHAR(48)  NOT NULL DEFAULT '',
    kind        VARCHAR(16)  NOT NULL,
    item        VARCHAR(64)  NOT NULL,
    qty         INT          NOT NULL,
    amount      BIGINT       NOT NULL,
    tax         BIGINT       NOT NULL DEFAULT 0,
    place       VARCHAR(48)  NOT NULL DEFAULT '',
    ref         VARCHAR(48)  NOT NULL DEFAULT '',
    created_at  INT UNSIGNED NOT NULL,
    PRIMARY KEY (id),
    KEY idx_eco_trades_cid (cid, created_at),
    KEY idx_eco_trades_job (job_key, created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
