extends SceneTree

const BalanceDBRef := preload("res://scripts/game/balance_db.gd")
const UpgradeSystemRef := preload("res://scripts/game/upgrade_system.gd")
const WeaponLoadoutRef := preload("res://scripts/game/weapon_loadout.gd")
const PlayerScene := preload("res://scenes/game/player_isabela.tscn")
const HUDCrosshairRef := preload("res://scripts/game/hud_crosshair.gd")
const SettingsManagerRef := preload("res://scripts/game/settings_manager.gd")

var _failures: int = 0


func _init() -> void:
	call_deferred("_run_all")


func _check(cond: bool, msg: String) -> bool:
	if not cond:
		_failures += 1
		push_error("KATANA_SNIPER_TEST_FAILED: " + msg)
		return false
	return true


func _run_all() -> void:
	SettingsManagerRef.set_config_path_for_test("user://test_katana_sniper_settings.cfg")
	SettingsManagerRef.reset_to_defaults(true)
	await _test_katana_samurai_posture_and_combos()
	await _test_sniper_10x_zoom_and_sensitivity()
	SettingsManagerRef.set_config_path_for_test("")
	if _failures == 0:
		print("ALL_TESTS_PASSED: test_katana_posture_and_sniper_zoom")
		quit(0)
	else:
		push_error("test_katana_posture_and_sniper_zoom FAILED (%d errors)" % _failures)
		quit(1)


func _measure_torso_forward_lean_deg(sk: Skeleton3D) -> float:
	var i_hips := sk.find_bone("Hips")
	var i_neck := sk.find_bone("Neck")
	var i_chest := sk.find_bone("UpperChest")
	var p_hips := sk.get_bone_global_pose(i_hips).origin
	var p_top := sk.get_bone_global_pose(i_neck if i_neck >= 0 else i_chest).origin
	var torso := (p_top - p_hips).normalized()
	# In SK_Isabela rest/local space, character faces +Z, up is +Y.
	# Forward pitch lean angle from +Y toward +Z:
	return rad_to_deg(atan2(torso.z, maxf(0.001, torso.y)))


func _measure_upper_back_hunch_deg(sk: Skeleton3D) -> float:
	var i_spine := sk.find_bone("Spine")
	var i_neck := sk.find_bone("Neck")
	var p_sp := sk.get_bone_global_pose(i_spine).origin
	var p_nk := sk.get_bone_global_pose(i_neck).origin
	var seg := (p_nk - p_sp).normalized()
	return rad_to_deg(atan2(seg.z, maxf(0.001, seg.y)))


