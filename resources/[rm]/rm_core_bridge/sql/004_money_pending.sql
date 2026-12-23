-- rm_core_bridge :: 004_money_pending.sql
-- Vorgemerkte Gutschriften fuer Charaktere, die gerade nicht gespielt werden.
-- Grund: VORP laedt beim Betreten des Servers ALLE Charaktere eines Spielers in den Speicher
-- und speichert spaeter den gewaehlten Charakter aus diesem Speicher. Ein direktes
-- UPDATE auf characters ginge dabei verloren. Die Bridge bucht die Zeilen deshalb erst,
-- wenn der Charakter gewaehlt ist (Bridge.FlushPendingMoney), und schreibt dann das Ledger.

CREATE TABLE IF NOT EXISTS rm_money_pending (
    id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    cid         VARCHAR(64)  NOT NULL,
    currency    VARCHAR(16)  NOT NULL,
    amount      INT UNSIGNED NOT NULL,
    reason      VARCHAR(128) NOT NULL DEFAULT '',
    resource    VARCHAR(64)  NOT NULL DEFAULT '',
    created_at  INT UNSIGNED NOT NULL,
    PRIMARY KEY (id),
    KEY idx_pending_cid (cid),
    CONSTRAINT chk_pending_amount CHECK (amount > 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
