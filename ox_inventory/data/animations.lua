-- RDR3 animation presets used by items (client.anim = 'eating' etc.) and by the inventory itself.
-- Format follows ox_lib progress animations: { dict, clip, flag } or { scenario }.
return {
	anim = {
		eating = { dict = 'mech_inventory@eating@multi_bite@sphere_d8-2_sandwich', clip = 'quick_right_hand', flag = 31 },
		eating_canned = { dict = 'mech_inventory@eating@canned_food@cylinder@d8-2_h10-5', clip = 'left_hand', flag = 31 },
		eating_stew = { dict = 'mech_inventory@eating@stew', clip = 'eat_quick_stew', flag = 31 },
		drinking = { dict = 'amb_rest_drunk@world_human_drinking@male_a@idle_a', clip = 'idle_a', flag = 31 },
		drinking_coffee = { dict = 'amb_rest_sit@world_human_seat_coffee@male_b@idle_a', clip = 'idle_a', flag = 31 },
		tonic = { dict = 'mech_inventory@drinking@bottle_cylinder_d1-3_h30-5_neck_a13_b2-5', clip = 'uncork', flag = 31 },
		smoking = { dict = 'amb_rest@world_human_smoke_cigar@male_a@idle_b', clip = 'idle_d', flag = 31 },
		bandage = { dict = 'mech_inventory@item@stimulants@inject@quick', clip = 'quick_stimulant_inject_lhand', flag = 31 },
		reading = { dict = 'mech_inventory@document@male@hold', clip = 'hold', flag = 31 },
		crafting = { dict = 'mech_inventory@crafting@fallbacks', clip = 'full_craft_and_stow', flag = 27 },
		search = { scenario = 'WORLD_HUMAN_CROUCH_INSPECT' },
		give = { dict = 'mech_pickup@money@coins@table', clip = '2h_long_enter', flag = 0 },
		pickup = { dict = 'amb_work@world_human_box_pickup@1@male_a@stand_exit_withprop', clip = 'exit_front', flag = 0 },
		putdown = { dict = 'amb_player@world_player_chore@bucket_put_down@male_a@base', clip = 'base', flag = 0 },
	},
	-- ox_lib attaches props with GetPedBoneIndex(ped, boneTag); RDR3 bone tags differ from GTA,
	-- so add props here only after testing them in game, e.g.:
	-- coffee = { model = `p_mugcoffee01x`, bone = <RDR bone tag>, pos = vec3(0.0, 0.0, 0.0), rot = vec3(0.0, 0.0, 0.0) },
	prop = {}
}
