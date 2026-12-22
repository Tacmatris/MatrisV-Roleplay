-- rm_immersion :: Migration 001
CREATE TABLE IF NOT EXISTS `rm_immersion_known` (
    `id` INT NOT NULL AUTO_INCREMENT,
    `knower_cid` VARCHAR(64) NOT NULL,
    `known_cid` VARCHAR(64) NOT NULL,
    `name` VARCHAR(64) NOT NULL,
    `updated_at` INT UNSIGNED NOT NULL,
    PRIMARY KEY (`id`),
    UNIQUE KEY `uq_pair` (`knower_cid`, `known_cid`),
    KEY `idx_knower` (`knower_cid`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `rm_immersion_profile` (
    `cid` VARCHAR(64) NOT NULL,
    `description` TEXT NULL,
    `hygiene` FLOAT NOT NULL DEFAULT 80,
    `cold` FLOAT NOT NULL DEFAULT 0,
    `soap_at` INT UNSIGNED NOT NULL DEFAULT 0,
    `updated_at` INT UNSIGNED NOT NULL,
    PRIMARY KEY (`cid`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
