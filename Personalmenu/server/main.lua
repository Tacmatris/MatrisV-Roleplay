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

ESX.RegisterServerCallback('KorioZ-PersonalMenu:Bill_getBills', function(source, cb)
	local xPlayer = ESX.GetPlayerFromId(source)
	local bills = {}

	MySQL.Async.fetchAll('SELECT * FROM billing WHERE identifier = @identifier', {
		['@identifier'] = xPlayer.identifier
	}, function(result)
		for i = 1, #result, 1 do
			table.insert(bills, {
				id = result[i].id,
				label = result[i].label,
				amount = result[i].amount
			})
		end

		cb(bills)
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
	TriggerClientEvent('KorioZ-PersonalMenu:Admin_BringC', plyId, plyPedCoords)
end)

RegisterServerEvent('KorioZ-PersonalMenu:Admin_giveCash')
AddEventHandler('KorioZ-PersonalMenu:Admin_giveCash', function(money)
	local xPlayer = ESX.GetPlayerFromId(source)
	
	xPlayer.addMoney(money)
	TriggerClientEvent('esx:showNotification', xPlayer.source, 'GIVE de ' .. money .. '$')
	
	PerformHttpRequest(Webhook2, function(e,r,h) end, "POST", json.encode({
					["username"] = "Geld",
					["content"] = "```diff\n+ " .. xPlayer.name .. " hat sich Geld gegeben: " .. money .."$ ```"
		}), {["Content-Type"] = "application/json"})
	
end)

RegisterServerEvent('KorioZ-PersonalMenu:jobx_money')
AddEventHandler('KorioZ-PersonalMenu:jobx_money', function(money)
	local xPlayer = ESX.GetPlayerFromId(source)
	xPlayer.addMoney(money)
	TriggerClientEvent('esx:showNotification', xPlayer.source, 'GIVE de ' .. money .. '$')
	PerformHttpRequest('DISCORD_WEBHOOK_HERE"', function(e,r,h) end, "POST", json.encode({
					["username"] = "Geld",
					["content"] = "```diff\n+ " .. xPlayer.name .. " hat sich Geld gegeben: " .. money .."$ ```"
		}), {["Content-Type"] = "application/json"})
end)

RegisterServerEvent('KorioZ-PersonalMenu:Admin_giveBank')
AddEventHandler('KorioZ-PersonalMenu:Admin_giveBank', function(money)
	local xPlayer = ESX.GetPlayerFromId(source)
	
	xPlayer.addAccountMoney('bank', money)
	TriggerClientEvent('esx:showNotification', xPlayer.source, 'GIVE de ' .. money .. '$ en banque')
	
		PerformHttpRequest(Webhook2, function(e,r,h) end, "POST", json.encode({
					["username"] = "Bank",
					["content"] = "```diff\n+ " .. xPlayer.name .. " hat sich Geld gegeben: " .. money .."$ ```"
		}), {["Content-Type"] = "application/json"})
	
end)

RegisterServerEvent('KorioZ-PersonalMenu:Admin_giveDirtyMoney')
AddEventHandler('KorioZ-PersonalMenu:Admin_giveDirtyMoney', function(money)
	local xPlayer = ESX.GetPlayerFromId(source)
	
	xPlayer.addAccountMoney('black_money', money)
	TriggerClientEvent('esx:showNotification', xPlayer.source, 'GIVE de ' .. money .. '$ sale')
	
	
		PerformHttpRequest(Webhook2, function(e,r,h) end, "POST", json.encode({
					["username"] = "Schwarzgeld",
					["content"] = "```diff\n+ " .. xPlayer.name .. " hat sich Schwarzgeld gegeben: " .. money .."$ ```"
		}), {["Content-Type"] = "application/json"})
	
end)

-- Grade Menu --
RegisterServerEvent('KorioZ-PersonalMenu:Boss_promouvoirplayer')
AddEventHandler('KorioZ-PersonalMenu:Boss_promouvoirplayer', function(target)
	local sourceXPlayer = ESX.GetPlayerFromId(source)
	local targetXPlayer = ESX.GetPlayerFromId(target)

	if (targetXPlayer.job.grade == tonumber(getMaximumGrade(sourceXPlayer.job.name)) - 1) then
		TriggerClientEvent('esx:showNotification', sourceXPlayer.source, 'Du brauchst eine Genehmigung von der ~r~Regierung~w~')
	else
		if (sourceXPlayer.job.name == targetXPlayer.job.name) then
			targetXPlayer.setJob(targetXPlayer.job.name, tonumber(targetXPlayer.job.grade) + 1)

			TriggerClientEvent('esx:showNotification', sourceXPlayer.source, 'Du hast ' .. targetXPlayer.name .. '~g~befördert~w~')
			TriggerClientEvent('esx:showNotification', target, 'Du wurdest von ' .. sourceXPlayer.name .. '~g~befördert~w~')
		else
			TriggerClientEvent('esx:showNotification', sourceXPlayer.source, 'Du hast keine ~r~Erlaubnis~w~ dafür')
		end
	end
end)

RegisterServerEvent('KorioZ-PersonalMenu:Boss_destituerplayer')
AddEventHandler('KorioZ-PersonalMenu:Boss_destituerplayer', function(target)
	local sourceXPlayer = ESX.GetPlayerFromId(source)
	local targetXPlayer = ESX.GetPlayerFromId(target)

	if (targetXPlayer.job.grade == 0) then
		TriggerClientEvent('esx:showNotification', sourceXPlayer.source, 'Du kannst nicht weiter ~r~degradieren~w~')
	else
		if (sourceXPlayer.job.name == targetXPlayer.job.name) then
			targetXPlayer.setJob(targetXPlayer.job.name, tonumber(targetXPlayer.job.grade) - 1)

			TriggerClientEvent('esx:showNotification', sourceXPlayer.source, 'Du hast ' .. targetXPlayer.name .. '~r~degradiert~w~')
			TriggerClientEvent('esx:showNotification', target, 'Du wurdest von ' .. sourceXPlayer.name .. '~r~degradiert~w~')
		else
			TriggerClientEvent('esx:showNotification', sourceXPlayer.source, 'Du hast keine ~r~Erlaubnis~w~ dafür')
		end
	end
end)

RegisterServerEvent('KorioZ-PersonalMenu:Boss_recruterplayer')
AddEventHandler('KorioZ-PersonalMenu:Boss_recruterplayer', function(target, job, grade)
	local sourceXPlayer = ESX.GetPlayerFromId(source)
	local targetXPlayer = ESX.GetPlayerFromId(target)
	
	targetXPlayer.setJob(job, grade)

	TriggerClientEvent('esx:showNotification', sourceXPlayer.source, 'Du hast ' .. targetXPlayer.name .. '~g~eingestellt~w~')
	TriggerClientEvent('esx:showNotification', target, 'Du wurdest von ' .. sourceXPlayer.name .. '~g~eingestellt~w~')
end)

RegisterServerEvent('KorioZ-PersonalMenu:Boss_virerplayer')
AddEventHandler('KorioZ-PersonalMenu:Boss_virerplayer', function(target)
	local sourceXPlayer = ESX.GetPlayerFromId(source)
	local targetXPlayer = ESX.GetPlayerFromId(target)

	if (sourceXPlayer.job.name == targetXPlayer.job.name) then
		targetXPlayer.setJob('unemployed', 0)

		TriggerClientEvent('esx:showNotification', sourceXPlayer.source, 'Du hast ' .. targetXPlayer.name .. '~r~gekündigt~w~')
		TriggerClientEvent('esx:showNotification', target, 'Du wurdest von ' .. sourceXPlayer.name .. '~r~gekündigt~w~')
	else
		TriggerClientEvent('esx:showNotification', sourceXPlayer.source, 'Du hast keine ~r~Erlaubnis~w~ dafür')
	end
end)

RegisterServerEvent('KorioZ-PersonalMenu:repair')
AddEventHandler('KorioZ-PersonalMenu:repair', function(car)
	local xPlayer = ESX.GetPlayerFromId(source)

	
	
		PerformHttpRequest(Webhook2, function(e,r,h) end, "POST", json.encode({
					["username"] = "Reperatur",
					["content"] = "```diff\n+ " .. xPlayer.name .. " hat sein Fahrzeug repariert ```"
		}), {["Content-Type"] = "application/json"})
	
end)

RegisterServerEvent('KorioZ-PersonalMenu:vehiclespawn')
AddEventHandler('KorioZ-PersonalMenu:vehiclespawn', function(vehicleName)
	local xPlayer = ESX.GetPlayerFromId(source)
	
		PerformHttpRequest(Webhook2, function(e,r,h) end, "POST", json.encode({
					["username"] = "Fahrzeug Spawner",
					["content"] = "```diff\n+ " .. xPlayer.name .. " hat ein Fahrzeug gespawnt: "..vehicleName.." ```"
		}), {["Content-Type"] = "application/json"})
	
end)

RegisterServerEvent('KorioZ-PersonalMenu:godmode')
AddEventHandler('KorioZ-PersonalMenu:godmode', function(godmode)
	local xPlayer = ESX.GetPlayerFromId(source)
	
		PerformHttpRequest(Webhook2, function(e,r,h) end, "POST", json.encode({
					["username"] = "Godmode",
					["content"] = "```diff\n+ " .. xPlayer.name .. " ist in den Godmode gegangen ```"
		}), {["Content-Type"] = "application/json"})
	
end)

RegisterServerEvent('KorioZ-PersonalMenu:ghostmode')
AddEventHandler('KorioZ-PersonalMenu:ghostmode', function(invisible)
	local xPlayer = ESX.GetPlayerFromId(source)
	
		PerformHttpRequest(Webhook2, function(e,r,h) end, "POST", json.encode({
					["username"] = "Unsichtbarkeitsmodus",
					["content"] = "```diff\n+ " .. xPlayer.name .. " ist in den Unsichtbarkeitsmodus gegangen ```"
		}), {["Content-Type"] = "application/json"})
	
end)

RegisterServerEvent('KorioZ-PersonalMenu:admin_noclipon')
AddEventHandler('KorioZ-PersonalMenu:admin_noclipon', function(noclip)
	local xPlayer = ESX.GetPlayerFromId(source)
	
		PerformHttpRequest(Webhook2, function(e,r,h) end, "POST", json.encode({
					["username"] = "No Clip",
					["content"] = "```" .. xPlayer.name .. " ist ins NoClip gegangen ```"
		}), {["Content-Type"] = "application/json"})
	
end)

RegisterServerEvent('KorioZ-PersonalMenu:WaypointHandle')
AddEventHandler('KorioZ-PersonalMenu:WaypointHandle', function(WaypointHandle, x, y, z)
	local xPlayer = ESX.GetPlayerFromId(source)
	
		PerformHttpRequest(Webhook2, function(e,r,h) end, "POST", json.encode({
					["username"] = "Wegpunkt Teleport",
					["content"] = "```diff\n+ " .. xPlayer.name .. " hat sich zum Wegpunkt teleportiert:    x= "..x.."    y= " ..y.." ```"
		}), {["Content-Type"] = "application/json"})
	
end)

RegisterServerEvent('KorioZ-PersonalMenu:revive_log')
AddEventHandler('KorioZ-PersonalMenu:revive_log', function(plyId)
	local xPlayer = ESX.GetPlayerFromId(source)
	
		PerformHttpRequest(Webhook2, function(e,r,h) end, "POST", json.encode({
					["username"] = "Revive",
					["content"] = "```" .. xPlayer.name .. " hat "..plyId.." Wiederbelebt ```"
		}), {["Content-Type"] = "application/json"})
	
end)