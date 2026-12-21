-- rm_civil_licenses :: Schema (idempotent)

-- Register aller ausgestellten Scheine. Das Item traegt das Siegel (rm_core_bridge), das Register den Status.
CREATE TABLE IF NOT EXISTS rm_civil_licenses (
    id            BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    cid           VARCHAR(64)  NOT NULL,
    holder        VARCHAR(64)  NOT NULL DEFAULT '',
    license       VARCHAR(32)  NOT NULL,
    serial        VARCHAR(24)  NOT NULL DEFAULT '',
    status        ENUM('active','revoked','replaced') NOT NULL DEFAULT 'active',
    issued_by     VARCHAR(64)  NOT NULL DEFAULT '',
    issuer_name   VARCHAR(64)  NOT NULL DEFAULT '',
    issuer_job    VARCHAR(64)  NOT NULL DEFAULT '',
    desk          VARCHAR(32)  NOT NULL DEFAULT '',
    fee_paid      INT UNSIGNED NOT NULL DEFAULT 0,
    valid_until   INT UNSIGNED NOT NULL DEFAULT 0,
    note          VARCHAR(255) NOT NULL DEFAULT '',
    created_at    INT UNSIGNED NOT NULL,
    PRIMARY KEY (id),
    KEY idx_civil_lic_cid (cid, license, status),
    KEY idx_civil_lic_serial (serial)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Geraeteverleih (Kaution treuhaenderisch bis zur Rueckgabe)
CREATE TABLE IF NOT EXISTS rm_civil_rentals (
    id            BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    cid           VARCHAR(64)  NOT NULL,
    kind          VARCHAR(24)  NOT NULL,
    item          VARCHAR(64)  NOT NULL DEFAULT '',
    desk          VARCHAR(32)  NOT NULL,
    city          VARCHAR(32)  NOT NULL,
    deposit       INT UNSIGNED NOT NULL,
    rent          INT UNSIGNED NOT NULL,
    hours         SMALLINT UNSIGNED NOT NULL,
    due_at        INT UNSIGNED NOT NULL,
    status        ENUM('pending','active','returning','returned','forfeited','cancelled') NOT NULL DEFAULT 'pending',
    late_fee      INT UNSIGNED NOT NULL DEFAULT 0,
    refunded      INT UNSIGNED NOT NULL DEFAULT 0,
    net_id        INT UNSIGNED NOT NULL DEFAULT 0,
    item_removed  TINYINT(1)   NOT NULL DEFAULT 0,
    created_at    INT UNSIGNED NOT NULL,
    closed_at     INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (id),
    KEY idx_civil_rent_cid (cid, status),
    KEY idx_civil_rent_due (status, due_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Pachtflaechen: Bienenstoecke und Kraeuterbeete
CREATE TABLE IF NOT EXISTS rm_civil_plots (
    id            VARCHAR(48)  NOT NULL,
    kind          ENUM('hive','bed') NOT NULL,
    cid           VARCHAR(64)  NOT NULL DEFAULT '',
    holder        VARCHAR(64)  NOT NULL DEFAULT '',
    leased_until  INT UNSIGNED NOT NULL DEFAULT 0,
    health        DOUBLE       NOT NULL DEFAULT 0,
    stock         DOUBLE       NOT NULL DEFAULT 0,
    plant         VARCHAR(24)  NOT NULL DEFAULT '',
    planted_at    INT UNSIGNED NOT NULL DEFAULT 0,
    ready_at      INT UNSIGNED NOT NULL DEFAULT 0,
    watered       TINYINT(1)   NOT NULL DEFAULT 0,
    last_tick     INT UNSIGNED NOT NULL DEFAULT 0,
    last_tend     INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (id),
    KEY idx_civil_plot_cid (cid)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Verdienst-Kappen (ueberleben Neustarts, damit Kappen nicht durch Neustart zurueckgesetzt werden)
CREATE TABLE IF NOT EXISTS rm_civil_caps (
    cid           VARCHAR(64)  NOT NULL,
    bucket        VARCHAR(32)  NOT NULL,
    window_start  INT UNSIGNED NOT NULL,
    amount        INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (cid, bucket)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Auftragslog (Tageloehner, Botengaenge, Touren) fuer Auswertung und Audit
CREATE TABLE IF NOT EXISTS rm_civil_jobs_log (
    id            BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    cid           VARCHAR(64)  NOT NULL,
    kind          VARCHAR(24)  NOT NULL,
    ref           VARCHAR(48)  NOT NULL DEFAULT '',
    city          VARCHAR(32)  NOT NULL DEFAULT '',
    paid          INT UNSIGNED NOT NULL DEFAULT 0,
    status        VARCHAR(16)  NOT NULL DEFAULT 'done',
    created_at    INT UNSIGNED NOT NULL,
    PRIMARY KEY (id),
    KEY idx_civil_jobs_cid (cid, created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
