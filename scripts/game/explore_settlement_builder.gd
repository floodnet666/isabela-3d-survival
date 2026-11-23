class_name ExploreSettlementBuilder
extends RefCounted
## Builds WFC 6x6 Blade Runner settlement districts with grounded buildings, colliders, and LOD2 skyline landmarks.

const TopoRef := preload("res://scripts/game/explore_topology_helper.gd")


static func build_settlement_node(
	settlement: Dictionary,
	sampler: ExploreWorldSampler,
	kit: ExploreKitLibrary,
	include_colliders: bool
) -> Dictionary:
	if bool(settlement.get("is_citadel", false)):
		return preload("res://scripts/game/explore_city_builder.gd").build_citadel_node(settlement, sampler, kit, include_colliders)
	var sid := str(settlement.get("id", "sector_0_0"))
	var biome_id := str(settlement.get("biome_id", "ruined_concrete_sprawl"))
	var sx := float(settlement["x"])
	var sz := float(settlement["z"])
	var sy := float(settlement["target_height_m"])
	var rp := float(settlement.get("plateau_radius_m", 46.0))
	var wfc := sampler.solve_wfc_district(sid)
	var cells: Array = wfc.get("cells", [])
	var grid_n := cells.size()

	var root := Node3D.new()
	root.name = "Settlement_%s" % sid
	root.position = Vector3(sx, sy, sz)

	var cell_pitch := (rp * 1.85) / float(maxi(1, grid_n))
	var half_span := float(grid_n - 1) * 0.5 * cell_pitch
	var grouped: Dictionary = {}
	var landmark_xforms: Array[Dictionary] = []
	var has_monolith := false
	var has_rotunda := false
	var tall_cells: Array[Vector2i] = []

	for gy in range(grid_n):
		var row: Array = cells[gy]
		for gx in range(grid_n):
			var tid := str(row[gx])
			var lx := float(gx) * cell_pitch - half_span
			var lz := float(gy) * cell_pitch - half_span
			if gx == grid_n / 2 and gy == grid_n / 2:
				if not grouped.has("fast_travel_beacon"):
					grouped["fast_travel_beacon"] = []
				(grouped["fast_travel_beacon"] as Array).append(Transform3D(Basis.IDENTITY, Vector3(lx + 4.5, -0.1, lz + 4.5)))
				continue
			var h_roll := TopoRef.hash2(gx + int(sx), gy + int(sz), sampler.seed_int + 701)
			var yaw := float(int(h_roll * 4.0) % 4) * (PI * 0.5)
			var mesh_id := _map_tile_to_mesh(tid, biome_id, h_roll, gx, gy)
			if mesh_id.is_empty():
				continue
			if mesh_id in ["monolith_tower", "pyramid_landmark"]:
				if has_monolith:
					mesh_id = "tower_tiered" if biome_id == "ruined_concrete_sprawl" else "sandstone_obelisk"
				else:
					has_monolith = true
			elif mesh_id == "rotunda_ruin":
				if has_rotunda:
					mesh_id = "ruin_civic"
				else:
					has_rotunda = true
			if _is_tall_landmark(mesh_id):
				var too_close := false
				for tc in tall_cells:
					if absi(tc.x - gx) <= 1 and absi(tc.y - gy) <= 1:
						too_close = true
						break
				if too_close:
					mesh_id = _fallback_low_mesh(biome_id, h_roll)
				else:
					tall_cells.append(Vector2i(gx, gy))

			var sc := _scale_for_tile(mesh_id, h_roll)
			var y_off := -0.15
			var xform := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * sc), Vector3(lx, y_off, lz))
			if not grouped.has(mesh_id):
				grouped[mesh_id] = []
			(grouped[mesh_id] as Array).append(xform)

			if _is_tall_landmark(mesh_id):
				var world_xf := Transform3D(xform.basis, Vector3(sx + lx, sy + y_off, sz + lz))
				landmark_xforms.append({"mesh_id": mesh_id, "xform": world_xf})

			if include_colliders and _needs_collider(mesh_id):
				_add_building_collider(root, mesh_id, xform, kit)

			if tid == "avenue" and h_roll < 0.45 and biome_id in ["ruined_concrete_sprawl", "mothership_wreck"]:
				var lamp_xf := Transform3D(Basis(Vector3.UP, yaw), Vector3(lx + 3.2, -0.1, lz + 2.8))
				if not grouped.has("streetlamp"):
					grouped["streetlamp"] = []
				(grouped["streetlamp"] as Array).append(lamp_xf)

	for mid in grouped.keys():
		var mesh := kit.get_mesh(str(mid))
		if mesh == null:
			continue
		var list: Array = grouped[mid]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = list.size()
		for i in range(list.size()):
			mm.set_instance_transform(i, list[i] as Transform3D)
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "District_%s" % str(mid)
		mmi.multimesh = mm
		root.add_child(mmi)

	return {"node": root, "landmarks": landmark_xforms}


