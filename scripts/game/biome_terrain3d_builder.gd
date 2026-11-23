class_name BiomeTerrain3DBuilder
extends RefCounted
## Builds cached Terrain3D v1.1.0 multi-biome landscapes with auto-slope PBR, dual-scaling, and AO packing.

const TEX_DIR := "res://assets/textures/terrain3d"
const MAP_RES := 256
const VERTEX_SPACING := 2.0

static var _height_cache: Dictionary = {}
static var _tex_asset_cache: Dictionary = {}


static func is_available() -> bool:
	return ClassDB.class_exists("Terrain3D")


static func build_terrain(parent: Node3D, biome_id: String) -> Node:
	if parent == null or not is_available():
		return null
	var spec: Dictionary = _get_biome_spec(biome_id)
	if spec.is_empty():
		return null

	var terrain: Node = ClassDB.instantiate("Terrain3D")
	terrain.name = "BiomeTerrain3D_" + biome_id
	terrain.set("free_editor_textures", false)
	terrain.set("region_size", 256)
	terrain.set("vertex_spacing", VERTEX_SPACING)
	terrain.set("mesh_lods", 5)
	terrain.set("mesh_size", 48)
	terrain.set("tessellation_level", 0)
	terrain.set("collision_mode", 0)
	terrain.set("cast_shadows", 1)
	parent.add_child(terrain)
	var col_obj: Object = terrain.get("collision")
	if col_obj != null:
		col_obj.set("mode", 0)
	var vp := parent.get_viewport()
	var cam := vp.get_camera_3d() if vp != null else null
	if cam != null:
		terrain.call("set_camera", cam)
	elif DisplayServer.get_name() == "headless":
		terrain.set("clipmap_target", parent)

	var mat: Object = terrain.get("material")
	if mat != null:
		mat.set("world_background", 0)
		mat.set("auto_shader_enabled", true)
		mat.set("dual_scaling_enabled", true)
		mat.set("macro_variation_enabled", true)
		mat.set("projection_enabled", true)
		mat.set("output_ambient_occlusion", true)
		mat.call("set_shader_param", "auto_base_texture", 0)
		mat.call("set_shader_param", "auto_overlay_texture", 1)
		mat.call("set_shader_param", "auto_slope", float(spec["slope"]))
		mat.call("set_shader_param", "auto_height_reduction", 0.16)
		mat.call("set_shader_param", "blend_sharpness", 0.86)
		mat.call("set_shader_param", "dual_scale_texture", 0)
		mat.call("set_shader_param", "dual_scale_factor", 4.5)
		mat.call("set_shader_param", "dual_scale_reduction", 0.28)

	var assets: Object = terrain.get("assets")
	if assets != null:
		assets.call("set_texture_asset", 0, _get_texture_asset(str(spec["base_tex"]), spec["base_tint"] as Color, float(spec["base_uv"]), 0))
		assets.call("set_texture_asset", 1, _get_texture_asset(str(spec["cliff_tex"]), spec["cliff_tint"] as Color, float(spec["cliff_uv"]), 1))

	var h_img: Image = _get_or_build_heightmap(biome_id)
	var data: Object = terrain.get("data")
	if data != null and h_img != null:
		var half_m: float = float(MAP_RES) * VERTEX_SPACING * 0.5
		data.call("import_images", [h_img, null, null], Vector3(-half_m, 0.0, -half_m), 0.0, 1.0)
	return terrain


static func _get_texture_asset(tex_id: String, tint: Color, uv_sc: float, slot_id: int) -> Resource:
	var key := "%s_%d" % [tex_id, slot_id]
	if _tex_asset_cache.has(key):
		return _tex_asset_cache[key] as Resource
	var ta: Resource = ClassDB.instantiate("Terrain3DTextureAsset")
	ta.set("id", slot_id)
	ta.set("name", tex_id)
	ta.set("albedo_color", tint)
	ta.set("uv_scale", uv_sc)
	ta.set("normal_depth", 1.25)
	ta.set("ao_strength", 0.65)
	ta.set("displacement_scale", 0.12)
	var ah_path := "%s/%s_albedo_height.png" % [TEX_DIR, tex_id]
	var nr_path := "%s/%s_normal_rough.png" % [TEX_DIR, tex_id]
	if ResourceLoader.exists(ah_path):
		ta.set("albedo_texture", load(ah_path) as Texture2D)
	if ResourceLoader.exists(nr_path):
		ta.set("normal_texture", load(nr_path) as Texture2D)
	_tex_asset_cache[key] = ta
	return ta


