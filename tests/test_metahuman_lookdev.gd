extends SceneTree
## Headless TDD test suite for MetaHumanGodot (MIT) in-game Look-Dev integration on Isabela:
## - MIT shaders (skin SSS, hair tint, eye clearcoat) + THIRD_PARTY_NOTICES.md
## - JSON profile persistence & clamping (LookDevProfileStore)
## - Runtime material/ARKit/SpringBone application (LookDevApplier) + graphics_quality fallback
## - Studio 3D preview & Look-Dev tabs in SkinSelectorModalUI + PauseModalUI in-game trigger

const SkinHelperRef := preload("res://scripts/game/player_skin_helper.gd")
const BalanceDBRef := preload("res://scripts/game/balance_db.gd")
const SettingsManagerRef := preload("res://scripts/game/settings_manager.gd")

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run_all")


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("FAIL: " + msg)


func _run_all() -> void:
	_test_shaders_and_notices_exist()
	_test_profile_store_persistence_and_presets()
	_test_lookdev_applier_materials_arkit_and_quality_fallback()
	await _test_ui_modal_and_pause_ingame_hook()

	if _failures.is_empty():
		print("PASS: test_metahuman_lookdev (all assertions passed)")
		quit(0)
	else:
		print("FAIL: test_metahuman_lookdev (%d failures)" % _failures.size())
		for f in _failures:
			print("  - " + f)
		quit(1)


func _test_shaders_and_notices_exist() -> void:
	for p in [
		"res://shaders/isabela_skin_sss.gdshader",
		"res://shaders/isabela_hair_lookdev.gdshader",
		"res://shaders/isabela_eye_lookdev.gdshader",
		"res://THIRD_PARTY_NOTICES.md",
		"res://scripts/game/lookdev_profile_store.gd",
		"res://scripts/game/lookdev_applier.gd",
		"res://scripts/game/lookdev_preview_rig.gd",
		"res://scripts/game/lookdev_panel_builder.gd",
	]:
		_assert(FileAccess.file_exists(p), "Required MetaHuman Look-Dev file missing: " + p)

	if ResourceLoader.exists("res://shaders/isabela_skin_sss.gdshader"):
		var sh := load("res://shaders/isabela_skin_sss.gdshader") as Shader
		_assert(sh != null and not sh.code.is_empty(), "isabela_skin_sss.gdshader must load cleanly")
	if ResourceLoader.exists("res://shaders/isabela_hair_lookdev.gdshader"):
		var sh2 := load("res://shaders/isabela_hair_lookdev.gdshader") as Shader
		_assert(sh2 != null and not sh2.code.is_empty(), "isabela_hair_lookdev.gdshader must load cleanly")
	if ResourceLoader.exists("res://shaders/isabela_eye_lookdev.gdshader"):
		var sh3 := load("res://shaders/isabela_eye_lookdev.gdshader") as Shader
		_assert(sh3 != null and not sh3.code.is_empty(), "isabela_eye_lookdev.gdshader must load cleanly")


func _test_profile_store_persistence_and_presets() -> void:
	if not ResourceLoader.exists("res://scripts/game/lookdev_profile_store.gd"):
		return
	var store := load("res://scripts/game/lookdev_profile_store.gd")
	var tmp_path := "user://test_isabela_lookdev_tmp.json"
	store.call("set_path_for_test", tmp_path)
	store.call("reset_to_defaults", true)

	var def_prof: Dictionary = store.call("load_profile")
	_assert(def_prof.has("skin_tint") and def_prof.has("sss_strength") and def_prof.has("hair_color"), "Default profile missing core Look-Dev keys")
	_assert(def_prof.has("eye_iris_color") and def_prof.has("spring_preset") and def_prof.has("arkit_overrides"), "Default profile missing eye/spring/arkit keys")

	# Test clamping of out-of-range values
	var dirty := def_prof.duplicate(true)
	dirty["sss_strength"] = 99.0
	dirty["skin_roughness"] = -5.0
	dirty["spring_preset"] = "invalid_preset"
	dirty["arkit_overrides"] = {"jawOpen": 4.0, "mouthSmileLeft": -2.0}
	store.call("save_profile", dirty)
	var reloaded: Dictionary = store.call("load_profile")
	_assert(float(reloaded["sss_strength"]) <= 1.0, "sss_strength must clamp to <= 1.0")
	_assert(float(reloaded["skin_roughness"]) >= 0.05, "skin_roughness must clamp to >= 0.05")
	_assert(str(reloaded["spring_preset"]) == "natural", "invalid spring_preset must fallback to 'natural'")
	var ak: Dictionary = reloaded["arkit_overrides"]
	_assert(is_equal_approx(float(ak.get("jawOpen", 0.0)), 1.0), "ARKit jawOpen must clamp to 1.0")
	_assert(is_equal_approx(float(ak.get("mouthSmileLeft", 0.0)), 0.0), "ARKit mouthSmileLeft must clamp to 0.0")

	# Test built-in presets inspired by MetaHumanGodot
	var presets: Dictionary = store.call("get_presets")
	for pname in ["default", "beauty", "golden_hour", "cyberpunk", "noir"]:
		_assert(presets.has(pname), "Missing built-in Look-Dev preset: " + pname)

	if FileAccess.file_exists(tmp_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_path))
	store.call("set_path_for_test", "")


