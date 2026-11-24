class_name ExploreWorldSampler
extends RefCounted
## Deterministic multi-noise spline + climate relief + plateau + 7-biome splatmap sampler driven by explore_world_spec.json.

const TopoRef := preload("res://scripts/game/explore_topology_helper.gd")
const WaterRef := preload("res://scripts/game/explore_water_helper.gd")
const ProfileRef := preload("res://scripts/game/explore_world_profile.gd")
const CavernRef := preload("res://scripts/game/explore_cavern_terrain_helper.gd")

var spec: Dictionary = {}
var seed_int: int = 0
var sea_level_m: float = -12.0
var world_bounds_half_m: float = 2048.0
var world_profile_id: String = "balanced"

var _base_spec: Dictionary = {}
var _profile: Dictionary = {}
var _terrain: Dictionary = {}
var _biomes: Array = []
var _settlements_cfg: Dictionary = {}
var _cell_cache: Dictionary = {}
var _road_cache_key: String = ""
var _road_cache_segments: Array = []


func load_spec(json_path: String = "res://data/explore_world_spec.json") -> bool:
	var txt := FileAccess.get_file_as_string(json_path)
	if txt.is_empty():
		push_error("ExploreWorldSampler: failed to read %s" % json_path)
		return false
	var parsed = JSON.parse_string(txt)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("ExploreWorldSampler: invalid JSON in %s" % json_path)
		return false
	_base_spec = (parsed as Dictionary).duplicate(true)
	set_world_profile(str(_base_spec.get("world_profile_id", "balanced")))
	set_seed(str(spec.get("seed", "BR2049_SECTOR_07")))
	return true


func set_world_profile(p_profile_id: String) -> void:
	if _base_spec.is_empty():
		return
	var cur_seed := str(spec.get("seed", _base_spec.get("seed", "BR2049_SECTOR_07")))
	spec = ProfileRef.apply_to_spec(_base_spec, p_profile_id)
	spec["seed"] = cur_seed
	world_profile_id = str(spec.get("world_profile_id", "balanced"))
	sea_level_m = float(spec.get("sea_level_m", -12.0))
	world_bounds_half_m = float(spec.get("world_bounds_half_m", 2048.0))
	_terrain = spec.get("terrain", {})
	_biomes = spec.get("biomes", [])
	_settlements_cfg = spec.get("settlements", {})
	_cell_cache.clear()
	_road_cache_key = ""
	_road_cache_segments.clear()
	WaterRef.clear_cache()


func set_seed(seed_str: String) -> void:
	spec["seed"] = seed_str
	seed_int = int(seed_str.hash()) & 0x7FFFFFFF
	_cell_cache.clear()
	_road_cache_key = ""
	_road_cache_segments.clear()
	WaterRef.clear_cache()


func _noise2(x: float, z: float, offset: int) -> float:
	var ix := int(floor(x)); var iz := int(floor(z))
	var fx := x - float(ix); var fz := z - float(iz)
	var ux := fx * fx * (3.0 - 2.0 * fx); var uz := fz * fz * (3.0 - 2.0 * fz)
	var s_off := seed_int + offset
	var n00 := TopoRef.hash2(ix, iz, s_off); var n10 := TopoRef.hash2(ix + 1, iz, s_off)
	var n01 := TopoRef.hash2(ix, iz + 1, s_off); var n11 := TopoRef.hash2(ix + 1, iz + 1, s_off)
	return lerpf(lerpf(n00, n10, ux), lerpf(n01, n11, ux), uz) * 2.0 - 1.0


func fbm(x: float, z: float, scale_m: float, offset: int, octaves: int = 4) -> float:
	var freq := 1.0 / maxf(scale_m, 0.001)
	var amp := 1.0; var total := 0.0; var norm := 0.0
	for i in range(octaves):
		total += _noise2(x * freq, z * freq, offset + i * 97) * amp
		norm += amp; freq *= 2.0; amp *= 0.5
	return total / maxf(norm, 0.0001)


func ridged_fbm(x: float, z: float, scale_m: float, offset: int, octaves: int = 4) -> float:
	var freq := 1.0 / maxf(scale_m, 0.001)
	var amp := 0.5; var total := 0.0; var norm := 0.0
	for i in range(octaves):
		var n := 1.0 - absf(_noise2(x * freq, z * freq, offset + i * 131))
		total += (n * n) * amp; norm += amp; freq *= 2.1; amp *= 0.5
	return clampf(total / maxf(norm, 0.0001), 0.0, 1.0)


