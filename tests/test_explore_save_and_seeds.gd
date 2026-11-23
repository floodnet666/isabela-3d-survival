extends SceneTree

const ProfileRef := preload("res://scripts/game/explore_world_profile.gd")
const SessionRef := preload("res://scripts/game/explore_session_state.gd")
const SaveMgrRef := preload("res://scripts/game/explore_save_manager.gd")
const SamplerRef := preload("res://scripts/game/explore_world_sampler.gd")
const MainMenuScene := preload("res://scenes/game/main_menu.tscn")
const ExploreScene := preload("res://scenes/game/explore_world.tscn")

const TEST_SAVE_PATH := "user://test_explore_save_p2.json"

var _failed: int = 0


func _init() -> void:
	var ok := true
	ok = ok and _test_world_bounds_and_pushback()
	ok = ok and _test_world_profiles_divergence_and_determinism()
	ok = ok and await _test_save_reload_exact_restoration()
	ok = ok and await _test_main_menu_launch_modal_contract()
	SaveMgrRef.delete_save()
	SaveMgrRef.set_save_path_for_test("")
	SessionRef.clear()
	if ok and _failed == 0:
		print("ALL_TESTS_PASSED: test_explore_save_and_seeds")
		quit(0)
	else:
		printerr("TESTS_FAILED: test_explore_save_and_seeds count=%d" % _failed)
		quit(1)


func _check(cond: bool, msg: String) -> bool:
	if not cond:
		_failed += 1
		printerr("FAIL: %s" % msg)
	return cond


func _test_world_bounds_and_pushback() -> bool:
	var ok := true
	var body := CharacterBody3D.new()
	body.position = Vector3(1980.0, 5.0, 0.0)
	var a0 := ProfileRef.clamp_and_pushback_player(body, 0.1, 2048.0)
	ok = ok and _check(is_equal_approx(a0, 0.0), "No storm warning inside safe interior (1980m)")

	body.position = Vector3(2028.0, 5.0, 0.0)
	body.velocity = Vector3(10.0, 0.0, 0.0)
	var a1 := ProfileRef.clamp_and_pushback_player(body, 0.25, 2048.0)
	ok = ok and _check(a1 >= 0.45, "Storm warning active in last 40m (2028m)")
	ok = ok and _check(body.velocity.x < 10.0, "Storm pushback pushes velocity inward at 2028m")

	body.position = Vector3(2150.0, 5.0, -2200.0)
	var a2 := ProfileRef.clamp_and_pushback_player(body, 0.1, 2048.0)
	ok = ok and _check(a2 >= 0.99 and absf(body.position.x) <= 2048.0 and absf(body.position.z) <= 2048.0, "Hard clamp keeps player within +-2048m")
	body.free()
	return ok


func _test_world_profiles_divergence_and_determinism() -> bool:
	var ok := true
	var s_urb := SamplerRef.new(); s_urb.load_spec("res://data/explore_world_spec.json")
	s_urb.set_seed("PROFILE_TEST_SEED"); s_urb.set_world_profile("urban_sprawl")
	var s_urb2 := SamplerRef.new(); s_urb2.load_spec("res://data/explore_world_spec.json")
	s_urb2.set_seed("PROFILE_TEST_SEED"); s_urb2.set_world_profile("urban_sprawl")

	var s_wild := SamplerRef.new(); s_wild.load_spec("res://data/explore_world_spec.json")
	s_wild.set_seed("PROFILE_TEST_SEED"); s_wild.set_world_profile("wilderness_frontier")

	var s_elem := SamplerRef.new(); s_elem.load_spec("res://data/explore_world_spec.json")
	s_elem.set_seed("PROFILE_TEST_SEED"); s_elem.set_world_profile("elemental_extremes")

	var s_bal := SamplerRef.new(); s_bal.load_spec("res://data/explore_world_spec.json")
	s_bal.set_seed("PROFILE_TEST_SEED"); s_bal.set_world_profile("balanced")

	var p_a := s_urb.sample_point(340.0, -510.0)
	var p_b := s_urb2.sample_point(340.0, -510.0)
	ok = ok and _check(is_equal_approx(float(p_a["height_m"]), float(p_b["height_m"])) and str(p_a["biome_id"]) == str(p_b["biome_id"]), "Profile + Seed sampling is strictly deterministic")

	var sett_urb := s_urb.settlements_in_bounds(-1800.0, 1800.0, -1800.0, 1800.0)
	var sett_wild := s_wild.settlements_in_bounds(-1800.0, 1800.0, -1800.0, 1800.0)
	ok = ok and _check(sett_urb.size() > sett_wild.size(), "urban_sprawl generates more settlements (%d) than wilderness_frontier (%d)" % [sett_urb.size(), sett_wild.size()])
	if not sett_urb.is_empty() and not sett_wild.is_empty():
		ok = ok and _check(float(sett_urb[0]["plateau_radius_m"]) > float(sett_wild[0]["plateau_radius_m"]), "urban_sprawl increases settlement plateau_radius_m")

	var elem_ext_count := 0
	var bal_ext_count := 0
	for gz in range(-1600, 1601, 200):
		for gx in range(-1600, 1601, 200):
			if str(s_elem.sample_point(float(gx), float(gz))["biome_id"]) in ["cryo_glacier", "volcanic_caldera"]:
				elem_ext_count += 1
			if str(s_bal.sample_point(float(gx), float(gz))["biome_id"]) in ["cryo_glacier", "volcanic_caldera"]:
				bal_ext_count += 1
	ok = ok and _check(elem_ext_count > bal_ext_count, "elemental_extremes expands cryo/volcanic biomes (%d > %d)" % [elem_ext_count, bal_ext_count])
	return ok


