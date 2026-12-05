class_name LookDevApplier
extends RefCounted
## Applies MetaHumanGodot-derived MIT shaders (skin SSS, hair tint, eye clearcoat), ARKit expressions,
## and SpringBone presets onto any SK_Isabela model at runtime with Low-Quality fallback.

const StoreRef := preload("res://scripts/game/lookdev_profile_store.gd")
const SpringHelperRef := preload("res://scripts/game/character_spring_helper.gd")
const SettingsManagerRef := preload("res://scripts/game/settings_manager.gd")

const SKIN_SHADER := preload("res://shaders/isabela_skin_sss.gdshader")
const HAIR_SHADER := preload("res://shaders/isabela_hair_lookdev.gdshader")
const EYE_SHADER := preload("res://shaders/isabela_eye_lookdev.gdshader")

const META_BASE_TEX := "_lookdev_base_tex_cache"


static func apply_saved_profile(model: Node3D, graphics_quality: int = -1) -> void:
	if model == null:
		return
	var prof := StoreRef.load_profile()
	apply_profile(model, prof, graphics_quality)


static func apply_profile(model: Node3D, raw_profile: Dictionary, graphics_quality: int = -1) -> void:
	if model == null or not is_instance_valid(model):
		return
	var prof := StoreRef.sanitize_profile(raw_profile)
	var quality := graphics_quality if graphics_quality >= 0 else clampi(int(SettingsManagerRef.get_val("graphics_quality")), 0, 2)

	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var lname := mi.name.to_lower()
		var scount := mi.mesh.get_surface_count()
		for surf_idx in range(scount):
			var mat_name := _get_surface_material_name(mi, surf_idx).to_lower()
			if _is_body_surface(lname, mat_name):
				_apply_skin_surface(mi, surf_idx, prof, quality)
			elif _is_hair_surface(lname, mat_name):
				_apply_hair_surface(mi, surf_idx, mat_name, prof)
			elif _is_eye_surface(lname, mat_name):
				_apply_eye_surface(mi, surf_idx, prof)

		if mi.get_blend_shape_count() > 0 and ("body" in lname):
			_apply_arkit_overrides(mi, prof.get("arkit_overrides", {}))

	SpringHelperRef.setup_spring_bones(model, str(prof.get("spring_preset", "natural")))


static func apply_to_active_players(tree: SceneTree, profile: Dictionary = {}) -> void:
	if tree == null:
		return
	var prof := StoreRef.load_profile() if profile.is_empty() else StoreRef.sanitize_profile(profile)
	var q := clampi(int(SettingsManagerRef.get_val("graphics_quality")), 0, 2)
	for p in tree.get_nodes_in_group("player"):
		var model := (p as Node).get_node_or_null("VisualRoot/SK_Isabela") as Node3D
		if model != null:
			apply_profile(model, prof, q)


