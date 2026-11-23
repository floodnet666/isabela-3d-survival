class_name ExploreChunkBuilder
extends RefCounted
## Thread-safe 3-tier LOD chunk data builder + main-thread Godot node/HeightMapShape3D/MultiMesh/Water assembler.

const ScatterRef := preload("res://scripts/game/explore_scatter_helper.gd")
const WaterRef := preload("res://scripts/game/explore_water_helper.gd")


static func compute_chunk_data(
	cx: int,
	cz: int,
	lod: int,
	chunk_size_m: float,
	skirt_frac: float,
	sampler: ExploreWorldSampler,
	settlements: Array,
	roads: Array,
	layer_ids_available: Array
) -> Dictionary:
	var divs := 16 if lod == 0 else (8 if lod == 1 else 4)
	var ox := float(cx) * chunk_size_m
	var oz := float(cz) * chunk_size_m
	var step := chunk_size_m / float(divs)

	var grid_n := divs + 1
	var heights := PackedFloat32Array(); heights.resize(grid_n * grid_n)
	var col_03: Array[Color] = []; col_03.resize(grid_n * grid_n)
	var uv_45 := PackedVector2Array(); uv_45.resize(grid_n * grid_n)
	var uv_6r := PackedVector2Array(); uv_6r.resize(grid_n * grid_n)
	var normals := PackedVector3Array(); normals.resize(grid_n * grid_n)
	var biome_counts: Dictionary = {}

	for iz in range(grid_n):
		var wz := oz + float(iz) * step
		for ix in range(grid_n):
			var wx := ox + float(ix) * step
			var sp := sampler.sample_grid_base(wx, wz, settlements, roads)
			var idx := iz * grid_n + ix
			heights[idx] = float(sp["height_m"])
			var w: PackedFloat32Array = sp["weights"]
			col_03[idx] = Color(w[0], w[1], w[2], w[3])
			uv_45[idx] = Vector2(w[4], w[5])
			uv_6r[idx] = Vector2(w[6], float(sp["road_w"]))
			var bid := str(sp["biome_id"])
			biome_counts[bid] = int(biome_counts.get(bid, 0)) + 1

	for iz in range(grid_n):
		var wz := oz + float(iz) * step
		for ix in range(grid_n):
			var wx := ox + float(ix) * step
			var h_l := heights[iz * grid_n + ix - 1] if ix > 0 else float(sampler.blended_height_and_plateau(wx - step, wz, settlements)["height"])
			var h_r := heights[iz * grid_n + ix + 1] if ix < divs else float(sampler.blended_height_and_plateau(wx + step, wz, settlements)["height"])
			var h_d := heights[(iz - 1) * grid_n + ix] if iz > 0 else float(sampler.blended_height_and_plateau(wx, wz - step, settlements)["height"])
			var h_u := heights[(iz + 1) * grid_n + ix] if iz < divs else float(sampler.blended_height_and_plateau(wx, wz + step, settlements)["height"])
			normals[iz * grid_n + ix] = Vector3(h_l - h_r, 2.0 * step, h_d - h_u).normalized()

	var quad_verts := divs * divs * 6
	var skirt_verts := divs * 4 * 6
	var total_verts := quad_verts + skirt_verts
	var verts := PackedVector3Array(); verts.resize(total_verts)
	var v_nrms := PackedVector3Array(); v_nrms.resize(total_verts)
	var v_cols := PackedColorArray(); v_cols.resize(total_verts)
	var v_uv1 := PackedVector2Array(); v_uv1.resize(total_verts)
	var v_uv2 := PackedVector2Array(); v_uv2.resize(total_verts)

	var vi := 0
	for iz in range(divs):
		for ix in range(divs):
			var x0 := ox + float(ix) * step
			var z0 := oz + float(iz) * step
			var i00 := iz * grid_n + ix; var i10 := i00 + 1
			var i01 := (iz + 1) * grid_n + ix; var i11 := i01 + 1
			var p00 := Vector3(x0, heights[i00], z0)
			var p10 := Vector3(x0 + step, heights[i10], z0)
			var p01 := Vector3(x0, heights[i01], z0 + step)
			var p11 := Vector3(x0 + step, heights[i11], z0 + step)
			vi = _write_tri(verts, v_nrms, v_cols, v_uv1, v_uv2, vi, p00, p10, p01, normals[i00], normals[i10], normals[i01], col_03[i00], col_03[i10], col_03[i01], uv_45[i00], uv_45[i10], uv_45[i01], uv_6r[i00], uv_6r[i10], uv_6r[i01])
			vi = _write_tri(verts, v_nrms, v_cols, v_uv1, v_uv2, vi, p10, p11, p01, normals[i10], normals[i11], normals[i01], col_03[i10], col_03[i11], col_03[i01], uv_45[i10], uv_45[i11], uv_45[i01], uv_6r[i10], uv_6r[i11], uv_6r[i01])

	var skirt := maxf(2.5, chunk_size_m * skirt_frac)
	for i in range(divs):
		var n0 := i; var n1 := i + 1
		vi = _write_skirt(verts, v_nrms, v_cols, v_uv1, v_uv2, vi, Vector3(ox + float(i) * step, heights[n0], oz), Vector3(ox + float(i + 1) * step, heights[n1], oz), col_03[n0], col_03[n1], uv_45[n0], uv_45[n1], uv_6r[n0], uv_6r[n1], normals[n0], normals[n1], skirt)
		var s0 := divs * grid_n + i + 1; var s1 := divs * grid_n + i
		vi = _write_skirt(verts, v_nrms, v_cols, v_uv1, v_uv2, vi, Vector3(ox + float(i + 1) * step, heights[s0], oz + chunk_size_m), Vector3(ox + float(i) * step, heights[s1], oz + chunk_size_m), col_03[s0], col_03[s1], uv_45[s0], uv_45[s1], uv_6r[s0], uv_6r[s1], normals[s0], normals[s1], skirt)
		var w0 := (i + 1) * grid_n; var w1 := i * grid_n
		vi = _write_skirt(verts, v_nrms, v_cols, v_uv1, v_uv2, vi, Vector3(ox, heights[w0], oz + float(i + 1) * step), Vector3(ox, heights[w1], oz + float(i) * step), col_03[w0], col_03[w1], uv_45[w0], uv_45[w1], uv_6r[w0], uv_6r[w1], normals[w0], normals[w1], skirt)
		var e0 := i * grid_n + divs; var e1 := (i + 1) * grid_n + divs
		vi = _write_skirt(verts, v_nrms, v_cols, v_uv1, v_uv2, vi, Vector3(ox + chunk_size_m, heights[e0], oz + float(i) * step), Vector3(ox + chunk_size_m, heights[e1], oz + float(i + 1) * step), col_03[e0], col_03[e1], uv_45[e0], uv_45[e1], uv_6r[e0], uv_6r[e1], normals[e0], normals[e1], skirt)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = v_nrms
	arrays[Mesh.ARRAY_COLOR] = v_cols
	arrays[Mesh.ARRAY_TEX_UV] = v_uv1
	arrays[Mesh.ARRAY_TEX_UV2] = v_uv2

	var scatter_batches: Dictionary = {}
	if lod <= 1:
		scatter_batches = ScatterRef.compute_scatter_batches(cx, cz, lod, chunk_size_m, sampler, settlements, roads, biome_counts, layer_ids_available)

	return {
		"cx": cx, "cz": cz, "lod": lod,
		"ox": ox, "oz": oz, "step": step, "grid_n": grid_n,
		"chunk_size_m": chunk_size_m, "arrays": arrays,
		"heights": heights, "scatter_batches": scatter_batches,
	}


