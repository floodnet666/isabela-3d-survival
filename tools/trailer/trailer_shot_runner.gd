extends Node3D
## Captures deterministic, HUD-clean gameplay shots in playable_arena.tscn for the 33.5s trailer.

const ArenaScene := preload("res://scenes/game/playable_arena.tscn")
const SettingsManagerRef := preload("res://scripts/game/settings_manager.gd")
const ChoreographyRef := preload("res://tools/trailer/trailer_choreography.gd")

var _shot_id: String = "shot_01"
var _spec: Dictionary = {}
var _arena: Node3D
var _gm: Node
var _player: CharacterBody3D
var _cam_rig: Node3D
var _camera: Camera3D
var _aux_cam: Camera3D
var _hud: CanvasLayer
var _wave_spawner: Node
var _biome_mgr: Node
var _day_night: Node
var _audio: Node
var _entities: Node3D
var _ship: Node3D

var _ready_done: bool = false
var _elapsed: float = 0.0
var _frame_count: int = 0
var _fire_pressed: bool = false
var _dash_pressed: bool = false
var _aim_pressed: bool = false
var _semi_fire_cd: float = 0.0

var _targets: Array[Node3D] = []
var _barrel: Node3D
var _boss: Node3D
var _flags: Dictionary = {}


func _ready() -> void:
	process_physics_priority = -10
	_shot_id = _parse_shot_arg()
	var shots := ChoreographyRef.get_shots()
	if not shots.has(_shot_id):
		push_error("TrailerShotRunner: unknown shot '%s'" % _shot_id)
		get_tree().quit(1)
		return
	_spec = shots[_shot_id] as Dictionary
	_configure_trailer_settings()

	_arena = ArenaScene.instantiate() as Node3D
	_arena.call("set_interactive_mouse_capture", false)
	add_child(_arena)
	call_deferred("_finish_bootstrap")


func _finish_bootstrap() -> void:
	for _i in range(3):
		await get_tree().process_frame
	_gm = _arena.get_node("GameManager")
	_player = _arena.get_node("Player") as CharacterBody3D
	_cam_rig = _player.get_node("CameraPivot") as Node3D
	_camera = _cam_rig.call("get_camera") as Camera3D
	_hud = _arena.get_node("HUD") as CanvasLayer
	_wave_spawner = _arena.get_node("WaveSpawner")
	_biome_mgr = _arena.find_child("BiomeManager", true, false)
	_day_night = _arena.find_child("DayNightCycle", true, false)
	_audio = _arena.get_node_or_null("AudioManager")
	_entities = _arena.get_node("Entities") as Node3D
	_ship = _arena.get_node_or_null("SM_Ship") as Node3D

	_silence_music_and_disarm_spawner()
	_apply_biome_and_time()
	_setup_player_and_hud()
	_setup_shot_stage()
	_ready_done = true


func _physics_process(delta: float) -> void:
	if not _ready_done or _player == null:
		return
	_frame_count += 1
	_elapsed += delta
	if _semi_fire_cd > 0.0:
		_semi_fire_cd = maxf(0.0, _semi_fire_cd - delta)
	_release_pulse_actions()
	_keep_player_alive_and_loaded()

	var warmup := float(_spec.get("warmup", 0.60))
	var dur := float(_spec.get("dur", 2.73))
	var t_act := _elapsed - warmup

	_run_shot_timeline(t_act, dur, delta)

	if _elapsed >= warmup + dur + 0.30:
		_release_all_inputs()
		print("TRAILER_SHOT_DONE shot=%s frames=%d elapsed=%.3f" % [_shot_id, _frame_count, _elapsed])
		get_tree().quit(0)


func _parse_shot_arg() -> String:
	for a in OS.get_cmdline_user_args() + OS.get_cmdline_args():
		if a.begins_with("--shot="):
			return a.substr(7).strip_edges()
	return "shot_01"