func eval_spline(points: Array, x: float) -> float:
	if points.is_empty(): return 0.0
	if x <= float(points[0][0]): return float(points[0][1])
	if x >= float(points[points.size() - 1][0]): return float(points[points.size() - 1][1])
	for i in range(points.size() - 1):
		var x0 := float(points[i][0]); var y0 := float(points[i][1])
		var x1 := float(points[i + 1][0]); var y1 := float(points[i + 1][1])
		if x >= x0 and x <= x1:
			return lerpf(y0, y1, (x - x0) / maxf(x1 - x0, 0.00001))
	return float(points[points.size() - 1][1])


func sample_climate(x: float, z: float) -> Dictionary:
	var t_sc := float(_terrain.get("temp_scale_m", 1350.0))
	var m_sc := float(_terrain.get("moisture_scale_m", 1180.0))
	var raw_t := clampf(0.5 + fbm(x - 400.0, z + 150.0, t_sc, 149, 3) * 1.18, 0.0, 1.0)
	var raw_m := clampf(0.5 + fbm(x + 520.0, z - 340.0, m_sc, 193, 3) * 1.18, 0.0, 1.0)
	var mod := ProfileRef.modulate_climate(raw_t, raw_m, world_profile_id)
	return {"temp": mod.x, "moisture": mod.y}


func sample_base_height(x: float, z: float, temp: float, moist: float) -> Dictionary:
	var n_cont := fbm(x, z, float(_terrain.get("continental_scale_m", 420.0)), 11, 4)
	var n_ero := fbm(x + 170.0, z - 90.0, float(_terrain.get("erosion_scale_m", 260.0)), 29, 3)
	var n_ridge := ridged_fbm(x - 130.0, z + 210.0, float(_terrain.get("ridge_scale_m", 195.0)), 53, 4)
	var n_riv := absf(fbm(x + 310.0, z + 420.0, float(_terrain.get("river_scale_m", 360.0)), 79, 3))
	var n_micro := _noise2(x / 18.0, z / 18.0, 109)

	var h_cont := eval_spline(_terrain.get("continentalness_spline", []), n_cont)
	var ero_mult := maxf(0.0, eval_spline(_terrain.get("erosion_spline", []), n_ero))
	var h_ridge := (n_ridge * n_ridge) * float(_terrain.get("ridge_weight", 26.0)) * ero_mult
	var riv_w := float(_terrain.get("river_width_m", 0.048))
	var riv_d := float(_terrain.get("river_depth_m", 7.5))
	var river_carve := 0.0
	var is_river := false
	if riv_d > 0.0 and riv_w > 0.0 and n_riv < riv_w:
		river_carve = riv_d * (1.0 - smoothstep(0.0, riv_w, n_riv))
		is_river = n_riv < (riv_w * 0.45)

	var h := h_cont + h_ridge + n_micro * float(_terrain.get("micro_detail_m", 1.6)) - river_carve
	var glacier_m := (1.0 - smoothstep(0.24, 0.36, temp)) * smoothstep(0.20, 0.34, moist)
	h += glacier_m * (24.0 + 28.0 * n_ridge)
	var volc_m := smoothstep(0.58, 0.70, temp) * (1.0 - smoothstep(0.18, 0.30, moist))
	h += volc_m * (10.0 + 18.0 * n_ridge)
	var dune_m := smoothstep(0.58, 0.68, temp) * smoothstep(0.18, 0.28, moist) * (1.0 - smoothstep(0.42, 0.52, moist))
	h += dune_m * 5.0 * (1.0 - absf(sin(x * 0.032 + z * 0.018 + n_cont * 2.4)))
	var coast_m := smoothstep(0.54, 0.64, temp) * smoothstep(0.42, 0.54, moist)
	h = lerpf(h, clampf(h, -4.0, 14.0), 0.38 * coast_m)
	var wreck_m := (1.0 - smoothstep(0.38, 0.54, temp)) * (1.0 - smoothstep(0.20, 0.32, moist))
	h = lerpf(h, roundf(h / 4.5) * 4.5, 0.32 * wreck_m)
	return {"height": h, "is_river": is_river}


func raw_height_and_river(x: float, z: float) -> Dictionary:
	var clim := sample_climate(x, z)
	var base := sample_base_height(x, z, float(clim["temp"]), float(clim["moisture"]))
	var carve: Dictionary = WaterRef.sample_basin_carve(x, z, self)
	var h := float(base["height"])
	var cw := float(carve["weight"])
	if cw > 0.0:
		h = lerpf(h, minf(h, float(carve["target_y"])), cw)
	var cav := CavernRef.shape_height_at_center(x, z, h)
	return {"height": float(cav["height"]), "is_river": bool(base["is_river"]) and float(cav["blend"]) < 0.25}


