class_name ExploreScatterHelper
extends RefCounted
## Stratified jittered MultiMesh scatter batch computation for ExploreChunkBuilder.

const TopoRef := preload("res://scripts/game/explore_topology_helper.gd")
const WaterRef := preload("res://scripts/game/explore_water_helper.gd")


static func compute_scatter_batches(
	cx: int,
	cz: int,
	lod: int,
	chunk_size_m: float,
	sampler: ExploreWorldSampler,
	settlements: Array,
	roads: Array,
	biome_counts: Dictionary,
	layer_ids_available: Array
) -> Dictionary:
	var layers_by_biome: Dictionary = {}
	for b in sampler.spec.get("biomes", []):
		layers_by_biome[str(b["id"])] = b.get("scatter_layers", [])

	var seen_layers: Dictionary = {}
	for bid in biome_counts.keys():
		for layer in layers_by_biome.get(bid, []):
			var lid := str(layer["id"])
			if not seen_layers.has(lid) and lid in layer_ids_available:
				seen_layers[lid] = layer

	var ox := float(cx) * chunk_size_m
	var oz := float(cz) * chunk_size_m
	var max_slope_global := float(sampler.spec.get("terrain", {}).get("max_slope_scatter_deg", 33.0))
	var batches: Dictionary = {}
	var layer_keys := seen_layers.keys()
	layer_keys.sort()

	for l_idx in range(layer_keys.size()):
		var lid := str(layer_keys[l_idx])
		if lod == 1 and lid in ["rock_cluster_a", "forest_bush", "oasis_reeds"]:
			continue
		var layer: Dictionary = seen_layers[lid]
		var density := int(layer.get("density_per_chunk", 8))
		if lod == 1:
			density = maxi(1, density / 2)
		var sub_n := maxi(1, int(ceil(sqrt(float(density)))))
		var stride := chunk_size_m / float(sub_n)
		var l_seed := sampler.seed_int + (l_idx + 1) * 1009
		var transforms: Array[Transform3D] = []

		for sz in range(sub_n):
			for sx in range(sub_n):
				if transforms.size() >= density:
					break
				var gx := cx * sub_n + sx
				var gz := cz * sub_n + sz
				var jx := 0.12 + 0.76 * TopoRef.hash2(gx, gz, l_seed + 13)
				var jz := 0.12 + 0.76 * TopoRef.hash2(gx, gz, l_seed + 37)
				var wx := ox + (float(sx) + jx) * stride
				var wz := oz + (float(sz) + jz) * stride
				if preload("res://scripts/game/explore_cavern_terrain_helper.gd").is_in_cavern_clear_zone(wx, wz, 44.0):
					continue
				var sp := sampler.sample_point(wx, wz, settlements, roads)
				if not _biome_has_layer(sp["biome"], lid):
					continue
				var h := float(sp["height_m"])
				if bool(sp["is_water"]) or h < sampler.sea_level_m + float(layer.get("water_margin_m", 0.8)):
					continue
				if float(sp["slope_deg"]) > minf(float(layer.get("max_slope_deg", 33.0)), max_slope_global):
					continue
				if bool(layer.get("avoid_roads", true)) and float(sp["road_weight"]) > 0.25:
					continue
				if bool(layer.get("avoid_settlements", true)) and float(sp["settlement_blend"]) > 0.35:
					continue
				var carve_w := float(WaterRef.sample_basin_carve(wx, wz, sampler)["weight"])
				if carve_w > (0.55 if lid in ["oasis_reeds", "palm_tree", "shore_rocks"] else 0.18):
					continue
				var sc := lerpf(float(layer.get("min_scale", 0.85)), float(layer.get("max_scale", 1.25)), TopoRef.hash2(gx, gz, l_seed + 71))
				var yaw := TopoRef.hash2(gx, gz, l_seed + 97) * TAU
				transforms.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * sc), Vector3(wx, h - 0.10, wz)))
		if not transforms.is_empty():
			batches[lid] = transforms
	return batches


static func _biome_has_layer(biome: Dictionary, layer_id: String) -> bool:
	for l in biome.get("scatter_layers", []):
		if str(l.get("id", "")) == layer_id:
			return true
	return false