func _configure_trailer_settings() -> void:
	SettingsManagerRef.set_config_path_for_test("user://trailer_settings_tmp.cfg")
	SettingsManagerRef.reset_to_defaults(false)
	SettingsManagerRef.set_val("graphics_quality", 2, false)
	SettingsManagerRef.set_val("fullscreen", true, false)
	SettingsManagerRef.set_val("vsync", false, false)
	SettingsManagerRef.set_val("master_volume", 1.0, false)
	SettingsManagerRef.set_val("music_volume", 0.0, false)
	SettingsManagerRef.set_val("sfx_volume", 1.0, false)
	SettingsManagerRef.set_val("selected_skin", "leeloo", false)
	SettingsManagerRef.set_val("selected_helmet", "none", false)
	SettingsManagerRef.set_val("default_fps_mode", false, false)


func _silence_music_and_disarm_spawner() -> void:
	if _audio != null and _audio.has_method("stop_music"):
		_audio.call("stop_music")
	var m_idx := AudioServer.get_bus_index("Music")
	if m_idx >= 0:
		AudioServer.set_bus_mute(m_idx, true)
	SettingsManagerRef.apply_audio(get_tree())

	if _wave_spawner != null:
		var empty_q: Array[String] = []
		var empty_e: Array[Node3D] = []
		_wave_spawner.set("_queue", empty_q)
		_wave_spawner.set("_active_enemies", empty_e)
		_wave_spawner.set("_active_crates", empty_e.duplicate())
	if _entities != null:
		for c in _entities.get_children():
			_entities.remove_child(c)
			c.free()

	_gm.set("_manage_scene_pause", false)
	_gm.set("xp_to_next", 999999)
	var wave := int(_spec.get("wave", 1))
	_gm.set("current_wave", wave)
	_gm.set("enemies_remaining_in_wave", 16)
	_gm.set("kills", (wave - 1) * 7)
	_gm.set("score", (wave - 1) * 1450)
	_gm.emit_signal("score_changed", _gm.get("score"), _gm.get("kills"))
	_gm.emit_signal("xp_changed", 0, 999999, 1 + int(wave / 3))


func _apply_biome_and_time() -> void:
	var biome_id := str(_spec.get("biome", "desert_coast"))
	var db = _gm.get("balance_db")
	var root_cfg: Dictionary = db.call("get_biomes_cfg")
	var biome_cfg: Dictionary = (root_cfg.get("types", {}) as Dictionary).get(biome_id, {})
	if _biome_mgr != null:
		_biome_mgr.set("_last_slot_idx", 999)
		_biome_mgr.call("_swap_biome_now", biome_id, biome_cfg, root_cfg, int(_spec.get("seed", 101)))
	if _day_night != null:
		_day_night.call("set_time_hours", float(_spec.get("hour", 12.0)))
		_day_night.set_process(false)
		if not bool(_spec.get("hud", true)):
			for ch in _day_night.get_children():
				if ch is CanvasLayer:
					(ch as CanvasLayer).visible = false


func _setup_player_and_hud() -> void:
	_player.global_position = _spec.get("player_pos", Vector3(0.0, 0.12, 3.0))
	_player.velocity = Vector3.ZERO
	if bool(_spec.get("fps", false)) and not bool(_player.call("is_fps_mode")):
		_player.call("toggle_view_mode")
	var hel := str(_spec.get("helmet", "none"))
	if hel != "none":
		var db = _gm.get("balance_db")
		_player.call("apply_pickup", hel, db.call("get_pickup", hel))
	_select_weapon_slot(int(_spec.get("slot", 1)))
	if bool(_spec.get("aim", false)):
		Input.action_press("aim")
		_aim_pressed = true
	_snap_camera_angles(0.0, -0.04)

	if _hud != null:
		_hud.set("_banner_left", 0.0)
		var bl = _hud.get("_banner_lbl")
		if bl is Control:
			(bl as Control).visible = false
		_hud.visible = bool(_spec.get("hud", true))


func _select_weapon_slot(slot: int) -> void:
	var lo = _gm.get("loadout")
	if lo != null:
		lo.call("select_slot", slot)
	var wm := _player.get_node_or_null("WeaponManager")
	if wm != null:
		wm.call("refresh_equipped_mesh")


