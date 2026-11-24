class_name ExploreBiomeMaterials
extends RefCounted
## Builds normalized 1024x1024 Texture2DArray layers for the 7 Explore biomes + road + cliff, and caches EXP_* PBR materials.

const TEX_SIZE := 1024
const AAA_ROOT := "res://assets/textures/pbr_aaa"
const PBR_ROOT := "res://assets/textures/pbr"
const BR_TEX := "res://assets/ENV_ExploreBR/textures"

# Layers 0..6 = 7 biomes, 7 = road, 8 = triplanar cliff
const LAYER_SPECS := [
	{"id": "desert_coast", "diff": AAA_ROOT + "/Ground054/Ground054_2K-JPG_Color.jpg", "nor": AAA_ROOT + "/Ground054/Ground054_2K-JPG_NormalGL.jpg", "rgh": AAA_ROOT + "/Ground054/Ground054_2K-JPG_Roughness.jpg"},
	{"id": "sand_dunes_pyramid", "diff": PBR_ROOT + "/large_sandstone_blocks_01/large_sandstone_blocks_01_Diffuse.jpg", "nor": PBR_ROOT + "/large_sandstone_blocks_01/large_sandstone_blocks_01_nor_gl.jpg", "rgh": PBR_ROOT + "/large_sandstone_blocks_01/large_sandstone_blocks_01_Rough.jpg"},
	{"id": "cryo_glacier", "diff": AAA_ROOT + "/Snow014/Snow014_2K-JPG_Color.jpg", "nor": AAA_ROOT + "/Snow014/Snow014_2K-JPG_NormalGL.jpg", "rgh": AAA_ROOT + "/Snow014/Snow014_2K-JPG_Roughness.jpg"},
	{"id": "volcanic_caldera", "diff": AAA_ROOT + "/Rock061/Rock061_2K-JPG_Color.jpg", "nor": AAA_ROOT + "/Rock061/Rock061_2K-JPG_NormalGL.jpg", "rgh": AAA_ROOT + "/Rock061/Rock061_2K-JPG_Roughness.jpg"},
	{"id": "mothership_wreck", "diff": AAA_ROOT + "/CorrugatedSteel009/CorrugatedSteel009_1K-JPG_Color.jpg", "nor": AAA_ROOT + "/CorrugatedSteel009/CorrugatedSteel009_1K-JPG_NormalGL.jpg", "rgh": AAA_ROOT + "/CorrugatedSteel009/CorrugatedSteel009_1K-JPG_Roughness.jpg"},
	{"id": "forest_wasteland", "diff": AAA_ROOT + "/Grass004/Grass004_1K-JPG_Color.jpg", "nor": AAA_ROOT + "/Grass004/Grass004_1K-JPG_NormalGL.jpg", "rgh": AAA_ROOT + "/Grass004/Grass004_1K-JPG_Roughness.jpg"},
	{"id": "ruined_concrete_sprawl", "diff": AAA_ROOT + "/Concrete034/Concrete034_1K-JPG_Color.jpg", "nor": AAA_ROOT + "/Concrete034/Concrete034_1K-JPG_NormalGL.jpg", "rgh": AAA_ROOT + "/Concrete034/Concrete034_1K-JPG_Roughness.jpg"},
	{"id": "road", "diff": BR_TEX + "/br_road_diff.jpg", "nor": BR_TEX + "/br_road_nor.jpg", "rgh": BR_TEX + "/br_road_rough.jpg"},
	{"id": "cliff", "diff": AAA_ROOT + "/Rock064/Rock064_2K-JPG_Color.jpg", "nor": AAA_ROOT + "/Rock064/Rock064_2K-JPG_NormalGL.jpg", "rgh": AAA_ROOT + "/Rock064/Rock064_2K-JPG_Roughness.jpg"},
]

static var _albedo_arr: Texture2DArray
static var _normal_arr: Texture2DArray
static var _rough_arr: Texture2DArray
static var _prop_mats: Dictionary = {}
static var _tex_cache: Dictionary = {}