static func instantiate_chunk_node(data: Dictionary, kit: ExploreKitLibrary, terrain_mat: Material, sampler: ExploreWorldSampler = null) -> Dictionary:
	var cx := int(data["cx"]); var cz := int(data["cz"]); var lod := int(data["lod"])
	var chunk_root := Node3D.new()
	chunk_root.name = "Chunk_%d_%d_L%d" % [cx, cz, lod]

	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data["arrays"])
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	if terrain_mat != null:
		mi.material_override = terrain_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if lod == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chunk_root.add_child(mi)

	if lod == 0:
		var sb := StaticBody3D.new(); sb.collision_layer = 1; sb.collision_mask = 0
		var cs := CollisionShape3D.new(); var hm := HeightMapShape3D.new()
		hm.map_width = int(data["grid_n"]); hm.map_depth = int(data["grid_n"]); hm.map_data = data["heights"]
		cs.shape = hm; cs.scale = Vector3(float(data["step"]), 1.0, float(data["step"]))
		var half := float(data["chunk_size_m"]) * 0.5
		cs.position = Vector3(float(data["ox"]) + half, 0.0, float(data["oz"]) + half)
		sb.add_child(cs); chunk_root.add_child(sb)

	if lod <= 1 and sampler != null:
		WaterRef.build_chunk_water_nodes(chunk_root, float(data["ox"]), float(data["oz"]), float(data["chunk_size_m"]), sampler)

	var scatter_total := 0
	var batches: Dictionary = data["scatter_batches"]
	for lid in batches.keys():
		var m_mesh := kit.get_mesh(str(lid))
		if m_mesh == null: continue
		var list: Array = batches[lid]
		var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = m_mesh; mm.instance_count = list.size()
		for i in range(list.size()):
			mm.set_instance_transform(i, list[i] as Transform3D)
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Scatter_%s" % str(lid); mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if lod == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		chunk_root.add_child(mmi)
		scatter_total += list.size()

	return {"node": chunk_root, "scatter_count": scatter_total}


