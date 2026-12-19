-- rm_job_creator :: 001_job_creator.sql
-- Single Source of Truth fuer Berufe, Raenge, Rechte (KOENNEN/DUERFEN) und Pflichten (SOLLEN).

CREATE TABLE IF NOT EXISTS rm_job_departments (
    dept_key     VARCHAR(48)  NOT NULL,
    label        VARCHAR(80)  NOT NULL,
    parent_key   VARCHAR(48)  NULL,
    head_job     VARCHAR(48)  NULL,
    description  VARCHAR(255) NULL,
    PRIMARY KEY (dept_key)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_jobs (
    job_key        VARCHAR(48)  NOT NULL,
    label          VARCHAR(80)  NOT NULL,
    faction        VARCHAR(24)  NOT NULL DEFAULT 'civil',
    department     VARCHAR(48)  NULL,
    description    VARCHAR(500) NULL,
    whitelisted    TINYINT(1)   NOT NULL DEFAULT 1,
    max_members    INT          NOT NULL DEFAULT 0,
    probation_days INT          NOT NULL DEFAULT 0,
    notice_days    INT          NOT NULL DEFAULT 0,
    default_grade  INT          NOT NULL DEFAULT 0,
    active         TINYINT(1)   NOT NULL DEFAULT 1,
    version        INT          NOT NULL DEFAULT 1,
    settings       LONGTEXT     NULL,
    updated_by     VARCHAR(64)  NULL,
    created_at     TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at     TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (job_key),
    KEY idx_jobs_faction (faction),
    KEY idx_jobs_dept (department)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_job_grades (
    job_key     VARCHAR(48)  NOT NULL,
    grade       INT          NOT NULL,
    label       VARCHAR(80)  NOT NULL,
    salary      BIGINT       NOT NULL DEFAULT 0,
    is_boss     TINYINT(1)   NOT NULL DEFAULT 0,
    caps        LONGTEXT     NULL,
    PRIMARY KEY (job_key, grade),
    CONSTRAINT fk_grades_job FOREIGN KEY (job_key) REFERENCES rm_jobs (job_key) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_job_pools (
    id          INT UNSIGNED NOT NULL AUTO_INCREMENT,
    job_key     VARCHAR(48)  NOT NULL,
    pool_type   VARCHAR(16)  NOT NULL,
    model       VARCHAR(64)  NOT NULL,
    label       VARCHAR(80)  NOT NULL,
    min_grade   INT          NOT NULL DEFAULT 0,
    max_out     INT          NOT NULL DEFAULT 1,
    PRIMARY KEY (id),
    KEY idx_pools_job (job_key),
    CONSTRAINT fk_pools_job FOREIGN KEY (job_key) REFERENCES rm_jobs (job_key) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_job_versions (
    job_key     VARCHAR(48)  NOT NULL,
    version     INT          NOT NULL,
    snapshot    LONGTEXT     NOT NULL,
    changed_by  VARCHAR(64)  NULL,
    comment     VARCHAR(255) NULL,
    created_at  TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (job_key, version)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_job_members (
    cid             VARCHAR(64)  NOT NULL,
    job_key         VARCHAR(48)  NOT NULL,
    grade           INT          NOT NULL DEFAULT 0,
    status          VARCHAR(16)  NOT NULL DEFAULT 'active',
    char_name       VARCHAR(80)  NULL,
    hired_at        TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    hired_by        VARCHAR(64)  NULL,
    probation_until TIMESTAMP    NULL DEFAULT NULL,
    notice_until    TIMESTAMP    NULL DEFAULT NULL,
    mentor_cid      VARCHAR(64)  NULL,
    grade_since     TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    is_primary      TINYINT(1)   NOT NULL DEFAULT 0,
    PRIMARY KEY (cid, job_key),
    KEY idx_members_job (job_key, status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_job_duty_log (
    id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    cid         VARCHAR(64)  NOT NULL,
    job_key     VARCHAR(48)  NOT NULL,
    state       VARCHAR(16)  NOT NULL,
    started_at  TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    ended_at    TIMESTAMP    NULL DEFAULT NULL,
    minutes     INT          NOT NULL DEFAULT 0,
    PRIMARY KEY (id),
    KEY idx_duty_job (job_key, started_at),
    KEY idx_duty_cid (cid, started_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_job_accounts (
    job_key     VARCHAR(48)  NOT NULL,
    balance     BIGINT       NOT NULL DEFAULT 0,
    seq         BIGINT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (job_key)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_job_ledger (
    id            BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    job_key       VARCHAR(48)  NOT NULL,
    delta         BIGINT       NOT NULL,
    balance_after BIGINT       NOT NULL,
    reason        VARCHAR(128) NOT NULL,
    actor_cid     VARCHAR(64)  NOT NULL DEFAULT '',
    resource      VARCHAR(64)  NOT NULL DEFAULT '',
    created_at    TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_jledger_job (job_key, created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_job_delegations (
    id          INT UNSIGNED NOT NULL AUTO_INCREMENT,
    job_key     VARCHAR(48)  NOT NULL,
    from_cid    VARCHAR(64)  NOT NULL,
    to_cid      VARCHAR(64)  NOT NULL,
    capability  VARCHAR(64)  NOT NULL,
    params      LONGTEXT     NULL,
    expires_at  TIMESTAMP    NOT NULL,
    revoked     TINYINT(1)   NOT NULL DEFAULT 0,
    created_at  TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_deleg_to (to_cid, revoked, expires_at),
    KEY idx_deleg_from (from_cid, revoked)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_job_signoffs (
    id            VARCHAR(32)  NOT NULL,
    job_key       VARCHAR(48)  NOT NULL,
    capability    VARCHAR(64)  NOT NULL,
    requester_cid VARCHAR(64)  NOT NULL,
    payload       LONGTEXT     NULL,
    status        VARCHAR(16)  NOT NULL DEFAULT 'pending',
    approvals     LONGTEXT     NULL,
    decided_by    VARCHAR(64)  NULL,
    reason        VARCHAR(255) NULL,
    created_at    TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    decided_at    TIMESTAMP    NULL DEFAULT NULL,
    PRIMARY KEY (id),
    KEY idx_signoff_job (job_key, status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_job_cap_usage (
    cid         VARCHAR(64)  NOT NULL,
    capability  VARCHAR(64)  NOT NULL,
    window_key  VARCHAR(24)  NOT NULL,
    uses        INT          NOT NULL DEFAULT 0,
    PRIMARY KEY (cid, capability, window_key)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_job_audit_flags (
    id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    cid         VARCHAR(64)  NOT NULL,
    job_key     VARCHAR(48)  NOT NULL,
    flag        VARCHAR(48)  NOT NULL,
    details     LONGTEXT     NULL,
    severity    TINYINT      NOT NULL DEFAULT 1,
    resolved    TINYINT(1)   NOT NULL DEFAULT 0,
    resolved_by VARCHAR(64)  NULL,
    created_at  TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_flags_job (job_key, resolved),
    KEY idx_flags_cid (cid, resolved)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_job_contracts (
    id          INT UNSIGNED NOT NULL AUTO_INCREMENT,
    job_key     VARCHAR(48)  NOT NULL,
    client_job  VARCHAR(48)  NULL,
    title       VARCHAR(120) NOT NULL,
    item        VARCHAR(64)  NOT NULL,
    quantity    INT          NOT NULL,
    delivered   INT          NOT NULL DEFAULT 0,
    reward      BIGINT       NOT NULL DEFAULT 0,
    penalty     BIGINT       NOT NULL DEFAULT 0,
    due_at      TIMESTAMP    NOT NULL,
    status      VARCHAR(16)  NOT NULL DEFAULT 'open',
    created_by  VARCHAR(64)  NULL,
    created_at  TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_contracts_job (job_key, status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_job_zones (
    zone_key    VARCHAR(48)  NOT NULL,
    label       VARCHAR(80)  NOT NULL,
    ztype       VARCHAR(16)  NOT NULL DEFAULT 'circle',
    data        LONGTEXT     NOT NULL,
    PRIMARY KEY (zone_key)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_job_matrix (
    job_a       VARCHAR(48)  NOT NULL,
    job_b       VARCHAR(48)  NOT NULL,
    rule        VARCHAR(16)  NOT NULL,
    PRIMARY KEY (job_a, job_b)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_job_activity_rules (
    activity_key   VARCHAR(48)  NOT NULL,
    label          VARCHAR(80)  NOT NULL,
    required_type  VARCHAR(16)  NOT NULL DEFAULT 'faction',
    required_value VARCHAR(48)  NOT NULL,
    min_on_duty    INT          NOT NULL DEFAULT 0,
    ratio          DECIMAL(6,2) NOT NULL DEFAULT 0,
    active         TINYINT(1)   NOT NULL DEFAULT 1,
    PRIMARY KEY (activity_key)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_job_kv (
    k           VARCHAR(64)  NOT NULL,
    v           LONGTEXT     NULL,
    PRIMARY KEY (k)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
