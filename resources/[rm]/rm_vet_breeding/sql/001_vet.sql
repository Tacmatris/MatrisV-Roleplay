-- rm_vet_breeding :: 001_vet.sql
-- Zuchtregister, Tierarztrechnungen, Behandlungsakte. Geld in Cent, Zeiten als Unix-Sekunden.

CREATE TABLE IF NOT EXISTS rm_vet_breedings (
    id              INT UNSIGNED     NOT NULL AUTO_INCREMENT,
    dam_id          INT UNSIGNED     NOT NULL,
    sire_id         INT UNSIGNED     NOT NULL,
    dam_owner       VARCHAR(64)      NOT NULL,
    sire_owner      VARCHAR(64)      NOT NULL,
    vet_cid         VARCHAR(64)      NOT NULL,
    vet_name        VARCHAR(64)      NOT NULL DEFAULT '',
    clinic          VARCHAR(32)      NOT NULL DEFAULT '',
    stud_fee        INT UNSIGNED     NOT NULL DEFAULT 0,
    cert_serial     VARCHAR(24)      NOT NULL DEFAULT '',
    due_at          INT UNSIGNED     NOT NULL,
    status          VARCHAR(12)      NOT NULL DEFAULT 'pregnant',
    foal_id         INT UNSIGNED     NULL,
    born_at         INT UNSIGNED     NOT NULL DEFAULT 0,
    created_at      INT UNSIGNED     NOT NULL,
    PRIMARY KEY (id),
    KEY idx_dam (dam_id, status),
    KEY idx_sire (sire_id, created_at),
    KEY idx_due (status, due_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_vet_bills (
    id              INT UNSIGNED     NOT NULL AUTO_INCREMENT,
    cid             VARCHAR(64)      NOT NULL,
    name            VARCHAR(64)      NOT NULL DEFAULT '',
    amount          INT UNSIGNED     NOT NULL,
    reason          VARCHAR(160)     NOT NULL DEFAULT '',
    vet_cid         VARCHAR(64)      NOT NULL,
    vet_name        VARCHAR(64)      NOT NULL DEFAULT '',
    status          VARCHAR(12)      NOT NULL DEFAULT 'open',
    created_at      INT UNSIGNED     NOT NULL,
    paid_at         INT UNSIGNED     NOT NULL DEFAULT 0,
    PRIMARY KEY (id),
    KEY idx_cid (cid, status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_vet_records (
    id              INT UNSIGNED     NOT NULL AUTO_INCREMENT,
    species         VARCHAR(8)       NOT NULL,
    animal_id       INT UNSIGNED     NOT NULL,
    kind            VARCHAR(24)      NOT NULL,
    note            VARCHAR(160)     NOT NULL DEFAULT '',
    vet_cid         VARCHAR(64)      NOT NULL DEFAULT '',
    vet_name        VARCHAR(64)      NOT NULL DEFAULT '',
    created_at      INT UNSIGNED     NOT NULL,
    PRIMARY KEY (id),
    KEY idx_animal (species, animal_id, created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
