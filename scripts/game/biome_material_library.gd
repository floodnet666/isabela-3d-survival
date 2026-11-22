class_name BiomeMaterialLibrary
extends RefCounted
## Caches photorealistic AmbientCG/PolyHaven PBR StandardMaterial3D & GLSL ShaderMaterial overrides.

const PBR_ROOT := "res://assets/textures/pbr"
const AAA_ROOT := "res://assets/textures/pbr_aaa"
const SHD_ROOT := "res://shaders"

static var _mat_cache: Dictionary = {}
static var _tex_cache: Dictionary = {}


static func apply_to_node(root: Node) -> void:
	if root == null:
		return
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi != null and mi.mesh != null:
			apply_to_mesh(mi.mesh)


static func apply_to_mesh(mesh: Mesh) -> void:
	if mesh == null:
		return
	for s in range(mesh.get_surface_count()):
		var src := mesh.surface_get_material(s)
		if src == null or src.resource_name.is_empty():
			continue
		var rep := get_material(src.resource_name)
		if rep != null:
			mesh.surface_set_material(s, rep)


static func get_material(mat_name: String) -> Material:
	if _mat_cache.has(mat_name):
		return _mat_cache[mat_name] as Material
	var mat := _build_material(mat_name)
	if mat != null:
		_mat_cache[mat_name] = mat
	return mat


static func _tex(pack: String, map_kind: String) -> Texture2D:
	var path := "%s/%s/%s_%s.jpg" % [PBR_ROOT, pack, pack, map_kind]
	return _load_tex_cached(path)


static func _tex_aaa(pack_id: String, tag: String, map_kind: String) -> Texture2D:
	var path := "%s/%s/%s_%s_%s.jpg" % [AAA_ROOT, pack_id, pack_id, tag, map_kind]
	return _load_tex_cached(path)


static func _load_tex_cached(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path] as Texture2D
	if not ResourceLoader.exists(path):
		return null
	var t := load(path) as Texture2D
	_tex_cache[path] = t
	return t


static func _pbr(pack: String, tint: Color, met: float, rgh: float, nrm_s: float, uv_s: float, em_col: Color = Color.BLACK, em_e: float = 0.0) -> StandardMaterial3D:
	return _make_std_pbr(_tex(pack, "Diffuse"), _tex(pack, "nor_gl"), _tex(pack, "Rough"), null, null, tint, met, rgh, nrm_s, uv_s, em_col, em_e)


static func _pbr_aaa(pack_id: String, tag: String, tint: Color, met: float, rgh: float, nrm_s: float, uv_s: float, has_ao: bool = true, has_met: bool = false, em_col: Color = Color.BLACK, em_e: float = 0.0) -> StandardMaterial3D:
	var ao := _tex_aaa(pack_id, tag, "AmbientOcclusion") if has_ao else null
	var met_t := _tex_aaa(pack_id, tag, "Metalness") if has_met else null
	return _make_std_pbr(_tex_aaa(pack_id, tag, "Color"), _tex_aaa(pack_id, tag, "NormalGL"), _tex_aaa(pack_id, tag, "Roughness"), ao, met_t, tint, met, rgh, nrm_s, uv_s, em_col, em_e)


