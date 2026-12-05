extends SceneTree
## Headless TDD suite verifying the Stitch MCP Dot-Z UI overhaul:
## - Stitch artifacts, SIL OFL fonts, SVG kit, and 2D CanvasItem shaders
## - DotZUITheme font/style caching and zero per-call StyleBox churn
## - DotZUIWidgets builders, segmented ProgressBar sync, and ribbon/action buttons
## - All UI screens instantiate cleanly with Dot-Z theme & preserve gameplay/test contracts

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run_all")


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("FAIL: " + msg)


func _run_all() -> void:
	_test_stitch_and_assets_exist()
	_test_theme_and_style_reuse()
	_test_widgets_and_segmented_bars()
	await _test_all_ui_screens_instantiate()
	if _failures.is_empty():
		print("ALL_TESTS_PASSED: test_dotz_ui_kit")
		quit(0)
	else:
		printerr("TESTS_FAILED: test_dotz_ui_kit count=%d" % _failures.size())
		quit(1)


func _test_stitch_and_assets_exist() -> void:
	_assert(FileAccess.file_exists("res://docs/ui_stitch/DESIGN_SYSTEM.md"), "Missing docs/ui_stitch/DESIGN_SYSTEM.md")
	for slug in ["main_menu", "combat_explore_hud", "settings_modal", "character_lookdev_studio", "tactical_modals_pack"]:
		_assert(FileAccess.file_exists("res://docs/ui_stitch/screens/%s.html" % slug), "Missing Stitch HTML: " + slug)
		_assert(FileAccess.file_exists("res://docs/ui_stitch/screens/%s.png" % slug), "Missing Stitch PNG: " + slug)

	for fpath in [
		"res://assets/ui/fonts/Orbitron-Bold.ttf",
		"res://assets/ui/fonts/Orbitron-SemiBold.ttf",
		"res://assets/ui/fonts/ChakraPetch-Medium.ttf",
		"res://assets/ui/fonts/ChakraPetch-SemiBold.ttf",
		"res://assets/ui/fonts/ChakraPetch-Bold.ttf",
	]:
		_assert(FileAccess.file_exists(fpath), "Missing font: " + fpath)
		var f := ResourceLoader.load(fpath) as Font
		_assert(f != null, "Font failed to load: " + fpath)

	for svg: String in [
		"ring_icon_cyan.svg", "ring_icon_crimson.svg", "ring_play_portal.svg",
		"ring_radar_frame.svg", "ring_back_btn.svg", "pedestal_holo.svg",
		"hex_crest_crimson.svg", "hex_crest_cyan.svg", "hex_crest_lime.svg", "hex_lock.svg",
		"slider_thumb_cyan.svg", "toggle_on.svg", "toggle_off.svg",
		"icon_play.svg", "icon_explore.svg", "icon_character.svg", "icon_settings.svg",
		"icon_howto.svg", "icon_quit.svg", "icon_restart.svg", "icon_home.svg",
		"icon_map.svg", "icon_save.svg",
	]:
		var sp := "res://assets/ui/dotz/" + svg
		_assert(FileAccess.file_exists(sp), "Missing SVG: " + sp)
		var tex := ResourceLoader.load(sp) as Texture2D
		_assert(tex != null, "SVG failed to load: " + sp)

	for sh in [
		"res://shaders/ui_dotz_backdrop.gdshader",
		"res://shaders/ui_dotz_panel.gdshader",
		"res://shaders/ui_dotz_bar.gdshader",
	]:
		_assert(FileAccess.file_exists(sh), "Missing shader: " + sh)
		var s := ResourceLoader.load(sh) as Shader
		_assert(s != null and not s.code.is_empty(), "Shader failed to load: " + sh)