func _test_save_reload_exact_restoration() -> bool:
	var ok := true
	SaveMgrRef.set_save_path_for_test(TEST_SAVE_PATH)
	SaveMgrRef.delete_save()
	SessionRef.start_new_world("SAVE_RESTORE_SEED_77", "urban_sprawl")

	var world1 := ExploreScene.instantiate()
	root.add_child(world1)
	await process_frame
	await process_frame

	var wm1 := world1.get_node_or_null("ExploreWorldManager")
	var player1 := world1.get_node_or_null("Player") as CharacterBody3D
	var cam1 := player1.get_node_or_null("CameraPivot")
	var prog1: Variant = world1.call("get_progression")
	var poi1: Variant = world1.call("get_poi_registry")
	var loadout1: Variant = world1.get("_loadout")

	ok = ok and _check(str(wm1.get("sampler").spec.get("seed", "")) == "SAVE_RESTORE_SEED_77", "ExploreWorldManager applied session seed before ready streaming")
	ok = ok and _check(str(wm1.get("sampler").world_profile_id) == "urban_sprawl", "ExploreWorldManager applied session world_profile_id")

	var sp_ground: Dictionary = wm1.call("sample_point", 742.5, -518.75)
	var saved_pos := Vector3(742.5, float(sp_ground.get("height_m", 10.0)) + 0.08, -518.75)
	player1.global_position = saved_pos
	cam1.set("yaw", 1.35)
	cam1.set("pitch", -0.32)
	player1.call("toggle_view_mode") # FPS = true
	player1.set("current_hp", 77.5)
	player1.set("max_shield_hp", 36.0)
	player1.set("shield_hp", 21.5)
	player1.set_meta("equipped_helmet_id", "helmet_b")

	loadout1.call("select_slot", 6)
	var slots1: Dictionary = loadout1.get("_slots")
	slots1[1]["mag"] = 4; slots1[1]["reserve"] = 27
	slots1[6]["battery"] = 41.5; slots1[6]["regen_delay_left"] = 2.0

	var atmo1: Node = wm1.call("get_atmosphere")
	atmo1.call("set_time_hours", 19.25)
	world1.set("_elapsed_s", 142.5)
	prog1.call("set_manage_pause", false)
	prog1.call("on_enemy_killed", "mech_leela", 95, 300)
	var all_pois: Array = poi1.call("get_all_pois")
	var disc_pid := str(all_pois[0]["id"]) if not all_pois.is_empty() else ""
	if not disc_pid.is_empty():
		poi1.call("mark_discovered", disc_pid)

	ok = ok and _check(bool(world1.call("save_exploration", false)), "SaveMgr writes explore save JSON")
	ok = ok and _check(SaveMgrRef.has_save(), "SaveMgr.has_save() returns true after saving")

	paused = false
	world1.queue_free()
	await process_frame

	# Reload from saved state
	var loaded_dict := SaveMgrRef.load_save()
	SessionRef.start_from_save(loaded_dict)
	var world2 := ExploreScene.instantiate()
	root.add_child(world2)
	await process_frame
	await process_frame

	var wm2 := world2.get_node_or_null("ExploreWorldManager")
	var player2 := world2.get_node_or_null("Player") as CharacterBody3D
	var cam2 := player2.get_node_or_null("CameraPivot")
	var prog2: Variant = world2.call("get_progression")
	var poi2: Variant = world2.call("get_poi_registry")
	var loadout2: Variant = world2.get("_loadout")
	var atmo2: Node = wm2.call("get_atmosphere")

	ok = ok and _check(str(wm2.get("sampler").spec.get("seed", "")) == "SAVE_RESTORE_SEED_77", "Reloaded world preserves seed")
	ok = ok and _check(str(wm2.get("sampler").world_profile_id) == "urban_sprawl", "Reloaded world preserves profile")
	ok = ok and _check(Vector2(player2.global_position.x - saved_pos.x, player2.global_position.z - saved_pos.z).length() < 0.10 and absf(player2.global_position.y - saved_pos.y) < 0.5, "Reloaded player spawns directly at saved coords")
	ok = ok and _check(is_equal_approx(float(cam2.get("yaw")), 1.35) and is_equal_approx(float(cam2.get("pitch")), -0.32), "Reloaded camera yaw/pitch restored")
	ok = ok and _check(bool(player2.call("is_fps_mode")) == true, "Reloaded FPS view mode restored")
	ok = ok and _check(absf(float(player2.get("current_hp")) - 77.5) < 0.10 and is_equal_approx(float(player2.get("shield_hp")), 21.5), "Reloaded HP and shield restored")
	ok = ok and _check(int(loadout2.call("get_selected_slot")) == 6, "Reloaded selected weapon slot == 6")
	var s1_hud: Dictionary = loadout2.call("get_slot_hud_state", 1)
	var s6_hud: Dictionary = loadout2.call("get_slot_hud_state", 6)
	ok = ok and _check(int(s1_hud["mag"]) == 4 and int(s1_hud["reserve"]) == 27 and float(s6_hud["battery"]) >= 41.4 and float(s6_hud["battery"]) < 55.0, "Reloaded 7-slot ammo and laser battery restored (bat=%.2f)" % float(s6_hud["battery"]))
	ok = ok and _check(absf(float(atmo2.call("get_time_hours")) - 19.25) < 0.15, "Reloaded time_of_day_hours restored")
	ok = ok and _check(int(prog2.get("level")) >= 2 and int(prog2.get("kills")) == 1 and int(prog2.get("score")) == 300, "Reloaded progression level/kills/score restored")
	if not disc_pid.is_empty():
		ok = ok and _check(bool(poi2.call("is_discovered", disc_pid)), "Reloaded POI discovery restored")

	paused = false
	world2.queue_free()
	await process_frame
	return ok


