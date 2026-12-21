-- rm_companions :: 001_companions.sql
-- Hunde und Hundehandel. Geld in Cent, Zeiten als Unix-Sekunden.
-- status: kennel (im Zwinger) | out (ausgefuehrt) | injured (verletzt im Zwinger) | sold (an den Zwinger verkauft)

CREATE TABLE IF NOT EXISTS rm_companions (
    id              INT UNSIGNED     NOT NULL AUTO_INCREMENT,
    owner_cid       VARCHAR(64)      NOT NULL,
    name            VARCHAR(32)      NOT NULL,
    breed           VARCHAR(32)      NOT NULL,
    model           VARCHAR(64)      NOT NULL,
    gender          VARCHAR(8)       NOT NULL,
    birth_at        INT UNSIGNED     NOT NULL,
    kennel          VARCHAR(32)      NOT NULL,
    status          VARCHAR(12)      NOT NULL DEFAULT 'kennel',
    hunger          TINYINT UNSIGNED NOT NULL DEFAULT 100,
    clean           TINYINT UNSIGNED NOT NULL DEFAULT 100,
    bond            TINYINT UNSIGNED NOT NULL DEFAULT 0,
    obedience       TINYINT UNSIGNED NOT NULL DEFAULT 0,
    care_at         INT UNSIGNED     NOT NULL DEFAULT 0,
    ailments        VARCHAR(255)     NOT NULL DEFAULT '[]',
    last_train      INT UNSIGNED     NOT NULL DEFAULT 0,
    injured_at      INT UNSIGNED     NOT NULL DEFAULT 0,
    papers_serial   VARCHAR(24)      NOT NULL DEFAULT '',
    renamed_at      INT UNSIGNED     NOT NULL DEFAULT 0,
    acquired_at     INT UNSIGNED     NOT NULL,
    created_at      INT UNSIGNED     NOT NULL,
    PRIMARY KEY (id),
    KEY idx_owner (owner_cid, status),
    KEY idx_status (status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_companion_trades (
    id              INT UNSIGNED     NOT NULL AUTO_INCREMENT,
    kind            VARCHAR(12)      NOT NULL,
    dog_id          INT UNSIGNED     NOT NULL,
    from_cid        VARCHAR(64)      NOT NULL DEFAULT '',
    to_cid          VARCHAR(64)      NOT NULL DEFAULT '',
    price           INT UNSIGNED     NOT NULL DEFAULT 0,
    tax             INT UNSIGNED     NOT NULL DEFAULT 0,
    kennel          VARCHAR(32)      NOT NULL DEFAULT '',
    created_at      INT UNSIGNED     NOT NULL,
    PRIMARY KEY (id),
    KEY idx_dog (dog_id),
    KEY idx_npc (kind, from_cid, created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
