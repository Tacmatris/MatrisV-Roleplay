-- rm_hunting_tanning :: Migration 001
CREATE TABLE IF NOT EXISTS `rm_hunt_xp` (
    `cid` VARCHAR(64) NOT NULL,
    `xp` INT NOT NULL DEFAULT 0,
    `skins` INT NOT NULL DEFAULT 0,
    `poached` INT NOT NULL DEFAULT 0,
    PRIMARY KEY (`cid`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `rm_hunt_quota` (
    `cid` VARCHAR(64) NOT NULL,
    `day` CHAR(8) NOT NULL,
    `animal` VARCHAR(32) NOT NULL,
    `n` INT NOT NULL DEFAULT 0,
    PRIMARY KEY (`cid`, `day`, `animal`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `rm_hunt_traps` (
    `id` INT NOT NULL AUTO_INCREMENT,
    `cid` VARCHAR(64) NOT NULL,
    `kind` VARCHAR(16) NOT NULL,
    `x` FLOAT NOT NULL,
    `y` FLOAT NOT NULL,
    `z` FLOAT NOT NULL,
    `heading` FLOAT NOT NULL DEFAULT 0,
    `bait` VARCHAR(48) NULL,
    `placed_at` INT UNSIGNED NOT NULL,
    `ready_at` INT UNSIGNED NULL,
    PRIMARY KEY (`id`),
    KEY `idx_cid` (`cid`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `rm_hunt_tannery` (
    `id` INT NOT NULL AUTO_INCREMENT,
    `station` VARCHAR(32) NOT NULL,
    `cid` VARCHAR(64) NOT NULL,
    `pelt` VARCHAR(48) NOT NULL,
    `tier` VARCHAR(12) NOT NULL,
    `count` INT NOT NULL,
    `leather` INT NOT NULL,
    `quality` VARCHAR(12) NOT NULL,
    `poached` TINYINT(1) NOT NULL DEFAULT 0,
    `status` ENUM('curing','collected') NOT NULL DEFAULT 'curing',
    `created_at` INT UNSIGNED NOT NULL,
    `ready_at` INT UNSIGNED NOT NULL,
    PRIMARY KEY (`id`),
    KEY `idx_station_status` (`station`, `status`),
    KEY `idx_cid` (`cid`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `rm_hunt_market` (
    `trader` VARCHAR(32) NOT NULL,
    `good` VARCHAR(48) NOT NULL,
    `units` DOUBLE NOT NULL DEFAULT 0,
    `updated_at` INT UNSIGNED NOT NULL,
    PRIMARY KEY (`trader`, `good`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `rm_hunt_daily` (
    `cid` VARCHAR(64) NOT NULL,
    `day` CHAR(8) NOT NULL,
    `kind` VARCHAR(8) NOT NULL,
    `sold` INT NOT NULL DEFAULT 0,
    PRIMARY KEY (`cid`, `day`, `kind`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
