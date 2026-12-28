local Keys = {
	['ESC'] = 322, ['F1'] = 288, ['F2'] = 289, ['F3'] = 170, ['F5'] = 166, ['F6'] = 167, ['F7'] = 168, ['F8'] = 169, ['F9'] = 56, ['F10'] = 57, 
	['~'] = 243, ['1'] = 157, ['2'] = 158, ['3'] = 160, ['4'] = 164, ['5'] = 165, ['6'] = 159, ['7'] = 161, ['8'] = 162, ['9'] = 163, ['-'] = 84, ['='] = 83, ['BACKSPACE'] = 177, 
	['TAB'] = 37, ['Q'] = 44, ['W'] = 32, ['E'] = 38, ['R'] = 45, ['T'] = 245, ['Y'] = 246, ['U'] = 303, ['P'] = 199, ['['] = 39, [']'] = 40, ['ENTER'] = 18,
	['CAPS'] = 137, ['A'] = 34, ['S'] = 8, ['D'] = 9, ['F'] = 23, ['G'] = 47, ['H'] = 74, ['K'] = 311, ['L'] = 182,
	['LEFTSHIFT'] = 21, ['Z'] = 20, ['X'] = 73, ['C'] = 26, ['V'] = 0, ['B'] = 29, ['N'] = 249, ['M'] = 244, [','] = 82, ['.'] = 81,
	['LEFTCTRL'] = 36, ['LEFTALT'] = 19, ['SPACE'] = 22, ['RIGHTCTRL'] = 70, 
	['HOME'] = 213, ['PAGEUP'] = 10, ['PAGEDOWN'] = 11, ['DELETE'] = 178,
	['LEFT'] = 174, ['RIGHT'] = 175, ['TOP'] = 27, ['DOWN'] = 173,
	['NENTER'] = 201, ['N4'] = 108, ['N5'] = 60, ['N6'] = 107, ['N+'] = 96, ['N-'] = 97, ['N7'] = 117, ['N8'] = 61, ['N9'] = 118
}

Config = {}
Config.Locale = 'de'

Config.servername = 'MatrisV Roleplay' -- change it to you're server name
Config.noclip_speed = 10.0 -- change it to change the speed in noclip --Standart für den server ist 2.0

Config.EnableJsfourIDCard = false -- enable if you're using jsfour-idcard

-- Zubehör (Ohrringe, Brille, Helm, Maske) im Menü anzeigen. Kleidung ausziehen gibt es im Menü nicht mehr.
Config.EnableAccessories = true

-- Befehle hinter den Knöpfen unter "Einstellungen", ohne Schrägstrich, z.B. 'fixskin'.
-- Leer = der Knopf meldet nur, dass er noch nicht eingerichtet ist.
Config.SettingsCommands = {
	skin = 'reloadskin', -- illenium-appearance: lädt das gespeicherte Aussehen, ändert daran nichts
	phone = '',
	reloadMap = 'reloadmap'
}

-- Befehl hinter "Skin-Menü öffnen" unter Administration. /pedmenu von illenium-appearance startet mit dem
-- aktuellen Aussehen und speichert erst, wenn man dort bestätigt.
Config.AdminSkinCommand = 'pedmenu'

-- Offene Rechnungen in der Brieftasche. Braucht das Script esx_billing, sonst fehlt die Zeile im Menü.
Config.EnableBilling = true

-- "Anzeige" ist mit ms_hud verbunden: HUD, Minimap und Kinobalken schaltet dann ms_hud.
-- Das hier läuft nur, wenn ms_hud fehlt oder eine ältere Version ohne getDisplayState ist.
Config.SetHudVisible = function(visible)
	if ESX.UI.HUD ~= nil then ESX.UI.HUD.SetDisplay(visible and 1.0 or 0.0) end
	TriggerEvent('esx_status:setDisplay', visible and 0.5 or 0.0)
	if GetResourceState('ms_hud') == 'started' then exports['ms_hud']:setHidden(not visible) end
end

-- Höhe eines Kinobalkens als Anteil vom Bildschirm, nur ohne ms_hud
Config.CinemaBarHeight = 0.12

-- Auswahl beim Tempomat in km/h
Config.CruiseSpeeds = {50, 80, 100, 130, 150, 200}

-- GENERAL
Config.Menu = {
	clavier = Keys['F5']
}

Config.pointing = {
	clavier = Keys['B']
}

Config.stopAnim = {
	clavier = Keys['X']
}

Config.crouch = {
	clavier = Keys['LEFTCTRL']
}

Config.TPMarker = {
	clavier1 = Keys['LEFTALT'],
	clavier2 = Keys['E']
}
Config.mTitle = "Fahrzeug Menu"
Config.mBG = {'shopui_title_ie_modgarage','shopui_title_ie_modgarage'} -- interaction_bgd = Blue, gradient_bgd = Black.

Config.menuKey = 344

--- Don't touch :)
--- You can touch if you want to change the language?
Config.doors = {
    [1] = "Front Left",
    [2] = "Front Right" ,
    [3] = "Back Left",
    [4] = "Back Right",
    [5] = "Hood" ,
    [6] = "Trunk",  
    [7] = "Back" , 
    [8] = "Back 2"  
}

Config.windows = {
    [1] = "Front Left",
    [2] = "Front Right" ,
    [3] = "Back Left",
    [4] = "Back Right",
}