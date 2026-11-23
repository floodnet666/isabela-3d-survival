extends SceneTree

const SamplerRef := preload("res://scripts/game/explore_world_sampler.gd")
const BiomeMatsRef := preload("res://scripts/game/explore_biome_materials.gd")
const KitRef := preload("res://scripts/game/explore_kit_library.gd")
const WaterRef := preload("res://scripts/game/explore_water_helper.gd")
const AtmosphereRef := preload("res://scripts/game/explore_atmosphere.gd")
const SettlementBuilderRef := preload("res://scripts/game/explore_settlement_builder.gd")
const CombatHelperRef := preload("res://scripts/game/player_combat_helper.gd")
const SettingsManagerRef := preload("res://scripts/game/settings_manager.gd")
const BalanceDBRef := preload("res://scripts/game/balance_db.gd")
const PlayerScene := preload("res://scenes/game/player_isabela.tscn")
const ExploreWorldScene := preload("res://scenes/game/explore_world.tscn")

var _failed: int = 0


func _init() -> void:
	var ok := true
	ok = ok and _test_seven_biomes_and_weights()
	ok = ok and _test_texture_arrays_and_exp_kits()
	ok = ok and await _test_oasis_lava_and_player_water_check()
	ok = ok and await _test_atmosphere_and_live_scene()
	if ok and _failed == 0:
		print("ALL_TESTS_PASSED: test_explore_biomes_v2")
		quit(0)
	else:
		printerr("TESTS_FAILED: test_explore_biomes_v2 count=%d" % _failed)
		quit(1)


func _check(cond: bool, msg: String) -> bool:
	if not cond:
		_failed += 1
		printerr("FAIL: %s" % msg)
	return cond


func _test_seven_biomes_and_weights() -> bool:
	var ok := true
	var sampler := SamplerRef.new()
	if not _check(sampler.load_spec("res://data/explore_world_spec.json"), "Loads explore_world_spec.json"):
		return false

	var seen: Dictionary = {}
	var max_glacier_h := -INF
	var weight_sum_ok := true
	for gz in range(-2000, 2001, 160):
		for gx in range(-2000, 2001, 160):
			var sp := sampler.sample_point(float(gx), float(gz))
			var bid := str(sp["biome_id"])
			seen[bid] = true
			if bid == "cryo_glacier":
				max_glacier_h = maxf(max_glacier_h, float(sp["height_m"]))
			var bw: PackedFloat32Array = sp["biome_weights"]
			var s := 0.0
			for v in bw:
				s += v
			if bw.size() != 7 or absf(s - 1.0) > 0.01:
				weight_sum_ok = false

	var expected := [
		"desert_coast", "sand_dunes_pyramid", "cryo_glacier",
		"volcanic_caldera", "mothership_wreck", "forest_wasteland", "ruined_concrete_sprawl"
	]
	for req in expected:
		ok = ok and _check(seen.has(req), "Biome '%s' represented across 4096m world (seen=%s)" % [req, str(seen.keys())])
	ok = ok and _check(weight_sum_ok, "Continuous 7-biome weights sum to 1.0")
	ok = ok and _check(max_glacier_h >= 22.0, "cryo_glacier reaches alpine peaks >= 22m (got %.2f)" % max_glacier_h)
	return ok


