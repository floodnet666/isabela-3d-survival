class_name ExploreCavernBuilder
extends RefCounted
## Assembles the Central Ancient Astrolabe Cavern: Stratified Sandstone Cliffs, Monumental Portal, Stairs, Debris, Crystals, Galleries, Holograms & FX.

const MatsRef := preload("res://scripts/game/explore_cavern_materials.gd")
const TerrainHelperRef := preload("res://scripts/game/explore_cavern_terrain_helper.gd")
const ControllerRef := preload("res://scripts/game/explore_cavern_controller.gd")
const FXHelperRef := preload("res://scripts/game/explore_cavern_fx_helper.gd")

const ASSET_DIR := "res://assets/ENV_AncientCavern"
const EXP_DIR := "res://assets/ENV_ExploreBiomes"
const WATER_LOCAL_Y := -0.06


static func build_cavern(world_origin: Vector3 = Vector3(0.0, TerrainHelperRef.CAVERN_CENTER_Y, 0.0), include_colliders: bool = true) -> Node3D:
	var root := ControllerRef.new()
	root.name = "AncientAstrolabeCavern"
	root.position = world_origin

	var water_world_y := world_origin.y + WATER_LOCAL_Y
	var oculus_world := world_origin + Vector3(0.0, 0.0, -3.5)

	# 1. Interior Cave Vault, Stratified Exterior Sandstone Cliffs & Sculpted Floor
	_spawn_glb(root, "CAV_Cave_Shell.glb", Vector3.ZERO, Vector3.ZERO, Vector3.ONE, water_world_y, oculus_world, include_colliders, true)
	_spawn_glb(root, "CAV_Sandstone_Cliffs.glb", Vector3.ZERO, Vector3.ZERO, Vector3.ONE, water_world_y, oculus_world, include_colliders, true)
	_spawn_glb(root, "CAV_Cave_Floor.glb", Vector3.ZERO, Vector3.ZERO, Vector3.ONE, water_world_y, oculus_world, include_colliders, true)

	# 2. Monumental Recessed Portal + Stepped Sandstone Stairs + Forecourt Debris & Palms
	_spawn_glb(root, "CAV_Monumental_Portal.glb", Vector3(0.0, 0.90, 32.8), Vector3.ZERO, Vector3.ONE, water_world_y, oculus_world, include_colliders, true)
	_spawn_glb(root, "CAV_Portal_Stairs.glb", Vector3(0.0, 0.0, 32.8), Vector3.ZERO, Vector3.ONE, water_world_y, oculus_world, include_colliders, true)
	_spawn_glb(root, "CAV_Ancient_Debris.glb", Vector3(8.6, 0.02, 40.8), Vector3(0.0, -24.0, 0.0), Vector3.ONE * 1.25, water_world_y, oculus_world, false, false)
	_spawn_glb(root, "CAV_Ancient_Debris.glb", Vector3(-10.2, 0.02, 39.8), Vector3(0.0, 148.0, 0.0), Vector3.ONE * 1.05, water_world_y, oculus_world, false, false)
	_spawn_exp_palm(root, Vector3(-15.8, -0.05, 38.2), 25.0, 1.18)
	_spawn_exp_palm(root, Vector3(15.8, -0.05, 38.6), -110.0, 1.14)

	# 3. Central Astrolabe Mechanism (recessed & scaled so portal arch frames its glowing rings from outside)
	var astro_anchor := Node3D.new()
	astro_anchor.name = "AstrolabeAnchor"
	astro_anchor.position = Vector3(0.0, 6.2, -4.5)
	astro_anchor.scale = Vector3.ONE * 1.34
	root.add_child(astro_anchor)
	var astro := _spawn_glb(astro_anchor, "CAV_Astrolabe.glb", Vector3.ZERO, Vector3(0.0, 12.0, 0.0), Vector3.ONE, water_world_y, oculus_world, false, false)
	if astro != null:
		var tilt_pivot := Node3D.new(); tilt_pivot.name = "AstrolabeTiltMount"; tilt_pivot.rotation_degrees = Vector3(64.0, 0.0, 0.0)
		astro.add_child(tilt_pivot)
		for rp in [["Astrolabe_Ring_Outer", "ring_outer"], ["Astrolabe_Ring_Mid", "ring_mid"], ["Astrolabe_Ring_Inner", "ring_inner"], ["Astrolabe_Core", "ring_core"]]:
			var rn := astro.find_child(rp[0], true, false) as Node3D
			if rn != null:
				rn.owner = null
				rn.reparent(tilt_pivot, false)
				rn.position = Vector3.ZERO
				root.set(rp[1], rn)
	if include_colliders:
		_add_cyl_collider(root, Vector3(0.0, 1.0, -3.5), 3.8, 2.2)

	# 4. Modular Archways, Galleries, Stalagmites, Crystals & Holograms
	_build_galleries(root, water_world_y, oculus_world, include_colliders)
	_build_natural_and_crystals(root, water_world_y, oculus_world, include_colliders)
	_build_holograms(root, water_world_y, oculus_world, include_colliders)

	# 5. Water, ReflectionProbe, Oculus God Rays & Entrance Particles
	var fx := FXHelperRef.build_water_lighting_and_particles(root, WATER_LOCAL_Y)
	root.godray_cone = fx.get("godray") as MeshInstance3D
	root.oculus_light = fx.get("oculus") as SpotLight3D
	return root


