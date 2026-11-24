class_name ExploreCavernMaterials
extends RefCounted
## Loads and caches all custom ShaderMaterials and PBR textures for the Central Ancient Cavern.

const TEX_DIR := "res://assets/ENV_AncientCavern/textures"
const AAA_DIR := "res://assets/textures/pbr_aaa"
const SHD_DIR := "res://shaders"

static var _cache: Dictionary = {}
static var _tex_cache: Dictionary = {}


static func _tex(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path] as Texture2D
	if not ResourceLoader.exists(path):
		return null
	var t := load(path) as Texture2D
	_tex_cache[path] = t
	return t


static func _shader(name: String) -> Shader:
	var path := "%s/%s.gdshader" % [SHD_DIR, name]
	return load(path) as Shader if ResourceLoader.exists(path) else null


static func get_stone_moss_material(is_floor: bool, water_y: float, oculus_world: Vector3) -> ShaderMaterial:
	var key := "stone_floor" if is_floor else "stone_wall"
	if _cache.has(key):
		return _cache[key] as ShaderMaterial
	var m := ShaderMaterial.new()
	m.shader = _shader("cavern_stone_moss")
	m.set_shader_parameter("albedo_tex", _tex(AAA_DIR + "/Rock064/Rock064_2K-JPG_Color.jpg"))
	m.set_shader_parameter("normal_tex", _tex(AAA_DIR + "/Rock064/Rock064_2K-JPG_NormalGL.jpg"))
	m.set_shader_parameter("rough_tex", _tex(AAA_DIR + "/Rock064/Rock064_2K-JPG_Roughness.jpg"))
	m.set_shader_parameter("moss_tex", _tex(AAA_DIR + "/Grass004/Grass004_1K-JPG_Color.jpg"))
	m.set_shader_parameter("moss_normal_tex", _tex(AAA_DIR + "/Grass004/Grass004_1K-JPG_NormalGL.jpg"))
	m.set_shader_parameter("uv_scale", 0.20 if is_floor else 0.16)
	m.set_shader_parameter("water_level_y", water_y)
	m.set_shader_parameter("oculus_center", oculus_world)
	m.set_shader_parameter("oculus_radius", 14.5)
	m.set_shader_parameter("moss_amount", 0.85 if is_floor else 0.35)
	m.set_shader_parameter("stone_tint", Color(0.28, 0.27, 0.26) if is_floor else Color(0.18, 0.19, 0.22))
	_cache[key] = m
	return m


static func get_sandstone_cliff_material(is_portal: bool) -> StandardMaterial3D:
	var key := "portal_stone" if is_portal else "sandstone_cliff"
	if _cache.has(key):
		return _cache[key] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.albedo_texture = _tex(TEX_DIR + "/cav_sandstone_albedo.png")
	m.normal_enabled = true
	m.normal_texture = _tex(TEX_DIR + "/cav_sandstone_normal.png")
	m.normal_scale = 1.05 if is_portal else 1.18
	m.roughness_texture = _tex(TEX_DIR + "/cav_sandstone_rough.png")
	m.roughness = 0.88 if is_portal else 0.90
	m.metallic = 0.02
	m.albedo_color = Color(0.76, 0.65, 0.54) if is_portal else Color(1.0, 0.94, 0.86)
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_triplanar_sharpness = 4.5
	m.uv1_scale = Vector3.ONE * (0.20 if is_portal else 0.072)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache[key] = m
	return m


static func get_portal_facade_material() -> ShaderMaterial:
	if _cache.has("portal_facade"):
		return _cache["portal_facade"] as ShaderMaterial
	var m := ShaderMaterial.new()
	m.shader = _shader("cavern_trim_rune")
	m.set_shader_parameter("albedo_tex", _tex(TEX_DIR + "/cav_portal_albedo.png"))
	m.set_shader_parameter("normal_tex", _tex(TEX_DIR + "/cav_portal_normal.png"))
	m.set_shader_parameter("rough_tex", _tex(TEX_DIR + "/cav_portal_rough.png"))
	m.set_shader_parameter("emissive_mask", _tex(TEX_DIR + "/cav_portal_emissive.png"))
	m.set_shader_parameter("emission_color", Color(0.0, 1.0, 1.0))
	m.set_shader_parameter("emission_energy", 3.6)
	_cache["portal_facade"] = m
	return m


static func get_trim_rune_material() -> ShaderMaterial:
	if _cache.has("trim_rune"):
		return _cache["trim_rune"] as ShaderMaterial
	var m := ShaderMaterial.new()
	m.shader = _shader("cavern_trim_rune")
	m.set_shader_parameter("albedo_tex", _tex(TEX_DIR + "/cav_trim_albedo.png"))
	m.set_shader_parameter("normal_tex", _tex(TEX_DIR + "/cav_trim_normal.png"))
	m.set_shader_parameter("rough_tex", _tex(TEX_DIR + "/cav_trim_rough.png"))
	m.set_shader_parameter("emissive_mask", _tex(TEX_DIR + "/cav_trim_emissive.png"))
	m.set_shader_parameter("emission_color", Color(0.0, 1.0, 1.0))
	m.set_shader_parameter("emission_energy", 3.2)
	_cache["trim_rune"] = m
	return m


