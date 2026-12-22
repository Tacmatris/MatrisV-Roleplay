-- rm_archives :: Tagebuecher, Seiten, Buecher, Register, Hinterlegungen
CREATE TABLE IF NOT EXISTS rm_archive_journals (
    id              INT UNSIGNED NOT NULL AUTO_INCREMENT,
    owner_cid       VARCHAR(64)  NOT NULL,
    owner_name      VARCHAR(64)  NOT NULL,
    title           VARCHAR(64)  NOT NULL DEFAULT 'Tagebuch',
    sealed          TINYINT(1)   NOT NULL DEFAULT 0,
    pages           SMALLINT UNSIGNED NOT NULL DEFAULT 0,
    created_at      INT UNSIGNED NOT NULL,
    updated_at      INT UNSIGNED NOT NULL,
    PRIMARY KEY (id),
    KEY idx_owner (owner_cid)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_archive_pages (
    journal_id      INT UNSIGNED NOT NULL,
    page            SMALLINT UNSIGNED NOT NULL,
    text            TEXT         NOT NULL,
    updated_at      INT UNSIGNED NOT NULL,
    PRIMARY KEY (journal_id, page)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_archive_books (
    id              INT UNSIGNED NOT NULL AUTO_INCREMENT,
    journal_id      INT UNSIGNED NOT NULL,
    author_cid      VARCHAR(64)  NOT NULL,
    author          VARCHAR(64)  NOT NULL,
    title           VARCHAR(64)  NOT NULL,
    pages           LONGTEXT     NOT NULL,
    copies          INT UNSIGNED NOT NULL DEFAULT 0,
    library         TINYINT(1)   NOT NULL DEFAULT 0,
    archive         VARCHAR(48)  NOT NULL DEFAULT '',
    created_at      INT UNSIGNED NOT NULL,
    PRIMARY KEY (id),
    KEY idx_author (author_cid, created_at),
    KEY idx_library (library, created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_archive_records (
    id              INT UNSIGNED NOT NULL AUTO_INCREMENT,
    category        ENUM('chronicle','protocol','record','sealed') NOT NULL,
    city            VARCHAR(32)  NOT NULL DEFAULT 'state',
    title           VARCHAR(96)  NOT NULL,
    body            TEXT         NOT NULL,
    author          VARCHAR(64)  NOT NULL DEFAULT '',
    author_cid      VARCHAR(64)  NOT NULL DEFAULT '',
    source          VARCHAR(48)  NOT NULL DEFAULT '',
    ref             VARCHAR(96)  NULL,
    created_at      INT UNSIGNED NOT NULL,
    PRIMARY KEY (id),
    UNIQUE KEY uq_ref (ref),
    KEY idx_cat (category, city, created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS rm_archive_deposits (
    id              INT UNSIGNED NOT NULL AUTO_INCREMENT,
    cid             VARCHAR(64)  NOT NULL,
    archive         VARCHAR(48)  NOT NULL,
    item            VARCHAR(64)  NOT NULL,
    metadata        LONGTEXT     NULL,
    label           VARCHAR(96)  NOT NULL DEFAULT '',
    serial          VARCHAR(24)  NOT NULL DEFAULT '',
    status          ENUM('stored','returned') NOT NULL DEFAULT 'stored',
    created_at      INT UNSIGNED NOT NULL,
    returned_at     INT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (id),
    KEY idx_cid (cid, status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