static func _make_std_pbr(dif: Texture2D, nrm: Texture2D, rgt: Texture2D, ao_t: Texture2D, met_t: Texture2D, tint: Color, met: float, rgh: float, nrm_s: float, uv_s: float, em_col: Color, em_e: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.metallic = met
	m.roughness = rgh
	if dif != null: m.albedo_texture = dif
	if nrm != null: m.normal_enabled = true; m.normal_texture = nrm; m.normal_scale = nrm_s
	if rgt != null: m.roughness_texture = rgt
	if ao_t != null: m.ao_enabled = true; m.ao_texture = ao_t; m.ao_light_affect = 0.55
	if met_t != null: m.metallic_texture = met_t
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(uv_s, uv_s, uv_s)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if em_e > 0.0:
		m.emission_enabled = true; m.emission = em_col; m.emission_energy_multiplier = em_e
	return m


static func _emissive(col: Color, energy: float, rgh: float = 0.14, met: float = 0.1) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col; m.roughness = rgh; m.metallic = met
	m.emission_enabled = true; m.emission = col; m.emission_energy_multiplier = energy
	return m


static func _shader(shd_name: String, params: Dictionary) -> ShaderMaterial:
	var path := "%s/%s.gdshader" % [SHD_ROOT, shd_name]
	if not ResourceLoader.exists(path):
		return null
	var shd := load(path) as Shader
	if shd == null:
		return null
	var sm := ShaderMaterial.new()
	sm.shader = shd
	for k in params.keys():
		sm.set_shader_parameter(str(k), params[k])
	return sm


static func _build_material(n: String) -> Material:
	match n:
		"MAT_CoastArmor":
			return _pbr_aaa("Metal064", "1K-JPG", Color(0.54, 0.60, 0.68), 0.85, 0.36, 1.25, 0.55, false, true)
		"MAT_CoastDarkSteel":
			return _pbr_aaa("CorrugatedSteel009", "1K-JPG", Color(0.36, 0.40, 0.46), 0.88, 0.34, 1.20, 0.55, true, true)
		"MAT_CoastBasalt":
			return _pbr_aaa("Rock064", "2K-JPG", Color(0.34, 0.36, 0.40), 0.08, 0.24, 1.45, 0.48, true, false)
		"MAT_CoastCyan":
			return _emissive(Color(0.14, 0.90, 1.0), 3.6)
		"MAT_CoastAmber":
			return _emissive(Color(1.0, 0.56, 0.14), 3.2)

		"MAT_SandFloor":
			return _shader("biome_sand_floor", {
				"sand_albedo": _tex_aaa("Ground054", "2K-JPG", "Color"),
				"sand_normal": _tex_aaa("Ground054", "2K-JPG", "NormalGL"),
				"sand_rough": _tex_aaa("Ground054", "2K-JPG", "Roughness"),
				"stone_albedo": _tex_aaa("Bricks106A", "1K-JPG", "Color"),
				"stone_normal": _tex_aaa("Bricks106A", "1K-JPG", "NormalGL"),
				"stone_rough": _tex_aaa("Bricks106A", "1K-JPG", "Roughness"),
			})
		"MAT_SandDunes":
			return _shader("biome_desert_dunes", {
				"sand_albedo": _tex_aaa("Ground054", "2K-JPG", "Color"),
				"sand_normal": _tex_aaa("Ground054", "2K-JPG", "NormalGL"),
				"sand_rough": _tex_aaa("Ground054", "2K-JPG", "Roughness"),
				"cliff_albedo": _tex_aaa("Rock061", "2K-JPG", "Color"),
				"cliff_normal": _tex_aaa("Rock061", "2K-JPG", "NormalGL"),
				"cliff_rough": _tex_aaa("Rock061", "2K-JPG", "Roughness"),
			})
		"MAT_SandstoneRuins":
			return _pbr_aaa("Rock061", "2K-JPG", Color(1.00, 0.86, 0.64), 0.03, 0.86, 1.45, 0.28, true, false)
		"MAT_SandstoneBlocks":
			return _pbr_aaa("Bricks106A", "1K-JPG", Color(0.98, 0.82, 0.58), 0.04, 0.84, 1.40, 0.34, true, false)
		"MAT_GoldCapstone":
			return _pbr_aaa("Metal064", "1K-JPG", Color(1.00, 0.78, 0.24), 0.96, 0.16, 0.55, 0.35, false, true, Color(1.0, 0.74, 0.18), 0.24)
		"MAT_DarkRelicMetal":
			return _pbr_aaa("CorrugatedSteel009", "1K-JPG", Color(0.34, 0.30, 0.26), 0.76, 0.42, 1.20, 0.45, true, true)
		"MAT_SciFiCyan":
			return _emissive(Color(0.20, 0.92, 1.0), 2.8)

		"MAT_MothershipDeck":
			return _shader("biome_mothership_deck", {
				"metal_albedo": _tex_aaa("Metal064", "1K-JPG", "Color"),
				"metal_normal": _tex_aaa("Metal064", "1K-JPG", "NormalGL"),
				"metal_rough": _tex_aaa("Metal064", "1K-JPG", "Roughness"),
				"deck_tint": Color(0.58, 0.66, 0.76),
				"conduit_energy": 2.8,
			})
		"MAT_DeckMetal":
			return _pbr_aaa("Metal064", "1K-JPG", Color(0.58, 0.64, 0.74), 0.86, 0.34, 1.35, 0.28, false, true)
		"MAT_HullArmor":
			return _pbr_aaa("CorrugatedSteel009", "1K-JPG", Color(0.68, 0.76, 0.86), 0.82, 0.38, 1.35, 0.34, true, true)
		"MAT_DarkTitanium":
			return _pbr_aaa("Metal064", "1K-JPG", Color(0.42, 0.48, 0.56), 0.88, 0.30, 1.25, 0.36, false, true)
		"MAT_ReactorCyan":
			return _emissive(Color(0.14, 0.88, 1.0), 2.4)
		"MAT_ReactorCore":
			return _emissive(Color(0.42, 0.94, 1.0), 3.8)
		"MAT_WarningAmber":
			return _emissive(Color(1.0, 0.48, 0.10), 2.4)
		"MAT_SpaceViewport":
			return _shader("biome_space_viewport", {})

		"MAT_IceFloor":
			return _shader("biome_ice_floor", {
				"snow_albedo": _tex_aaa("Snow014", "2K-JPG", "Color"),
				"snow_normal": _tex_aaa("Snow014", "2K-JPG", "NormalGL"),
				"snow_rough": _tex_aaa("Snow014", "2K-JPG", "Roughness"),
				"rock_normal": _tex_aaa("Rock064", "2K-JPG", "NormalGL"),
			})
		"MAT_GlacierMountain":
			return _shader("biome_glacier_mountain", {
				"snow_albedo": _tex_aaa("Snow014", "2K-JPG", "Color"),
				"snow_normal": _tex_aaa("Snow014", "2K-JPG", "NormalGL"),
				"snow_rough": _tex_aaa("Snow014", "2K-JPG", "Roughness"),
				"rock_albedo": _tex_aaa("Rock064", "2K-JPG", "Color"),
				"rock_normal": _tex_aaa("Rock064", "2K-JPG", "NormalGL"),
				"rock_rough": _tex_aaa("Rock064", "2K-JPG", "Roughness"),
			})
		"MAT_SnowRock":
			return _pbr_aaa("Snow014", "2K-JPG", Color(0.94, 0.98, 1.0), 0.02, 0.76, 1.25, 0.32, true, false)
		"MAT_DeepGlacierIce":
			return _pbr_aaa("Ice003", "1K-JPG", Color(0.42, 0.82, 0.98), 0.06, 0.22, 1.35, 0.30, false, false, Color(0.08, 0.34, 0.52), 0.42)
		"MAT_CryoCrystal":
			return _emissive(Color(0.16, 0.96, 1.0), 4.6, 0.08, 0.12)
		"MAT_Aurora":
			return _shader("biome_aurora", {})
		"MAT_OutpostSteel":
			return _pbr_aaa("CorrugatedSteel009", "1K-JPG", Color(0.45, 0.52, 0.62), 0.78, 0.44, 1.15, 0.24, true, true)

		"MAT_ObsidianFloor":
			return _shader("biome_obsidian_floor", {
				"rock_albedo": _tex_aaa("Rock064", "2K-JPG", "Color"),
				"rock_normal": _tex_aaa("Rock064", "2K-JPG", "NormalGL"),
				"rock_rough": _tex_aaa("Rock064", "2K-JPG", "Roughness"),
			})
		"MAT_LavaSea":
			return _shader("biome_lava_sea", {
				"crust_normal": _tex_aaa("Rock064", "2K-JPG", "NormalGL"),
				"crust_rough": _tex_aaa("Rock064", "2K-JPG", "Roughness"),
			})
		"MAT_VolcanoCone":
			return _shader("biome_volcano_cone", {
				"rock_albedo": _tex_aaa("Rock064", "2K-JPG", "Color"),
				"rock_normal": _tex_aaa("Rock064", "2K-JPG", "NormalGL"),
				"rock_rough": _tex_aaa("Rock064", "2K-JPG", "Roughness"),
				"volcano_center": Vector3(16.0, 0.0, -96.0),
				"summit_y": 58.0,
			})
		"MAT_ObsidianRock":
			return _pbr_aaa("Rock064", "2K-JPG", Color(0.32, 0.22, 0.20), 0.14, 0.50, 1.55, 0.36, true, false)
		"MAT_BasaltRock":
			return _pbr_aaa("Rock064", "2K-JPG", Color(0.42, 0.28, 0.24), 0.10, 0.64, 1.50, 0.32, true, false)
		"MAT_MagmaGlow":
			return _emissive(Color(1.0, 0.46, 0.06), 6.2, 0.18, 0.0)
	return null