func _setup_shot_stage() -> void:
	var db = _gm.get("balance_db")
	var wave_spec: Dictionary = db.call("get_wave_spec", int(_spec.get("wave", 1)))
	var biome_id := str(_spec.get("biome", "desert_coast"))
	var checker: Node = _arena.get_node_or_null("ArenaProps") if biome_id == "desert_coast" else (_biome_mgr.get("_builder") if _biome_mgr != null else null)
	var p_pos := _player.global_position

	match _shot_id:
		"shot_01":
			_create_aux_camera(Vector3(2.4, 1.40, 0.6), Vector3(0.0, 1.25, 3.0), 66.0)
			_snap_camera_angles(0.0, -0.03)
		"shot_02":
			var b_pos := ChoreographyRef.find_clear_los_spot(_arena, checker, p_pos, Vector3(-1.6, 0.0, -9.0), 1.1)
			_barrel = ChoreographyRef.spawn_barrel_at(_arena, _entities, b_pos)
			_spawn("droid_small", b_pos + Vector3(-0.7, 0.0, -0.8), db, wave_spec, 42.0, 2.2)
			_spawn("droid_small", b_pos + Vector3(0.8, 0.0, -1.3), db, wave_spec, 42.0, 2.2)
			var dt_pos := ChoreographyRef.find_clear_los_spot(_arena, checker, p_pos, Vector3(2.4, 0.0, -13.0), 1.1)
			_spawn("droid_tall", dt_pos, db, wave_spec, 95.0, 2.2)
			var ds3 := ChoreographyRef.find_clear_los_spot(_arena, checker, p_pos, Vector3(3.8, 0.0, -16.5), 1.1)
			_spawn("droid_small", ds3, db, wave_spec, 65.0, 3.6)
			_aim_at(b_pos + Vector3(0.0, 0.65, 0.0), 1.0, true)
		"shot_03":
			_create_aux_camera(Vector3(5.8, 3.0, 12.6), Vector3(0.0, 6.2, 2.0), 72.0)
			var cs = _biome_mgr.get("_cutscene") if _biome_mgr != null else null
			if cs != null and cs.has_method("play_relocation"):
				cs.call("play_relocation", _arena, _ship, _player, _audio, "DUNAS DA PIRÂMIDE SOLAR", Callable())
		"shot_04":
			_spawn_clear(checker, p_pos, Vector3(-0.6, 0.0, -5.8), "droid_small", db, wave_spec, 42.0, 3.0)
			_spawn_clear(checker, p_pos, Vector3(1.6, 0.0, -7.8), "mech_leela", db, wave_spec, 160.0, 2.4)
			var ap_pos := ChoreographyRef.find_clear_los_spot(_arena, checker, p_pos, Vector3(3.4, 0.0, -10.5), 1.25)
			_boss = ChoreographyRef.spawn_boss_at(_arena, _entities, "anubis_phantom", ap_pos, db, wave_spec, _player, 900.0)
			if _boss != null:
				_boss.set("_special_cd", 1.85)
				_targets.append(_boss)
			_aim_first_target(1.0, true, 1.15)
		"shot_05":
			_spawn_clear(checker, p_pos, Vector3(1.5, 0.0, -8.8), "mech_mike", db, wave_spec, 145.0, 1.4)
			_spawn_clear(checker, p_pos, Vector3(-1.8, 0.0, -10.5), "droid_tall", db, wave_spec, 110.0, 1.4)
			_aim_first_target(1.0, true, 1.25)
		"shot_06":
			_spawn_clear(checker, p_pos, Vector3(-0.9, 0.0, -6.2), "droid_small", db, wave_spec, 45.0, 2.3)
			_spawn_clear(checker, p_pos, Vector3(1.2, 0.0, -6.8), "droid_small", db, wave_spec, 45.0, 2.3)
			_spawn_clear(checker, p_pos, Vector3(1.1, 0.0, -9.2), "mech_mike", db, wave_spec, 145.0, 2.2)
			_aim_first_target(1.0, true, 1.15)
		"shot_07":
			_spawn_clear(checker, p_pos, Vector3(-0.4, 0.0, -7.2), "droid_tall", db, wave_spec, 125.0, 1.5)
			_spawn_clear(checker, p_pos, Vector3(1.5, 0.0, -8.4), "mech_leela", db, wave_spec, 165.0, 1.5)
			_aim_first_target(1.0, true, 1.15)
		"shot_08":
			_spawn_clear(checker, p_pos, Vector3(-0.4, 0.0, -4.8), "droid_small", db, wave_spec, 45.0, 2.4)
			_spawn_clear(checker, p_pos, Vector3(0.6, 0.0, -6.2), "mech_stan", db, wave_spec, 185.0, 2.4)
			_aim_first_target(1.0, true)
		"shot_09":
			var vk_pos := ChoreographyRef.find_clear_los_spot(_arena, checker, p_pos, Vector3(-1.4, 0.0, -8.6), 1.25)
			_boss = ChoreographyRef.spawn_boss_at(_arena, _entities, "valkyrie_skull", vk_pos, db, wave_spec, _player, 780.0)
			if _boss != null:
				_targets.append(_boss)
			_spawn_clear(checker, p_pos, Vector3(2.2, 0.0, -8.0), "mech_stan", db, wave_spec, 260.0, 2.2)
			_aim_first_target(1.0, true, 1.10)
		"shot_10":
			var mg_pos := ChoreographyRef.find_clear_los_spot(_arena, checker, p_pos, Vector3(0.4, 0.0, -7.6), 1.25)
			var mg := _spawn("mech_george", mg_pos, db, wave_spec, 420.0, 1.4)
			if mg != null:
				mg.set("_cooldown_left", 0.20)
			_spawn_clear(checker, p_pos, Vector3(-2.4, 0.0, -7.8), "droid_tall", db, wave_spec, 115.0, 1.5)
			var br_pos := ChoreographyRef.find_clear_los_spot(_arena, checker, p_pos, Vector3(2.4, 0.0, -8.2), 1.0)
			_barrel = ChoreographyRef.spawn_barrel_at(_arena, _entities, br_pos)
			_aim_at(mg_pos + Vector3(0.0, 1.15, 0.0), 1.0, true)
		"shot_11":
			var wr_pos := ChoreographyRef.find_clear_los_spot(_arena, checker, p_pos, Vector3(0.0, 0.0, -7.2), 1.3)
			_boss = ChoreographyRef.spawn_boss_at(_arena, _entities, "white_reaper", wr_pos, db, wave_spec, _player)
			if _boss != null:
				var mhp := float(_boss.get("max_hp"))
				_boss.set("current_hp", mhp * 0.53)
				_boss.emit_signal("hp_updated", float(_boss.get("current_hp")), mhp)
				_boss.set("is_guarding", true)
				_boss.set("state", 1)
				_boss.set("_state_timer", 2.0)
				_boss.connect("took_damage", _on_shot11_reaper_hit)
				_targets.append(_boss)
			_aim_at(wr_pos + Vector3(0.0, 1.20, 0.0), 1.0, true)