func classify_biome(height_m: float, temp: float, moisture: float) -> Dictionary:
	if _biomes.is_empty():
		return {"id": "desert_coast", "label": "Desert Coast", "color_rgb": [212, 168, 102], "splat_channel": 0, "scatter_layers": []}
	var best: Dictionary = _biomes[0]
	var best_pen := INF
	for b in _biomes:
		var er: Array = b.get("elevation_range", [-100.0, 200.0])
		var tr: Array = b.get("temp_range", [0.0, 1.0])
		var mr: Array = b.get("moisture_range", [0.0, 1.0])
		var e_pen := maxf(0.0, maxf(float(er[0]) - height_m, height_m - float(er[1]))) / 8.0
		var t_pen := maxf(0.0, maxf(float(tr[0]) - temp, temp - float(tr[1]))) * 3.0
		var m_pen := maxf(0.0, maxf(float(mr[0]) - moisture, moisture - float(mr[1]))) * 3.0
		var pen := e_pen + t_pen + m_pen
		if pen < best_pen:
			best_pen = pen; best = b
	return best


func _settlement_in_cell(cell_x: int, cell_z: int) -> Variant:
	var key := Vector2i(cell_x, cell_z)
	if _cell_cache.has(key): return _cell_cache[key]
	var prob := float(_settlements_cfg.get("spawn_probability", 0.78))
	var cell_size := float(_settlements_cfg.get("cell_size_m", 280.0))
	if TopoRef.hash2(cell_x, cell_z, seed_int + 307) >= prob:
		_cell_cache[key] = null; return null
	var wx := (float(cell_x) + 0.2 + 0.6 * TopoRef.hash2(cell_x, cell_z, seed_int + 313)) * cell_size
	var wz := (float(cell_z) + 0.2 + 0.6 * TopoRef.hash2(cell_x, cell_z, seed_int + 331)) * cell_size
	if CavernRef.is_in_cavern_clear_zone(wx, wz) or not ProfileRef.is_within_bounds(wx, wz, world_bounds_half_m, 16.0):
		_cell_cache[key] = null; return null
	var clim := sample_climate(wx, wz)
	var rh := sample_base_height(wx, wz, float(clim["temp"]), float(clim["moisture"]))
	var raw_h := float(rh["height"])
	if bool(rh["is_river"]) or raw_h <= sea_level_m + 1.5:
		_cell_cache[key] = null; return null
	var adj_t := clampf(float(clim["temp"]) - maxf(0.0, raw_h - 36.0) * 0.0018, 0.0, 1.0)
	var biome := classify_biome(raw_h, adj_t, float(clim["moisture"]))
	var bid := str(biome.get("id", ""))
	var is_cit := (bid in ["ruined_concrete_sprawl", "mothership_wreck"] and TopoRef.hash2(int(wx), int(wz), seed_int + 601) < 0.36) or TopoRef.hash2(cell_x, cell_z, seed_int + 619) < 0.14
	var node := {
		"id": "sector_%d_%d" % [cell_x, cell_z], "cell": [cell_x, cell_z],
		"x": wx, "z": wz, "target_height_m": raw_h,
		"plateau_radius_m": 68.0 if is_cit else float(_settlements_cfg.get("plateau_radius_m", 46.0)),
		"blend_radius_m": 40.0 if is_cit else float(_settlements_cfg.get("blend_radius_m", 36.0)),
		"biome_id": bid, "is_citadel": is_cit,
	}
	_cell_cache[key] = node; return node


func settlements_in_bounds(min_x: float, max_x: float, min_z: float, max_z: float) -> Array:
	var cell_size := float(_settlements_cfg.get("cell_size_m", 280.0))
	var margin := maxf(float(_settlements_cfg.get("plateau_radius_m", 46.0)), 68.0) + maxf(float(_settlements_cfg.get("blend_radius_m", 36.0)), 40.0)
	var cx0 := int(floor((min_x - margin) / cell_size)); var cx1 := int(floor((max_x + margin) / cell_size))
	var cz0 := int(floor((min_z - margin) / cell_size)); var cz1 := int(floor((max_z + margin) / cell_size))
	var found: Array = []
	for cx in range(cx0, cx1 + 1):
		for cz in range(cz0, cz1 + 1):
			var node: Variant = _settlement_in_cell(cx, cz)
			if node != null: found.append(node)
	return found


func road_segments_in_bounds(min_x: float, max_x: float, min_z: float, max_z: float) -> Array:
	var cell_size := float(_settlements_cfg.get("cell_size_m", 280.0))
	var pad := cell_size * 1.5
	var c_key := "%d:%d:%d:%d" % [int(floor((min_x - pad) / cell_size)), int(floor((max_x + pad) / cell_size)), int(floor((min_z - pad) / cell_size)), int(floor((max_z + pad) / cell_size))]
	if _road_cache_key == c_key: return _road_cache_segments
	var nodes := settlements_in_bounds(min_x - pad, max_x + pad, min_z - pad, max_z + pad)
	_road_cache_segments = TopoRef.build_road_segments(nodes, cell_size, seed_int, Callable(self, "fbm"))
	_road_cache_key = c_key
	return _road_cache_segments


