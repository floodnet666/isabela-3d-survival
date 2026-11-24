class_name ExploreCavernController
extends Node3D
## Drives independent multi-axis Astrolabe ring rotations, holographic floating projections, and interior volumetric atmosphere blending.

const TerrainHelperRef := preload("res://scripts/game/explore_cavern_terrain_helper.gd")

var ring_outer: Node3D
var ring_mid: Node3D
var ring_inner: Node3D
var ring_core: Node3D
var holo_spinners: Array[Node3D] = []
var holo_floaters: Array[Dictionary] = []
var oculus_light: SpotLight3D
var godray_cone: MeshInstance3D

var _player: Node3D
var _atmosphere: Node
var _time_acc: float = 0.0
var _cavern_blend: float = 0.0


func bind_runtime(player_node: Node3D, atmo_node: Node) -> void:
	_player = player_node
	_atmosphere = atmo_node


func get_astrolabe_rings() -> Dictionary:
	return {
		"outer": ring_outer,
		"mid": ring_mid,
		"inner": ring_inner,
		"core": ring_core,
	}


func get_cavern_blend() -> float:
	return _cavern_blend


func _process(delta: float) -> void:
	_time_acc += delta
	if ring_outer != null:
		ring_outer.rotate_y(0.14 * delta)
		ring_outer.rotate_x(0.05 * delta)
	if ring_mid != null:
		ring_mid.rotate_x(-0.24 * delta)
		ring_mid.rotate_z(0.12 * delta)
	if ring_inner != null:
		ring_inner.rotate_z(0.38 * delta)
		ring_inner.rotate_y(-0.19 * delta)
	if ring_core != null:
		ring_core.rotate_y(0.62 * delta)
		ring_core.rotate_x(0.34 * delta)

	for i in range(holo_spinners.size()):
		var hs := holo_spinners[i]
		if hs != null:
			hs.rotate_y((0.18 if i % 2 == 0 else -0.22) * delta)
	for hf in holo_floaters:
		var n := hf.get("node") as Node3D
		if n != null:
			n.position.y = float(hf["base_y"]) + sin(_time_acc * 1.45 + float(hf["phase"])) * 0.16

	if _player != null and is_instance_valid(_player) and _atmosphere != null and _atmosphere.has_method("set_cavern_blend"):
		var target := TerrainHelperRef.compute_interior_factor(_player.global_position)
		_cavern_blend = move_toward(_cavern_blend, target, delta * 2.8)
		_atmosphere.call("set_cavern_blend", _cavern_blend)