func _test_texture_arrays_and_exp_kits() -> bool:
	var ok := true
	var t_mat := BiomeMatsRef.create_terrain_material(-12.0)
	ok = ok and _check(t_mat != null, "Creates Texture2DArray terrain ShaderMaterial")
	var stats := BiomeMatsRef.get_texture_array_stats()
	ok = ok and _check(int(stats.get("layers", 0)) == 9, "Albedo Texture2DArray has 9 layers (got %s)" % str(stats.get("layers")))
	ok = ok and _check(int(stats.get("normal_layers", 0)) == 9, "Normal Texture2DArray has 9 layers")
	ok = ok and _check(int(stats.get("rough_layers", 0)) == 9, "Rough Texture2DArray has 9 layers")
	ok = ok and _check(int(stats.get("width", 0)) == 1024 and int(stats.get("height", 0)) == 1024, "Texture2DArray uniform 1024x1024")
	ok = ok and _check(bool(stats.get("has_mipmaps", false)), "Texture2DArray has mipmaps")

	var kit := KitRef.new()
	kit.ensure_loaded()
	var exp_ids := [
		"palm_tree", "oasis_reeds", "pyramid_landmark", "sandstone_obelisk",
		"pine_tree", "forest_bush", "mossy_boulder", "frozen_pine",
		"ice_spire", "cryo_crystal", "basalt_column", "obsidian_spire",
		"magma_vent", "mothership_pylon", "crash_hull", "shore_rocks",
		"sand_pillar", "sand_arch", "cryo_pillar", "cryo_arch",
		"volc_pillar", "volc_arch", "ship_pillar", "ship_arch"
	]
	for eid in exp_ids:
		var m := kit.get_mesh(eid)
		ok = ok and _check(m != null and m.get_surface_count() > 0, "Kit loads mesh '%s'" % eid)

	var sampler := SamplerRef.new()
	sampler.load_spec("res://data/explore_world_spec.json")
	var cryo_built := SettlementBuilderRef.build_settlement_node({"id": "test_cryo", "x": 0.0, "z": 0.0, "target_height_m": 20.0, "plateau_radius_m": 46.0, "biome_id": "cryo_glacier"}, sampler, kit, false)
	var cryo_node := cryo_built["node"] as Node3D
	var cryo_has_br := false
	var cryo_has_native := false
	for ch in cryo_node.get_children():
		if ch.name.begins_with("District_monolith_tower") or ch.name.begins_with("District_ruin_apartment"):
			cryo_has_br = true
		if ch.name.begins_with("District_cryo_") or ch.name.begins_with("District_ice_") or ch.name.begins_with("District_frozen_"):
			cryo_has_native = true
	cryo_node.free()
	ok = ok and _check(not cryo_has_br and cryo_has_native, "cryo_glacier settlements use cryo assets without Blade Runner skyscrapers")
	return ok


func _test_oasis_lava_and_player_water_check() -> bool:
	var ok := true
	var sampler := SamplerRef.new()
	sampler.load_spec("res://data/explore_world_spec.json")
	var basins := WaterRef.basins_in_bounds(-2048.0, 2048.0, -2048.0, 2048.0, sampler)
	var oasis_b: Dictionary = {}
	var lava_b: Dictionary = {}
	for b in basins:
		if str(b["kind"]) == "oasis" and oasis_b.is_empty():
			oasis_b = b
		elif str(b["kind"]) == "lava" and lava_b.is_empty():
			lava_b = b
	ok = ok and _check(not oasis_b.is_empty(), "At least 1 deterministic Oasis generated in desert_coast")
	ok = ok and _check(not lava_b.is_empty(), "At least 1 deterministic Lava pool generated in volcanic_caldera")

	if not oasis_b.is_empty():
		var ox := float(oasis_b["x"])
		var oz := float(oasis_b["z"])
		var orad := float(oasis_b["radius_m"])
		var wy := WaterRef.get_water_surface_y(ox, oz, sampler)
		ok = ok and _check(absf(wy - float(oasis_b["surface_y"])) < 0.05, "get_water_surface_y returns oasis surface Y")
		var center_h := float(sampler.raw_height_and_river(ox, oz)["height"])
		ok = ok and _check(center_h < wy - 1.5, "Oasis center terrain carved below water surface (center=%.2f < surf=%.2f)" % [center_h, wy])
		var rim_ok := true
		for dir in [Vector2(orad, 0), Vector2(-orad, 0), Vector2(0, orad), Vector2(0, -orad)]:
			var rh := float(sampler.raw_height_and_river(ox + dir.x, oz + dir.y)["height"])
			if rh < wy:
				rim_ok = false
		ok = ok and _check(rim_ok, "Oasis perimeter rim stays above water surface on all 4 cardinal sides")

	if not lava_b.is_empty():
		var lx := float(lava_b["x"])
		var lz := float(lava_b["z"])
		var lrad := float(lava_b["radius_m"])
		var lsy := float(lava_b["surface_y"])
		var lcenter := float(sampler.raw_height_and_river(lx, lz)["height"])
		ok = ok and _check(lcenter < lsy - 1.5, "Lava pool center carved below lava surface (center=%.2f < surf=%.2f)" % [lcenter, lsy])
		var lrim_ok := true
		for dir in [Vector2(lrad, 0), Vector2(-lrad, 0), Vector2(0, lrad), Vector2(0, -lrad)]:
			if float(sampler.raw_height_and_river(lx + dir.x, lz + dir.y)["height"]) < lsy:
				lrim_ok = false
		ok = ok and _check(lrim_ok, "Lava pool rim stays above lava surface on all 4 cardinal sides")

	if not oasis_b.is_empty():
		var ox := float(oasis_b["x"])
		var oz := float(oasis_b["z"])
		var wy := WaterRef.get_water_surface_y(ox, oz, sampler)

		var db := BalanceDBRef.new()
		db.load_from_file("res://data/game_balance.json")
		var p := PlayerScene.instantiate() as CharacterBody3D
		root.add_child(p)
		await process_frame
		p.set_meta("unbounded_movement", true)
		p.set_meta("water_y_fn", Callable(WaterRef, "get_water_surface_y").bind(sampler))
		var cfg := db.get_player_cfg()

		# Dry land below y=0.08m (e.g. y=-4.0m) outside any oasis/sea must NOT trigger water drag
		p.global_position = Vector3(ox + 90.0, -4.0, oz + 90.0)
		var dry_y := WaterRef.get_water_surface_y(p.global_position.x, p.global_position.z, sampler)
		if dry_y < -9000.0:
			ok = ok and _check(not CombatHelperRef.is_in_shallow_water(p, cfg), "Dry land at y=-4m does NOT trigger shallow water when unbounded")
		# Inside oasis at water surface MUST trigger shallow water
		p.global_position = Vector3(ox, wy - 0.1, oz)
		ok = ok and _check(CombatHelperRef.is_in_shallow_water(p, cfg), "Inside oasis triggers shallow water check")
		var spd_dry := CombatHelperRef.compute_move_speed(cfg, null, null, false, false, -4.0, 1.0, 0)
		var spd_wet := CombatHelperRef.compute_move_speed(cfg, null, null, false, false, wy - 0.1, 1.0, 1)
		ok = ok and _check(spd_dry > spd_wet, "Water drag slows movement only in water (dry=%.2f > wet=%.2f)" % [spd_dry, spd_wet])
		p.queue_free()
		await process_frame
	return ok


