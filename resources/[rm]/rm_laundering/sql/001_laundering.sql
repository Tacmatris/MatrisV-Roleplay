-- rm_laundering :: Briefkastenfirmen, Waschgaenge, Tagesmengen

CREATE TABLE IF NOT EXISTS rm_launder_companies (
    id             BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    name           VARCHAR(48)  NOT NULL,
    name_key       VARCHAR(48)  NOT NULL,
    owner_cid      VARCHAR(64)  NOT NULL,
    owner_name     VARCHAR(64)  NOT NULL DEFAULT '',
    job            VARCHAR(64)  NOT NULL DEFAULT '',
    city           VARCHAR(32)  NOT NULL,
    front          VARCHAR(24)  NOT NULL,
    status         ENUM('active','frozen','dissolved') NOT NULL DEFAULT 'active',
    heat           SMALLINT UNSIGNED NOT NULL DEFAULT 0,
    heat_at        INT UNSIGNED NOT NULL DEFAULT 0,
    washed_total   BIGINT UNSIGNED NOT NULL DEFAULT 0,
    charter_serial VARCHAR(64)  NOT NULL DEFAULT '',
    audited_at     INT UNSIGNED NOT NULL DEFAULT 0,
    frozen_at      INT UNSIGNED NOT NULL DEFAULT 0,
    created_at     INT UNSIGNED NOT NULL,
    PRIMARY KEY (id),
    UNIQUE KEY uq_launder_name (name_key),
    KEY idx_launder_owner (owner_cid, status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_launder_batches (
    id             BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    company_id     BIGINT UNSIGNED NOT NULL,
    cid            VARCHAR(64)  NOT NULL,
    dirty          INT UNSIGNED NOT NULL,
    fee            INT UNSIGNED NOT NULL,
    tax            INT UNSIGNED NOT NULL,
    payout         INT UNSIGNED NOT NULL,
    status         ENUM('pending','paid','seized') NOT NULL DEFAULT 'pending',
    created_at     INT UNSIGNED NOT NULL,
    matures_at     INT UNSIGNED NOT NULL,
    PRIMARY KEY (id),
    KEY idx_launder_batch (status, matures_at),
    KEY idx_launder_batch_co (company_id, created_at),
    KEY idx_launder_batch_cid (cid, created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