const BIOME_TILES := {
	"mothership_wreck": ["mothership_pylon", "ship_arch", "ship_pillar", "crash_hull", "ship_corner", "mothership_pylon"],
	"sand_dunes_pyramid": ["pyramid_landmark", "sand_arch", "sand_pillar", "sandstone_obelisk", "sand_corner", "rock_cluster_a"],
	"cryo_glacier": ["ice_spire", "cryo_arch", "cryo_pillar", "cryo_crystal", "cryo_corner", "frozen_pine"],
	"volcanic_caldera": ["obsidian_spire", "volc_arch", "volc_pillar", "basalt_column", "volc_corner", "magma_vent"],
	"desert_coast": ["sandstone_obelisk", "sand_arch", "sand_pillar", "shore_rocks", "palm_tree", "rock_cluster_a"],
	"forest_wasteland": ["mossy_boulder", "sand_arch", "sand_corner", "pine_tree", "forest_bush", "mossy_boulder"],
}


static func _is_tall_landmark(mesh_id: String) -> bool:
	return mesh_id in [
		"monolith_tower", "tower_tiered", "spire_tower", "rotunda_ruin",
		"pyramid_landmark", "mothership_pylon", "ice_spire", "obsidian_spire"
	]


static func _fallback_low_mesh(biome_id: String, roll: float) -> String:
	if biome_id == "ruined_concrete_sprawl":
		return "ruin_civic" if roll > 0.45 else "wrecked_spinner"
	var palette: Array = BIOME_TILES.get(biome_id, ["rock_cluster_a"])
	return str(palette[3 if roll > 0.5 else 4])


static func _map_tile_to_mesh(tile_id: String, biome_id: String, roll: float, gx: int, gy: int) -> String:
	if biome_id != "ruined_concrete_sprawl":
		var pal: Array = BIOME_TILES.get(biome_id, [])
		if not pal.is_empty():
			match tile_id:
				"monolith_tower": return str(pal[0])
				"rotunda_ruin": return str(pal[1])
				"spire_tower": return str(pal[2]) if roll >= 0.4 else str(pal[3])
				"ruined_block": return str(pal[4]) if roll >= 0.45 else str(pal[2])
				"avenue": return str(pal[1]) if (gx + gy) % 4 == 1 and roll > 0.65 else ""
				"rubble_plaza": return str(pal[5]) if roll < 0.48 else ""
				_: return ""
	match tile_id:
		"monolith_tower": return "monolith_tower"
		"rotunda_ruin": return "rotunda_ruin"
		"spire_tower": return "spire_tower" if roll >= 0.45 else "tower_tiered"
		"ruined_block": return "ruin_apartment" if roll >= 0.42 else "ruin_civic"
		"avenue":
			if (gx + gy) % 4 == 1 and roll > 0.62: return "viaduct_span"
			return "wrecked_spinner" if roll < 0.24 else ""
		"rubble_plaza":
			if roll < 0.30: return "billboard_ruin"
			if roll < 0.62: return "rock_cluster_b"
			return "wrecked_spinner" if roll > 0.84 else ""
		_: return ""


static func _scale_for_tile(mesh_id: String, roll: float) -> float:
	match mesh_id:
		"monolith_tower": return lerpf(0.62, 0.78, roll)
		"spire_tower", "tower_tiered": return lerpf(0.55, 0.74, roll)
		"rotunda_ruin": return 0.48
		"ruin_apartment": return lerpf(0.60, 0.78, roll)
		"ruin_civic": return lerpf(0.65, 0.82, roll)
		"viaduct_span": return 0.62
		"pyramid_landmark": return lerpf(0.46, 0.58, roll)
		"ice_spire", "obsidian_spire", "mothership_pylon": return lerpf(0.95, 1.30, roll)
		_: return 1.0


static func _needs_collider(mesh_id: String) -> bool:
	return mesh_id in [
		"monolith_tower", "tower_tiered", "spire_tower", "ruin_apartment", "ruin_civic",
		"rotunda_ruin", "wrecked_spinner", "billboard_ruin", "pyramid_landmark",
		"sandstone_obelisk", "mothership_pylon", "crash_hull", "ice_spire", "obsidian_spire",
		"basalt_column", "sand_pillar", "sand_corner", "cryo_pillar", "cryo_corner",
		"volc_pillar", "volc_corner", "ship_pillar", "ship_corner"
	]


