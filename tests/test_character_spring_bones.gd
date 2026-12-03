extends SceneTree
## Headless TDD test suite for Phase 0: Master Rig secondary bones (Breast_L/R, Butt_L/R),
## AnimLibraryLoader track filtering, and dynamic SpringBoneSimulator3D setup.

const AnimLoaderRef := preload("res://scripts/game/anim_library_loader.gd")
const SkinHelperRef := preload("res://scripts/game/player_skin_helper.gd")
const BalanceDBRef := preload("res://scripts/game/balance_db.gd")

const SECONDARY_BONES := {
	"Breast_L": "UpperChest",
	"Breast_L_End": "Breast_L",
	"Breast_R": "UpperChest",
	"Breast_R_End": "Breast_R",
	"Butt_L": "Hips",
	"Butt_L_End": "Butt_L",
	"Butt_R": "Hips",
	"Butt_R_End": "Butt_R",
}

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run_all")


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("FAIL: " + msg)


func _run_all() -> void:
	_test_legacy_isabela_unmodified()
	_test_master_rig_bones_in_glb("res://assets/SK_Isabela/SK_Isabela_Leeloo.glb")
	_test_master_rig_bones_in_glb("res://assets/SK_Isabela/SK_Isabela_Nomad.glb")
	_test_anim_loader_filters_secondary_bones()
	_test_spring_helper_dynamic_setup()
	_test_skin_helper_wires_spring_bones()

	if _failures.is_empty():
		print("PASS: test_character_spring_bones (all assertions passed)")
		quit(0)
	else:
		print("FAIL: test_character_spring_bones (%d failures)" % _failures.size())
		for f in _failures:
			print("  - " + f)
		quit(1)


func _find_skeleton(root: Node) -> Skeleton3D:
	if root == null:
		return null
	var sk := root.get_node_or_null("Armature_Isabela/Skeleton3D") as Skeleton3D
	if sk != null:
		return sk
	var all := root.find_children("*", "Skeleton3D", true, false)
	return all[0] as Skeleton3D if not all.is_empty() else null


func _test_legacy_isabela_unmodified() -> void:
	var ps := load("res://assets/SK_Isabela/SK_Isabela.glb") as PackedScene
	_assert(ps != null, "Legacy SK_Isabela.glb must load")
	if ps == null:
		return
	var inst := ps.instantiate()
	var sk := _find_skeleton(inst)
	_assert(sk != null, "Legacy SK_Isabela.glb must have Skeleton3D")
	if sk != null:
		_assert(sk.get_bone_count() == 84, "Legacy SK_Isabela.glb must stay unmodified at 84 bones (got %d)" % sk.get_bone_count())
	inst.free()


func _test_master_rig_bones_in_glb(path: String) -> void:
	var ps := load(path) as PackedScene
	_assert(ps != null, "Failed to load %s" % path)
	if ps == null:
		return
	var inst := ps.instantiate()
	var sk := _find_skeleton(inst)
	_assert(sk != null, "%s must have Skeleton3D" % path)
	if sk != null:
		_assert(sk.get_bone_count() == 92, "%s must have 92 bones (84 base + 8 secondary), got %d" % [path, sk.get_bone_count()])
		for bname in SECONDARY_BONES.keys():
			var idx := sk.find_bone(bname)
			_assert(idx >= 0, "%s missing bone %s" % [path, bname])
			if idx >= 0:
				var pidx := sk.get_bone_parent(idx)
				var pname := sk.get_bone_name(pidx) if pidx >= 0 else ""
				_assert(pname == SECONDARY_BONES[bname], "%s bone %s parent expected %s got %s" % [path, bname, SECONDARY_BONES[bname], pname])
		var body := sk.get_node_or_null("SK_Isabela_Body") as MeshInstance3D
		_assert(body != null, "%s missing SK_Isabela_Body mesh" % path)
		if body != null:
			_assert(body.get_blend_shape_count() == 52, "%s must preserve 52 ARKit blendshapes (got %d)" % [path, body.get_blend_shape_count()])
	inst.free()


func _test_anim_loader_filters_secondary_bones() -> void:
	var anim := Animation.new()
	var kept_bones := ["Hips", "UpperChest", "RightHand"]
	var stripped_bones := ["Hair_Front_L_01", "Breast_L", "Breast_L_End", "Breast_R", "Butt_L", "Butt_R", "LeftEye", "RightEye"]
	for b in kept_bones + stripped_bones:
		var t := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(t, NodePath("Skeleton3D:" + b))
	AnimLoaderRef._normalize_tracks(anim)
	var remaining: Array[String] = []
	for i in range(anim.get_track_count()):
		remaining.append(String(anim.track_get_path(i)))
	for b in kept_bones:
		_assert(("Armature_Isabela/Skeleton3D:" + b) in remaining, "AnimLoader must keep track for " + b)
	for b in stripped_bones:
		var found := false
		for r in remaining:
			if r.ends_with(":" + b):
				found = true
		_assert(not found, "AnimLoader must strip track for " + b)


