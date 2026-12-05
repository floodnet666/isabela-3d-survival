class_name ExploreHUDWidgets
extends RefCounted
## Modularizes Dot-Z Explore HUD widgets: 7-slot HUDWeaponBar, skewed XP bar, CompassBar, banners, Upgrade & Map modals.

const HUDWeaponBarRef := preload("res://scripts/game/hud_weapon_bar.gd")
const UpgradeModalRef := preload("res://scripts/game/upgrade_modal_ui.gd")
const CompassBarRef := preload("res://scripts/game/explore_compass_bar.gd")
const MapModalRef := preload("res://scripts/game/explore_map_modal_ui.gd")
const HUDBossBarRef := preload("res://scripts/game/hud_boss_bar.gd")
const ThemeRef := preload("res://scripts/game/dotz_ui_theme.gd")
const WidgetsRef := preload("res://scripts/game/dotz_ui_widgets.gd")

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
	xp_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	xp_box.offset_left = -425.0; xp_box.offset_right = 425.0
	xp_box.offset_top = -134.0; xp_box.offset_bottom = -104.0
	xp_box.add_theme_constant_override("separation", 2)
	hud.add_child(xp_box)

	xp_lbl = Label.new()
	xp_lbl.text = "NÍVEL 1  •  0 / 80 XP"
	xp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ThemeRef.style_label(xp_lbl, 12, ThemeRef.CYAN.lightened(0.30), false, 3)
	xp_box.add_child(xp_lbl)

	xp_bar = WidgetsRef.make_segmented_bar(Vector2(0.0, 9.0), 80.0, ThemeRef.CYAN, 24, 0.0)
	xp_box.add_child(xp_bar)

	weapon_bar = HUDWeaponBarRef.new()
	weapon_bar.build()
	hud.add_child(weapon_bar)

	banner_lbl = Label.new()
	banner_lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	banner_lbl.offset_left = -340.0; banner_lbl.offset_right = 340.0
	banner_lbl.offset_top = 166.0; banner_lbl.offset_bottom = 206.0
	banner_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ThemeRef.style_label(banner_lbl, 22, ThemeRef.CYAN, true, 5)
	banner_lbl.visible = false
	hud.add_child(banner_lbl)

	boundary_lbl = Label.new()
	boundary_lbl.text = "⚠ TEMPESTADE RADIOATIVA — RETORNE AO SETOR ⚠"
	boundary_lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	boundary_lbl.offset_left = -280.0; boundary_lbl.offset_right = 280.0
	boundary_lbl.offset_top = 204.0; boundary_lbl.offset_bottom = 232.0
	boundary_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ThemeRef.style_label(boundary_lbl, 15, ThemeRef.CRIMSON, true, 4)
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
	boss_bar.offset_top = 112.0; boss_bar.offset_bottom = 170.0
	hud.add_child(boss_bar)

	interact_lbl = Label.new()
	interact_lbl.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	interact_lbl.offset_left = -260.0; interact_lbl.offset_right = 260.0
	interact_lbl.offset_top = -182.0; interact_lbl.offset_bottom = -152.0
	interact_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ThemeRef.style_label(interact_lbl, 17, ThemeRef.CYAN.lightened(0.35), true, 4)
	interact_lbl.visible = false
	hud.add_child(interact_lbl)


func tick_banner(delta: float) -> void:
	if _banner_left > 0.0:
		_banner_left = maxf(0.0, _banner_left - delta)
		if banner_lbl != null:
			banner_lbl.visible = _banner_left > 0.0


func show_banner(text: String, duration_s: float = 3.0, col: Color = Color(0.0, 0.941, 1.0)) -> void:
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
