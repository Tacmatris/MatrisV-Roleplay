ESX = nil

TriggerEvent('esx:getSharedObject', function(obj) ESX = obj end)

function getMaximumGrade(jobname)
	local result = MySQL.Sync.fetchAll('SELECT * FROM job_grades WHERE job_name = @jobname ORDER BY `grade` DESC ;', {
		['@jobname'] = jobname
	})

	if result[1] ~= nil then
		return result[1].grade
	end

	return nil
end

Webhook2                    = "DISCORD_WEBHOOK_HERE"

-- Absicherung --
-- Jeder Client kann jedes Server-Event mit beliebigen Werten auslösen. Was das Menü anzeigt, schützt
-- deshalb nicht: Rechte und Werte werden hier geprüft.

local MENU_ADMINS = {admin = true}
local WAYPOINT_ADMINS = {mod = true, admin = true, superadmin = true, owner = true}
local MAX_AMOUNT = 99999999
local MAX_BOSS_DISTANCE = 10.0 -- im Menü sind es 3 Meter, der Rest ist Spielraum für Verzögerung

-- Jobs, die auch unterhalb von "boss" die Geschäftsführung öffnen dürfen: bossJobs[job] = Mindestrang.
-- Admins pflegen die Liste im Menü, gespeichert wird sie in der Datenbank.
local bossJobs = {}

MySQL.ready(function()
	MySQL.Async.execute('CREATE TABLE IF NOT EXISTS personalmenu_boss_jobs (job VARCHAR(50) NOT NULL PRIMARY KEY, min_grade INT NOT NULL)', {}, function()
		MySQL.Async.fetchAll('SELECT job, min_grade FROM personalmenu_boss_jobs', {}, function(result)
			for _, row in ipairs(result or {}) do
				bossJobs[row.job] = tonumber(row.min_grade)
			end
		end)
	end)
end)

local function canManage(xPlayer)
	if xPlayer.job.grade_name == 'boss' then return true end

	local minGrade = bossJobs[xPlayer.job.name]
	return minGrade ~= nil and tonumber(xPlayer.job.grade) >= minGrade
end

local reported = {}

-- Meldet einen unerlaubten Aufruf in der Konsole, pro Spieler und Event nur einmal
local function reportDenied(src, event)
	reported[src] = reported[src] or {}
	if reported[src][event] then return end

	reported[src][event] = true
	print(('[Personalmenu] Abgelehnt: %s (ID %s) hat "%s" ohne Berechtigung ausgelöst'):format(GetPlayerName(src) or '?', src, event))
end

local lastAnnouncement = {}

AddEventHandler('playerDropped', function()
	reported[source] = nil
	lastAnnouncement[source] = nil
end)

local function getAdmin(src, event, groups)
	local xPlayer = ESX.GetPlayerFromId(src)

	if xPlayer ~= nil and (groups or MENU_ADMINS)[xPlayer.getGroup()] then
		return xPlayer
	end

	reportDenied(src, event)
	return nil
end

local function isNear(src, target)
	-- Positionen kennt der Server nur mit OneSync
	if GetConvar('onesync', 'off') == 'off' then return true end

	return #(GetEntityCoords(GetPlayerPed(src)) - GetEntityCoords(GetPlayerPed(target))) <= MAX_BOSS_DISTANCE
end

-- Gibt Boss und Zielspieler zurück, wenn der Boss diese Person verwalten darf
local function getBossAndTarget(src, target, event, sameJob)
	local boss = ESX.GetPlayerFromId(src)

	if boss == nil or not canManage(boss) then
		reportDenied(src, event)
		return nil
	end

	target = tonumber(target)
	local employee = target and ESX.GetPlayerFromId(target)

	if not employee or target == src or not isNear(src, target) then
		TriggerClientEvent('esx:showNotification', src, 'Kein Spieler in der Nähe')
		return nil
	end

	if sameJob and boss.job.name ~= employee.job.name then
		TriggerClientEvent('esx:showNotification', src, 'Du hast keine ~r~Erlaubnis~w~ dafür')
		return nil
	end

	-- Wer nicht selbst "boss" ist, verwaltet nur Leute unter dem eigenen Rang. Sonst könnte er den Boss feuern.
	if sameJob and boss.job.grade_name ~= 'boss' and tonumber(employee.job.grade) >= tonumber(boss.job.grade) then
		TriggerClientEvent('esx:showNotification', src, 'Diese Person steht im Rang nicht unter dir')
		return nil
	end

	return boss, employee
