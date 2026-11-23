class_name ExploreKitLibrary
extends RefCounted
## Loads Blade Runner + Explore Biome GLB kits, applies AAA PBR materials, and caches single ArrayMeshes + bounds.

const BiomeMatsRef := preload("res://scripts/game/explore_biome_materials.gd")
const ArenaMatsRef := preload("res://scripts/game/biome_material_library.gd")

const KIT_FILES := {
	"monolith_tower": "res://assets/ENV_ExploreBR/BR_Monolith_Slant.glb",
	"tower_tiered": "res://assets/ENV_ExploreBR/BR_Tower_Tiered.glb",
	"spire_tower": "res://assets/ENV_ExploreBR/BR_Tower_Spire.glb",
	"ruin_apartment": "res://assets/ENV_ExploreBR/BR_Ruin_Apartment.glb",
	"ruin_civic": "res://assets/ENV_ExploreBR/BR_Ruin_Civic.glb",
	"rotunda_ruin": "res://assets/ENV_ExploreBR/BR_Casino_Rotunda.glb",
	"viaduct_span": "res://assets/ENV_ExploreBR/BR_Viaduct_Span.glb",
	"rock_cluster_a": "res://assets/ENV_ExploreBR/BR_Rock_Cluster_A.glb",
	"rock_cluster_b": "res://assets/ENV_ExploreBR/BR_Rock_Cluster_B.glb",
	"streetlamp": "res://assets/ENV_ExploreBR/BR_Streetlamp.glb",
	"dead_tree": "res://assets/ENV_ExploreBR/BR_Dead_Tree.glb",
	"billboard_ruin": "res://assets/ENV_ExploreBR/BR_Billboard_Ruin.glb",
	"wrecked_spinner": "res://assets/ENV_ExploreBR/BR_Wrecked_Spinner.glb",
	"shore_rocks": "res://assets/ENV_CoastProps/SM_CoastRockCluster.glb",
	"palm_tree": "res://assets/ENV_ExploreBiomes/EXP_Palm_Tree.glb",
	"oasis_reeds": "res://assets/ENV_ExploreBiomes/EXP_Oasis_Reeds.glb",
	"pyramid_landmark": "res://assets/ENV_ExploreBiomes/EXP_Pyramid_Landmark.glb",
	"sandstone_obelisk": "res://assets/ENV_ExploreBiomes/EXP_Sandstone_Obelisk.glb",
	"pine_tree": "res://assets/ENV_ExploreBiomes/EXP_Pine_Tree.glb",
	"forest_bush": "res://assets/ENV_ExploreBiomes/EXP_Forest_Bush.glb",
	"mossy_boulder": "res://assets/ENV_ExploreBiomes/EXP_Mossy_Boulder.glb",
	"frozen_pine": "res://assets/ENV_ExploreBiomes/EXP_Frozen_Pine.glb",
	"ice_spire": "res://assets/ENV_ExploreBiomes/EXP_Ice_Spire.glb",
	"cryo_crystal": "res://assets/ENV_ExploreBiomes/EXP_Cryo_Crystal.glb",
	"basalt_column": "res://assets/ENV_ExploreBiomes/EXP_Basalt_Column.glb",
	"obsidian_spire": "res://assets/ENV_ExploreBiomes/EXP_Obsidian_Spire.glb",
	"magma_vent": "res://assets/ENV_ExploreBiomes/EXP_Magma_Vent.glb",
	"mothership_pylon": "res://assets/ENV_ExploreBiomes/EXP_Mothership_Pylon.glb",
	"crash_hull": "res://assets/ENV_ExploreBiomes/EXP_Crash_Hull.glb",
	"fast_travel_beacon": "res://assets/ENV_ExploreBiomes/EXP_FastTravel_Beacon.glb",
	"sand_pillar": "res://assets/ENV_SandPyramid/TILE_Pillar.glb",
	"city_gate": "res://assets/ENV_ExploreBiomes/EXP_City_Gate.glb",
	"city_citadel": "res://assets/ENV_ExploreBiomes/EXP_City_Citadel.glb",
	"city_terrace_tower": "res://assets/ENV_ExploreBiomes/EXP_City_Terrace_Tower.glb",
	"city_market_stall": "res://assets/ENV_ExploreBiomes/EXP_City_Market_Stall.glb",
	"city_bridge": "res://assets/ENV_ExploreBiomes/EXP_City_Bridge.glb",
	"portal_cave_mouth": "res://assets/ENV_ExploreBiomes/EXP_Portal_Cave_Mouth.glb",
	"portal_bunker_hatch": "res://assets/ENV_ExploreBiomes/EXP_Portal_Bunker_Hatch.glb",
	"dungeon_corridor": "res://assets/ENV_ExploreBiomes/EXP_Dungeon_Corridor.glb",
	"dungeon_chamber": "res://assets/ENV_ExploreBiomes/EXP_Dungeon_Chamber.glb",
	"dungeon_altar": "res://assets/ENV_ExploreBiomes/EXP_Dungeon_Altar.glb",
	"loot_chest": "res://assets/ENV_ExploreBiomes/EXP_Loot_Chest.glb",
	"sand_arch": "res://assets/ENV_SandPyramid/TILE_Arch.glb",
	"sand_corner": "res://assets/ENV_SandPyramid/TILE_WallCorner.glb",
	"cryo_pillar": "res://assets/ENV_CryoGlacier/TILE_Pillar.glb",
	"cryo_arch": "res://assets/ENV_CryoGlacier/TILE_Arch.glb",
	"cryo_corner": "res://assets/ENV_CryoGlacier/TILE_WallCorner.glb",
	"volc_pillar": "res://assets/ENV_VolcanicCaldera/TILE_Pillar.glb",
	"volc_arch": "res://assets/ENV_VolcanicCaldera/TILE_Arch.glb",
	"volc_corner": "res://assets/ENV_VolcanicCaldera/TILE_WallCorner.glb",
	"ship_pillar": "res://assets/ENV_MothershipInterior/TILE_Pillar.glb",
	"ship_arch": "res://assets/ENV_MothershipInterior/TILE_Arch.glb",
	"ship_corner": "res://assets/ENV_MothershipInterior/TILE_WallCorner.glb",
}