static func _build_galleries(root: Node3D, water_y: float, oculus_w: Vector3, with_col: bool) -> void:
	for corner in [Vector2(-12.2, -13.5), Vector2(12.2, -13.5), Vector2(-12.2, 8.8), Vector2(12.2, 8.8)]:
		_spawn_pillar_stack(root, Vector3(corner.x, 0.2, corner.y), 0.0, 1, water_y, oculus_w, with_col)
	for side_x in [-20.5, 20.5]:
		var yaw := 90.0 if side_x < 0.0 else -90.0
		for bz in [-13.6, -6.8, 0.0, 6.8]:
			var bz_f := float(bz)
			_spawn_pillar_stack(root, Vector3(side_x, 0.1, bz_f), yaw, 2, water_y, oculus_w, with_col)
			if bz_f < 6.5:
				var mid_z: float = bz_f + 3.4
				_spawn_glb(root, "CAV_Arch_Ornate.glb", Vector3(side_x, 5.4, mid_z), Vector3(0.0, yaw, 0.0), Vector3.ONE, water_y, oculus_w, false, false)
				_spawn_glb(root, "CAV_Wall_Trim.glb", Vector3(side_x, 9.6, mid_z), Vector3(0.0, yaw, 0.0), Vector3.ONE, water_y, oculus_w, false, false)
				_spawn_glb(root, "CAV_Arch_Ornate.glb", Vector3(side_x, 12.2, mid_z), Vector3(0.0, yaw, 0.0), Vector3.ONE, water_y, oculus_w, false, false)
	for bx in [-10.2, -3.4, 3.4, 10.2]:
		var bx_f := float(bx)
		_spawn_pillar_stack(root, Vector3(bx_f, 0.1, -21.5), 0.0, 2, water_y, oculus_w, with_col)
		if bx_f < 10.0:
			var mid_x: float = bx_f + 3.4
			_spawn_glb(root, "CAV_Arch_Ornate.glb", Vector3(mid_x, 5.4, -21.5), Vector3.ZERO, Vector3.ONE, water_y, oculus_w, false, false)
			_spawn_glb(root, "CAV_Wall_Trim.glb", Vector3(mid_x, 9.6, -21.5), Vector3.ZERO, Vector3.ONE, water_y, oculus_w, false, false)
			_spawn_glb(root, "CAV_Arch_Ornate.glb", Vector3(mid_x, 12.2, -21.5), Vector3.ZERO, Vector3.ONE, water_y, oculus_w, false, false)


