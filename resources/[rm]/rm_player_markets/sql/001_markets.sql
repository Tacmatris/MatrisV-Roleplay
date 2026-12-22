-- rm_player_markets :: Marktstaende, Ware, Verkaeufe, Rueckgaben
CREATE TABLE IF NOT EXISTS rm_market_stalls (
    id              INT UNSIGNED NOT NULL AUTO_INCREMENT,
    cid             VARCHAR(64)  NOT NULL,
    owner_name      VARCHAR(64)  NOT NULL DEFAULT '',
    name            VARCHAR(64)  NOT NULL,
    zone            VARCHAR(32)  NOT NULL DEFAULT '',
    city            VARCHAR(32)  NOT NULL DEFAULT 'state',
    x               DOUBLE       NOT NULL,
    y               DOUBLE       NOT NULL,
    z               DOUBLE       NOT NULL,
    heading         DOUBLE       NOT NULL DEFAULT 0,
    mode            ENUM('self','npc') NOT NULL DEFAULT 'self',
    status          ENUM('open','closed','expired','removed') NOT NULL DEFAULT 'open',
    needs_license   TINYINT(1)   NOT NULL DEFAULT 0,
    rent_paid       INT UNSIGNED NOT NULL DEFAULT 0,
    till            INT UNSIGNED NOT NULL DEFAULT 0,
    sales_total     BIGINT UNSIGNED NOT NULL DEFAULT 0,
    created_at      INT UNSIGNED NOT NULL,
    ends_at         INT UNSIGNED NOT NULL,
    renamed_at      INT UNSIGNED NOT NULL DEFAULT 0,
    closed_at       INT UNSIGNED NOT NULL DEFAULT 0,
    finalized       TINYINT(1)   NOT NULL DEFAULT 0,
    removed_by      VARCHAR(64)  NOT NULL DEFAULT '',
    removed_reason  VARCHAR(160) NOT NULL DEFAULT '',
    PRIMARY KEY (id),
    KEY idx_status (status, ends_at),
    KEY idx_cid (cid, status, created_at),
    KEY idx_final (status, finalized)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_market_stock (
    id          INT UNSIGNED NOT NULL AUTO_INCREMENT,
    stall_id    INT UNSIGNED NOT NULL,
    item        VARCHAR(64)  NOT NULL,
    label       VARCHAR(64)  NOT NULL DEFAULT '',
    count       INT UNSIGNED NOT NULL,
    unit_weight INT UNSIGNED NOT NULL DEFAULT 0,
    price       INT UNSIGNED NOT NULL,
    metadata    LONGTEXT     NULL,
    PRIMARY KEY (id),
    KEY idx_stall (stall_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_market_sales (
    id          INT UNSIGNED NOT NULL AUTO_INCREMENT,
    stall_id    INT UNSIGNED NOT NULL,
    buyer_cid   VARCHAR(64)  NOT NULL,
    item        VARCHAR(64)  NOT NULL,
    label       VARCHAR(64)  NOT NULL DEFAULT '',
    count       INT UNSIGNED NOT NULL,
    gross       INT UNSIGNED NOT NULL,
    tax         INT UNSIGNED NOT NULL DEFAULT 0,
    created_at  INT UNSIGNED NOT NULL,
    PRIMARY KEY (id),
    KEY idx_stall (stall_id, created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Rueckgaben (Ware, Kasse, Kit) nach Abbau, Ablauf oder Raeumung. Genau eine je Stand (stall_id eindeutig).
CREATE TABLE IF NOT EXISTS rm_market_claims (
    id          INT UNSIGNED NOT NULL AUTO_INCREMENT,
    stall_id    INT UNSIGNED NOT NULL,
    cid         VARCHAR(64)  NOT NULL,
    stall_name  VARCHAR(64)  NOT NULL DEFAULT '',
    items       LONGTEXT     NOT NULL,
    cash        INT UNSIGNED NOT NULL DEFAULT 0,
    city        VARCHAR(32)  NOT NULL DEFAULT 'state',
    reason      VARCHAR(32)  NOT NULL DEFAULT '',
    status      ENUM('pending','done','forfeit') NOT NULL DEFAULT 'pending',
    created_at  INT UNSIGNED NOT NULL,
    done_at     INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (id),
    UNIQUE KEY uq_stall (stall_id),
    KEY idx_cid (cid, status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
