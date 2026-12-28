-- Tabellen der Apps. server/schema.lua legt sie beim Start selbst an.

CREATE TABLE IF NOT EXISTS `matrisv_tablet_mailboxes` (
  `owner` VARCHAR(60) NOT NULL,
  `address` VARCHAR(90) NOT NULL,
  PRIMARY KEY (`owner`),
  UNIQUE KEY `address` (`address`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `matrisv_tablet_mails` (
  `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `owner` VARCHAR(60) NOT NULL,
  `box` VARCHAR(8) NOT NULL,
  `sender` VARCHAR(100) NOT NULL,
  `address` VARCHAR(90) NOT NULL,
  `receiver` VARCHAR(90) NOT NULL,
  `subject` VARCHAR(120) NOT NULL,
  `body` TEXT NOT NULL,
  `files` MEDIUMTEXT DEFAULT NULL,
  `date` BIGINT NOT NULL,
  `seen` TINYINT UNSIGNED NOT NULL DEFAULT 0,
  PRIMARY KEY (`id`),
  KEY `owner` (`owner`, `date`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `matrisv_tablet_calendar` (
  `owner` VARCHAR(60) NOT NULL,
  `id` VARCHAR(32) NOT NULL,
  `job` VARCHAR(50) DEFAULT NULL,
  `title` VARCHAR(80) NOT NULL,
  `date` BIGINT NOT NULL,
  `len` INT NOT NULL,
  `place` VARCHAR(80) NOT NULL,
  `color` VARCHAR(9) NOT NULL,
  `remind` INT NOT NULL,
  PRIMARY KEY (`owner`, `id`),
  KEY `job` (`job`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Fotos liegen als JPEG in der Datenbank, andere Tabellen verweisen über die Nummer darauf
CREATE TABLE IF NOT EXISTS `matrisv_tablet_images` (
  `id` CHAR(24) NOT NULL,
  `owner` VARCHAR(60) NOT NULL,
  `data` MEDIUMTEXT NOT NULL,
  `created` BIGINT NOT NULL,
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `matrisv_tablet_photos` (
  `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `owner` VARCHAR(60) NOT NULL,
  `name` VARCHAR(80) NOT NULL,
  `album` VARCHAR(30) NOT NULL,
  `img` CHAR(24) NOT NULL,
  `date` BIGINT NOT NULL,
  PRIMARY KEY (`id`),
  KEY `owner` (`owner`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `matrisv_tablet_files` (
  `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `owner` VARCHAR(60) NOT NULL,
  `name` VARCHAR(100) NOT NULL,
  `kind` VARCHAR(8) NOT NULL,
  `folder` VARCHAR(20) NOT NULL,
  `body` TEXT DEFAULT NULL,
  `url` VARCHAR(400) DEFAULT NULL,
  `img` CHAR(24) DEFAULT NULL,
  `date` BIGINT NOT NULL,
  PRIMARY KEY (`id`),
  KEY `owner` (`owner`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `matrisv_tablet_tx` (
  `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `owner` VARCHAR(60) NOT NULL,
  `label` VARCHAR(120) NOT NULL,
  `cat` VARCHAR(16) NOT NULL,
  `amount` INT NOT NULL,
  `date` BIGINT NOT NULL,
  PRIMARY KEY (`id`),
  KEY `owner` (`owner`, `date`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `matrisv_tablet_budgets` (
  `owner` VARCHAR(60) NOT NULL,
  `cat` VARCHAR(16) NOT NULL,
  `amount` INT NOT NULL,
  PRIMARY KEY (`owner`, `cat`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `matrisv_tablet_loans` (
  `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `owner` VARCHAR(60) NOT NULL,
  `total` INT NOT NULL,
  `open` INT NOT NULL,
  `instalment` INT NOT NULL,
  `due` BIGINT NOT NULL,
  PRIMARY KEY (`id`),
  KEY `owner` (`owner`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `matrisv_tablet_transfers` (
  `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `sender` VARCHAR(60) NOT NULL,
  `receiver` VARCHAR(60) NOT NULL,
  `amount` INT NOT NULL,
  `reason` VARCHAR(80) NOT NULL,
  `date` BIGINT NOT NULL,
  PRIMARY KEY (`id`),
  KEY `sender` (`sender`, `date`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `matrisv_tablet_fines` (
  `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `owner` VARCHAR(60) NOT NULL,
  `plate` VARCHAR(12) NOT NULL,
  `speed` INT NOT NULL,
  `allowed` INT NOT NULL,
  `place` VARCHAR(80) NOT NULL,
  `amount` INT NOT NULL,
  `date` BIGINT NOT NULL,
  `state` VARCHAR(10) NOT NULL DEFAULT 'open',
  `objection` VARCHAR(500) DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `owner` (`owner`),
  KEY `state` (`state`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `matrisv_tablet_tolls` (
  `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `owner` VARCHAR(60) NOT NULL,
  `road` VARCHAR(80) NOT NULL,
  `amount` INT NOT NULL,
  `date` BIGINT NOT NULL,
  PRIMARY KEY (`id`),
  KEY `owner` (`owner`, `date`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `matrisv_tablet_company_log` (
  `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `job` VARCHAR(50) NOT NULL,
  `who` VARCHAR(100) NOT NULL,
  `what` VARCHAR(160) NOT NULL,
  `amount` INT NOT NULL,
  `date` BIGINT NOT NULL,
  PRIMARY KEY (`id`),
  KEY `job` (`job`, `date`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `matrisv_tablet_duty` (
  `owner` VARCHAR(60) NOT NULL,
  `job` VARCHAR(50) NOT NULL,
  `week` INT NOT NULL,
  `minutes` INT NOT NULL,
  PRIMARY KEY (`owner`, `job`, `week`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `matrisv_tablet_records` (
  `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `subject` VARCHAR(60) NOT NULL,
  `kind` VARCHAR(20) NOT NULL,
  `what` VARCHAR(160) NOT NULL,
  `info` VARCHAR(500) NOT NULL DEFAULT '',
  `author` VARCHAR(100) NOT NULL,
  `file` MEDIUMTEXT DEFAULT NULL,
  `date` BIGINT NOT NULL,
  PRIMARY KEY (`id`),
  KEY `subject` (`subject`, `kind`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `matrisv_tablet_medical` (
  `owner` VARCHAR(60) NOT NULL,
  `blood` VARCHAR(4) NOT NULL,
  `allergy` VARCHAR(120) NOT NULL,
  PRIMARY KEY (`owner`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `matrisv_tablet_wanted` (
  `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `name` VARCHAR(100) NOT NULL,
  `crime` VARCHAR(200) NOT NULL,
  `danger` VARCHAR(8) NOT NULL,
  `reward` INT NOT NULL,
  `seen` VARCHAR(120) NOT NULL,
  `author` VARCHAR(100) NOT NULL,
  `date` BIGINT NOT NULL,
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `matrisv_tablet_quotes` (
  `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `job` VARCHAR(50) NOT NULL,
  `label` VARCHAR(100) NOT NULL,
  `owner` VARCHAR(60) NOT NULL,
  `customer` VARCHAR(100) NOT NULL,
  `plate` VARCHAR(12) NOT NULL,
  `items` TEXT NOT NULL,
  `amount` INT NOT NULL,
  `state` VARCHAR(12) NOT NULL,
  `date` BIGINT NOT NULL,
  PRIMARY KEY (`id`),
  KEY `job` (`job`),
  KEY `owner` (`owner`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `matrisv_tablet_stock` (
  `job` VARCHAR(50) NOT NULL,
  `item` VARCHAR(50) NOT NULL,
  `qty` INT NOT NULL,
  PRIMARY KEY (`job`, `item`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `matrisv_tablet_orders` (
  `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `job` VARCHAR(50) NOT NULL,
  `item` VARCHAR(50) NOT NULL,
  `qty` INT NOT NULL,
  `date` BIGINT NOT NULL,
  `due` BIGINT NOT NULL,
  `done` TINYINT UNSIGNED NOT NULL DEFAULT 0,
  PRIMARY KEY (`id`),
  KEY `job` (`job`),
  KEY `done` (`done`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `matrisv_tablet_market` (
  `id` VARCHAR(8) NOT NULL,
  `price` DOUBLE NOT NULL,
  `points` MEDIUMTEXT NOT NULL,
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `matrisv_tablet_portfolio` (
  `owner` VARCHAR(60) NOT NULL,
  `asset` VARCHAR(8) NOT NULL,
  `qty` DECIMAL(14,1) NOT NULL,
  `avg_price` DOUBLE NOT NULL,
  PRIMARY KEY (`owner`, `asset`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `matrisv_tablet_alarms` (
  `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `owner` VARCHAR(60) NOT NULL,
  `asset` VARCHAR(8) NOT NULL,
  `dir` VARCHAR(6) NOT NULL,
  `price` DOUBLE NOT NULL,
  PRIMARY KEY (`id`),
  KEY `owner` (`owner`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `matrisv_tablet_news` (
  `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `owner` VARCHAR(60) NOT NULL,
  `author` VARCHAR(100) NOT NULL,
  `title` VARCHAR(120) NOT NULL,
  `cat` VARCHAR(20) NOT NULL,
  `body` TEXT NOT NULL,
  `img` CHAR(24) DEFAULT NULL,
  `date` BIGINT NOT NULL,
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `matrisv_tablet_racers` (
  `owner` VARCHAR(60) NOT NULL,
  `alias` VARCHAR(24) NOT NULL,
  `wins` INT NOT NULL DEFAULT 0,
  `points` INT NOT NULL DEFAULT 0,
  PRIMARY KEY (`owner`),
  UNIQUE KEY `alias` (`alias`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `matrisv_tablet_contracts` (
  `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `owner` VARCHAR(60) NOT NULL,
  `title` VARCHAR(60) NOT NULL,
  `body` VARCHAR(600) NOT NULL,
  `payout` INT NOT NULL,
  `risk` VARCHAR(8) NOT NULL,
  `crew` VARCHAR(20) NOT NULL,
  `taker` VARCHAR(60) DEFAULT NULL,
  `taken` BIGINT DEFAULT NULL,
  `date` BIGINT NOT NULL,
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `matrisv_tablet_tracking` (
  `serial` VARCHAR(16) NOT NULL,
  `x` INT NOT NULL,
  `y` INT NOT NULL,
  `seen` BIGINT NOT NULL,
  `state` VARCHAR(8) NOT NULL DEFAULT 'ok',
  PRIMARY KEY (`serial`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `matrisv_tablet_tickets` (
  `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `owner` VARCHAR(60) NOT NULL,
  `issuer` VARCHAR(60) NOT NULL,
  `job` VARCHAR(50) NOT NULL,
  `title` VARCHAR(60) NOT NULL,
  `sub` VARCHAR(80) NOT NULL,
  `kind` VARCHAR(12) NOT NULL,
  `uses` INT NOT NULL,
  `date` BIGINT NOT NULL,
  PRIMARY KEY (`id`),
  KEY `owner` (`owner`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `matrisv_tablet_checkins` (
  `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `owner` VARCHAR(60) NOT NULL,
  `title` VARCHAR(100) NOT NULL,
  `date` BIGINT NOT NULL,
  PRIMARY KEY (`id`),
  KEY `owner` (`owner`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `matrisv_tablet_cams` (
  `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `owner` VARCHAR(60) NOT NULL,
  `job` VARCHAR(50) DEFAULT NULL,
  `name` VARCHAR(40) NOT NULL,
  `x` DOUBLE NOT NULL,
  `y` DOUBLE NOT NULL,
  `z` DOUBLE NOT NULL,
  `heading` DOUBLE NOT NULL,
  PRIMARY KEY (`id`),
  KEY `owner` (`owner`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `matrisv_tablet_ads` (
  `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `owner` VARCHAR(60) NOT NULL,
  `name` VARCHAR(100) NOT NULL,
  `cat` VARCHAR(12) NOT NULL,
  `title` VARCHAR(60) NOT NULL,
  `body` VARCHAR(1000) NOT NULL,
  `price` INT NOT NULL,
  `img` CHAR(24) DEFAULT NULL,
  `date` BIGINT NOT NULL,
  PRIMARY KEY (`id`),
  KEY `date` (`date`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `matrisv_tablet_chat` (
  `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `room` VARCHAR(130) NOT NULL,
  `owner` VARCHAR(60) NOT NULL,
  `name` VARCHAR(100) NOT NULL,
  `body` VARCHAR(500) NOT NULL,
  `date` BIGINT NOT NULL,
  PRIMARY KEY (`id`),
  KEY `room` (`room`, `id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `matrisv_tablet_contacts` (
  `owner` VARCHAR(60) NOT NULL,
  `other` VARCHAR(60) NOT NULL,
  `seen` INT UNSIGNED NOT NULL DEFAULT 0,
  PRIMARY KEY (`owner`, `other`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `matrisv_tablet_scores` (
  `owner` VARCHAR(60) NOT NULL,
  `game` VARCHAR(12) NOT NULL,
  `name` VARCHAR(100) NOT NULL,
  `score` INT NOT NULL,
  PRIMARY KEY (`owner`, `game`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `matrisv_tablet_codes` (
  `owner` VARCHAR(60) NOT NULL,
  `app` VARCHAR(20) NOT NULL,
  PRIMARY KEY (`owner`, `app`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
