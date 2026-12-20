-- rm_shops :: 001_shops.sql
-- Bestand und Preise je Laden/Ware (Speicher ist autoritativ, Tabelle = Persistenz).
CREATE TABLE IF NOT EXISTS rm_shop_stock (
    shop_id     VARCHAR(64)  NOT NULL,
    item        VARCHAR(64)  NOT NULL,
    stock       INT          NOT NULL DEFAULT 0,
    price       INT UNSIGNED NOT NULL,
    buy_price   INT UNSIGNED NOT NULL DEFAULT 0,
    enabled     TINYINT(1)   NOT NULL DEFAULT 1,
    updated_at  TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (shop_id, item)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_shop_state (
    shop_id     VARCHAR(64)  NOT NULL,
    is_open     TINYINT(1)   NOT NULL DEFAULT 1,
    updated_at  TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (shop_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Kassenbuch: Verkauf, Ankauf, Auffuellen, Grosshandel, Preisaenderungen, Oeffnen/Schliessen
CREATE TABLE IF NOT EXISTS rm_shop_ledger (
    id            BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    shop_id       VARCHAR(64)  NOT NULL,
    kind          VARCHAR(16)  NOT NULL,
    item          VARCHAR(64)  NOT NULL DEFAULT '',
    qty           INT          NOT NULL DEFAULT 0,
    unit_price    INT          NOT NULL DEFAULT 0,
    total         INT          NOT NULL DEFAULT 0,
    tax           INT          NOT NULL DEFAULT 0,
    actor_cid     VARCHAR(64)  NOT NULL DEFAULT '',
    customer_cid  VARCHAR(64)  NOT NULL DEFAULT '',
    created_at    TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_shop_ledger_shop (shop_id, created_at),
    KEY idx_shop_ledger_customer (customer_cid, kind, created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
