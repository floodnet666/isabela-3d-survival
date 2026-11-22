class_name TrailerChoreography
extends RefCounted
## Deterministic 11-shot gameplay choreography definitions and LOS-safe entity spawners for the 33.5s trailer.

const ArenaElevatorsRef := preload("res://scripts/game/arena_elevators.gd")
const BossVisualsRef := preload("res://scripts/game/boss_visuals_helper.gd")
const ExplosiveBarrelRef := preload("res://scripts/game/explosive_barrel.gd")
const OrbitalDropPodRef := preload("res://scripts/game/orbital_drop_pod.gd")

const ENEMY_SCENES := {
	"droid_small": preload("res://scenes/game/droid_small_enemy.tscn"),
	"droid_tall": preload("res://scenes/game/droid_tall_enemy.tscn"),
	"mech_leela": preload("res://scenes/game/mech_leela.tscn"),
	"mech_mike": preload("res://scenes/game/mech_mike.tscn"),
	"mech_stan": preload("res://scenes/game/mech_stan.tscn"),
	"mech_george": preload("res://scenes/game/mech_george.tscn"),
	"boss": preload("res://scenes/game/boss_sentinel.tscn"),
}


static func get_shot_order() -> Array[String]:
	return [
		"shot_01", "shot_02", "shot_03", "shot_04", "shot_05", "shot_06",
		"shot_07", "shot_08", "shot_09", "shot_10", "shot_11",
	]


static func get_shots() -> Dictionary:
	return {
		"shot_01": {
			"dur": 2.73, "warmup": 0.60, "biome": "desert_coast", "seed": 101,
			"hour": 17.3, "hud": false, "wave": 1, "slot": 1, "fps": false, "aim": false,
			"helmet": "none", "player_pos": Vector3(0.0, 0.12, 3.0),
		},
		"shot_02": {
			"dur": 3.41, "warmup": 0.60, "biome": "desert_coast", "seed": 101,
			"hour": 17.3, "hud": true, "wave": 2, "slot": 1, "fps": false, "aim": false,
			"helmet": "none", "player_pos": Vector3(0.0, 0.12, 4.0),
		},
		"shot_03": {
			"dur": 1.36, "warmup": 0.18, "biome": "desert_coast", "seed": 101,
			"hour": 17.3, "hud": false, "wave": 5, "slot": 1, "fps": false, "aim": false,
			"helmet": "none", "player_pos": Vector3(0.0, 0.12, 2.0),
		},
		"shot_04": {
			"dur": 3.41, "warmup": 0.60, "biome": "sand_dunes_pyramid", "seed": 104,
			"hour": 11.5, "hud": true, "wave": 6, "slot": 7, "fps": false, "aim": false,
			"helmet": "none", "player_pos": Vector3(0.0, 0.12, 2.5),
		},
		"shot_05": {
			"dur": 2.73, "warmup": 0.60, "biome": "sand_dunes_pyramid", "seed": 104,
			"hour": 11.8, "hud": true, "wave": 10, "slot": 2, "fps": true, "aim": true,
			"helmet": "none", "player_pos": Vector3(0.0, 0.12, 2.0),
		},
		"shot_06": {
			"dur": 2.73, "warmup": 0.60, "biome": "mothership_interior", "seed": 207,
			"hour": 12.0, "hud": true, "wave": 11, "slot": 3, "fps": false, "aim": false,
			"helmet": "none", "player_pos": Vector3(0.0, 0.12, 3.5),
		},
		"shot_07": {
			"dur": 2.73, "warmup": 0.60, "biome": "mothership_interior", "seed": 207,
			"hour": 12.0, "hud": true, "wave": 12, "slot": 6, "fps": true, "aim": false,
			"helmet": "none", "player_pos": Vector3(0.0, 0.12, 4.0),
		},
		"shot_08": {
			"dur": 2.73, "warmup": 0.60, "biome": "cryo_glacier", "seed": 312,
			"hour": 16.2, "hud": true, "wave": 15, "slot": 5, "fps": false, "aim": false,
			"helmet": "none", "player_pos": Vector3(0.0, 0.12, 3.0),
		},
		"shot_09": {
			"dur": 2.73, "warmup": 0.60, "biome": "cryo_glacier", "seed": 312,
			"hour": 16.4, "hud": true, "wave": 16, "slot": 7, "fps": false, "aim": false,
			"helmet": "helmet_a", "player_pos": Vector3(0.0, 0.12, 3.5),
		},
		"shot_10": {
			"dur": 2.73, "warmup": 0.60, "biome": "volcanic_caldera", "seed": 418,
			"hour": 18.6, "hud": true, "wave": 20, "slot": 4, "fps": false, "aim": false,
			"helmet": "none", "player_pos": Vector3(0.0, 0.12, 3.5),
		},
		"shot_11": {
			"dur": 4.09, "warmup": 0.60, "biome": "volcanic_caldera", "seed": 418,
			"hour": 18.8, "hud": true, "wave": 20, "slot": 4, "fps": false, "aim": false,
			"helmet": "none", "player_pos": Vector3(0.0, 0.12, 3.5),
		},
	}


