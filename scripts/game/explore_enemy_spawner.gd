class_name ExploreEnemySpawner
extends Node3D
## Hot/Cold zone enemy encounter spawner for Explore Mode: weak scouts in open desert, heavy mechs in ruins/cities.

const BalanceDBRef := preload("res://scripts/game/balance_db.gd")
const PickupCrateRef := preload("res://scripts/game/pickup_crate.gd")
const ProfileRef := preload("res://scripts/game/explore_world_profile.gd")

const ENEMY_SCENES := {
	"droid_small": preload("res://scenes/game/droid_small_enemy.tscn"),
	"droid_tall": preload("res://scenes/game/droid_tall_enemy.tscn"),
	"mech_leela": preload("res://scenes/game/mech_leela.tscn"),
	"mech_mike": preload("res://scenes/game/mech_mike.tscn"),
	"mech_stan": preload("res://scenes/game/mech_stan.tscn"),
	"mech_george": preload("res://scenes/game/mech_george.tscn"),
}

signal zone_changed(zone_id: String, zone_cfg: Dictionary)
signal enemy_killed(enemy_id: String, xp_reward: int, score_reward: int)

var _db: BalanceDBRef
var _wm: Node
var _player: Node3D
var _entities_root: Node3D
var _encounters_cfg: Dictionary = {}
var _zones_cfg: Dictionary = {}

var _active_enemies: Array[Node3D] = []
var _rng := RandomNumberGenerator.new()
var _current_zone_id: String = "cold_zone"
var _spawn_timer: float = 5.0
var _eval_accum: float = 0.0
var _garrison_cooldowns: Dictionary = {} # settlement_id -> timestamp_s
var _elapsed_s: float = 0.0
var _kills: int = 0
var dungeon_mode: bool = false


func setup(balance_db: BalanceDBRef, world_mgr: Node, player: Node3D, entities_root: Node3D) -> void:
	_db = balance_db
	_wm = world_mgr
	_player = player
	_entities_root = entities_root
	_rng.randomize()
	if _wm != null and _wm.get("sampler") != null:
		_encounters_cfg = _wm.get("sampler").spec.get("encounters", {})
		_zones_cfg = _encounters_cfg.get("zones", {})
	_refresh_zone(true)


func set_dungeon_mode(active: bool) -> void:
	dungeon_mode = active
	if active:
		var kept: Array[Node3D] = []
		for e in _active_enemies:
			if is_instance_valid(e) and e.is_in_group("dungeon_entity"):
				kept.append(e)
			elif is_instance_valid(e):
				e.queue_free()
		_active_enemies = kept


func _process(delta: float) -> void:
	if dungeon_mode:
		return
	if _player == null or _wm == null or _entities_root == null or _zones_cfg.is_empty():
		return
	_elapsed_s += delta
	_eval_accum += delta
	if _eval_accum >= 0.45:
		_eval_accum = 0.0
		_refresh_zone(false)
		_despawn_far_enemies()

	var zcfg := get_zone_cfg(_current_zone_id)
	var max_act := int(zcfg.get("max_active", 3))
	if preload("res://scripts/game/explore_cavern_terrain_helper.gd").compute_interior_factor(_player.global_position) > 0.35:
		return
	if get_active_enemy_count() < max_act:
		_spawn_timer -= delta
		if _spawn_timer <= 0.0:
			spawn_zone_enemy_now(_current_zone_id)
			_spawn_timer = float(zcfg.get("spawn_interval_s", 18.0)) * _rng.randf_range(0.85, 1.15)


func classify_zone_at(world_pos: Vector3) -> String:
	if _wm == null or not _wm.has_method("sample_point"):
		return "cold_zone"
	var sp: Dictionary = _wm.call("sample_point", world_pos.x, world_pos.z)
	var blend := float(sp.get("settlement_blend", 0.0))
	var hot_min := float(_zones_cfg.get("hot_zone", {}).get("min_settlement_blend", 0.55))
	var border_min := float(_zones_cfg.get("border_zone", {}).get("min_settlement_blend", 0.15))
	if blend >= hot_min:
		return "hot_zone"
	if blend >= border_min:
		return "border_zone"
	return "cold_zone"


