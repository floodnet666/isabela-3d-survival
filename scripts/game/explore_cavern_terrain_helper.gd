class_name ExploreCavernTerrainHelper
extends RefCounted
## Deterministic center-of-map (0, 0) terrain shaping, sanctuary exclusion, and interior detection for the Ancient Cavern.

const CAVERN_CENTER_Y := 8.0
const CAVERN_BEDROCK_Y := 7.2
const CAVERN_INNER_R_M := 36.0
const CAVERN_OUTER_R_M := 78.0
const CAVERN_EXCLUSION_R_M := 96.0


static func shape_height_at_center(x: float, z: float, raw_height: float) -> Dictionary:
	var r := sqrt(x * x + z * z)
	if r >= CAVERN_OUTER_R_M:
		return {"height": raw_height, "blend": 0.0}
	var w := 1.0 - smoothstep(CAVERN_INNER_R_M, CAVERN_OUTER_R_M, r)
	var target := CAVERN_BEDROCK_Y
	# Soft desert sand dunes framing the exterior cliffs (kept flat at central South stair approach)
	if r > 33.0:
		var dune_env := smoothstep(33.0, 44.0, r) * (1.0 - smoothstep(64.0, CAVERN_OUTER_R_M, r))
		var approach_clear := (1.0 - smoothstep(5.5, 11.5, absf(x))) * smoothstep(26.0, 48.0, z)
		var dune_h := 0.85 * sin(x * 0.14 + z * 0.09) + 0.55 * cos(z * 0.18 - x * 0.07)
		target += (dune_h + 0.55) * dune_env * (1.0 - approach_clear * 0.85)
	# South entrance causeway (+Z) ramps smoothly to CAVERN_CENTER_Y so terrain & stairs meet cleanly
	if z > 20.0 and absf(x) < 12.0:
		var path_w := (1.0 - smoothstep(5.5, 12.0, absf(x))) * smoothstep(20.0, 32.0, z)
		target = lerpf(target, CAVERN_CENTER_Y, path_w)
	return {"height": lerpf(raw_height, target, w), "blend": w}


static func is_in_cavern_clear_zone(x: float, z: float, radius_m: float = CAVERN_EXCLUSION_R_M) -> bool:
	return (x * x + z * z) < (radius_m * radius_m)


static func compute_interior_factor(pos: Vector3) -> float:
	# Interior chamber spans x in [-26.5..26.5], z in [-27..28], plus South entrance tunnel (|x| < 5.8, z in [24..35])
	if pos.y < CAVERN_CENTER_Y - 6.0 or pos.y > CAVERN_CENTER_Y + 24.0:
		return 0.0
	var dx := absf(pos.x) / 26.5
	var dz := absf(pos.z + 1.0) / 28.5
	var ell_r := sqrt(dx * dx + dz * dz)
	if ell_r <= 0.92:
		return 1.0
	if ell_r <= 1.08:
		return 1.0 - smoothstep(0.92, 1.08, ell_r)
	if pos.z >= 24.0 and pos.z <= 36.0 and absf(pos.x) <= 6.2:
		var lat := 1.0 - smoothstep(4.2, 6.2, absf(pos.x))
		var lon := 1.0 - smoothstep(30.5, 35.5, pos.z)
		return clampf(lat * lon, 0.0, 1.0)
	return 0.0


static func get_cavern_poi_dict() -> Dictionary:
	return {
		"id": "ancient_cavern_center",
		"name": "Caverna do Astrolábio",
		"type": "cavern",
		"x": 0.0,
		"z": 0.0,
		"y": CAVERN_CENTER_Y + 0.6,
		"spawn_x": 0.0,
		"spawn_z": 38.5,
		"discovery_radius_m": 28.0,
		"xp_reward": 250,
		"biome_id": "ancient_cavern",
	}
