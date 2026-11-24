class_name ExploreWaterHelper
extends RefCounted
## Deterministic Oasis water basins & Volcanic Lava pools, local surface height queries, and chunk water meshes.

const TopoRef := preload("res://scripts/game/explore_topology_helper.gd")

const BASIN_CELL_M := 240.0

static var _oasis_shader: Shader
static var _lava_shader: Shader
static var _lava_norm: Texture2D
static var _lava_rough: Texture2D
static var _basin_cache: Dictionary = {}
static var _basin_mutex := Mutex.new()


static func clear_cache() -> void:
	_basin_mutex.lock()
	_basin_cache.clear()
	_basin_mutex.unlock()


static func basin_in_cell(bx: int, bz: int, sampler) -> Dictionary:
	if sampler == null:
		return {}
	var key := "%d:%d:%d:%d" % [bx, bz, int(sampler.seed_int), sampler.get_instance_id()]
	_basin_mutex.lock()
	if _basin_cache.has(key):
		var cached: Dictionary = _basin_cache[key]
		_basin_mutex.unlock()
		return cached
	_basin_mutex.unlock()

	var b := _compute_basin_in_cell(bx, bz, sampler)
	_basin_mutex.lock()
	if _basin_cache.size() > 4096:
		_basin_cache.clear()
	_basin_cache[key] = b
	_basin_mutex.unlock()
	return b


static func _compute_basin_in_cell(bx: int, bz: int, sampler) -> Dictionary:
	var roll := TopoRef.hash2(bx, bz, int(sampler.seed_int) + 881)
	var basin_prob := float(sampler.spec.get("water_basin_prob", 0.56))
	if roll > basin_prob:
		return {}
	var cx := (float(bx) + 0.25 + 0.50 * TopoRef.hash2(bx, bz, int(sampler.seed_int) + 887)) * BASIN_CELL_M
	var cz := (float(bz) + 0.25 + 0.50 * TopoRef.hash2(bx, bz, int(sampler.seed_int) + 907)) * BASIN_CELL_M
	if preload("res://scripts/game/explore_cavern_terrain_helper.gd").is_in_cavern_clear_zone(cx, cz):
		return {}
	var clim: Dictionary = sampler.sample_climate(cx, cz)
	var temp := float(clim["temp"])
	var moist := float(clim["moisture"])
	var base: Dictionary = sampler.sample_base_height(cx, cz, temp, moist)
	var base_h := float(base["height"])
	if bool(base["is_river"]) or base_h <= float(sampler.sea_level_m) + 3.0:
		return {}

	var kind := ""
	if temp >= 0.56 and moist >= 0.46:
		kind = "oasis"
	elif temp >= 0.60 and moist <= 0.24:
		kind = "lava"
	else:
		return {}

	var settlements: Array = sampler.settlements_in_bounds(cx - 100.0, cx + 100.0, cz - 100.0, cz + 100.0)
	for s in settlements:
		var rp := float(s["plateau_radius_m"]) + float(s["blend_radius_m"]) + 12.0
		if TopoRef.hypot(cx - float(s["x"]), cz - float(s["z"])) < rp:
			return {}

	var radius := 17.0 + 8.5 * TopoRef.hash2(bx, bz, int(sampler.seed_int) + 919)
	var min_rim := base_h
	var max_rim := base_h
	for off in [Vector2(radius, 0.0), Vector2(-radius, 0.0), Vector2(0.0, radius), Vector2(0.0, -radius)]:
		var rc: Dictionary = sampler.sample_climate(cx + off.x, cz + off.y)
		var rh := float(sampler.sample_base_height(cx + off.x, cz + off.y, float(rc["temp"]), float(rc["moisture"]))["height"])
		min_rim = minf(min_rim, rh)
		max_rim = maxf(max_rim, rh)
	if (max_rim - min_rim) > (8.5 if kind == "oasis" else 10.5):
		return {}

	var depth := 3.6 if kind == "oasis" else 3.8
	var surf_y := minf(base_h, min_rim) - 0.85
	if surf_y <= float(sampler.sea_level_m) + 1.5:
		return {}
	return {
		"id": "%s_%d_%d" % [kind, bx, bz],
		"kind": kind,
		"x": cx,
		"z": cz,
		"radius_m": radius,
		"depth_m": depth,
		"surface_y": surf_y,
		"base_h": base_h,
	}


static func basins_in_bounds(min_x: float, max_x: float, min_z: float, max_z: float, sampler) -> Array:
	var pad := 36.0
	var bx0 := int(floor((min_x - pad) / BASIN_CELL_M))
	var bx1 := int(floor((max_x + pad) / BASIN_CELL_M))
	var bz0 := int(floor((min_z - pad) / BASIN_CELL_M))
	var bz1 := int(floor((max_z + pad) / BASIN_CELL_M))
	var out: Array = []
	for bx in range(bx0, bx1 + 1):
		for bz in range(bz0, bz1 + 1):
			var b := basin_in_cell(bx, bz, sampler)
			if not b.is_empty():
				out.append(b)
	return out