static func _spawn_pillar_stack(root: Node3D, pos: Vector3, yaw_deg: float, tiers: int, water_y: float, oculus_w: Vector3, with_col: bool) -> void:
	var rot := Vector3(0.0, yaw_deg, 0.0)
	_spawn_glb(root, "CAV_Pillar_Base.glb", pos, rot, Vector3.ONE, water_y, oculus_w, false, false)
	_spawn_glb(root, "CAV_Pillar_Shaft.glb", pos + Vector3(0.0, 1.65, 0.0), rot, Vector3.ONE, water_y, oculus_w, false, false)
	if tiers >= 2:
		_spawn_glb(root, "CAV_Pillar_Shaft.glb", pos + Vector3(0.0, 7.6, 0.0), rot, Vector3(0.92, 0.90, 0.92), water_y, oculus_w, false, false)
	if with_col:
		_add_box_collider(root, pos + Vector3(0.0, 3.6, 0.0), Vector3(2.3, 7.2, 2.3))


static func _build_natural_and_crystals(root: Node3D, water_y: float, oculus_w: Vector3, with_col: bool) -> void:
	for st in [
		["CAV_Stalagmite_A.glb", Vector3(-14.5, 0.0, 4.5), 25.0, 1.15],
		["CAV_Stalagmite_A.glb", Vector3(15.2, 0.0, -4.0), -40.0, 1.25],
		["CAV_Stalagmite_B.glb", Vector3(-16.0, 0.0, -14.0), 60.0, 1.3],
		["CAV_Stalagmite_B.glb", Vector3(14.0, 0.0, 13.5), 110.0, 1.15],
		["CAV_Stalagmite_A.glb", Vector3(-6.8, 0.1, -15.5), 15.0, 1.1],
		["CAV_Stalagmite_B.glb", Vector3(7.4, 0.1, -16.2), -75.0, 1.2],
	]:
		_spawn_glb(root, str(st[0]), st[1] as Vector3, Vector3(0.0, float(st[2]), 0.0), Vector3.ONE * float(st[3]), water_y, oculus_w, with_col, false)

	var debris_pts := [Vector3(-9.5, 0.1, 16.5), Vector3(9.8, 0.1, 17.0), Vector3(-16.5, 0.0, -3.5), Vector3(16.8, 0.0, 3.2)]
	for i in range(debris_pts.size()):
		_spawn_glb(root, "CAV_Rock_Debris.glb", debris_pts[i], Vector3(0.0, float(i) * 58.0, 0.0), Vector3.ONE * (0.95 + (i % 2) * 0.25), water_y, oculus_w, false, false)

	for mp in [Vector3(-4.2, 0.45, 5.5), Vector3(4.5, 0.45, -6.2), Vector3(-8.5, 0.35, -3.0), Vector3(7.5, 0.35, 4.2)]:
		_spawn_glb(root, "CAV_Moss_Patch.glb", mp, Vector3(0.0, mp.x * 22.0, 0.0), Vector3.ONE * 1.45, water_y, oculus_w, false, false)

	# Exterior Leading-Line Crystals along Stairs & Portal flanks + Interior Bioluminescent Clusters
	var crystals := [
		["CAV_Crystal_Medium.glb", Vector3(-8.2, 0.72, 35.4), 18.0, 1.25],
		["CAV_Crystal_Medium.glb", Vector3(8.2, 0.72, 35.4), -22.0, 1.25],
		["CAV_Crystal_Small.glb", Vector3(-11.8, 0.35, 37.6), 36.0, 1.25],
		["CAV_Crystal_Small.glb", Vector3(11.8, 0.35, 37.6), -34.0, 1.25],
		["CAV_Crystal_Small.glb", Vector3(-14.6, 0.02, 39.2), 52.0, 1.15],
		["CAV_Crystal_Small.glb", Vector3(14.6, 0.02, 39.2), -48.0, 1.15],
		["CAV_Crystal_Medium.glb", Vector3(-15.5, -0.1, 2.0), 20.0, 1.35],
		["CAV_Crystal_Medium.glb", Vector3(15.8, -0.1, -2.5), -35.0, 1.40],
		["CAV_Crystal_Wall.glb", Vector3(-22.5, 3.2, -9.0), 90.0, 1.35],
		["CAV_Crystal_Wall.glb", Vector3(22.5, 3.4, -7.5), -90.0, 1.35],
		["CAV_Crystal_Wall.glb", Vector3(-9.0, 2.8, -23.5), 15.0, 1.30],
		["CAV_Crystal_Wall.glb", Vector3(9.2, 3.0, -23.5), -15.0, 1.30],
		["CAV_Crystal_Small.glb", Vector3(-7.6, 0.42, 7.8), 45.0, 1.25],
		["CAV_Crystal_Small.glb", Vector3(7.8, 0.42, 7.2), -55.0, 1.25],
	]
	for i in range(crystals.size()):
		var c: Array = crystals[i]
		var c_pos := c[1] as Vector3
		var node := _spawn_glb(root, str(c[0]), c_pos, Vector3(0.0, float(c[2]), 0.0), Vector3.ONE * float(c[3]), water_y, oculus_w, false, false, i)
		if node != null and DisplayServer.get_name() != "headless" and i < 8:
			FXHelperRef.add_omni(root, c_pos + Vector3(0.0, 1.2, 0.0), Color(0.0, 0.92, 1.0), 2.4 if i < 6 else 3.4, 13.5)


