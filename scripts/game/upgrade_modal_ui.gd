class_name UpgradeModalUI
extends PanelContainer
## Dot-Z 3-card Level-Up / Wave-Clear Upgrade Selection UI with diagonal hatch cards, neon aura & confirm buttons.

const ThemeRef := preload("res://scripts/game/dotz_ui_theme.gd")
const WidgetsRef := preload("res://scripts/game/dotz_ui_widgets.gd")

signal card_selected(index: int)

var _cards_row: HBoxContainer
var _cards_data: Array[Dictionary] = []
var _buttons: Array[Button] = []
var _confirm_buttons: Array[Button] = []
var _aura_styles: Array[StyleBoxFlat] = []
var _selected_idx: int = 0
var _aura_time: float = 0.0
var _just_selected: bool = false
var _built: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_ensure_layout()


func _process(delta: float) -> void:
	if not visible or _aura_styles.is_empty():
		return
	_aura_time += delta
	for i in range(_aura_styles.size()):
		var aura := _aura_styles[i]
		var is_sel := (i == _selected_idx)
		var pulse := 0.5 + 0.5 * sin(_aura_time * (4.4 if is_sel else 2.2) + float(i) * 0.85)
		if is_sel:
			aura.bg_color = Color(0.0, 0.941, 1.0, lerpf(0.14, 0.26, pulse))
			aura.border_color = Color(1.0, 0.72, 0.18, lerpf(0.82, 1.0, pulse))
			aura.shadow_size = int(lerpf(14.0, 22.0, pulse))
			aura.shadow_color = Color(0.0, 0.941, 1.0, lerpf(0.42, 0.68, pulse))
		else:
			aura.bg_color = Color(0.0, 0.941, 1.0, lerpf(0.03, 0.07, pulse))
			aura.border_color = Color(0.0, 0.941, 1.0, lerpf(0.24, 0.44, pulse))
			aura.shadow_size = int(lerpf(4.0, 8.0, pulse))
			aura.shadow_color = Color(0.0, 0.941, 1.0, lerpf(0.12, 0.24, pulse))


func show_choices(choices: Array) -> void:
	_ensure_layout()
	_cards_data.clear()
	for child in _cards_row.get_children(): child.queue_free()
	_buttons.clear(); _confirm_buttons.clear(); _aura_styles.clear()
	_selected_idx = 0; _aura_time = 0.0; _just_selected = false

	for i in range(choices.size()):
		if not (choices[i] is Dictionary): continue
		var card: Dictionary = choices[i]
		_cards_data.append(card)
		var slot_data := _create_card_widget(i, card)
		_cards_row.add_child(slot_data["wrapper"])
		_buttons.append(slot_data["button"])
		_confirm_buttons.append(slot_data["confirm"])
		_aura_styles.append(slot_data["aura"])
	visible = not _cards_data.is_empty()
	if visible:
		_set_selected_index(0)
		if not _buttons.is_empty() and is_inside_tree(): _buttons[0].grab_focus()
		_play_ui_sfx("upgrade_appear", 0.02, -3.5)


func hide_modal() -> void:
	if visible and not _just_selected: _play_ui_sfx("metal_click", 0.04, -2.5)
	visible = false

func get_card_count() -> int: return _buttons.size()

func select_card(index: int) -> void:
	if index >= 0 and index < _cards_data.size():
		_set_selected_index(index)
		_just_selected = true
		_play_ui_sfx("metal_click", 0.04, -2.5)
		card_selected.emit(index)


func _unhandled_input(event: InputEvent) -> void:
	if not visible: return
	for i in range(3):
		if event.is_action_pressed("upgrade_pick_%d" % (i + 1)) and i < _cards_data.size():
			select_card(i)
			if get_viewport() != null: get_viewport().set_input_as_handled()
			return


func _set_selected_index(idx: int) -> void:
	if idx < 0 or idx >= _buttons.size(): return
	_selected_idx = idx
	for i in range(_confirm_buttons.size()):
		var cbtn := _confirm_buttons[i]
		var is_sel := (i == _selected_idx)
		cbtn.text = "★ CONFIRMAR ★" if is_sel else "CONFIRMAR"
		cbtn.modulate = Color(1.0, 0.96, 0.78, 1.0) if is_sel else Color(0.84, 0.92, 0.98, 0.92)


