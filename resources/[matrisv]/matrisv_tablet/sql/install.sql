-- MatrisV Tablet, Grundtabellen. server/schema.lua legt sie beim Start selbst an.
-- Rechnungen, Fahrzeuge, Lizenzen und Charakterdaten kommen aus den vorhandenen ESX-Tabellen.

CREATE TABLE IF NOT EXISTS `matrisv_tablets` (
  `serial` VARCHAR(16) NOT NULL,
  `owner` VARCHAR(60) NOT NULL,
  `pin` VARCHAR(100) DEFAULT NULL,
  `settings` LONGTEXT DEFAULT NULL,
  `battery` TINYINT UNSIGNED NOT NULL DEFAULT 100,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`serial`),
  UNIQUE KEY `owner` (`owner`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `matrisv_tablet_notes` (
  `owner` VARCHAR(60) NOT NULL,
  `id` VARCHAR(32) NOT NULL,
  `title` VARCHAR(80) NOT NULL DEFAULT '',
  `body` TEXT NOT NULL,
  `list` TEXT NOT NULL,
  `updated` BIGINT NOT NULL,
  PRIMARY KEY (`owner`, `id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- esx_billing löscht bezahlte Rechnungen. Hier bleibt der Verlauf erhalten.
CREATE TABLE IF NOT EXISTS `matrisv_tablet_bills_paid` (
  `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
  `owner` VARCHAR(60) NOT NULL,
  `sender` VARCHAR(100) NOT NULL,
  `label` VARCHAR(255) NOT NULL,
  `amount` INT NOT NULL,
  `paid_at` BIGINT NOT NULL,
  PRIMARY KEY (`id`),
  KEY `owner` (`owner`, `paid_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Nur für das ESX-Standardinventar. Bei ox_inventory gehört das Item in data/items.lua (siehe README).
INSERT IGNORE INTO `items` (`name`, `label`, `weight`) VALUES ('tablet', 'Tablet', 1), ('tablet_hack', 'Hacker-Tool', 1);
