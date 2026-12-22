-- rm_housing :: Immobilien, Protokoll, Raeumungsgut

CREATE TABLE IF NOT EXISTS rm_properties (
    id              VARCHAR(48)  NOT NULL,
    status          ENUM('free','owned','leased') NOT NULL DEFAULT 'free',
    owner_cid       VARCHAR(64)  NOT NULL DEFAULT '',
    tenant_cid      VARCHAR(64)  NOT NULL DEFAULT '',
    tenant_rent     INT UNSIGNED NOT NULL DEFAULT 0,          -- Untermiete (Cent je Periode), 0 = Stadtpacht
    rent_paid_until INT UNSIGNED NOT NULL DEFAULT 0,
    tenant_ends_at  INT UNSIGNED NOT NULL DEFAULT 0,          -- gekuendigte Untermiete endet hier
    key_gen         INT UNSIGNED NOT NULL DEFAULT 1,
    keys_issued     TINYINT UNSIGNED NOT NULL DEFAULT 0,
    stash_gen       INT UNSIGNED NOT NULL DEFAULT 1,
    locked          TINYINT(1)   NOT NULL DEFAULT 1,
    upgrades        TEXT         NULL,
    purchase_price  INT UNSIGNED NOT NULL DEFAULT 0,
    acquired_at     INT UNSIGNED NOT NULL DEFAULT 0,
    tax_next_at     INT UNSIGNED NOT NULL DEFAULT 0,
    deed_serial     VARCHAR(40)  NOT NULL DEFAULT '',
    lease_serial    VARCHAR(40)  NOT NULL DEFAULT '',
    owner_name      VARCHAR(64)  NOT NULL DEFAULT '',         -- Name beim Erwerb (Grundbuch)
    tenant_name     VARCHAR(64)  NOT NULL DEFAULT '',
    updated_at      INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (id),
    KEY idx_owner (owner_cid),
    KEY idx_tenant (tenant_cid)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_property_log (
    id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    property    VARCHAR(48)  NOT NULL,
    kind        VARCHAR(24)  NOT NULL,
    cid         VARCHAR(64)  NOT NULL DEFAULT '',
    other_cid   VARCHAR(64)  NOT NULL DEFAULT '',
    amount      INT          NOT NULL DEFAULT 0,
    note        VARCHAR(160) NOT NULL DEFAULT '',
    created_at  INT UNSIGNED NOT NULL,
    PRIMARY KEY (id),
    KEY idx_prop (property, created_at),
    KEY idx_cid (cid, created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Raeumungsgut: altes Lager einer Immobilie, das der fruehere Bewohner am Grundbuchamt der Stadt abholen kann
CREATE TABLE IF NOT EXISTS rm_property_claims (
    id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    property    VARCHAR(48)  NOT NULL,
    cid         VARCHAR(64)  NOT NULL,
    stash       VARCHAR(64)  NOT NULL,
    city        VARCHAR(32)  NOT NULL,
    reason      VARCHAR(24)  NOT NULL,
    status      ENUM('open','closed','expired') NOT NULL DEFAULT 'open',
    created_at  INT UNSIGNED NOT NULL,
    expires_at  INT UNSIGNED NOT NULL,
    PRIMARY KEY (id),
    KEY idx_cid (cid, status),
    KEY idx_exp (status, expires_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
