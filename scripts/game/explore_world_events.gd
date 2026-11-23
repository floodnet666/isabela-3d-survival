class_name ExploreWorldEvents
extends Node3D
## Dynamic surface events: Regional World Bosses (compass, <65m HUD bar, Legendary draft), 90-150s OrbitalDropPod rains, and MST road patrols.

const BossSentinelRef := preload("res://scripts/game/boss_sentinel.gd")
const DropPodRef := preload("res://scripts/game/orbital_drop_pod.gd")
const PickupCrateRef := preload("res://scripts/game/pickup_crate.gd")
const TopoRef := preload("res://scripts/game/explore_topology_helper.gd")
const ProfileRef := preload("res://scripts/game/explore_world_profile.gd")

signal auto_save_requested()

var defeated_bosses: Dictionary = {}

var _db: Variant
var _wm: Node
var _player: Node3D
var _entities_root: Node3D
var _spawner: Node
var _progression: Variant
var _poi_registry: Variant
var _hud: Node

var _boss_sites: Array[Dictionary] = []
var _active_boss: Node3D
var _active_boss_site_id: String = ""
var _boss_bar_shown: bool = false
var _pod_timer: float = 105.0
var _patrol_timer: float = 60.0
var _eval_accum: float = 0.0
var _rng := RandomNumberGenerator.new()


func setup(db: Variant, wm: Node, player: Node3D, entities_root: Node3D, spawner: Node, progression: Variant, poi_registry: Variant, hud: Node) -> void:
	_db = db; _wm = wm; _player = player; _entities_root = entities_root
	_spawner = spawner; _progression = progression; _poi_registry = poi_registry; _hud = hud
	_rng.randomize()
	_build_boss_sites()


func _build_boss_sites() -> void:
	_boss_sites.clear()
	if _poi_registry == null or not _poi_registry.has_method("get_all_pois"):
		return
	var boss_ids := ["white_reaper", "valkyrie_skull", "anubis_phantom"]
	var boss_names := {"white_reaper": "White Reaper", "valkyrie_skull": "Valkyrie Skull", "anubis_phantom": "Anubis Phantom"}
	var all_pois: Array = _poi_registry.call("get_all_pois")
	var idx := 0
	for p in all_pois:
		var pt := str(p.get("type", ""))
		if pt != "city" and pt != "pyramid":
			continue
		var bid := str(boss_ids[idx % boss_ids.size()])
		_boss_sites.append({
			"id": "boss_%s" % str(p["id"]),
			"poi_id": str(p["id"]),
			"boss_id": bid,
			"name": str(boss_names[bid]),
			"x": float(p["x"]) + 18.0,
			"z": float(p["z"]) - 18.0,
			"tier": 1 + (idx % 3),
			"type": "boss",
			"discovered": false,
		})
		idx += 1


func get_compass_markers(player_pos: Vector3, max_dist_m: float = 900.0) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var max_sq := max_dist_m * max_dist_m
	for s in _boss_sites:
		if bool(defeated_bosses.get(str(s["id"]), false)):
			continue
		var dx := float(s["x"]) - player_pos.x
		var dz := float(s["z"]) - player_pos.z
		if (dx * dx + dz * dz) <= max_sq:
			var entry := s.duplicate()
			entry["discovered"] = is_instance_valid(_active_boss) and _active_boss_site_id == str(s["id"])
			out.append(entry)
	return out


func _process(delta: float) -> void:
	if _player == null or _wm == null or not is_instance_valid(_player):
		return
	if bool(_wm.get("dungeon_mode")):
		return
	_eval_accum += delta
	if _eval_accum >= 0.5:
		_eval_accum = 0.0
		_tick_regional_boss()

	_pod_timer -= delta
	if _pod_timer <= 0.0:
		_pod_timer = _rng.randf_range(90.0, 150.0)
		trigger_orbital_pod_event(1 if _rng.randf() < 0.65 else 2)

	_patrol_timer -= delta
	if _patrol_timer <= 0.0:
		_patrol_timer = _rng.randf_range(55.0, 85.0)
		_try_spawn_road_patrol()


