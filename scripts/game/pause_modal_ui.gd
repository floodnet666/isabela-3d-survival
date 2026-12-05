class_name PauseModalUI
extends ColorRect
## Dot-Z In-Game Pause modal with Resume, Save Exploration, Look-Dev Studio, Settings, Restart, and Main Menu.

const ThemeRef := preload("res://scripts/game/dotz_ui_theme.gd")
const WidgetsRef := preload("res://scripts/game/dotz_ui_widgets.gd")
const BackdropRef := preload("res://scripts/game/dotz_ui_backdrop.gd")

signal resume_requested()
signal save_requested()
signal settings_requested()
signal restart_requested()
signal menu_requested()

var _stats_lbl: Label
var _upgrades_lbl: Label
var _resume_btn: Button
var _save_btn: Button
var _lookdev_btn: Button
var _settings_btn: Button
var _restart_btn: Button
var _menu_btn: Button
var _center: CenterContainer
var _lookdev_modal: ColorRect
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

	_center = CenterContainer.new()
	_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(490.0, 460.0)
	WidgetsRef.attach_panel_fx(panel, ThemeRef.CYAN, 5.0, 0.24)
	_center.add_child(panel)

	var margin := MarginContainer.new()
	for s in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(s, 26)
	panel.add_child(margin)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	margin.add_child(v)

	var hdr := HBoxContainer.new()
	hdr.alignment = BoxContainer.ALIGNMENT_CENTER
	hdr.add_theme_constant_override("separation", 10)
	v.add_child(hdr)
	hdr.add_child(WidgetsRef.make_hex_crest("res://assets/ui/dotz/hex_crest_cyan.svg", 36.0))
	var title := Label.new()
	title.text = "PAUSADO"
	ThemeRef.style_label(title, 24, ThemeRef.CYAN, true, 3)
	hdr.add_child(title)

	_stats_lbl = Label.new()
	_stats_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ThemeRef.style_label(_stats_lbl, 14, ThemeRef.TEXT_MAIN, false, 2)
	v.add_child(_stats_lbl)

	_upgrades_lbl = Label.new()
	_upgrades_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_upgrades_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ThemeRef.style_label(_upgrades_lbl, 12, ThemeRef.TEXT_MUTED, false, 2)
	v.add_child(_upgrades_lbl)

	v.add_child(HSeparator.new())

	_resume_btn = WidgetsRef.make_action_button("CONTINUAR", "cyan", Vector2(0.0, 40.0))
	_resume_btn.pressed.connect(func() -> void: resume_requested.emit())
	v.add_child(_resume_btn)

	_save_btn = WidgetsRef.make_action_button("SALVAR EXPLORAÇÃO", "cyan", Vector2(0.0, 38.0))
	_save_btn.visible = false
	_save_btn.pressed.connect(func() -> void: save_requested.emit())
	v.add_child(_save_btn)

	_lookdev_btn = WidgetsRef.make_action_button("VISUAL & LOOK-DEV (ISABELA)", "secondary", Vector2(0.0, 38.0))
	_lookdev_btn.pressed.connect(_open_lookdev_ingame)
	v.add_child(_lookdev_btn)

	_settings_btn = WidgetsRef.make_action_button("CONFIGURAÇÕES", "secondary", Vector2(0.0, 38.0))
	_settings_btn.pressed.connect(func() -> void: settings_requested.emit())
	v.add_child(_settings_btn)

	_restart_btn = WidgetsRef.make_action_button("REINICIAR PARTIDA", "amber", Vector2(0.0, 38.0))
	_restart_btn.pressed.connect(func() -> void: restart_requested.emit())
	v.add_child(_restart_btn)

	_menu_btn = WidgetsRef.make_action_button("MENU PRINCIPAL", "crimson", Vector2(0.0, 38.0))
	_menu_btn.pressed.connect(func() -> void: menu_requested.emit())
	v.add_child(_menu_btn)


func show_pause(wave: int, kills: int, score: int, upgrades: Dictionary = {}) -> void:
	ensure_built()
	_stats_lbl.text = "Onda %d  •  Abates: %d  •  Pontos: %d" % [wave, kills, score]
	if upgrades.is_empty():
		_upgrades_lbl.text = "Upgrades ativos: Nenhum"
	else:
		var parts: Array[String] = []
		for k in upgrades.keys():
			parts.append("%s ×%d" % [str(k).replace("_", " ").capitalize(), int(upgrades[k])])
		_upgrades_lbl.text = "Upgrades: " + ", ".join(parts)
	visible = true
	if is_inside_tree() and _resume_btn != null:
		_resume_btn.grab_focus()


func hide_modal() -> void:
	if _lookdev_modal != null: _lookdev_modal.visible = false
	if _center != null: _center.visible = true
	visible = false


func _open_lookdev_ingame() -> void:
	if _lookdev_modal == null:
		_lookdev_modal = preload("res://scripts/game/skin_selector_modal_ui.gd").new()
		_lookdev_modal.name = "InGameLookDevModal"
		_lookdev_modal.closed.connect(func() -> void:
			if _center != null: _center.visible = true
			focus_default()
		)
		add_child(_lookdev_modal)
	if _center != null: _center.visible = false
	_lookdev_modal.call("open")


func focus_default() -> void:
	if is_inside_tree() and _resume_btn != null: _resume_btn.grab_focus()
func set_save_enabled(enabled: bool) -> void:
	ensure_built()
	if _save_btn != null: _save_btn.visible = enabled
func get_save_button() -> Button: return _save_btn
func get_buttons() -> Array[Button]: return [_resume_btn, _settings_btn, _restart_btn, _menu_btn]