static func _apply_skin_surface(mi: MeshInstance3D, surf_idx: int, prof: Dictionary, quality: int) -> void:
	var cache := _ensure_base_textures(mi, surf_idx)
	var tint := StoreRef.rgb_to_color(prof.get("skin_tint"), Color.WHITE)
	var exposure := float(prof.get("skin_exposure", 1.0))

	if quality <= 0:
		var std := _get_or_make_std_override(mi, surf_idx, cache)
		std.albedo_color = Color(tint.r * exposure, tint.g * exposure, tint.b * exposure, 1.0)
		std.roughness = float(prof.get("skin_roughness", 0.62))
		std.metallic_specular = float(prof.get("skin_specular", 0.42))
		mi.set_surface_override_material(surf_idx, std)
		return

	var smat := mi.get_surface_override_material(surf_idx) as ShaderMaterial
	if smat == null or smat.shader != SKIN_SHADER:
		smat = ShaderMaterial.new()
		smat.shader = SKIN_SHADER
		if cache.get("albedo") != null:
			smat.set_shader_parameter("texture_albedo", cache["albedo"])
		var orm_tex: Texture2D = cache.get("orm")
		smat.set_shader_parameter("has_orm_texture", orm_tex != null)
		if orm_tex != null:
			smat.set_shader_parameter("texture_orm", orm_tex)
		var norm_tex: Texture2D = cache.get("normal")
		smat.set_shader_parameter("has_normal_texture", norm_tex != null)
		if norm_tex != null:
			smat.set_shader_parameter("texture_normal", norm_tex)
		smat.set_shader_parameter("invert_normal_y", false)
		mi.set_surface_override_material(surf_idx, smat)

	smat.set_shader_parameter("albedo", tint)
	smat.set_shader_parameter("skin_exposure", exposure)
	smat.set_shader_parameter("subsurface_scattering_strength", float(prof.get("sss_strength", 0.32)))
	smat.set_shader_parameter("skin_smoothness", float(prof.get("skin_smoothness", 1.8)))
	smat.set_shader_parameter("skin_fallof_smoothness", float(prof.get("skin_falloff", 1.05)))
	smat.set_shader_parameter("roughness", float(prof.get("skin_roughness", 0.62)))
	smat.set_shader_parameter("specular", float(prof.get("skin_specular", 0.42)))
	smat.set_shader_parameter("normal_strength", float(prof.get("skin_normal_strength", 1.0)))
	smat.set_shader_parameter("ao_strength", float(prof.get("skin_ao_strength", 0.55)))
	smat.set_shader_parameter("double_specularity", bool(prof.get("double_specularity", true)))
	smat.set_shader_parameter("tinted_shadow_penumbra", bool(prof.get("tinted_shadow_penumbra", true)))
	smat.set_shader_parameter("use_subsurface_scattering", quality >= 1)


static func _apply_hair_surface(mi: MeshInstance3D, surf_idx: int, mat_name: String, prof: Dictionary) -> void:
	var cache := _ensure_base_textures(mi, surf_idx)
	var hcol := StoreRef.rgb_to_color(prof.get("hair_color"), Color(0.85, 0.30, 0.10))
	var strength := float(prof.get("hair_tint_strength", 0.0))

	if "scalp" in mat_name or cache.get("albedo") == null:
		var std := _get_or_make_std_override(mi, surf_idx, cache)
		var orig_col: Color = cache.get("base_color", Color(0.5, 0.2, 0.1))
		std.albedo_color = orig_col.lerp(hcol * 0.65, strength)
		std.roughness = float(prof.get("hair_roughness", 0.55))
		mi.set_surface_override_material(surf_idx, std)
		return

	var smat := mi.get_surface_override_material(surf_idx) as ShaderMaterial
	if smat == null or smat.shader != HAIR_SHADER:
		smat = ShaderMaterial.new()
		smat.shader = HAIR_SHADER
		smat.set_shader_parameter("texture_albedo", cache["albedo"])
		var orm_tex: Texture2D = cache.get("orm")
		smat.set_shader_parameter("has_orm_texture", orm_tex != null)
		if orm_tex != null:
			smat.set_shader_parameter("texture_orm", orm_tex)
		var norm_tex: Texture2D = cache.get("normal")
		smat.set_shader_parameter("has_normal_texture", norm_tex != null)
		if norm_tex != null:
			smat.set_shader_parameter("texture_normal", norm_tex)
		mi.set_surface_override_material(surf_idx, smat)

	smat.set_shader_parameter("hair_color", hcol)
	smat.set_shader_parameter("hair_tint_strength", strength)
	smat.set_shader_parameter("root_darkening", float(prof.get("hair_root_darkening", 0.35)))
	smat.set_shader_parameter("roughness_val", float(prof.get("hair_roughness", 0.55)))
	smat.set_shader_parameter("specular_val", float(prof.get("hair_specular", 0.32)))