func _test_spring_helper_dynamic_setup() -> void:
	var helper_path := "res://scripts/game/character_spring_helper.gd"
	_assert(ResourceLoader.exists(helper_path), "CharacterSpringHelper script must exist")
	if not ResourceLoader.exists(helper_path):
		return
	var helper := load(helper_path)
	var ps := load("res://assets/SK_Isabela/SK_Isabela_Leeloo.glb") as PackedScene
	if ps == null:
		return
	var inst := ps.instantiate() as Node3D
	var sim: SpringBoneSimulator3D = helper.call("setup_spring_bones", inst, "natural")
	_assert(sim != null, "setup_spring_bones must return a SpringBoneSimulator3D for Leeloo")
	if sim != null:
		_assert(sim.get_setting_count() == 11, "Natural preset on Master Rig must configure 11 chains (7 hair + 4 body), got %d" % sim.get_setting_count())
		var roots: Array[String] = []
		for i in range(sim.get_setting_count()):
			roots.append(sim.get_root_bone_name(i))
		for req in ["Hair_Front_L_01", "Breast_L", "Breast_R", "Butt_L", "Butt_R"]:
			_assert(req in roots, "SpringBoneSimulator3D missing chain root: " + req)
		var b_idx := roots.find("Breast_L")
		if b_idx >= 0:
			_assert(sim.get_stiffness(b_idx) >= 1.5 and sim.get_stiffness(b_idx) <= 4.0, "Breast_L stiffness must be natural/firm (1.5..4.0)")
			_assert(sim.get_drag(b_idx) >= 0.55 and sim.get_drag(b_idx) <= 0.90, "Breast_L drag must be controlled (0.55..0.90)")
		# Verify 'off' preset disables body chains while keeping hair chains
		helper.call("setup_spring_bones", inst, "off")
		_assert(sim.get_setting_count() == 7, "Off preset must keep only 7 hair chains, got %d" % sim.get_setting_count())
		# Verify 'subtle' preset has firmer stiffness than 'natural'
		helper.call("setup_spring_bones", inst, "natural")
		var nat_stiff := sim.get_stiffness(roots.find("Breast_L")) if roots.find("Breast_L") >= 0 else 0.0
		helper.call("setup_spring_bones", inst, "subtle")
		var sub_stiff := sim.get_stiffness(roots.find("Breast_L")) if roots.find("Breast_L") >= 0 else 0.0
		_assert(sub_stiff > nat_stiff, "Subtle preset must be firmer than natural preset")
	inst.free()

	# Verify graceful handling on legacy 84-bone SK_Isabela (7 hair chains, 0 body chains)
	var leg_ps := load("res://assets/SK_Isabela/SK_Isabela.glb") as PackedScene
	if leg_ps != null:
		var leg := leg_ps.instantiate() as Node3D
		var leg_sim: SpringBoneSimulator3D = helper.call("setup_spring_bones", leg, "natural")
		_assert(leg_sim != null and leg_sim.get_setting_count() == 7, "Legacy 84-bone SK_Isabela must safely configure 7 hair chains")
		leg.free()


func _test_skin_helper_wires_spring_bones() -> void:
	var db := BalanceDBRef.new()
	db.load_from_file("res://data/game_balance.json")
	var dummy_player := Node3D.new()
	var vr := Node3D.new()
	vr.name = "VisualRoot"
	dummy_player.add_child(vr)
	SkinHelperRef.apply_skin_and_helmet(dummy_player, "isabela_nomad", "none", db)
	var model := vr.get_node_or_null("SK_Isabela") as Node3D
	_assert(model != null, "PlayerSkinHelper must instantiate isabela_nomad")
	if model != null:
		var sk := _find_skeleton(model)
		var sim := sk.get_node_or_null("SpringBoneSimulator3D") as SpringBoneSimulator3D if sk != null else null
		_assert(sim != null, "PlayerSkinHelper must attach SpringBoneSimulator3D dynamically to swapped skins")
		if sim != null:
			_assert(sim.get_setting_count() >= 4, "Nomad skin must receive body SpringBone chains (got %d)" % sim.get_setting_count())
	dummy_player.free()
