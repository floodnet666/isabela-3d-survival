class_name ExploreCityBuilder
extends RefCounted
## Builds Majestic Multi-Tier Citadels (MST-aligned Gate, Lower Market Courtyard, <=26 deg Walkable Ramps, Upper Citadel Terrace & Beacon).

const TopoRef := preload("res://scripts/game/explore_topology_helper.gd")

const UPPER_HEIGHT_M := 6.5
const TERRACE_RADIUS_M := 18.5
const RAMP_RUN_M := 16.5
const RAMP_WIDTH_M := 5.6
const LOWER_RING_R_M := 36.0


static func build_citadel_node(settlement: Dictionary, sampler: Variant, kit: ExploreKitLibrary, include_colliders: bool) -> Dictionary:
	var sid := str(settlement.get("id", "sector_0_0"))
	var sx := float(settlement["x"])
	var sz := float(settlement["z"])
	var sy := float(settlement["target_height_m"])

	var root := Node3D.new()
	root.name = "Citadel_%s" % sid
	root.position = Vector3(sx, sy, sz)

	var gate_yaw := _compute_gate_yaw(sx, sz, sampler)
	var gate_basis := Basis(Vector3.UP, gate_yaw)
	var placed := 0
	var ramp_deg := rad_to_deg(atan2(UPPER_HEIGHT_M, RAMP_RUN_M))
	var landmarks: Array[Dictionary] = []

	# 1. Lower courtyard paving disc + Upper Terrace solid deck & parapet
	_add_terrace_platform(root, include_colliders)

	# 2. Continuous walkable ramps (< 22 deg <= 26 deg) on East and West flanks relative to gate
	for side in [-1.0, 1.0]:
		_add_walkable_ramp(root, gate_yaw, side, include_colliders)

	# 3. MST-aligned Main City Gate facing incoming road at courtyard perimeter
	var gate_pos := gate_basis * Vector3(0.0, 0.0, LOWER_RING_R_M)
	if _place_kit(root, kit, "city_gate", gate_pos, gate_yaw, 1.15, include_colliders, Vector3(0.85, 0.90, 0.85)):
		placed += 1
		landmarks.append({"mesh_id": "city_gate", "xform": Transform3D(Basis(Vector3.UP, gate_yaw).scaled(Vector3.ONE * 1.15), Vector3(sx, sy, sz) + gate_pos)})

	# 4. Upper Terrace Centerpiece Citadel, flanking Terrace Towers, Bridge & Fast-Travel Beacon
	var cit_pos := gate_basis * Vector3(0.0, UPPER_HEIGHT_M, -4.5)
	if _place_kit(root, kit, "city_citadel", cit_pos, gate_yaw, 1.05, include_colliders, Vector3(0.85, 0.90, 0.85)):
		placed += 1
		landmarks.append({"mesh_id": "city_citadel", "xform": Transform3D(Basis(Vector3.UP, gate_yaw).scaled(Vector3.ONE * 1.05), Vector3(sx, sy, sz) + cit_pos)})
	for tx in [-12.5, 12.5]:
		var t_pos := gate_basis * Vector3(tx, UPPER_HEIGHT_M, -6.5)
		if _place_kit(root, kit, "city_terrace_tower", t_pos, gate_yaw, 1.05, include_colliders, Vector3(0.85, 0.92, 0.85)):
			placed += 1
			landmarks.append({"mesh_id": "city_terrace_tower", "xform": Transform3D(Basis(Vector3.UP, gate_yaw).scaled(Vector3.ONE * 1.05), Vector3(sx, sy, sz) + t_pos)})
	var bridge_pos := gate_basis * Vector3(0.0, UPPER_HEIGHT_M, 9.5)
	if _place_kit(root, kit, "city_bridge", bridge_pos, gate_yaw, 1.05, include_colliders, Vector3(0.90, 0.80, 0.90)):
		placed += 1
	var beacon_pos := gate_basis * Vector3(0.0, UPPER_HEIGHT_M, 14.5)
	if _place_kit(root, kit, "fast_travel_beacon", beacon_pos, gate_yaw, 1.10, include_colliders, Vector3(0.80, 0.92, 0.80)):
		placed += 1

	# 5. Lower Market Stalls, Pylons & Supply Crates ring
	for i in range(4):
		var ang := gate_yaw + deg_to_rad(42.0 + float(i) * 90.0)
		var m_pos := Vector3(sin(ang) * 27.5, 0.0, cos(ang) * 27.5)
		if _place_kit(root, kit, "city_market_stall", m_pos, ang + PI, 1.15, include_colliders, Vector3(0.88, 0.88, 0.88)):
			placed += 1
	for i in range(6):
		var ang := gate_yaw + deg_to_rad(15.0 + float(i) * 60.0)
		var p_pos := Vector3(sin(ang) * 40.5, 0.0, cos(ang) * 40.5)
		var key := "mothership_pylon" if i % 2 == 0 else "city_terrace_tower"
		var sc := 0.95 if key == "mothership_pylon" else 0.90
		if _place_kit(root, kit, key, p_pos, ang, sc, include_colliders, Vector3(0.85, 0.90, 0.85)):
			placed += 1

	if DisplayServer.get_name() != "headless":
		_add_citadel_lights(root, gate_basis)

	var garrison_spots: Array[Vector3] = [
		Vector3(sx, sy, sz) + gate_basis * Vector3(-7.0, 0.2, 24.0),
		Vector3(sx, sy, sz) + gate_basis * Vector3(7.0, 0.2, 24.0),
		Vector3(sx, sy, sz) + gate_basis * Vector3(0.0, UPPER_HEIGHT_M + 0.2, 4.0),
	]
	return {
		"node": root,
		"building_count": placed,
		"landmarks": landmarks,
		"is_citadel": true,
		"ramp_slope_deg": ramp_deg,
		"upper_terrace_y": sy + UPPER_HEIGHT_M,
		"garrison_spots": garrison_spots,
	}


