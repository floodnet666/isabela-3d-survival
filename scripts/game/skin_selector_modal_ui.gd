class_name SkinSelectorModalUI
extends ColorRect
## Dot-Z Look-Dev & Archetype Studio (Main Menu + Pause In-Game) with holographic preview stage & 4 tabs.

const BalanceDBRef := preload("res://scripts/game/balance_db.gd")
const SettingsManagerRef := preload("res://scripts/game/settings_manager.gd")
const StoreRef := preload("res://scripts/game/lookdev_profile_store.gd")
const ApplierRef := preload("res://scripts/game/lookdev_applier.gd")
const PreviewRigRef := preload("res://scripts/game/lookdev_preview_rig.gd")
const PanelBuilderRef := preload("res://scripts/game/lookdev_panel_builder.gd")
const SkinHelperRef := preload("res://scripts/game/player_skin_helper.gd")
const ThemeRef := preload("res://scripts/game/dotz_ui_theme.gd")
const WidgetsRef := preload("res://scripts/game/dotz_ui_widgets.gd")
const BackdropRef := preload("res://scripts/game/dotz_ui_backdrop.gd")

signal closed()

var _db: BalanceDBRef
var _preview: PreviewRigRef
var _tabs: TabContainer
var _skin_list: VBoxContainer
var _info_title: Label
var _buff_lbl: Label
var _debuff_lbl: Label
var _status_lbl: Label
var _helmet_opt: OptionButton
var _qa_check: CheckBox
var _close_btn: Button
var _profile: Dictionary = {}
var _built: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_ensure_ui()


func open() -> void:
	_ensure_ui()
	_profile = StoreRef.load_profile()
	_rebuild_lookdev_tabs()
	_refresh_skin_ui()
	_reload_preview_character()
	visible = true
	if _close_btn != null and is_inside_tree():
		_close_btn.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("pause"):
		_save_and_close()
		get_viewport().set_input_as_handled()


func _ensure_ui() -> void:
	if _built:
		return
	_built = true
	process_mode = Node.PROCESS_MODE_ALWAYS
	_db = BalanceDBRef.new()
	_db.load_from_file("res://data/game_balance.json")
	_profile = StoreRef.load_profile()

	BackdropRef.apply_modal_backdrop(self)
	ThemeRef.apply_theme(self)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(1100.0, 640.0)
	WidgetsRef.attach_panel_fx(panel, ThemeRef.CYAN, 0.0, 0.22)
	center.add_child(panel)

	var margin := MarginContainer.new()
	for s in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(s, 20)
	panel.add_child(margin)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 12)
	margin.add_child(root_v)

	var hdr_row := HBoxContainer.new()
	hdr_row.add_theme_constant_override("separation", 12)
	root_v.add_child(hdr_row)
	hdr_row.add_child(WidgetsRef.make_back_button(_save_and_close))
	var hdr := Label.new()
	hdr.text = "ISABELA  •  ESTÚDIO LOOK-DEV (METAHUMAN SHADERS) & ARQUÉTIPOS"
	hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ThemeRef.style_label(hdr, 18, ThemeRef.TEXT_MAIN, true, 3)
	hdr_row.add_child(hdr)
	hdr_row.add_child(WidgetsRef.make_stat_counter("LOOK-DEV", "SYNC", ThemeRef.CYAN))

	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 16)
	root_v.add_child(split)

	var stage_card := PanelContainer.new()
	stage_card.custom_minimum_size = Vector2(440.0, 0.0)
	WidgetsRef.attach_panel_fx(stage_card, ThemeRef.CYAN, 0.0, 0.14)
	split.add_child(stage_card)

	var stage_box := VBoxContainer.new(); stage_box.add_theme_constant_override("separation", 4); stage_card.add_child(stage_box)
	_preview = PreviewRigRef.new(); _preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preview.custom_minimum_size = Vector2(430.0, 0.0); _preview.ensure_built(); stage_box.add_child(_preview)
	var ped := TextureRect.new(); ped.custom_minimum_size = Vector2(0.0, 52.0)
	ped.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; ped.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ped.texture = ThemeRef.load_svg("res://assets/ui/dotz/pedestal_holo.svg"); stage_box.add_child(ped)

	_tabs = TabContainer.new()
	_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_child(_tabs)

	_build_skins_tab()
	_rebuild_lookdev_tabs()

	var footer := HBoxContainer.new(); footer.add_theme_constant_override("separation", 12); root_v.add_child(footer)
	var reset_btn := WidgetsRef.make_action_button("RESETAR LOOK-DEV", "secondary", Vector2(190.0, 38.0))
	reset_btn.pressed.connect(_on_reset_lookdev); footer.add_child(reset_btn)
	var spacer := Control.new(); spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL; footer.add_child(spacer)
	_close_btn = WidgetsRef.make_action_button("SALVAR & APLICAR [ESC]", "cyan", Vector2(240.0, 38.0))
	_close_btn.pressed.connect(_save_and_close); footer.add_child(_close_btn)


