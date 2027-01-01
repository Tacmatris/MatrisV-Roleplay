-- ============================================================================
--  Magazine
--
--  Jede Waffe schiesst nur aus einem Magazin, das zu ihr passt. Ein Magazin gilt fuer alle Waffen,
--  die bei ihm unter "weapons" stehen. Jede Waffe darf in mehreren Magazinen stehen
--  (z.B. normal und verlaengert).
--
--  label     Name im Inventar. Dahinter steht automatisch der Fuellstand: "Glock-Magazin (12/17)"
--  ammo      Munition, die hineinpasst
--  size      so viele Patronen passen hinein (= so viele Schuss hast du)
--  weight    Gewicht leer in Gramm. Das Gewicht der Patronen kommt dazu
--  prop      Prop auf dem Boden
--  price     Preis im Waffenladen (data/stores.lua). Ohne Preis wird es dort nicht verkauft
--
--  Gleich volle Magazine stapeln sich: volle auf volle, leere auf leere, eins mit 5 Schuss auf 5 Schuss.
-- ============================================================================
local glocks = {
	'WEAPON_COMBATPISTOL', 'WEAPON_APPISTOL', 'WEAPON_GLOCK19GEN4', 'WEAPON_G19XD', 'WEAPON_G17B', 'WEAPON_GLOCK18',
	'WEAPON_GLOCK22', 'WEAPON_GLOCK22S', 'WEAPON_GLOCK45', 'WEAPON_GLOCKDEMON', 'WEAPON_ILLGLOCK19X', 'WEAPON_TGLOCK45',
	'WEAPON_TANG18X', 'WEAPON_G20X', 'WEAPON_BAGGLOCK', 'WEAPON_3DGLOCK', 'WEAPON_SUB2000', 'WEAPON_G2',
}

-- STANAG: das normale AR-15/M4-Magazin
local stanag = {
	'WEAPON_CARBINERIFLE', 'WEAPON_CARBINERIFLE_MK2', 'WEAPON_TACTICALRIFLE', 'WEAPON_HEAVYRIFLE', 'WEAPON_MILITARYRIFLE',
	'WEAPON_LBRS', 'WEAPON_LWRC', 'WEAPON_M4A', 'WEAPON_MK18', 'WEAPON_SIG516', 'WEAPON_BLUEARP', 'WEAPON_DAR15', 'WEAPON_M16',
	'WEAPON_SPEAR', 'WEAPON_RAM7K', 'WEAPON_CZBREN', 'WEAPON_GREENDRUMARP', 'WEAPON_TANBUMPSTOCK', 'WEAPON_ARPBO',
}

local aks = { 'WEAPON_ASSAULTRIFLE', 'WEAPON_ASSAULTRIFLE_MK2', 'WEAPON_COMPACTRIFLE', 'WEAPON_MINIAK47', 'WEAPON_MK47' }
local dracos = { 'WEAPON_BANANADRAC', 'WEAPON_60RDDRAC' }

