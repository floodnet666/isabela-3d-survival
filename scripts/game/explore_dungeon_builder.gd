class_name ExploreDungeonBuilder
extends RefCounted
## Builds instanced Caves and Underground Bunkers at y = -450.0 m with chambers, corridors, altar, Boss vault, loot chest, and safe collision.

const DUNGEON_ORIGIN := Vector3(0.0, -450.0, 0.0)
const CHAMBER_SPACING_M := 32.0


static func build_surface_portal_node(poi: Dictionary, kit: ExploreKitLibrary, include_colliders: bool) -> Node3D:
	var ptype := str(poi.get("type", "cave"))
	var key := "portal_bunker_hatch" if ptype == "bunker" else "portal_cave_mouth"
	var node := Node3D.new()
	node.name = "Portal_%s" % str(poi["id"])
	node.position = Vector3(float(poi["x"]), float(poi.get("y", 0.0)), float(poi["z"]))

	var m := kit.get_mesh(key)
	if m != null:
		var mi := MeshInstance3D.new()
		mi.mesh = m; mi.scale = Vector3.ONE * 1.45
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		node.add_child(mi)
		if include_colliders:
			var aabb := m.get_aabb()
			var sb := StaticBody3D.new(); sb.collision_layer = 1; sb.collision_mask = 0
			var cs := CollisionShape3D.new(); var bs := BoxShape3D.new()
			bs.size = Vector3(maxf(1.2, aabb.size.x * 1.15), maxf(1.0, aabb.size.y * 1.1), maxf(1.2, aabb.size.z * 1.15))
			cs.shape = bs; cs.position = (aabb.position + aabb.size * 0.5) * 1.45
			sb.add_child(cs); node.add_child(sb)

	if DisplayServer.get_name() != "headless":
		var beacon_l := OmniLight3D.new()
		beacon_l.position = Vector3(0.0, 2.2, 0.0)
		beacon_l.light_color = Color(1.0, 0.45, 0.22) if ptype == "bunker" else Color(0.45, 0.72, 1.0)
		beacon_l.light_energy = 2.2; beacon_l.omni_range = 14.0; beacon_l.shadow_enabled = false
		node.add_child(beacon_l)
	return node


static func build_dungeon_interior(poi: Dictionary, kit: ExploreKitLibrary, already_cleared: bool, chest_opened: bool) -> Dictionary:
	var pid := str(poi.get("id", "dungeon_0"))
	var ptype := str(poi.get("type", "cave"))
	var is_bunker := ptype == "bunker"
	var h := absi(pid.hash())
	var chamber_count := 2 + (h % 2) # 2 or 3 combat chambers + final vault

	var root := Node3D.new()
	root.name = "DungeonInterior_%s" % pid
	root.position = DUNGEON_ORIGIN

	var total_len := float(chamber_count + 1) * CHAMBER_SPACING_M + 18.0
	_build_safety_shell(root, total_len)

	var enemy_spawns: Array[Vector3] = []
	_place_kit_prop(root, kit, "dungeon_corridor", Vector3(0.0, 0.0, 0.0), 0.0, 1.0, false)
	for c in range(chamber_count):
		var z_off := -float(c + 1) * CHAMBER_SPACING_M
		_place_kit_prop(root, kit, "dungeon_corridor", Vector3(0.0, 0.0, z_off + CHAMBER_SPACING_M * 0.5), 0.0, 1.05, false)
		_place_kit_prop(root, kit, "dungeon_chamber", Vector3(0.0, 0.0, z_off), 0.0, 1.0, false)
		_place_kit_prop(root, kit, "crate", Vector3(-6.2, 0.0, z_off + 2.5), 0.4, 1.25, true)
		_place_kit_prop(root, kit, "crate", Vector3(6.2, 0.0, z_off - 2.5), -0.3, 1.25, true)
		_add_chamber_light(root, Vector3(0.0, 4.8, z_off), is_bunker, 3.2)
		enemy_spawns.append(DUNGEON_ORIGIN + Vector3(-4.2, 0.25, z_off))
		enemy_spawns.append(DUNGEON_ORIGIN + Vector3(4.2, 0.25, z_off - 2.0))

	# Boss / Loot Vault at end
	var vault_z := -float(chamber_count + 1) * CHAMBER_SPACING_M
	_place_kit_prop(root, kit, "dungeon_corridor", Vector3(0.0, 0.0, vault_z + CHAMBER_SPACING_M * 0.5), 0.0, 1.05, false)
	_place_kit_prop(root, kit, "dungeon_chamber", Vector3(0.0, 0.0, vault_z), 0.0, 1.05, false)
	_place_kit_prop(root, kit, "dungeon_altar", Vector3(0.0, 0.0, vault_z - 6.8), 0.0, 1.0, true)
	var chest_local := Vector3(0.0, 0.15, vault_z - 3.6)
	var chest_node := _place_kit_prop(root, kit, "loot_chest", chest_local, 0.0, 1.35, true)
	if chest_node != null:
		chest_node.name = "DungeonLootChest"
		if chest_opened:
			chest_node.scale = Vector3(1.15, 0.9, 1.15)
	_add_chamber_light(root, Vector3(0.0, 5.2, vault_z), is_bunker, 4.2)
	_add_chamber_light(root, Vector3(0.0, 3.2, vault_z - 4.0), is_bunker, 2.8)

	# Exit Portal Visual in Entry Vestibule (z = +2.8)
	var exit_marker := MeshInstance3D.new()
	var em_cyl := CylinderMesh.new(); em_cyl.top_radius = 1.4; em_cyl.bottom_radius = 1.6; em_cyl.height = 0.25
	var em_mat := StandardMaterial3D.new()
	em_mat.albedo_color = Color(0.25, 0.95, 0.85)
	em_mat.emission_enabled = true; em_mat.emission = Color(0.25, 0.95, 0.85); em_mat.emission_energy_multiplier = 2.4
	exit_marker.mesh = em_cyl; exit_marker.material_override = em_mat; exit_marker.position = Vector3(0.0, 0.14, 3.2)
	root.add_child(exit_marker)
	_add_chamber_light(root, Vector3(0.0, 3.8, 0.0), is_bunker, 2.4)

	return {
		"root": root,
		"poi_id": pid,
		"kind": ptype,
		"already_cleared": already_cleared,
		"spawn_pos": DUNGEON_ORIGIN + Vector3(0.0, 0.35, -1.5),
		"exit_pos": DUNGEON_ORIGIN + Vector3(0.0, 0.25, 3.2),
		"chest_pos": DUNGEON_ORIGIN + chest_local,
		"boss_spawn": DUNGEON_ORIGIN + Vector3(0.0, 0.35, vault_z + 3.0),
		"enemy_spawns": enemy_spawns,
	}