static func _add_building_collider(parent: Node3D, mesh_id: String, xform: Transform3D, kit: ExploreKitLibrary) -> void:
	var aabb := kit.get_aabb(mesh_id)
	var sc := xform.basis.get_scale()
	var sz := Vector3(
		maxf(1.2, aabb.size.x * sc.x * 0.88),
		maxf(1.4, aabb.size.y * sc.y),
		maxf(1.2, aabb.size.z * sc.z * 0.88)
	)
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.collision_mask = 0
	var center_local := aabb.position + aabb.size * 0.5
	sb.position = xform.origin + Vector3(center_local.x * sc.x, center_local.y * sc.y, center_local.z * sc.z)
	sb.rotation = Vector3(0.0, xform.basis.get_euler().y, 0.0)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = sz
	cs.shape = box
	sb.add_child(cs)
	parent.add_child(sb)


static func rebuild_lod2_landmarks(landmarks_root: Node3D, landmark_buckets: Dictionary, kit: ExploreKitLibrary) -> void:
	for child in landmarks_root.get_children():
		child.queue_free()
	for mid in landmark_buckets.keys():
		var mesh := kit.get_mesh(str(mid))
		if mesh == null:
			continue
		var list: Array = landmark_buckets[mid]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = list.size()
		for i in range(list.size()):
			mm.set_instance_transform(i, list[i] as Transform3D)
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "LOD2_Landmark_%s" % str(mid)
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		landmarks_root.add_child(mmi)


static func sync_settlements_and_landmarks(
	focus_pos: Vector3, force: bool, near_r: float, far_r: float,
	sampler: ExploreWorldSampler, kit: ExploreKitLibrary,
	settlements_root: Node3D, landmarks_root: Node3D,
	active_settlements: Dictionary, settlement_queue: Array, landmark_cache: Dictionary, last_lm_key: String
) -> String:
	var all_s := sampler.settlements_in_bounds(focus_pos.x - far_r, focus_pos.x + far_r, focus_pos.z - far_r, focus_pos.z + far_r)
	var needed_near: Dictionary = {}; var far_ids: Array[String] = []; var landmark_buckets: Dictionary = {}
	for s in all_s:
		var sid := str(s["id"])
		var d := Vector2(float(s["x"]) - focus_pos.x, float(s["z"]) - focus_pos.z).length()
		if d <= near_r:
			needed_near[sid] = s
		elif d <= far_r:
			far_ids.append(sid)
			if not landmark_cache.has(sid):
				var built_lm := build_settlement_node(s, sampler, kit, false)
				landmark_cache[sid] = built_lm["landmarks"]
				(built_lm["node"] as Node).free()
			for lm in landmark_cache[sid]:
				var mid := str(lm["mesh_id"])
				if not landmark_buckets.has(mid): landmark_buckets[mid] = []
				(landmark_buckets[mid] as Array).append(lm["xform"])
	for sid in active_settlements.keys():
		if not needed_near.has(sid):
			(active_settlements[sid]["node"] as Node).queue_free()
			active_settlements.erase(sid)
	settlement_queue.clear()
	for sid in needed_near.keys():
		if not active_settlements.has(sid):
			if force:
				var built := build_settlement_node(needed_near[sid], sampler, kit, true)
				settlements_root.add_child(built["node"])
				active_settlements[sid] = built
			else:
				settlement_queue.append(needed_near[sid])
	far_ids.sort()
	var lm_key := "|".join(far_ids)
	if lm_key != last_lm_key:
		rebuild_lod2_landmarks(landmarks_root, landmark_buckets, kit)
	return lm_key


static func query_nearby_settlements(sampler: ExploreWorldSampler, world_pos: Vector3, radius_m: float) -> Array:
	var list := sampler.settlements_in_bounds(
		world_pos.x - radius_m, world_pos.x + radius_m,
		world_pos.z - radius_m, world_pos.z + radius_m
	)
	var out: Array = []
	for s in list:
		var dx := float(s["x"]) - world_pos.x
		var dz := float(s["z"]) - world_pos.z
		var dist := sqrt(dx * dx + dz * dz)
		if dist <= radius_m:
			var item: Dictionary = s.duplicate()
			item["distance_m"] = dist
			item["bearing_rad"] = atan2(dx, -dz)
			out.append(item)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["distance_m"]) < float(b["distance_m"])
	)
	return out
