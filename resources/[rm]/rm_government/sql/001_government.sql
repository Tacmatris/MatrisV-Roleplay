-- rm_government: Steuern, Preisdeckel, Gewerbescheine, Steuerschulden, Amtsblatt

CREATE TABLE IF NOT EXISTS rm_gov_taxes (
    city        VARCHAR(32)  NOT NULL,
    kind        VARCHAR(24)  NOT NULL,
    rate_bp     INT          NOT NULL,
    changed_by  VARCHAR(64)  NOT NULL DEFAULT '',
    changed_at  INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (city, kind)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_gov_price_caps (
    city        VARCHAR(32)  NOT NULL,
    item        VARCHAR(64)  NOT NULL,
    max_price   INT UNSIGNED NOT NULL,
    set_by      VARCHAR(64)  NOT NULL DEFAULT '',
    set_at      INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (city, item)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_gov_licenses (
    id            INT UNSIGNED NOT NULL AUTO_INCREMENT,
    cid           VARCHAR(64)  NOT NULL,
    holder        VARCHAR(64)  NOT NULL,
    license       VARCHAR(64)  NOT NULL DEFAULT '',
    city          VARCHAR(32)  NOT NULL,
    type          VARCHAR(32)  NOT NULL,
    business_name VARCHAR(64)  NOT NULL,
    status        ENUM('pending','active','revoked','expired','rejected','cancelled') NOT NULL DEFAULT 'pending',
    fee_paid      INT UNSIGNED NOT NULL DEFAULT 0,
    serial        VARCHAR(32)  NOT NULL DEFAULT '',
    issued_by     VARCHAR(64)  NOT NULL DEFAULT '',
    note          VARCHAR(128) NOT NULL DEFAULT '',
    valid_until   INT UNSIGNED NOT NULL DEFAULT 0,
    next_tax_at   INT UNSIGNED NOT NULL DEFAULT 0,
    created_at    INT UNSIGNED NOT NULL DEFAULT 0,
    decided_at    INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (id),
    KEY idx_gov_lic_cid (cid, status),
    KEY idx_gov_lic_status (status, city),
    KEY idx_gov_lic_tax (status, next_tax_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_gov_debts (
    id          INT UNSIGNED NOT NULL AUTO_INCREMENT,
    cid         VARCHAR(64)  NOT NULL,
    city        VARCHAR(32)  NOT NULL,
    kind        VARCHAR(24)  NOT NULL,
    amount      BIGINT       NOT NULL,
    late_fees   BIGINT       NOT NULL DEFAULT 0,
    fee_count   TINYINT UNSIGNED NOT NULL DEFAULT 0,
    paid        BIGINT       NOT NULL DEFAULT 0,
    reason      VARCHAR(128) NOT NULL DEFAULT '',
    ref         VARCHAR(64)  NOT NULL DEFAULT '',
    status      ENUM('open','paid','waived') NOT NULL DEFAULT 'open',
    due_at      INT UNSIGNED NOT NULL,
    last_fee_at INT UNSIGNED NOT NULL DEFAULT 0,
    reported    TINYINT(1)   NOT NULL DEFAULT 0,
    created_by  VARCHAR(64)  NOT NULL DEFAULT '',
    created_at  INT UNSIGNED NOT NULL DEFAULT 0,
    settled_at  INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (id),
    KEY idx_gov_debt_cid (cid, status),
    KEY idx_gov_debt_due (status, due_at),
    CONSTRAINT chk_gov_debt CHECK (amount >= 0 AND paid >= 0 AND late_fees >= 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_gov_gazette (
    id          INT UNSIGNED NOT NULL AUTO_INCREMENT,
    city        VARCHAR(32)  NOT NULL,
    kind        VARCHAR(24)  NOT NULL,
    title       VARCHAR(64)  NOT NULL,
    body        VARCHAR(600) NOT NULL DEFAULT '',
    author      VARCHAR(64)  NOT NULL DEFAULT '',
    created_at  INT UNSIGNED NOT NULL,
    PRIMARY KEY (id),
    KEY idx_gov_gazette (city, id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