static func build_chunk(cx: int, cz: int, lod: int, chunk_size_m: float, skirt_frac: float, sampler: ExploreWorldSampler, kit: ExploreKitLibrary, terrain_mat: Material) -> Dictionary:
	var ox := float(cx) * chunk_size_m; var oz := float(cz) * chunk_size_m
	var settlements := sampler.settlements_in_bounds(ox - 64.0, ox + chunk_size_m + 64.0, oz - 64.0, oz + chunk_size_m + 64.0)
	var roads := sampler.road_segments_in_bounds(ox - 48.0, ox + chunk_size_m + 48.0, oz - 48.0, oz + chunk_size_m + 48.0)
	var data := compute_chunk_data(cx, cz, lod, chunk_size_m, skirt_frac, sampler, settlements, roads, kit.KIT_FILES.keys())
	return instantiate_chunk_node(data, kit, terrain_mat, sampler)


static func _write_tri(verts: PackedVector3Array, nrms: PackedVector3Array, cols: PackedColorArray, uv1: PackedVector2Array, uv2: PackedVector2Array, vi: int, p0: Vector3, p1: Vector3, p2: Vector3, n0: Vector3, n1: Vector3, n2: Vector3, c0: Color, c1: Color, c2: Color, u0: Vector2, u1: Vector2, u2: Vector2, v0: Vector2, v1: Vector2, v2: Vector2) -> int:
	verts[vi] = p0; nrms[vi] = n0; cols[vi] = c0; uv1[vi] = u0; uv2[vi] = v0
	verts[vi+1] = p1; nrms[vi+1] = n1; cols[vi+1] = c1; uv1[vi+1] = u1; uv2[vi+1] = v1
	verts[vi+2] = p2; nrms[vi+2] = n2; cols[vi+2] = c2; uv1[vi+2] = u2; uv2[vi+2] = v2
	return vi + 3


static func _write_skirt(verts: PackedVector3Array, nrms: PackedVector3Array, cols: PackedColorArray, uv1: PackedVector2Array, uv2: PackedVector2Array, vi: int, a: Vector3, b: Vector3, ca: Color, cb: Color, u1a: Vector2, u1b: Vector2, u2a: Vector2, u2b: Vector2, na: Vector3, nb: Vector3, drop: float) -> int:
	var c := Vector3(a.x, a.y - drop, a.z); var d := Vector3(b.x, b.y - drop, b.z)
	vi = _write_tri(verts, nrms, cols, uv1, uv2, vi, a, c, b, na, na, nb, ca, ca, cb, u1a, u1a, u1b, u2a, u2a, u2b)
	return _write_tri(verts, nrms, cols, uv1, uv2, vi, b, c, d, nb, na, nb, cb, ca, cb, u1b, u1a, u1b, u2b, u2a, u2b)