end

local function readAmount(value)
	local amount = tonumber(value)

	-- amount ~= amount erkennt NaN
	if amount == nil or amount ~= amount or amount < 1 or amount > MAX_AMOUNT then
		return nil
	end

	return math.floor(amount)
end

-- Text von Clients kürzen und Backticks entfernen, damit niemand den Discord-Codeblock verlässt
local function clean(value, maxLength)
	return (tostring(value):gsub('[`\r\n]', ''):sub(1, maxLength or 60))
end

local function sendLog(title, text)
	if Webhook2 == 'DISCORD_WEBHOOK_HERE' then return end

	PerformHttpRequest(Webhook2, function(e, r, h) end, 'POST', json.encode({
		['username'] = title,
		['content'] = '```diff\n+ ' .. text .. ' ```'
	}), {['Content-Type'] = 'application/json'})
end

ESX.RegisterServerCallback('KorioZ-PersonalMenu:Bill_getBills', function(source, cb)
	local xPlayer = ESX.GetPlayerFromId(source)

	-- Ohne esx_billing fehlt meist auch die Tabelle, und die Abfrage käme nie zurück
	if xPlayer == nil or GetResourceState('esx_billing') ~= 'started' then return cb({}) end

	MySQL.Async.fetchAll('SELECT * FROM billing WHERE identifier = @identifier', {
		['@identifier'] = xPlayer.identifier
	}, function(result)
		local bills = {}

		for _, bill in ipairs(result or {}) do
			-- Manche Versionen löschen bezahlte Rechnungen nicht, sondern haken sie nur ab
			if bill.paid ~= true and bill.paid ~= 1 then
				bills[#bills + 1] = {id = bill.id, label = bill.label, amount = bill.amount}
			end
		end

		cb(bills)
	end)
end)

-- Spielzeit --
-- Zählt ab dem ersten Start dieser Version, weil ESX selbst keine Spielzeit speichert
local PLAYTIME_SAVE_INTERVAL = 5 * 60 * 1000
local sessions = {}

local function savePlaytime(src)
	local session = sessions[src]
	if session == nil then return end

	local now = os.time()
	local seconds = now - session.since
	session.since = now

	if seconds <= 0 then return end

	MySQL.Async.execute('INSERT INTO personalmenu_playtime (identifier, seconds) VALUES (@identifier, @seconds) ON DUPLICATE KEY UPDATE seconds = seconds + @seconds', {
		['@identifier'] = session.identifier,
		['@seconds'] = seconds
	})
end

local function startSession(src, identifier)
	if sessions[src] ~= nil and sessions[src].identifier == identifier then return end

	-- Beim Wechsel des Charakters zählt die Zeit bis hier noch für den alten
	savePlaytime(src)
	sessions[src] = {identifier = identifier, since = os.time()}
end

local function endSession(src)
	savePlaytime(src)
	sessions[src] = nil
end

AddEventHandler('esx:playerLoaded', function(playerId, xPlayer)
	xPlayer = xPlayer or ESX.GetPlayerFromId(playerId)
	if xPlayer ~= nil then startSession(tonumber(playerId), xPlayer.identifier) end
end)

AddEventHandler('esx:playerLogout', function(playerId)
	endSession(tonumber(playerId))
end)

AddEventHandler('playerDropped', function()
	endSession(source)
end)

MySQL.ready(function()
	MySQL.Async.execute('CREATE TABLE IF NOT EXISTS personalmenu_playtime (identifier VARCHAR(100) NOT NULL PRIMARY KEY, seconds INT UNSIGNED NOT NULL DEFAULT 0)', {}, function()
		Citizen.CreateThread(function()
			while true do
				-- Nach einem Neustart des Scripts sind schon Spieler da, für die kein playerLoaded mehr kommt
				for _, playerId in ipairs(GetPlayers()) do
					local xPlayer = ESX.GetPlayerFromId(tonumber(playerId))
					if xPlayer ~= nil then startSession(tonumber(playerId), xPlayer.identifier) end
				end

				for src in pairs(sessions) do
					savePlaytime(src)
				end

				Citizen.Wait(PLAYTIME_SAVE_INTERVAL)
			end
		end)
	end)
end)

-- Spielerinfo --
-- Fragt das laufende Handy-Script. pcall, weil ältere Versionen nicht jeden Export haben.
local function getNumberFromPhoneScript(src, identifier)
	local calls = {
		{'roadphone', function() return exports['roadphone']:GetPhoneNumberBySource(src) end},
		{'roadphone', function() return exports['roadphone']:getNumberFromIdentifier(identifier) end},
		{'lb-phone', function() return exports['lb-phone']:GetEquippedPhoneNumber(src) end}
	}

	for _, call in ipairs(calls) do
		if GetResourceState(call[1]) == 'started' then
			local ok, number = pcall(call[2])
			if ok and number ~= nil and number ~= false and number ~= '' then return tostring(number) end
		end
	end

	return nil
end

ESX.RegisterServerCallback('KorioZ-PersonalMenu:getPlayerInfo', function(source, cb)
	local src = source
	local xPlayer = ESX.GetPlayerFromId(src)
	if xPlayer == nil then return cb(false) end

	local identifier = xPlayer.identifier

	MySQL.Async.fetchAll('SELECT seconds FROM personalmenu_playtime WHERE identifier = @identifier', {['@identifier'] = identifier}, function(result)
		local seconds = result and result[1] and tonumber(result[1].seconds) or 0
		local session = sessions[src]

		if session ~= nil and session.identifier == identifier then
			seconds = seconds + os.time() - session.since
		end

		local number = getNumberFromPhoneScript(src, identifier)
		if number ~= nil then
			cb({playtime = seconds, phone = number})
			return
		end

		-- Viele ESX-Handys speichern die Nummer in users. SELECT *, weil die Spalte nicht überall existiert.
		MySQL.Async.fetchAll('SELECT * FROM users WHERE identifier = @identifier', {['@identifier'] = identifier}, function(users)
			number = users and users[1] and users[1].phone_number
			cb({playtime = seconds, phone = number and tostring(number) or nil})
		end)
	end)
end)

ESX.RegisterServerCallback('KorioZ-PersonalMenu:Admin_getUsergroup', function(source, cb)
	local xPlayer = ESX.GetPlayerFromId(source)

	if xPlayer ~= nil then
		local playerGroup = xPlayer.getGroup()

		if playerGroup ~= nil then 
			cb(playerGroup)
		else
			cb(nil)
		end
	else
		cb(nil)
	end
end)

-- Admin Menu --
RegisterServerEvent('KorioZ-PersonalMenu:Admin_BringS')
AddEventHandler('KorioZ-PersonalMenu:Admin_BringS', function(plyId, plyPedCoords)
	if getAdmin(source, 'Admin_BringS') == nil then return end

	-- Nur ein einzelner Spieler: -1 würde sonst alle auf dem Server teleportieren
	local target = tonumber(plyId)
	if target == nil or ESX.GetPlayerFromId(target) == nil then
		TriggerClientEvent('esx:showNotification', source, 'Kein Spieler mit dieser ID')
		return
	end

	if type(plyPedCoords) ~= 'vector3' then return end

	TriggerClientEvent('KorioZ-PersonalMenu:Admin_BringC', target, plyPedCoords)
end)

local function registerGiveMoney(event, title, label, give)
	RegisterServerEvent('KorioZ-PersonalMenu:' .. event)
	AddEventHandler('KorioZ-PersonalMenu:' .. event, function(money)
		local xPlayer = getAdmin(source, event)
		if xPlayer == nil then return end

		local amount = readAmount(money)
		if amount == nil then
			TriggerClientEvent('esx:showNotification', xPlayer.source, 'Betrag ungültig')
			return
		end

		give(xPlayer, amount)
		TriggerClientEvent('esx:showNotification', xPlayer.source, ('Du hast dir $%s %s gegeben'):format(amount, label))
		sendLog(title, ('%s hat sich %s gegeben: %s$'):format(clean(xPlayer.name), label, amount))
	end)
end

registerGiveMoney('Admin_giveCash', 'Geld', 'Bargeld', function(xPlayer, amount) xPlayer.addMoney(amount) end)
registerGiveMoney('Admin_giveBank', 'Bank', 'Bankgeld', function(xPlayer, amount) xPlayer.addAccountMoney('bank', amount) end)
registerGiveMoney('Admin_giveDirtyMoney', 'Schwarzgeld', 'Schwarzgeld', function(xPlayer, amount) xPlayer.addAccountMoney('black_money', amount) end)

-- Grade Menu --
RegisterServerEvent('KorioZ-PersonalMenu:Boss_promouvoirplayer')
AddEventHandler('KorioZ-PersonalMenu:Boss_promouvoirplayer', function(target)
	local src = source
	local boss, employee = getBossAndTarget(src, target, 'Boss_promouvoirplayer', true)
	if boss == nil then return end

	local maximum = tonumber(getMaximumGrade(boss.job.name))

	-- Die Datenbankabfrage dauert. Danach neu prüfen, sonst zählen schnelle Klicks mit dem alten Rang.
	boss, employee = getBossAndTarget(src, target, 'Boss_promouvoirplayer', true)
	if boss == nil then return end

	local grade = tonumber(employee.job.grade)

	if maximum == nil or grade >= maximum - 1 then
		TriggerClientEvent('esx:showNotification', src, 'Du brauchst eine Genehmigung von der ~r~Regierung~w~')
		return
	end

	if boss.job.grade_name ~= 'boss' and grade + 1 >= tonumber(boss.job.grade) then
		TriggerClientEvent('esx:showNotification', src, 'Du kannst nur bis unter deinen eigenen Rang befördern')
		return
	end

	employee.setJob(employee.job.name, grade + 1)

	TriggerClientEvent('esx:showNotification', src, 'Du hast ' .. employee.name .. ' ~g~befördert~w~')
	TriggerClientEvent('esx:showNotification', employee.source, 'Du wurdest von ' .. boss.name .. ' ~g~befördert~w~')
end)

RegisterServerEvent('KorioZ-PersonalMenu:Boss_destituerplayer')
AddEventHandler('KorioZ-PersonalMenu:Boss_destituerplayer', function(target)
	local src = source
	local boss, employee = getBossAndTarget(src, target, 'Boss_destituerplayer', true)
	if boss == nil then return end

	local grade = tonumber(employee.job.grade)

	if grade <= 0 then
		TriggerClientEvent('esx:showNotification', src, 'Du kannst nicht weiter ~r~degradieren~w~')
		return
	end

	employee.setJob(employee.job.name, grade - 1)

	TriggerClientEvent('esx:showNotification', src, 'Du hast ' .. employee.name .. ' ~r~degradiert~w~')
	TriggerClientEvent('esx:showNotification', employee.source, 'Du wurdest von ' .. boss.name .. ' ~r~degradiert~w~')
end)

-- Job und Rang kommen nicht vom Client: eingestellt wird immer im eigenen Job auf dem untersten Rang
RegisterServerEvent('KorioZ-PersonalMenu:Boss_recruterplayer')
AddEventHandler('KorioZ-PersonalMenu:Boss_recruterplayer', function(target)
	local src = source
	local boss, employee = getBossAndTarget(src, target, 'Boss_recruterplayer', false)
	if boss == nil then return end

	-- Sonst würde "Einstellen" einen Kollegen auf den untersten Rang zurücksetzen
	if employee.job.name == boss.job.name then
		TriggerClientEvent('esx:showNotification', src, employee.name .. ' arbeitet schon hier')
		return
	end

	employee.setJob(boss.job.name, 0)

	TriggerClientEvent('esx:showNotification', src, 'Du hast ' .. employee.name .. ' ~g~eingestellt~w~')
	TriggerClientEvent('esx:showNotification', employee.source, 'Du wurdest von ' .. boss.name .. ' ~g~eingestellt~w~')
end)

RegisterServerEvent('KorioZ-PersonalMenu:Boss_virerplayer')
AddEventHandler('KorioZ-PersonalMenu:Boss_virerplayer', function(target)
	local src = source
	local boss, employee = getBossAndTarget(src, target, 'Boss_virerplayer', true)
	if boss == nil then return end

	employee.setJob('unemployed', 0)

	TriggerClientEvent('esx:showNotification', src, 'Du hast ' .. employee.name .. ' ~r~gekündigt~w~')
	TriggerClientEvent('esx:showNotification', employee.source, 'Du wurdest von ' .. boss.name .. ' ~r~gekündigt~w~')
end)

-- Durchsage an alle Mitarbeiter im eigenen Job --
local MAX_ANNOUNCEMENT = 150
local ANNOUNCEMENT_PAUSE = 30 -- Sekunden

RegisterServerEvent('KorioZ-PersonalMenu:Boss_announce')
AddEventHandler('KorioZ-PersonalMenu:Boss_announce', function(text)
	local src = source
	local boss = ESX.GetPlayerFromId(src)

	if boss == nil or not canManage(boss) then
		reportDenied(src, 'Boss_announce')
		return
	end

	if type(text) ~= 'string' or #text > MAX_ANNOUNCEMENT * 4 then return end

	-- ~ und < sind Steuerzeichen für Farben und Bilder in den Meldungen
	text = text:gsub('[%c~<>]', ' '):match('^%s*(.-)%s*$')
	local length = utf8.len(text)
	if length == nil or length == 0 or length > MAX_ANNOUNCEMENT then return end

	local wait = (lastAnnouncement[src] or -ANNOUNCEMENT_PAUSE) + ANNOUNCEMENT_PAUSE - os.time()
	if wait > 0 then
		TriggerClientEvent('esx:showNotification', src, ('Warte noch %s Sekunden bis zur nächsten Durchsage'):format(wait))
		return
	end
	lastAnnouncement[src] = os.time()

	local count = 0
	for _, playerId in ipairs(GetPlayers()) do
		local employee = ESX.GetPlayerFromId(tonumber(playerId))

		if employee ~= nil and employee.source ~= src and employee.job.name == boss.job.name then
			count = count + 1
			TriggerClientEvent('esx:showNotification', employee.source, ('~o~Durchsage von %s~w~~n~%s'):format(boss.name, text))
		end
	end

	if count == 0 then
		lastAnnouncement[src] = nil
		TriggerClientEvent('esx:showNotification', src, 'Außer dir ist kein Mitarbeiter online')
		return
	end

	TriggerClientEvent('esx:showNotification', src, ('Durchsage an %s Mitarbeiter gesendet'):format(count))
	sendLog('Durchsage', ('%s an %s: %s'):format(clean(boss.name), clean(boss.job.name), clean(text, 600)))
end)

-- Daten für das Menü --

-- Alle Jobs mit ihren Rängen, dazu der Mindestrang für die Geschäftsführung, falls eingetragen
local function getJobs(cb)
	MySQL.Async.fetchAll('SELECT name, label FROM jobs ORDER BY label', {}, function(jobs)
		MySQL.Async.fetchAll('SELECT job_name, grade, label FROM job_grades ORDER BY grade', {}, function(grades)
			local list, byName = {}, {}

			for _, job in ipairs(jobs or {}) do
				if job.name ~= 'unemployed' then
					local entry = {name = job.name, label = job.label, minGrade = bossJobs[job.name], grades = {}}
					byName[job.name] = entry
					list[#list + 1] = entry
				end
			end

			for _, grade in ipairs(grades or {}) do
				local entry = byName[grade.job_name]
				if entry ~= nil then
					entry.grades[#entry.grades + 1] = {grade = tonumber(grade.grade), label = grade.label}
				end
			end

			cb(list)
		end)
	end)
end

ESX.RegisterServerCallback('KorioZ-PersonalMenu:getMenuData', function(source, cb)
	local xPlayer = ESX.GetPlayerFromId(source)

	if xPlayer == nil then
		cb({})
		return
	end

	local data = {group = xPlayer.getGroup(), canManage = canManage(xPlayer)}

	if data.canManage then
		TriggerEvent('esx_addonaccount:getSharedAccount', 'society_' .. xPlayer.job.name, function(account)
			data.societyMoney = account and account.money
		end)
	end

	if not MENU_ADMINS[data.group] then
		cb(data)
		return
	end

	getJobs(function(jobs)
		data.jobs = jobs
		cb(data)
	end)
end)

-- Geschäftsführung für Jobs freigeben --
ESX.RegisterServerCallback('KorioZ-PersonalMenu:Admin_setBossJob', function(source, cb, jobName, minGrade)
	local src = source
	local xPlayer = getAdmin(src, 'Admin_setBossJob')
	if xPlayer == nil then return cb(false) end

	minGrade = tonumber(minGrade)

	getJobs(function(jobs)
		for _, job in ipairs(jobs) do
			for _, grade in ipairs(job.grades) do
				if job.name == jobName and grade.grade == minGrade then
					bossJobs[jobName] = minGrade
					MySQL.Async.execute('REPLACE INTO personalmenu_boss_jobs (job, min_grade) VALUES (@job, @grade)', {
						['@job'] = jobName,
						['@grade'] = minGrade
					})

					TriggerClientEvent('esx:showNotification', src, ('%s: Geschäftsführung ab Rang %s'):format(job.label, grade.label))
					sendLog('Geschäftsführung', ('%s hat %s ab Rang %s freigegeben'):format(clean(xPlayer.name), clean(job.label), clean(grade.label)))
					cb(true)
					return
				end
			end
		end

		TriggerClientEvent('esx:showNotification', src, 'Diesen Job oder Rang gibt es nicht')
		cb(false)
	end)
end)

ESX.RegisterServerCallback('KorioZ-PersonalMenu:Admin_removeBossJob', function(source, cb, jobName)
	local xPlayer = getAdmin(source, 'Admin_removeBossJob')
	if xPlayer == nil or bossJobs[jobName] == nil then return cb(false) end

	bossJobs[jobName] = nil
	MySQL.Async.execute('DELETE FROM personalmenu_boss_jobs WHERE job = @job', {['@job'] = jobName})

	TriggerClientEvent('esx:showNotification', source, 'Job entfernt. Nur der Rang Boss hat dort noch Zugriff.')
	sendLog('Geschäftsführung', ('%s hat die Freigabe für %s entfernt'):format(clean(xPlayer.name), clean(jobName)))
	cb(true)
end)

-- Discord-Logs --
-- Diese Events schreiben nur mit. Auch das dürfen nur Admins, sonst kann jeder falsche Logs schicken.
local function registerLog(event, title, groups, getText)
	RegisterServerEvent('KorioZ-PersonalMenu:' .. event)
	AddEventHandler('KorioZ-PersonalMenu:' .. event, function(...)
		local xPlayer = getAdmin(source, event, groups)
		if xPlayer == nil then return end

		sendLog(title, clean(xPlayer.name) .. ' ' .. getText(...))
	end)
end

registerLog('repair', 'Reperatur', MENU_ADMINS, function() return 'hat sein Fahrzeug repariert' end)
registerLog('vehiclespawn', 'Fahrzeug Spawner', MENU_ADMINS, function(name) return 'hat ein Fahrzeug gespawnt: ' .. clean(name) end)
registerLog('godmode', 'Godmode', MENU_ADMINS, function() return 'ist in den Godmode gegangen' end)
registerLog('ghostmode', 'Unsichtbarkeitsmodus', MENU_ADMINS, function() return 'ist in den Unsichtbarkeitsmodus gegangen' end)
registerLog('admin_noclipon', 'No Clip', MENU_ADMINS, function() return 'ist ins NoClip gegangen' end)
registerLog('revive_log', 'Revive', MENU_ADMINS, function(plyId) return 'hat ' .. clean(plyId) .. ' wiederbelebt' end)
registerLog('WaypointHandle', 'Wegpunkt Teleport', WAYPOINT_ADMINS, function(_, x, y)
	return ('hat sich zum Wegpunkt teleportiert: x=%s y=%s'):format(clean(x), clean(y))
end)
