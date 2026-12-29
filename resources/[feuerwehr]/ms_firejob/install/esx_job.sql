-- Nur für ESX und nur, wenn es den Job "fire" noch nicht gibt. Gehälter und Ränge bitte anpassen.
INSERT IGNORE INTO `jobs` (`name`, `label`) VALUES ('fire', 'Feuerwehr');

INSERT INTO `job_grades` (`job_name`, `grade`, `name`, `label`, `salary`, `skin_male`, `skin_female`)
SELECT * FROM (
    SELECT 'fire' AS a, 0 AS b, 'recruit' AS c, 'Feuerwehranwärter' AS d, 300 AS e, '{}' AS f, '{}' AS g
    UNION ALL SELECT 'fire', 1, 'firefighter', 'Brandmeister', 450, '{}', '{}'
    UNION ALL SELECT 'fire', 2, 'officer', 'Zugführer', 600, '{}', '{}'
    UNION ALL SELECT 'fire', 3, 'boss', 'Wachleiter', 800, '{}', '{}'
) AS neu
WHERE NOT EXISTS (SELECT 1 FROM `job_grades` WHERE `job_name` = 'fire');