func _run_shot_timeline(t_act: float, dur: float, delta: float) -> void:
	match _shot_id:
		"shot_01":
			var u := clampf(_elapsed / (float(_spec["warmup"]) + dur), 0.0, 1.0)
			if _aux_cam != null:
				var ang := lerpf(1.75, 2.75, u)
				var rad := lerpf(3.4, 4.1, u)
				var p0 := _player.global_position
				_aux_cam.global_position = Vector3(p0.x + sin(ang) * rad, lerpf(1.40, 1.75, u), p0.z - cos(ang) * rad)
				var look_t := Vector3(0.0, lerpf(1.32, 1.52, u), lerpf(-2.2, -4.2, u))
				_aux_cam.look_at(look_t, Vector3.UP)
			if t_act >= 0.20 and not _flags.get("b1", false):
				_flags["b1"] = true
				var db = _gm.get("balance_db")
				var ws: Dictionary = db.call("get_wave_spec", 1)
				_spawn("droid_small", Vector3(-2.6, 0.0, -7.5), db, ws, 55.0, 2.0, true)
				_spawn("droid_small", Vector3(2.2, 0.0, -8.8), db, ws, 55.0, 2.0, true)
			if t_act >= 1.15 and not _flags.get("b2", false):
				_flags["b2"] = true
				var db = _gm.get("balance_db")
				var ws: Dictionary = db.call("get_wave_spec", 1)
				_spawn("droid_tall", Vector3(0.4, 0.0, -10.0), db, ws, 180.0, 1.6, true)
		"shot_02":
			if t_act < 0.0:
				_aim_at(_barrel.global_position + Vector3(0.0, 0.65, 0.0), delta, false)
				return
			_set_move_action("move_left", t_act < 1.35)
			_set_move_action("move_right", t_act >= 1.35)
			if _barrel != null and is_instance_valid(_barrel) and not bool(_barrel.call("is_exploded")) and t_act < 1.15:
				_aim_at(_barrel.global_position + Vector3(0.0, 0.65, 0.0), delta, false)
			else:
				_aim_first_target(delta, false, 1.15)
			_trigger_semi_auto(0.24)
		"shot_03":
			pass
		"shot_04":
			if t_act < 0.0:
				_aim_first_target(delta, false)
				return
			_set_move_action("move_right", t_act < 1.60)
			_set_move_action("move_left", t_act >= 1.60)
			_aim_first_target(delta, false, 1.10)
			_set_auto_fire(t_act >= 0.05)
		"shot_05":
			_aim_first_target(delta, false, 1.25)
			if t_act >= 0.35 and not _flags.get("s1", false):
				_flags["s1"] = true
				_pulse_fire_once()
			elif t_act >= 1.72 and not _flags.get("s2", false):
				_flags["s2"] = true
				_pulse_fire_once()
		"shot_06":
			if t_act < 0.0:
				_aim_first_target(delta, false, 1.15)
				return
			_set_move_action("move_forward", t_act < 1.80)
			_set_move_action("move_left", t_act >= 1.80)
			if t_act >= 0.15 and not _flags.get("d1", false):
				_flags["d1"] = true
				_pulse_dash()
			_aim_first_target(delta, false, 1.15)
			if t_act >= 0.38:
				_trigger_semi_auto(0.84)
		"shot_07":
			if t_act < 0.0:
				_aim_first_target(delta, false, 1.15)
				return
			_set_move_action("move_right", t_act >= 0.90)
			_aim_first_target(delta, false, 1.15)
			var firing := (t_act >= 0.02 and t_act < 1.38) or (t_act >= 1.50)
			_set_auto_fire(firing)
		"shot_08":
			var tgt := _get_first_alive_target()
			if tgt != null:
				_aim_at(tgt.global_position + Vector3(0.0, 1.0, 0.0), delta, false)
				var dist := _player.global_position.distance_to(tgt.global_position)
				_set_move_action("move_forward", t_act >= 0.0 and dist > 1.75)
			if t_act >= 0.08 and not _flags.get("d1", false):
				_flags["d1"] = true
				_pulse_dash()
			_set_auto_fire(t_act >= 0.20)
		"shot_09":
			if t_act < 0.0:
				_aim_first_target(delta, false, 1.10)
				return
			if t_act >= 0.45 and not _flags.get("leap", false) and _boss != null and is_instance_valid(_boss):
				_flags["leap"] = true
				_boss.set("_leap_target", Vector3(2.6, 0.0, -4.5))
				(_boss as CharacterBody3D).velocity.y = 8.2
				_boss.set("state", 5)
			if t_act >= 1.15 and not _flags.get("d1", false):
				_flags["d1"] = true
				_pulse_dash()
			_set_move_action("move_left", t_act < 1.35)
			_set_move_action("move_right", t_act >= 1.35)
			_aim_first_target(delta, false, 1.10)
			if _cam_rig != null:
				var cp := clampf(float(_cam_rig.get("pitch")), -0.18, 0.22)
				_cam_rig.set("pitch", cp)
				_cam_rig.rotation.x = cp
			_set_auto_fire(t_act >= 0.05)
		"shot_10":
			if t_act < 0.0:
				_aim_first_target(delta, false, 1.15)
				return
			_set_move_action("move_left", true)
			_aim_first_target(delta, false, 1.15)
			if t_act >= 0.22 and not _flags.get("r1", false):
				_flags["r1"] = true
				_pulse_fire_once()
			elif t_act >= 1.85 and not _flags.get("r2", false):
				_flags["r2"] = true
				_pulse_fire_once()
		"shot_11":
			if t_act < 0.0:
				_aim_first_target(delta, false, 1.20)
				return
			_aim_first_target(delta, false, 1.20)
			if t_act >= 0.25 and not _flags.get("r1", false):
				_flags["r1"] = true
				_pulse_fire_once()
			if t_act >= 0.85 and not _flags.get("pods", false):
				_flags["pods"] = true
				var db = _gm.get("balance_db")
				var bp := _boss.global_position if (_boss != null and is_instance_valid(_boss)) else Vector3(0.0, 0.0, -7.2)
				for off in [Vector3(-3.4, 0, 1.8), Vector3(3.4, 0, 1.8), Vector3(-2.4, 0, -2.0), Vector3(2.6, 0, -2.0)]:
					ChoreographyRef.spawn_drop_pod_at(_entities, _player, bp + off, db, 20, 0.65)
			if t_act >= 2.00 and not _flags.get("sw6", false):
				_flags["sw6"] = true
				_select_weapon_slot(6)
				_pulse_dash()
			if t_act >= 2.55 and not _flags.get("slam", false) and _boss != null and is_instance_valid(_boss):
				_flags["slam"] = true
				_boss.set("is_guarding", false)
				_boss.set("_pending_attack", "slam")
				_boss.set("_state_timer", 0.35)
				_boss.set("state", 3)
			_set_move_action("move_left", t_act >= 1.95 and t_act < 3.0)
			_set_move_action("move_right", t_act >= 3.0)
			_set_auto_fire(t_act >= 2.15)


