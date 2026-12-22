-- rm_core_bridge :: 003_wagers.sql
-- Wett-Treuhand fuer alle Module (Boxkaempfe, Turniere ...). Einsaetze liegen hier, bis der Topf abgerechnet
-- oder erstattet wird. Status-Uebergaenge nur per bedingtem UPDATE (open -> settling -> won|lost|refunded).

CREATE TABLE IF NOT EXISTS rm_wagers (
    id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    resource    VARCHAR(64)  NOT NULL,
    pool        VARCHAR(96)  NOT NULL,
    cid         VARCHAR(64)  NOT NULL,
    name        VARCHAR(96)  NOT NULL DEFAULT '',
    pick        VARCHAR(64)  NOT NULL,
    pick_label  VARCHAR(96)  NOT NULL DEFAULT '',
    amount      INT UNSIGNED NOT NULL,
    payout      INT UNSIGNED NOT NULL DEFAULT 0,
    status      ENUM('open','settling','won','lost','refunded') NOT NULL DEFAULT 'open',
    token       VARCHAR(32)  NOT NULL DEFAULT '',
    created_at  INT UNSIGNED NOT NULL,
    settled_at  INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (id),
    KEY idx_wager_pool (pool, status),
    KEY idx_wager_cid (cid, created_at),
    KEY idx_wager_res (resource, status),
    CONSTRAINT chk_wager_amount CHECK (amount > 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
