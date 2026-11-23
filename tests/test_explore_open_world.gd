extends SceneTree

const MainMenuScene := preload("res://scenes/game/main_menu.tscn")
const PlayerCombatHelperRef := preload("res://scripts/game/player_combat_helper.gd")
const SettingsManagerRef := preload("res://scripts/game/settings_manager.gd")
const BalanceDBRef := preload("res://scripts/game/balance_db.gd")

var _failed: int = 0


func _init() -> void:
	var ok := true
	ok = ok and _test_sampler_and_wfc()
	ok = ok and await _test_live_explore_scene()
	ok = ok and await _test_main_menu_explore_button()
	if ok and _failed == 0:
		print("ALL_TESTS_PASSED: test_explore_open_world")
		quit(0)
	else:
		printerr("TESTS_FAILED: test_explore_open_world count=%d" % _failed)
		quit(1)


func _check(cond: bool, msg: String) -> bool:
	if not cond:
		_failed += 1
		printerr("FAIL: %s" % msg)
	return cond


func _test_sampler_and_wfc() -> bool:
	var ok := true
	var sampler_script := load("res://scripts/game/explore_world_sampler.gd") as GDScript
	if not _check(sampler_script != null, "ExploreWorldSampler script exists"):
		return false

	var s1: Variant = sampler_script.new()
	ok = ok and _check(bool(s1.call("load_spec", "res://data/explore_world_spec.json")), "Sampler loads explore_world_spec.json")
	var s2: Variant = sampler_script.new()
	s2.call("load_spec", "res://data/explore_world_spec.json")

	var p1: Dictionary = s1.call("sample_point", 123.5, -245.25)
	var p2: Dictionary = s2.call("sample_point", 123.5, -245.25)
	ok = ok and _check(is_equal_approx(float(p1["height_m"]), float(p2["height_m"])), "Deterministic height on identical seed")
	ok = ok and _check(str(p1["biome_id"]) == str(p2["biome_id"]), "Deterministic biome on identical seed")

	s2.call("set_seed", "BR2049_ALT_SEED_99")
	var p3: Dictionary = s2.call("sample_point", 123.5, -245.25)
	ok = ok and _check(not is_equal_approx(float(p1["height_m"]), float(p3["height_m"])), "Different seed yields distinct height")

	var min_h := INF
	var max_h := -INF
	var biomes_seen: Dictionary = {}
	var sum_ok := true
	for gz in range(-800, 801, 100):
		for gx in range(-800, 801, 100):
			var sp: Dictionary = s1.call("sample_point", float(gx), float(gz))
			var h := float(sp["height_m"])
			min_h = minf(min_h, h)
			max_h = maxf(max_h, h)
			biomes_seen[str(sp["biome_id"])] = true
			var c: Color = sp["splat_rgba"] as Color
			if absf(c.r + c.g + c.b + c.a - 1.0) >= 0.01:
				sum_ok = false
	ok = ok and _check((max_h - min_h) >= 25.0, "Elevation range across 1600m grid >= 25m (got %.2f)" % (max_h - min_h))
	ok = ok and _check(biomes_seen.size() >= 3, "At least 3 distinct biomes represented (got %d)" % biomes_seen.size())
	ok = ok and _check(sum_ok, "RGBA splatmap sums to 1.0 across all grid samples")

	var settlements: Array = s1.call("settlements_in_bounds", -600.0, 600.0, -600.0, 600.0)
	ok = ok and _check(settlements.size() >= 3, "At least 3 settlements within [-600, 600]")
	if not settlements.is_empty():
		var st: Dictionary = settlements[0]
		var sx := float(st["x"])
		var sz := float(st["z"])
		var target_h := float(st["target_height_m"])
		var rp := float(st["plateau_radius_m"])
		var center_sample: Dictionary = s1.call("sample_point", sx, sz)
		var ring_sample: Dictionary = s1.call("sample_point", sx + 0.5 * rp, sz)
		ok = ok and _check(absf(float(center_sample["height_m"]) - target_h) < 0.05, "Settlement plateau center height matches target")
		ok = ok and _check(absf(float(ring_sample["height_m"]) - target_h) < 0.05, "Settlement plateau 0.5*Rp remains flat")

	# Validate road sample & steep slope sample partition-of-unity
	var roads: Array = s1.call("road_segments_in_bounds", -600.0, 600.0, -600.0, 600.0)
	ok = ok and _check(not roads.is_empty(), "Road segments generated between settlements")
	if not roads.is_empty():
		var r0: Dictionary = roads[0]
		var mx := 0.5 * (float(r0["ax"]) + float(r0["bx"]))
		var mz := 0.5 * (float(r0["az"]) + float(r0["bz"]))
		var rsp: Dictionary = s1.call("sample_point", mx, mz)
		var rc: Color = rsp["splat_rgba"] as Color
		ok = ok and _check(absf(rc.r + rc.g + rc.b + rc.a - 1.0) < 0.01, "Road splat sample sums to 1.0")
		ok = ok and _check(float(rsp["road_weight"]) > 0.2 or rc.b > 0.1, "Road sample carries road weight")

	# Validate WFC districts across 10 seeds
	var wfc_tiles: Array = s1.get("spec").get("settlements", {}).get("wfc_tiles", [])
	var allowed_lookup: Dictionary = {}
	for t in wfc_tiles:
		allowed_lookup[str(t["id"])] = {}
		for n in t.get("allowed_neighbors", []):
			allowed_lookup[str(t["id"])][str(n)] = true
	for t in wfc_tiles:
		var tid := str(t["id"])
		for n in t.get("allowed_neighbors", []):
			var nid := str(n)
			if allowed_lookup.has(nid):
				allowed_lookup[nid][tid] = true

	var wfc_ok := true
	for i in range(10):
		var wfc: Dictionary = s1.call("solve_wfc_district", "test_sector_%d" % i)
		var cells: Array = wfc.get("cells", [])
		if cells.size() != 6:
			wfc_ok = false
			break
		var has_nav := false
		for y in range(6):
			var row: Array = cells[y]
			if row.size() != 6:
				wfc_ok = false
				break
			for x in range(6):
				var cur := str(row[x])
				if cur == "avenue" or cur == "rubble_plaza":
					has_nav = true
				if x + 1 < 6:
					var rt := str(row[x + 1])
					if not allowed_lookup.get(cur, {}).has(rt):
						wfc_ok = false
				if y + 1 < 6:
					var dn := str(cells[y + 1][x])
					if not allowed_lookup.get(cur, {}).has(dn):
						wfc_ok = false
		if not has_nav:
			wfc_ok = false
	ok = ok and _check(wfc_ok, "WFC district solver yields valid 6x6 grids with navigable avenue/plaza across 10 seeds")
	return ok


