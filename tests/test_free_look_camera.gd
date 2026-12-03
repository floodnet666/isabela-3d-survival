extends SceneTree
## Headless TDD suite for TPS Free-Look Orbital Camera (MMB hold / R3 hold or toggle + right stick).

const InputSetupRef := preload("res://scripts/game/input_setup.gd")
const CameraRigRef := preload("res://scripts/game/player_camera_rig.gd")
const PlayerScene := preload("res://scenes/game/player_isabela.tscn")

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run_all")


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("FAIL: " + msg)


func _run_all() -> void:
	_test_input_bindings()
	_test_mouse_and_controller_free_look_orbit()
	_test_return_shortest_angle_and_aim_cancel()
	await _test_player_body_stays_locked_and_r3_safe()

	if _failures.is_empty():
		print("PASS: test_free_look_camera (all assertions passed)")
		quit(0)
	else:
		print("FAIL: test_free_look_camera (%d failures)" % _failures.size())
		for f in _failures:
			print("  - " + f)
		quit(1)


func _test_input_bindings() -> void:
	InputSetupRef.ensure_default_actions()
	_assert(InputMap.has_action("free_look"), "InputMap must register 'free_look' action")
	if not InputMap.has_action("free_look"):
		return
	var has_mmb := false
	var has_r3 := false
	for ev in InputMap.action_get_events("free_look"):
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_MIDDLE:
			has_mmb = true
		if ev is InputEventJoypadButton and (ev as InputEventJoypadButton).button_index == JOY_BUTTON_RIGHT_STICK:
			has_r3 = true
	_assert(has_mmb, "'free_look' must bind MOUSE_BUTTON_MIDDLE (scroll click)")
	_assert(has_r3, "'free_look' must bind JOY_BUTTON_RIGHT_STICK (R3)")


func _make_rig() -> CameraRigRef:
	var rig := CameraRigRef.new()
	var arm := SpringArm3D.new()
	arm.name = "SpringArm3D"
	var cam := Camera3D.new()
	cam.name = "Camera3D"
	arm.add_child(cam)
	rig.add_child(arm)
	rig.configure({
		"mouse_sensitivity": 0.01,
		"controller_sensitivity": 3.0,
		"shoulder_offset_m": [0.40, 0.08, 0.0],
		"spring_length_normal_m": 1.80,
		"spring_length_free_look_m": 2.05,
	})
	return rig


func _test_mouse_and_controller_free_look_orbit() -> void:
	var rig := _make_rig()
	rig.yaw = 0.5
	rig.pitch = -0.1
	_assert(rig.has_method("set_free_look"), "PlayerCameraRig must expose set_free_look()")
	if not rig.has_method("set_free_look"):
		rig.free()
		return

	rig.call("set_free_look", true)
	_assert(bool(rig.get("is_free_look")), "set_free_look(true) must activate is_free_look in TPS")
	# Mouse drag rotates 180 deg around character without changing combat yaw
	rig.apply_mouse_delta(Vector2(-314.159, 0.0))
	_assert(is_equal_approx(rig.yaw, 0.5), "Mouse free-look must NOT alter combat yaw (got %.3f)" % rig.yaw)
	var fl_yaw := float(rig.get("free_look_yaw"))
	_assert(absf(fl_yaw - PI) < 0.05, "Mouse free-look must orbit free_look_yaw ~PI (got %.3f)" % fl_yaw)

	# Controller right stick orbits free_look_yaw/pitch without changing combat yaw
	rig.apply_controller_look(Vector2(1.0, 0.0), 0.25, false)
	_assert(is_equal_approx(rig.yaw, 0.5), "Controller free-look must NOT alter combat yaw")
	_assert(float(rig.get("free_look_yaw")) < fl_yaw - 0.3, "Controller right stick must rotate free_look_yaw")

	# Step rig and verify visual rotation includes orbit + centered shoulder offset
	for _i in range(25):
		rig.update_rig(0.05, false, false)
	var arm := rig.get_node("SpringArm3D") as SpringArm3D
	_assert(absf(arm.position.x) < 0.05, "Free-look must center shoulder_offset.x near 0 (got %.3f)" % arm.position.x)
	_assert(arm.spring_length > 1.95, "Free-look must extend spring_length around ~2.05m (got %.3f)" % arm.spring_length)
	_assert(absf(angle_difference(rig.rotation.y, rig.yaw + float(rig.get("free_look_yaw")))) < 0.02,
		"CameraPivot rotation.y must equal yaw + free_look_yaw during free-look")
	rig.free()


func _test_return_shortest_angle_and_aim_cancel() -> void:
	var rig := _make_rig()
	if not rig.has_method("set_free_look"):
		rig.free()
		return
	rig.call("set_free_look", true)
	rig.apply_mouse_delta(Vector2(-300.0, -20.0))
	# Entering ADS cancels free-look immediately
	rig.update_rig(0.05, true, false)
	_assert(not bool(rig.get("is_free_look")), "Aiming (ADS) must cancel free-look")
	# Stepping updates smoothly returns free_look_yaw and pitch to 0
	for _i in range(45):
		rig.update_rig(0.05, false, false)
	_assert(absf(float(rig.get("free_look_yaw"))) < 0.01, "free_look_yaw must return smoothly to 0 after release")
	_assert(absf(float(rig.get("free_look_pitch"))) < 0.01, "free_look_pitch must return smoothly to 0 after release")

	# Entering FPS mode cancels free-look immediately and snaps offsets to 0
	rig.call("set_free_look", true)
	rig.apply_mouse_delta(Vector2(150.0, 0.0))
	rig.set_fps_mode(true, true)
	_assert(not bool(rig.get("is_free_look")), "FPS mode must disable free-look")
	_assert(is_equal_approx(float(rig.get("free_look_yaw")), 0.0), "FPS mode must reset free_look_yaw to 0")
	rig.free()


func _test_player_body_stays_locked_and_r3_safe() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var player := PlayerScene.instantiate()
	host.add_child(player)
	await process_frame

	# R3 / toggle_fps_centered must NOT trigger Doom FPS center while in TPS
	_assert(not bool(player.call("toggle_fps_centered")), "toggle_fps_centered must return false in TPS so R3 does not conflict")

	var rig := player.get_node("CameraPivot")
	var vr := player.get_node("VisualRoot") as Node3D
	if rig != null and rig.has_method("set_free_look"):
		rig.set("yaw", 0.4)
		vr.rotation.y = 0.4
		rig.call("set_free_look", true)
		rig.call("apply_mouse_delta", Vector2(-200.0, 0.0))
		rig.call("update_rig", 0.05, false, false)
		_assert(is_equal_approx(vr.rotation.y, 0.4), "VisualRoot rotation must remain locked while orbiting camera in free-look")
		_assert(absf(angle_difference(rig.rotation.y, 0.4)) > 0.25, "CameraPivot must orbit away from VisualRoot during free-look")

	host.queue_free()
	await process_frame
