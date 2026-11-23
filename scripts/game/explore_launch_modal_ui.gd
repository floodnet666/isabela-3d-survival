class_name ExploreLaunchModalUI
extends ColorRect
## Main Menu launch modal for Explore Mode: Continue Save card + New World Seed & 4 World Profiles selector.

const SaveMgrRef := preload("res://scripts/game/explore_save_manager.gd")
const ProfileRef := preload("res://scripts/game/explore_world_profile.gd")
const SessionRef := preload("res://scripts/game/explore_session_state.gd")

const EXPLORE_SCENE_PATH := "res://scenes/game/explore_world.tscn"

signal continue_requested(save_data: Dictionary)
signal new_world_requested(seed_str: String, profile_id: String)
signal closed()

var _continue_box: PanelContainer
var _continue_info_lbl: Label
var _continue_btn: Button
var _seed_input: LineEdit
var _random_btn: Button
var _profile_desc_lbl: Label
var _start_btn: Button
var _close_btn: Button
var _profile_btns: Dictionary = {}
var _selected_profile: String = "balanced"
var _cached_save: Dictionary = {}
var _built: bool = false
var _rng := RandomNumberGenerator.new()
var _style_norm: StyleBoxFlat
var _style_sel: StyleBoxFlat


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_rng.randomize()
	ensure_built()


func ensure_built() -> void:
	if _built:
		return
	_built = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	color = Color(0.02, 0.02, 0.04, 0.84)
	_build_styles()

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(720.0, 490.0)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.06, 0.06, 0.10, 0.96); bg.border_color = Color(0.95, 0.68, 0.28, 0.92)
	bg.set_border_width_all(2); bg.set_corner_radius_all(10)
	panel.add_theme_stylebox_override("panel", bg)
	center.add_child(panel)

	var m := MarginContainer.new()
	for s in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		m.add_theme_constant_override(s, 22)
	panel.add_child(m)

	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 12); m.add_child(v)
	var title := Label.new(); title.text = "MODO EXPLORAÇÃO  •  CONFIGURAÇÃO DE MUNDO"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22); title.add_theme_color_override("font_color", Color(0.98, 0.82, 0.44))
	v.add_child(title)

	_build_continue_card(v)
	_build_new_world_card(v)

	var footer := HBoxContainer.new(); footer.alignment = BoxContainer.ALIGNMENT_CENTER
	footer.add_theme_constant_override("separation", 16); v.add_child(footer)
	_start_btn = _make_btn("INICIAR NOVO MUNDO", true); _start_btn.custom_minimum_size = Vector2(240.0, 42.0)
	_start_btn.pressed.connect(_on_start_new_pressed); footer.add_child(_start_btn)
	_close_btn = _make_btn("VOLTAR [ESC]", false); _close_btn.custom_minimum_size = Vector2(180.0, 42.0)
	_close_btn.pressed.connect(close); footer.add_child(_close_btn)
	select_profile("balanced")


func _build_continue_card(parent: VBoxContainer) -> void:
	_continue_box = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.14, 0.18, 0.90); sb.border_color = Color(0.28, 0.86, 0.96, 0.85)
	sb.set_border_width_all(2); sb.set_corner_radius_all(8); sb.set_content_margin_all(12)
	_continue_box.add_theme_stylebox_override("panel", sb); parent.add_child(_continue_box)

	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 14); _continue_box.add_child(row)
	var info_col := VBoxContainer.new(); info_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(info_col)
	var hdr := Label.new(); hdr.text = "CONTINUAR EXPLORAÇÃO SALVA"
	hdr.add_theme_font_size_override("font_size", 15); hdr.add_theme_color_override("font_color", Color(0.40, 0.95, 1.0))
	info_col.add_child(hdr)
	_continue_info_lbl = Label.new(); _continue_info_lbl.add_theme_font_size_override("font_size", 13)
	_continue_info_lbl.add_theme_color_override("font_color", Color(0.86, 0.92, 0.96)); info_col.add_child(_continue_info_lbl)
	_continue_btn = _make_btn("CONTINUAR EXPLORAÇÃO", true); _continue_btn.custom_minimum_size = Vector2(220.0, 42.0)
	_continue_btn.pressed.connect(_on_continue_pressed); row.add_child(_continue_btn)


func _build_new_world_card(parent: VBoxContainer) -> void:
	var card := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.08, 0.12, 0.88); sb.border_color = Color(0.55, 0.45, 0.34, 0.65)
	sb.set_border_width_all(1); sb.set_corner_radius_all(8); sb.set_content_margin_all(14)
	card.add_theme_stylebox_override("panel", sb); parent.add_child(card)

	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 10); card.add_child(v)
	var hdr := Label.new(); hdr.text = "GERAR NOVO MUNDO (4096 × 4096 m)"
	hdr.add_theme_font_size_override("font_size", 15); hdr.add_theme_color_override("font_color", Color(0.95, 0.78, 0.42))
	v.add_child(hdr)

	var seed_row := HBoxContainer.new(); seed_row.add_theme_constant_override("separation", 10); v.add_child(seed_row)
	var slbl := Label.new(); slbl.text = "SEED:"; slbl.custom_minimum_size = Vector2(64.0, 0.0); seed_row.add_child(slbl)
	_seed_input = LineEdit.new(); _seed_input.text = "BR2049_SECTOR_07"
	_seed_input.placeholder_text = "Digite uma seed ou gere aleatória..."
	_seed_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL; seed_row.add_child(_seed_input)
	_random_btn = _make_btn("SEED ALEATÓRIA", false); _random_btn.custom_minimum_size = Vector2(168.0, 36.0)
	_random_btn.pressed.connect(randomize_seed); seed_row.add_child(_random_btn)

	var plbl := Label.new(); plbl.text = "PERFIL DE MUNDO:"
	plbl.add_theme_font_size_override("font_size", 13); plbl.add_theme_color_override("font_color", Color(0.80, 0.84, 0.90))
	v.add_child(plbl)

	var grid := GridContainer.new(); grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10); grid.add_theme_constant_override("v_separation", 8); v.add_child(grid)
	for pid in ProfileRef.get_profile_ids():
		var cfg := ProfileRef.get_profile_cfg(pid)
		var b := _make_btn(str(cfg.get("label", pid)), false)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL; b.custom_minimum_size = Vector2(280.0, 38.0)
		b.pressed.connect(func() -> void: select_profile(pid))
		grid.add_child(b); _profile_btns[pid] = b

	_profile_desc_lbl = Label.new(); _profile_desc_lbl.add_theme_font_size_override("font_size", 13)
	_profile_desc_lbl.add_theme_color_override("font_color", Color(0.75, 0.85, 0.94)); v.add_child(_profile_desc_lbl)


