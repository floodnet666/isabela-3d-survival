class_name ExploreWorldManager
extends Node3D
## Asynchronous WorkerThreadPool 3-tier LOD chunk streamer, WFC settlements, LOD2 landmarks, atmosphere, and water/sea.

const SamplerRef := preload("res://scripts/game/explore_world_sampler.gd")
const KitRef := preload("res://scripts/game/explore_kit_library.gd")
const ChunkBuilderRef := preload("res://scripts/game/explore_chunk_builder.gd")
const SettlementBuilderRef := preload("res://scripts/game/explore_settlement_builder.gd")
const AtmosphereRef := preload("res://scripts/game/explore_atmosphere.gd")
const WaterRef := preload("res://scripts/game/explore_water_helper.gd")
const SessionRef := preload("res://scripts/game/explore_session_state.gd")
const ProfileRef := preload("res://scripts/game/explore_world_profile.gd")

const MAX_IN_FLIGHT_TASKS := 4

@export var spec_path: String = "res://data/explore_world_spec.json"
@export var target_player_path: NodePath = NodePath("../Player")

var sampler := SamplerRef.new()
var kit := KitRef.new()

var _terrain_mat: ShaderMaterial
var _chunks_root: Node3D
var _settlements_root: Node3D
var _landmarks_root: Node3D
var _sea_plane: MeshInstance3D
var _atmosphere: AtmosphereRef

var _active_chunks: Dictionary = {}
var _active_settlements: Dictionary = {}
var _landmark_cache: Dictionary = {}
var _chunk_queue: Array[Dictionary] = []
var _settlement_queue: Array[Dictionary] = []
var _in_flight_keys: Dictionary = {}
var _completed_chunks: Array[Dictionary] = []
var _pending_task_ids: Array[int] = []
var _mutex := Mutex.new()
var _last_landmark_key: String = ""

var _chunk_size_m: float = 64.0
var _lod0_r: int = 2
var _lod1_r: int = 5
var _lod2_r: int = 13
var _skirt_frac: float = 0.10
var _last_player_chunk := Vector2i(999999, 999999)
var _atmo_accum: float = 0.0
var _shutting_down: bool = false
var boundary_warning_alpha: float = 0.0
var dungeon_mode: bool = false


func _ready() -> void:
	var sess := SessionRef.peek_session()
	if not sampler.load_spec(spec_path):
		return
	if bool(sess.get("has_pending", false)):
		sampler.set_world_profile(str(sess.get("world_profile_id", "balanced")))
		sampler.set_seed(str(sess.get("seed", "BR2049_SECTOR_07")))
	kit.ensure_loaded()
	var lod_cfg: Dictionary = sampler.spec.get("lod", {})
	_chunk_size_m = float(lod_cfg.get("chunk_size_m", 64.0))
	_lod0_r = int(lod_cfg.get("lod0_radius_chunks", 2))
	_lod1_r = int(lod_cfg.get("lod1_radius_chunks", 5))
	_lod2_r = int(lod_cfg.get("lod2_radius_chunks", 13))
	_skirt_frac = float(lod_cfg.get("skirt_depth_fraction", 0.10))
	_terrain_mat = kit.create_terrain_material(sampler.sea_level_m)

	_chunks_root = Node3D.new(); _chunks_root.name = "TerrainChunks"; add_child(_chunks_root)
	_settlements_root = Node3D.new(); _settlements_root.name = "Settlements"; add_child(_settlements_root)
	_landmarks_root = Node3D.new(); _landmarks_root.name = "SkylineLandmarks"; add_child(_landmarks_root)
	_sea_plane = KitRef.build_sea_plane(sampler.sea_level_m)
	add_child(_sea_plane)

	var start_pos := _resolve_initial_pos(sess)
	var player := get_node_or_null(target_player_path) as Node3D
	if player != null:
		player.global_position = start_pos
		player.set_meta("water_y_fn", Callable(self, "get_water_surface_y"))

	_atmosphere = AtmosphereRef.new()
	_atmosphere.name = "ExploreAtmosphere"
	add_child(_atmosphere)
	_atmosphere.configure(get_parent(), sampler.spec, player, get_viewport())
	if bool(sess.get("is_loading_save", false)):
		var world_d: Dictionary = (sess.get("pending_save", {}) as Dictionary).get("world", {})
		_atmosphere.set_time_hours(float(world_d.get("time_of_day_hours", 10.5)))
	_sync_atmosphere_at(start_pos, true)
	update_streaming_for_pos(start_pos, true)


func _exit_tree() -> void:
	_shutting_down = true
	for tid in _pending_task_ids:
		WorkerThreadPool.wait_for_task_completion(tid)
	_pending_task_ids.clear()


