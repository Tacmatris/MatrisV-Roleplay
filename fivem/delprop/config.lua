Config = {}

-- Wer dieses ACE-Recht hat, darf /delprop und /undelprop benutzen.
-- 'command.delprop' ist in "add_ace group.admin command allow" schon enthalten.
Config.Permission = 'command.delprop'

-- So weit (in Metern) kann man Props anvisieren.
Config.AimDistance = 30.0

-- Umkreis um die gespeicherte Position, in dem das gleiche Modell entfernt wird.
-- Größer = auch baugleiche Props direkt daneben verschwinden.
Config.Radius = 0.5

-- So nah muss man für /undelprop ohne ID am gelöschten Prop stehen.
Config.UndoDistance = 15.0
