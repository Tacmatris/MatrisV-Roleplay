---wip types

---@class OxStash
---@field name string
---@field label string
---@field owner? boolean | string | number
---@field slots number
---@field weight number
---@field groups? string | string[] | { [string]: number }
---@field blip? { id: number, colour: number, scale: number }
---@field coords? vector3
---@field target? { loc: vector3, length: number, width: number, heading: number, minZ: number, maxZ: number, distance: number, debug?: boolean, drawSprite?: boolean }

return {
	--POLICE--
	{
		coords = vec3(462.1309, -995.8839, 30.6895),
		name = 'policelocker',
		label = 'Privater Spind',
		owner = true,
		slots = 25,
		weight = 50000,
		groups = {['police'] = 0}
	},
	{
		coords = vec3(463.4920, -984.8788, 30.6928),
		name = 'policelocker2',
		label = 'Privater Spind',
		owner = true,
		slots = 25,
		weight = 50000,
		groups = {['police'] = 16}
	},
	{
		coords = vec3(463.0757, -980.2288, 30.6897),
		name = 'policecooling',
		label = 'Kühlschrank',
		owner = false,
		slots = 25,
		weight = 50000,
		groups = {['police'] = 0}
	},  
	--POLICE--
	
	--PRISON--
	{
		coords = vec3(-584.6989, -197.7330, 38.1689),
		name = 'prisonlocker',
		label = 'Privater Spind',
		owner = true,
		slots = 25,
		weight = 50000,
		groups = {['usms'] = 0, ['doj'] = 0}	},
	{
		coords = vec3(-579.3364, -194.5494, 38.1689),
		name = 'prisoncooling',
		label = 'Akten Lager',
		owner = false,
		slots = 25,
		weight = 50000,
		groups = {['usms'] = 0, ['doj'] = 0}
	},  
	--PRISON--
	
	--STAAT--
	{
		coords = vec3(-1302.9745, -557.3184, 30.5668),
		name = 'staatlager',
		label = 'Lager',
		owner = false,
		slots = 200,
		weight = 5000000,
		groups = {['usss'] = 0, ['doj'] = 0}
	},
	{
		coords = vec3(-589.8532, -205.5873, 38.1690),
		name = 'staataservat',
		label = 'Lager',
		owner = false,
		slots = 200,
		weight = 5000000,
		groups = {['usss'] = 0, ['doj'] = 0}	},
	{
		coords = vec3(-1294.0153, -574.0067, 30.5710),
		name = 'staatlocker',
		label = 'Privater Spind',
		owner = true,
		slots = 500,
		weight = 50000,
		groups = {['usss'] = 0, ['doj'] = 0}
	},
	--STAAT--
	
	--BORDER PATROL--
	{
		coords = vec3(363.1403, -1607.3047, 29.2920),
		name = 'patrollager',
		label = 'Lager',
		owner = false,
		slots = 200,
		weight = 10000000,
		groups = {['bp'] = 0}
	},
	{
		coords = vec3(368.7769, -1601.7545, 29.2921),
		name = 'patrollocker',
		label = 'Privater Spind',
		owner = true,
		slots = 25,
		weight = 50000,
		groups = {['bp'] = 0}
	},
	
	--News--
	{
		coords = vec3(-235.5415, 6089.1694, 31.3783),
		name = 'newslager',
		label = 'Lager',
		owner = false,
		slots = 1000,
		weight = 1000000,
		groups = {['jjc'] = 0}
	},
	--BORDER PATROL--

	--MTS--
	{
		coords = vec3(26.4601, -1091.4033, 29.7965),
		name = 'mtsgunstore',
		label = 'Lager',
		owner = false,
		slots = 200,
		weight = 5000000,
		groups = {['mts'] = 0, ['police'] = 17}
	},
	{
		coords = vec3(-4281.9995, 1782.9146, 22.7039),
		name = 'mtswaffenlager',
		label = 'Waffenlager',
		owner = false,
		slots = 200,
		weight = 5000000,
		groups = {['mts'] = 3, ['police'] = 17}
	},
	{
		coords = vec3(1398.5756, 1131.0835, 114.3718),
		name = 'mtslocker',
		label = 'Privater Spind',
		owner = true,
		slots = 200,
		weight = 50000000000,
		groups = {['mts'] = 3}
	},
	{
		coords = vec3(1403.6160, 1135.8643, 114.3718),
		name = 'mtskuehlschrank',
		label = 'Kühlschrank',
		owner = false,
		slots = 25,
		weight = 50000,
		groups = {['mts'] = 2}
	},
	{
		coords = vec3(887.8879, -1040.3605, 35.2422),
		name = 'mtskuehlschrank2',
		label = 'Bar Kühlschrank',
		owner = false,
		slots = 25,
		weight = 50000,
		groups = {['mts'] = 0}
	},
	{
		coords = vec3(921.9081, -3193.9622, -98.2624),
		name = 'MTSLAGER',
		label = 'LAGER',
		owner = false,
		slots = 200,
		weight = 5000000,
		groups = {['mts'] = 3, ['police'] = 17}
	},
	{
		coords = vec3(-4278.9082, 1777.0641, 22.7039),
		name = 'MTSLAGER2',
		label = 'LAGER',
		owner = false,
		slots = 200,
		weight = 5000000,
		groups = {['mts'] = 3, ['police'] = 17}
	},
	{
		coords = vec3(-4280.5864, 1776.1543, 22.7039),
		name = 'MTSLAGER3',
		label = 'LAGER',
		owner = false,
		slots = 200,
		weight = 5000000,
		groups = {['mts'] = 3, ['police'] = 17}
	},
	{
		coords = vec3(883.8709, -3207.7300, -98.1962),
		name = 'MTSLAGER4',
		label = 'LAGER',
		owner = false,
		slots = 200,
		weight = 5000000,
		groups = {['mts'] = 3, ['police'] = 17}
	},
	{
		coords = vec3(934.7990, -3207.1018, -98.2665),
		name = 'MTSLAGER5',
		label = 'LAGER',
		owner = false,
		slots = 200,
		weight = 5000000,
		groups = {['mts'] = 3, ['police'] = 17}
	},
	{
		coords = vec3(933.2236, -3207.1177, -98.2658),
		name = 'MTSLAGER6',
		label = 'LAGER',
		owner = false,
		slots = 200,
		weight = 5000000,
		groups = {['mts'] = 3, ['police'] = 17}
	},
	{
		coords = vec3(903.8826, -3199.3276, -97.1879),
		name = 'MTSLAGER7',
		label = 'LAGER',
		owner = false,
		slots = 200,
		weight = 5000000,
		groups = {['mts'] = 3, ['police'] = 17}
	},
	{
		coords = vec3(908.3154, -3203.5681, -97.1880),
		name = 'MTSLAGER8',
		label = 'LAGER',
		owner = false,
		slots = 200,
		weight = 5000000,
		groups = {['mts'] = 3, ['police'] = 17}
	},
	{
		coords = vec3(803.3048, -3007.0789, -68.9998),
		name = 'MTSLAGER9',
		label = 'LAGER',
		owner = false,
		slots = 200,
		weight = 5000000,
		groups = {['mts'] = 3, ['police'] = 17}
	},
	{
		coords = vec3(-4295.6250, 1777.2860, 23.3478),
		name = 'MTSLAGER10',
		label = 'LAGER',
		owner = false,
		slots = 200,
		weight = 5000000,
		groups = {['mts'] = 3, ['police'] = 17}
	},
	{
		coords = vec3(-4296.5903, 1774.5208, 23.3478),
		name = 'MTSLAGER11',
		label = 'LAGER',
		owner = false,
		slots = 200,
		weight = 5000000,
		groups = {['mts'] = 3, ['police'] = 17}
	},
	{
		coords = vec3(-4290.2754, 1772.4633, 23.3478),
		name = 'MTSLAGER12',
		label = 'LAGER',
		owner = false,
		slots = 200,
		weight = 5000000,
		groups = {['mts'] = 3, ['police'] = 17}
	},
	{
		coords = vec3(-4267.1533, 1857.4377, 28.3765),
		name = 'mtslocker2',
		label = 'Privater Spind',
		owner = true,
		slots = 200,
		weight = 500000,
		groups = {['mts'] = 3}
	},

	{
		coords = vec3(-4270.7622, 1792.1494, 28.3765),
		name = 'mtslocker3',
		label = 'Privater Spind',
		owner = true,
		slots = 200,
		weight = 500000,
		groups = {['mts'] = 3}
	},

	{
		coords = vec3(-4270.7622, 1792.1494, 28.3765),
		name = 'mtslocker4',
		label = 'Privater Spind',
		owner = true,
		slots = 200,
		weight = 500000,
		groups = {['mts'] = 3}
	},

	--MTS---
	
	--The Bar--
	{
		coords = vec3(887.9896, -1040.4138, 35.2422),
		name = 'thebarkuehlschrank',
		label = 'Kühlschrank',
		owner = false,
		slots = 200,
		weight = 500000,
		groups = {['tb'] = 0}
	},
	
	{
		coords = vec3(-717.4448, -2012.2227, 8.8773),
		name = 'thebarkuehlschrank2',
		label = 'Kühlschrank',
		owner = false,
		slots = 200,
		weight = 500000,
		groups = {['tb'] = 0}
	},

	{
		coords = vec3(887.9587, -1035.5079, 35.2422),
		name = 'thebarlager',
		label = 'Lager',
		owner = false,
		slots = 200,
		weight = 500000,
		groups = {['tb'] = 2, ['police'] = 17}
	},
	--Rex Diner--
	
	--Pearls--
	{
		coords = vec3(-1826.2151, -1204.0845, 14.3092),
		name = 'pearlsschrank',
		label = 'Lager',
		owner = false,
		slots = 50,
		weight = 1500000,
		groups = {['pearls'] = 0, ['police'] = 17}
	},
	{
		coords = vec3(-1844.3213, -1198.7065, 14.3092),
		name = 'pearlslager',
		label = 'Kühlung',
		owner = false,
		slots = 200,
		weight = 5000000,
		groups = {['pearls'] = 0, ['police'] = 17}
	},
	{
		coords = vec3(-1837.6031, -1186.4753, 14.3092),
		name = 'pearlslocker',
		label = 'Privater Spind',
		owner = true,
		slots = 25,
		weight = 50000,
		groups = {['pearls'] = 0}
	},
	--Pearls--
	--Burger--
	{
		coords = vec3(88.9296, 293.2731, 110.2095),
		name = 'burgerlager',
		label = 'Lager',
		owner = false,
		slots = 100,
		weight = 2500000,
		groups = {['burger'] = 0, ['police'] = 17}
	},
	{
		coords = vec3(82.9940, 298.9424, 110.2494),
		name = 'burgerbuero',
		label = 'Lager',
		owner = false,
		slots = 100,
		weight = 2500000,
		groups = {['burger'] = 8, ['police'] = 17}
	},
	{
		coords = vec3(84.4835, 294.8980, 110.2095),
		name = 'burgerlocker',
		label = 'Privater Spind',
		owner = true,
		slots = 25,
		weight = 50000,
		groups = {['burger'] = 0}
	},
	--Burger--

	--108--
	{
		coords = vec3(1403.7012, 1135.8116, 114.3718),
		name = '108kühlraum',
		label = 'Gro�es Lager',
		owner = false,
		slots = 300,
		weight = 5000000,
		groups = {['108gmbh'] = 0, ['police'] = 17}
	},
	{
		coords = vec3(1396.9849, 1131.5168, 114.3718),
		name = '108lager2',
		label = 'Lager',
		owner = false,
		slots = 300,
		weight = 5000000,
		groups = {['108gmbh'] = 0, ['police'] = 17}
	},
	{
		coords = vec3(1399.0287, 1148.0592, 114.3816),
		name = '108lager3',
		label = 'Lager',
		owner = false,
		slots = 300,
		weight = 5000000,
		groups = {['108gmbh'] = 0, ['police'] = 17}
	},
	{
		coords = vec3(1406.2543, 1150.5319, 114.3718),
		name = '108lager5',
		label = 'Geldlager',
		owner = false,
		slots = 3,
		weight = 500,
		groups = {['108gmbh'] = 0, ['police'] = 17}
	},
	{
		coords = vec3(1399.7017, 1150.6833, 114.3816),
		name = '108locker',
		label = 'Privater Spind',
		owner = true,
		slots = 25,
		weight = 50000,
		groups = {['108gmbh'] = 0}
	},
	--MAFIA--
	
	--KARTELL--
	{
		coords = vec3(-1791.1860, 438.7740, 128.5076),
		name = 'kartelllager',
		label = 'Lager',
		owner = false,
		slots = 400,
		weight = 5000000,
		groups = {['kartell'] = 0, ['police'] = 17}
	},
	{
		coords = vec3(-1798.3829, 441.4427, 128.5076),
		name = 'kartelllager2',
		label = 'Lager',
		owner = false,
		slots = 400,
		weight = 5000000,
		groups = {['kartell'] = 10, ['police'] = 17}
	},
	{
		coords = vec3(-1812.5721, 430.8959, 128.5075),
		name = 'kartellkuehlschrank',
		label = 'Kühlschrank',
		owner = false,
		slots = 25,
		weight = 50000,
		groups = {['kartell'] = 0}
	},
	{
		coords = vec3(-1819.9062, 432.5003, 128.5076),
		name = 'kartelllocker',
		label = 'Privater Spind',
		owner = true,
		slots = 25,
		weight = 50000,
		groups = {['kartell'] = 0}
	},
	--KARTELL--
	
	--Black9er--
	{
		coords = vec3(-1886.4673, 2062.3225, 140.9839),
		name = 'ninerlager',
		label = '9er-Lager',
		owner = false,
		slots = 200,
		weight = 5000000,
		groups = {['bnr'] = 1, ['police'] = 17}
	},
	{
		coords = vec3(-1874.2844, 2067.1096, 140.9839),
		name = 'ninerlager2',
		label = '9er-Lager2',
		owner = false,
		slots = 200,
		weight = 5000000,
		groups = {['bnr'] = 6, ['police'] = 17}
	},
	{
		coords = vec3(-1869.0614, 2066.2751, 140.9765),
		name = 'ninerkühlschrank',
		label = 'Kühlschrank',
		owner = false,
		slots = 25,
		weight = 50000,
		groups = {['bnr'] = 0}
	},
	{
		coords = vec3(-1887.5582, 2071.8533, 140.9841),
		name = 'ninerlager3',
		label = 'Privates Lager',
		owner = true,
		slots = 25,
		weight = 50000,
		groups = {['bnr'] = 0}
	},
	--Black9er--
	
	--18th Street--
	{
		coords = vec3(671.1237, 904.6116, 242.5300),
		name = 'Calilager',
		label = 'Lager',
		owner = false,
		slots = 200,
		weight = 5000000,
		groups = {['cali'] = 0, ['police'] = 17}
	},
	{
		coords = vec3(648.0072, 924.6987, 247.7799),
		name = 'Calikühl',
		label = 'Lager',
		owner = false,
		slots = 250,
		weight = 500000,
		groups = {['cali'] = 0}
	},
	{
		coords = vec3(673.0347, 908.8014, 242.5301),
		name = 'Calilocker',
		label = 'Privater Spind',
		owner = true,
		slots = 25,
		weight = 50000,
		groups = {['cali'] = 0}
	},
	{
		coords = vec3(690.9123, 921.2959, 247.5802),
		name = 'calilager',
		label = 'Boss Lager',
		owner = false,
		slots = 200,
		weight = 5000000,
		groups = {['cali'] = 12, ['police'] = 17}
	},
	--18th Street--
	
	--Lancer--
	{
		coords = vec3(441.9317, -1491.2836, 29.1531),
		name = 'lancerlager',
		label = 'Lager',
		owner = false,
		slots = 200,
		weight = 10000000,
		groups = {['lancer'] = 0, ['police'] = 17}
	},
	--Lancer--
	
	--FAMILIES--
	{
		coords = vec3(-16.5059, -1430.4274, 31.1015),
		name = 'familieslager',
		label = 'Lager',
		owner = false,
		slots = 200,
		weight = 5000000,
		groups = {['families'] = 0, ['police'] = 17}
	},
	{
		coords = vec3(-10.3596, -1430.2516, 31.1015),
		name = 'familieslager2',
		label = 'Lager',
		owner = false,
		slots = 200,
		weight = 5000000,
		groups = {['families'] = 3, ['police'] = 17}
	},
	{
		coords = vec3(-17.6929, -1432.4955, 31.1015),
		name = 'familieslocker',
		label = 'Privater Spind',
		owner = true,
		slots = 25,
		weight = 50000,
		groups = {['families'] = 0}
	},
	--FAMILIES--


	--VAGOS--
	{
		coords = vec3(343.4600, -2020.4799, 22.3950),
		name = 'vagoslager',
		label = 'Lager',
		owner = false,
		slots = 200,
		weight = 10000000,
		groups = {['vagos'] = 0, ['police'] = 17}
	},
	{
		coords = vec3(345.0005, -2021.9846, 22.3950),
		name = 'vagoslocker',
		label = 'Privater Spind',
		owner = true,
		slots = 25,
		weight = 50000,
		groups = {['vagos'] = 0}
	},
	--VAGOS--
	
	--event--
	{
		coords = vec3(-990.1793, -2048.3174, -2.5785),
		name = 'eventlager',
		label = 'Lager',
		owner = false,
		slots = 200,
		weight = 5000000,
		groups = {['event'] = 0}
	},
	{
		coords = vec3(-1385.2363, -606.5445, 30.3197),
		name = 'eventlager2',
		label = 'Lager',
		owner = false,
		slots = 200,
		weight = 5000000,
		groups = {['event'] = 0}
	},
	--event--
	
	--unicorn--
	{
		coords = vec3(99.3850, -1303.1230, 29.2189),
		name = 'unicornlager',
		label = 'Lager',
		owner = false,
		slots = 100,
		weight = 3000000,
		groups = {['unicorn'] = 0, ['police'] = 17}
	},
	{
		coords = vec3(98.7488, -1287.4475, 29.2189),
		name = 'unicornlager2',
		label = 'Lager2',
		owner = false,
		slots = 100,
		weight = 2000000,
		groups = {['unicorn'] = 0, ['police'] = 17}
	},
	{
		coords = vec3(101.4409, -1306.4584, 29.2189),
		name = 'unicornlocker',
		label = 'Privater Spind',
		owner = true,
		slots = 25,
		weight = 50000,
		groups = {['unicorn'] = 0}
	},
	--unicorn--

	
	--STADTWERKE--
	{
		coords = vec3(1867.8379, 3140.1951, 49.2773),
		name = 'stadtwerkelager',
		label = 'Lager',
		owner = false,
		slots = 200,
		weight = 10000000,
		groups = {['works'] = 0}
	},
	{
		coords = vec3(1847.5349, 3157.1433, 49.2773),
		name = 'stadtwerkelager2',
		label = 'Lager',
		owner = false,
		slots = 100,
		weight = 5000000,
		groups = {['works'] = 4}
	},
	{
		coords = vec3(1872.4302, 3145.3689, 49.2774),
		name = 'stadtwerkelocker',
		label = 'Privater Spind',
		owner = true,
		slots = 25,
		weight = 50000,
		groups = {['works'] = 0}
	},
	--STADTWERKE--
	
	--MECHANIKER--
	{
		coords = vec3(-1141.8293, -2031.7462, 13.1983),
		name = 'performancelager1',
		label = 'Performance Lager',
		owner = false,
		slots = 200,
		weight = 1000000,
		groups = {['mip'] = 0}
	},
	{
		coords = vec3(-1139.7896, -2029.5391, 13.1983),
		name = 'performancelager2',
		label = 'Performance Lager 2',
		owner = false,
		slots = 200,
		weight = 1000000,
		groups = {['mip'] = 0}
	},
	{
		coords = vec3(-1136.1471, -2031.9099, 13.1982),
		name = 'ossilocker',
		label = 'Privater Spind',
		owner = true,
		slots = 25,
		weight = 500,
		groups = {['mip'] = 0}
	},
	--MECHANIKER--
	
	--Autohaus--
	{
		coords = vec3(-1126.2891, -1701.7043, 4.4604),
		name = 'ahlager',
		label = 'Lager',
		owner = false,
		slots = 200,
		weight = 10000000,
		groups = {['cardealer'] = 0}
	},
	{
		coords = vec3(-1125.8297, -1699.5133, 4.4604),
		name = 'ahlocker',
		label = 'Privater Spind',
		owner = true,
		slots = 25,
		weight = 50000,
		groups = {['cardealer'] = 0}
	},
	--Autohaus--
	
	--AMR--
	{
		coords = vec3(-724.4955, 317.2364, 85.3479),
		name = 'amrlager',
		label = 'Lager',
		owner = false,
		slots = 200,
		weight = 5000000,
		groups = {['ambulance'] = 5}
	},
	{
		coords = vec3(-681.5231, 329.2279, 83.0831),
		name = 'amrlager2',
		label = 'Lager',
		owner = false,
		slots = 200,
		weight = 5000000,
		groups = {['ambulance'] = 0}
	},
	{
		coords = vec3(-673.8638, 339.2386, 83.0832),
		name = 'amrlager3',
		label = 'Lager',
		owner = false,
		slots = 200,
		weight = 5000000,
		groups = {['ambulance'] = 0}
	},
	{
		coords = vec3(-674.8107, 337.8580, 83.0832),
		name = 'amrlocker',
		label = 'Privater Spind',
		owner = true,
		slots = 25,
		weight = 50000,
		groups = {['ambulance'] = 0}
	},
	{
		coords = vec3(-658.7299, 314.7301, 92.7443),
		name = 'amrlocker2',
		label = 'Privater Spind',
		owner = true,
		slots = 25,
		weight = 50000,
		groups = {['ambulance'] = 0}
	},
	{
		coords = vec3(-678.8383, 316.0299, 92.7444),
		name = 'amrkuehlschrank',
		label = 'Kühlschrank',
		owner = false,
		slots = 25,
		weight = 50000,
		groups = {['ambulance'] = 18}
	},
	--AMR--
	
	--FD--
	{
		coords = vec3(-1700.1394, 49.3589, 67.5478),
		name = 'fdlager',
		label = 'Lager',
		owner = false,
		slots = 200,
		weight = 2500000,
		groups = {['fire'] = 0}
	},
	{
		coords = vec3(-1702.3792, 49.5270, 67.5478),
		name = 'fdlager2',
		label = 'Lager',
		owner = false,
		slots = 200,
		weight = 2500000,
		groups = {['fire'] = 0}
	},
	{
		coords = vec3(-1716.3323, 67.7050, 67.5477),
		name = 'fdlager3',
		label = 'Lager',
		owner = false,
		slots = 200,
		weight = 2500000,
		groups = {['fire'] = 6}
	},
	{
		coords = vec3(-1711.5011, 73.4227, 67.5478),
		name = 'fdlocker',
		label = 'Privater Spind',
		owner = true,
		slots = 35,
		weight = 50000,
		groups = {['fire'] = 0}
	},
	{
		coords = vec3(-1715.8538, 69.5018, 67.5477),
		name = 'fdkuehlschrank',
		label = 'Kühlschrank',
		owner = false,
		slots = 25,
		weight = 50000,
		groups = {['fire'] = 0}
	},
	--FD--
	
	--TAXI--
	{
		coords = vec3(-2028.5375, -478.6537, 11.8009),
		name = 'taxilager',
		label = 'Lager',
		owner = false,
		slots = 200,
		weight = 10000000,
		groups = {['taxi'] = 0}
	},
	{
		coords = vec3(-2034.0493, -480.4908, 11.8009),
		name = 'taxilocker',
		label = 'Privater Spind',
		owner = true,
		slots = 25,
		weight = 50000,
		groups = {['taxi'] = 0}
	},
	--TAXI--
	
	--MAKLER--
	{
		coords = vec3(-846.6050, -341.3800, 44.7110),
		name = 'maklerlager',
		label = 'Lager',
		owner = false,
		slots = 200,
		weight = 10000000,
		groups = {['makler'] = 0}
	},
	{
		coords = vec3(-848.6014, -342.4500, 44.7110),
		name = 'maklerlocker',
		label = 'Privater Spind',
		owner = true,
		slots = 25,
		weight = 50000,
		groups = {['makler'] = 0}
	},
	--MAKLER--
	
	--ANWALT--
	{
		coords = vec3(-896.7117, -453.8634, 109.5231),
		name = 'anwaltlager',
		label = 'Lager',
		owner = false,
		slots = 200,
		weight = 10000000,
		groups = {['avocat'] = 0}
	},
	{
		coords = vec3(-899.1940, -437.2217, 109.5231),
		name = 'anwaltlocker',
		label = 'Privater Spind',
		owner = true,
		slots = 25,
		weight = 50000,
		groups = {['avocat'] = 0}
	},
	--ANWALT--
	
	--SECURITY--
	{
		coords = vec3(854.2652, -1318.1516, 24.3204),
		name = 'securitylager',
		label = 'Lager',
		owner = false,
		slots = 200,
		weight = 10000000,
		groups = {['security'] = 0}
	},
	{
		coords = vec3(830.2297, -1308.1525, 28.2333),
		name = 'securitylocker',
		label = 'Privater Spind',
		owner = true,
		slots = 25,
		weight = 50000,
		groups = {['security'] = 0}
	},
	--SECURITY--
	
	--UNICORN--
	--[[{
		coords = vec3(94.0379, -1290.9835, 29.2636),
		name = 'unicornlager',
		label = 'Lager',
		owner = false,
		slots = 200,
		weight = 10000000,
		groups = {['unicorn'] = 0}
	},
	{
		coords = vec3(106.6497, -1299.5747, 28.7691),
		name = 'unicornlocker',
		label = 'Privater Spind',
		owner = true,
		slots = 25,
		weight = 50000,
		groups = {['unicorn'] = 0}
	},
	--UNICORN--
	
	--NEWS--
	{
		coords = vec3(-570.4075, -935.9691, 23.8692),
		name = 'newslager',
		label = 'Lager',
		owner = false,
		slots = 200,
		weight = 10000000,
		groups = {['news'] = 0}
	},
	{
		coords = vec3(-578.2875, -924.1932, 32.5247),
		name = 'newslocker',
		label = 'Privater Spind',
		owner = true,
		slots = 25,
		weight = 50000,
		groups = {['news'] = 0}
	},
	--NEWS--]]
	
	--CLUB--
	{
		coords = vec3(-1385.2712, -606.5010, 30.3197),
		name = 'clublager',
		label = 'Lager',
		owner = false,
		slots = 200,
		weight = 10000000,
		groups = {['club'] = 0}
	},
	{
		coords = vec3(-1386.3354, -627.4016, 30.8197),
		name = 'clublocker',
		label = 'Privater Spind',
		owner = true,
		slots = 25,
		weight = 50000,
		groups = {['club'] = 0}
	},
	--CLUB--
        --ASV--
	{
		coords = vec3(475.0752, -996.1573, 26.2733),
		name = 'lspdaservaten',
		label = 'Police Aservaten Kammer',
		owner = false,
		slots = 200,
		weight = 500000,
		groups = {['police'] = 0, ['mts'] = 0, ['unemployed'] = 0, ['tb'] = 0, ['jjc'] = 0, ['108'] = 0, ['hls'] = 0, ['lssd'] = 0, ['sahp'] = 0, ['usms'] = 0, ['usss'] = 0, ['doj'] = 0, ['sc'] = 0, ['fire'] = 0, ['ambulance'] = 0,}
	},

	{
		coords = vec3(-452.8205, 5999.6699, 37.0083),
		name = 'lssdaservaten',
		label = 'Sheriff Aservaten Kammer',
		owner = false,
		slots = 200,
		weight = 500000,
		groups = {['police'] = 0, ['mts'] = 0, ['unemployed'] = 0, ['tb'] = 0, ['jjc'] = 0, ['108'] = 0, ['hls'] = 0, ['lssd'] = 0, ['sahp'] = 0, ['usms'] = 0, ['usss'] = 0, ['doj'] = 0, ['sc'] = 0, ['fire'] = 0, ['ambulance'] = 0,}
	},

	{
		coords = vec3(-823.2480, 5381.8521, 30.8901), 
		name = 'sahpaservaten',
		label = 'Highway Patrol Aservaten Kammer',
		owner = false,
		slots = 200,
		weight = 500000,
		groups = {['police'] = 0, ['mts'] = 0, ['unemployed'] = 0, ['tb'] = 0, ['jjc'] = 0, ['108'] = 0, ['hls'] = 0, ['lssd'] = 0, ['sahp'] = 0, ['usms'] = 0, ['usss'] = 0, ['doj'] = 0, ['sc'] = 0, ['fire'] = 0, ['ambulance'] = 0,}
	},

}