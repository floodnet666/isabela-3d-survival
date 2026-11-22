extends SceneTree

const TerrainBuilderRef := preload("res://scripts/game/biome_terrain3d_builder.gd")
const AAAVFXRef := preload("res://scripts/game/aaa_vfx_library.gd")

var _failed: int = 0


func _check(cond: bool, msg: String) -> void:
	if not cond:
		push_error("ASSERTION FAILED: " + msg)
		_failed += 1


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await _test_terrain3d_builder()
	await _test_aaa_vfx_library()
	await _test_biome_swaps_visibility()

	if _failed == 0:
		print("ALL_TESTS_PASSED: test_aaa_terrain3d_and_vfx")
		quit(0)
	else:
		print("FAILED_TESTS: %d" % _failed)
		quit(1)


func _test_terrain3d_builder() -> void:
	var holder := Node3D.new()
	get_root().add_child(holder)
	_check(TerrainBuilderRef.is_available(), "Terrain3D GDExtension v1.1.0 must be loaded")
	for bid in ["desert_coast", "sand_dunes_pyramid", "cryo_glacier", "volcanic_caldera"]:
		var t: Node = TerrainBuilderRef.build_terrain(holder, bid)
		_check(t != null, "BiomeTerrain3DBuilder builds Terrain3D for " + bid)
		if t != null:
			_check(int(t.get("collision_mode")) == 0, "Terrain3D collision_mode must be DISABLED (0) for " + bid)
			var data: Object = t.get("data")
			_check(data != null and int(data.call("get_region_count")) >= 1, "Terrain3D has imported heightmap region for " + bid)
			var h0: float = float(data.call("get_height", Vector3.ZERO))
			_check(h0 < -0.05, "Terrain3D height at origin recessed below floor (y=%.3f) for %s" % [h0, bid])
	var indoor: Node = TerrainBuilderRef.build_terrain(holder, "mothership_interior")
	_check(indoor == null, "mothership_interior skips outdoor Terrain3D")
	holder.queue_free()
	await process_frame


func _test_aaa_vfx_library() -> void:
	var root_n := Node3D.new()
	get_root().add_child(root_n)
	AAAVFXRef.warmup(root_n)
	_check(AAAVFXRef.has_shared_cache(), "AAAVFXLibrary shared cache initialized")
	for bid in ["desert_coast", "sand_dunes_pyramid", "mothership_interior", "cryo_glacier", "volcanic_caldera"]:
		var fx_parent := Node3D.new()
		root_n.add_child(fx_parent)
		AAAVFXRef.spawn_biome_vfx(fx_parent, bid)
		_check(fx_parent.get_child_count() >= 2, "AAAVFXLibrary spawns biome emitters for " + bid)
	AAAVFXRef.spawn_aaa_explosion(root_n, Vector3(1.0, 1.0, 1.0), 2.5, Color(1.0, 0.5, 0.1))
	AAAVFXRef.spawn_aaa_muzzle_flash(root_n, Vector3(0.0, 1.2, 0.0), Color(1.0, 0.85, 0.3))
	root_n.queue_free()
	await process_frame


func _test_biome_swaps_visibility() -> void:
	var ps := load("res://scenes/game/playable_arena.tscn") as PackedScene
	var arena := ps.instantiate() as Node3D
	get_root().add_child(arena)
	for _i in range(4):
		await physics_frame

	var bm := arena.find_child("BiomeManager", true, false)
	var gm: Node = arena.get("game_manager")
	var bcfg: Dictionary = gm.get("balance_db").call("get_biomes_cfg")
	var types: Dictionary = bcfg.get("types", {})
	var wp := arena.get_node_or_null("WaterPlane") as Node3D
	var sb := arena.get_node_or_null("ENV_DesertCoast/SandSeabed") as Node3D
	var sr := arena.get_node_or_null("ENV_DesertCoast/SM_ShoreRocks") as Node3D

	for bid in ["desert_coast", "sand_dunes_pyramid", "mothership_interior", "cryo_glacier", "volcanic_caldera", "desert_coast"]:
		bm.call("_swap_biome_now", bid, types[bid] as Dictionary, bcfg, 303)
		await physics_frame
		var is_coast: bool = bid == "desert_coast"
		_check(wp != null and wp.visible == is_coast, "WaterPlane visibility=%s in %s" % [str(is_coast), bid])
		_check(sr != null and sr.visible == is_coast, "SM_ShoreRocks visibility=%s in %s" % [str(is_coast), bid])
		_check(sb != null and not sb.visible, "SandSeabed hidden when Terrain3D active in " + bid)
		var tnode := arena.find_child("BiomeTerrain3D_" + bid, true, false)
		_check((tnode != null) == (bid != "mothership_interior"), "BiomeTerrain3D node presence matches outdoor biome: " + bid)

	arena.queue_free()
	await physics_frame