static func _compute_gate_yaw(sx: float, sz: float, sampler: Variant) -> float:
	if sampler != null and sampler.has_method("road_segments_in_bounds"):
		var segs: Array = sampler.road_segments_in_bounds(sx - 260.0, sx + 260.0, sz - 260.0, sz + 260.0)
		var best_d2 := INF
		var best_dir := Vector2(0.0, 1.0)
		for seg in segs:
			var mx := (float(seg["ax"]) + float(seg["bx"])) * 0.5 - sx
			var mz := (float(seg["az"]) + float(seg["bz"])) * 0.5 - sz
			var d2 := mx * mx + mz * mz
			if d2 > 64.0 and d2 < best_d2:
				best_d2 = d2
				best_dir = Vector2(mx, mz).normalized()
		if best_d2 < INF:
			return atan2(best_dir.x, best_dir.y)
	return atan2(-sx, -sz) if (absf(sx) + absf(sz)) > 20.0 else 0.0


static func _add_terrace_platform(root: Node3D, include_colliders: bool) -> void:
	var stone_mat := StandardMaterial3D.new()
	stone_mat.albedo_color = Color(0.24, 0.23, 0.22)
	stone_mat.roughness = 0.84
	stone_mat.metallic = 0.14

	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.75, 0.56, 0.28)
	trim_mat.roughness = 0.45
	trim_mat.metallic = 0.55

	# Lower courtyard paved apron
	var apron := MeshInstance3D.new()
	var ap_cyl := CylinderMesh.new()
	ap_cyl.top_radius = 45.0; ap_cyl.bottom_radius = 47.0; ap_cyl.height = 0.28; ap_cyl.radial_segments = 28
	apron.mesh = ap_cyl; apron.material_override = stone_mat; apron.position = Vector3(0.0, 0.06, 0.0)
	root.add_child(apron)

	# Upper Terrace Stone Deck
	var deck := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = TERRACE_RADIUS_M; cyl.bottom_radius = TERRACE_RADIUS_M + 1.4; cyl.height = UPPER_HEIGHT_M; cyl.radial_segments = 24
	deck.mesh = cyl; deck.material_override = stone_mat; deck.position = Vector3(0.0, UPPER_HEIGHT_M * 0.5, 0.0)
	root.add_child(deck)

	var rim := MeshInstance3D.new()
	var rcyl := CylinderMesh.new()
	rcyl.top_radius = TERRACE_RADIUS_M + 0.15; rcyl.bottom_radius = TERRACE_RADIUS_M + 0.15; rcyl.height = 0.35; rcyl.radial_segments = 24
	rim.mesh = rcyl; rim.material_override = trim_mat; rim.position = Vector3(0.0, UPPER_HEIGHT_M - 0.12, 0.0)
	root.add_child(rim)

	if include_colliders:
		var sb := StaticBody3D.new(); sb.collision_layer = 1; sb.collision_mask = 0
		var cs := CollisionShape3D.new(); var sh := CylinderShape3D.new()
		sh.radius = TERRACE_RADIUS_M; sh.height = UPPER_HEIGHT_M
		cs.shape = sh; cs.position = Vector3(0.0, UPPER_HEIGHT_M * 0.5, 0.0)
		sb.add_child(cs); root.add_child(sb)