func _on_shot11_reaper_hit(_amt: float, _crit: bool) -> void:
	if _flags.get("guard_broken", false) or _boss == null or not is_instance_valid(_boss):
		return
	var lwid := str(_boss.get("last_weapon_id"))
	if lwid.begins_with("rocket"):
		_flags["guard_broken"] = true
		_boss.call_deferred("take_damage", 195.0, Vector3.ZERO, true, "rocket_launcher")


func _spawn_clear(checker: Node, p_pos: Vector3, offset: Vector3, id: String, db: RefCounted, ws: Dictionary, hp: float, spd: float) -> Node3D:
	var spot := ChoreographyRef.find_clear_los_spot(_arena, checker, p_pos, offset, 1.15)
	return _spawn(id, spot, db, ws, hp, spd)


func _spawn(id: String, pos: Vector3, db: RefCounted, ws: Dictionary, hp: float, spd: float, beam: bool = false) -> Node3D:
	var en := ChoreographyRef.spawn_enemy_at(_arena, _entities, id, pos, db, ws, _player, hp, spd, beam)
	if en != null:
		_targets.append(en)
	return en


func _create_aux_camera(pos: Vector3, target: Vector3, fov_deg: float) -> void:
	_aux_cam = Camera3D.new()
	_aux_cam.fov = fov_deg
	_aux_cam.near = 0.05
	_aux_cam.far = 500.0
	add_child(_aux_cam)
	_aux_cam.global_position = pos
	_aux_cam.look_at(target, Vector3.UP)
	_aux_cam.current = true