return {
	-- Nachladen: Das alte Magazin faellt auf den Boden und kann wieder aufgehoben werden.
	-- false = es kommt zurueck ins Inventar. Im Auto kommt es immer zurueck ins Inventar.
	dropOnReload = true,

	-- Auch ein leergeschossenes Magazin liegt danach auf dem Boden
	dropEmpty = true,

	-- Zeit pro Patrone beim Fuellen (ms), insgesamt hoechstens maxFillTime
	fillTime = 180,
	maxFillTime = 9000,

	magazines = {
		-- Pistolen --------------------------------------------------------
		mag_glock = { label = 'Glock-Magazin', ammo = 'ammo-9', size = 17, weight = 80, prop = 'w_pi_combatpistol_mag1', price = 40, weapons = glocks },
		mag_glock_33 = { label = 'Glock-Magazin lang', ammo = 'ammo-9', size = 33, weight = 130, prop = 'w_pi_combatpistol_mag2', price = 120, weapons = glocks },
		mag_glock_10mm = { label = 'Glock-Magazin 10 mm', ammo = 'ammo-10', size = 15, weight = 85, prop = 'w_pi_combatpistol_mag1', weapons = { 'WEAPON_GLOCK20S' } },
		mag_beretta = { label = 'Beretta-Magazin', ammo = 'ammo-9', size = 15, weight = 85, prop = 'w_pi_pistol_mag1', price = 40, weapons = { 'WEAPON_PISTOL', 'WEAPON_PISTOL_MK2', 'WEAPON_M9A1', 'WEAPON_M9A3' } },
		mag_beretta_20 = { label = 'Beretta-Magazin lang', ammo = 'ammo-9', size = 20, weight = 110, prop = 'w_pi_pistol_mag2', price = 90, weapons = { 'WEAPON_PISTOL', 'WEAPON_PISTOL_MK2', 'WEAPON_M9A1', 'WEAPON_M9A3' } },
		mag_9mm = { label = 'Pistolenmagazin 9 mm', ammo = 'ammo-9', size = 15, weight = 80, prop = 'w_pi_ceramic_mag1', price = 40, weapons = {
			'WEAPON_CERAMICPISTOL', 'WEAPON_PISTOLXM3', 'WEAPON_SIG_SAUCER', 'WEAPON_TP9SF', 'WEAPON_SR9', 'WEAPON_GX4', 'WEAPON_TANFN',
		} },
		mag_vintage = { label = 'FN-1922-Magazin', ammo = 'ammo-9', size = 9, weight = 60, prop = 'w_pi_vintage_pistol_mag1', price = 35, weapons = { 'WEAPON_VINTAGEPISTOL' } },
		mag_perico = { label = 'Gadget-Pistolen-Magazin', ammo = 'ammo-9', size = 8, weight = 70, prop = 'w_pi_vintage_pistol_mag1', weapons = { 'WEAPON_GADGETPISTOL' } },
		mag_sns = { label = 'SNS-Magazin', ammo = 'ammo-45', size = 6, weight = 50, prop = 'w_pi_sns_pistol_mag1', price = 30, weapons = { 'WEAPON_SNSPISTOL', 'WEAPON_SNSPISTOL_MK2' } },
		mag_heavy = { label = '1911-Magazin', ammo = 'ammo-45', size = 8, weight = 75, prop = { 'w_pi_heavypistol_mag1', 'w_pi_pistol_mag1' }, price = 45, weapons = { 'WEAPON_HEAVYPISTOL' } },
		mag_deagle = { label = 'Desert-Eagle-Magazin', ammo = 'ammo-50', size = 7, weight = 130, prop = 'w_pi_pistol50_mag1', price = 80, weapons = { 'WEAPON_PISTOL50' } },
		mag_contender = { label = 'Einzelladestreifen .22', ammo = 'ammo-22', size = 1, weight = 10, prop = 'w_pi_singleshot_shell', weapons = { 'WEAPON_MARKSMANPISTOL' } },

		-- Revolver: Schnelllader ------------------------------------------
		speedloader_44 = { label = 'Schnelllader .44', ammo = 'ammo-44', size = 6, weight = 45, prop = 'w_pi_revolver_mag1', price = 30, weapons = { 'WEAPON_REVOLVER', 'WEAPON_REVOLVER_MK2', 'WEAPON_NAVYREVOLVER' } },
		speedloader_38 = { label = 'Schnelllader .38', ammo = 'ammo-38', size = 6, weight = 40, prop = 'w_pi_revolver_mag1', price = 30, weapons = { 'WEAPON_DOUBLEACTION' } },

		-- Maschinenpistolen -----------------------------------------------
		mag_mp5 = { label = 'MP5-Magazin', ammo = 'ammo-9', size = 30, weight = 170, prop = 'w_sb_smg_mag1', weapons = { 'WEAPON_SMG', 'WEAPON_SMG_MK2', 'WEAPON_MICROMP5' } },
		mag_smg = { label = 'SMG-Magazin 9 mm', ammo = 'ammo-9', size = 30, weight = 160, prop = 'w_sb_pdw_mag1', weapons = { 'WEAPON_COMBATPDW', 'WEAPON_REDAUG', 'WEAPON_MAC4A1', 'WEAPON_RAM9D', 'WEAPON_UDP9' } },
		mag_tec9 = { label = 'TEC-9-Magazin', ammo = 'ammo-9', size = 32, weight = 160, prop = 'w_sb_compactsmg_mag1', weapons = { 'WEAPON_MACHINEPISTOL', 'WEAPON_TECPISTOL' } },
		mag_skorpion = { label = 'Skorpion-Magazin', ammo = 'ammo-9', size = 20, weight = 110, prop = 'w_sb_minismg_mag1', weapons = { 'WEAPON_MINISMG' } },
		mag_uzi = { label = 'Uzi-Magazin', ammo = 'ammo-45', size = 22, weight = 180, prop = 'w_sb_microsmg_mag1', weapons = { 'WEAPON_MICROSMG' } },
		mag_p90 = { label = 'P90-Magazin', ammo = 'ammo-rifle', size = 50, weight = 220, prop = 'w_sb_assaultsmg_mag1', weapons = { 'WEAPON_ASSAULTSMG', 'WEAPON_P90' } },
		mag_thompson = { label = 'Thompson-Trommel', ammo = 'ammo-45', size = 50, weight = 1100, prop = 'w_sb_gusenberg_mag2', weapons = { 'WEAPON_GUSENBERG' } },

		-- Sturmgewehre ----------------------------------------------------
		mag_stanag = { label = 'AR-15-Magazin', ammo = 'ammo-rifle', size = 30, weight = 120, prop = 'w_ar_carbinerifle_mag1', weapons = stanag },
		mag_stanag_60 = { label = 'AR-15-Magazin lang', ammo = 'ammo-rifle', size = 60, weight = 250, prop = 'w_ar_carbinerifle_mag2', weapons = stanag },
		mag_g36 = { label = 'G36-Magazin', ammo = 'ammo-rifle', size = 30, weight = 130, prop = 'w_ar_specialcarbine_mag1', weapons = { 'WEAPON_SPECIALCARBINE', 'WEAPON_SPECIALCARBINE_MK2' } },
		mag_bullpup = { label = 'Bullpup-Magazin', ammo = 'ammo-rifle', size = 30, weight = 130, prop = 'w_ar_bullpuprifle_mag1', weapons = { 'WEAPON_BULLPUPRIFLE', 'WEAPON_BULLPUPRIFLE_MK2', 'WEAPON_ADVANCEDRIFLE' } },
		mag_hk417 = { label = 'HK417-Magazin', ammo = 'ammo-rifle', size = 20, weight = 200, prop = 'w_sr_marksmanrifle_mag1', weapons = { 'WEAPON_HK417' } },
		mag_ak = { label = 'AK-Magazin', ammo = 'ammo-rifle2', size = 30, weight = 330, prop = 'w_ar_assaultrifle_mag1', weapons = aks },
		mag_ak_drum = { label = 'AK-Trommel', ammo = 'ammo-rifle2', size = 75, weight = 900, prop = 'w_ar_assaultrifle_smg_mag2', weapons = aks },
		mag_draco = { label = 'Draco-Magazin', ammo = 'ammo-rifle', size = 30, weight = 300, prop = 'w_ar_assaultrifle_mag1', weapons = dracos },
		mag_draco_60 = { label = 'Draco-Magazin lang', ammo = 'ammo-rifle', size = 60, weight = 550, prop = 'w_ar_assaultrifle_mag2', weapons = dracos },
		mag_battle = { label = 'FAL-Magazin', ammo = 'ammo-rifle2', size = 20, weight = 250, prop = 'w_sl_battlerifle_m32_mag1', weapons = { 'WEAPON_BATTLERIFLE' } },

		-- Maschinengewehre ------------------------------------------------
		mag_lmg = { label = 'MG-Gurtkasten 5.56', ammo = 'ammo-rifle', size = 100, weight = 900, prop = 'w_mg_combatmg_mag1', weapons = { 'WEAPON_COMBATMG' } },
		mag_lmg_762 = { label = 'MG-Gurtkasten 7.62', ammo = 'ammo-rifle2', size = 100, weight = 1200, prop = 'w_mg_mg_mag1', weapons = { 'WEAPON_MG', 'WEAPON_COMBATMG_MK2' } },
		mag_minigun = { label = 'Minigun-Gurtkasten', ammo = 'ammo-rifle2', size = 250, weight = 3000, prop = 'prop_box_ammo02a', weapons = { 'WEAPON_MINIGUN' } },

		-- Schrotflinten ---------------------------------------------------
		mag_shotgun_tube = { label = 'Schrot-Schnelllader', ammo = 'ammo-shotgun', size = 8, weight = 120, prop = 'w_sg_pumpshotgunmk2_mag1', price = 40, weapons = {
			'WEAPON_PUMPSHOTGUN', 'WEAPON_PUMPSHOTGUN_MK2', 'WEAPON_SAWNOFFSHOTGUN', 'WEAPON_BULLPUPSHOTGUN', 'WEAPON_COMBATSHOTGUN', 'WEAPON_BERETTA1301', 'WEAPON_MINISHOTGUN',
		} },
		mag_benelli = { label = 'Benelli-Schnelllader', ammo = 'ammo-rifle', size = 8, weight = 120, prop = 'w_sg_pumpshotgunmk2_mag1', weapons = { 'WEAPON_FM1_BENELLIM4' } },
		mag_shotgun_double = { label = 'Doppelladestreifen', ammo = 'ammo-shotgun', size = 2, weight = 20, prop = 'w_sg_doublebarrel_mag1', price = 15, weapons = { 'WEAPON_DBSHOTGUN' } },
		mag_shotgun_box = { label = 'Saiga-Magazin', ammo = 'ammo-shotgun', size = 8, weight = 300, prop = 'w_sg_heavyshotgun_mag1', weapons = { 'WEAPON_ASSAULTSHOTGUN', 'WEAPON_HEAVYSHOTGUN' } },
		mag_shotgun_drum = { label = 'Schrot-Trommel', ammo = 'ammo-shotgun', size = 12, weight = 600, prop = 'w_sg_sweeper_mag1', weapons = { 'WEAPON_AUTOSHOTGUN' } },

		-- Praezisionsgewehre ----------------------------------------------
		mag_sniper = { label = 'Präzisionsmagazin', ammo = 'ammo-sniper', size = 10, weight = 200, prop = 'w_sr_sniperrifle_mag1', weapons = { 'WEAPON_SNIPERRIFLE', 'WEAPON_MARKSMANRIFLE', 'WEAPON_MARKSMANRIFLE_MK2', 'WEAPON_PRECISIONRIFLE' } },
		mag_heavysniper = { label = 'Barrett-Magazin', ammo = 'ammo-heavysniper', size = 6, weight = 500, prop = 'w_sr_heavysniper_mag1', weapons = { 'WEAPON_HEAVYSNIPER', 'WEAPON_HEAVYSNIPER_MK2' } },

		-- Sonstiges -------------------------------------------------------
		mag_laser = { label = 'Energiezelle', ammo = 'ammo-laser', size = 100, weight = 400, prop = 'w_ar_railgun_mag1', weapons = { 'WEAPON_RAYCARBINE', 'WEAPON_RAYMINIGUN' } },
		mag_airsoft = { label = 'Airsoft-Magazin', ammo = 'ammo-airsoft', size = 120, weight = 150, prop = 'w_ar_carbinerifle_mag1', weapons = { 'WEAPON_AIRSOFTG36C', 'WEAPON_AIRSOFTM4', 'WEAPON_AIRSOFTM249' } },
	},

	-- Diese Waffen laden ihr Geschoss weiter direkt, ein Magazin gibt es dafuer nicht
	direct = {
		'WEAPON_MUSKET', 'WEAPON_RPG', 'WEAPON_HOMINGLAUNCHER', 'WEAPON_GRENADELAUNCHER', 'WEAPON_COMPACTLAUNCHER', 'WEAPON_EMPLAUNCHER',
		'WEAPON_FIREWORK', 'WEAPON_FLAREGUN', 'WEAPON_RAILGUN', 'WEAPON_RAILGUNXM3',
	},

	-- Munition, die Waffen brauchen, die es als Item aber noch nicht gab
	ammo = {
		['ammo-10'] = { label = '10 mm', weight = 12, prop = 'prop_ld_ammo_pack_01' },
		['ammo-airsoft'] = { label = 'Airsoft-BBs', weight = 0, prop = 'prop_ld_ammo_pack_01' },
	},
}
