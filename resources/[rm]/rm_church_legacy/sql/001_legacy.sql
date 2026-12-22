-- rm_church_legacy :: Testamente, Depots, Todeserklaerungen, Erbstuecke, Ehen, Graeber, Spenden
CREATE TABLE IF NOT EXISTS rm_legacy_testaments (
    id              INT UNSIGNED NOT NULL AUTO_INCREMENT,
    cid             VARCHAR(64)  NOT NULL,
    name            VARCHAR(64)  NOT NULL,
    status          ENUM('draft','valid','superseded','revoked','executed') NOT NULL DEFAULT 'draft',
    heirs           LONGTEXT     NOT NULL,
    box_heir        VARCHAR(64)  NOT NULL DEFAULT '',
    house_heir      VARCHAR(64)  NOT NULL DEFAULT '',
    text            TEXT         NULL,
    wish            VARCHAR(255) NOT NULL DEFAULT '',
    certified_kind  ENUM('none','notary','witnesses') NOT NULL DEFAULT 'none',
    certified_by    VARCHAR(255) NOT NULL DEFAULT '',
    serial          VARCHAR(24)  NOT NULL DEFAULT '',
    desk            VARCHAR(48)  NOT NULL DEFAULT '',
    created_at      INT UNSIGNED NOT NULL,
    certified_at    INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (id),
    KEY idx_cid (cid, status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_legacy_depots (
    cid             VARCHAR(64)  NOT NULL,
    items           LONGTEXT     NOT NULL,
    cash            INT UNSIGNED NOT NULL DEFAULT 0,
    version         INT UNSIGNED NOT NULL DEFAULT 0,
    locked          TINYINT(1)   NOT NULL DEFAULT 0,
    PRIMARY KEY (cid)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_legacy_deaths (
    cid             VARCHAR(64)  NOT NULL,
    name            VARCHAR(64)  NOT NULL,
    status          ENUM('declared','executing','executed','revoked') NOT NULL DEFAULT 'declared',
    declared_at     INT UNSIGNED NOT NULL,
    declared_by     VARCHAR(64)  NOT NULL DEFAULT '',
    declared_name   VARCHAR(64)  NOT NULL DEFAULT '',
    cause           VARCHAR(120) NOT NULL DEFAULT '',
    testament_id    INT UNSIGNED NOT NULL DEFAULT 0,
    spouse_cid      VARCHAR(64)  NOT NULL DEFAULT '',
    serial          VARCHAR(24)  NOT NULL DEFAULT '',
    executed_at     INT UNSIGNED NOT NULL DEFAULT 0,
    executed_by     VARCHAR(64)  NOT NULL DEFAULT '',
    progress        LONGTEXT     NULL,
    buried          TINYINT(1)   NOT NULL DEFAULT 0,
    PRIMARY KEY (cid),
    KEY idx_status (status, declared_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Erbstuecke (Depotinhalt) zur Abholung in der Kirche. Je Nachlass und Erbe eine Zeile.
CREATE TABLE IF NOT EXISTS rm_legacy_claims (
    id              INT UNSIGNED NOT NULL AUTO_INCREMENT,
    cid             VARCHAR(64)  NOT NULL,
    source_cid      VARCHAR(64)  NOT NULL,
    source_name     VARCHAR(64)  NOT NULL DEFAULT '',
    items           LONGTEXT     NOT NULL,
    cash            INT UNSIGNED NOT NULL DEFAULT 0,
    status          ENUM('pending','done','forfeit') NOT NULL DEFAULT 'pending',
    created_at      INT UNSIGNED NOT NULL,
    done_at         INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (id),
    UNIQUE KEY uq_estate (source_cid, cid),
    KEY idx_cid (cid, status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_legacy_marriages (
    id              INT UNSIGNED NOT NULL AUTO_INCREMENT,
    a_cid           VARCHAR(64)  NOT NULL,
    a_name          VARCHAR(64)  NOT NULL,
    b_cid           VARCHAR(64)  NOT NULL,
    b_name          VARCHAR(64)  NOT NULL,
    status          ENUM('married','divorced','widowed') NOT NULL DEFAULT 'married',
    married_at      INT UNSIGNED NOT NULL,
    ended_at        INT UNSIGNED NOT NULL DEFAULT 0,
    officiant       VARCHAR(64)  NOT NULL DEFAULT '',
    serial_a        VARCHAR(24)  NOT NULL DEFAULT '',
    serial_b        VARCHAR(24)  NOT NULL DEFAULT '',
    desk            VARCHAR(48)  NOT NULL DEFAULT '',
    PRIMARY KEY (id),
    KEY idx_a (a_cid, status),
    KEY idx_b (b_cid, status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_legacy_graves (
    plot            VARCHAR(48)  NOT NULL,
    cemetery        VARCHAR(48)  NOT NULL,
    cid             VARCHAR(64)  NOT NULL,
    name            VARCHAR(64)  NOT NULL,
    died_at         INT UNSIGNED NOT NULL DEFAULT 0,
    buried_at       INT UNSIGNED NOT NULL,
    buried_by       VARCHAR(64)  NOT NULL DEFAULT '',
    epitaph         VARCHAR(160) NOT NULL DEFAULT '',
    flowers         INT UNSIGNED NOT NULL DEFAULT 0,
    last_flower_at  INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (plot),
    UNIQUE KEY uq_cid (cid)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_legacy_flowers (
    plot            VARCHAR(48)  NOT NULL,
    cid             VARCHAR(64)  NOT NULL,
    placed_at       INT UNSIGNED NOT NULL,
    PRIMARY KEY (plot, cid)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_legacy_donations (
    id              INT UNSIGNED NOT NULL AUTO_INCREMENT,
    cid             VARCHAR(64)  NOT NULL,
    name            VARCHAR(64)  NOT NULL,
    amount          INT UNSIGNED NOT NULL,
    desk            VARCHAR(48)  NOT NULL DEFAULT '',
    created_at      INT UNSIGNED NOT NULL,
    PRIMARY KEY (id),
    KEY idx_desk (desk, created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