func _play_ui_sfx(sfx_id: String, pitch_jitter: float = 0.03, volume_db: float = -3.0) -> void:
	if not is_inside_tree(): return
	var tree := get_tree()
	if tree == null: return
	var audio_mgr := tree.get_first_node_in_group("audio_manager")
	if audio_mgr != null and audio_mgr.has_method("play_sfx"): audio_mgr.play_sfx(sfx_id, pitch_jitter, volume_db)


func _ensure_layout() -> void:
	if _built: return
	_built = true
	ThemeRef.apply_theme(self)
	anchor_left = 0.5; anchor_top = 0.5; anchor_right = 0.5; anchor_bottom = 0.5
	offset_left = -505.0; offset_top = -230.0; offset_right = 505.0; offset_bottom = 230.0
	WidgetsRef.attach_panel_fx(self, ThemeRef.CYAN, 0.0, 0.22)

	var m := MarginContainer.new()
	for s in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		m.add_theme_constant_override(s, 22)
	add_child(m)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	m.add_child(vbox)

	var hdr := HBoxContainer.new()
	hdr.alignment = BoxContainer.ALIGNMENT_CENTER
	hdr.add_theme_constant_override("separation", 12)
	vbox.add_child(hdr)
	hdr.add_child(WidgetsRef.make_hex_crest("res://assets/ui/dotz/hex_crest_cyan.svg", 38.0))
	var title := Label.new()
	title.text = "ESCOLHA UMA MELHORIA TÁTICA [1 / 2 / 3 OU CONTROLE: X / Y / B]"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ThemeRef.style_label(title, 18, ThemeRef.TEXT_MAIN, true, 3)
	hdr.add_child(title)

	_cards_row = HBoxContainer.new()
	_cards_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_cards_row.add_theme_constant_override("separation", 16)
	_cards_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(_cards_row)


func _create_card_widget(idx: int, card: Dictionary) -> Dictionary:
	var accent := Color.from_string(str(card.get("color_hex", "#00F0FF")), ThemeRef.CYAN)
	var aura := StyleBoxFlat.new()
	aura.bg_color = Color(0.0, 0.941, 1.0, 0.06)
	aura.border_color = Color(accent.r, accent.g, accent.b, 0.45)
	aura.set_border_width_all(2); aura.set_corner_radius_all(6); aura.set_content_margin_all(5)
	aura.shadow_size = 6; aura.shadow_color = Color(accent.r, accent.g, accent.b, 0.22)

	var wrapper := PanelContainer.new()
	wrapper.add_theme_stylebox_override("panel", aura)

	var btn := Button.new()
	btn.custom_minimum_size = Vector2(284.0, 304.0)
	btn.focus_mode = Control.FOCUS_ALL

	var style := ThemeRef.panel_style(accent, Color(0.035, 0.070, 0.160, 0.94), 2, 0)
	var hover := ThemeRef.panel_style(ThemeRef.AMBER, Color(0.055, 0.120, 0.240, 0.98), 2, 0)
	btn.add_theme_stylebox_override("normal", style)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("focus", hover)

	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 22); margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_right", 16); margin.add_theme_constant_override("margin_bottom", 14)
	btn.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var shortcut_hint := "[1/X]" if idx == 0 else ("[2/Y]" if idx == 1 else "[3/B]")
	var badge := WidgetsRef.make_pill_badge("%s %s  •  NV %d/%d" % [shortcut_hint, str(card.get("rarity_label", "Comum")).to_upper(), int(card.get("next_stack", 1)), int(card.get("max_stacks", 10))], accent)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(badge)

	var name_lbl := Label.new()
	name_lbl.text = str(card.get("title", "Melhoria"))
	name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ThemeRef.style_label(name_lbl, 18, ThemeRef.TEXT_MAIN, true, 3)
	vbox.add_child(name_lbl)

	var desc := Label.new()
	desc.text = str(card.get("description", ""))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ThemeRef.style_label(desc, 14, ThemeRef.TEXT_MUTED, false, 2)
	vbox.add_child(desc)

	var confirm_btn := WidgetsRef.make_action_button("CONFIRMAR", "amber" if idx == 1 else "cyan", Vector2(0.0, 36.0))
	confirm_btn.focus_mode = Control.FOCUS_NONE
	confirm_btn.pressed.connect(func() -> void: select_card(idx))
	vbox.add_child(confirm_btn)

	btn.focus_entered.connect(func() -> void: _set_selected_index(idx))
	btn.mouse_entered.connect(func() -> void: _set_selected_index(idx))
	btn.pressed.connect(func() -> void: _set_selected_index(idx))
	wrapper.add_child(btn)
	return {"wrapper": wrapper, "button": btn, "confirm": confirm_btn, "aura": aura}