static func find_clear_los_spot(
	arena: Node3D,
	checker: Node,
	player_pos: Vector3,
	target_offset: Vector3,
	margin: float = 1.25
) -> Vector3:
	var w3d := arena.get_world_3d() if arena != null else null
	var space := w3d.direct_space_state if w3d != null else null
	var angles: Array[float] = [0.0, 15.0, -15.0, 30.0, -30.0, 45.0, -45.0]
	var scales: Array[float] = [1.0, 0.85, 0.70, 1.15]
	for sc in scales:
		for deg in angles:
			var rot_off: Vector3 = target_offset.rotated(Vector3.UP, deg_to_rad(deg)) * sc
			var cand := Vector3(player_pos.x + rot_off.x, 0.0, player_pos.z + rot_off.z)
			if cand.length() > 28.0:
				continue
			if _is_spot_valid(space, checker, player_pos, cand, margin):
				return cand
	return Vector3(player_pos.x + target_offset.x, 0.0, player_pos.z + target_offset.z)


static func _is_spot_valid(
	space: PhysicsDirectSpaceState3D,
	checker: Node,
	player_pos: Vector3,
	cand: Vector3,
	margin: float
) -> bool:
	if checker != null and checker.has_method("is_position_clear"):
		if not bool(checker.call("is_position_clear", cand, margin)):
			return false
	var hx := ArenaElevatorsRef.PLATFORM_SIZE.x * 0.5 + margin
	var hz := ArenaElevatorsRef.PLATFORM_SIZE.z * 0.5 + margin
	for pdef in ArenaElevatorsRef.PLATFORM_DEFS:
		var ep: Vector3 = pdef["pos"]
		if absf(cand.x - ep.x) <= hx and absf(cand.z - ep.z) <= hz:
			return false
	if space != null:
		var eye := Vector3(player_pos.x, 1.30, player_pos.z)
		var dst := Vector3(cand.x, 1.10, cand.z)
		var rq := PhysicsRayQueryParameters3D.create(eye, dst, 1)
		if not space.intersect_ray(rq).is_empty():
			return false
		var sq := PhysicsShapeQueryParameters3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = maxf(0.55, margin * 0.55)
		cyl.height = 1.6
		sq.shape = cyl
		sq.collision_mask = 1
		sq.transform = Transform3D(Basis.IDENTITY, Vector3(cand.x, 1.0, cand.z))
		if not space.intersect_shape(sq, 1).is_empty():
			return false
	return true


static func spawn_enemy_at(
	arena: Node3D,
	entities: Node3D,
	enemy_id: String,
	pos: Vector3,
	db: RefCounted,
	wave_spec: Dictionary,
	player: Node3D,
	hp_override: float = -1.0,
	speed_override: float = -1.0,
	with_beam: bool = false
) -> Node3D:
	var ps: PackedScene = ENEMY_SCENES.get(enemy_id, null)
	if ps == null or entities == null:
		return null
	var en := ps.instantiate() as Node3D
	entities.add_child(en)
	en.global_position = pos
	if en.has_method("configure_from_balance"):
		en.call("configure_from_balance", enemy_id, db, wave_spec, player)
	if hp_override > 0.0:
		en.set("max_hp", hp_override)
		en.set("current_hp", hp_override)
	if speed_override >= 0.0:
		en.set("move_speed_mps", speed_override)
	if arena != null and arena.has_method("_on_enemy_spawned"):
		arena.call("_on_enemy_spawned", en)
	if with_beam:
		var sp := arena.get_node_or_null("WaveSpawner")
		if sp != null and sp.has_method("_spawn_drop_beam_fx"):
			sp.call("_spawn_drop_beam_fx", pos)
	return en


static func spawn_boss_at(
	arena: Node3D,
	entities: Node3D,
	boss_id: String,
	pos: Vector3,
	db: RefCounted,
	wave_spec: Dictionary,
	player: Node3D,
	hp_override: float = -1.0
) -> Node3D:
	var ps: PackedScene = ENEMY_SCENES.get("boss", null)
	if ps == null or entities == null:
		return null
	var boss := ps.instantiate() as Node3D
	entities.add_child(boss)
	boss.global_position = pos
	if boss.has_method("configure_from_balance"):
		boss.call("configure_from_balance", boss_id, db, wave_spec, player)
	if hp_override > 0.0:
		boss.set("current_hp", minf(hp_override, float(boss.get("max_hp"))))
		boss.emit_signal("hp_updated", float(boss.get("current_hp")), float(boss.get("max_hp")))
	if arena != null:
		if arena.has_method("_on_enemy_spawned"):
			arena.call("_on_enemy_spawned", boss)
		var wave := int(wave_spec.get("wave", 5))
		var dname := str(boss.get("display_name")) if "display_name" in boss else boss_id
		BossVisualsRef.bind_boss_to_arena(
			boss, wave, dname,
			arena.get_node_or_null("WaveSpawner"),
			arena.get_node_or_null("GameManager"),
			arena.get_node_or_null("HUD")
		)
	return boss


static func spawn_barrel_at(arena: Node3D, entities: Node3D, pos: Vector3) -> ExplosiveBarrelRef:
	if entities == null:
		return null
	var barrel := ExplosiveBarrelRef.new()
	entities.add_child(barrel)
	barrel.global_position = pos
	if arena != null and arena.has_method("_on_barrel_exploded") and not barrel.exploded.is_connected(Callable(arena, "_on_barrel_exploded")):
		barrel.exploded.connect(Callable(arena, "_on_barrel_exploded"))
	return barrel


static func spawn_drop_pod_at(entities: Node3D, player: Node3D, pos: Vector3, db: RefCounted, wave: int, telegraph_s: float = 0.72) -> void:
	if entities == null or db == null:
		return
	var cfg: Dictionary = (db.call("get_drop_pod_cfg") as Dictionary).duplicate(true)
	cfg["telegraph_s"] = telegraph_s
	cfg["fall_speed_mps"] = 36.0
	var pod := OrbitalDropPodRef.new()
	entities.add_child(pod)
	pod.configure(pos, player, wave, cfg)
