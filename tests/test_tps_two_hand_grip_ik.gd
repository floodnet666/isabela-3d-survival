extends SceneTree

const BalanceDBRef := preload("res://scripts/game/balance_db.gd")
const UpgradeSystemRef := preload("res://scripts/game/upgrade_system.gd")
const WeaponLoadoutRef := preload("res://scripts/game/weapon_loadout.gd")
const PlayerScene := preload("res://scenes/game/player_isabela.tscn")
const SettingsManagerRef := preload("res://scripts/game/settings_manager.gd")

var _failures: int = 0


func _init() -> void:
	call_deferred("_run_all")


func _check(cond: bool, msg: String) -> bool:
	if not cond:
		_failures += 1
		push_error("TWO_HAND_GRIP_TEST_FAILED: " + msg)
		return false
	return true


func _compute_left_palm_world(sk: Skeleton3D) -> Vector3:
	var body := sk.get_node_or_null("SK_Isabela_Body") as MeshInstance3D
	if body == null or body.mesh == null or body.skin == null:
		return sk.global_transform * (sk.get_bone_global_pose(sk.find_bone("LeftHand")) * Vector3(0.096, 0.064, 0.100))
	var mesh := body.mesh
	var skin := body.skin
	var bind_to_bone := {}
	for bi in range(skin.get_bind_count()):
		var sb := sk.find_bone(skin.get_bind_name(bi))
		if sb >= 0:
			bind_to_bone[bi] = sb
	var watch := {}
	for b in ["LeftHand", "LeftThumbDistal", "LeftIndexDistal", "LeftMiddleDistal"]:
		var idx := sk.find_bone(b)
		if idx >= 0:
			watch[idx] = true
	var sums := {}
	var counts := {}
	for s in range(mesh.get_surface_count()):
		var arrays := mesh.surface_get_arrays(s)
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var stride := bones.size() / verts.size()
		for vi in range(verts.size()):
			var sb: int = bind_to_bone.get(bones[vi * stride], bones[vi * stride])
			if watch.has(sb):
				var p_skel := Vector3.ZERO
				for k in range(stride):
					var bk := bones[vi * stride + k]
					var wk := weights[vi * stride + k]
					if wk <= 0.0001:
						continue
					p_skel += ((sk.get_bone_global_pose(bind_to_bone.get(bk, bk)) * skin.get_bind_pose(bk)) * verts[vi]) * wk
				sums[sb] = sums.get(sb, Vector3.ZERO) + (body.global_transform * p_skel)
				counts[sb] = counts.get(sb, 0) + 1
	var total := Vector3.ZERO
	var n_groups := 0
	for sb in sums.keys():
		total += (sums[sb] as Vector3) / float(counts[sb])
		n_groups += 1
	return total / float(maxi(1, n_groups))


func _run_all() -> void:
	SettingsManagerRef.set_config_path_for_test("user://test_two_hand_ik.cfg")
	SettingsManagerRef.reset_to_defaults(true)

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
	var wm := p.get_node("WeaponManager")
	var sk := anim.call("get_skeleton") as Skeleton3D

	# Test all 7 weapons in TPS Idle and Walking
	for slot in range(1, 8):
		lo.select_slot(slot)
		var def := lo.get_selected_def()
		var wid := str(def.get("id", ""))
		wm.refresh_equipped_mesh()

		_check(def.has("tps_left_hand_grip_pos"), "Weapon %s must define tps_left_hand_grip_pos in game_balance.json" % wid)
		_check(def.has("tps_left_hand_mode"), "Weapon %s must define tps_left_hand_mode in game_balance.json" % wid)

		for _i in range(30):
			anim.call("apply_pose", 0.033, Vector3.ZERO, true, false, 0.0, 0.0, 1, wid, 0.0, Vector2.ZERO)
		await process_frame

		var active_w := wm.get("_active_visual") as Node3D
		_check(active_w != null, "Active weapon visual must exist for %s" % wid)
		if active_w != null and def.has("tps_left_hand_grip_pos"):
			var g_arr: Array = def["tps_left_hand_grip_pos"]
			var target_local := Vector3(float(g_arr[0]), float(g_arr[1]), float(g_arr[2]))
			var target_world := active_w.to_global(target_local)
			var left_palm := _compute_left_palm_world(sk)
			var err_m := left_palm.distance_to(target_world)
			print("INFO: TPS %-15s left_palm_err=%.4fm (target_local=%s)" % [wid, err_m, str(target_local)])
			_check(err_m <= 0.032, "TPS %s left palm too far from foregrip/hilt target: %.4fm (expected <= 0.032m)" % [wid, err_m])

			# Also check while walking + aiming up slightly
			for _j in range(12):
				anim.call("apply_pose", 0.033, Vector3(0.0, 0.0, -4.5), true, false, 0.0, 0.0, 1, wid, 0.22, Vector2(0.0, -1.0))
			await process_frame
			var err_walk := _compute_left_palm_world(sk).distance_to(active_w.to_global(target_local))
			_check(err_walk <= 0.038, "TPS %s (walk+pitch) left palm too far from target: %.4fm (expected <= 0.038m)" % [wid, err_walk])

	# Verify Katana lower tsuka contact explicitly
	lo.select_slot(5)
	wm.refresh_equipped_mesh()
	for _i in range(25):
		anim.call("apply_pose", 0.033, Vector3.ZERO, true, false, 0.0, 0.0, 1, "katana", 0.0, Vector2.ZERO)
	await process_frame
	var kat_node := wm.get("_active_visual") as Node3D
	var kat_lp_local := kat_node.to_local(_compute_left_palm_world(sk))
	var radial_err := Vector2(kat_lp_local.x, kat_lp_local.z).length()
	print("INFO: Katana left_palm_in_katana_local=(%+.3f, %+.3f, %+.3f) radial=%.4fm" % [kat_lp_local.x, kat_lp_local.y, kat_lp_local.z, radial_err])
	_check(kat_lp_local.y >= -0.145 and kat_lp_local.y <= -0.045, "Katana left palm must clasp lower tsuka y in [-0.145, -0.045], got %.3f" % kat_lp_local.y)
	_check(radial_err <= 0.035, "Katana left palm must sit on hilt axis (radial <= 0.035m, got %.4f)" % radial_err)

	# Verify IK smoothly releases during reload (e.g. sniper)
	lo.select_slot(2)
	wm.refresh_equipped_mesh()
	anim.call("trigger_reload", "sniper")
	for _i in range(8):
		anim.call("apply_pose", 0.033, Vector3.ZERO, true, false, 0.0, 0.0, 1, "sniper", 0.0, Vector2.ZERO)
	var ik_w: float = float(anim.call("get_left_hand_ik_weight")) if anim.has_method("get_left_hand_ik_weight") else 1.0
	_check(ik_w < 0.25, "Left-hand IK must release during reload (weight=%.2f)" % ik_w)

	p.queue_free()
	SettingsManagerRef.set_config_path_for_test("")
	await process_frame
	if _failures == 0:
		print("ALL_TESTS_PASSED: test_tps_two_hand_grip_ik")
		quit(0)
	else:
		push_error("test_tps_two_hand_grip_ik FAILED (%d errors)" % _failures)
		quit(1)