func set_dungeon_mode(active: bool) -> void:
	dungeon_mode = active
	if _chunks_root != null: _chunks_root.visible = not active
	if _settlements_root != null: _settlements_root.visible = not active
	if _landmarks_root != null: _landmarks_root.visible = not active
	if _sea_plane != null: _sea_plane.visible = not active
	if _atmosphere != null and _atmosphere.has_method("set_dungeon_mode"):
		_atmosphere.call("set_dungeon_mode", active)


func _process(delta: float) -> void:
	if dungeon_mode:
		return
	var player := get_node_or_null(target_player_path) as Node3D
	if player != null:
		if player is CharacterBody3D:
			boundary_warning_alpha = ProfileRef.clamp_and_pushback_player(player as CharacterBody3D, delta, sampler.world_bounds_half_m)
		update_streaming_for_pos(player.global_position, false)
		if _sea_plane != null:
			_sea_plane.global_position = Vector3(player.global_position.x, sampler.sea_level_m, player.global_position.z)
		_atmo_accum += delta
		if _atmo_accum >= 0.35:
			_atmo_accum = 0.0
			_sync_atmosphere_at(player.global_position, false)
	_pump_async_chunks()


func _resolve_initial_pos(sess: Dictionary) -> Vector3:
	if bool(sess.get("is_loading_save", false)):
		var pa: Array = ((sess.get("pending_save", {}) as Dictionary).get("player", {}) as Dictionary).get("pos", [])
		if pa.size() >= 3:
			return ProfileRef.clamp_spawn_pos(Vector3(float(pa[0]), float(pa[1]), float(pa[2])), sampler.world_bounds_half_m, 1.0)
	return get_spawn_point()


func get_atmosphere() -> AtmosphereRef: return _atmosphere
func is_streaming_idle() -> bool: return _chunk_queue.is_empty() and _in_flight_keys.is_empty() and _settlement_queue.is_empty()
func get_water_surface_y(x: float, z: float) -> float: return WaterRef.get_water_surface_y(x, z, sampler)
func sample_point(x: float, z: float) -> Dictionary: return sampler.sample_point(x, z)
func get_nearby_settlements(world_pos: Vector3, radius_m: float = 1800.0) -> Array: return SettlementBuilderRef.query_nearby_settlements(sampler, world_pos, radius_m)

func _sync_atmosphere_at(pos: Vector3, immediate: bool) -> void:
	if _atmosphere == null: return
	var sp := sampler.sample_point(pos.x, pos.z)
	_atmosphere.set_biome(sp.get("biome", {}), immediate)

func get_spawn_point() -> Vector3:
	var near := sampler.settlements_in_bounds(-320.0, 320.0, -320.0, 320.0)
	if not near.is_empty():
		var best: Dictionary = near[0]
		var best_d := Vector2(float(best["x"]), float(best["z"])).length()
		for s in near:
			var d := Vector2(float(s["x"]), float(s["z"])).length()
			if d < best_d: best_d = d; best = s
		return Vector3(float(best["x"]), float(best["target_height_m"]) + 0.05, float(best["z"]))
	var sp := sampler.sample_point(0.0, 0.0)
	return Vector3(0.0, float(sp["height_m"]) + 0.05, 0.0)

func get_active_lod_counts() -> Dictionary:
	var c0 := 0; var c1 := 0; var c2 := 0
	for k in _active_chunks.keys():
		var l := int(_active_chunks[k]["lod"])
		if l == 0: c0 += 1
		elif l == 1: c1 += 1
		else: c2 += 1
	return {"lod0": c0, "lod1": c1, "lod2": c2}

func get_total_scatter_instances() -> int:
	var tot := 0
	for k in _active_chunks.keys(): tot += int(_active_chunks[k]["scatter"])
	return tot


func teleport_to_coords(x: float, z: float, player_node: Node3D = null) -> void:
	if dungeon_mode:
		set_dungeon_mode(false)
	var c := ProfileRef.clamp_spawn_pos(Vector3(x, 0.0, z), sampler.world_bounds_half_m, 8.0)
	var target_node := player_node if player_node != null else (get_node_or_null(target_player_path) as Node3D)
	var sp := sampler.sample_point(c.x, c.z)
	var h := maxf(float(sp["height_m"]), sampler.sea_level_m + 0.5)
	var dest := Vector3(c.x, h + 0.05, c.z)
	if target_node != null:
		target_node.global_position = dest
		if target_node is CharacterBody3D:
			(target_node as CharacterBody3D).velocity = Vector3.ZERO
	_sync_atmosphere_at(dest, true)
	update_streaming_for_pos(dest, true)