func get_current_zone_id() -> String:
	return _current_zone_id


func get_zone_cfg(zone_id: String) -> Dictionary:
	return _zones_cfg.get(zone_id, {})


func get_active_enemy_count() -> int:
	var kept: Array[Node3D] = []
	for e in _active_enemies:
		if is_instance_valid(e) and not e.is_queued_for_deletion():
			kept.append(e)
	_active_enemies = kept
	return _active_enemies.size()


func has_hostile_within(world_pos: Vector3, radius_m: float) -> bool:
	var r2 := radius_m * radius_m
	for e in _active_enemies:
		if is_instance_valid(e) and not e.is_queued_for_deletion():
			var dx := e.global_position.x - world_pos.x
			var dz := e.global_position.z - world_pos.z
			if (dx * dx + dz * dz) <= r2:
				return true
	return false


func get_kills() -> int:
	return _kills


func set_kills(k: int) -> void:
	_kills = maxi(0, k)


func get_elapsed_s() -> float:
	return _elapsed_s


func set_elapsed_s(t: float) -> void:
	_elapsed_s = maxf(0.0, t)


func has_enemy_near(pos: Vector3, radius_m: float = 18.0) -> bool:
	var r2 := radius_m * radius_m
	for e in _active_enemies:
		if is_instance_valid(e) and not e.is_queued_for_deletion():
			var ep := e.global_position if e.is_inside_tree() else e.position
			var dx := ep.x - pos.x
			var dz := ep.z - pos.z
			if dx * dx + dz * dz < r2:
				return true
	return false


func spawn_zone_enemy_now(zone_id: String) -> Node3D:
	if _db == null or _player == null or _entities_root == null:
		return null
	var zcfg := get_zone_cfg(zone_id)
	var eid := _pick_weighted_enemy(zcfg.get("pool", []))
	var pos := _find_valid_spawn_pos()
	if pos.y < -900.0:
		return null
	var wave_equiv := 1 if zone_id == "cold_zone" else (4 if zone_id == "border_zone" else 8)
	return spawn_enemy_at(eid, pos, false, float(zcfg.get("hp_multiplier", 1.0)), float(zcfg.get("damage_multiplier", 1.0)), wave_equiv, float(zcfg.get("crate_drop_bonus", 0.0)))


func spawn_enemy_at(eid: String, pos: Vector3, allow_dungeon: bool = false, hp_mult: float = 1.0, dmg_mult: float = 1.0, wave_equiv: int = 4, drop_bonus: float = 0.0) -> Node3D:
	if _db == null or _player == null or _entities_root == null:
		return null
	if dungeon_mode and not allow_dungeon:
		return null
	var scene: PackedScene = ENEMY_SCENES.get(eid) as PackedScene
	if scene == null:
		return null
	var enemy := scene.instantiate() as Node3D
	enemy.position = pos
	_entities_root.add_child(enemy)
	var spec := {"wave": wave_equiv, "hp_multiplier": hp_mult, "damage_multiplier": dmg_mult}
	if enemy.has_method("configure_from_balance"):
		enemy.call("configure_from_balance", eid, _db, spec, _player, _entities_root)
	if enemy.has_signal("died"):
		enemy.connect("died", func(_e: Node3D, dead_id: String, xp: int, sc: int, drop_ch: float, wpos: Vector3) -> void:
			_kills += 1
			enemy_killed.emit(dead_id, xp, sc)
			if _rng.randf() <= clampf(drop_ch + drop_bonus, 0.0, 0.85):
				_spawn_loot_crate(wpos)
		)
	_active_enemies.append(enemy)
	return enemy


func _refresh_zone(initial: bool) -> void:
	if _player == null:
		return
	var next_z := classify_zone_at(_player.global_position)
	if initial or next_z != _current_zone_id:
		_current_zone_id = next_z
		var zcfg := get_zone_cfg(next_z)
		zone_changed.emit(next_z, zcfg)
		_spawn_timer = minf(_spawn_timer, float(zcfg.get("spawn_interval_s", 16.0)) * 0.5)
		if next_z == "hot_zone" and not initial:
			_maybe_spawn_hot_garrison(zcfg)


