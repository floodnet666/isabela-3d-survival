class_name ExplorePOIRegistry
extends RefCounted
## Deterministic POI indexer (cities, settlements, oases, pyramids, caves/bunkers, fast-travel beacons) and discovery tracker.

const TopoRef := preload("res://scripts/game/explore_topology_helper.gd")
const WaterRef := preload("res://scripts/game/explore_water_helper.gd")
const ProfileRef := preload("res://scripts/game/explore_world_profile.gd")

signal poi_discovered(poi: Dictionary)

const CHECK_INTERVAL_S := 0.35

var _pois: Array[Dictionary] = []
var _by_id: Dictionary = {}
var _discovered: Dictionary = {}
var _check_accum: float = 0.0


func index_world(sampler: Variant) -> void:
	build_from_sampler(sampler)


func build_from_sampler(sampler: Variant) -> void:
	_pois.clear()
	_by_id.clear()
	if sampler == null:
		return
	var bounds := float(sampler.world_bounds_half_m)
	var limit := bounds - 48.0
	var sea := float(sampler.sea_level_m)
	_add_poi(preload("res://scripts/game/explore_cavern_terrain_helper.gd").get_cavern_poi_dict())

	var settlements: Array = sampler.settlements_in_bounds(-limit, limit, -limit, limit)
	for s in settlements:
		var sx := float(s["x"]); var sz := float(s["z"])
		if not ProfileRef.is_within_bounds(sx, sz, bounds, 40.0):
			continue
		var sid := str(s["id"])
		var bid := str(s.get("biome_id", ""))
		var h := float(s.get("target_height_m", 0.0))
		var roll := TopoRef.hash2(int(sx), int(sz), int(sampler.seed_int) + 601)
		var ptype := "settlement"
		var pname := "Setor %s" % sid.replace("sector_", "").replace("_", ":")
		var xp := 105
		var rad := 36.0
		if bid == "sand_dunes_pyramid" and roll < 0.48:
			ptype = "pyramid"; pname = "Pirâmide Solar %s" % sid.replace("sector_", ""); xp = 135; rad = 38.0
		elif bool(s.get("is_citadel", false)) or (bid in ["ruined_concrete_sprawl", "mothership_wreck"] and roll < 0.36):
			ptype = "city"; pname = "Cidadela %s" % sid.replace("sector_", ""); xp = 145; rad = 42.0
		_add_poi({"id": sid, "name": pname, "type": ptype, "x": sx, "z": sz, "y": h, "discovery_radius_m": rad, "xp_reward": xp, "biome_id": bid})

	var basins: Array = WaterRef.basins_in_bounds(-limit, limit, -limit, limit, sampler)
	for b in basins:
		if str(b.get("kind", "")) != "oasis":
			continue
		var bx := float(b["x"]); var bz := float(b["z"])
		if not ProfileRef.is_within_bounds(bx, bz, bounds, 32.0):
			continue
		var oid := str(b["id"])
		_add_poi({"id": oid, "name": "Oásis %s" % oid.replace("oasis_", ""), "type": "oasis", "x": bx, "z": bz, "y": float(b.get("surface_y", 0.0)), "discovery_radius_m": 28.0, "xp_reward": 95})

	var portal_step := 680.0
	var p_cells := int(floor(limit / portal_step))
	for pz in range(-p_cells, p_cells + 1):
		for px in range(-p_cells, p_cells + 1):
			if px == 0 and pz == 0:
				continue
			if TopoRef.hash2(px, pz, int(sampler.seed_int) + 1201) > 0.58:
				continue
			var wx := (float(px) + (TopoRef.hash2(px, pz, int(sampler.seed_int) + 1213) - 0.5) * 0.45) * portal_step
			var wz := (float(pz) + (TopoRef.hash2(px, pz, int(sampler.seed_int) + 1229) - 0.5) * 0.45) * portal_step
			if not ProfileRef.is_within_bounds(wx, wz, bounds, 60.0):
				continue
			var sp: Dictionary = sampler.sample_point(wx, wz)
			if bool(sp.get("is_water", false)) or float(sp.get("height_m", sea)) <= sea + 2.0:
				continue
			var bid := str(sp.get("biome_id", ""))
			var is_bunker := bid in ["ruined_concrete_sprawl", "mothership_wreck", "desert_coast"]
			var ptype := "bunker" if is_bunker else "cave"
			var pid := "%s_%d_%d" % [ptype, px, pz]
			var pname := ("Bunker %d:%d" if is_bunker else "Caverna %d:%d") % [px, pz]
			_add_poi({"id": pid, "name": pname, "type": ptype, "x": wx, "z": wz, "y": float(sp["height_m"]), "discovery_radius_m": 26.0, "xp_reward": 125, "biome_id": bid})

	var b_step := 820.0
	var b_cells := int(floor(limit / b_step))
	var b_idx := 1
	for bz in range(-b_cells, b_cells + 1):
		for bx in range(-b_cells, b_cells + 1):
			var wx := float(bx) * b_step + (TopoRef.hash2(bx, bz, int(sampler.seed_int) + 1409) - 0.5) * 180.0
			var wz := float(bz) * b_step + (TopoRef.hash2(bx, bz, int(sampler.seed_int) + 1423) - 0.5) * 180.0
			if not ProfileRef.is_within_bounds(wx, wz, bounds, 64.0):
				continue
			var sp: Dictionary = sampler.sample_point(wx, wz)
			if bool(sp.get("is_water", false)) or float(sp.get("height_m", sea)) <= sea + 1.5:
				continue
			var bid_key := "beacon_%d_%d" % [bx, bz]
			_add_poi({"id": bid_key, "name": "Farol de Salto #%02d" % b_idx, "type": "beacon", "x": wx, "z": wz, "y": float(sp["height_m"]), "discovery_radius_m": 24.0, "xp_reward": 85})
			b_idx += 1