static func _build_safety_shell(root: Node3D, total_len: float) -> void:
	# Invisible collision safety bounds (floor, ceiling, side/end walls) so sculpted GLB geometry remains unobscured
	var half_len := total_len * 0.5
	var center_z := -half_len + 6.0
	var width_m := 22.0
	var roof_h := 6.8
	_add_col_slab(root, Vector3(0.0, -0.5, center_z), Vector3(width_m, 1.0, total_len))
	_add_col_slab(root, Vector3(0.0, roof_h, center_z), Vector3(width_m, 0.8, total_len))
	_add_col_slab(root, Vector3(-width_m * 0.5, roof_h * 0.5, center_z), Vector3(1.0, roof_h, total_len))
	_add_col_slab(root, Vector3(width_m * 0.5, roof_h * 0.5, center_z), Vector3(1.0, roof_h, total_len))
	_add_col_slab(root, Vector3(0.0, roof_h * 0.5, 6.5), Vector3(width_m, roof_h, 1.0))
	_add_col_slab(root, Vector3(0.0, roof_h * 0.5, 6.5 - total_len), Vector3(width_m, roof_h, 1.0))


static func _add_col_slab(root: Node3D, pos: Vector3, sz: Vector3) -> void:
	var sb := StaticBody3D.new(); sb.collision_layer = 1; sb.collision_mask = 0; sb.position = pos
	var cs := CollisionShape3D.new(); var bs := BoxShape3D.new(); bs.size = sz
	cs.shape = bs; sb.add_child(cs); root.add_child(sb)


static func _place_kit_prop(root: Node3D, kit: ExploreKitLibrary, key: String, pos: Vector3, yaw: float, scale_f: float, with_col: bool) -> MeshInstance3D:
	var m := kit.get_mesh(key)
	if m == null:
		return null
	var mi := MeshInstance3D.new()
	mi.mesh = m; mi.position = pos; mi.rotation.y = yaw; mi.scale = Vector3.ONE * scale_f
	root.add_child(mi)
	if with_col:
		var aabb := m.get_aabb()
		var sb := StaticBody3D.new(); sb.collision_layer = 1; sb.collision_mask = 0; sb.position = pos; sb.rotation.y = yaw
		var cs := CollisionShape3D.new(); var bs := BoxShape3D.new()
		bs.size = Vector3(maxf(0.8, aabb.size.x * scale_f * 0.85), maxf(0.8, aabb.size.y * scale_f * 0.85), maxf(0.8, aabb.size.z * scale_f * 0.85))
		cs.shape = bs; cs.position = (aabb.position + aabb.size * 0.5) * scale_f
		sb.add_child(cs); root.add_child(sb)
	return mi


static func _add_chamber_light(root: Node3D, pos: Vector3, is_bunker: bool, energy: float = 2.0) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var l := OmniLight3D.new()
	l.position = pos; l.light_energy = energy; l.omni_range = 20.0; l.shadow_enabled = false
	l.light_color = Color(1.0, 0.56, 0.24) if is_bunker else Color(0.45, 0.78, 1.0)
	root.add_child(l)
