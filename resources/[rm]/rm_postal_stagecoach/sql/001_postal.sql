-- rm_postal_stagecoach :: Postfaecher und Post (Briefe, Pakete, Telegramme)

CREATE TABLE IF NOT EXISTS rm_post_boxes (
    cid             VARCHAR(64)      NOT NULL,
    code            VARCHAR(12)      NOT NULL,
    office          VARCHAR(32)      NOT NULL,
    name            VARCHAR(64)      NOT NULL DEFAULT '',
    created_at      INT UNSIGNED     NOT NULL,
    moved_at        INT UNSIGNED     NOT NULL DEFAULT 0,
    PRIMARY KEY (cid),
    UNIQUE KEY uq_code (code)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_post_mail (
    id              INT UNSIGNED     NOT NULL AUTO_INCREMENT,
    kind            VARCHAR(10)      NOT NULL,
    mail_key        VARCHAR(16)      NOT NULL,
    from_cid        VARCHAR(64)      NOT NULL,
    from_name       VARCHAR(64)      NOT NULL DEFAULT '',
    from_box        VARCHAR(12)      NOT NULL DEFAULT '',
    to_box          VARCHAR(12)      NOT NULL,
    to_cid          VARCHAR(64)      NOT NULL,
    from_office     VARCHAR(32)      NOT NULL,
    to_office       VARCHAR(32)      NOT NULL,
    subject         VARCHAR(80)      NOT NULL DEFAULT '',
    body            TEXT             NOT NULL,
    items           LONGTEXT         NULL,
    weight          INT UNSIGNED     NOT NULL DEFAULT 0,
    fee             INT UNSIGNED     NOT NULL DEFAULT 0,
    courier         TINYINT UNSIGNED NOT NULL DEFAULT 0,
    status          VARCHAR(12)      NOT NULL,
    carrier_cid     VARCHAR(64)      NOT NULL DEFAULT '',
    carrier_at      INT UNSIGNED     NOT NULL DEFAULT 0,
    eta             INT UNSIGNED     NOT NULL DEFAULT 0,
    created_at      INT UNSIGNED     NOT NULL,
    updated_at      INT UNSIGNED     NOT NULL,
    PRIMARY KEY (id),
    KEY idx_to (to_cid, status),
    KEY idx_status (status, eta),
    KEY idx_from_office (from_office, status),
    KEY idx_carrier (carrier_cid, status),
    KEY idx_box (to_box, kind, created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