static func get_astrolabe_material(is_glow: bool) -> ShaderMaterial:
	var key := "astro_glow" if is_glow else "astro_bronze"
	if _cache.has(key):
		return _cache[key] as ShaderMaterial
	var m := ShaderMaterial.new()
	m.shader = _shader("cavern_bronze_astrolabe")
	m.set_shader_parameter("normal_tex", _tex(TEX_DIR + "/cav_astrolabe_normal.png"))
	m.set_shader_parameter("rough_tex", _tex(TEX_DIR + "/cav_astrolabe_rough.png"))
	m.set_shader_parameter("emissive_mask", _tex(TEX_DIR + "/cav_astrolabe_emissive.png"))
	m.set_shader_parameter("is_glow_channel", 1.0 if is_glow else 0.0)
	m.set_shader_parameter("emission_energy", 4.2 if is_glow else 2.2)
	_cache[key] = m
	return m


static func get_crystal_material(variant: int = 0) -> ShaderMaterial:
	var key := "crystal_%d" % variant
	if _cache.has(key):
		return _cache[key] as ShaderMaterial
	var m := ShaderMaterial.new()
	m.shader = _shader("cavern_crystal")
	m.set_shader_parameter("emission_energy", 3.6 + float(variant) * 0.35)
	m.set_shader_parameter("pulse_offset", float(variant) * 1.37)
	_cache[key] = m
	return m


static func get_moss_material() -> StandardMaterial3D:
	if _cache.has("moss_prop"):
		return _cache["moss_prop"] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.28, 0.48, 0.22)
	m.albedo_texture = _tex(AAA_DIR + "/Grass004/Grass004_1K-JPG_Color.jpg")
	m.normal_enabled = true
	m.normal_texture = _tex(AAA_DIR + "/Grass004/Grass004_1K-JPG_NormalGL.jpg")
	m.roughness = 0.88
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.75, 0.75, 0.75)
	_cache["moss_prop"] = m
	return m


static func make_hologram_material(is_stellar: bool, glyph_cell: int = 0, scroll_spd: float = 0.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader("cavern_hologram")
	var tex_p := TEX_DIR + ("/holo_stellar_map.png" if is_stellar else "/holo_glyph_kit.png")
	m.set_shader_parameter("holo_tex", _tex(tex_p))
	m.set_shader_parameter("holo_color", Color(0.0, 1.0, 1.0))
	if is_stellar:
		m.set_shader_parameter("sub_rect", Plane(0.0, 0.0, 1.0, 1.0))
		m.set_shader_parameter("emission_strength", 2.8)
	else:
		var gx := float(glyph_cell % 4) * 0.25
		var gy := float((glyph_cell / 4) % 4) * 0.25
		m.set_shader_parameter("sub_rect", Plane(gx, gy, 0.25, 0.25))
		m.set_shader_parameter("emission_strength", 2.5)
	m.set_shader_parameter("scroll_speed", scroll_spd)
	return m


static func get_godray_material() -> ShaderMaterial:
	if _cache.has("godray"):
		return _cache["godray"] as ShaderMaterial
	var m := ShaderMaterial.new()
	m.shader = _shader("cavern_godray")
	m.set_shader_parameter("beam_color", Color(1.0, 0.90, 0.70))
	m.set_shader_parameter("beam_energy", 0.56)
	_cache["godray"] = m
	return m


static func get_water_material() -> ShaderMaterial:
	if _cache.has("water"):
		return _cache["water"] as ShaderMaterial
	var m := ShaderMaterial.new()
	m.shader = _shader("cavern_water")
	_cache["water"] = m
	return m


static func apply_materials_to_node(node: Node, water_y: float, oculus_world: Vector3, crystal_var: int = 0) -> void:
	if node == null:
		return
	var mis := node.find_children("*", "MeshInstance3D", true, false)
	if node is MeshInstance3D:
		mis.append(node)
	for child in mis:
		var mi := child as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for s in range(mi.mesh.get_surface_count()):
			var orig := mi.get_active_material(s)
			var mname := orig.resource_name if orig != null else ""
			var rep: Material = null
			match mname:
				"MAT_CAV_CaveFloor":
					rep = get_stone_moss_material(true, water_y, oculus_world)
				"MAT_CAV_Stone", "MAT_CAV_CaveRock":
					rep = get_stone_moss_material(false, water_y, oculus_world)
				"MAT_CAV_SandstoneCliff":
					rep = get_sandstone_cliff_material(false)
				"MAT_CAV_PortalStone":
					rep = get_sandstone_cliff_material(true)
				"MAT_CAV_PortalFacade":
					rep = get_portal_facade_material()
				"MAT_CAV_TrimRune":
					rep = get_trim_rune_material()
				"MAT_CAV_AstrolabeBronze":
					rep = get_astrolabe_material(false)
				"MAT_CAV_CyanGlow":
					rep = get_astrolabe_material(true)
				"MAT_CAV_Crystal":
					rep = get_crystal_material(crystal_var)
				"MAT_CAV_Moss":
					rep = get_moss_material()
			if rep != null:
				mi.set_surface_override_material(s, rep)