var _meshes: Dictionary = {}
var _aabbs: Dictionary = {}
var _materials: Dictionary = {}
var _loaded: bool = false


func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_build_pbr_materials()
	for id in KIT_FILES.keys():
		var path: String = KIT_FILES[id]
		var packed := load(path) as PackedScene
		if packed == null:
			push_warning("ExploreKitLibrary: missing %s" % path)
			continue
		var inst := packed.instantiate()
		var mesh := _extract_baked_mesh(inst)
		inst.free()
		if mesh != null:
			_meshes[id] = mesh
			_aabbs[id] = mesh.get_aabb()


func get_mesh(id: String) -> ArrayMesh:
	ensure_loaded()
	return _meshes.get(id) as ArrayMesh


func get_aabb(id: String) -> AABB:
	ensure_loaded()
	return _aabbs.get(id, AABB(Vector3(-1, 0, -1), Vector3(2, 2, 2)))


func create_terrain_material(sea_level_m: float) -> ShaderMaterial:
	return BiomeMatsRef.create_terrain_material(sea_level_m)


func _build_pbr_materials() -> void:
	_materials["MAT_BR_Concrete"] = _make_pbr("br_concrete", Color(0.78, 0.65, 0.52), 0.88, 0.05, 0.14)
	_materials["MAT_BR_DarkConcrete"] = _make_pbr("br_concrete", Color(0.42, 0.34, 0.28), 0.90, 0.08, 0.10)
	_materials["MAT_BR_Brick"] = _make_pbr("br_brick", Color(0.76, 0.56, 0.44), 0.90, 0.04, 0.22)
	_materials["MAT_BR_Rust"] = _make_pbr("br_rust", Color(0.68, 0.42, 0.28), 0.78, 0.35, 0.25)
	_materials["MAT_BR_Rock"] = _make_pbr("br_cliff", Color(0.68, 0.48, 0.34), 0.94, 0.02, 0.35)
	_materials["MAT_BR_DeadWood"] = _make_pbr("br_rust", Color(0.32, 0.22, 0.16), 0.92, 0.0, 0.30)

	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.16, 0.22, 0.26); glass.roughness = 0.22; glass.metallic = 0.65
	_materials["MAT_BR_Glass"] = glass

	var spinner := StandardMaterial3D.new()
	spinner.albedo_color = Color(0.20, 0.18, 0.16); spinner.roughness = 0.48; spinner.metallic = 0.55
	_materials["MAT_BR_Spinner"] = spinner

	var amber := StandardMaterial3D.new()
	amber.albedo_color = Color(1.0, 0.62, 0.18); amber.emission_enabled = true
	amber.emission = Color(1.0, 0.56, 0.14); amber.emission_energy_multiplier = 2.6
	_materials["MAT_BR_AccentAmber"] = amber