func _test_atmosphere_and_live_scene() -> bool:
	var ok := true
	var world := ExploreWorldScene.instantiate()
	root.add_child(world)
	await process_frame
	await process_frame

	var wm := world.get_node_or_null("ExploreWorldManager")
	var we := world.get_node_or_null("WorldEnvironment") as WorldEnvironment
	ok = ok and _check(wm != null and we != null, "Live ExploreWorld has manager and WorldEnvironment")
	if wm != null and we != null:
		var atmo: Node = wm.call("get_atmosphere")
		ok = ok and _check(atmo != null, "ExploreAtmosphere node active")
		if atmo != null:
			var t0 := float(atmo.call("get_time_hours"))
			atmo._process(30.0)
			ok = ok and _check(absf(float(atmo.call("get_time_hours")) - fposmod(t0 + 1.0, 24.0)) < 0.05, "Atmosphere advances 1h per 30s real time")
			var tstr := str(atmo.call("get_time_string"))
			ok = ok and _check(tstr.length() == 5 and tstr.contains(":"), "Atmosphere formats 24h clock string (got '%s')" % tstr)
			for b in wm.get("sampler").spec.get("biomes", []):
				if str(b["id"]) == "cryo_glacier":
					atmo.call("set_biome", b, true)
					ok = ok and _check(str(atmo.call("get_weather_type")) == "blizzard", "cryo_glacier sets blizzard weather")
				elif str(b["id"]) == "volcanic_caldera":
					atmo.call("set_biome", b, true)
					ok = ok and _check(str(atmo.call("get_weather_type")) == "embers", "volcanic_caldera sets embers weather")
		ok = ok and _check(we.environment != null and we.environment.fog_enabled, "WorldEnvironment keeps fog_enabled=true")
		SettingsManagerRef.apply_video(self)
		ok = ok and _check(we.environment.fog_enabled and not we.environment.volumetric_fog_enabled, "Distance fog preserved after apply_video")

	world.queue_free()
	await process_frame
	return ok