func blended_height_and_plateau(x: float, z: float, nearby_settlements: Variant = null) -> Dictionary:
	var rh := raw_height_and_river(x, z)
	var raw_h := float(rh["height"]); var is_riv := bool(rh["is_river"])
	var nodes: Array = nearby_settlements if nearby_settlements != null else settlements_in_bounds(x, x, z, z)
	var best_w := 0.0; var target_h := raw_h
	for s in nodes:
		var dist := TopoRef.hypot(x - float(s["x"]), z - float(s["z"]))
		var rp := float(s["plateau_radius_m"]); var rb := maxf(float(s["blend_radius_m"]), 1.0)
		if dist <= rp + rb:
			var w := 1.0 - smoothstep(rp, rp + rb, dist)
			if w > best_w: best_w = w; target_h = float(s["target_height_m"])
	return {"height": lerpf(raw_h, target_h, best_w), "settlement_blend": best_w, "is_river": is_riv and best_w < 0.3}


func road_weight_at(x: float, z: float, segments: Array) -> float:
	var half_w := maxf(float(_settlements_cfg.get("road_width_m", 7.5)) * 0.5, 0.5)
	var fade_w := half_w + 2.5; var fade_sq := fade_w * fade_w; var min_d2 := fade_sq + 1.0
	for seg in segments:
		if x < float(seg["min_x"]) - fade_w or x > float(seg["max_x"]) + fade_w or z < float(seg["min_z"]) - fade_w or z > float(seg["max_z"]) + fade_w:
			continue
		var d2 := TopoRef.dist_sq_point_segment(x, z, float(seg["ax"]), float(seg["az"]), float(seg["bx"]), float(seg["bz"]))
		if d2 < min_d2: min_d2 = d2
	return 0.0 if min_d2 > fade_sq else 1.0 - smoothstep(half_w * 0.7, fade_w, sqrt(min_d2))


func sample_grid_base(x: float, z: float, nodes: Array, segs: Array) -> Dictionary:
	var bl := blended_height_and_plateau(x, z, nodes)
	var h := float(bl["height"])
	var clim := sample_climate(x, z)
	var adj_t := clampf(float(clim["temp"]) - maxf(0.0, h - 36.0) * 0.0018, 0.0, 1.0)
	var moist := float(clim["moisture"])
	var biome := classify_biome(h, adj_t, moist)
	var weights := TopoRef.compute_biome_weights(_biomes, h, adj_t, moist)
	var is_water := h <= sea_level_m or bool(bl["is_river"])
	var road_w := 0.0 if is_water else road_weight_at(x, z, segs)
	return {"height_m": h, "biome_id": str(biome.get("id", "")), "weights": weights, "road_w": road_w}


func sample_point(x: float, z: float, settlements_ctx: Variant = null, roads_ctx: Variant = null) -> Dictionary:
	var nodes: Array = settlements_ctx if settlements_ctx != null else settlements_in_bounds(x - 10.0, x + 10.0, z - 10.0, z + 10.0)
	var segs: Array = roads_ctx if roads_ctx != null else road_segments_in_bounds(x - 20.0, x + 20.0, z - 20.0, z + 20.0)
	var bl := blended_height_and_plateau(x, z, nodes)
	var h := float(bl["height"]); var eps := 1.5
	var hx := float(blended_height_and_plateau(x + eps, z, nodes)["height"])
	var hz := float(blended_height_and_plateau(x, z + eps, nodes)["height"])
	var slope_deg := rad_to_deg(atan(TopoRef.hypot((hx - h) / eps, (hz - h) / eps)))
	var clim := sample_climate(x, z)
	var adj_t := clampf(float(clim["temp"]) - maxf(0.0, h - 36.0) * 0.0018, 0.0, 1.0)
	var moist := float(clim["moisture"])
	var biome := classify_biome(h, adj_t, moist)
	var is_water := h <= sea_level_m or bool(bl["is_river"])
	var road_w := 0.0 if is_water else road_weight_at(x, z, segs)
	return {
		"height_m": h, "slope_deg": slope_deg, "biome": biome,
		"biome_id": str(biome.get("id", "")), "biome_label": str(biome.get("label", "")),
		"biome_rgb": biome.get("color_rgb", [212, 168, 102]), "is_water": is_water,
		"is_river": bool(bl["is_river"]), "road_weight": road_w,
		"settlement_blend": float(bl["settlement_blend"]),
		"biome_weights": TopoRef.compute_biome_weights(_biomes, h, adj_t, moist),
		"splat_rgba": TopoRef.build_splat_rgba(int(biome.get("splat_channel", 0)), road_w, slope_deg),
	}


func solve_wfc_district(seed_label: String) -> Dictionary:
	return TopoRef.solve_wfc_district(_settlements_cfg, seed_int, seed_label)
