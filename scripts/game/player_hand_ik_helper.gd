class_name PlayerHandIKHelper
extends RefCounted
## Analytical 2-bone Left-Arm IK solver locking SK_Isabela's true skinned left fist onto each weapon's 3D foregrip/hilt in TPS.

const LEFT_PALM_LOCAL := Vector3(0.096, 0.064, 0.100)
const RIGHT_SOCKET_EULER := Vector3(1.35, 0.54, -0.26)

var _sk: Skeleton3D
var _i_rh: int = -1
var _i_upper: int = -1
var _i_lower: int = -1
var _i_hand: int = -1
var _len_upper: float = 0.27
var _len_lower: float = 0.26
var _left_fist_local_inv: Basis = Basis.IDENTITY
var _ik_weight: float = 0.0
var _suppress_left: float = 0.0
var _suppress_wid: String = ""


func bind(skeleton: Skeleton3D) -> void:
	_sk = skeleton
	_i_rh = -1
	_i_upper = -1
	_i_lower = -1
	_i_hand = -1
	_ik_weight = 0.0
	_suppress_left = 0.0
	_suppress_wid = ""
	if _sk == null:
		return
	_i_rh = _sk.find_bone("RightHand")
	_i_upper = _sk.find_bone("LeftUpperArm")
	_i_lower = _sk.find_bone("LeftLowerArm")
	_i_hand = _sk.find_bone("LeftHand")
	if _i_upper >= 0 and _i_lower >= 0 and _i_hand >= 0:
		var p_sh := _sk.get_bone_global_rest(_i_upper).origin
		var p_el := _sk.get_bone_global_rest(_i_lower).origin
		var p_wr := _sk.get_bone_global_rest(_i_hand).origin
		_len_upper = maxf(0.10, p_sh.distance_to(p_el))
		_len_lower = maxf(0.10, p_el.distance_to(p_wr))
		_left_fist_local_inv = _build_left_fist_basis().inverse()


static func _build_left_fist_basis() -> Basis:
	# Exact X-mirror of RightHand's calibrated WeaponSocket basis so LeftHand fist matches RightHand grip curvature
	var r_sock := Basis.from_euler(RIGHT_SOCKET_EULER)
	var ly := Vector3(-r_sock.y.x, r_sock.y.y, r_sock.y.z).normalized()
	var lz := Vector3(-r_sock.z.x, r_sock.z.y, r_sock.z.z).normalized()
	var lx := ly.cross(lz).normalized()
	ly = lz.cross(lx).normalized()
	return Basis(lx, ly, lz).orthonormalized()


func suppress_for(seconds: float, weapon_id: String = "") -> void:
	_suppress_left = maxf(_suppress_left, maxf(0.0, seconds))
	_suppress_wid = weapon_id


func get_weight() -> float:
	return _ik_weight


func get_left_palm_world_pos() -> Vector3:
	if _sk == null or _i_hand < 0:
		return Vector3.ZERO
	return _sk.global_transform * (_sk.get_bone_global_pose(_i_hand) * LEFT_PALM_LOCAL)


func apply(delta: float, weapon_socket: Node3D, active_weapon: Node3D, weapon_def: Dictionary, enabled: bool) -> void:
	if _sk == null or _i_upper < 0 or _i_lower < 0 or _i_hand < 0:
		return
	var wid := str(weapon_def.get("id", ""))
	if _suppress_left > 0.0 and not _suppress_wid.is_empty() and wid != _suppress_wid:
		_suppress_left = 0.0
	_suppress_left = maxf(0.0, _suppress_left - delta)

	var has_target := enabled and _suppress_left <= 0.0 and active_weapon != null and is_instance_valid(active_weapon) and weapon_def.has("tps_left_hand_grip_pos")
	var target_w := 1.0 if has_target else 0.0
	_ik_weight = move_toward(_ik_weight, target_w, delta * (20.0 if target_w < _ik_weight else 16.0))
	if _ik_weight <= 0.005 or active_weapon == null or not is_instance_valid(active_weapon) or not weapon_def.has("tps_left_hand_grip_pos"):
		return

	var pos_arr: Array = weapon_def.get("tps_left_hand_grip_pos", [0.0, 0.0, 0.0])
	if pos_arr.size() < 3:
		return
	var grip_local := Vector3(float(pos_arr[0]), float(pos_arr[1]), float(pos_arr[2]))
	var mode := str(weapon_def.get("tps_left_hand_mode", "cradle"))
	var rot_arr: Array = weapon_def.get("tps_left_hand_grip_rot_deg", [0.0, 0.0, 0.0])
	var rot_off := Vector3(
		deg_to_rad(float(rot_arr[0])) if rot_arr.size() >= 1 else 0.0,
		deg_to_rad(float(rot_arr[1])) if rot_arr.size() >= 2 else 0.0,
		deg_to_rad(float(rot_arr[2])) if rot_arr.size() >= 3 else 0.0
	)

	# Zero-lag synchronous weapon transform in Skeleton3D space
	var w_in_sk: Transform3D
	if _i_rh >= 0 and weapon_socket != null and is_instance_valid(weapon_socket):
		w_in_sk = _sk.get_bone_global_pose(_i_rh) * weapon_socket.transform * active_weapon.transform
	elif active_weapon.is_inside_tree():
		w_in_sk = _sk.global_transform.affine_inverse() * active_weapon.global_transform
	else:
		return
	var target_palm_sk := w_in_sk * grip_local

	var sh_gp := _sk.get_bone_global_pose(_i_upper)
	var el_gp := _sk.get_bone_global_pose(_i_lower)
	var wr_gp := _sk.get_bone_global_pose(_i_hand)

	var target_hand_basis := _compute_target_hand_basis(w_in_sk.basis, mode, rot_off)
	var blended_hand_basis := wr_gp.basis.slerp(target_hand_basis, _ik_weight).orthonormalized()
	var target_wr_full := target_palm_sk - blended_hand_basis * LEFT_PALM_LOCAL
	var target_wr := wr_gp.origin.lerp(target_wr_full, _ik_weight)

	_solve_two_bone_arm(sh_gp, el_gp, target_wr, blended_hand_basis)


