class_name SettingsModalUI
extends ColorRect
## Dot-Z Tabbed Settings Modal (Audio, Video, Controls) with Gamepad & Keyboard navigation.

const SettingsManagerRef := preload("res://scripts/game/settings_manager.gd")
const ThemeRef := preload("res://scripts/game/dotz_ui_theme.gd")
const WidgetsRef := preload("res://scripts/game/dotz_ui_widgets.gd")
const BackdropRef := preload("res://scripts/game/dotz_ui_backdrop.gd")

signal closed()

var _tabs: TabContainer
var _close_btn: Button
var _reset_btn: Button
var _controls_by_key: Dictionary = {}
var _labels_by_key: Dictionary = {}
var _built: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	ensure_built()


func ensure_built() -> void:
	if _built:
		return
	_built = true
	BackdropRef.apply_modal_backdrop(self)
	ThemeRef.apply_theme(self)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(720.0, 490.0)
	WidgetsRef.attach_panel_fx(panel, ThemeRef.CYAN, 0.0, 0.22)
	center.add_child(panel)

	var margin := MarginContainer.new()
	for s in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(s, 24)
	panel.add_child(margin)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 12)
	margin.add_child(root_v)

	var hdr_row := HBoxContainer.new()
	hdr_row.add_theme_constant_override("separation", 12)
	root_v.add_child(hdr_row)
	hdr_row.add_child(WidgetsRef.make_back_button(_on_close_pressed))

	var title := Label.new()
	title.text = "CONFIGURAÇÕES  [LB / RB: Abas]"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ThemeRef.style_label(title, 20, ThemeRef.TEXT_MAIN, true, 3)
	hdr_row.add_child(title)
	hdr_row.add_child(WidgetsRef.make_stat_counter("SISTEMA", "DOT-Z", ThemeRef.CYAN))

	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_v.add_child(_tabs)

	_build_audio_tab()
	_build_video_tab()
	_build_controls_tab()

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_END
	btn_row.add_theme_constant_override("separation", 12)
	root_v.add_child(btn_row)

	_reset_btn = WidgetsRef.make_action_button("RESTAURAR PADRÕES", "secondary", Vector2(200.0, 40.0))
	_reset_btn.pressed.connect(_on_reset_pressed)
	btn_row.add_child(_reset_btn)

	_close_btn = WidgetsRef.make_action_button("SALVAR E VOLTAR [ESC / B]", "cyan", Vector2(240.0, 40.0))
	_close_btn.pressed.connect(_on_close_pressed)
	btn_row.add_child(_close_btn)


func open() -> void:
	ensure_built()
	SettingsManagerRef.ensure_loaded()
	_sync_ui_from_settings()
	visible = true
	if is_inside_tree() and _close_btn != null:
		_focus_first_in_current_tab()


func close() -> void:
	SettingsManagerRef.save()
	visible = false
	closed.emit()


func switch_tab(delta: int) -> void:
	if _tabs == null or _tabs.get_tab_count() == 0:
		return
	_tabs.current_tab = (_tabs.current_tab + delta + _tabs.get_tab_count()) % _tabs.get_tab_count()
	_focus_first_in_current_tab()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause_game") or event.is_action_pressed("pause"):
		close()
		if get_viewport() != null: get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton and event.pressed:
		var jb := event as InputEventJoypadButton
		if jb.button_index == JOY_BUTTON_B:
			close()
			if get_viewport() != null: get_viewport().set_input_as_handled()
		elif jb.button_index == JOY_BUTTON_LEFT_SHOULDER:
			switch_tab(-1)
			if get_viewport() != null: get_viewport().set_input_as_handled()
		elif jb.button_index == JOY_BUTTON_RIGHT_SHOULDER:
			switch_tab(1)
			if get_viewport() != null: get_viewport().set_input_as_handled()


func _build_audio_tab() -> void:
	var box := _make_tab_page("ÁUDIO")
	_add_slider(box, "master_volume", "Volume Geral", 0.0, 1.0, 0.05, true)
	_add_slider(box, "music_volume", "Volume da Música", 0.0, 1.0, 0.05, true)
	_add_slider(box, "sfx_volume", "Efeitos Sonoros (SFX)", 0.0, 1.0, 0.05, true)


func _build_video_tab() -> void:
	var box := _make_tab_page("VÍDEO")
	_add_checkbox(box, "fullscreen", "Tela Cheia (Fullscreen)")
	_add_checkbox(box, "vsync", "Sincronização Vertical (V-Sync)")
	_add_option_selector(box, "graphics_quality", "Qualidade Gráfica", ["Baixo", "Médio", "Alto"])
	_add_slider(box, "fov", "Campo de Visão (FOV)", 60.0, 95.0, 1.0, false, "°")


