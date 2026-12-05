class_name HUDBossBar
extends Control
## Fixed top Dot-Z HUD boss health bar with skewed segmented shader fill and Amber -> Crimson Enrage state.

const ThemeRef := preload("res://scripts/game/dotz_ui_theme.gd")
const WidgetsRef := preload("res://scripts/game/dotz_ui_widgets.gd")

var _frame: PanelContainer
var _title_lbl: Label
var _hp_bar: ProgressBar
var _hp_lbl: Label
var _boss_name: String = ""
var _wave: int = 5
var _built: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_ensure_ui()


func build() -> void:
	_ensure_ui()


func bind_boss(boss: Node, wave: int, display_name: String) -> void:
	_ensure_ui()
	_wave = wave
	_boss_name = display_name.to_upper()
	_title_lbl.text = "BOSS ORBITAL: %s — ONDA %d" % [_boss_name, _wave]
	ThemeRef.style_label(_title_lbl, 13, ThemeRef.AMBER.lightened(0.25), true, 3)
	WidgetsRef.set_bar_color(_hp_bar, ThemeRef.AMBER)
	if _frame != null:
		_frame.add_theme_stylebox_override("panel", ThemeRef.panel_style(Color(ThemeRef.AMBER.r, ThemeRef.AMBER.g, ThemeRef.AMBER.b, 0.85), Color(0.04, 0.06, 0.14, 0.84), 1, 8))
	visible = true
	if boss != null:
		if "max_hp" in boss and "current_hp" in boss:
			on_hp_updated(float(boss.get("current_hp")), float(boss.get("max_hp")))
		if boss.has_signal("hp_updated") and not boss.is_connected("hp_updated", on_hp_updated):
			boss.connect("hp_updated", on_hp_updated)
		if boss.has_signal("enraged") and not boss.is_connected("enraged", _on_boss_enraged):
			boss.connect("enraged", _on_boss_enraged)
		if boss.has_signal("died") and not boss.is_connected("died", _on_boss_died_signal):
			boss.connect("died", _on_boss_died_signal)


func on_hp_updated(cur: float, mx: float) -> void:
	_ensure_ui()
	_hp_bar.max_value = maxf(1.0, mx)
	_hp_bar.value = clampf(cur, 0.0, mx)
	_hp_lbl.text = "%d / %d HP" % [roundi(cur), roundi(mx)]


func on_enraged() -> void:
	_ensure_ui()
	_title_lbl.text = "BOSS ORBITAL [ENRAGE]: %s — ONDA %d" % [_boss_name, _wave]
	ThemeRef.style_label(_title_lbl, 13, ThemeRef.CRIMSON.lightened(0.20), true, 3)
	WidgetsRef.set_bar_color(_hp_bar, ThemeRef.CRIMSON)
	if _frame != null:
		_frame.add_theme_stylebox_override("panel", ThemeRef.panel_style(Color(ThemeRef.CRIMSON.r, ThemeRef.CRIMSON.g, ThemeRef.CRIMSON.b, 0.90), Color(0.09, 0.04, 0.10, 0.88), 2, 8))


func on_boss_died() -> void:
	visible = false


func _on_boss_enraged(_id: String, _salvo: int) -> void:
	on_enraged()


func _on_boss_died_signal(_e: Node3D, _id: String, _xp: int, _sc: int, _dc: float, _pos: Vector3) -> void:
	on_boss_died()


func _ensure_ui() -> void:
	if _built:
		return
	_built = true
	set_anchors_preset(Control.PRESET_CENTER_TOP)
	offset_left = -275.0
	offset_right = 275.0
	offset_top = 84.0
	offset_bottom = 142.0

	_frame = PanelContainer.new()
	_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_frame.add_theme_stylebox_override("panel", ThemeRef.panel_style(Color(ThemeRef.AMBER.r, ThemeRef.AMBER.g, ThemeRef.AMBER.b, 0.85), Color(0.04, 0.06, 0.14, 0.84), 1, 8))
	add_child(_frame)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	_frame.add_child(vbox)

	var row := HBoxContainer.new()
	vbox.add_child(row)
	_title_lbl = Label.new()
	_title_lbl.text = "BOSS ORBITAL"
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ThemeRef.style_label(_title_lbl, 13, ThemeRef.AMBER.lightened(0.25), true, 3)
	row.add_child(_title_lbl)

	_hp_lbl = Label.new()
	_hp_lbl.text = "950 / 950 HP"
	ThemeRef.style_label(_hp_lbl, 12, ThemeRef.TEXT_MAIN, false, 2)
	row.add_child(_hp_lbl)

	_hp_bar = WidgetsRef.make_segmented_bar(Vector2(520.0, 14.0), 950.0, ThemeRef.AMBER, 24)
	vbox.add_child(_hp_bar)
