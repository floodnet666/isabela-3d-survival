extends SceneTree

const SamplerRef := preload("res://scripts/game/explore_world_sampler.gd")
const WaterRef := preload("res://scripts/game/explore_water_helper.gd")
const CavernBuilderRef := preload("res://scripts/game/explore_cavern_builder.gd")
const CavernHelperRef := preload("res://scripts/game/explore_cavern_terrain_helper.gd")
const CavernMatsRef := preload("res://scripts/game/explore_cavern_materials.gd")
const ExploreScene := preload("res://scenes/game/explore_world.tscn")
const SessionRef := preload("res://scripts/game/explore_session_state.gd")

var _failed: int = 0


func _init() -> void:
	SessionRef.clear()
	var ok := true
	ok = ok and _test_center_plateau_across_seeds_and_profiles()
	ok = ok and _test_cavern_astrolabe_pivots_shaders_and_colliders()
	ok = ok and await _test_live_explore_world_cavern_integration()
	if ok and _failed == 0:
		print("ALL_TESTS_PASSED: test_ancient_cavern_center")
		quit(0)
	else:
		printerr("TESTS_FAILED: test_ancient_cavern_center count=%d" % _failed)
		quit(1)


func _check(cond: bool, msg: String) -> bool:
	if not cond:
		_failed += 1
		printerr("FAIL: %s" % msg)
	return cond


func _test_center_plateau_across_seeds_and_profiles() -> bool:
	var ok := true
	var sampler := SamplerRef.new()
	if not _check(sampler.load_spec("res://data/explore_world_spec.json"), "Loads explore_world_spec.json"):
		return false

	for prof in ["balanced", "urban_sprawl", "wilderness_frontier", "elemental_extremes"]:
		sampler.set_world_profile(prof)
		for sd in ["BR2049_SECTOR_07", "CAVERN_SEED_ALPHA", "ICE_WORLD_99"]:
			sampler.set_seed(sd)
			var sp := sampler.sample_point(0.0, 0.0)
			var h := float(sp["height_m"])
			ok = ok and _check(absf(h - CavernHelperRef.CAVERN_BEDROCK_Y) < 0.15 and not bool(sp["is_water"]), "Center (0,0) dry cavern bedrock on %s/%s (h=%.2f)" % [prof, sd, h])

			var near_s := sampler.settlements_in_bounds(-92.0, 92.0, -92.0, 92.0)
			var overlap_s := false
			for s in near_s:
				if Vector2(float(s["x"]), float(s["z"])).length() < 95.0:
					overlap_s = true
			ok = ok and _check(not overlap_s, "No random settlement overlaps cavern clear zone on %s/%s" % [prof, sd])

			var basins := WaterRef.basins_in_bounds(-92.0, 92.0, -92.0, 92.0, sampler)
			var overlap_b := false
			for b in basins:
				if Vector2(float(b["x"]), float(b["z"])).length() < 95.0:
					overlap_b = true
			ok = ok and _check(not overlap_b, "No random water/lava basin overlaps cavern clear zone on %s/%s" % [prof, sd])
	return ok


func _test_cavern_astrolabe_pivots_shaders_and_colliders() -> bool:
	var ok := true
	for sh_name in ["cavern_stone_moss", "cavern_trim_rune", "cavern_bronze_astrolabe", "cavern_crystal", "cavern_hologram", "cavern_godray", "cavern_water"]:
		var sh := load("res://shaders/%s.gdshader" % sh_name) as Shader
		ok = ok and _check(sh != null, "Shader loads: %s.gdshader" % sh_name)

	var cav := CavernBuilderRef.build_cavern(Vector3(0.0, 8.0, 0.0), true)
	root.add_child(cav)

	var rings: Dictionary = cav.call("get_astrolabe_rings")
	for k in ["outer", "mid", "inner", "core"]:
		var r := rings.get(k) as Node3D
		ok = ok and _check(r != null, "Astrolabe ring '%s' exists" % k)
		if r != null:
			ok = ok and _check(r.position.length() < 0.01, "Astrolabe ring '%s' has centered local pivot (0,0,0)" % k)

	var rot_before := {}
	for k in rings.keys():
		rot_before[k] = (rings[k] as Node3D).rotation
	cav._process(0.5)
	for k in rings.keys():
		var r := rings[k] as Node3D
		ok = ok and _check(not r.rotation.is_equal_approx(rot_before[k] as Vector3), "Astrolabe ring '%s' rotates independently" % k)

	ok = ok and _check(cav.find_child("CavernShallowWater", true, false) != null, "CavernShallowWater pool mesh exists")
	ok = ok and _check(cav.find_child("OculusGodRayBeam", true, false) != null, "OculusGodRayBeam mesh exists")
	ok = ok and _check(cav.find_child("Holo_Astrolabe_Cylinder", true, false) != null, "Holo_Astrolabe_Cylinder exists")
	ok = ok and _check(cav.find_child("Holo_Stellar_Map", true, false) != null, "Holo_Stellar_Map exists")

	var cols := cav.find_children("*", "StaticBody3D", true, false)
	ok = ok and _check(cols.size() >= 15, "Cavern includes StaticBody3D colliders for shell, floor, pillars, stalagmites (got %d)" % cols.size())
	var double_sided_ok := false
	for cs in cav.find_children("*", "CollisionShape3D", true, false):
		var csh := (cs as CollisionShape3D).shape as ConcavePolygonShape3D
		if csh != null and csh.backface_collision:
			double_sided_ok = true
			break
	ok = ok and _check(double_sided_ok, "Cave shell/floor trimesh colliders enable backface_collision=true")

	cav.queue_free()
	return ok