static func _apply_eye_surface(mi: MeshInstance3D, surf_idx: int, prof: Dictionary) -> void:
	var cache := _ensure_base_textures(mi, surf_idx)
	if cache.get("albedo") == null:
		return
	var smat := mi.get_surface_override_material(surf_idx) as ShaderMaterial
	if smat == null or smat.shader != EYE_SHADER:
		smat = ShaderMaterial.new()
		smat.shader = EYE_SHADER
		smat.set_shader_parameter("texture_albedo", cache["albedo"])
		mi.set_surface_override_material(surf_idx, smat)

	smat.set_shader_parameter("iris_color", StoreRef.rgb_to_color(prof.get("eye_iris_color"), Color(0.22, 0.55, 0.85)))
	smat.set_shader_parameter("iris_tint_strength", float(prof.get("eye_tint_strength", 0.0)))
	smat.set_shader_parameter("sclera_brightness", float(prof.get("eye_sclera_brightness", 0.96)))
	smat.set_shader_parameter("limbal_amount", float(prof.get("eye_limbal_amount", 0.35)))
	smat.set_shader_parameter("lid_shadow", float(prof.get("eye_lid_shadow", 0.25)))
	smat.set_shader_parameter("clearcoat_val", float(prof.get("eye_clearcoat", 0.90)))


static func _apply_arkit_overrides(mi: MeshInstance3D, overrides: Variant) -> void:
	var dict: Dictionary = overrides if overrides is Dictionary else {}
	for item in StoreRef.EDITABLE_ARKIT:
		var bname := str(item["name"])
		var idx := mi.find_blend_shape_by_name(bname)
		if idx >= 0:
			mi.set_blend_shape_value(idx, clampf(float(dict.get(bname, 0.0)), 0.0, 1.0))


static func _ensure_base_textures(mi: MeshInstance3D, surf_idx: int) -> Dictionary:
	var all_cache: Dictionary = mi.get_meta(META_BASE_TEX, {})
	if all_cache.has(surf_idx):
		return all_cache[surf_idx]
	var entry := {"albedo": null, "orm": null, "normal": null, "base_color": Color.WHITE, "orig_mat": null}
	var mat := mi.mesh.surface_get_material(surf_idx)
	if mat == null:
		mat = mi.get_active_material(surf_idx)
	entry["orig_mat"] = mat
	if mat is BaseMaterial3D:
		var bm := mat as BaseMaterial3D
		entry["albedo"] = bm.albedo_texture
		entry["orm"] = bm.roughness_texture if bm.roughness_texture != null else bm.orm_texture
		entry["normal"] = bm.normal_texture
		entry["base_color"] = bm.albedo_color
	all_cache[surf_idx] = entry
	mi.set_meta(META_BASE_TEX, all_cache)
	return entry


static func _get_or_make_std_override(mi: MeshInstance3D, surf_idx: int, cache: Dictionary) -> StandardMaterial3D:
	var cur := mi.get_surface_override_material(surf_idx)
	if cur is StandardMaterial3D:
		return cur as StandardMaterial3D
	var orig = cache.get("orig_mat")
	if orig is StandardMaterial3D:
		return (orig as StandardMaterial3D).duplicate() as StandardMaterial3D
	var s := StandardMaterial3D.new()
	s.albedo_texture = cache.get("albedo")
	s.roughness_texture = cache.get("orm")
	s.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	s.normal_enabled = cache.get("normal") != null
	s.normal_texture = cache.get("normal")
	return s


static func _get_surface_material_name(mi: MeshInstance3D, surf_idx: int) -> String:
	var m := mi.mesh.surface_get_material(surf_idx)
	return m.resource_name if m != null else ""


static func _is_body_surface(lname: String, mat_name: String) -> bool:
	if "leeloo_legs" in lname or "nomad_" in lname or "top" in lname or "lingerie" in lname:
		return false
	return "m_isabela_body" in mat_name or (lname == "sk_isabela_body")


static func _is_hair_surface(lname: String, mat_name: String) -> bool:
	return "hair" in mat_name or "hair" in lname


static func _is_eye_surface(lname: String, mat_name: String) -> bool:
	return ("eye" in mat_name and not "lash" in mat_name) or ("eyes" in lname and not "lash" in lname)