func open() -> void:
	ensure_built(); _refresh_save_card(); visible = true
	if is_inside_tree():
		if _continue_box.visible and _continue_btn != null: _continue_btn.grab_focus()
		elif _start_btn != null: _start_btn.grab_focus()


func close() -> void:
	visible = false; closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("pause"):
		close(); get_viewport().set_input_as_handled()


func select_profile(profile_id: String) -> void:
	_selected_profile = ProfileRef.normalize_id(profile_id)
	for pid in _profile_btns.keys():
		(_profile_btns[pid] as Button).add_theme_stylebox_override("normal", _style_sel if pid == _selected_profile else _style_norm)
	if _profile_desc_lbl != null:
		_profile_desc_lbl.text = str(ProfileRef.get_profile_cfg(_selected_profile).get("desc", ""))


func get_selected_profile() -> String: return _selected_profile
func set_seed_text(s: String) -> void: ensure_built(); _seed_input.text = s
func get_seed_text() -> String: return _seed_input.text.strip_edges() if _seed_input != null else "BR2049_SECTOR_07"
func is_continue_visible() -> bool: return _continue_box != null and _continue_box.visible
func get_profile_buttons() -> Dictionary: return _profile_btns.duplicate()

func randomize_seed() -> String:
	ensure_built()
	var s := "EXP_%06X" % (_rng.randi() & 0xFFFFFF)
	_seed_input.text = s
	return s


func _refresh_save_card() -> void:
	_cached_save = SaveMgrRef.load_save()
	var prev := SaveMgrRef.get_save_preview()
	if bool(prev.get("exists", false)) and not _cached_save.is_empty():
		_continue_box.visible = true
		var p_label := str(ProfileRef.get_profile_cfg(str(prev["world_profile_id"])).get("label", prev["world_profile_id"]))
		var sec := int(prev.get("elapsed_s", 0.0))
		_continue_info_lbl.text = "Seed: %s  •  Perfil: %s\nNível %d  •  POIs descobertos: %d  •  Tempo: %02d:%02d" % [
			str(prev["seed"]), p_label, int(prev["level"]), int(prev["discovered_count"]), sec / 60, sec % 60
		]
	else:
		_continue_box.visible = false


func _on_continue_pressed() -> void:
	if _cached_save.is_empty(): _cached_save = SaveMgrRef.load_save()
	if _cached_save.is_empty(): return
	SessionRef.start_from_save(_cached_save)
	continue_requested.emit(_cached_save)
	if is_inside_tree():
		get_tree().paused = false
		get_tree().change_scene_to_file(EXPLORE_SCENE_PATH)


func _on_start_new_pressed() -> void:
	var s := get_seed_text()
	if s.is_empty(): s = "BR2049_SECTOR_07"
	SessionRef.start_new_world(s, _selected_profile)
	new_world_requested.emit(s, _selected_profile)
	if is_inside_tree():
		get_tree().paused = false
		get_tree().change_scene_to_file(EXPLORE_SCENE_PATH)


func _build_styles() -> void:
	_style_norm = StyleBoxFlat.new(); _style_norm.bg_color = Color(0.11, 0.11, 0.16, 0.88)
	_style_norm.border_color = Color(0.55, 0.45, 0.34, 0.72); _style_norm.set_border_width_all(1); _style_norm.set_corner_radius_all(5)
	_style_sel = StyleBoxFlat.new(); _style_sel.bg_color = Color(0.16, 0.24, 0.32, 0.96)
	_style_sel.border_color = Color(0.32, 0.92, 1.0, 1.0); _style_sel.set_border_width_all(2); _style_sel.set_corner_radius_all(5)


func _make_btn(txt: String, primary: bool) -> Button:
	var b := Button.new(); b.text = txt; b.focus_mode = Control.FOCUS_ALL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.28, 0.16, 0.09, 0.94) if primary else Color(0.11, 0.11, 0.16, 0.88)
	sb.border_color = Color(0.98, 0.76, 0.32, 0.95) if primary else Color(0.55, 0.48, 0.36, 0.72)
	sb.set_border_width_all(2 if primary else 1); sb.set_corner_radius_all(5)
	b.add_theme_stylebox_override("normal", sb)
	var foc := sb.duplicate() as StyleBoxFlat; foc.border_color = Color(1.0, 0.92, 0.50, 1.0)
	b.add_theme_stylebox_override("hover", foc); b.add_theme_stylebox_override("focus", foc)
	return b