func _make_pbr(prefix: String, tint: Color, rough: float, metal: float, uv_sc: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint; m.roughness = rough; m.metallic = metal
	m.uv1_scale = Vector3(uv_sc, uv_sc, uv_sc); m.uv1_triplanar = true; m.uv1_world_triplanar = false
	var d := load("res://assets/ENV_ExploreBR/textures/%s_diff.jpg" % prefix) as Texture2D
	var n := load("res://assets/ENV_ExploreBR/textures/%s_nor.jpg" % prefix) as Texture2D
	var r := load("res://assets/ENV_ExploreBR/textures/%s_rough.jpg" % prefix) as Texture2D
	if d != null: m.albedo_texture = d
	if n != null: m.normal_enabled = true; m.normal_texture = n; m.normal_scale = 0.75
	if r != null: m.roughness_texture = r
	return m


func _extract_baked_mesh(root_node: Node) -> ArrayMesh:
	var mis := root_node.find_children("*", "MeshInstance3D", true, false)
	if mis.is_empty() and root_node is MeshInstance3D:
		mis = [root_node]
	if mis.is_empty():
		return null
	var out := ArrayMesh.new()
	for node in mis:
		var mi := node as MeshInstance3D
		if mi.mesh == null: continue
		var xf := _relative_transform(root_node, mi)
		var mdt := MeshDataTool.new()
		for s in range(mi.mesh.get_surface_count()):
			var surf_arr := mi.mesh.surface_get_arrays(s)
			var orig_mat := mi.get_active_material(s)
			var mat_name := orig_mat.resource_name if orig_mat != null else ""
			var mapped_mat: Material = _materials.get(mat_name)
			if mapped_mat == null and not mat_name.is_empty():
				mapped_mat = BiomeMatsRef.get_prop_material(mat_name)
			if mapped_mat == null and not mat_name.is_empty():
				mapped_mat = ArenaMatsRef.get_material(mat_name)
			if mapped_mat == null:
				mapped_mat = orig_mat
			if xf.is_equal_approx(Transform3D.IDENTITY):
				out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surf_arr)
			else:
				var tmp := ArrayMesh.new()
				tmp.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surf_arr)
				mdt.create_from_surface(tmp, 0)
				for vi in range(mdt.get_vertex_count()):
					mdt.set_vertex(vi, xf * mdt.get_vertex(vi))
					mdt.set_vertex_normal(vi, (xf.basis * mdt.get_vertex_normal(vi)).normalized())
				var xformed := ArrayMesh.new()
				mdt.commit_to_surface(xformed)
				out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, xformed.surface_get_arrays(0))
			if mapped_mat != null:
				out.surface_set_material(out.get_surface_count() - 1, mapped_mat)
	return out


func _relative_transform(ancestor: Node, child: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = child
	while cur != null and cur != ancestor:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


static func build_sea_plane(sea_level_m: float) -> MeshInstance3D:
	var pm := PlaneMesh.new(); pm.size = Vector2(2600.0, 2600.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.11, 0.06, 0.04); mat.roughness = 0.25; mat.metallic = 0.15
	var sea := MeshInstance3D.new(); sea.name = "ToxicAshBasinWater"
	sea.mesh = pm; sea.material_override = mat; sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sea.position = Vector3(0.0, sea_level_m, 0.0)
	return sea
