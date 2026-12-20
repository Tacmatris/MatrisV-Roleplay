-- rm_core_bridge :: 002_documents.sql
-- Register fuer signierte Dokumente (Rezepte, Quittungen, Bescheide, Atteste ...).
-- Das Dokument selbst liegt als Item mit Metadaten in ox_inventory; dieses Register erlaubt
-- Widerruf, Einloese-Status (Anti-Dupe) und spaetere Archivierung (rm_archives).

CREATE TABLE IF NOT EXISTS rm_documents (
    serial       VARCHAR(24)  NOT NULL,
    item         VARCHAR(64)  NOT NULL,
    doc_type     VARCHAR(32)  NOT NULL,
    holder_cid   VARCHAR(64)  NOT NULL DEFAULT '',
    issuer_cid   VARCHAR(64)  NOT NULL DEFAULT '',
    issuer_job   VARCHAR(64)  NOT NULL DEFAULT '',
    resource     VARCHAR(64)  NOT NULL DEFAULT '',
    data         LONGTEXT     NULL,
    status       ENUM('valid','redeemed','revoked') NOT NULL DEFAULT 'valid',
    status_note  VARCHAR(128) NOT NULL DEFAULT '',
    issued_at    INT UNSIGNED NOT NULL,
    valid_until  INT UNSIGNED NOT NULL DEFAULT 0,
    updated_at   TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (serial),
    KEY idx_doc_holder (holder_cid, doc_type),
    KEY idx_doc_issuer (issuer_cid),
    KEY idx_doc_type_status (doc_type, status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