static func _build_holograms(root: ExploreCavernController, water_y: float, oculus_w: Vector3, with_col: bool) -> void:
	for px in [-8.4, 8.4]:
		var p_pos := Vector3(px, 0.42, 7.5)
		_spawn_glb(root, "CAV_Holo_Pedestal.glb", p_pos, Vector3(0.0, -px * 3.0, 0.0), Vector3.ONE, water_y, oculus_w, with_col, false)
		var qm := QuadMesh.new(); qm.size = Vector2(2.8, 2.2)
		var mi := MeshInstance3D.new(); mi.mesh = qm; mi.material_override = MatsRef.make_hologram_material(false, 0 if px < 0.0 else 5)
		mi.position = p_pos + Vector3(0.0, 2.8, 0.0); mi.rotation_degrees = Vector3(0.0, -22.0 if px < 0.0 else 22.0, 0.0)
		root.add_child(mi); root.holo_floaters.append({"node": mi, "base_y": mi.position.y, "phase": px})

	for idx in range(4):
		var side := -1.0 if idx < 2 else 1.0
		var gz := -10.2 if (idx % 2 == 0) else 3.4
		var e_pos := Vector3(side * 19.3, 3.6, gz)
		var yaw := 90.0 if side < 0.0 else -90.0
		_spawn_glb(root, "CAV_Holo_WallEmitter.glb", e_pos, Vector3(0.0, yaw, 0.0), Vector3.ONE, water_y, oculus_w, false, false)
		var qm := QuadMesh.new(); qm.size = Vector2(3.6, 2.6)
		var mi := MeshInstance3D.new(); mi.mesh = qm; mi.material_override = MatsRef.make_hologram_material(false, idx * 3 + 1)
		mi.position = e_pos + Vector3(-side * 1.9, 0.2, 0.0); mi.rotation_degrees = Vector3(0.0, yaw, 0.0)
		root.add_child(mi); root.holo_floaters.append({"node": mi, "base_y": mi.position.y, "phase": float(idx) * 1.4})

	var cyl := CylinderMesh.new(); cyl.top_radius = 5.2; cyl.bottom_radius = 5.2; cyl.height = 3.6; cyl.radial_segments = 40; cyl.cap_top = false; cyl.cap_bottom = false
	var cyl_mi := MeshInstance3D.new(); cyl_mi.name = "Holo_Astrolabe_Cylinder"; cyl_mi.mesh = cyl
	cyl_mi.material_override = MatsRef.make_hologram_material(false, 2, 0.06); cyl_mi.position = Vector3(0.0, 11.8, -3.5)
	root.add_child(cyl_mi); root.holo_spinners.append(cyl_mi)

	var disc := QuadMesh.new(); disc.size = Vector2(10.4, 10.4)
	var disc_mi := MeshInstance3D.new(); disc_mi.name = "Holo_Stellar_Map"; disc_mi.mesh = disc
	disc_mi.material_override = MatsRef.make_hologram_material(true, 0); disc_mi.position = Vector3(0.0, 13.5, -3.5); disc_mi.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	root.add_child(disc_mi); root.holo_spinners.append(disc_mi)