func _test_live_explore_world_cavern_integration() -> bool:
	var ok := true
	var world := ExploreScene.instantiate()
	root.add_child(world)
	await process_frame
	await process_frame

	var wm := world.get_node("ExploreWorldManager")
	var player := world.get_node("Player") as CharacterBody3D
	var we := world.get_node("WorldEnvironment") as WorldEnvironment
	var poi_reg = world.call("get_poi_registry")
	var cav := wm.call("get_cavern_node") as Node3D

	ok = ok and _check(cav != null and cav.global_position.distance_to(Vector3(0.0, 8.0, 0.0)) < 0.1, "ExploreWorldManager mounts AncientAstrolabeCavern at center (0, 8, 0)")

	await physics_frame
	var space := root.get_world_3d().direct_space_state
	var hit_out := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(45.0, 12.0, 0.0), Vector3(0.0, 12.0, 0.0), 1))
	var hit_in := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(0.0, 12.0, 0.0), Vector3(45.0, 12.0, 0.0), 1))
	ok = ok and _check(not hit_out.is_empty() and (hit_out["position"] as Vector3).x > 30.0, "Outer cave wall blocks entry from outside (hit_x=%.2f)" % (float((hit_out.get("position", Vector3.ZERO) as Vector3).x)))
	ok = ok and _check(not hit_in.is_empty() and (hit_in["position"] as Vector3).x < 30.0, "Inner cave wall blocks exit from inside (hit_x=%.2f)" % (float((hit_in.get("position", Vector3.ZERO) as Vector3).x)))
	var hit_door := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(0.0, 12.5, 46.0), Vector3(0.0, 12.5, 8.0), 1))
	ok = ok and _check(hit_door.is_empty(), "South portal doorway corridor is unobstructed (no cliff/wall blocking arch)")
	var cliff_mat := load("res://scripts/game/explore_cavern_materials.gd").call("get_sandstone_cliff_material", false) as StandardMaterial3D
	ok = ok and _check(cliff_mat != null and cliff_mat.uv1_world_triplanar, "Sandstone cliff material enables World Triplanar mapping")
	ok = ok and _check(cav.find_child("CAV_Monumental_Portal", true, false) != null and cav.find_child("CAV_Sandstone_Cliffs", true, false) != null and cav.find_child("CAV_Portal_Stairs", true, false) != null, "Portal, stratified cliffs, and stairs meshes are mounted")

	var cpoi: Dictionary = poi_reg.call("get_poi", "ancient_cavern_center")
	ok = ok and _check(not cpoi.is_empty() and str(cpoi.get("type", "")) == "cavern", "POIRegistry indexes ancient_cavern_center at center")
	ok = ok and _check(Vector2(float(cpoi["x"]), float(cpoi["z"])).length() < 0.01, "Cavern POI coordinates are (0, 0)")

	# Player starts outside South Entrance (surface volumetric fog OFF)
	ok = ok and _check(not we.environment.volumetric_fog_enabled, "Outside cavern entrance keeps volumetric_fog_enabled=false")

	# Walk player inside Cavern center -> triggers VolumetricFog & Glow boost
	player.global_position = Vector3(0.0, 9.0, 2.0)
	for _i in range(15):
		cav._process(0.1)
	ok = ok and _check(float(cav.call("get_cavern_blend")) > 0.8, "Entering cavern ramps cavern_blend -> 1.0")
	ok = ok and _check(we.environment.volumetric_fog_enabled and we.environment.glow_enabled, "Inside cavern enables VolumetricFog + Glow for Oculus god rays")

	# Walk back outside -> restores surface distance fog without volumetric fog
	player.global_position = Vector3(0.0, 8.2, 65.0)
	for _i in range(15):
		cav._process(0.1)
	ok = ok and _check(float(cav.call("get_cavern_blend")) < 0.05 and not we.environment.volumetric_fog_enabled, "Exiting cavern disables volumetric_fog_enabled cleanly")

	# Fast travel to Cavern POI lands safely at entrance (not roof)
	var map_modal: Control = world.get_node("ExploreHUD").call("get_map_modal")
	poi_reg.call("mark_discovered", "ancient_cavern_center")
	map_modal.call("open_map", player.global_position, 0.0, poi_reg.call("get_all_pois"), [])
	map_modal.call("select_poi_by_id", "ancient_cavern_center")
	ok = ok and _check(bool(map_modal.call("try_fast_travel")), "Fast travel to ancient_cavern_center succeeds")
	ok = ok and _check(player.global_position.y < 12.0 and player.global_position.z > 30.0, "Fast travel places player at Cavern South Entrance (pos=%s)" % str(player.global_position))

	paused = false
	world.queue_free()
	await process_frame
	return ok