func _get_first_alive_target() -> Node3D:
	for t in _targets:
		if t != null and is_instance_valid(t) and float(t.get("current_hp")) > 0.0:
			return t
	return null


func _aim_first_target(delta: float, instant: bool, y_off: float = 1.0) -> void:
	var tgt := _get_first_alive_target()
	if tgt != null:
		var h_off := y_off
		if tgt.is_in_group("boss_sentinel"):
			h_off = 1.25
		_aim_at(tgt.global_position + Vector3(0.0, h_off, 0.0), delta, instant)


func _aim_at(target_world: Vector3, delta: float, instant: bool) -> void:
	if _cam_rig == null:
		return
	var eye := _camera.global_position if (_camera != null and _camera.is_inside_tree()) else (_player.global_position + Vector3(0.0, 1.38, 0.0))
	var d := target_world - eye
	var ty := atan2(-d.x, -d.z)
	var tp := clampf(atan2(d.y, maxf(0.05, Vector2(d.x, d.z).length())), -0.8, 0.7)
	if instant:
		_snap_camera_angles(ty, tp)
	else:
		var ny := lerp_angle(float(_cam_rig.get("yaw")), ty, minf(1.0, 12.0 * delta))
		var np := lerpf(float(_cam_rig.get("pitch")), tp, minf(1.0, 12.0 * delta))
		_cam_rig.set("yaw", ny)
		_cam_rig.set("pitch", np)
		_cam_rig.rotation = Vector3(np, ny, 0.0)


