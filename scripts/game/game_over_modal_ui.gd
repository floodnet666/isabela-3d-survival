class_name GameOverModalUI
extends ColorRect
## Dot-Z Defeated Game Over summary modal with crimson double-hexagon crest, hazard bars, stats & upgrade badges.

const ThemeRef := preload("res://scripts/game/dotz_ui_theme.gd")
const WidgetsRef := preload("res://scripts/game/dotz_ui_widgets.gd")
const BackdropRef := preload("res://scripts/game/dotz_ui_backdrop.gd")

signal restart_requested()
signal menu_requested()

const WEAPON_LABELS := {
	"pistol": "Pistola Tática", "sniper": "Rifle Sniper", "shotgun": "Escopeta Tática",
	"rocket_launcher": "Lança-Foguetes", "rocket_direct": "Lança-Foguetes", "rocket_splash": "Lança-Foguetes",
	"katana": "Katana Térmica", "laser_gun": "Rifle Laser", "smg": "SMG Automática",
	"deflected_plasma": "Deflexão de Plasma", "barrel_explode": "Barris de Plasma",
}

var _subtitle_lbl: Label
var _stats_grid: GridContainer
var _upgrades_box: HFlowContainer
var _restart_btn: Button
var _menu_btn: Button
var _built: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	ensure_built()


func ensure_built() -> void:
	if _built:
		return
	_built = true
	BackdropRef.apply_modal_backdrop(self, true)
	ThemeRef.apply_theme(self)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(680.0, 520.0)
	WidgetsRef.attach_panel_fx(panel, ThemeRef.CRIMSON, 6.0, 0.24)
	center.add_child(panel)

	var margin := MarginContainer.new()
	for s in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(s, 26)
	panel.add_child(margin)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 12)
	margin.add_child(root_v)

	var crest_box := CenterContainer.new()
	crest_box.add_child(WidgetsRef.make_hex_crest("res://assets/ui/dotz/hex_crest_crimson.svg", 72.0))
	root_v.add_child(crest_box)

	var title_row := HBoxContainer.new()
	title_row.alignment = BoxContainer.ALIGNMENT_CENTER
	title_row.add_theme_constant_override("separation", 16)
	root_v.add_child(title_row)
	var bar_l := WidgetsRef.make_hazard_divider(ThemeRef.CRIMSON, 4.0)
	bar_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; bar_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_row.add_child(bar_l)
	var title := Label.new()
	title.text = "VOCÊ MORREU"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ThemeRef.style_label(title, 32, ThemeRef.CRIMSON.lightened(0.15), true, 4)
	title_row.add_child(title)
	var bar_r := WidgetsRef.make_hazard_divider(ThemeRef.CRIMSON, 4.0)
	bar_r.size_flags_horizontal = Control.SIZE_EXPAND_FILL; bar_r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_row.add_child(bar_r)

	_subtitle_lbl = Label.new()
	_subtitle_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ThemeRef.style_label(_subtitle_lbl, 14, ThemeRef.AMBER.lightened(0.25), true, 2)
	root_v.add_child(_subtitle_lbl)

	root_v.add_child(HSeparator.new())

	_stats_grid = GridContainer.new()
	_stats_grid.columns = 2
	_stats_grid.add_theme_constant_override("h_separation", 24)
	_stats_grid.add_theme_constant_override("v_separation", 8)
	root_v.add_child(_stats_grid)

	var upg_title := Label.new()
	upg_title.text = "MELHORIAS ADQUIRIDAS"
	ThemeRef.style_label(upg_title, 13, ThemeRef.CYAN, true, 2)
	root_v.add_child(upg_title)

	_upgrades_box = HFlowContainer.new()
	_upgrades_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_upgrades_box.add_theme_constant_override("h_separation", 8)
	_upgrades_box.add_theme_constant_override("v_separation", 6)
	root_v.add_child(_upgrades_box)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 18)
	root_v.add_child(btn_row)

	_restart_btn = WidgetsRef.make_action_button("JOGAR NOVAMENTE", "crimson", Vector2(220.0, 44.0))
	_restart_btn.pressed.connect(func() -> void: restart_requested.emit())
	btn_row.add_child(_restart_btn)

	_menu_btn = WidgetsRef.make_action_button("MENU PRINCIPAL", "secondary", Vector2(210.0, 44.0))
	_menu_btn.pressed.connect(func() -> void: menu_requested.emit())
	btn_row.add_child(_menu_btn)


func show_summary(summary: Dictionary) -> void:
	ensure_built()
	var wave := int(summary.get("wave", 1))
	var lvl := int(summary.get("level", 1))
	_subtitle_lbl.text = "ONDA ALCANÇADA: %d   •   NÍVEL %d" % [wave, lvl]

	for c in _stats_grid.get_children(): c.queue_free()
	var sec := int(summary.get("elapsed_s", 0.0))
	var kills := int(summary.get("kills", 0))
	var ks := int(summary.get("kills_small", 0))
	var kt := int(summary.get("kills_tall", 0))
	var fav_id := str(summary.get("favorite_weapon", "—"))
	var fav_name := str(WEAPON_LABELS.get(fav_id, fav_id))
	var fav_dmg := roundi(float(summary.get("favorite_weapon_dmg", 0.0)))

	_add_stat_row("Tempo Sobrevivido", "%02d:%02d" % [sec / 60, sec % 60], ThemeRef.TEXT_MAIN)
	_add_stat_row("Pontuação Final", "%d pts" % int(summary.get("score", 0)), ThemeRef.CYAN)
	_add_stat_row("Abates Totais", "%d (%d Batedores / %d Sentinelas)" % [kills, ks, kt], ThemeRef.TEXT_MAIN)
	_add_stat_row("Dano Total Causado", "%d" % roundi(float(summary.get("total_damage", 0.0))), ThemeRef.AMBER.lightened(0.2))
	_add_stat_row("Arma Mais Letal", "%s (%d dmg)" % [fav_name, fav_dmg] if fav_id != "—" else "—", ThemeRef.AMBER.lightened(0.2))

	for c in _upgrades_box.get_children(): c.queue_free()
	var upgs: Dictionary = summary.get("upgrades", {})
	if upgs.is_empty():
		var none_lbl := Label.new()
		none_lbl.text = "Nenhum upgrade coletado nesta corrida."
		ThemeRef.style_label(none_lbl, 13, ThemeRef.TEXT_MUTED, false, 2)
		_upgrades_box.add_child(none_lbl)
	else:
		for uid in upgs.keys():
			_upgrades_box.add_child(WidgetsRef.make_pill_badge("%s ×%d" % [str(uid).replace("_", " ").capitalize(), int(upgs[uid])], ThemeRef.CYAN))

	visible = true
	if is_inside_tree() and _restart_btn != null: _restart_btn.grab_focus()


func hide_modal() -> void: visible = false
func get_restart_button() -> Button: return _restart_btn
func get_menu_button() -> Button: return _menu_btn


func _add_stat_row(k: String, v: String, val_col: Color) -> void:
	var kl := Label.new(); kl.text = k + ":"
	ThemeRef.style_label(kl, 14, ThemeRef.TEXT_MUTED, false, 2)
	_stats_grid.add_child(kl)
	var vl := Label.new(); vl.text = v
	vl.size_flags_horizontal = Control.SIZE_EXPAND_FILL; vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ThemeRef.style_label(vl, 14, val_col, true, 2)
	_stats_grid.add_child(vl)
