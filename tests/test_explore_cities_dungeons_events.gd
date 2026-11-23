extends SceneTree

const KitRef := preload("res://scripts/game/explore_kit_library.gd")
const SamplerRef := preload("res://scripts/game/explore_world_sampler.gd")
const CityBuilderRef := preload("res://scripts/game/explore_city_builder.gd")
const DungeonMgrRef := preload("res://scripts/game/explore_dungeon_manager.gd")
const WorldEventsRef := preload("res://scripts/game/explore_world_events.gd")
const POIRegistryRef := preload("res://scripts/game/explore_poi_registry.gd")
const WorldMgrRef := preload("res://scripts/game/explore_world_manager.gd")
const SpawnerRef := preload("res://scripts/game/explore_enemy_spawner.gd")
const ProgressionRef := preload("res://scripts/game/explore_progression.gd")
const SaveMgrRef := preload("res://scripts/game/explore_save_manager.gd")
const CompassRef := preload("res://scripts/game/explore_compass_bar.gd")
const HUDBossBarRef := preload("res://scripts/game/hud_boss_bar.gd")
const DropPodRef := preload("res://scripts/game/orbital_drop_pod.gd")
const BossRef := preload("res://scripts/game/boss_sentinel.gd")
const BalanceDBRef := preload("res://scripts/game/balance_db.gd")
const UpgradeSysRef := preload("res://scripts/game/upgrade_system.gd")
const LoadoutRef := preload("res://scripts/game/weapon_loadout.gd")
const InputSetupRef := preload("res://scripts/game/input_setup.gd")
const SessionRef := preload("res://scripts/game/explore_session_state.gd")


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	InputSetupRef.ensure_default_actions()
	if not InputMap.has_action("interact"):
		_fail("InputMap missing interact action"); return

	var db := BalanceDBRef.new()
	if not db.load_from_file("res://data/game_balance.json"):
		_fail("Failed to load game_balance.json"); return
	var kit := KitRef.new()
	kit.ensure_loaded()
	for req_key in ["city_gate", "city_citadel", "city_terrace_tower", "city_market_stall", "city_bridge", "portal_cave_mouth", "portal_bunker_hatch", "dungeon_corridor", "dungeon_chamber", "dungeon_altar", "loot_chest"]:
		if kit.get_mesh(req_key) == null:
			_fail("Missing Phase 4 kit mesh: %s" % req_key); return

	var sampler := SamplerRef.new()
	if not sampler.load_spec("res://data/explore_world_spec.json"):
		_fail("Failed to load explore_world_spec.json"); return
	sampler.set_seed("PHASE4_CITADEL_TEST")

	# 1. Citadel test (ramps <= 26 deg, upper terrace, colliders, POI city linkage)
	var sample_citadel := {
		"id": "sector_1_1", "cell": [1, 1], "x": 120.0, "z": 120.0,
		"target_height_m": 18.0, "plateau_radius_m": 68.0, "blend_radius_m": 40.0,
		"biome_id": "ruined_concrete_sprawl", "is_citadel": true,
	}
	var cit := CityBuilderRef.build_citadel_node(sample_citadel, sampler, kit, true)
	var cit_node := cit["node"] as Node3D
	if not bool(cit.get("is_citadel", false)) or int(cit.get("building_count", 0)) < 10:
		_fail("Citadel build failed count=%s" % str(cit.get("building_count", 0))); return
	if float(cit.get("ramp_slope_deg", 99.0)) > 26.0:
		_fail("Citadel ramp too steep: %.2f deg" % float(cit.get("ramp_slope_deg", 99.0))); return
	if float(cit.get("upper_terrace_y", 0.0)) <= 18.0:
		_fail("Citadel upper_terrace_y invalid"); return
	var cit_cols := cit_node.find_children("*", "StaticBody3D", true, false).size()
	if cit_cols < 8:
		_fail("Expected citadel StaticBody3D colliders >= 8, got %d" % cit_cols); return
	cit_node.free()

	# 2. Instanced Dungeon flow (enter -> set_dungeon_mode isolation -> chest loot -> exit -> save override)
	SessionRef.start_new_world("PHASE4_CITADEL_TEST", "balanced")
	var root := Node3D.new()
	get_root().add_child(root)
	var player := CharacterBody3D.new(); player.name = "Player"
	root.add_child(player)
	var entities := Node3D.new(); entities.name = "Entities"; root.add_child(entities)
	var wm := WorldMgrRef.new(); wm.name = "ExploreWorldManager"; wm.target_player_path = NodePath("../Player")
	root.add_child(wm)
	await process_frame
	SessionRef.consume_session()

	var spawner := SpawnerRef.new(); spawner.name = "Spawner"; root.add_child(spawner)
	spawner.setup(db, wm, player, entities)

	var upg := UpgradeSysRef.new(db)
	var loadout := LoadoutRef.new(db, upg)
	var prog := ProgressionRef.new()
	prog.setup(db, upg, loadout, player, false, 4242)

	var poi_reg := POIRegistryRef.new()
	poi_reg.build_from_sampler(wm.sampler)
	var cave_poi := {}
	for p in poi_reg.get_all_pois():
		if str(p.get("type", "")) in ["cave", "bunker"]:
			cave_poi = p; break
	if cave_poi.is_empty():
		_fail("No cave/bunker POI found in world"); return

	player.global_position = Vector3(float(cave_poi["x"]), float(cave_poi.get("y", 10.0)), float(cave_poi["z"]))
	var surface_before := player.global_position

	var dm := DungeonMgrRef.new(); root.add_child(dm)
	dm.setup(wm, player, entities, spawner, prog, poi_reg, null, db)
	if not dm.enter_dungeon(cave_poi):
		_fail("enter_dungeon returned false"); return
	if not dm.in_dungeon or player.global_position.y > -400.0:
		_fail("Player not moved to y=-450 dungeon: %s" % str(player.global_position)); return
	if not wm.dungeon_mode or not spawner.dungeon_mode or wm._chunks_root.visible or wm._sea_plane.visible:
		_fail("set_dungeon_mode(true) failed to isolate surface/water/spawner"); return

	var payload := SaveMgrRef.build_save_payload({
		"seed": "PHASE4_CITADEL_TEST",
		"player": {"pos": [dm.surface_return_pos.x, dm.surface_return_pos.y, dm.surface_return_pos.z]},
		"discovery": dm.export_state(),
	})
	if float((payload["player"]["pos"] as Array)[1]) < -100.0:
		_fail("Dungeon save pos leaked underground Y"); return

	for e in dm._dungeon_enemies:
		if is_instance_valid(e): e.free()
	dm._dungeon_enemies.clear()
	player.global_position = dm._dungeon_info["chest_pos"]
	dm.try_interact()
	if not bool(dm.opened_chests.get(str(cave_poi["id"]), false)) or prog.current_xp <= 0:
		_fail("Chest loot failed to register or grant XP"); return
	if prog.pending_upgrade_drafts < 1:
		_fail("Expected Epic draft queued from first dungeon chest"); return

	player.global_position = dm._dungeon_info["exit_pos"]
	if not dm.try_interact() or dm.in_dungeon:
		_fail("exit_dungeon via try_interact failed"); return
	if wm.dungeon_mode or spawner.dungeon_mode or not wm._chunks_root.visible:
		_fail("set_dungeon_mode(false) failed to restore surface"); return
	if Vector2(player.global_position.x - surface_before.x, player.global_position.z - surface_before.z).length() > 1.0:
		_fail("Exit dungeon did not restore surface position"); return

	# 3. OrbitalDropPod elevated terrain landing test (y = 24.0)
	var pod := DropPodRef.new()
	entities.add_child(pod)
	pod.configure(Vector3(10.0, 24.0, -10.0), player, 10, {"telegraph_s": 0.04, "open_delay_s": 1.0, "fall_speed_mps": 60.0, "spawn_y_m": 12.0})
	for _t in range(25):
		pod._process(0.02)
		if pod._landed: break
	if not pod._landed or absf(pod.global_position.y - 24.0) > 0.1:
		_fail("OrbitalDropPod elevated landing failed: landed=%s y=%.2f" % [str(pod._landed), pod.global_position.y]); return

	# 4. BossSentinel + HUDBossBar + ExploreWorldEvents compass markers
	var boss := BossRef.new()
	boss.position = Vector3(40.0, 18.0, 40.0)
	boss.set_ground_sampler(Callable(wm, "sample_point"))
	entities.add_child(boss)
	boss.configure_from_balance("white_reaper", db, {"boss_tier": 1}, player, entities)
	var bbar := HUDBossBarRef.new(); root.add_child(bbar)
	bbar.bind_boss(boss, 5, boss.display_name)
	if not bbar.visible:
		_fail("HUDBossBar failed to become visible on bind_boss"); return
	var wev := WorldEventsRef.new(); root.add_child(wev)
	wev.setup(db, wm, player, entities, spawner, prog, poi_reg, null)
	if CompassRef.color_for_poi_type("boss", false) != Color(1.0, 0.22, 0.22, 1.0):
		_fail("Compass boss color mismatch"); return

	root.queue_free()
	await process_frame
	print("TEST_EXPLORE_CITIES_DUNGEONS_EVENTS_PASS")
	quit(0)


func _fail(msg: String) -> void:
	push_error(msg)
	quit(1)
