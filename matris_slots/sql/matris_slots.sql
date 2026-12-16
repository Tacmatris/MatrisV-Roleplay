-- Wird beim Start automatisch angelegt (server/db.lua). Nur zur Dokumentation.

CREATE TABLE IF NOT EXISTS `matris_slots_players` (
    `identifier`    VARCHAR(64)  NOT NULL,           -- license-Hash ohne "license:"
    `purchased`     TINYINT UNSIGNED NOT NULL DEFAULT 0,
    `grandfathered` TINYINT UNSIGNED NOT NULL DEFAULT 0, -- Bestandsschutz: Slots, die der Spieler vor Einfuehrung schon belegt hatte
    `vip_tier`      VARCHAR(16)  NULL DEFAULT NULL,
    `vip_expires`   INT UNSIGNED NULL DEFAULT NULL,    -- Unix-Zeit
    `updated_at`    TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (`identifier`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `matris_slots_codes` (
    `transaction_id` VARCHAR(64) NOT NULL,
    `slots`          TINYINT UNSIGNED NOT NULL DEFAULT 1,
    `created_at`     TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    `redeemed_by`    VARCHAR(64) NULL DEFAULT NULL,
    `redeemed_slots` TINYINT UNSIGNED NOT NULL DEFAULT 0,
    `redeemed_at`    TIMESTAMP NULL DEFAULT NULL,
    `revoked`        TINYINT(1) NOT NULL DEFAULT 0,
    PRIMARY KEY (`transaction_id`),
    KEY `idx_redeemed_by` (`redeemed_by`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `matris_slots_meta` (
    `k` VARCHAR(32) NOT NULL,
    `v` VARCHAR(64) NOT NULL,
    PRIMARY KEY (`k`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