func _test_main_menu_launch_modal_contract() -> bool:
	var ok := true
	SaveMgrRef.set_save_path_for_test(TEST_SAVE_PATH)
	var menu := MainMenuScene.instantiate()
	root.add_child(menu)
	await process_frame

	var btns: Array = menu.call("get_menu_buttons")
	var exp_btn := menu.call("get_explore_button") as Button
	ok = ok and _check(btns.size() == 4, "MainMenu preserves get_menu_buttons().size() == 4")
	ok = ok and _check(exp_btn != null, "MainMenu preserves get_explore_button() != null")

	exp_btn.pressed.emit()
	await process_frame
	ok = ok and _check(bool(menu.call("is_explore_modal_open")), "Clicking MODO EXPLORAÇÃO opens ExploreLaunchModalUI")

	var modal := menu.get_node_or_null("ExploreLaunchModal")
	ok = ok and _check(modal != null and bool(modal.call("is_continue_visible")), "ExploreLaunchModalUI shows Continue Save card when save exists")
	if modal != null:
		var prof_btns: Dictionary = modal.call("get_profile_buttons")
		ok = ok and _check(prof_btns.size() == 4, "ExploreLaunchModalUI has all 4 profile buttons")
		modal.call("select_profile", "elemental_extremes")
		ok = ok and _check(str(modal.call("get_selected_profile")) == "elemental_extremes", "Profile selector switches to elemental_extremes")
		var before_s := str(modal.call("get_seed_text"))
		var rand_s := str(modal.call("randomize_seed"))
		ok = ok and _check(rand_s != before_s and not rand_s.is_empty(), "Random Seed button generates new seed")

	menu.queue_free()
	await process_frame
	return ok