func _tick_regional_boss() -> void:
	var p := _player.global_position
	if _active_boss != null and is_instance_valid(_active_boss):
		var d := Vector2(p.x - _active_boss.global_position.x, p.z - _active_boss.global_position.z).length()
		if d <= 65.0 and not _boss_bar_shown:
			_boss_bar_shown = true
			if _hud != null and _hud.has_method("bind_boss"):
				_hud.call("bind_boss", _active_boss, int(_active_boss.get_meta("tier", 1)) * 5, str(_active_boss.get("display_name")))
		elif d > 75.0 and _boss_bar_shown:
			_boss_bar_shown = false
			if _hud != null and _hud.has_method("hide_boss_bar"):
				_hud.call("hide_boss_bar")
		return

	_active_boss = null
	_boss_bar_shown = false
	for s in _boss_sites:
		var sid := str(s["id"])
		if bool(defeated_bosses.get(sid, false)):
			continue
		var d := Vector2(p.x - float(s["x"]), p.z - float(s["z"])).length()
		if d <= 85.0:
			_spawn_world_boss(s)
			break


func _spawn_world_boss(site: Dictionary) -> void:
	if _db == null or _entities_root == null or not _wm.has_method("sample_point"):
		return
	var bx := float(site["x"]); var bz := float(site["z"])
	var sp: Dictionary = _wm.call("sample_point", bx, bz)
	var by := float(sp.get("height_m", 0.0)) + 0.12
	var boss := BossSentinelRef.new()
	boss.position = Vector3(bx, by, bz)
	boss.set_ground_sampler(Callable(_wm, "sample_point"))
	boss.set_meta("tier", int(site.get("tier", 1)))
	_entities_root.add_child(boss)
	boss.configure_from_balance(str(site["boss_id"]), _db, {"boss_tier": int(site.get("tier", 1))}, _player, _entities_root)
	_active_boss = boss
	_active_boss_site_id = str(site["id"])
	boss.capsule_rain_requested.connect(func(cnt: int) -> void: trigger_orbital_pod_event(cnt))
	boss.enraged.connect(func(_bid: String, salvo: int) -> void: trigger_orbital_pod_event(salvo))
	boss.died.connect(func(e: Node3D, _eid: String, xp: int, sc: int, _dc: float, pos: Vector3) -> void:
		_on_world_boss_died(site, e, xp, sc, pos)
	)
	if _hud != null and _hud.has_method("show_banner"):
		_hud.call("show_banner", "⚠ CHEFE REGIONAL DETECTADO: %s" % str(site["name"]).to_upper(), Color(1.0, 0.35, 0.25), 3.4)


func _on_world_boss_died(site: Dictionary, boss_node: Node3D, xp: int, sc: int, pos: Vector3) -> void:
	defeated_bosses[str(site["id"])] = true
	_boss_bar_shown = false
	if _hud != null and _hud.has_method("hide_boss_bar"):
		_hud.call("hide_boss_bar")
	if _progression != null:
		if _progression.has_method("on_enemy_killed"):
			_progression.call("on_enemy_killed", str(site["boss_id"]), xp, sc)
		if _progression.has_method("grant_rarity_draft"):
			_progression.call("grant_rarity_draft", "legendary")
	if boss_node != null and "unlock_skin_id" in boss_node:
		preload("res://scripts/game/settings_manager.gd").unlock_skin(str(boss_node.get("unlock_skin_id")))
	if _db != null and _entities_root != null:
		for i in range(2):
			var c := PickupCrateRef.new()
			var pid := "helmet_b" if i == 0 else "health_crate"
			c.position = pos + Vector3(1.5 * float(i * 2 - 1), 0.4, 0.8)
			_entities_root.add_child(c); c.configure(pid, _db.call("get_pickup", pid))
	if _hud != null and _hud.has_method("show_banner"):
		_hud.call("show_banner", "CHEFE %s DERROTADO! (RECOMPENSA LENDÁRIA)" % str(site["name"]).to_upper(), Color(1.0, 0.85, 0.28), 3.6)
	auto_save_requested.emit()