func _build_controls_tab() -> void:
	var box := _make_tab_page("CONTROLES")
	_add_slider(box, "mouse_sensitivity", "Sensibilidade do Mouse", 0.0008, 0.0060, 0.0002, false, "", 4)
	_add_slider(box, "controller_sensitivity", "Sensibilidade do Controle", 1.2, 6.5, 0.2, false, "x", 1)
	_add_checkbox(box, "default_fps_mode", "Iniciar em 1ª Pessoa (FPS)")


func _make_tab_page(tab_title: String) -> VBoxContainer:
	var margin := MarginContainer.new()
	margin.name = tab_title
	for s in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(s, 14)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 16)
	margin.add_child(v)
	_tabs.add_child(margin)
	return v


func _add_slider(parent: VBoxContainer, key: String, label_txt: String, min_v: float, max_v: float, step_v: float, as_percent: bool, suffix: String = "", decimals: int = 0) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)

	var lbl := Label.new(); lbl.text = label_txt; lbl.custom_minimum_size = Vector2(240, 0)
	ThemeRef.style_label(lbl, 15, ThemeRef.TEXT_MAIN, false, 2)
	row.add_child(lbl)

	var slider := HSlider.new()
	slider.min_value = min_v; slider.max_value = max_v; slider.step = step_v
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.focus_mode = Control.FOCUS_ALL
	row.add_child(slider)

	var val_lbl := Label.new(); val_lbl.custom_minimum_size = Vector2(76, 0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ThemeRef.style_label(val_lbl, 14, ThemeRef.CYAN, true, 2)
	row.add_child(val_lbl)

	_controls_by_key[key] = slider
	_labels_by_key[key] = {"label": val_lbl, "percent": as_percent, "suffix": suffix, "decimals": decimals}
	slider.value_changed.connect(func(v: float) -> void:
		SettingsManagerRef.set_val(key, v, false)
		_update_slider_label(key, v)
		SettingsManagerRef.apply_all(get_tree() if is_inside_tree() else null)
	)


func _add_checkbox(parent: VBoxContainer, key: String, label_txt: String) -> void:
	var cb := CheckBox.new()
	cb.text = "  " + label_txt
	cb.focus_mode = Control.FOCUS_ALL
	parent.add_child(cb)
	_controls_by_key[key] = cb
	cb.toggled.connect(func(on: bool) -> void:
		SettingsManagerRef.set_val(key, on, false)
		SettingsManagerRef.apply_all(get_tree() if is_inside_tree() else null)
	)


func _add_option_selector(parent: VBoxContainer, key: String, label_txt: String, items: Array[String]) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)
	var lbl := Label.new(); lbl.text = label_txt; lbl.custom_minimum_size = Vector2(240, 0)
	ThemeRef.style_label(lbl, 15, ThemeRef.TEXT_MAIN, false, 2)
	row.add_child(lbl)
	var opt := OptionButton.new()
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL; opt.focus_mode = Control.FOCUS_ALL
	for idx in range(items.size()): opt.add_item(items[idx], idx)
	row.add_child(opt)
	_controls_by_key[key] = opt
	opt.item_selected.connect(func(idx: int) -> void:
		SettingsManagerRef.set_val(key, idx, false)
		SettingsManagerRef.apply_all(get_tree() if is_inside_tree() else null)
	)


func _sync_ui_from_settings() -> void:
	var data := SettingsManagerRef.get_all()
	for k in _controls_by_key.keys():
		var ctrl: Control = _controls_by_key[k]
		if ctrl is HSlider:
			var val := float(data.get(k, 0.0))
			(ctrl as HSlider).set_value_no_signal(val); _update_slider_label(k, val)
		elif ctrl is CheckBox:
			(ctrl as CheckBox).set_pressed_no_signal(bool(data.get(k, false)))
		elif ctrl is OptionButton:
			(ctrl as OptionButton).select(clampi(int(data.get(k, 2)), 0, (ctrl as OptionButton).item_count - 1))


func _update_slider_label(key: String, val: float) -> void:
	if not _labels_by_key.has(key): return
	var meta: Dictionary = _labels_by_key[key]
	var lbl: Label = meta["label"]
	if bool(meta["percent"]): lbl.text = "%d%%" % roundi(val * 100.0)
	else: lbl.text = ("%." + str(int(meta["decimals"])) + "f%s") % [val, str(meta["suffix"])]


func _focus_first_in_current_tab() -> void:
	if _tabs == null or not is_inside_tree(): return
	var page := _tabs.get_current_tab_control()
	if page != null:
		var found := _find_first_focusable(page)
		if found != null: found.grab_focus(); return
	if _close_btn != null: _close_btn.grab_focus()


func _find_first_focusable(node: Node) -> Control:
	for c in node.get_children():
		if c is Control and (c as Control).focus_mode == Control.FOCUS_ALL and (c as Control).visible: return c as Control
		var deeper := _find_first_focusable(c)
		if deeper != null: return deeper
	return null


func _on_reset_pressed() -> void:
	SettingsManagerRef.reset_to_defaults(true)
	_sync_ui_from_settings()
	SettingsManagerRef.apply_all(get_tree() if is_inside_tree() else null)

func _on_close_pressed() -> void:
	close()
