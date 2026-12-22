-- rm_theater_boxing :: 001_theater_boxing.sql
-- Spielplan, Kartenverkaeufe, Publikum (Einlass, Bewertung), Boxkaempfe und Boxer-Bilanz.

CREATE TABLE IF NOT EXISTS rm_theater_shows (
    id          INT UNSIGNED NOT NULL AUTO_INCREMENT,
    venue       VARCHAR(32)  NOT NULL,
    title       VARCHAR(64)  NOT NULL,
    text        VARCHAR(300) NOT NULL DEFAULT '',
    starts_at   INT UNSIGNED NOT NULL,
    duration    INT UNSIGNED NOT NULL,
    price       INT UNSIGNED NOT NULL,
    capacity    INT UNSIGNED NOT NULL,
    sold        INT UNSIGNED NOT NULL DEFAULT 0,
    status      ENUM('planned','running','ended','cancelled') NOT NULL DEFAULT 'planned',
    ensemble    LONGTEXT     NULL,
    created_by  VARCHAR(64)  NOT NULL DEFAULT '',
    gage_paid   TINYINT(1)   NOT NULL DEFAULT 0,
    revenue     INT UNSIGNED NOT NULL DEFAULT 0,
    created_at  INT UNSIGNED NOT NULL,
    PRIMARY KEY (id),
    KEY idx_show_venue (venue, status, starts_at),
    CONSTRAINT chk_show_sold CHECK (sold <= capacity)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_theater_sales (
    id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    show_id     INT UNSIGNED NOT NULL,
    cid         VARCHAR(64)  NOT NULL,
    qty         INT UNSIGNED NOT NULL,
    amount      INT UNSIGNED NOT NULL,
    serials     VARCHAR(255) NOT NULL DEFAULT '',
    refunded    TINYINT(1)   NOT NULL DEFAULT 0,
    created_at  INT UNSIGNED NOT NULL,
    PRIMARY KEY (id),
    KEY idx_sales_show (show_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_theater_audience (
    show_id     INT UNSIGNED NOT NULL,
    cid         VARCHAR(64)  NOT NULL,
    entered_at  INT UNSIGNED NOT NULL,
    staff       TINYINT(1)   NOT NULL DEFAULT 0,
    rating      TINYINT UNSIGNED NULL,
    PRIMARY KEY (show_id, cid)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_boxing_bouts (
    id          INT UNSIGNED NOT NULL AUTO_INCREMENT,
    venue       VARCHAR(32)  NOT NULL,
    a_cid       VARCHAR(64)  NOT NULL,
    a_name      VARCHAR(96)  NOT NULL,
    b_cid       VARCHAR(64)  NOT NULL,
    b_name      VARCHAR(96)  NOT NULL,
    rounds      TINYINT UNSIGNED NOT NULL,
    purse_win   INT UNSIGNED NOT NULL DEFAULT 0,
    purse_lose  INT UNSIGNED NOT NULL DEFAULT 0,
    status      ENUM('open','fighting','done','cancelled') NOT NULL DEFAULT 'open',
    winner      VARCHAR(8)   NOT NULL DEFAULT '',
    method      VARCHAR(8)   NOT NULL DEFAULT '',
    referee_cid VARCHAR(64)  NOT NULL DEFAULT '',
    scores      VARCHAR(255) NOT NULL DEFAULT '',
    promoter    VARCHAR(64)  NOT NULL DEFAULT '',
    created_at  INT UNSIGNED NOT NULL,
    finished_at INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (id),
    KEY idx_bout_status (venue, status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_boxing_records (
    cid         VARCHAR(64)  NOT NULL,
    name        VARCHAR(96)  NOT NULL DEFAULT '',
    wins        INT UNSIGNED NOT NULL DEFAULT 0,
    losses      INT UNSIGNED NOT NULL DEFAULT 0,
    draws       INT UNSIGNED NOT NULL DEFAULT 0,
    kos         INT UNSIGNED NOT NULL DEFAULT 0,
    rating      INT NOT NULL DEFAULT 1000,
    updated_at  INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (cid),
    KEY idx_box_rating (rating)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
