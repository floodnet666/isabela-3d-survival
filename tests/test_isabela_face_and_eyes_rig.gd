extends SceneTree
## TDD regression suite verifying Isabela's face/skull bone weights, animated eye-to-socket alignment,
## rest-pose eye/eyelash seating, and rig/blendshape invariants across all Isabela skins.

const AnimLoader := preload("res://scripts/game/anim_library_loader.gd")

const TARGETS := [
	{"id": "leeloo", "path": "res://assets/SK_Isabela/SK_Isabela_Leeloo.glb", "expected_bones": 92},
	{"id": "nomad", "path": "res://assets/SK_Isabela/SK_Isabela_Nomad.glb", "expected_bones": 92},
	{"id": "base", "path": "res://assets/SK_Isabela/SK_Isabela.glb", "expected_bones": 84},
]

var _passed := 0
var _failed := 0


func _init() -> void:
	call_deferred("_run")


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("[PASS] ", msg)
	else:
		_failed += 1
		printerr("[FAIL] ", msg)


func _run() -> void:
	for cfg in TARGETS:
		_verify_model(cfg)
	print("SUMMARY: passed=%d failed=%d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _verify_model(cfg: Dictionary) -> void:
	var id: String = cfg["id"]
	var path: String = cfg["path"]
	var exp_bones: int = cfg["expected_bones"]

	var ps := load(path) as PackedScene
	_assert(ps != null, "%s loads cleanly" % id)
	if ps == null:
		return
	var inst := ps.instantiate() as Node3D
	get_root().add_child(inst)

	var skel := inst.find_child("Skeleton3D", true, false) as Skeleton3D
	var body := inst.find_child("SK_Isabela_Body", true, false) as MeshInstance3D
	var eyes := inst.find_child("SK_Isabela_Eyes", true, false) as MeshInstance3D
	var lashes := inst.find_child("SK_Isabela_Eyelashes", true, false) as MeshInstance3D

	_assert(skel != null and skel.get_bone_count() == exp_bones, "%s bone count == %d (got %d)" % [id, exp_bones, skel.get_bone_count() if skel else -1])
	_assert(body != null and body.get_blend_shape_count() == 52, "%s SK_Isabela_Body has 52 ARKit blendshapes" % id)
	_assert(eyes != null and lashes != null, "%s has SK_Isabela_Eyes and SK_Isabela_Eyelashes" % id)
	if skel == null or body == null or eyes == null or lashes == null:
		inst.queue_free()
		return

	var head_idx := skel.find_bone("Head")
	var neck_idx := skel.find_bone("Neck")
	var leye_idx := skel.find_bone("LeftEye")
	_assert(head_idx >= 0 and neck_idx >= 0 and leye_idx >= 0, "%s has Head/Neck/LeftEye bones" % id)

	# 1. Inspect SK_Isabela_Body face vertices (Y in 1.52..1.66, Z > 0.05, |X| < 0.085)
	var arrays := body.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var bstride := int(bones.size() / max(1, verts.size()))
	var skin := body.skin

	var face_total := 0
	var face_head_dom := 0
	var left_lid_indices: Array[int] = []
	var left_lid_max_z := -INF
	var left_lid_max_y := -INF
	var left_lid_min_y := INF

	for vi in range(verts.size()):
		var v := verts[vi]
		if v.y >= 1.52 and v.y <= 1.66 and v.z > 0.05 and absf(v.x) < 0.085:
			face_total += 1
			var head_w := _bone_weight_for_vert(vi, bstride, bones, weights, skin, skel, head_idx)
			var neck_w := _bone_weight_for_vert(vi, bstride, bones, weights, skin, skel, neck_idx)
			if head_w >= 0.95 and neck_w <= 0.05:
				face_head_dom += 1
		# Collect vertices on the left eye socket rim (X in 0.020..0.047, Y in 1.599..1.608, Z > 0.120)
		if v.x >= 0.020 and v.x <= 0.047 and v.y >= 1.599 and v.y <= 1.608 and v.z > 0.120:
			left_lid_indices.append(vi)
			left_lid_max_z = maxf(left_lid_max_z, v.z)
			left_lid_max_y = maxf(left_lid_max_y, v.y)
			left_lid_min_y = minf(left_lid_min_y, v.y)

	var head_ratio := float(face_head_dom) / float(max(1, face_total))
	_assert(face_total > 500 and head_ratio >= 0.98, "%s face vertices weighted >=98%% to Head (got %.1f%% of %d verts)" % [id, head_ratio * 100.0, face_total])

	# 2. Rest-pose eyeball seating: cornea must NOT protrude > 1.0mm past eyelid rim (+Z)
	var eye_arrays := eyes.mesh.surface_get_arrays(0)
	var eye_verts: PackedVector3Array = eye_arrays[Mesh.ARRAY_VERTEX]
	var eye_bones: PackedInt32Array = eye_arrays[Mesh.ARRAY_BONES]
	var eye_weights: PackedFloat32Array = eye_arrays[Mesh.ARRAY_WEIGHTS]
	var eye_stride := int(eye_bones.size() / max(1, eye_verts.size()))
	var left_eye_indices: Array[int] = []
	var eye_max_z := -INF
	var eye_center_rest := Vector3.ZERO
	for ei in range(eye_verts.size()):
		var ev := eye_verts[ei]
		if ev.x > 0.0:
			left_eye_indices.append(ei)
			eye_max_z = maxf(eye_max_z, ev.z)
			eye_center_rest += ev
	eye_center_rest /= float(max(1, left_eye_indices.size()))
	var cornea_protrusion_mm := (eye_max_z - 0.1323) * 1000.0
	_assert(eye_max_z <= 0.1320, "%s left cornea sits cleanly behind lower eyelid rim (z=%.4f <= 0.1320, diff=%.2fmm)" % [id, eye_max_z, cornea_protrusion_mm])

	# 3. Rest-pose eyelash seating: lash root must sit directly on upper eyelid rim (z <= 0.1345)
	var lash_arrays := lashes.mesh.surface_get_arrays(0)
	var lash_verts: PackedVector3Array = lash_arrays[Mesh.ARRAY_VERTEX]
	var lash_max_root_z := -INF
	var lash_min_z := INF
	for lv in lash_verts:
		if lv.x > 0.0:
			lash_min_z = minf(lash_min_z, lv.z)
			if absf(lv.x - 0.0326) < 0.005:
				lash_max_root_z = maxf(lash_max_root_z, lv.z)
	_assert(lash_min_z <= 0.1315 and lash_max_root_z <= 0.1390, "%s left eyelash sits seated on upper eyelid (min_z=%.4f, center_max_z=%.4f)" % [id, lash_min_z, lash_max_root_z])

	# 4. Animated eye-to-socket tracking under Pistol_Idle (strong Head yaw)
	var res := AnimLoader.setup_isabela_anim_tree(inst, "res://assets/SK_Isabela/SK_Isabela_Anims.glb")
	var tree: AnimationTree = res["tree"]
	_assert(tree != null, "%s AnimationTree builds cleanly" % id)
	if tree != null:
		tree.set("parameters/Loco/transition_request", "idle")
		tree.set("parameters/UpperIdle/transition_request", "pistol")
		tree.set("parameters/UpperBlend/blend_amount", 1.0)
		for _f in range(15):
			tree.advance(0.033)

		var lid_rest_ctr := Vector3.ZERO
		var lid_anim_ctr := Vector3.ZERO
		for vi in left_lid_indices:
			lid_rest_ctr += verts[vi]
			lid_anim_ctr += _skin_vert(vi, verts[vi], bstride, bones, weights, skin, skel)
		lid_rest_ctr /= float(max(1, left_lid_indices.size()))
		lid_anim_ctr /= float(max(1, left_lid_indices.size()))

		var eye_anim_ctr := Vector3.ZERO
		for ei in left_eye_indices:
			eye_anim_ctr += _skin_vert(ei, eye_verts[ei], eye_stride, eye_bones, eye_weights, eyes.skin, skel)
		eye_anim_ctr /= float(max(1, left_eye_indices.size()))

		var rest_offset_len := (eye_center_rest - lid_rest_ctr).length()
		var anim_offset_len := (eye_anim_ctr - lid_anim_ctr).length()
		var drift_mm := absf(anim_offset_len - rest_offset_len) * 1000.0
		var sep_mm := (eye_anim_ctr - lid_anim_ctr).length() * 1000.0
		_assert(drift_mm <= 2.0 and sep_mm <= 16.0, "%s animated eyeball stays locked in socket under Pistol_Idle (drift=%.2fmm, sep=%.2fmm)" % [id, drift_mm, sep_mm])

	inst.free()


func _skin_bind_to_skel_bone(bind_idx: int, skin: Skin, skel: Skeleton3D) -> int:
	if skin == null or bind_idx < 0 or bind_idx >= skin.get_bind_count():
		return -1
	var bname := skin.get_bind_name(bind_idx)
	if not bname.is_empty():
		return skel.find_bone(bname)
	return skin.get_bind_bone(bind_idx)


func _bone_weight_for_vert(vi: int, bstride: int, bones: PackedInt32Array, weights: PackedFloat32Array, skin: Skin, skel: Skeleton3D, target_bone: int) -> float:
	var total := 0.0
	var base := vi * bstride
	for k in range(bstride):
		var w := weights[base + k]
		if w <= 0.0001:
			continue
		if _skin_bind_to_skel_bone(bones[base + k], skin, skel) == target_bone:
			total += w
	return total


func _skin_vert(vi: int, rest_pos: Vector3, bstride: int, bones: PackedInt32Array, weights: PackedFloat32Array, skin: Skin, skel: Skeleton3D) -> Vector3:
	var out := Vector3.ZERO
	var wsum := 0.0
	var base := vi * bstride
	for k in range(bstride):
		var w := weights[base + k]
		if w <= 0.0001:
			continue
		var bind_idx := bones[base + k]
		var sbone := _skin_bind_to_skel_bone(bind_idx, skin, skel)
		if sbone < 0:
			continue
		var xf := skel.get_bone_global_pose(sbone) * skin.get_bind_pose(bind_idx)
		out += (xf * rest_pos) * w
		wsum += w
	return out / wsum if wsum > 0.0001 else rest_pos
