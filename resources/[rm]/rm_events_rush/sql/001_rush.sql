-- rm_events_rush :: Rausch-Ereignisse, Claims, Tagesgrenzen, Probieramt-Saettigung

CREATE TABLE IF NOT EXISTS `rm_rush_events` (
  `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `kind` VARCHAR(24) NOT NULL,
  `site` VARCHAR(32) NOT NULL,
  `pool_total` INT UNSIGNED NOT NULL,
  `pool_left` INT UNSIGNED NOT NULL,
  `starts_at` INT UNSIGNED NOT NULL,
  `ends_at` INT UNSIGNED NOT NULL,
  `status` ENUM('active','ended') NOT NULL DEFAULT 'active',
  `ended_reason` VARCHAR(24) NULL,
  `started_by` VARCHAR(64) NOT NULL DEFAULT 'planner',
  PRIMARY KEY (`id`),
  KEY `idx_status` (`status`),
  KEY `idx_site` (`site`, `status`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `rm_rush_claims` (
  `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `event_id` INT UNSIGNED NOT NULL,
  `cid` VARCHAR(64) NOT NULL,
  `name` VARCHAR(64) NOT NULL,
  `x` FLOAT NOT NULL,
  `y` FLOAT NOT NULL,
  `z` FLOAT NOT NULL,
  `radius` FLOAT NOT NULL,
  `fee` INT UNSIGNED NOT NULL DEFAULT 0,
  `yield_units` INT UNSIGNED NOT NULL DEFAULT 0,
  `created_at` INT UNSIGNED NOT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uq_event_cid` (`event_id`, `cid`),
  KEY `idx_event` (`event_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `rm_rush_daily` (
  `cid` VARCHAR(64) NOT NULL,
  `day` CHAR(10) NOT NULL,
  `units` INT UNSIGNED NOT NULL DEFAULT 0,
  `sold` INT UNSIGNED NOT NULL DEFAULT 0,
  PRIMARY KEY (`cid`, `day`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `rm_assay_market` (
  `item` VARCHAR(48) NOT NULL,
  `volume` DOUBLE NOT NULL DEFAULT 0,
  `updated_at` INT UNSIGNED NOT NULL,
  PRIMARY KEY (`item`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `rm_assay_sales` (
  `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `cid` VARCHAR(64) NOT NULL,
  `office` VARCHAR(32) NOT NULL,
  `item` VARCHAR(48) NOT NULL,
  `count` INT UNSIGNED NOT NULL,
  `gross` INT UNSIGNED NOT NULL,
  `tax` INT UNSIGNED NOT NULL DEFAULT 0,
  `created_at` INT UNSIGNED NOT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_cid` (`cid`, `created_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
