-- rm_photography :: Aufnahmen, Presseausweise, Zeitungsausgaben, Verkaeufe

CREATE TABLE IF NOT EXISTS `rm_photo_exposures` (
  `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `cid` VARCHAR(64) NOT NULL,
  `name` VARCHAR(64) NOT NULL,
  `kind` ENUM('field','portrait') NOT NULL DEFAULT 'field',
  `place` VARCHAR(64) NOT NULL,
  `region` VARCHAR(32) NOT NULL,
  `weather` VARCHAR(32) NOT NULL,
  `subjects` TEXT NOT NULL,
  `caption` VARCHAR(96) NOT NULL DEFAULT '',
  `restricted` VARCHAR(32) NULL,
  `x` FLOAT NOT NULL,
  `y` FLOAT NOT NULL,
  `z` FLOAT NOT NULL,
  `taken_at` INT UNSIGNED NOT NULL,
  `status` ENUM('exposed','developed') NOT NULL DEFAULT 'exposed',
  `developed_by` VARCHAR(64) NULL,
  `developed_at` INT UNSIGNED NULL,
  `photo_serial` VARCHAR(64) NULL,
  PRIMARY KEY (`id`),
  KEY `idx_cid` (`cid`),
  KEY `idx_status` (`status`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `rm_photo_passes` (
  `serial` VARCHAR(64) NOT NULL,
  `holder_cid` VARCHAR(64) NOT NULL,
  `holder_name` VARCHAR(64) NOT NULL,
  `role` VARCHAR(48) NOT NULL,
  `issued_by` VARCHAR(64) NOT NULL,
  `issued_at` INT UNSIGNED NOT NULL,
  `valid_until` INT UNSIGNED NOT NULL,
  `status` ENUM('valid','revoked') NOT NULL DEFAULT 'valid',
  PRIMARY KEY (`serial`),
  KEY `idx_holder` (`holder_cid`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `rm_news_editions` (
  `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `number` INT UNSIGNED NOT NULL,
  `headline` VARCHAR(96) NOT NULL,
  `subline` VARCHAR(160) NOT NULL DEFAULT '',
  `articles` MEDIUMTEXT NOT NULL,
  `photos` TEXT NOT NULL,
  `price` INT UNSIGNED NOT NULL,
  `published_by` VARCHAR(64) NOT NULL,
  `published_name` VARCHAR(64) NOT NULL,
  `created_at` INT UNSIGNED NOT NULL,
  `sold` INT UNSIGNED NOT NULL DEFAULT 0,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uq_number` (`number`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `rm_news_sales` (
  `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `edition_id` INT UNSIGNED NOT NULL,
  `cid` VARCHAR(64) NOT NULL,
  `stand` VARCHAR(32) NOT NULL,
  `price` INT UNSIGNED NOT NULL,
  `tax` INT UNSIGNED NOT NULL DEFAULT 0,
  `serial` VARCHAR(64) NOT NULL,
  `created_at` INT UNSIGNED NOT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_edition` (`edition_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