static func _get_biome_spec(biome_id: String) -> Dictionary:
	match biome_id:
		"desert_coast":
			return {
				"base_tex": "Ground054", "base_tint": Color(0.32, 0.42, 0.48), "base_uv": 0.14,
				"cliff_tex": "Rock061", "cliff_tint": Color(0.86, 0.80, 0.72), "cliff_uv": 0.10,
				"slope": 7.5,
			}
		"sand_dunes_pyramid":
			return {
				"base_tex": "Ground054", "base_tint": Color(1.10, 0.94, 0.74), "base_uv": 0.12,
				"cliff_tex": "Rock061", "cliff_tint": Color(1.04, 0.88, 0.70), "cliff_uv": 0.09,
				"slope": 3.4,
			}
		"cryo_glacier":
			return {
				"base_tex": "Snow014", "base_tint": Color(0.95, 0.98, 1.0), "base_uv": 0.14,
				"cliff_tex": "Rock064", "cliff_tint": Color(0.75, 0.82, 0.90), "cliff_uv": 0.08,
				"slope": 2.8,
			}
		"volcanic_caldera":
			return {
				"base_tex": "Rock064", "base_tint": Color(0.58, 0.48, 0.46), "base_uv": 0.12,
				"cliff_tex": "Lava004", "cliff_tint": Color(0.95, 0.75, 0.65), "cliff_uv": 0.11,
				"slope": 3.2,
			}
		_:
			return {}


static func _get_or_build_heightmap(biome_id: String) -> Image:
	if _height_cache.has(biome_id):
		return _height_cache[biome_id] as Image

	var macro := FastNoiseLite.new()
	macro.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	macro.fractal_type = FastNoiseLite.FRACTAL_RIDGED if biome_id in ["cryo_glacier", "volcanic_caldera"] else FastNoiseLite.FRACTAL_FBM
	macro.fractal_octaves = 4
	macro.frequency = 0.011
	macro.seed = biome_id.hash()

	var detail := FastNoiseLite.new()
	detail.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	detail.fractal_octaves = 3
	detail.frequency = 0.038
	detail.seed = biome_id.hash() + 97

	var img := Image.create(MAP_RES, MAP_RES, false, Image.FORMAT_RF)
	var half_m: float = float(MAP_RES) * VERTEX_SPACING * 0.5
	for iz in range(MAP_RES):
		var wz := float(iz) * VERTEX_SPACING - half_m
		for ix in range(MAP_RES):
			var wx := float(ix) * VERTEX_SPACING - half_m
			var h := _eval_biome_height(biome_id, wx, wz, macro, detail)
			img.set_pixel(ix, iz, Color(h, 0.0, 0.0, 1.0))

	_height_cache[biome_id] = img
	return img


static func _eval_biome_height(biome_id: String, wx: float, wz: float, macro: FastNoiseLite, detail: FastNoiseLite) -> float:
	var r := sqrt(wx * wx + wz * wz)
	var n1 := macro.get_noise_2d(wx, wz) * 0.5 + 0.5
	var n2 := detail.get_noise_2d(wx, wz) * 0.5 + 0.5

	match biome_id:
		"desert_coast":
			var basin := -0.10 - 0.14 * _smooth(4.0, 34.0, r) + (n2 - 0.5) * 0.05
			var rim := _smooth(38.0, 74.0, r)
			var dune_ridge := absf(sin(wx * 0.045 + wz * 0.03 + n1 * 2.2)) * 12.0 + n1 * 9.0
			var front_clear := _smooth(24.0, 62.0, absf(wx)) if wz < -20.0 else 1.0
			return lerpf(basin, dune_ridge * (0.45 + 0.55 * front_clear), rim)
		"sand_dunes_pyramid":
			if r <= 42.0:
				return -0.22
			var rim := _smooth(43.0, 82.0, r)
			var erg := (1.0 - absf(sin(wx * 0.04 + wz * 0.025 + n1 * 2.4))) * 16.0 + n1 * 12.0 + n2 * 2.0
			var pyramid_vista := _smooth(34.0, 78.0, absf(wx)) if wz < -36.0 else 1.0
			return lerpf(-0.22, erg * (0.28 + 0.72 * pyramid_vista), rim)
		"cryo_glacier":
			if r <= 35.0:
				return -0.22
			var rim := _smooth(36.0, 72.0, r)
			var peak := pow(n1, 1.45) * 34.0 + n2 * 5.0
			var aurora_vista := _smooth(26.0, 65.0, absf(wx)) if wz < -36.0 else 1.0
			return lerpf(-0.22, peak * (0.30 + 0.70 * aurora_vista), rim)
		"volcanic_caldera":
			if r <= 50.0:
				return -1.80
			var rim := _smooth(52.0, 88.0, r)
			var caldera := pow(n1, 1.3) * 30.0 + n2 * 6.0
			var volcano_vista := _smooth(32.0, 76.0, Vector2(wx - 16.0, 0.0).length()) if wz < -42.0 else 1.0
			return lerpf(-1.80, caldera * (0.20 + 0.80 * volcano_vista), rim)
		_:
			return 0.0


static func _smooth(edge0: float, edge1: float, x: float) -> float:
	var t := clampf((x - edge0) / maxf(0.0001, edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)