func _build_skins_tab() -> void:
	var tab := VBoxContainer.new()
	tab.name = "Traje & Capacete"
	tab.add_theme_constant_override("separation", 10)
	_tabs.add_child(tab)

	var hbox := HBoxContainer.new()
	hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hbox.add_theme_constant_override("separation", 14)
	tab.add_child(hbox)

	var list_scroll := ScrollContainer.new()
	list_scroll.custom_minimum_size = Vector2(236.0, 0.0)
	hbox.add_child(list_scroll)
	_skin_list = VBoxContainer.new()
	_skin_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_skin_list.add_theme_constant_override("separation", 6)
	list_scroll.add_child(_skin_list)

	var detail_card := PanelContainer.new()
	detail_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	WidgetsRef.attach_panel_fx(detail_card, ThemeRef.CYAN, 0.0, 0.12)
	hbox.add_child(detail_card)

	var dm := MarginContainer.new()
	for s in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		dm.add_theme_constant_override(s, 14)
	detail_card.add_child(dm)

	var detail := VBoxContainer.new()
	detail.add_theme_constant_override("separation", 10)
	dm.add_child(detail)

	_info_title = Label.new()
	ThemeRef.style_label(_info_title, 20, ThemeRef.TEXT_MAIN, true, 3)
	detail.add_child(_info_title)

	_status_lbl = Label.new()
	ThemeRef.style_label(_status_lbl, 12, ThemeRef.CYAN, false, 2)
	detail.add_child(_status_lbl)

	_buff_lbl = Label.new()
	_buff_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ThemeRef.style_label(_buff_lbl, 14, ThemeRef.LIME, false, 2)
	detail.add_child(_buff_lbl)

	_debuff_lbl = Label.new()
	_debuff_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ThemeRef.style_label(_debuff_lbl, 14, ThemeRef.CRIMSON.lightened(0.20), false, 2)
	detail.add_child(_debuff_lbl)

	detail.add_child(HSeparator.new())

	var h_row := HBoxContainer.new()
	h_row.add_theme_constant_override("separation", 10)
	detail.add_child(h_row)
	var h_lbl := Label.new(); h_lbl.text = "Capacete Tático:"; ThemeRef.style_label(h_lbl, 14, ThemeRef.TEXT_MAIN, false, 2); h_row.add_child(h_lbl)
	_helmet_opt = OptionButton.new()
	_helmet_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_helmet_opt.add_item("Sem Capacete", 0)
	_helmet_opt.add_item("Capacete A (SM_Helmet_A)", 1)
	_helmet_opt.add_item("Capacete B (SM_Helmet_B)", 2)
	_helmet_opt.item_selected.connect(_on_helmet_selected)
	h_row.add_child(_helmet_opt)

	_qa_check = CheckBox.new()
	_qa_check.text = "  Modo QA: Liberar Todas as Skins"
	_qa_check.toggled.connect(func(on: bool) -> void:
		SettingsManagerRef.set_val("unlock_all_for_test", on, true)
		_refresh_skin_ui()
	)
	detail.add_child(_qa_check)


func _rebuild_lookdev_tabs() -> void:
	if _tabs == null: return
	var prev_tab := _tabs.current_tab
	while _tabs.get_child_count() > 1:
		var ch := _tabs.get_child(_tabs.get_child_count() - 1)
		_tabs.remove_child(ch); ch.queue_free()
	_tabs.add_child(PanelBuilderRef.build_skin_tab(_profile, _on_profile_changed, _on_preset_selected))
	_tabs.add_child(PanelBuilderRef.build_hair_eye_tab(_profile, _on_profile_changed))
	_tabs.add_child(PanelBuilderRef.build_arkit_physics_tab(_profile, _on_profile_changed, _rebuild_lookdev_tabs))
	_tabs.current_tab = clampi(prev_tab, 0, _tabs.get_tab_count() - 1)


