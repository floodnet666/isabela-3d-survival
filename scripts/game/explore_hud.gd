class_name ExploreHUD
extends CanvasLayer
## Dot-Z Explore Mode HUD: biome/zone header, tactical compass, radar, HP/Shield/XP/7-slot bar, [M] map & modals.

const PauseModalRef := preload("res://scripts/game/pause_modal_ui.gd")
const SettingsModalRef := preload("res://scripts/game/settings_modal_ui.gd")
const GameOverModalRef := preload("res://scripts/game/game_over_modal_ui.gd")
const UpgradeModalRef := preload("res://scripts/game/upgrade_modal_ui.gd")
const HUDCrosshairRef := preload("res://scripts/game/hud_crosshair.gd")
const WidgetsRef := preload("res://scripts/game/explore_hud_widgets.gd")
const CompassRef := preload("res://scripts/game/explore_compass_bar.gd")
const MapModalRef := preload("res://scripts/game/explore_map_modal_ui.gd")
const ThemeRef := preload("res://scripts/game/dotz_ui_theme.gd")
const DotZWidgetsRef := preload("res://scripts/game/dotz_ui_widgets.gd")

signal pause_toggled()
signal save_explore_requested()
signal upgrade_card_selected(index: int)
signal fast_travel_requested(poi: Dictionary, dist_m: float)
signal restart_requested()
signal menu_requested()

var _player: Node3D
var _wm: Node
var _spawner: Node
var _loadout: Variant
var _progression: Variant
var _poi_registry: Variant

var _biome_lbl: Label
var _zone_lbl: Label
var _sector_lbl: Label
var _hp_bar: ProgressBar
var _shield_bar: ProgressBar
var _hp_lbl: Label
var _dash_lbl: Label
var _crosshair: HUDCrosshairRef
var _radar: Control
var _widgets := WidgetsRef.new()
var _pause_modal: PauseModalRef
var _settings_modal: SettingsModalRef
var _game_over_modal: GameOverModalRef
var _accum: float = 0.0
var _built: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	_ensure_ui()


func bind(player: Node3D, world_mgr: Node, spawner: Node = null, loadout: Variant = null, progression: Variant = null, poi_registry: Variant = null, save_cb: Callable = Callable()) -> void:
	_ensure_ui()
	_player = player; _wm = world_mgr; _spawner = spawner
	_loadout = loadout; _progression = progression; _poi_registry = poi_registry
	if _player != null:
		_connect_once(_player, "hp_changed", _on_hp_changed)
		_connect_once(_player, "shield_changed", _on_shield_changed)
		_connect_once(_player, "dash_state_changed", _on_dash_changed)
		_connect_once(_player, "view_mode_changed", _on_view_mode_changed)
		_connect_once(_player, "hit_confirmed", _on_hit_confirmed)
		var cam := _player.get_node_or_null("CameraPivot")
		if _radar != null: _radar.call("bind", _player, cam)
	if _spawner != null and _spawner.has_signal("zone_changed"):
		_connect_once(_spawner, "zone_changed", _on_zone_changed)
		_on_zone_changed(str(_spawner.call("get_current_zone_id")), _spawner.call("get_zone_cfg", str(_spawner.call("get_current_zone_id"))))
	if _progression != null:
		_connect_once(_progression, "xp_changed", _on_xp_changed)
		_widgets.update_xp(int(_progression.get("current_xp")), int(_progression.get("xp_to_next")), int(_progression.get("level")))
	if _widgets.map_modal != null:
		_widgets.map_modal.bind(_wm, _player, _spawner, _poi_registry, save_cb)
	_refresh_hud()


func _connect_once(obj: Object, sig: String, cb: Callable) -> void:
	if obj != null and obj.has_signal(sig) and not obj.is_connected(sig, cb):
		obj.connect(sig, cb)


func show_upgrade_choices(choices: Array) -> void:
	_ensure_ui()
	if _widgets.map_modal != null and _widgets.map_modal.visible:
		_widgets.map_modal.close()
	_widgets.upgrade_modal.show_choices(choices)
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func show_banner(text: String, col: Color = ThemeRef.CYAN, duration_s: float = 2.8) -> void: _ensure_ui(); _widgets.show_banner(text, duration_s, col)
func hide_upgrade_modal() -> void:
	if _widgets.upgrade_modal != null: _widgets.upgrade_modal.hide_modal()
