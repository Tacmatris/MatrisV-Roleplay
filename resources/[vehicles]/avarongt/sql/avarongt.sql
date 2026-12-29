-- Verkauf ueber esx_vehicleshop. Preis und Kategorie anpassen.
-- Die Kategorie muss in `vehicle_categories` existieren.
INSERT INTO `vehicles` (`name`, `model`, `price`, `category`)
SELECT 'Avaron GT', 'avarongt', 385000, 'sports'
WHERE NOT EXISTS (SELECT 1 FROM `vehicles` WHERE `model` = 'avarongt');