func trigger_orbital_pod_event(count: int = 1) -> void:
	if _entities_root == null or _wm == null or _player == null or _db == null:
		return
	if not _wm.has_method("sample_point"):
		return
	var p := _player.global_position
	var sp_p: Dictionary = _wm.call("sample_point", p.x, p.z)
	if bool(sp_p.get("is_water", false)):
		return
	var bosses_cfg: Dictionary = _db.call("get_bosses_cfg")
	var pod_cfg: Dictionary = bosses_cfg.get("drop_pod", {})
	var spawned := 0
	for _i in range(count):
		var ang := _rng.randf_range(0.0, TAU)
		var dist := _rng.randf_range(18.0, 30.0)
		var wx := p.x + cos(ang) * dist; var wz := p.z + sin(ang) * dist
		var sp: Dictionary = _wm.call("sample_point", wx, wz)
		if bool(sp.get("is_water", false)):
			continue
		var target := Vector3(wx, float(sp.get("height_m", p.y)), wz)
		var pod := DropPodRef.new()
		_entities_root.add_child(pod)
		pod.configure(target, _player, 10, pod_cfg)
		pod.pod_destroyed.connect(func(by_player: bool, _wpos: Vector3, xp: int) -> void:
			if by_player and _progression != null and _progression.has_method("add_xp"):
				_progression.call("add_xp", xp)
		)
		pod.pod_opened.connect(func(reinf_id: String, wpos: Vector3) -> void:
			if _spawner != null and _spawner.has_method("spawn_enemy_at"):
				_spawner.call("spawn_enemy_at", reinf_id, wpos + Vector3(0.0, 0.15, 0.0), true)
		)
		spawned += 1
	if spawned > 0 and _hud != null and _hud.has_method("show_banner"):
		_hud.call("show_banner", "⚠ CÁPSULA ORBITAL INIMIGA DETECTADA!", Color(1.0, 0.52, 0.24), 2.5)


func _try_spawn_road_patrol() -> void:
	if _wm == null or _spawner == null or not _spawner.has_method("spawn_enemy_at"):
		return
	var sampler: Variant = _wm.get("sampler")
	if sampler == null or int(_spawner.call("get_active_enemy_count")) >= 7:
		return
	var p := _player.global_position
	var segs: Array = sampler.road_segments_in_bounds(p.x - 95.0, p.x + 95.0, p.z - 95.0, p.z + 95.0)
	if segs.is_empty():
		return
	var seg: Dictionary = segs[_rng.randi_range(0, segs.size() - 1)]
	var mx := (float(seg["ax"]) + float(seg["bx"])) * 0.5
	var mz := (float(seg["az"]) + float(seg["bz"])) * 0.5
	var d := Vector2(mx - p.x, mz - p.z).length()
	if d < 18.0 or d > 65.0:
		return
	var sp: Dictionary = _wm.call("sample_point", mx, mz)
	if bool(sp.get("is_water", false)):
		return
	var y := float(sp.get("height_m", p.y)) + 0.15
	_spawner.call("spawn_enemy_at", "droid_tall", Vector3(mx, y, mz), false)
	_spawner.call("spawn_enemy_at", "droid_small", Vector3(mx + 2.2, y, mz - 1.5), false)


func export_state() -> Dictionary:
	return {"defeated_bosses": defeated_bosses.duplicate()}


func import_state(data: Dictionary) -> void:
	defeated_bosses = (data.get("defeated_bosses", {}) as Dictionary).duplicate()