func _compute_target_hand_basis(w_basis: Basis, mode: String, rot_off: Vector3) -> Basis:
	var desired_grip := w_basis.orthonormalized()
	if mode == "cradle":
		# Supinate left fist +78 deg around weapon +Z so palm faces UP cradling barrel/pump/handguard
		desired_grip = (desired_grip * Basis(Vector3(0.0, 0.0, 1.0), deg_to_rad(78.0))).orthonormalized()
	elif mode == "pistol_support":
		# Slight inward wrap around the right hand / pistol grip
		desired_grip = (desired_grip * Basis(Vector3(0.0, 1.0, 0.0), deg_to_rad(-16.0))).orthonormalized()
	# "hilt" keeps weapon basis directly (thumb up along +Y hilt, knuckles forward -Z)
	if rot_off.length_squared() > 0.00001:
		desired_grip = (desired_grip * Basis.from_euler(rot_off, EULER_ORDER_YXZ)).orthonormalized()
	return (desired_grip * _left_fist_local_inv).orthonormalized()


func _solve_two_bone_arm(sh_gp: Transform3D, el_gp: Transform3D, target_wr: Vector3, target_hand_basis: Basis) -> void:
	var p_sh := sh_gp.origin
	var p_el := el_gp.origin
	var l1 := _len_upper
	var l2 := _len_lower

	var to_tgt := target_wr - p_sh
	var raw_d := to_tgt.length()
	if raw_d < 0.001:
		return
	var dir := to_tgt / raw_d
	var d := clampf(raw_d, absf(l1 - l2) + 0.015, (l1 + l2) * 0.992)
	var cos_a := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var sin_a := sqrt(maxf(0.0, 1.0 - cos_a * cos_a))

	# Anatomical elbow pole: downward + slightly left-outward + back in Skeleton3D space (+Z forward, +X left, +Y up)
	var anim_hint := (p_el - p_sh).normalized()
	var pole := (Vector3(0.42, -0.84, -0.34).normalized() * 0.78 + anim_hint * 0.22).normalized()
	var bend_dir := pole - dir * pole.dot(dir)
	if bend_dir.length_squared() < 0.0001:
		bend_dir = Vector3(0.0, -1.0, 0.0) - dir * (-dir.y)
	bend_dir = bend_dir.normalized()

	var p_el_new := p_sh + dir * (l1 * cos_a) + bend_dir * (l1 * sin_a)
	var old_u := (p_el - p_sh).normalized()
	var new_u := (p_el_new - p_sh).normalized()
	var q_u := Quaternion(old_u, new_u)
	_set_bone_global_basis(_i_upper, (Basis(q_u) * sh_gp.basis).orthonormalized())

	var el_gp2 := _sk.get_bone_global_pose(_i_lower)
	var wr_gp2 := _sk.get_bone_global_pose(_i_hand)
	var old_l := (wr_gp2.origin - el_gp2.origin).normalized()
	var new_l := (target_wr - el_gp2.origin).normalized()
	var q_l := Quaternion(old_l, new_l)
	_set_bone_global_basis(_i_lower, (Basis(q_l) * el_gp2.basis).orthonormalized())

	_set_bone_global_basis(_i_hand, target_hand_basis)


func _set_bone_global_basis(bone_idx: int, desired_global_basis: Basis) -> void:
	var p_idx := _sk.get_bone_parent(bone_idx)
	var parent_b := _sk.get_bone_global_pose(p_idx).basis if p_idx >= 0 else Basis.IDENTITY
	var local_b := (parent_b.inverse() * desired_global_basis).orthonormalized()
	_sk.set_bone_pose_rotation(bone_idx, local_b.get_rotation_quaternion())