static func ensure_terrain_arrays() -> void:
	if _albedo_arr != null and _normal_arr != null and _rough_arr != null:
		return
	var diff_imgs: Array[Image] = []
	var norm_imgs: Array[Image] = []
	var rgh_imgs: Array[Image] = []
	for spec in LAYER_SPECS:
		diff_imgs.append(_prepare_image(str(spec["diff"]), Image.FORMAT_RGBA8, Color(0.55, 0.52, 0.48, 1.0)))
		norm_imgs.append(_prepare_image(str(spec["nor"]), Image.FORMAT_RGBA8, Color(0.5, 0.5, 1.0, 1.0)))
		rgh_imgs.append(_prepare_image(str(spec["rgh"]), Image.FORMAT_R8, Color(0.75, 0.75, 0.75, 1.0)))
	_albedo_arr = Texture2DArray.new()
	_albedo_arr.create_from_images(diff_imgs)
	_normal_arr = Texture2DArray.new()
	_normal_arr.create_from_images(norm_imgs)
	_rough_arr = Texture2DArray.new()
	_rough_arr.create_from_images(rgh_imgs)


static func get_texture_array_stats() -> Dictionary:
	ensure_terrain_arrays()
	return {
		"layers": _albedo_arr.get_layers(),
		"width": _albedo_arr.get_width(),
		"height": _albedo_arr.get_height(),
		"has_mipmaps": _albedo_arr.has_mipmaps(),
		"normal_layers": _normal_arr.get_layers(),
		"rough_layers": _rough_arr.get_layers(),
	}


static func create_terrain_material(sea_level_m: float) -> ShaderMaterial:
	ensure_terrain_arrays()
	var sh := load("res://shaders/explore_terrain_splat.gdshader") as Shader
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("sea_level_m", sea_level_m)
	mat.set_shader_parameter("tex_albedo_arr", _albedo_arr)
	mat.set_shader_parameter("tex_normal_arr", _normal_arr)
	mat.set_shader_parameter("tex_rough_arr", _rough_arr)
	var rip_n := _load_tex("res://assets/ENV_AncientCavern/textures/sand_ripples_normal.png")
	var rip_r := _load_tex("res://assets/ENV_AncientCavern/textures/sand_ripples_rough.png")
	if rip_n != null: mat.set_shader_parameter("sand_ripples_normal", rip_n)
	if rip_r != null: mat.set_shader_parameter("sand_ripples_rough", rip_r)
	return mat


static func _prepare_image(path: String, target_fmt: int, fallback: Color) -> Image:
	var img: Image = null
	if ResourceLoader.exists(path):
		var tex := load(path) as Texture2D
		if tex != null:
			img = tex.get_image()
	if img == null or img.is_empty():
		var abs_p := ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(abs_p):
			var raw := Image.new()
			if raw.load(abs_p) == OK and not raw.is_empty():
				img = raw
	if img == null or img.is_empty():
		img = Image.create(TEX_SIZE, TEX_SIZE, false, target_fmt)
		img.fill(fallback)
	else:
		img = img.duplicate() as Image
		if img.is_compressed():
			img.decompress()
		if img.get_format() != target_fmt:
			img.convert(target_fmt)
		if img.get_width() != TEX_SIZE or img.get_height() != TEX_SIZE:
			img.resize(TEX_SIZE, TEX_SIZE, Image.INTERPOLATE_BILINEAR)
	if not img.has_mipmaps():
		img.generate_mipmaps()
	return img


static func get_prop_material(mat_name: String) -> Material:
	if _prop_mats.has(mat_name):
		return _prop_mats[mat_name] as Material
	var mat := _build_prop_material(mat_name)
	if mat != null:
		_prop_mats[mat_name] = mat
	return mat


