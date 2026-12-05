class_name ExploreLaunchModalUI
extends ColorRect
## Dot-Z Main Menu launch modal for Explore Mode: Continue Save card + New World Seed & 4 World Profiles selector.

const SaveMgrRef := preload("res://scripts/game/explore_save_manager.gd")
const ProfileRef := preload("res://scripts/game/explore_world_profile.gd")
const SessionRef := preload("res://scripts/game/explore_session_state.gd")
const ThemeRef := preload("res://scripts/game/dotz_ui_theme.gd")
const WidgetsRef := preload("res://scripts/game/dotz_ui_widgets.gd")
const BackdropRef := preload("res://scripts/game/dotz_ui_backdrop.gd")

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
	BackdropRef.apply_modal_backdrop(self)
	ThemeRef.apply_theme(self)
	_build_styles()

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(760.0, 520.0)
	WidgetsRef.attach_panel_fx(panel, ThemeRef.CYAN, 0.0, 0.22)
	center.add_child(panel)

	var m := MarginContainer.new()
	for s in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		m.add_theme_constant_override(s, 24)
	panel.add_child(m)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	m.add_child(v)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 12)
	v.add_child(hdr)
	hdr.add_child(WidgetsRef.make_back_button(close))
	var title := Label.new()
	title.text = "MODO EXPLORAÇÃO  •  CONFIGURAÇÃO DE MUNDO"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ThemeRef.style_label(title, 20, ThemeRef.TEXT_MAIN, true, 3)
	hdr.add_child(title)
	hdr.add_child(WidgetsRef.make_stat_counter("SETOR", "4096m", ThemeRef.CYAN))

	_build_continue_card(v)
	_build_new_world_card(v)

	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	footer.add_theme_constant_override("separation", 16)
	v.add_child(footer)
	_start_btn = WidgetsRef.make_action_button("INICIAR NOVO MUNDO", "cyan", Vector2(240.0, 42.0))
	_start_btn.pressed.connect(_on_start_new_pressed)
	footer.add_child(_start_btn)
	_close_btn = WidgetsRef.make_action_button("VOLTAR [ESC]", "secondary", Vector2(180.0, 42.0))
	_close_btn.pressed.connect(close)
	footer.add_child(_close_btn)
	select_profile("balanced")


func _build_continue_card(parent: VBoxContainer) -> void:
	_continue_box = PanelContainer.new()
	WidgetsRef.attach_panel_fx(_continue_box, ThemeRef.CYAN, 6.0, 0.16)
	parent.add_child(_continue_box)

	var cm := MarginContainer.new()
	for s in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		cm.add_theme_constant_override(s, 14)
	_continue_box.add_child(cm)

	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 14); cm.add_child(row)
	var info_col := VBoxContainer.new(); info_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(info_col)
	var hdr := Label.new(); hdr.text = "CONTINUAR EXPLORAÇÃO SALVA"
	ThemeRef.style_label(hdr, 14, ThemeRef.CYAN, true, 2)
	info_col.add_child(hdr)
	_continue_info_lbl = Label.new()
	ThemeRef.style_label(_continue_info_lbl, 13, ThemeRef.TEXT_MAIN, false, 2)
	info_col.add_child(_continue_info_lbl)
	_continue_btn = WidgetsRef.make_action_button("CONTINUAR EXPLORAÇÃO", "cyan", Vector2(228.0, 42.0))
	_continue_btn.pressed.connect(_on_continue_pressed); row.add_child(_continue_btn)


func _build_new_world_card(parent: VBoxContainer) -> void:
	var card := PanelContainer.new()
	WidgetsRef.attach_panel_fx(card, ThemeRef.SLATE, 0.0, 0.12)
	parent.add_child(card)

	var cm := MarginContainer.new()
	for s in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		cm.add_theme_constant_override(s, 14)
	card.add_child(cm)

	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 10); cm.add_child(v)
	var hdr := Label.new(); hdr.text = "GERAR NOVO MUNDO (4096 × 4096 m)"
	ThemeRef.style_label(hdr, 14, ThemeRef.AMBER.lightened(0.20), true, 2)
	v.add_child(hdr)

	var seed_row := HBoxContainer.new(); seed_row.add_theme_constant_override("separation", 10); v.add_child(seed_row)
	var slbl := Label.new(); slbl.text = "SEED:"; slbl.custom_minimum_size = Vector2(64.0, 0.0)
	ThemeRef.style_label(slbl, 13, ThemeRef.TEXT_MUTED, true, 2); seed_row.add_child(slbl)
	_seed_input = LineEdit.new(); _seed_input.text = "BR2049_SECTOR_07"
	_seed_input.placeholder_text = "Digite uma seed ou gere aleatória..."
	_seed_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL; seed_row.add_child(_seed_input)
	_random_btn = WidgetsRef.make_action_button("SEED ALEATÓRIA", "secondary", Vector2(174.0, 36.0))
	_random_btn.pressed.connect(randomize_seed); seed_row.add_child(_random_btn)

	var plbl := Label.new(); plbl.text = "PERFIL DE MUNDO:"
	ThemeRef.style_label(plbl, 12, ThemeRef.CYAN, true, 2)
	v.add_child(plbl)

	var grid := GridContainer.new(); grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10); grid.add_theme_constant_override("v_separation", 8); v.add_child(grid)
	for pid in ProfileRef.get_profile_ids():
		var cfg := ProfileRef.get_profile_cfg(pid)
		var b := WidgetsRef.make_action_button(str(cfg.get("label", pid)), "secondary", Vector2(280.0, 38.0))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void: select_profile(pid))
		grid.add_child(b); _profile_btns[pid] = b

	_profile_desc_lbl = Label.new()
	ThemeRef.style_label(_profile_desc_lbl, 13, ThemeRef.TEXT_MUTED, false, 2)
	v.add_child(_profile_desc_lbl)


func open() -> void:
	ensure_built(); _refresh_save_card(); visible = true
	if is_inside_tree():
		if _continue_box.visible and _continue_btn != null: _continue_btn.grab_focus()
		elif _start_btn != null: _start_btn.grab_focus()


func close() -> void: visible = false; closed.emit()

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
		get_tree().paused = false; get_tree().change_scene_to_file(EXPLORE_SCENE_PATH)


func _on_start_new_pressed() -> void:
	var s := get_seed_text()
	if s.is_empty(): s = "BR2049_SECTOR_07"
	SessionRef.start_new_world(s, _selected_profile)
	new_world_requested.emit(s, _selected_profile)
	if is_inside_tree():
		get_tree().paused = false; get_tree().change_scene_to_file(EXPLORE_SCENE_PATH)


func _build_styles() -> void:
	_style_norm = ThemeRef.btn_style(Color(ThemeRef.SLATE.r, ThemeRef.SLATE.g, ThemeRef.SLATE.b, 0.72), Color(0.035, 0.070, 0.150, 0.86), 1)
	_style_sel = ThemeRef.btn_style(ThemeRef.CYAN, Color(0.04, 0.22, 0.34, 0.94), 2)
