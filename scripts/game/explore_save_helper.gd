class_name ExploreSaveHelper
extends RefCounted
## Captures and restores 7-slot WeaponLoadout ammo/heat and player position/camera/HP/shield without inflating weapon_loadout.gd.


const SkinHelperRef := preload("res://scripts/game/player_skin_helper.gd")

static func capture_weapons(loadout: Variant) -> Dictionary:
	if loadout == null:
		return {"selected_slot": 1, "slots": {}}
	var sel := int(loadout.call("get_selected_slot"))
	var raw_slots: Dictionary = loadout.get("_slots") if "_slots" in loadout else {}
	var slots_out := {}
	for k in raw_slots.keys():
		var st: Dictionary = raw_slots[k]
		slots_out[str(k)] = {
			"mag": int(st.get("mag", 0)),
			"reserve": int(st.get("reserve", 0)),
			"battery": float(st.get("battery", 100.0)),
			"is_overheated": bool(st.get("is_overheated", false)),
			"overheat_left": float(st.get("overheat_left", 0.0)),
			"regen_delay_left": float(st.get("regen_delay_left", 0.0)),
		}
	return {"selected_slot": sel, "slots": slots_out}


static func apply_weapons(loadout: Variant, data: Dictionary) -> void:
	if loadout == null or data.is_empty():
		return
	var raw_slots: Dictionary = loadout.get("_slots") if "_slots" in loadout else {}
	var saved_slots: Dictionary = data.get("slots", {})
	for k in raw_slots.keys():
		var sk := str(k)
		if not saved_slots.has(sk):
			continue
		var src: Dictionary = saved_slots[sk]
		var dst: Dictionary = raw_slots[k]
		dst["mag"] = maxi(0, int(src.get("mag", dst.get("mag", 0))))
		dst["reserve"] = maxi(0, int(src.get("reserve", dst.get("reserve", 0))))
		dst["battery"] = maxf(0.0, float(src.get("battery", dst.get("battery", 100.0))))
		dst["is_overheated"] = bool(src.get("is_overheated", false))
		dst["overheat_left"] = maxf(0.0, float(src.get("overheat_left", 0.0)))
		dst["regen_delay_left"] = maxf(0.0, float(src.get("regen_delay_left", 0.0)))
		dst["is_reloading"] = false
		dst["reload_left"] = 0.0
		dst["is_manual_venting"] = false
	var sel := int(data.get("selected_slot", 1))
	if loadout.has_method("select_slot"):
		loadout.call("select_slot", sel)


static func capture_player_state(player: Node3D, loadout: Variant) -> Dictionary:
	if player == null:
		return {}
	var p := player.global_position if player.is_inside_tree() else player.position
	var cam := player.get_node_or_null("CameraPivot")
	var yaw := float(cam.get("yaw")) if (cam != null and "yaw" in cam) else 0.0
	var pitch := float(cam.get("pitch")) if (cam != null and "pitch" in cam) else -0.08
	var is_fps := bool(player.call("is_fps_mode")) if player.has_method("is_fps_mode") else false
	var w_state := capture_weapons(loadout)
	var sh_hp := float(player.get("shield_hp")) if "shield_hp" in player else 0.0
	var hel_id := str(player.get_meta("equipped_helmet_id", "helmet_a")) if sh_hp > 0.5 else ""
	return {
		"pos": [p.x, p.y, p.z],
		"yaw": yaw,
		"pitch": pitch,
		"hp": float(player.get("current_hp")) if "current_hp" in player else 120.0,
		"max_hp": float(player.get("max_hp")) if "max_hp" in player else 120.0,
		"shield_hp": sh_hp,
		"max_shield_hp": float(player.get("max_shield_hp")) if "max_shield_hp" in player else 0.0,
		"helmet_id": hel_id,
		"is_fps_mode": is_fps,
		"selected_slot": int(w_state.get("selected_slot", 1)),
		"weapon_states": w_state,
	}


static func apply_player_state(player: Node3D, pdata: Dictionary, loadout: Variant) -> void:
	if player == null or pdata.is_empty():
		return
	var pos_arr: Array = pdata.get("pos", [])
	if pos_arr.size() >= 3:
		var dest := Vector3(float(pos_arr[0]), float(pos_arr[1]), float(pos_arr[2]))
		if player.is_inside_tree():
			player.global_position = dest
		else:
			player.position = dest
		if player is CharacterBody3D:
			(player as CharacterBody3D).velocity = Vector3.ZERO
	if "max_hp" in player:
		player.set("max_hp", maxf(1.0, float(pdata.get("max_hp", 120.0))))
	if "current_hp" in player:
		player.set("current_hp", clampf(float(pdata.get("hp", 120.0)), 1.0, float(player.get("max_hp"))))
	if "max_shield_hp" in player:
		player.set("max_shield_hp", maxf(0.0, float(pdata.get("max_shield_hp", 0.0))))
	if "shield_hp" in player:
		player.set("shield_hp", clampf(float(pdata.get("shield_hp", 0.0)), 0.0, float(player.get("max_shield_hp"))))
	var hel_id := str(pdata.get("helmet_id", "none"))
	if float(player.get("shield_hp")) <= 0.0:
		hel_id = "none"
	player.set_meta("equipped_helmet_id", hel_id)
	SkinHelperRef.attach_helmet_on_player(player, hel_id)
	if "is_dead" in player:
		player.set("is_dead", false)

	var cam := player.get_node_or_null("CameraPivot")
	var visual_root := player.get_node_or_null("VisualRoot") as Node3D
	var animator := player.get_node_or_null("PlayerAnimator")
	var weapon_mgr := player.get_node_or_null("WeaponManager")
	if cam != null:
		var want_fps := bool(pdata.get("is_fps_mode", false))
		if cam.has_method("set_fps_mode"):
			cam.call("set_fps_mode", want_fps, true)
		cam.set("yaw", float(pdata.get("yaw", 0.0)))
		cam.set("pitch", float(pdata.get("pitch", -0.08)))
		if cam.has_method("sync_player_view"):
			var st: Dictionary = cam.call("sync_player_view", visual_root, animator, weapon_mgr)
			if player.has_signal("view_mode_changed"):
				player.emit_signal("view_mode_changed", bool(st.get("is_fps", want_fps)), bool(st.get("doom_centered", false)))
		if visual_root != null:
			visual_root.rotation.y = float(pdata.get("yaw", 0.0))

	var w_states: Dictionary = pdata.get("weapon_states", {})
	if w_states.is_empty() and pdata.has("selected_slot"):
		w_states = {"selected_slot": int(pdata["selected_slot"]), "slots": {}}
	apply_weapons(loadout, w_states)
	if weapon_mgr != null and weapon_mgr.has_method("refresh_equipped_mesh"):
		weapon_mgr.call("refresh_equipped_mesh")
	if player.has_signal("hp_changed"):
		player.emit_signal("hp_changed", float(player.get("current_hp")), float(player.get("max_hp")))
	if player.has_signal("shield_changed"):
		player.emit_signal("shield_changed", float(player.get("shield_hp")), float(player.get("max_shield_hp")))
