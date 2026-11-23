extends SceneTree

const ExploreScene := preload("res://scenes/game/explore_world.tscn")
const CompassRef := preload("res://scripts/game/explore_compass_bar.gd")
const MapModalRef := preload("res://scripts/game/explore_map_modal_ui.gd")
const SessionRef := preload("res://scripts/game/explore_session_state.gd")

var _failed: int = 0


func _init() -> void:
	SessionRef.clear()
	var ok := true
	ok = ok and await _test_progression_poi_compass_and_map()

	if ok and _failed == 0:
		print("ALL_TESTS_PASSED: test_explore_progression_and_map")
		quit(0)
	else:
		printerr("TESTS_FAILED: test_explore_progression_and_map count=%d" % _failed)
		quit(1)


func _check(cond: bool, msg: String) -> bool:
	if not cond:
		_failed += 1
		printerr("FAIL: %s" % msg)
	return cond


func _test_progression_poi_compass_and_map() -> bool:
	var ok := true
	var world := ExploreScene.instantiate()
	root.add_child(world)
	await process_frame
	await process_frame

	var wm := world.get_node("ExploreWorldManager")
	var player := world.get_node("Player") as CharacterBody3D
	var spawner := world.get_node("ExploreEnemySpawner")
	var hud := world.get_node("ExploreHUD")
	var prog = world.call("get_progression")
	var poi_reg = world.call("get_poi_registry")
	var entities := world.get_node("Entities")

	# 1. Verify get_pickup() fix in ExploreEnemySpawner::_spawn_loot_crate
	var before_ent := entities.get_child_count()
	spawner.call("_spawn_loot_crate", player.global_position + Vector3(4.0, 0.0, 4.0))
	await process_frame
	ok = ok and _check(entities.get_child_count() == before_ent + 1, "ExploreEnemySpawner::_spawn_loot_crate spawns PickupCrate cleanly via get_pickup()")

	# 2. Verify POI Registry bounds & discovery + XP + UpgradeModalUI
	var pois: Array = poi_reg.call("get_all_pois")
	ok = ok and _check(pois.size() >= 10, "POIRegistry indexed >= 10 POIs (got %d)" % pois.size())
	var half_b := float(wm.get("sampler").world_bounds_half_m)
	var all_in_bounds := true
	for p in pois:
		if absf(float(p["x"])) > half_b or absf(float(p["z"])) > half_b:
			all_in_bounds = false
	ok = ok and _check(all_in_bounds, "All POIs strictly inside ±world_bounds_half_m")

	var target_poi: Dictionary = pois[0]
	var undisc_poi: Dictionary = pois[pois.size() - 1]
	if str(undisc_poi["id"]) == str(target_poi["id"]) and pois.size() > 1:
		undisc_poi = pois[1]

	var xp_before := int(prog.get("current_xp"))
	var newly: Array = poi_reg.call("check_discovery", Vector3(float(target_poi["x"]), 0.0, float(target_poi["z"])))
	ok = ok and _check(newly.size() >= 1 and bool(poi_reg.call("is_discovered", str(target_poi["id"]))), "Entering POI radius marks POI discovered")
	ok = ok and _check(int(prog.get("current_xp")) > xp_before or int(prog.get("level")) > 1, "Discovering POI awards XP")

	# Kill XP & Level-Up -> UpgradeModalUI
	prog.call("on_enemy_killed", "mech_leela", 120, 400)
	await process_frame
	var upg_modal: Control = hud.call("get_upgrade_modal")
	ok = ok and _check(int(prog.get("level")) >= 2, "Level increases after kill+POI XP (lvl=%d)" % int(prog.get("level")))
	ok = ok and _check(upg_modal != null and upg_modal.visible and int(upg_modal.call("get_card_count")) == 3, "UpgradeModalUI opens with 3 cards on level-up")
	ok = ok and _check(paused == true, "Tree pauses while UpgradeModalUI is open")

	# Verify pause key is ignored while UpgradeModalUI is open
	var ev_esc := InputEventAction.new()
	ev_esc.action = "pause"
	ev_esc.pressed = true
	hud.call("_unhandled_input", ev_esc)
	await process_frame
	var pause_m := hud.find_children("*", "PauseModalUI", true, false)
	ok = ok and _check(not pause_m.is_empty() and not (pause_m[0] as Control).visible, "PauseModalUI does NOT open when ESC pressed during UpgradeModalUI")

	# Confirm queued upgrade card(s) -> closes modal & unpauses
	var guard := 0
	while upg_modal.visible and guard < 6:
		upg_modal.call("select_card", 0)
		await process_frame
		guard += 1
	ok = ok and _check(not upg_modal.visible and not paused, "Selecting upgrade card(s) closes modal and unpauses tree")

	# Verify heal_on_kill works & active weapon crosshair reflects equipped weapon (sniper optic)
	var upg_sys = world.get("_upgrades")
	upg_sys.call("apply_upgrade", {"id": "lifesteal", "multiplier": 1.0, "rarity": "common"})
	player.set("current_hp", 60.0)
	prog.call("on_enemy_killed", "droid_small", 5, 50)
	ok = ok and _check(float(player.get("current_hp")) > 60.0, "heal_on_kill heals player on kill")

	var lo = world.get("_loadout")
	lo.call("select_slot", 2) # sniper
	Input.action_press("aim")
	await physics_frame
	await process_frame
	await process_frame
	var ch = hud.get("_crosshair")
	ok = ok and _check(ch != null and int(ch.get("_optic_mode")) == 2, "ExploreHUD crosshair reflects active weapon (sniper scope mode, aiming=%s, optic=%s, wid=%s)" % [str(player.get("is_aiming")), str(ch.get("_optic_mode")), str((lo.call("get_selected_def") as Dictionary).get("id", ""))])
	Input.action_release("aim")

	# 3. Verify Compass projection for yaw & discovered vs undiscovered state
	var north_proj := CompassRef.project_bearing_to_x(Vector3(0.0, 0.0, -200.0), Vector3.ZERO, 0.0)
	ok = ok and _check(bool(north_proj["visible"]) and absf(float(north_proj["x"]) - CompassRef.COMPASS_WIDTH_PX * 0.5) < 1.0, "Compass projects North POI at center for yaw=0")
	var east_proj := CompassRef.project_bearing_to_x(Vector3(200.0, 0.0, 0.0), Vector3.ZERO, -PI * 0.5)
	ok = ok and _check(bool(east_proj["visible"]) and absf(float(east_proj["x"]) - CompassRef.COMPASS_WIDTH_PX * 0.5) < 1.0, "Compass projects East POI at center for yaw=-PI/2")
	var behind_proj := CompassRef.project_bearing_to_x(Vector3(0.0, 0.0, 200.0), Vector3.ZERO, 0.0)
	ok = ok and _check(not bool(behind_proj["visible"]), "Compass hides POI behind camera")
	var col_disc := CompassRef.color_for_poi_type("city", true)
	var col_undisc := CompassRef.color_for_poi_type("city", false)
	ok = ok and _check(col_disc != col_undisc, "Compass differentiates discovered vs undiscovered POI color")

	# 4. Verify HUDWeaponBar 7 slots
	ok = ok and _check(int(hud.call("get_weapon_slot_count")) == 7, "ExploreHUD exposes 7-slot HUDWeaponBar")

	# 5. Verify Async 128x128 Map Generation & Fast Travel rules
	var map_modal: Control = hud.call("get_map_modal")
	ok = ok and _check(map_modal != null, "ExploreHUD exposes ExploreMapModalUI")
	map_modal.call("wait_for_map_generation")
	ok = ok and _check(bool(map_modal.call("is_map_ready")), "Async WorkerThreadPool 128x128 map finishes cleanly")
	var tex: ImageTexture = map_modal.call("get_map_texture")
	ok = ok and _check(tex != null and tex.get_width() == 128 and tex.get_height() == 128, "Map ImageTexture is 128x128")

	if bool(poi_reg.call("is_discovered", str(undisc_poi["id"]))):
		undisc_poi["discovered"] = false
	var chk_undisc: Dictionary = MapModalRef.can_fast_travel(undisc_poi, player.global_position, [])
	ok = ok and _check(not bool(chk_undisc["allowed"]), "Fast Travel blocked for undiscovered POI")

	var near_enemy := Node3D.new()
	near_enemy.position = player.global_position + Vector3(8.0, 0.0, 0.0)
	root.add_child(near_enemy)
	var chk_enemy: Dictionary = MapModalRef.can_fast_travel(target_poi, player.global_position, [near_enemy])
	ok = ok and _check(not bool(chk_enemy["allowed"]) and str(chk_enemy["reason"]).contains("inimigos"), "Fast Travel blocked when enemy < 18m (%s)" % str(chk_enemy["reason"]))
	near_enemy.free()

	var far_poi: Dictionary = pois[pois.size() - 1]
	poi_reg.call("mark_discovered", str(far_poi["id"]))
	var tod_before := float(wm.call("get_atmosphere").call("get_time_hours"))
	hud.call("_toggle_map_modal")
	await process_frame
	ok = ok and _check(map_modal.visible and paused, "[M] map modal opens and pauses")
	# Verify pause key while MapModal is open closes MapModal instead of opening PauseModal
	hud.call("_unhandled_input", ev_esc)
	await process_frame
	ok = ok and _check(not map_modal.visible and not (pause_m[0] as Control).visible, "ESC closes MapModal without opening PauseModal")
	hud.call("_toggle_map_modal")
	await process_frame
	map_modal.call("select_poi_by_id", str(far_poi["id"]))
	ok = ok and _check(bool(map_modal.call("try_fast_travel")), "Fast Travel succeeds for discovered POI in safe area")
	await process_frame
	var d_after := Vector2(player.global_position.x - float(far_poi["x"]), player.global_position.z - float(far_poi["z"])).length()
	ok = ok and _check(d_after < 2.0, "Fast Travel moves player to target POI (dist=%.2f)" % d_after)
	var tod_after := float(wm.call("get_atmosphere").call("get_time_hours"))
	ok = ok and _check(not is_equal_approx(tod_before, tod_after), "Fast Travel advances time of day")

	# 6. Verify elapsed_s rendered in GameOverModalUI
	hud.call("show_game_over", {"wave": 1, "level": 2, "kills": 4, "score": 500, "elapsed_s": 125.0, "total_damage": 0.0})
	await process_frame
	var found_time := false
	for lbl in hud.find_children("*", "Label", true, false):
		if (lbl as Label).text == "02:05":
			found_time = true
			break
	ok = ok and _check(found_time, "ExploreHUD GameOver renders elapsed_s (02:05)")

	paused = false
	world.queue_free()
	await process_frame
	return ok