func bind_boss(boss: Node, wave: int, dname: String) -> void:
	_ensure_ui(); if _widgets.boss_bar != null: _widgets.boss_bar.bind_boss(boss, wave, dname)
func hide_boss_bar() -> void:
	if _widgets.boss_bar != null: _widgets.boss_bar.visible = false
func set_interact_prompt(txt: String) -> void: _ensure_ui(); _widgets.set_interact_prompt(txt)
func set_world_events(ev: Variant) -> void:
	_ensure_ui(); if _widgets.compass_bar != null: _widgets.compass_bar.set_world_events(ev)
func get_weapon_slot_count() -> int: return _widgets.weapon_bar.get_slot_count() if _widgets.weapon_bar != null else 0
func get_compass_bar() -> CompassRef: return _widgets.compass_bar
func get_map_modal() -> MapModalRef: return _widgets.map_modal
func get_upgrade_modal() -> UpgradeModalRef: return _widgets.upgrade_modal


func show_paused(paused: bool) -> void:
	_ensure_ui()
	if paused:
		var k := int(_spawner.call("get_kills")) if _spawner != null and _spawner.has_method("get_kills") else 0
		var lvl := int(_progression.get("level")) if _progression != null else 1
		var sc := int(_progression.get("score")) if _progression != null else k * 100
		var upgs: Dictionary = _progression.get("upgrades").get_all_stacks() if (_progression != null and _progression.get("upgrades") != null) else {}
		_pause_modal.show_pause(lvl, k, sc, upgs)
	else:
		_pause_modal.hide_modal()
		if _settings_modal != null: _settings_modal.visible = false


func show_game_over(summary_or_kills: Variant) -> void:
	_ensure_ui()
	_pause_modal.hide_modal()
	if _widgets.map_modal != null: _widgets.map_modal.close()
	var sum: Dictionary = summary_or_kills if summary_or_kills is Dictionary else {
		"wave": 1, "level": int(_progression.get("level")) if _progression != null else 1,
		"kills": int(summary_or_kills), "score": int(summary_or_kills) * 150, "elapsed_s": 0.0, "total_damage": 0.0
	}
	_game_over_modal.show_summary(sum)


func _process(delta: float) -> void:
	_widgets.tick_banner(delta)
	_accum += delta
	if _accum >= 0.15:
		_accum = 0.0
		_refresh_hud()
	_widgets.refresh_weapons(_loadout)
	var warn_a := float(_wm.get("boundary_warning_alpha")) if _wm != null and "boundary_warning_alpha" in _wm else 0.0
	_widgets.set_boundary_warning(warn_a)
	if _crosshair != null:
		var modal_open := _widgets.is_blocking_pause() or (_pause_modal != null and _pause_modal.visible) or (_settings_modal != null and _settings_modal.visible) or (_game_over_modal != null and _game_over_modal.visible)
		_crosshair.visible = not modal_open
		if _crosshair.visible and _player != null:
			var mv := clampf(Vector2(_player.get("velocity").x, _player.get("velocity").z).length() / 8.6, 0.0, 1.0) if "velocity" in _player else 0.0
			var aiming := bool(_player.get("is_aiming")) if "is_aiming" in _player else false
			var wdef: Dictionary = _loadout.call("get_selected_def") if _loadout != null else {}
			var wid := str(wdef.get("id", "pistol"))
			var sp := float(wdef.get("spread_aim_deg", 0.2) if aiming else wdef.get("spread_hip_deg", 1.0))
			_crosshair.update_crosshair(delta, sp, aiming, mv, wid)


func _unhandled_input(event: InputEvent) -> void:
	if (_settings_modal != null and _settings_modal.visible) or (_game_over_modal != null and _game_over_modal.visible):
		return
	if _widgets.upgrade_modal != null and _widgets.upgrade_modal.visible:
		return
	if _widgets.map_modal != null and _widgets.map_modal.visible:
		if event.is_action_pressed("pause") or (event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_M):
			_toggle_map_modal()
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("pause"):
		pause_toggled.emit()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_M:
		if _pause_modal == null or not _pause_modal.visible:
			_toggle_map_modal()
			get_viewport().set_input_as_handled()


func _toggle_map_modal() -> void:
	if _widgets.map_modal == null or not is_inside_tree(): return
	if not _widgets.map_modal.visible and _widgets.upgrade_modal != null and _widgets.upgrade_modal.visible: return
	var opened: bool = _widgets.map_modal.toggle()
	get_tree().paused = opened
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if opened else Input.MOUSE_MODE_CAPTURED