func _add_poi(poi: Dictionary) -> void:
	var pid := str(poi["id"])
	poi["discovered"] = bool(_discovered.get(pid, false))
	_pois.append(poi)
	_by_id[pid] = _pois.size() - 1


func tick(delta: float, player_pos: Vector3) -> Array[Dictionary]:
	return step_discovery(delta, player_pos)


func step_discovery(delta: float, player_pos: Vector3) -> Array[Dictionary]:
	_check_accum += delta
	if _check_accum < CHECK_INTERVAL_S:
		return []
	_check_accum = 0.0
	return check_discovery(player_pos)


func check_discovery(player_pos: Vector3) -> Array[Dictionary]:
	var newly: Array[Dictionary] = []
	for i in range(_pois.size()):
		var p := _pois[i]
		if bool(p["discovered"]):
			continue
		var dx := float(p["x"]) - player_pos.x
		var dz := float(p["z"]) - player_pos.z
		var rad := float(p.get("discovery_radius_m", 28.0))
		if (dx * dx + dz * dz) <= (rad * rad):
			p["discovered"] = true
			_discovered[str(p["id"])] = true
			newly.append(p)
			poi_discovered.emit(p)
	return newly


func mark_discovered(poi_id: String) -> bool:
	if not _by_id.has(poi_id):
		return false
	var idx := int(_by_id[poi_id])
	_pois[idx]["discovered"] = true
	_discovered[poi_id] = true
	return true


func is_discovered(poi_id: String) -> bool:
	return bool(_discovered.get(poi_id, false))


func get_discovered_count() -> int:
	return _discovered.size()


func get_poi(poi_id: String) -> Dictionary:
	return _pois[int(_by_id[poi_id])] if _by_id.has(poi_id) else {}


func get_all_pois() -> Array[Dictionary]:
	return _pois


func get_discovered_pois() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p in _pois:
		if bool(p["discovered"]):
			out.append(p)
	return out


func get_pois_near(pos: Vector3, max_dist_m: float = 900.0) -> Array[Dictionary]:
	var max_sq := max_dist_m * max_dist_m
	var out: Array[Dictionary] = []
	for p in _pois:
		var dx := float(p["x"]) - pos.x
		var dz := float(p["z"]) - pos.z
		if (dx * dx + dz * dz) <= max_sq:
			out.append(p)
	return out


func export_discovered() -> Dictionary:
	return _discovered.duplicate()


func import_discovered(data: Dictionary) -> void:
	_discovered.clear()
	for k in data.keys():
		if bool(data[k]):
			_discovered[str(k)] = true
	for i in range(_pois.size()):
		_pois[i]["discovered"] = bool(_discovered.get(str(_pois[i]["id"]), false))