static func _spawn_exp_palm(root: Node3D, pos: Vector3, yaw_deg: float, sc: float) -> void:
	var path := "%s/EXP_Palm_Tree.glb" % EXP_DIR
	if not ResourceLoader.exists(path): return
	var packed := load(path) as PackedScene
	if packed == null: return
	var inst := packed.instantiate() as Node3D
	if inst == null: return
	inst.position = pos; inst.rotation_degrees = Vector3(0.0, yaw_deg, 0.0); inst.scale = Vector3.ONE * sc
	var exp_mats := preload("res://scripts/game/explore_biome_materials.gd")
	for c in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi != null and mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var orig := mi.get_active_material(s)
				var rep := exp_mats.get_prop_material(orig.resource_name) if orig != null else null
				if rep != null: mi.set_surface_override_material(s, rep)
	root.add_child(inst)
	_add_cyl_collider(root, pos + Vector3(0.0, 3.0, 0.0), 0.45, 6.0)


static func _spawn_glb(root: Node3D, fname: String, pos: Vector3, rot_deg: Vector3, sc: Vector3, water_y: float, oculus_w: Vector3, with_col: bool, trimesh_col: bool, crys_var: int = 0) -> Node3D:
	var path := "%s/%s" % [ASSET_DIR, fname]
	if not ResourceLoader.exists(path): return null
	var packed := load(path) as PackedScene
	if packed == null: return null
	var inst := packed.instantiate() as Node3D
	if inst == null: return null
	inst.position = pos; inst.rotation_degrees = rot_deg; inst.scale = sc
	MatsRef.apply_materials_to_node(inst, water_y, oculus_w, crys_var)
	root.add_child(inst)
	if with_col:
		if trimesh_col:
			for child in inst.find_children("*", "MeshInstance3D", true, false):
				var mi := child as MeshInstance3D
				if mi != null and mi.mesh != null:
					mi.create_trimesh_collision()
					for cs in mi.find_children("*", "CollisionShape3D", true, false):
						var csh := (cs as CollisionShape3D).shape as ConcavePolygonShape3D
						if csh != null: csh.backface_collision = true
		else:
			var aabb := _combined_aabb(inst)
			if aabb.size.length_squared() > 0.01:
				_add_box_collider(root, pos + (aabb.position + aabb.size * 0.5) * sc, Vector3(maxf(0.8, aabb.size.x * sc.x * 0.85), maxf(0.8, aabb.size.y * sc.y * 0.9), maxf(0.8, aabb.size.z * sc.z * 0.85)))
	return inst


static func _combined_aabb(node: Node3D) -> AABB:
	var out := AABB(); var first := true
	for c in node.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi == null or mi.mesh == null: continue
		var b := mi.mesh.get_aabb()
		out = b if first else out.merge(b); first = false
	return out


static func _add_box_collider(root: Node3D, pos: Vector3, sz: Vector3) -> void:
	var sb := StaticBody3D.new(); sb.collision_layer = 1; sb.collision_mask = 0; sb.position = pos
	var cs := CollisionShape3D.new(); var bs := BoxShape3D.new(); bs.size = sz
	cs.shape = bs; sb.add_child(cs); root.add_child(sb)


static func _add_cyl_collider(root: Node3D, pos: Vector3, rad: float, h: float) -> void:
	var sb := StaticBody3D.new(); sb.collision_layer = 1; sb.collision_mask = 0; sb.position = pos
	var cs := CollisionShape3D.new(); var sh := CylinderShape3D.new(); sh.radius = rad; sh.height = h
	cs.shape = sh; sb.add_child(cs); root.add_child(sb)
