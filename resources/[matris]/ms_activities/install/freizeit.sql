-- Wird beim Start automatisch angelegt; nur für manuelle Installation.
CREATE TABLE IF NOT EXISTS `freizeit_highscores` (
    `id` INT NOT NULL AUTO_INCREMENT,
    `game` VARCHAR(64) NOT NULL,
    `identifier` VARCHAR(80) NOT NULL,
    `name` VARCHAR(100) NOT NULL,
    `score` INT NOT NULL,
    `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    UNIQUE KEY `game_ident` (`game`, `identifier`),
    KEY `game_score` (`game`, `score`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `freizeit_placeables` (
    `id` INT NOT NULL AUTO_INCREMENT,
    `kind` VARCHAR(32) NOT NULL,
    `item` VARCHAR(64) NOT NULL,
    `owner` VARCHAR(80) NOT NULL,
    `x` FLOAT NOT NULL, `y` FLOAT NOT NULL, `z` FLOAT NOT NULL,
    `heading` FLOAT NOT NULL,
    `data` LONGTEXT NULL,
    PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

