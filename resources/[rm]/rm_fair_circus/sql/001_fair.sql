-- rm_fair_circus :: 001_fair.sql
-- Aufenthalte (Ort, Zeitraum, Tombola), Tagespaesse, Punkte, Lose, Ziehungen, Spiel-Protokoll, Manegen-Auftritte.

CREATE TABLE IF NOT EXISTS rm_fair_stays (
    id            INT UNSIGNED NOT NULL AUTO_INCREMENT,
    site          VARCHAR(32)  NOT NULL,
    started_at    INT UNSIGNED NOT NULL,
    ends_at       INT UNSIGNED NOT NULL,
    ended         TINYINT(1)   NOT NULL DEFAULT 0,
    tombola_pot   INT UNSIGNED NOT NULL DEFAULT 0,
    lots_sold     INT UNSIGNED NOT NULL DEFAULT 0,
    drawn         TINYINT(1)   NOT NULL DEFAULT 0,
    moved_by      VARCHAR(64)  NOT NULL DEFAULT '',
    PRIMARY KEY (id),
    KEY idx_fair_open (ended)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_fair_passes (
    stay_id     INT UNSIGNED NOT NULL,
    cid         VARCHAR(64)  NOT NULL,
    day_key     CHAR(8)      NOT NULL,
    price       INT UNSIGNED NOT NULL,
    created_at  INT UNSIGNED NOT NULL,
    PRIMARY KEY (stay_id, cid, day_key)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_fair_points (
    cid           VARCHAR(64)  NOT NULL,
    points        INT UNSIGNED NOT NULL DEFAULT 0,
    total         INT UNSIGNED NOT NULL DEFAULT 0,
    day_key       CHAR(8)      NOT NULL DEFAULT '',
    earned_today  INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (cid)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_fair_lots (
    stay_id     INT UNSIGNED NOT NULL,
    number      INT UNSIGNED NOT NULL,
    cid         VARCHAR(64)  NOT NULL,
    name        VARCHAR(96)  NOT NULL DEFAULT '',
    serial      VARCHAR(24)  NOT NULL DEFAULT '',
    price       INT UNSIGNED NOT NULL,
    created_at  INT UNSIGNED NOT NULL,
    PRIMARY KEY (stay_id, number),
    KEY idx_lot_cid (stay_id, cid)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_fair_draws (
    stay_id     INT UNSIGNED NOT NULL,
    site        VARCHAR(32)  NOT NULL,
    number      INT UNSIGNED NOT NULL DEFAULT 0,
    cid         VARCHAR(64)  NOT NULL DEFAULT '',
    name        VARCHAR(96)  NOT NULL DEFAULT '',
    pot         INT UNSIGNED NOT NULL DEFAULT 0,
    prize       INT UNSIGNED NOT NULL DEFAULT 0,
    share       INT UNSIGNED NOT NULL DEFAULT 0,
    paid        TINYINT(1)   NOT NULL DEFAULT 0,
    drawn_at    INT UNSIGNED NOT NULL,
    PRIMARY KEY (stay_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_fair_games (
    id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    stay_id     INT UNSIGNED NOT NULL,
    cid         VARCHAR(64)  NOT NULL,
    game        VARCHAR(16)  NOT NULL,
    seed        INT UNSIGNED NOT NULL,
    score       INT NOT NULL DEFAULT 0,
    points      INT UNSIGNED NOT NULL DEFAULT 0,
    detail      VARCHAR(255) NOT NULL DEFAULT '',
    created_at  INT UNSIGNED NOT NULL,
    PRIMARY KEY (id),
    KEY idx_game_cid (cid, created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_fair_shows (
    id          INT UNSIGNED NOT NULL AUTO_INCREMENT,
    stay_id     INT UNSIGNED NOT NULL,
    cid         VARCHAR(64)  NOT NULL,
    name        VARCHAR(96)  NOT NULL DEFAULT '',
    started_at  INT UNSIGNED NOT NULL,
    ended_at    INT UNSIGNED NOT NULL DEFAULT 0,
    audience    INT UNSIGNED NOT NULL DEFAULT 0,
    premium     INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (id),
    KEY idx_show_cid (cid, started_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