func _snap_camera_angles(yaw_v: float, pitch_v: float) -> void:
	if _cam_rig != null:
		_cam_rig.set("yaw", yaw_v)
		_cam_rig.set("pitch", pitch_v)
		_cam_rig.rotation = Vector3(pitch_v, yaw_v, 0.0)
	var vr := _player.get_node_or_null("VisualRoot") as Node3D
	if vr != null:
		vr.rotation.y = yaw_v


func _keep_player_alive_and_loaded() -> void:
	_player.set("current_hp", maxf(float(_player.get("current_hp")), float(_player.get("max_hp")) * 0.72))
	_gm.set("enemies_remaining_in_wave", maxi(6, int(_gm.get("enemies_remaining_in_wave"))))
	var lo = _gm.get("loadout")
	if lo != null:
		var slot := int(lo.call("get_selected_slot"))
		var slots_dict: Dictionary = lo.get("_slots")
		if slots_dict.has(slot):
			var st: Dictionary = slots_dict[slot]
			if int(st.get("mag", 1)) <= 1:
				st["mag"] = maxi(2, int(st.get("mag", 2)))
				st["is_reloading"] = false


func _set_move_action(act: String, pressed: bool) -> void:
	if pressed:
		Input.action_press(act)
	else:
		Input.action_release(act)


func _set_auto_fire(pressed: bool) -> void:
	if pressed and not _fire_pressed:
		Input.action_press("fire")
		_fire_pressed = true
	elif not pressed and _fire_pressed:
		Input.action_release("fire")
		_fire_pressed = false


func _trigger_semi_auto(interval_s: float) -> void:
	if _semi_fire_cd <= 0.0 and not _fire_pressed:
		_pulse_fire_once()
		_semi_fire_cd = interval_s


func _pulse_fire_once() -> void:
	Input.action_press("fire")
	_fire_pressed = true


func _pulse_dash() -> void:
	Input.action_press("dash")
	_dash_pressed = true


func _release_pulse_actions() -> void:
	var lo = _gm.get("loadout")
	var fm := str((lo.call("get_selected_def") as Dictionary).get("fire_mode", "semi_auto")) if lo != null else "semi_auto"
	if _fire_pressed and fm == "semi_auto":
		Input.action_release("fire")
		_fire_pressed = false
	if _dash_pressed:
		Input.action_release("dash")
		_dash_pressed = false


func _release_all_inputs() -> void:
	for act in ["fire", "aim", "dash", "move_left", "move_right", "move_forward", "move_back"]:
		Input.action_release(act)
	_fire_pressed = false
	_dash_pressed = false
	_aim_pressed = false