static func sample_basin_carve(x: float, z: float, sampler) -> Dictionary:
	var bx := int(floor(x / BASIN_CELL_M))
	var bz := int(floor(z / BASIN_CELL_M))
	var b := basin_in_cell(bx, bz, sampler)
	if b.is_empty():
		return {"carve": 0.0, "target_y": 0.0, "weight": 0.0}
	var dx := x - float(b["x"])
	var dz := z - float(b["z"])
	var r := float(b["radius_m"])
	var rim := r * 0.96
	var d2 := dx * dx + dz * dz
	if d2 >= rim * rim:
		return {"carve": 0.0, "target_y": 0.0, "weight": 0.0}
	var d := sqrt(d2)
	var w := 1.0 - smoothstep(r * 0.40, rim, d)
	var floor_y := float(b["surface_y"]) - float(b["depth_m"])
	return {"carve": float(b["depth_m"]) * w, "target_y": floor_y, "weight": w}


static func get_water_surface_y(x: float, z: float, sampler) -> float:
	if sampler == null:
		return -9999.0
	var bx := int(floor(x / BASIN_CELL_M))
	var bz := int(floor(z / BASIN_CELL_M))
	var b := basin_in_cell(bx, bz, sampler)
	if not b.is_empty() and str(b["kind"]) == "oasis":
		var r := float(b["radius_m"])
		if TopoRef.hypot(x - float(b["x"]), z - float(b["z"])) <= r * 0.96:
			return float(b["surface_y"])
	var h := float(sampler.blended_height_and_plateau(x, z)["height"])
	if h <= float(sampler.sea_level_m) + 0.02:
		return float(sampler.sea_level_m)
	return -9999.0


static func build_chunk_water_nodes(chunk_root: Node3D, ox: float, oz: float, chunk_size_m: float, sampler) -> void:
	if chunk_root == null or sampler == null:
		return
	var bx := int(floor((ox + chunk_size_m * 0.5) / BASIN_CELL_M))
	var bz := int(floor((oz + chunk_size_m * 0.5) / BASIN_CELL_M))
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var b := basin_in_cell(bx + dx, bz + dz, sampler)
			if b.is_empty():
				continue
			var cx := float(b["x"])
			var cz := float(b["z"])
			if cx < ox or cx >= ox + chunk_size_m or cz < oz or cz >= oz + chunk_size_m:
				continue
			var r := float(b["radius_m"])
			var mi := MeshInstance3D.new()
			var kind := str(b["kind"])
			mi.name = "Basin_%s" % str(b["id"])
			if kind == "oasis":
				var pm := PlaneMesh.new()
				pm.size = Vector2(r * 2.15, r * 2.15)
				pm.subdivide_width = 16
				pm.subdivide_depth = 16
				mi.mesh = pm
				mi.material_override = _make_oasis_mat(r)
			else:
				mi.mesh = _make_disc_mesh(r * 0.98)
				mi.material_override = _make_lava_mat()
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.position = Vector3(cx, float(b["surface_y"]), cz)
			chunk_root.add_child(mi)


static func _make_disc_mesh(radius: float, rings: int = 16, segs: int = 32) -> ArrayMesh:
	var verts := PackedVector3Array()
	var nrms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	verts.append(Vector3.ZERO); nrms.append(Vector3.UP); uvs.append(Vector2(0.5, 0.5))
	for ri in range(1, rings + 1):
		var r := radius * (float(ri) / float(rings))
		for si in range(segs):
			var a := (float(si) / float(segs)) * TAU
			var pt := Vector3(cos(a) * r, 0.0, sin(a) * r)
			verts.append(pt); nrms.append(Vector3.UP)
			uvs.append(Vector2(pt.x / (radius * 2.0) + 0.5, pt.z / (radius * 2.0) + 0.5))
	for si in range(segs):
		var next_s := (si + 1) % segs
		indices.append(0); indices.append(1 + si); indices.append(1 + next_s)
	for ri in range(1, rings):
		var row0 := 1 + (ri - 1) * segs
		var row1 := 1 + ri * segs
		for si in range(segs):
			var next_s := (si + 1) % segs
			var a0 := row0 + si; var a1 := row0 + next_s
			var b0 := row1 + si; var b1 := row1 + next_s
			indices.append(a0); indices.append(b0); indices.append(b1)
			indices.append(a0); indices.append(b1); indices.append(a1)
	var arr := []; arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts; arr[Mesh.ARRAY_NORMAL] = nrms; arr[Mesh.ARRAY_TEX_UV] = uvs; arr[Mesh.ARRAY_INDEX] = indices
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


static func _make_oasis_mat(radius: float) -> ShaderMaterial:
	if _oasis_shader == null:
		_oasis_shader = load("res://shaders/explore_oasis_water.gdshader") as Shader
	var sm := ShaderMaterial.new()
	sm.shader = _oasis_shader
	sm.set_shader_parameter("radius_m", radius * 0.98)
	return sm


static func _make_lava_mat() -> ShaderMaterial:
	if _lava_shader == null:
		_lava_shader = load("res://shaders/biome_lava_sea.gdshader") as Shader
	if _lava_norm == null:
		_lava_norm = load("res://assets/textures/pbr_aaa/Rock064/Rock064_2K-JPG_NormalGL.jpg") as Texture2D
	if _lava_rough == null:
		_lava_rough = load("res://assets/textures/pbr_aaa/Rock064/Rock064_2K-JPG_Roughness.jpg") as Texture2D
	var sm := ShaderMaterial.new()
	sm.shader = _lava_shader
	if _lava_norm != null:
		sm.set_shader_parameter("crust_normal", _lava_norm)
	if _lava_rough != null:
		sm.set_shader_parameter("crust_rough", _lava_rough)
	sm.set_shader_parameter("energy", 3.6)
	return sm