func update_streaming_for_pos(focus_pos: Vector3, force: bool = false) -> void:
	if sampler.spec.is_empty():
		return
	var pcx := int(floor(focus_pos.x / _chunk_size_m))
	var pcz := int(floor(focus_pos.z / _chunk_size_m))
	var cur_chunk := Vector2i(pcx, pcz)
	if not force and cur_chunk == _last_player_chunk:
		return
	_last_player_chunk = cur_chunk

	var needed: Dictionary = {}
	for dz in range(-_lod2_r, _lod2_r + 1):
		for dx in range(-_lod2_r, _lod2_r + 1):
			var dist := maxi(absi(dx), absi(dz))
			var lod := 2
			if dist <= _lod0_r: lod = 0
			elif dist <= _lod1_r: lod = 1
			needed[Vector2i(pcx + dx, pcz + dz)] = {"lod": lod, "dist": dist}

	for key in _active_chunks.keys():
		if not needed.has(key):
			(_active_chunks[key]["node"] as Node).queue_free()
			_active_chunks.erase(key)

	_chunk_queue.clear()
	for key in needed.keys():
		var info: Dictionary = needed[key]
		var req_lod: int = int(info["lod"])
		if _in_flight_keys.get(key, -1) == req_lod:
			continue
		if not _active_chunks.has(key) or int(_active_chunks[key]["lod"]) != req_lod:
			_chunk_queue.append({"key": key, "lod": req_lod, "dist": int(info["dist"])})
	_chunk_queue.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["dist"]) < int(b["dist"])
	)

	if force:
		var sync_ring := _lod1_r + 1
		var remaining: Array[Dictionary] = []
		for item in _chunk_queue:
			if int(item["dist"]) <= sync_ring:
				var k := item["key"] as Vector2i
				var built := ChunkBuilderRef.build_chunk(k.x, k.y, int(item["lod"]), _chunk_size_m, _skirt_frac, sampler, kit, _terrain_mat)
				_install_chunk(k, int(item["lod"]), built)
			else:
				remaining.append(item)
		_chunk_queue = remaining

	_update_settlements_and_landmarks(focus_pos, force)


func _pump_async_chunks() -> void:
	var still_running: Array[int] = []
	for tid in _pending_task_ids:
		if not WorkerThreadPool.is_task_completed(tid):
			still_running.append(tid)
		else:
			WorkerThreadPool.wait_for_task_completion(tid)
	_pending_task_ids = still_running

	while _in_flight_keys.size() < MAX_IN_FLIGHT_TASKS and not _chunk_queue.is_empty():
		var item: Dictionary = _chunk_queue.pop_front()
		var key: Vector2i = item["key"]
		var lod: int = int(item["lod"])
		var ox := float(key.x) * _chunk_size_m
		var oz := float(key.y) * _chunk_size_m
		var settlements := sampler.settlements_in_bounds(ox - 64.0, ox + _chunk_size_m + 64.0, oz - 64.0, oz + _chunk_size_m + 64.0)
		var roads := sampler.road_segments_in_bounds(ox - 48.0, ox + _chunk_size_m + 48.0, oz - 48.0, oz + _chunk_size_m + 48.0)
		var layer_keys := kit.KIT_FILES.keys()
		_in_flight_keys[key] = lod
		var tid := WorkerThreadPool.add_task(func() -> void:
			if _shutting_down: return
			var data := ChunkBuilderRef.compute_chunk_data(key.x, key.y, lod, _chunk_size_m, _skirt_frac, sampler, settlements, roads, layer_keys)
			_mutex.lock(); _completed_chunks.append(data); _mutex.unlock()
		)
		_pending_task_ids.append(tid)

	var committed := 0
	for _c in range(4):
		_mutex.lock()
		var data: Dictionary = _completed_chunks.pop_front() if not _completed_chunks.is_empty() else {}
		_mutex.unlock()
		if data.is_empty(): break
		var key := Vector2i(int(data["cx"]), int(data["cz"]))
		_in_flight_keys.erase(key)
		_install_chunk(key, int(data["lod"]), ChunkBuilderRef.instantiate_chunk_node(data, kit, _terrain_mat, sampler))
		committed += 1
		if int(data["lod"]) <= 1: break

	if committed == 0 and not _settlement_queue.is_empty():
		var st: Dictionary = _settlement_queue.pop_front()
		var sid := str(st["id"])
		if not _active_settlements.has(sid):
			var built := SettlementBuilderRef.build_settlement_node(st, sampler, kit, true)
			_settlements_root.add_child(built["node"])
			_active_settlements[sid] = built


func _install_chunk(key: Vector2i, lod: int, built: Dictionary) -> void:
	if _active_chunks.has(key):
		(_active_chunks[key]["node"] as Node).queue_free()
	var cnode := built["node"] as Node3D
	_chunks_root.add_child(cnode)
	_active_chunks[key] = {"lod": lod, "node": cnode, "scatter": int(built["scatter_count"])}


func _update_settlements_and_landmarks(focus_pos: Vector3, force: bool) -> void:
	_last_landmark_key = SettlementBuilderRef.sync_settlements_and_landmarks(
		focus_pos, force, float(_lod1_r + 1) * _chunk_size_m, float(_lod2_r + 1) * _chunk_size_m,
		sampler, kit, _settlements_root, _landmarks_root,
		_active_settlements, _settlement_queue, _landmark_cache, _last_landmark_key
	)