func _refresh_skin_ui() -> void:
	for c in _skin_list.get_children(): c.queue_free()
	var selected := SettingsManagerRef.get_selected_skin()
	var archetypes := _db.get_character_archetypes()
	for sid in archetypes.keys():
		var arch: Dictionary = archetypes[sid]
		var unlocked := SettingsManagerRef.is_skin_unlocked(str(sid))
		var is_sel := (str(sid) == selected)
		var btn := Button.new()
		var prefix := "✓ " if is_sel else ("" if unlocked else "🔒 ")
		btn.text = prefix + str(arch.get("display_name", sid))
		btn.disabled = not unlocked
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.custom_minimum_size = Vector2(0.0, 38.0)
		var col := ThemeRef.CYAN if is_sel else (ThemeRef.SLATE if unlocked else ThemeRef.CRIMSON)
		var bg := Color(0.04, 0.22, 0.34, 0.92) if is_sel else (Color(0.035, 0.075, 0.16, 0.88) if unlocked else Color(0.14, 0.035, 0.08, 0.78))
		btn.add_theme_stylebox_override("normal", ThemeRef.btn_style(col, bg, 2 if is_sel else 1, 12, 6))
		btn.pressed.connect(func() -> void:
			if SettingsManagerRef.select_skin(str(sid)):
				_refresh_skin_ui(); _reload_preview_character(); _apply_skin_to_live_players()
		)
		_skin_list.add_child(btn)

	var sel_arch := _db.get_archetype_cfg(selected)
	_info_title.text = str(sel_arch.get("display_name", selected)).to_upper()
	_status_lbl.text = "STATUS: DESBLOQUEADA E EQUIPADA"
	_buff_lbl.text = "↑ BUFFS: " + str(sel_arch.get("buffs_text", "Nenhum"))
	_debuff_lbl.text = "↓ DEBUFFS: " + str(sel_arch.get("debuffs_text", "Nenhum"))

	var hid := str(SettingsManagerRef.get_val("selected_helmet"))
	_helmet_opt.selected = 1 if hid == "helmet_a" else (2 if hid == "helmet_b" else 0)
	_qa_check.button_pressed = bool(SettingsManagerRef.get_val("unlock_all_for_test"))


func _reload_preview_character() -> void:
	if _preview != null:
		_preview.load_character(SettingsManagerRef.get_selected_skin(), str(SettingsManagerRef.get_val("selected_helmet")), _db, _profile)

func _on_profile_changed() -> void:
	if _preview != null: _preview.apply_live_profile(_profile)
	if is_inside_tree(): ApplierRef.apply_to_active_players(get_tree(), _profile)

func _on_preset_selected(preset_dict: Dictionary) -> void:
	_profile = StoreRef.sanitize_profile(preset_dict); _rebuild_lookdev_tabs(); _on_profile_changed()

func _on_reset_lookdev() -> void:
	_profile = StoreRef.reset_to_defaults(true); _rebuild_lookdev_tabs(); _on_profile_changed()

func _on_helmet_selected(idx: int) -> void:
	var hid := "helmet_a" if idx == 1 else ("helmet_b" if idx == 2 else "none")
	SettingsManagerRef.set_val("selected_helmet", hid, true)
	_reload_preview_character(); _apply_skin_to_live_players()

func _apply_skin_to_live_players() -> void:
	if not is_inside_tree(): return
	var sid := SettingsManagerRef.get_selected_skin()
	var hid := str(SettingsManagerRef.get_val("selected_helmet"))
	for p in get_tree().get_nodes_in_group("player"):
		var pn := p as Node3D
		if pn != null: SkinHelperRef.apply_skin_and_helmet(pn, sid, hid, _db, pn.get_node_or_null("PlayerAnimator"), pn.get_node_or_null("WeaponManager"))

func _save_and_close() -> void:
	StoreRef.save_profile(_profile)
	if is_inside_tree(): ApplierRef.apply_to_active_players(get_tree(), _profile)
	visible = false; closed.emit()
