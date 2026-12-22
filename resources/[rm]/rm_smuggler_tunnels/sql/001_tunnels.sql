-- rm_smuggler_tunnels :: Tunnel, Durchgaenge, Schmuggelfahrten

CREATE TABLE IF NOT EXISTS rm_tunnels (
    id             VARCHAR(48)  NOT NULL,
    owner_job      VARCHAR(64)  NOT NULL DEFAULT '',
    status         ENUM('hidden','discovered','sealed','collapsed') NOT NULL DEFAULT 'collapsed',
    `condition`    TINYINT UNSIGNED NOT NULL DEFAULT 0,
    key_gen        INT UNSIGNED NOT NULL DEFAULT 0,
    discovered_by  VARCHAR(64)  NOT NULL DEFAULT '',
    discovered_at  INT UNSIGNED NOT NULL DEFAULT 0,
    sealed_at      INT UNSIGNED NOT NULL DEFAULT 0,
    repaired_at    INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_tunnel_log (
    id             BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    tunnel         VARCHAR(48)  NOT NULL,
    kind           VARCHAR(16)  NOT NULL,
    cid            VARCHAR(64)  NOT NULL DEFAULT '',
    job            VARCHAR(64)  NOT NULL DEFAULT '',
    created_at     INT UNSIGNED NOT NULL,
    PRIMARY KEY (id),
    KEY idx_tunnel_log (tunnel, kind, created_at),
    KEY idx_tunnel_log_cid (cid, created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_tunnel_runs (
    id             BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    cid            VARCHAR(64)  NOT NULL,
    job            VARCHAR(64)  NOT NULL DEFAULT '',
    supplier       VARCHAR(32)  NOT NULL,
    crates         TINYINT UNSIGNED NOT NULL,
    status         ENUM('open','sold','expired') NOT NULL DEFAULT 'open',
    used_tunnel    TINYINT(1)   NOT NULL DEFAULT 0,
    payout         INT UNSIGNED NOT NULL DEFAULT 0,
    started_at     INT UNSIGNED NOT NULL,
    PRIMARY KEY (id),
    KEY idx_tunnel_run (cid, status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