func _test_katana_samurai_posture_and_combos() -> void:
	var db := BalanceDBRef.new()
	_check(db.load_from_file("res://data/game_balance.json"), "BalanceDB loads")
	var upg := UpgradeSystemRef.new(db)
	var lo := WeaponLoadoutRef.new(db, upg)

	var p := PlayerScene.instantiate()
	root.add_child(p)
	p.configure(db, upg, lo)
	p.set_physics_process(false)
	await process_frame

	var anim := p.get_node("PlayerAnimator")
	var sk := anim.call("get_skeleton") as Skeleton3D
	var wm := p.get_node("WeaponManager")
	lo.select_slot(5)
	wm.refresh_equipped_mesh()

	# Settle into Sword_Idle
	for _i in range(30):
		anim.call("apply_pose", 0.033, Vector3.ZERO, true, false, 0.0, 0.0, 1, "katana", 0.0, Vector2.ZERO)
	await process_frame

	var idle_lean := _measure_torso_forward_lean_deg(sk)
	var idle_hunch := _measure_upper_back_hunch_deg(sk)
	print("INFO: Sword_Idle torso_forward_lean=%.2f deg, upper_back_hunch=%.2f deg" % [idle_lean, idle_hunch])
	_check(idle_lean <= 20.0, "Sword_Idle torso must be upright samurai stance (<= 20 deg forward lean, got %.2f)" % idle_lean)
	_check(idle_hunch <= 22.0, "Sword_Idle upper back must not be hunched (<= 22 deg, got %.2f)" % idle_hunch)

	# Verify Sword_Idle has living breathing motion (not frozen static pose)
	var i_rh := sk.find_bone("RightHand")
	var i_lh := sk.find_bone("LeftHand")
	var rh_t0 := sk.get_bone_global_pose(i_rh).origin
	var lh_idle := sk.get_bone_global_pose(i_lh).origin
	var max_breath_delta := 0.0
	for _i in range(25):
		anim.call("apply_pose", 0.04, Vector3.ZERO, true, false, 0.0, 0.0, 1, "katana", 0.0, Vector2.ZERO)
		max_breath_delta = maxf(max_breath_delta, sk.get_bone_global_pose(i_rh).origin.distance_to(rh_t0))
	_check(max_breath_delta > 0.002, "Sword_Idle should have subtle living breathing motion (delta=%.5fm)" % max_breath_delta)

	# Verify all 3 Katana combo attacks stay upright and animate BOTH hands dynamically
	for step in [1, 2, 3]:
		anim.call("trigger_melee", "katana", step)
		var max_hunch := -999.0
		var max_lh_move := 0.0
		var max_rh_move := 0.0
		for _f in range(18):
			anim.call("apply_pose", 0.033, Vector3.ZERO, true, false, 0.0, 0.5, step, "katana", 0.0, Vector2.ZERO)
			max_hunch = maxf(max_hunch, _measure_upper_back_hunch_deg(sk))
			max_lh_move = maxf(max_lh_move, sk.get_bone_global_pose(i_lh).origin.distance_to(lh_idle))
			max_rh_move = maxf(max_rh_move, sk.get_bone_global_pose(i_rh).origin.distance_to(rh_t0))
		print("INFO: Katana_Combo_%d max_upper_hunch=%.2f deg, rh_travel=%.3fm, lh_travel=%.3fm" % [step, max_hunch, max_rh_move, max_lh_move])
		_check(max_hunch <= 32.0, "Katana_Combo_%d upper back must not hunch excessively (<= 32 deg, got %.2f)" % [step, max_hunch])
		_check(max_rh_move >= 0.20, "Katana_Combo_%d right hand must execute full sword swing (>= 0.20m, got %.3f)" % [step, max_rh_move])
		_check(max_lh_move >= 0.12, "Katana_Combo_%d left hand must move dynamically, not stay frozen (>= 0.12m, got %.3f)" % [step, max_lh_move])

	p.queue_free()
	await process_frame


func _optical_zoom(fov_norm_deg: float, fov_zoom_deg: float) -> float:
	return tan(deg_to_rad(fov_norm_deg) * 0.5) / maxf(0.0001, tan(deg_to_rad(fov_zoom_deg) * 0.5))


