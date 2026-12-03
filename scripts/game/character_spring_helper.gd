class_name CharacterSpringHelper
extends RefCounted
## Dynamically configures SpringBoneSimulator3D hair and soft-tissue chains on any Master Rig skeleton.

const HAIR_CHAINS := [
	{"root": "Hair_Front_L_01", "end": "Hair_Front_L_04", "stiffness": 0.55, "drag": 0.35, "gravity": 0.25, "radius": 0.0, "collide": true},
	{"root": "Hair_Front_R_01", "end": "Hair_Front_R_04", "stiffness": 0.55, "drag": 0.35, "gravity": 0.25, "radius": 0.0, "collide": true},
	{"root": "Hair_Side_L_01", "end": "Hair_Side_L_04", "stiffness": 0.45, "drag": 0.35, "gravity": 0.25, "radius": 0.0, "collide": true},
	{"root": "Hair_Side_R_01", "end": "Hair_Side_R_04", "stiffness": 0.45, "drag": 0.35, "gravity": 0.25, "radius": 0.0, "collide": true},
	{"root": "Hair_Back_L_01", "end": "Hair_Back_L_04", "stiffness": 0.45, "drag": 0.35, "gravity": 0.25, "radius": 0.0, "collide": true},
	{"root": "Hair_Back_C_01", "end": "Hair_Back_C_04", "stiffness": 0.45, "drag": 0.35, "gravity": 0.25, "radius": 0.0, "collide": true},
	{"root": "Hair_Back_R_01", "end": "Hair_Back_R_04", "stiffness": 0.45, "drag": 0.35, "gravity": 0.25, "radius": 0.0, "collide": true},
]

const BODY_CHAIN_DEFS := [
	{"root": "Breast_L", "end": "Breast_L_End", "kind": "breast", "radius": 0.0},
	{"root": "Breast_R", "end": "Breast_R_End", "kind": "breast", "radius": 0.0},
	{"root": "Butt_L", "end": "Butt_L_End", "kind": "butt", "radius": 0.0},
	{"root": "Butt_R", "end": "Butt_R_End", "kind": "butt", "radius": 0.0},
]

const BODY_PRESETS := {
	"off": {},
	"subtle": {
		"breast": {"stiffness": 3.40, "drag": 0.80, "gravity": 0.02},
		"butt": {"stiffness": 3.80, "drag": 0.84, "gravity": 0.01},
	},
	"natural": {
		"breast": {"stiffness": 2.40, "drag": 0.72, "gravity": 0.035},
		"butt": {"stiffness": 2.90, "drag": 0.78, "gravity": 0.02},
	},
}

const HEAD_COLLIDERS := [
	{"name": "Col_Head", "bone": "Head", "radius": 0.095},
	{"name": "Col_Neck", "bone": "Neck", "radius": 0.055},
	{"name": "Col_UpperChest", "bone": "UpperChest", "radius": 0.140},
]


static func setup_spring_bones(model: Node3D, body_preset: String = "natural") -> SpringBoneSimulator3D:
	if model == null:
		return null
	var skel := _find_skeleton(model)
	if skel == null:
		return null

	var preset_key := body_preset if BODY_PRESETS.has(body_preset) else "natural"
	var chains := _collect_valid_chains(skel, preset_key)
	var sim := skel.get_node_or_null("SpringBoneSimulator3D") as SpringBoneSimulator3D
	if chains.is_empty():
		if sim != null:
			sim.clear_settings()
		return sim

	if sim == null:
		sim = SpringBoneSimulator3D.new()
		sim.name = "SpringBoneSimulator3D"
		skel.add_child(sim)

	_ensure_colliders(sim, skel)
	sim.clear_settings()
	sim.set_setting_count(chains.size())

	for i in range(chains.size()):
		var cfg: Dictionary = chains[i]
		sim.set_root_bone_name(i, str(cfg["root"]))
		sim.set_end_bone_name(i, str(cfg["end"]))
		sim.set_stiffness(i, float(cfg["stiffness"]))
		sim.set_drag(i, float(cfg["drag"]))
		sim.set_gravity(i, float(cfg["gravity"]))
		sim.set_gravity_direction(i, Vector3(0.0, -1.0, 0.0))
		sim.set_radius(i, float(cfg["radius"]))
		sim.set_enable_all_child_collisions(i, bool(cfg.get("collide", false)))
		var center_bone := str(cfg.get("center_bone", ""))
		if not center_bone.is_empty() and skel.find_bone(center_bone) >= 0:
			sim.set_center_from(i, SpringBoneSimulator3D.CENTER_FROM_BONE)
			sim.set_center_bone_name(i, center_bone)
		else:
			sim.set_center_from(i, SpringBoneSimulator3D.CENTER_FROM_WORLD_ORIGIN)

	sim.reset()
	return sim


static func _collect_valid_chains(skel: Skeleton3D, preset_key: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for h in HAIR_CHAINS:
		if skel.find_bone(str(h["root"])) >= 0 and skel.find_bone(str(h["end"])) >= 0:
			out.append(h)

	var preset_cfg: Dictionary = BODY_PRESETS.get(preset_key, {})
	if not preset_cfg.is_empty():
		for b in BODY_CHAIN_DEFS:
			if skel.find_bone(str(b["root"])) >= 0 and skel.find_bone(str(b["end"])) >= 0:
				var kind := str(b["kind"])
				var params: Dictionary = preset_cfg.get(kind, {})
				if not params.is_empty():
					out.append({
						"root": b["root"],
						"end": b["end"],
						"stiffness": float(params["stiffness"]),
						"drag": float(params["drag"]),
						"gravity": float(params["gravity"]),
						"radius": float(b["radius"]),
						"collide": false,
						"center_bone": "Root",
					})
	return out


static func _ensure_colliders(sim: SpringBoneSimulator3D, skel: Skeleton3D) -> void:
	for col_cfg in HEAD_COLLIDERS:
		var bname := str(col_cfg["bone"])
		if skel.find_bone(bname) < 0:
			continue
		var cname := str(col_cfg["name"])
		var sphere := sim.get_node_or_null(cname) as SpringBoneCollisionSphere3D
		if sphere == null:
			sphere = SpringBoneCollisionSphere3D.new()
			sphere.name = cname
			sim.add_child(sphere)
		sphere.bone_name = bname
		sphere.radius = float(col_cfg["radius"])


static func _find_skeleton(model: Node3D) -> Skeleton3D:
	var sk := model.get_node_or_null("Armature_Isabela/Skeleton3D") as Skeleton3D
	if sk != null:
		return sk
	var all := model.find_children("*", "Skeleton3D", true, false)
	return all[0] as Skeleton3D if not all.is_empty() else null
