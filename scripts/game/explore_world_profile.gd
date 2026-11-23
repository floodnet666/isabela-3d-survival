class_name ExploreWorldProfile
extends RefCounted
## World profiles (balanced, urban_sprawl, wilderness_frontier, elemental_extremes) and 40m soft world boundary pushback.

const DEFAULT_BOUNDS_HALF_M := 2048.0
const BOUNDARY_WARN_MARGIN_M := 40.0
const PUSHBACK_ACCEL_MPS2 := 28.0

const PROFILES := {
	"balanced": {
		"id": "balanced",
		"label": "Equilibrado",
		"desc": "Distribuição padrão dos 7 biomas, oásis e ruínas.",
		"spawn_probability": 0.78,
		"plateau_scale": 1.0,
		"ridge_mult": 1.0,
		"water_basin_prob": 0.56,
		"temp_target": 0.5, "temp_blend": 0.0, "moist_target": 0.5, "moist_blend": 0.0, "contrast": 1.0,
	},
	"urban_sprawl": {
		"id": "urban_sprawl",
		"label": "Metrópole em Ruínas",
		"desc": "Mais cidades, platôs maiores (+30%) e predomínio Blade Runner.",
		"spawn_probability": 0.94,
		"plateau_scale": 1.30,
		"ridge_mult": 0.88,
		"water_basin_prob": 0.48,
		"temp_target": 0.45, "temp_blend": 0.52, "moist_target": 0.34, "moist_blend": 0.48, "contrast": 1.0,
	},
	"wilderness_frontier": {
		"id": "wilderness_frontier",
		"label": "Fronteira Selvagem",
		"desc": "Menos cidades, florestas/desertos vastos, oásis e montanhas.",
		"spawn_probability": 0.36,
		"plateau_scale": 0.92,
		"ridge_mult": 1.24,
		"water_basin_prob": 0.80,
		"temp_target": 0.48, "temp_blend": 0.18, "moist_target": 0.75, "moist_blend": 0.24, "contrast": 1.0,
	},
	"elemental_extremes": {
		"id": "elemental_extremes",
		"label": "Extremos Elementais",
		"desc": "Amplitude térmica e relevo extremos: geleiras e caldeiras.",
		"spawn_probability": 0.70,
		"plateau_scale": 1.0,
		"ridge_mult": 1.38,
		"water_basin_prob": 0.56,
		"temp_target": 0.5, "temp_blend": 0.0, "moist_target": 0.5, "moist_blend": 0.0, "contrast": 1.75,
	},
}


static func get_profile_ids() -> Array[String]:
	return ["balanced", "urban_sprawl", "wilderness_frontier", "elemental_extremes"]


static func normalize_id(profile_id: String) -> String:
	return profile_id if PROFILES.has(profile_id) else "balanced"


static func get_profile_cfg(profile_id: String) -> Dictionary:
	return (PROFILES.get(normalize_id(profile_id), PROFILES["balanced"]) as Dictionary).duplicate()


static func apply_to_spec(base_spec: Dictionary, profile_id: String) -> Dictionary:
	var pid := normalize_id(profile_id)
	var cfg := get_profile_cfg(pid)
	var out := base_spec.duplicate(true)
	out["world_profile_id"] = pid
	out["water_basin_prob"] = float(cfg["water_basin_prob"])
	out["profile_params"] = cfg
	var st: Dictionary = out.get("settlements", {})
	st["spawn_probability"] = float(cfg["spawn_probability"])
	st["plateau_radius_m"] = float(st.get("plateau_radius_m", 46.0)) * float(cfg["plateau_scale"])
	out["settlements"] = st
	var ter: Dictionary = out.get("terrain", {})
	ter["ridge_weight"] = float(ter.get("ridge_weight", 26.0)) * float(cfg["ridge_mult"])
	if pid == "wilderness_frontier":
		ter["temp_scale_m"] = float(ter.get("temp_scale_m", 1350.0)) * 1.25
		ter["moisture_scale_m"] = float(ter.get("moisture_scale_m", 1180.0)) * 1.25
	out["terrain"] = ter
	return out