func _test_sniper_10x_zoom_and_sensitivity() -> void:
	var db := BalanceDBRef.new()
	db.load_from_file("res://data/game_balance.json")
	var sniper_def := db.get_weapon_by_id("sniper")
	_check(is_equal_approx(float(sniper_def.get("aim_zoom_multiplier", 1.0)), 10.0), "game_balance.json sniper must define aim_zoom_multiplier = 10.0")

	var upg := UpgradeSystemRef.new(db)
	var lo := WeaponLoadoutRef.new(db, upg)
	var p := PlayerScene.instantiate()
	root.add_child(p)
	p.configure(db, upg, lo)
	p.set_physics_process(false)
	await process_frame

	var rig := p.get_node("CameraPivot")
	var spring := p.get_node("CameraPivot/SpringArm3D") as SpringArm3D
	var cam := rig.call("get_camera") as Camera3D
	var wm := p.get_node("WeaponManager")
	var body_mesh := p.get_node_or_null("VisualRoot/SK_Isabela/Armature_Isabela/Skeleton3D/SK_Isabela_Body") as MeshInstance3D

	var cam_cfg: Dictionary = db.get_player_cfg().get("camera", {})
	var tps_fov_norm := float(cam_cfg.get("fov_normal_deg", 66.0))
	var fps_fov_norm := float(cam_cfg.get("fps_fov_normal_deg", 86.0))

	# 1. TPS Sniper 10x zoom
	lo.select_slot(2)
	wm.refresh_equipped_mesh()
	p.is_aiming = false
	for _i in range(45):
		p._update_visuals(0.033)
	var yaw_unzoomed_start: float = rig.yaw
	rig.apply_mouse_delta(Vector2(100.0, 0.0))
	var delta_yaw_1x: float = absf(rig.yaw - yaw_unzoomed_start)

	p.is_aiming = true
	for _i in range(45):
		p._update_visuals(0.033)
	var tps_zoom := _optical_zoom(tps_fov_norm, cam.fov)
	print("INFO: TPS Sniper Aim FOV=%.2f deg (optical zoom=%.2fx, spring_len=%.3f)" % [cam.fov, tps_zoom, spring.spring_length])
	_check(tps_zoom >= 9.5 and tps_zoom <= 10.5, "TPS Sniper ADS must give ~10x optical zoom (got %.2fx, fov=%.2f)" % [tps_zoom, cam.fov])
	_check(spring.spring_length <= 0.05, "TPS Sniper 10x scope must move camera clear of player shoulder (spring_length <= 0.05, got %.3f)" % spring.spring_length)
	if body_mesh != null:
		_check(body_mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY, "TPS Sniper 10x scope must hide player body mesh (SHADOWS_ONLY)")

	# Sensitivity scaling at 10x zoom
	var yaw_zoom_start: float = rig.yaw
	rig.apply_mouse_delta(Vector2(100.0, 0.0))
	var delta_yaw_10x: float = absf(rig.yaw - yaw_zoom_start)
	print("INFO: Mouse yaw delta 1x=%.4f rad vs 10x=%.4f rad (ratio=%.3f)" % [delta_yaw_1x, delta_yaw_10x, delta_yaw_10x / maxf(0.0001, delta_yaw_1x)])
	_check(delta_yaw_10x < delta_yaw_1x * 0.25 and delta_yaw_10x > 0.001, "Sniper 10x scope must scale down mouse sensitivity proportionally")

	# Exit TPS Sniper ADS -> restores TPS spring length & player body shadow mode
	p.is_aiming = false
	for _i in range(45):
		p._update_visuals(0.033)
	_check(spring.spring_length >= 1.5, "Exiting TPS Sniper ADS must restore spring length (got %.2f)" % spring.spring_length)
	if body_mesh != null:
		_check(body_mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "Exiting TPS Sniper ADS must restore SHADOW_CASTING_SETTING_ON")

	# 2. FPS Sniper 10x zoom
	p.toggle_view_mode()
	p.is_aiming = true
	for _i in range(45):
		p._update_visuals(0.033)
	var fps_zoom := _optical_zoom(fps_fov_norm, cam.fov)
	print("INFO: FPS Sniper Aim FOV=%.2f deg (optical zoom=%.2fx)" % [cam.fov, fps_zoom])
	_check(fps_zoom >= 9.5 and fps_zoom <= 10.5, "FPS Sniper ADS must give ~10x optical zoom (got %.2fx, fov=%.2f)" % [fps_zoom, cam.fov])

	# 3. Pistol ADS must NOT use 10x zoom
	lo.select_slot(1)
	wm.refresh_equipped_mesh()
	p.is_aiming = true
	for _i in range(45):
		p._update_visuals(0.033)
	_check(cam.fov >= 60.0, "FPS Pistol ADS must stay at normal ~66 deg FOV (got %.2f)" % cam.fov)

	# 4. HUDCrosshair 10x readout
	var ch := HUDCrosshairRef.new()
	root.add_child(ch)
	ch.build()
	ch.update_crosshair(0.05, 0.02, true, 0.0, "sniper")
	_check(ch.has_method("get_scope_zoom_text") and "10" in str(ch.call("get_scope_zoom_text")), "HUDCrosshair must expose 10x zoom label in sniper scope mode")
	ch.queue_free()

	p.queue_free()
	await process_frame