func _test_theme_and_style_reuse() -> void:
	_assert(ResourceLoader.exists("res://scripts/game/dotz_ui_theme.gd"), "Missing dotz_ui_theme.gd")
	if not ResourceLoader.exists("res://scripts/game/dotz_ui_theme.gd"):
		return
	var ThemeRef = load("res://scripts/game/dotz_ui_theme.gd")
	var th1: Theme = ThemeRef.call("get_theme")
	var th2: Theme = ThemeRef.call("get_theme")
	_assert(th1 != null and th1 == th2, "DotZUITheme.get_theme() must return cached Theme singleton")

	var sb1: StyleBox = ThemeRef.call("panel_style", Color(0.0, 0.941, 1.0))
	var sb2: StyleBox = ThemeRef.call("panel_style", Color(0.0, 0.941, 1.0))
	_assert(sb1 != null and sb1 == sb2, "DotZUITheme.panel_style() must reuse cached StyleBoxFlat")


func _test_widgets_and_segmented_bars() -> void:
	_assert(ResourceLoader.exists("res://scripts/game/dotz_ui_widgets.gd"), "Missing dotz_ui_widgets.gd")
	_assert(ResourceLoader.exists("res://scripts/game/dotz_ui_backdrop.gd"), "Missing dotz_ui_backdrop.gd")
	if not ResourceLoader.exists("res://scripts/game/dotz_ui_widgets.gd"):
		return
	var WRef = load("res://scripts/game/dotz_ui_widgets.gd")
	var host := Control.new()
	root.add_child(host)

	var rbtn: Button = WRef.call("make_ribbon_button", "INICIAR MISSÃO", "res://assets/ui/dotz/icon_play.svg", true)
	var abtn: Button = WRef.call("make_action_button", "CONFIRMAR", "cyan", Vector2(180, 40))
	var bar: ProgressBar = WRef.call("make_segmented_bar", Vector2(220, 16), 100.0, Color(1.0, 0.09, 0.333), 16)
	host.add_child(rbtn)
	host.add_child(abtn)
	host.add_child(bar)

	bar.value = 50.0
	var fill_rect := bar.get_node_or_null("DotZBarFill") as ColorRect
	_assert(fill_rect != null and fill_rect.material is ShaderMaterial, "make_segmented_bar must attach ShaderMaterial fill")
	if fill_rect != null and fill_rect.material is ShaderMaterial:
		var ratio := float((fill_rect.material as ShaderMaterial).get_shader_parameter("fill_ratio"))
		_assert(is_equal_approx(ratio, 0.5), "Segmented bar must sync value_changed to shader fill_ratio (got %.3f)" % ratio)

	host.queue_free()


func _test_all_ui_screens_instantiate() -> void:
	var menu_ps := load("res://scenes/game/main_menu.tscn") as PackedScene
	var menu := menu_ps.instantiate()
	root.add_child(menu)
	await process_frame
	_assert(menu.get_node_or_null("DuneBackdrop") != null, "MainMenu must have DuneBackdrop")
	_assert((menu.call("get_menu_buttons") as Array).size() == 4, "MainMenu get_menu_buttons().size() == 4")
	_assert(menu.call("get_explore_button") != null, "MainMenu get_explore_button() != null")
	_assert(menu.get("theme") != null, "MainMenu must apply DotZUITheme")
	menu.queue_free()

	for script_path in [
		"res://scripts/game/hud_controller.gd",
		"res://scripts/game/explore_hud.gd",
		"res://scripts/game/settings_modal_ui.gd",
		"res://scripts/game/pause_modal_ui.gd",
		"res://scripts/game/game_over_modal_ui.gd",
		"res://scripts/game/upgrade_modal_ui.gd",
		"res://scripts/game/skin_selector_modal_ui.gd",
		"res://scripts/game/explore_launch_modal_ui.gd",
		"res://scripts/game/explore_map_modal_ui.gd",
		"res://scripts/game/hud_radar.gd",
		"res://scripts/game/hud_boss_bar.gd",
		"res://scripts/game/hud_weapon_bar.gd",
		"res://scripts/game/hud_crosshair.gd",
		"res://scripts/game/explore_compass_bar.gd",
	]:
		var scr := load(script_path)
		_assert(scr != null, "UI script failed to load: " + script_path)
		if scr != null:
			var inst: Node = scr.new()
			if inst is CanvasItem or inst is CanvasLayer:
				root.add_child(inst)
				if inst.has_method("build"):
					inst.call("build")
				if inst.has_method("ensure_built"):
					inst.call("ensure_built")
				inst.queue_free()
	await process_frame