func _refresh_hud() -> void:
	if _player == null or _wm == null or not is_instance_valid(_player):
		return
	var pos := _player.global_position
	var tod_str := ""
	if _wm.has_method("get_atmosphere"):
		var atmo: Node = _wm.call("get_atmosphere")
		if atmo != null and atmo.has_method("get_time_string"):
			tod_str = "%s  •  " % str(atmo.call("get_time_string"))
	if _wm.has_method("sample_point"):
		var sp: Dictionary = _wm.call("sample_point", pos.x, pos.z)
		_biome_lbl.text = "%s%s  •  X:%d Z:%d ALT:%.0fm" % [tod_str, str(sp.get("biome_label", sp.get("biome_id", ""))).to_upper(), roundi(pos.x), roundi(pos.z), pos.y]
	var kills := int(_progression.get("kills")) if _progression != null else (int(_spawner.call("get_kills")) if _spawner != null else 0)
	var disc := int(_poi_registry.call("get_discovered_count")) if _poi_registry != null else 0
	var active_e := int(_spawner.call("get_active_enemy_count")) if _spawner != null else 0
	_sector_lbl.text = "POIs: %d  •  HOSTIS: %d  •  ABATES: %d  •  [M] Mapa  •  [V] Câmera  •  [ESC] Pausa" % [disc, active_e, kills]


func _ensure_ui() -> void:
	if _built: return
	_built = true
	var top_panel := PanelContainer.new()
	top_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	top_panel.offset_left = -265.0; top_panel.offset_right = 265.0; top_panel.offset_top = 6.0; top_panel.offset_bottom = 52.0
	top_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_panel.add_theme_stylebox_override("panel", ThemeRef.panel_style(Color(ThemeRef.CYAN.r, ThemeRef.CYAN.g, ThemeRef.CYAN.b, 0.55), Color(0.031, 0.063, 0.141, 0.78), 1, 5))
	add_child(top_panel)
	var top := VBoxContainer.new(); top.add_theme_constant_override("separation", 1); top_panel.add_child(top)
	_biome_lbl = _make_lbl("SETOR BR2049  •  EXPLORAÇÃO LIVRE", 13, ThemeRef.AMBER.lightened(0.25), true)
	_biome_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; top.add_child(_biome_lbl)
	_zone_lbl = _make_lbl("ZONA FRIA • TERRA SELVAGEM", 12, ThemeRef.CYAN, false)
	_zone_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; top.add_child(_zone_lbl)

	_sector_lbl = _make_lbl("[M] Mapa  •  [V] 1ª/3ª Pessoa  •  [ESC] Pausa", 12, ThemeRef.TEXT_MUTED, false)
	_sector_lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_sector_lbl.offset_left = -280.0; _sector_lbl.offset_right = 280.0; _sector_lbl.offset_top = 90.0; _sector_lbl.offset_bottom = 110.0
	_sector_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; add_child(_sector_lbl)

	var vpanel := PanelContainer.new()
	vpanel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	vpanel.offset_left = 18.0; vpanel.offset_top = 12.0; vpanel.offset_right = 264.0; vpanel.offset_bottom = 104.0
	vpanel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vpanel.add_theme_stylebox_override("panel", ThemeRef.panel_style(Color(ThemeRef.CRIMSON.r, ThemeRef.CRIMSON.g, ThemeRef.CRIMSON.b, 0.70), Color(0.031, 0.063, 0.141, 0.80), 1, 8))
	add_child(vpanel)
	var bl := VBoxContainer.new(); bl.add_theme_constant_override("separation", 3); vpanel.add_child(bl)
	_hp_lbl = _make_lbl("HP 120 / 120", 14, ThemeRef.TEXT_MAIN, true); bl.add_child(_hp_lbl)
	_hp_bar = DotZWidgetsRef.make_segmented_bar(Vector2(224.0, 14.0), 120.0, ThemeRef.CRIMSON, 16); bl.add_child(_hp_bar)
	_shield_bar = DotZWidgetsRef.make_segmented_bar(Vector2(224.0, 6.0), 100.0, ThemeRef.CYAN, 16, 0.0)
	_shield_bar.visible = false; bl.add_child(_shield_bar)
	_dash_lbl = _make_lbl("DASH [Q]: 1/1", 12, ThemeRef.CYAN.lightened(0.25), false); bl.add_child(_dash_lbl)

	_widgets.build_into(self)
	_crosshair = HUDCrosshairRef.new(); _crosshair.build(); add_child(_crosshair)
	_radar = preload("res://scripts/game/hud_radar.gd").new(); add_child(_radar)
	_radar.offset_top = 56.0; _radar.offset_bottom = 208.0

	_widgets.upgrade_modal.card_selected.connect(func(idx: int) -> void:
		_widgets.upgrade_modal.hide_modal(); upgrade_card_selected.emit(idx)
		if DisplayServer.get_name() != "headless" and not _widgets.upgrade_modal.visible:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	)
	_widgets.map_modal.closed.connect(func() -> void:
		if is_inside_tree(): get_tree().paused = false
		if DisplayServer.get_name() != "headless": Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	)
	_widgets.map_modal.fast_travel_requested.connect(func(poi: Dictionary, dist_m: float) -> void:
		_widgets.show_banner("VIAGEM RÁPIDA: %s" % str(poi.get("name", "")).to_upper(), 2.5)
		fast_travel_requested.emit(poi, dist_m)
	)
	_build_modals()