static func _build_prop_material(n: String) -> Material:
	match n:
		"MAT_EXP_Bark":
			return _pbr_aaa("Bark012", "1K-JPG", Color(0.88, 0.78, 0.68), 0.0, 0.90, 1.3, 0.45, true)
		"MAT_EXP_FoliagePalm":
			var pm := _pbr_aaa("Grass004", "1K-JPG", Color(0.75, 0.95, 0.55), 0.0, 0.70, 0.9, 0.50, true)
			pm.cull_mode = BaseMaterial3D.CULL_DISABLED
			return pm
		"MAT_EXP_FoliageGrass":
			return _pbr_aaa("Grass004", "1K-JPG", Color(0.72, 0.90, 0.62), 0.0, 0.78, 1.0, 0.55, true)
		"MAT_EXP_FoliagePine":
			return _pbr_aaa("Grass004", "1K-JPG", Color(0.42, 0.66, 0.44), 0.0, 0.80, 1.0, 0.50, true)
		"MAT_EXP_Sandstone":
			return _pbr_aaa("Bricks106A", "1K-JPG", Color(0.95, 0.82, 0.60), 0.02, 0.86, 1.35, 0.25, true)
		"MAT_EXP_Snow":
			return _pbr_aaa("Snow014", "2K-JPG", Color(0.96, 0.99, 1.0), 0.02, 0.74, 1.15, 0.35, true)
		"MAT_EXP_Ice":
			return _pbr_aaa("Ice003", "1K-JPG", Color(0.48, 0.85, 1.0), 0.08, 0.22, 1.30, 0.32, false, Color(0.10, 0.38, 0.58), 0.38)
		"MAT_EXP_Basalt", "MAT_EXP_RockDark":
			return _pbr_aaa("Rock064", "2K-JPG", Color(0.46, 0.44, 0.46), 0.08, 0.68, 1.45, 0.36, true)
		"MAT_EXP_Steel":
			return _pbr_aaa("CorrugatedSteel009", "1K-JPG", Color(0.70, 0.78, 0.88), 0.84, 0.36, 1.25, 0.35, true)
		"MAT_EXP_DarkSteel":
			return _pbr_aaa("Metal064", "1K-JPG", Color(0.44, 0.48, 0.56), 0.88, 0.30, 1.20, 0.40, false)
		"MAT_EXP_Concrete":
			return _pbr_aaa("Concrete034", "1K-JPG", Color(0.84, 0.82, 0.78), 0.06, 0.82, 1.25, 0.28, false)
		"MAT_EXP_Gold":
			return _pbr_aaa("Metal064", "1K-JPG", Color(1.0, 0.80, 0.24), 0.94, 0.18, 0.55, 0.35, false, Color(1.0, 0.74, 0.18), 0.45)
		"MAT_EXP_CryoCrystal":
			return _emissive(Color(0.18, 0.94, 1.0), 3.2)
		"MAT_EXP_Magma":
			return _emissive(Color(1.0, 0.42, 0.06), 4.2)
		"MAT_EXP_CyanGlow":
			return _emissive(Color(0.16, 0.92, 1.0), 3.0)
		"MAT_EXP_AmberGlow":
			return _emissive(Color(1.0, 0.60, 0.14), 2.8)
		"MAT_EXP_PortalVoid":
			return _emissive(Color(0.03, 0.04, 0.07), 0.0)
	return null


static func _pbr_aaa(pack_id: String, tag: String, tint: Color, met: float, rgh: float, nrm_s: float, uv_s: float, has_ao: bool, em_col: Color = Color.BLACK, em_e: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint; m.metallic = met; m.roughness = rgh
	var base := "%s/%s/%s_%s" % [AAA_ROOT, pack_id, pack_id, tag]
	var d := _load_tex(base + "_Color.jpg")
	var n := _load_tex(base + "_NormalGL.jpg")
	var r := _load_tex(base + "_Roughness.jpg")
	var ao := _load_tex(base + "_AmbientOcclusion.jpg") if has_ao else null
	if d != null: m.albedo_texture = d
	if n != null: m.normal_enabled = true; m.normal_texture = n; m.normal_scale = nrm_s
	if r != null: m.roughness_texture = r
	if ao != null: m.ao_enabled = true; m.ao_texture = ao; m.ao_light_affect = 0.5
	m.uv1_triplanar = true; m.uv1_world_triplanar = false; m.uv1_scale = Vector3(uv_s, uv_s, uv_s)
	if em_e > 0.0:
		m.emission_enabled = true; m.emission = em_col; m.emission_energy_multiplier = em_e
	return m


static func _emissive(col: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col; m.roughness = 0.16; m.metallic = 0.1
	if energy > 0.0:
		m.emission_enabled = true; m.emission = col; m.emission_energy_multiplier = energy
	return m


static func _load_tex(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path] as Texture2D
	if not ResourceLoader.exists(path):
		return null
	var t := load(path) as Texture2D
	_tex_cache[path] = t
	return t