func _maybe_spawn_hot_garrison(zcfg: Dictionary) -> void:
	if _wm == null or not _wm.has_method("get_nearby_settlements"):
		return
	var near: Array = _wm.call("get_nearby_settlements", _player.global_position, 140.0)
	if near.is_empty():
		return
	var sid := str(near[0]["id"])
	var cd := float(_encounters_cfg.get("hot_garrison_cooldown_s", 90.0))
	if _garrison_cooldowns.has(sid) and (_elapsed_s - float(_garrison_cooldowns[sid])) < cd:
		return
	_garrison_cooldowns[sid] = _elapsed_s
	var g_count := int(zcfg.get("garrison_count", 3))
	var max_act := int(zcfg.get("max_active", 8))
	for _i in range(g_count):
		if get_active_enemy_count() >= max_act:
			break
		spawn_zone_enemy_now("hot_zone")


func _find_valid_spawn_pos() -> Vector3:
	var half_b: float = float(_wm.get("sampler").world_bounds_half_m) if (_wm != null and _wm.get("sampler") != null) else ProfileRef.DEFAULT_BOUNDS_HALF_M
	if _wm == null or not _wm.has_method("sample_point"):
		return ProfileRef.clamp_spawn_pos(_player.global_position + Vector3(22.0, 0.0, 0.0), half_b, 8.0)
	var min_r := float(_encounters_cfg.get("spawn_min_dist_m", 18.0))
	var max_r := float(_encounters_cfg.get("spawn_max_dist_m", 34.0))
	var p := _player.global_position
	var space := get_world_3d().direct_space_state if is_inside_tree() else null
	for _attempt in range(18):
		var ang := _rng.randf_range(0.0, TAU)
		var dist := _rng.randf_range(min_r, max_r)
		var wx := p.x + cos(ang) * dist
		var wz := p.z + sin(ang) * dist
		if not ProfileRef.is_within_bounds(wx, wz, half_b, 8.0):
			continue
		if preload("res://scripts/game/explore_cavern_terrain_helper.gd").is_in_cavern_clear_zone(wx, wz, 38.0):
			continue
		var sp: Dictionary = _wm.call("sample_point", wx, wz)
		if bool(sp.get("is_water", false)) or float(sp.get("slope_deg", 0.0)) > 28.0:
			continue
		var y := float(sp.get("height_m", 0.0))
		if space != null:
			var q := PhysicsRayQueryParameters3D.create(Vector3(wx, y + 18.0, wz), Vector3(wx, y + 0.5, wz), 1)
			if not space.intersect_ray(q).is_empty():
				continue
		return Vector3(wx, y + 0.15, wz)
	return Vector3(0.0, -999.0, 0.0)


func _despawn_far_enemies() -> void:
	var max_d := float(_encounters_cfg.get("despawn_distance_m", 78.0))
	var p := _player.global_position
	for e in _active_enemies:
		if is_instance_valid(e) and Vector2(e.global_position.x - p.x, e.global_position.z - p.z).length() > max_d:
			e.queue_free()


func _pick_weighted_enemy(pool: Array) -> String:
	if pool.is_empty():
		return "droid_small"
	var total := 0.0
	for item in pool:
		total += maxf(0.01, float(item.get("weight", 1.0)))
	var r := _rng.randf() * total
	var acc := 0.0
	for item in pool:
		acc += maxf(0.01, float(item.get("weight", 1.0)))
		if r <= acc:
			return str(item.get("id", "droid_small"))
	return str(pool[pool.size() - 1].get("id", "droid_small"))


func _spawn_loot_crate(pos: Vector3) -> void:
	if _db == null or _entities_root == null:
		return
	var r := _rng.randf()
	var pid := "health_crate" if r < 0.45 else ("ammo_crate" if r < 0.85 else "helmet_a")
	var crate := PickupCrateRef.new()
	crate.position = Vector3(pos.x, pos.y + 0.35, pos.z)
	_entities_root.add_child(crate)
	crate.configure(pid, _db.get_pickup(pid))
