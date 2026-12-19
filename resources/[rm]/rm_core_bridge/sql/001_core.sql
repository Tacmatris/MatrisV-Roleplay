-- rm_core_bridge :: 001_core.sql
-- Alle Geldbetraege in Cent (BIGINT). Charakter-IDs (cid) sind frameworkunabhaengig VARCHAR(64).

CREATE TABLE IF NOT EXISTS rm_users (
    identifier  VARCHAR(64)  NOT NULL,
    name        VARCHAR(64)  NULL,
    first_seen  TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    last_seen   TIMESTAMP    NULL DEFAULT NULL,
    banned      TINYINT(1)   NOT NULL DEFAULT 0,
    ban_reason  VARCHAR(255) NULL,
    PRIMARY KEY (identifier)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_characters (
    char_id     INT UNSIGNED NOT NULL AUTO_INCREMENT,
    identifier  VARCHAR(64)  NOT NULL,
    slot        TINYINT UNSIGNED NOT NULL DEFAULT 1,
    firstname   VARCHAR(32)  NOT NULL,
    lastname    VARCHAR(32)  NOT NULL,
    renamed     TINYINT(1)   NOT NULL DEFAULT 0,
    cash        BIGINT       NOT NULL DEFAULT 0,
    gold        BIGINT       NOT NULL DEFAULT 0,
    money_seq   BIGINT UNSIGNED NOT NULL DEFAULT 0,
    last_pos    VARCHAR(96)  NULL,
    created_at  TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    last_played TIMESTAMP    NULL DEFAULT NULL,
    PRIMARY KEY (char_id),
    UNIQUE KEY uq_char_slot (identifier, slot),
    CONSTRAINT chk_char_cash CHECK (cash >= 0),
    CONSTRAINT chk_char_gold CHECK (gold >= 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_char_meta (
    cid         VARCHAR(64)  NOT NULL,
    k           VARCHAR(64)  NOT NULL,
    v           LONGTEXT     NULL,
    updated_at  TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (cid, k)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_money_ledger (
    id            BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    cid           VARCHAR(64)  NOT NULL,
    currency      VARCHAR(16)  NOT NULL,
    delta         BIGINT       NOT NULL,
    balance_after BIGINT       NOT NULL,
    reason        VARCHAR(128) NOT NULL,
    resource      VARCHAR(64)  NOT NULL,
    created_at    TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_money_cid (cid, created_at),
    KEY idx_money_resource (resource, created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_city_treasury (
    city        VARCHAR(32)  NOT NULL,
    label       VARCHAR(64)  NOT NULL,
    balance     BIGINT       NOT NULL DEFAULT 0,
    seq         BIGINT UNSIGNED NOT NULL DEFAULT 0,
    updated_at  TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (city)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_treasury_ledger (
    id            BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    city          VARCHAR(32)  NOT NULL,
    delta         BIGINT       NOT NULL,
    balance_after BIGINT       NOT NULL,
    reason        VARCHAR(128) NOT NULL,
    resource      VARCHAR(64)  NOT NULL,
    actor_cid     VARCHAR(64)  NOT NULL DEFAULT '',
    created_at    TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_treasury_city (city, created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_audit_log (
    id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    cid         VARCHAR(64)  NOT NULL DEFAULT '',
    identifier  VARCHAR(64)  NOT NULL DEFAULT '',
    resource    VARCHAR(64)  NOT NULL,
    category    VARCHAR(32)  NOT NULL,
    action      VARCHAR(64)  NOT NULL,
    data        LONGTEXT     NULL,
    severity    TINYINT      NOT NULL DEFAULT 0,
    created_at  TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_audit_cat (category, created_at),
    KEY idx_audit_cid (cid, created_at),
    KEY idx_audit_sev (severity, created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_kv (
    namespace   VARCHAR(64)  NOT NULL,
    k           VARCHAR(128) NOT NULL,
    v           LONGTEXT     NULL,
    updated_at  TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (namespace, k)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
