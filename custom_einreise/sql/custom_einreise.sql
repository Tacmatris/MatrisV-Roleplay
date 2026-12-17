-- Wird beim ersten Start automatisch angelegt (server/main.lua). Nur nötig, wenn dein DB-User keine CREATE-Rechte hat.
CREATE TABLE IF NOT EXISTS `custom_einreise` (
    `identifier` VARCHAR(80) NOT NULL,
    `status` VARCHAR(16) NOT NULL DEFAULT 'in_progress',
    `path` VARCHAR(16) DEFAULT NULL,
    `checkpoint` VARCHAR(32) NOT NULL DEFAULT 'start',
    `data` LONGTEXT DEFAULT NULL,
    `started_at` TIMESTAMP NULL DEFAULT CURRENT_TIMESTAMP,
    `updated_at` TIMESTAMP NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    `completed_at` TIMESTAMP NULL DEFAULT NULL,
    PRIMARY KEY (`identifier`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
