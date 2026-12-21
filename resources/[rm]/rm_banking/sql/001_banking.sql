-- rm_banking :: 001_banking.sql
-- Alle Betraege in Cent (BIGINT). Salden duerfen nie negativ werden (CHECK + bedingte UPDATEs).

CREATE TABLE IF NOT EXISTS rm_bank_accounts (
    id             INT UNSIGNED NOT NULL AUTO_INCREMENT,
    number         VARCHAR(16)  NOT NULL,
    kind           VARCHAR(16)  NOT NULL DEFAULT 'personal',   -- personal | shared
    owner_cid      VARCHAR(64)  NOT NULL,
    personal_owner VARCHAR(64)  NULL DEFAULT NULL,              -- nur bei Girokonten gesetzt (eines je Charakter)
    label          VARCHAR(48)  NOT NULL,
    balance        BIGINT       NOT NULL DEFAULT 0,
    frozen         TINYINT(1)   NOT NULL DEFAULT 0,
    frozen_reason  VARCHAR(128) NOT NULL DEFAULT '',
    home_bank      VARCHAR(32)  NOT NULL DEFAULT '',
    salary_to_bank TINYINT(1)   NOT NULL DEFAULT 1,
    closed         TINYINT(1)   NOT NULL DEFAULT 0,
    created_at     TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    UNIQUE KEY uq_bank_number (number),
    UNIQUE KEY uq_bank_personal (personal_owner),
    KEY idx_bank_owner (owner_cid, kind),
    CONSTRAINT chk_bank_balance CHECK (balance >= 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_bank_members (
    account_id   INT UNSIGNED NOT NULL,
    cid          VARCHAR(64)  NOT NULL,
    role         VARCHAR(16)  NOT NULL DEFAULT 'member',        -- owner | member
    can_withdraw TINYINT(1)   NOT NULL DEFAULT 0,
    added_at     TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (account_id, cid),
    KEY idx_bank_member_cid (cid)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_bank_tx (
    id            BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    account_id    INT UNSIGNED NOT NULL,
    delta         BIGINT       NOT NULL,
    balance_after BIGINT       NOT NULL,
    kind          VARCHAR(24)  NOT NULL,
    memo          VARCHAR(128) NOT NULL DEFAULT '',
    counterparty  VARCHAR(32)  NOT NULL DEFAULT '',
    actor_cid     VARCHAR(64)  NOT NULL DEFAULT '',
    created_at    TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_bank_tx_acc (account_id, id),
    KEY idx_bank_tx_actor (actor_cid, kind, created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_bank_reserve (
    id         VARCHAR(16)  NOT NULL,
    balance    BIGINT       NOT NULL DEFAULT 0,
    updated_at TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    CONSTRAINT chk_bank_reserve CHECK (balance >= 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_bank_reserve_tx (
    id            BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    delta         BIGINT       NOT NULL,
    balance_after BIGINT       NOT NULL,
    reason        VARCHAR(128) NOT NULL,
    resource      VARCHAR(64)  NOT NULL DEFAULT '',
    created_at    TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_bank_scores (
    cid          VARCHAR(64)  NOT NULL,
    score        INT          NOT NULL DEFAULT 50,
    loans_repaid INT          NOT NULL DEFAULT 0,
    defaults     INT          NOT NULL DEFAULT 0,
    updated_at   TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (cid)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_bank_loans (
    id             INT UNSIGNED NOT NULL AUTO_INCREMENT,
    cid            VARCHAR(64)  NOT NULL,
    applicant      VARCHAR(64)  NOT NULL DEFAULT '',
    license        VARCHAR(64)  NOT NULL DEFAULT '',
    account_id     INT UNSIGNED NOT NULL,
    bank           VARCHAR(32)  NOT NULL,
    product        VARCHAR(24)  NOT NULL,
    principal      BIGINT       NOT NULL,
    weeks          INT          NOT NULL,
    rate_bp        INT          NOT NULL,
    total_due      BIGINT       NOT NULL,
    installment    BIGINT       NOT NULL,
    paid           BIGINT       NOT NULL DEFAULT 0,
    late_fees      BIGINT       NOT NULL DEFAULT 0,
    missed         INT          NOT NULL DEFAULT 0,
    status         VARCHAR(16)  NOT NULL DEFAULT 'pending',     -- pending | active | repaid | default | rejected | cancelled
    purpose        VARCHAR(128) NOT NULL DEFAULT '',
    decision_note  VARCHAR(128) NOT NULL DEFAULT '',
    approver_cid   VARCHAR(64)  NOT NULL DEFAULT '',
    contract_serial VARCHAR(24) NOT NULL DEFAULT '',
    created_at     TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    approved_at    INT UNSIGNED NOT NULL DEFAULT 0,
    next_due       INT UNSIGNED NOT NULL DEFAULT 0,
    closed_at      INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (id),
    KEY idx_bank_loans_cid (cid, status),
    KEY idx_bank_loans_due (status, next_due),
    CONSTRAINT chk_bank_loan_paid CHECK (paid >= 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_bank_boxes (
    id          INT UNSIGNED NOT NULL AUTO_INCREMENT,
    bank        VARCHAR(32)  NOT NULL,
    cid         VARCHAR(64)  NOT NULL,
    paid_until  INT UNSIGNED NOT NULL DEFAULT 0,
    status      VARCHAR(16)  NOT NULL DEFAULT 'active',          -- active | closed
    created_at  TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    UNIQUE KEY uq_bank_box (bank, cid)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_bank_cheques (
    serial      VARCHAR(24)  NOT NULL,
    account_id  INT UNSIGNED NOT NULL,
    amount      BIGINT       NOT NULL,
    issuer_cid  VARCHAR(64)  NOT NULL,
    payee_cid   VARCHAR(64)  NOT NULL DEFAULT '',
    payee_name  VARCHAR(64)  NOT NULL DEFAULT '',
    status      VARCHAR(16)  NOT NULL DEFAULT 'open',            -- open | paid | cancelled
    paid_to     VARCHAR(64)  NOT NULL DEFAULT '',
    created_at  TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    valid_until INT UNSIGNED NOT NULL DEFAULT 0,
    settled_at  INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (serial),
    KEY idx_bank_cheque_issuer (issuer_cid, status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_bank_kv (
    k          VARCHAR(64)  NOT NULL,
    v          VARCHAR(255) NOT NULL,
    updated_at TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (k)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