static func _add_walkable_ramp(root: Node3D, gate_yaw: float, side_sign: float, include_colliders: bool) -> void:
	var slope_len := sqrt(RAMP_RUN_M * RAMP_RUN_M + UPPER_HEIGHT_M * UPPER_HEIGHT_M)
	var pitch := atan2(UPPER_HEIGHT_M, RAMP_RUN_M)
	var ramp_holder := Node3D.new()
	ramp_holder.rotation.y = gate_yaw
	root.add_child(ramp_holder)

	var mid_x := side_sign * (TERRACE_RADIUS_M + RAMP_RUN_M * 0.5 - 1.2)
	var ramp_pivot := Node3D.new()
	ramp_pivot.position = Vector3(mid_x, UPPER_HEIGHT_M * 0.5 - 0.12, 0.0)
	ramp_pivot.rotation.z = side_sign * pitch
	ramp_holder.add_child(ramp_pivot)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.29, 0.28, 0.27); mat.roughness = 0.80; mat.metallic = 0.22
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new(); box.size = Vector3(slope_len + 1.2, 0.45, RAMP_WIDTH_M)
	mi.mesh = box; mi.material_override = mat
	ramp_pivot.add_child(mi)

	if include_colliders:
		var sb := StaticBody3D.new(); sb.collision_layer = 1; sb.collision_mask = 0
		var cs := CollisionShape3D.new(); var sh := BoxShape3D.new()
		sh.size = Vector3(slope_len + 1.2, 0.45, RAMP_WIDTH_M)
		cs.shape = sh; sb.add_child(cs); ramp_pivot.add_child(sb)


static func _place_kit(root: Node3D, kit: ExploreKitLibrary, key: String, local_pos: Vector3, yaw: float, scale_f: float, include_colliders: bool, col_shrink: Vector3) -> bool:
	var m := kit.get_mesh(key)
	if m == null:
		return false
	var mi := MeshInstance3D.new()
	mi.mesh = m; mi.position = local_pos; mi.rotation.y = yaw; mi.scale = Vector3.ONE * scale_f
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(mi)
	if include_colliders:
		var aabb := m.get_aabb()
		var sz := Vector3(maxf(0.8, aabb.size.x * scale_f * col_shrink.x), maxf(0.8, aabb.size.y * scale_f * col_shrink.y), maxf(0.8, aabb.size.z * scale_f * col_shrink.z))
		var sb := StaticBody3D.new(); sb.collision_layer = 1; sb.collision_mask = 0
		sb.position = local_pos; sb.rotation.y = yaw
		var cs := CollisionShape3D.new(); var bs := BoxShape3D.new(); bs.size = sz
		cs.shape = bs; cs.position = (aabb.position + aabb.size * 0.5) * scale_f
		sb.add_child(cs); root.add_child(sb)
	return true


static func _add_citadel_lights(root: Node3D, gate_basis: Basis) -> void:
	var specs := [
		[Vector3(0.0, 4.2, LOWER_RING_R_M - 3.0), Color(1.0, 0.65, 0.25), 2.6, 20.0],
		[Vector3(0.0, UPPER_HEIGHT_M + 4.5, 4.0), Color(0.35, 0.85, 1.0), 2.4, 22.0],
		[Vector3(0.0, 3.2, 20.0), Color(1.0, 0.55, 0.22), 2.0, 16.0],
	]
	for sp in specs:
		var l := OmniLight3D.new()
		l.position = gate_basis * (sp[0] as Vector3)
		l.light_color = sp[1] as Color; l.light_energy = float(sp[2]); l.omni_range = float(sp[3])
		l.shadow_enabled = false
		root.add_child(l)