func _build_modals() -> void:
	_pause_modal = PauseModalRef.new(); _pause_modal.set_save_enabled(true)
	_pause_modal.resume_requested.connect(func() -> void: pause_toggled.emit())
	_pause_modal.save_requested.connect(func() -> void: save_explore_requested.emit())
	_pause_modal.settings_requested.connect(func() -> void: _settings_modal.open())
	_pause_modal.restart_requested.connect(func() -> void: restart_requested.emit())
	_pause_modal.menu_requested.connect(func() -> void: menu_requested.emit())
	add_child(_pause_modal)
	_game_over_modal = GameOverModalRef.new(); _game_over_modal.restart_requested.connect(func() -> void: restart_requested.emit())
	_game_over_modal.menu_requested.connect(func() -> void: menu_requested.emit()); add_child(_game_over_modal)
	_settings_modal = SettingsModalRef.new()
	_settings_modal.closed.connect(func() -> void:
		if _pause_modal.visible: _pause_modal.focus_default()
	)
	add_child(_settings_modal)


func _on_zone_changed(zone_id: String, zone_cfg: Dictionary) -> void:
	if _zone_lbl == null: return
	_zone_lbl.text = str(zone_cfg.get("label", zone_id.to_upper()))
	var col := ThemeRef.CYAN
	if zone_id == "hot_zone": col = ThemeRef.CRIMSON
	elif zone_id == "border_zone": col = ThemeRef.AMBER
	_zone_lbl.add_theme_color_override("font_color", col)

func _on_xp_changed(xp: int, next_xp: int, lvl: int) -> void: _widgets.update_xp(xp, next_xp, lvl)
func _on_shield_changed(_cs: float, _ms: float) -> void:
	if _player != null: _on_hp_changed(float(_player.get("current_hp")), float(_player.get("max_hp")))
func _on_hp_changed(cur: float, mx: float) -> void:
	_hp_bar.max_value = maxf(1.0, mx); _hp_bar.value = cur
	var sh: float = float(_player.get("shield_hp")) if _player != null and "shield_hp" in _player else 0.0
	var max_sh: float = float(_player.get("max_shield_hp")) if _player != null and "max_shield_hp" in _player else maxf(1.0, mx * 0.3)
	if _shield_bar != null:
		_shield_bar.visible = sh > 0.5; _shield_bar.max_value = maxf(1.0, max_sh); _shield_bar.value = sh
	_hp_lbl.text = "HP %d / %d  •  ESCUDO %d" % [roundi(cur), roundi(mx), roundi(sh)] if sh > 0.5 else "HP %d / %d" % [roundi(cur), roundi(mx)]
func _on_dash_changed(chg: int, mx: int, _prog: float) -> void: _dash_lbl.text = "DASH [Q]: %d/%d" % [chg, mx]
func _on_hit_confirmed(is_crit: bool, _is_kill: bool) -> void:
	if _crosshair != null: _crosshair.trigger_hitmarker(is_crit)
func _on_view_mode_changed(is_fps: bool, doom_centered: bool) -> void:
	if _crosshair != null: _crosshair.set_view_mode(is_fps, doom_centered)

func _make_lbl(txt: String, size: int, col: Color, display: bool = false) -> Label:
	var l := Label.new(); l.text = txt
	return ThemeRef.style_label(l, size, col, display, 3)
