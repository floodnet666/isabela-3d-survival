class_name ExploreHUDWidgets
extends RefCounted
## Modularizes Phase 3 HUD widgets: 7-slot HUDWeaponBar, XP bar, CompassBar, Discovery/Boundary banners, UpgradeModalUI, ExploreMapModalUI.

const HUDWeaponBarRef := preload("res://scripts/game/hud_weapon_bar.gd")
const UpgradeModalRef := preload("res://scripts/game/upgrade_modal_ui.gd")
const CompassBarRef := preload("res://scripts/game/explore_compass_bar.gd")
const MapModalRef := preload("res://scripts/game/explore_map_modal_ui.gd")
const HUDBossBarRef := preload("res://scripts/game/hud_boss_bar.gd")

var weapon_bar: HUDWeaponBarRef
var compass_bar: CompassBarRef
var upgrade_modal: UpgradeModalRef
var map_modal: MapModalRef
var boss_bar: HUDBossBarRef
var interact_lbl: Label
var xp_bar: ProgressBar
var xp_lbl: Label
var banner_lbl: Label
var boundary_lbl: Label
var _banner_left: float = 0.0


func build_into(hud: CanvasLayer) -> void:
	compass_bar = CompassBarRef.new()
	hud.add_child(compass_bar)

	var xp_box := VBoxContainer.new()
	xp_box.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	xp_box.offset_left = 300.0; xp_box.offset_right = -40.0
	xp_box.offset_top = -134.0; xp_box.offset_bottom = -108.0
	xp_box.add_theme_constant_override("separation", 2)
	hud.add_child(xp_box)

	xp_lbl = Label.new()
	xp_lbl.text = "NÍVEL 1  •  0 / 80 XP"
	xp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	xp_lbl.add_theme_font_size_override("font_size", 12)
	xp_lbl.add_theme_color_override("font_color", Color(0.84, 0.94, 1.0))
	xp_lbl.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.06, 0.92))
	xp_lbl.add_theme_constant_override("outline_size", 3)
	xp_box.add_child(xp_lbl)

	xp_bar = ProgressBar.new()
	xp_bar.custom_minimum_size = Vector2(0.0, 8.0)
	xp_bar.max_value = 80.0; xp_bar.value = 0.0; xp_bar.show_percentage = false
	xp_box.add_child(xp_bar)

	weapon_bar = HUDWeaponBarRef.new()
	weapon_bar.build()
	hud.add_child(weapon_bar)

	banner_lbl = Label.new()
	banner_lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	banner_lbl.offset_left = -340.0; banner_lbl.offset_right = 340.0
	banner_lbl.offset_top = 164.0; banner_lbl.offset_bottom = 204.0
	banner_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_lbl.add_theme_font_size_override("font_size", 23)
	banner_lbl.add_theme_color_override("font_color", Color(1.0, 0.85, 0.34))
	banner_lbl.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.04, 0.95))
	banner_lbl.add_theme_constant_override("outline_size", 5)
	banner_lbl.visible = false
	hud.add_child(banner_lbl)

	boundary_lbl = Label.new()
	boundary_lbl.text = "⚠ TEMPESTADE RADIOATIVA — RETORNE AO SETOR ⚠"
	boundary_lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	boundary_lbl.offset_left = -280.0; boundary_lbl.offset_right = 280.0
	boundary_lbl.offset_top = 202.0; boundary_lbl.offset_bottom = 230.0
	boundary_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boundary_lbl.add_theme_font_size_override("font_size", 16)
	boundary_lbl.add_theme_color_override("font_color", Color(1.0, 0.32, 0.24))
	boundary_lbl.add_theme_color_override("font_outline_color", Color(0.03, 0.01, 0.01, 0.95))
	boundary_lbl.add_theme_constant_override("outline_size", 4)
	boundary_lbl.visible = false
	hud.add_child(boundary_lbl)

	upgrade_modal = UpgradeModalRef.new()
	upgrade_modal.z_index = 30
	hud.add_child(upgrade_modal)

	map_modal = MapModalRef.new()
	map_modal.z_index = 30
	hud.add_child(map_modal)

	boss_bar = HUDBossBarRef.new()
	boss_bar.build()
	boss_bar.offset_top = 110.0; boss_bar.offset_bottom = 160.0
	hud.add_child(boss_bar)

	interact_lbl = Label.new()
	interact_lbl.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	interact_lbl.offset_left = -260.0; interact_lbl.offset_right = 260.0
	interact_lbl.offset_top = -182.0; interact_lbl.offset_bottom = -152.0
	interact_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	interact_lbl.add_theme_font_size_override("font_size", 18)
	interact_lbl.add_theme_color_override("font_color", Color(0.95, 0.96, 1.0))
	interact_lbl.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.06, 0.95))
	interact_lbl.add_theme_constant_override("outline_size", 4)
	interact_lbl.visible = false
	hud.add_child(interact_lbl)


func tick_banner(delta: float) -> void:
	if _banner_left > 0.0:
		_banner_left = maxf(0.0, _banner_left - delta)
		if banner_lbl != null:
			banner_lbl.visible = _banner_left > 0.0


func show_banner(text: String, duration_s: float = 3.0, col: Color = Color(1.0, 0.85, 0.34)) -> void:
	if banner_lbl == null:
		return
	banner_lbl.text = text
	banner_lbl.add_theme_color_override("font_color", col)
	banner_lbl.visible = true
	_banner_left = duration_s


func set_boundary_warning(alpha: float) -> void:
	if boundary_lbl == null:
		return
	boundary_lbl.visible = alpha > 0.01
	boundary_lbl.modulate.a = clampf(0.45 + alpha * 0.55, 0.0, 1.0)


func update_xp(xp: int, next_xp: int, lvl: int) -> void:
	if xp_bar != null:
		xp_bar.max_value = maxf(1.0, float(next_xp))
		xp_bar.value = float(xp)
	if xp_lbl != null:
		xp_lbl.text = "NÍVEL %d  •  %d / %d XP" % [lvl, xp, next_xp]


func refresh_weapons(loadout: Variant) -> void:
	if weapon_bar != null and loadout != null:
		weapon_bar.refresh(loadout)


func refresh_compass(player_pos: Vector3, yaw: float, pois: Array[Dictionary]) -> void:
	if compass_bar != null:
		compass_bar.update_compass(player_pos, yaw, pois)


func set_interact_prompt(txt: String) -> void:
	if interact_lbl == null: return
	interact_lbl.text = txt
	interact_lbl.visible = not txt.is_empty()


func is_blocking_pause() -> bool:
	return (upgrade_modal != null and upgrade_modal.visible) or (map_modal != null and map_modal.visible)