func _test_lookdev_applier_materials_arkit_and_quality_fallback() -> void:
	if not ResourceLoader.exists("res://scripts/game/lookdev_applier.gd") or not ResourceLoader.exists("res://scripts/game/lookdev_profile_store.gd"):
		return
	var applier := load("res://scripts/game/lookdev_applier.gd")
	var store := load("res://scripts/game/lookdev_profile_store.gd")
	var ps := load("res://assets/SK_Isabela/SK_Isabela_Leeloo.glb") as PackedScene
	_assert(ps != null, "SK_Isabela_Leeloo.glb must load")
	if ps == null:
		return

	var model := ps.instantiate() as Node3D
	var prof: Dictionary = store.call("get_default_profile")
	prof["skin_tint"] = [0.85, 0.72, 0.62]
	prof["sss_strength"] = 0.55
	prof["hair_color"] = [0.15, 0.45, 0.90]
	prof["hair_tint_strength"] = 0.85
	prof["eye_iris_color"] = [0.20, 0.85, 0.45]
	prof["eye_tint_strength"] = 0.75
	prof["spring_preset"] = "subtle"
	prof["arkit_overrides"] = {"mouthSmileLeft": 0.65, "mouthSmileRight": 0.65}

	# High quality (2) -> ShaderMaterial SSS on body, hair & eye shaders active
	SettingsManagerRef.set_config_path_for_test("user://test_lookdev_settings.cfg")
	SettingsManagerRef.reset_to_defaults(false)
	SettingsManagerRef.set_val("graphics_quality", 2, false)
	applier.call("apply_profile", model, prof, 2)

	var body := model.find_child("SK_Isabela_Body", true, false) as MeshInstance3D
	var hair := model.find_child("SK_Isabela_Hair", true, false) as MeshInstance3D
	var eyes := model.find_child("SK_Isabela_Eyes", true, false) as MeshInstance3D
	_assert(body != null and body.get_surface_override_material(0) is ShaderMaterial, "High quality must apply ShaderMaterial SSS on SK_Isabela_Body")
	if body != null and body.get_surface_override_material(0) is ShaderMaterial:
		var smat := body.get_surface_override_material(0) as ShaderMaterial
		_assert(is_equal_approx(float(smat.get_shader_parameter("subsurface_scattering_strength")), 0.55), "Body SSS uniform must match profile")
		_assert(smat.get_shader_parameter("texture_albedo") != null, "Body SSS shader must preserve baseColorTexture")
		var smile_l := body.find_blend_shape_by_name("mouthSmileLeft")
		_assert(smile_l >= 0 and is_equal_approx(body.get_blend_shape_value(smile_l), 0.65), "ARKit override mouthSmileLeft must apply to body mesh")
	_assert(hair != null and hair.get_surface_override_material(0) is ShaderMaterial, "Hair must receive ShaderMaterial look-dev override")
	_assert(eyes != null and eyes.get_surface_override_material(0) is ShaderMaterial, "Eyes must receive ShaderMaterial look-dev override")

	# Low quality (0) -> StandardMaterial3D fallback on body (perf safe)
	applier.call("apply_profile", model, prof, 0)
	_assert(body != null and body.get_surface_override_material(0) is StandardMaterial3D, "Low graphics_quality (0) must fallback body to lightweight StandardMaterial3D")

	model.free()
	SettingsManagerRef.set_config_path_for_test("")


func _test_ui_modal_and_pause_ingame_hook() -> void:
	var host := Control.new()
	root.add_child(host)

	var modal := preload("res://scripts/game/skin_selector_modal_ui.gd").new()
	host.add_child(modal)
	modal.open()
	await process_frame
	_assert(modal.visible, "SkinSelectorModalUI must open cleanly with Look-Dev studio")
	var tabs := modal.find_children("*", "TabContainer", true, false)
	_assert(not tabs.is_empty(), "SkinSelectorModalUI must expose Look-Dev TabContainer")
	if not tabs.is_empty():
		var tc := tabs[0] as TabContainer
		_assert(tc.get_tab_count() >= 4, "Look-Dev studio must have >= 4 tabs (Skins, Skin SSS, Hair & Eyes, ARKit & Physics), got %d" % tc.get_tab_count())
	var svp := modal.find_children("*", "SubViewport", true, false)
	_assert(not svp.is_empty(), "Look-Dev studio must include isolated 3D preview SubViewport")

	var pause := preload("res://scripts/game/pause_modal_ui.gd").new()
	host.add_child(pause)
	pause.ensure_built()
	var has_lookdev_btn := false
	for b in pause.find_children("*", "Button", true, false):
		if "LOOK-DEV" in (b as Button).text.to_upper() or "VISUAL" in (b as Button).text.to_upper():
			has_lookdev_btn = true
	_assert(has_lookdev_btn, "PauseModalUI must expose in-game Look-Dev/Visual customization button")

	host.queue_free()
	await process_frame