func _test_live_explore_scene() -> bool:
	var ok := true
	var scene_res := load("res://scenes/game/explore_world.tscn") as PackedScene
	if not _check(scene_res != null, "explore_world.tscn exists and loads"):
		return false
	var world := scene_res.instantiate()
	root.add_child(world)
	await process_frame
	await process_frame

	var wm := world.get_node_or_null("ExploreWorldManager")
	var player := world.get_node_or_null("Player") as CharacterBody3D
	var we := world.get_node_or_null("WorldEnvironment") as WorldEnvironment
	ok = ok and _check(wm != null and player != null and we != null, "ExploreWorld contains manager, player, WorldEnvironment")
	if wm == null or player == null or we == null:
		world.queue_free()
		await process_frame
		return false

	var lods: Dictionary = wm.call("get_active_lod_counts")
	ok = ok and _check(int(lods.get("lod0", 0)) > 0 and int(lods.get("lod1", 0)) > 0 and int(lods.get("lod2", 0)) > 0, "All 3 LOD tiers active (%s)" % str(lods))

	var scatter_total := int(wm.call("get_total_scatter_instances"))
	ok = ok and _check(scatter_total > 0, "MultiMesh scatter instances > 0 (got %d)" % scatter_total)

	var cam := world.find_children("*", "Camera3D", true, false)
	ok = ok and _check(not cam.is_empty() and (cam[0] as Camera3D).far >= 600.0, "Camera3D.far >= 600m")

	ok = ok and _check(we.environment != null and we.environment.fog_enabled and not we.environment.volumetric_fog_enabled, "Distance fog enabled and volumetric fog disabled")
	SettingsManagerRef.apply_video(self)
	ok = ok and _check(we.environment.fog_enabled and not we.environment.volumetric_fog_enabled, "Distance fog preserved after SettingsManager.apply_video")

	var db := BalanceDBRef.new()
	db.load_from_file("res://data/game_balance.json")
	player.global_position = Vector3(240.0, 20.0, 240.0)
	PlayerCombatHelperRef.clamp_to_arena(player, db)
	ok = ok and _check(Vector2(player.global_position.x, player.global_position.z).length() > 200.0, "Player movement is unbounded outside 32m arena")

	var before_lods := str(wm.call("get_active_lod_counts"))
	var target_x := 480.0
	var target_z := -420.0
	wm.call("teleport_to_coords", target_x, target_z, player)
	await process_frame
	ok = ok and _check(Vector2(player.global_position.x - target_x, player.global_position.z - target_z).length() < 2.0, "Teleport places player at distant coordinates")
	ok = ok and _check(int(wm.call("get_active_lod_counts").get("lod0", 0)) > 0 and not before_lods.is_empty(), "Chunks updated cleanly after distant teleport")
	var nearby: Array = wm.call("get_nearby_settlements", player.global_position, 1800.0)
	ok = ok and _check(not nearby.is_empty(), "Nearby settlements tracked after teleport")

	# Validate Hot/Cold Zone Enemy Spawner & HeightMapShape3D LOD0 collision
	var spawner := world.get_node_or_null("ExploreEnemySpawner")
	ok = ok and _check(spawner != null, "ExploreWorld contains ExploreEnemySpawner")
	if spawner != null:
		var hot_cfg: Dictionary = spawner.call("get_zone_cfg", "hot_zone")
		var cold_cfg: Dictionary = spawner.call("get_zone_cfg", "cold_zone")
		ok = ok and _check(float(hot_cfg.get("hp_multiplier", 1.0)) > float(cold_cfg.get("hp_multiplier", 1.0)), "Hot zone enemies have higher HP multiplier than Cold zone")
		ok = ok and _check(float(hot_cfg.get("spawn_interval_s", 20.0)) < float(cold_cfg.get("spawn_interval_s", 10.0)), "Hot zone spawns more frequently than Cold zone")
		ok = ok and _check(int(hot_cfg.get("max_active", 0)) > int(cold_cfg.get("max_active", 0)), "Hot zone allows more concurrent enemies than Cold zone")
		var s0: Dictionary = nearby[0]
		ok = ok and _check(str(spawner.call("classify_zone_at", Vector3(float(s0["x"]), 0.0, float(s0["z"])))) == "hot_zone", "Settlement center classifies as hot_zone")
		var spawned: Variant = spawner.call("spawn_zone_enemy_now", "hot_zone")
		ok = ok and _check(spawned != null and int(spawner.call("get_active_enemy_count")) >= 1, "Hot zone spawns valid enemy instance")

	paused = false
	world.queue_free()
	await process_frame
	return ok


func _test_main_menu_explore_button() -> bool:
	var ok := true
	var menu := MainMenuScene.instantiate()
	root.add_child(menu)
	await process_frame
	var btns: Array = menu.call("get_menu_buttons")
	var exp_btn: Variant = menu.call("get_explore_button")
	ok = ok and _check(btns.size() == 4, "MainMenu preserves get_menu_buttons().size() == 4")
	ok = ok and _check(exp_btn != null and exp_btn is Button, "MainMenu exposes get_explore_button()")
	menu.queue_free()
	await process_frame
	return ok