static func modulate_climate(temp: float, moist: float, profile_or_id: Variant) -> Vector2:
	var cfg: Dictionary = profile_or_id if profile_or_id is Dictionary else get_profile_cfg(str(profile_or_id))
	var t := temp
	var m := moist
	var contrast := float(cfg.get("contrast", 1.0))
	if not is_equal_approx(contrast, 1.0):
		t = clampf(0.5 + (t - 0.5) * contrast, 0.0, 1.0)
		m = clampf(0.5 + (m - 0.5) * (contrast * 0.94), 0.0, 1.0)
	var tb := float(cfg.get("temp_blend", 0.0))
	var mb := float(cfg.get("moist_blend", 0.0))
	if tb > 0.0:
		t = clampf(lerpf(t, float(cfg.get("temp_target", 0.5)), tb), 0.0, 1.0)
	if mb > 0.0:
		m = clampf(lerpf(m, float(cfg.get("moist_target", 0.5)), mb), 0.0, 1.0)
	return Vector2(t, m)


static func is_within_bounds(x: float, z: float, bounds_half_m: float = DEFAULT_BOUNDS_HALF_M, margin_m: float = 0.0) -> bool:
	var lim := maxf(32.0, bounds_half_m - margin_m)
	return absf(x) <= lim and absf(z) <= lim


static func clamp_spawn_pos(pos: Vector3, bounds_half_m: float = DEFAULT_BOUNDS_HALF_M, margin_m: float = 8.0) -> Vector3:
	var lim := maxf(32.0, bounds_half_m - margin_m)
	return Vector3(clampf(pos.x, -lim, lim), pos.y, clampf(pos.z, -lim, lim))


static func get_boundary_warning_alpha(pos: Vector3, bounds_half_m: float = DEFAULT_BOUNDS_HALF_M) -> float:
	var warn_start := maxf(32.0, bounds_half_m - BOUNDARY_WARN_MARGIN_M)
	var max_coord := maxf(absf(pos.x), absf(pos.z))
	if max_coord <= warn_start:
		return 0.0
	return clampf((max_coord - warn_start) / BOUNDARY_WARN_MARGIN_M, 0.0, 1.0)


static func clamp_and_pushback_player(player: Node3D, delta: float, bounds_half_m: float = DEFAULT_BOUNDS_HALF_M) -> float:
	if player == null or not is_instance_valid(player):
		return 0.0
	var pos := player.global_position if player.is_inside_tree() else player.position
	var warn_start := maxf(32.0, bounds_half_m - BOUNDARY_WARN_MARGIN_M)
	var alpha := get_boundary_warning_alpha(pos, bounds_half_m)
	var push := Vector3.ZERO
	if absf(pos.x) > warn_start:
		push.x = -signf(pos.x) * alpha
	if absf(pos.z) > warn_start:
		push.z = -signf(pos.z) * alpha
	if push.length_squared() > 0.0001 and player is CharacterBody3D:
		(player as CharacterBody3D).velocity += push.normalized() * (PUSHBACK_ACCEL_MPS2 * alpha * maxf(0.001, delta))
	var nx := pos.x
	var nz := pos.z
	var clamped := false
	if absf(nx) > bounds_half_m:
		nx = clampf(nx, -bounds_half_m, bounds_half_m)
		clamped = true
		if player is CharacterBody3D and signf((player as CharacterBody3D).velocity.x) == signf(pos.x):
			(player as CharacterBody3D).velocity.x = 0.0
	if absf(nz) > bounds_half_m:
		nz = clampf(nz, -bounds_half_m, bounds_half_m)
		clamped = true
		if player is CharacterBody3D and signf((player as CharacterBody3D).velocity.z) == signf(pos.z):
			(player as CharacterBody3D).velocity.z = 0.0
	if clamped:
		var out_p := Vector3(nx, pos.y, nz)
		if player.is_inside_tree():
			player.global_position = out_p
		else:
			player.position = out_p
	return alpha
