class_name ExploreTopologyHelper
extends RefCounted
## MST organic road segments, 6x6 WFC district solver, and stratified jittered scatter for ExploreWorldSampler.


static func hash2(ix: int, iz: int, seed_offset: int) -> float:
	var h: int = (ix * 374761393 + iz * 668265263 + seed_offset * 1442695041) & 0xFFFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
	h = h ^ (h >> 16)
	return float(h & 0xFFFFFF) / float(0x1000000)


static func dist_sq_point_segment(px: float, pz: float, ax: float, az: float, bx: float, bz: float) -> float:
	var dx := bx - ax
	var dz := bz - az
	var len_sq := dx * dx + dz * dz
	if len_sq <= 1e-8:
		return (px - ax) * (px - ax) + (pz - az) * (pz - az)
	var t := clampf(((px - ax) * dx + (pz - az) * dz) / len_sq, 0.0, 1.0)
	var cx := ax + t * dx
	var cz := az + t * dz
	return (px - cx) * (px - cx) + (pz - cz) * (pz - cz)


static func build_road_segments(nodes: Array, cell_size: float, seed_int: int, fbm_fn: Callable) -> Array:
	if nodes.size() < 2:
		return []
	var sorted := nodes.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ca: Array = a["cell"]
		var cb: Array = b["cell"]
		return int(ca[0]) < int(cb[0]) if int(ca[0]) != int(cb[0]) else int(ca[1]) < int(cb[1])
	)
	var n_count := sorted.size()
	var visited: Dictionary = {0: true}
	var edges: Array[Vector2i] = []
	var max_edge_sq := pow(cell_size * 2.2, 2.0)

	while visited.size() < n_count:
		var best_u := -1
		var best_v := -1
		var best_d2 := INF
		for u_key in visited.keys():
			var u := int(u_key)
			var nu: Dictionary = sorted[u]
			for v in range(n_count):
				if visited.has(v):
					continue
				var nv: Dictionary = sorted[v]
				var d2 := pow(float(nu["x"]) - float(nv["x"]), 2.0) + pow(float(nu["z"]) - float(nv["z"]), 2.0)
				if d2 < best_d2:
					best_d2 = d2
					best_u = u
					best_v = v
		if best_u < 0 or best_d2 > max_edge_sq:
			var added := false
			for i in range(n_count):
				if not visited.has(i):
					visited[i] = true
					added = true
					break
			if not added:
				break
		else:
			edges.append(Vector2i(mini(best_u, best_v), maxi(best_u, best_v)))
			visited[best_v] = true

	var segments: Array = []
	var subdivs := 6
	for e in edges:
		var nu: Dictionary = sorted[e.x]
		var nv: Dictionary = sorted[e.y]
		var ax := float(nu["x"])
		var az := float(nu["z"])
		var bx := float(nv["x"])
		var bz := float(nv["z"])
		var dx := bx - ax
		var dz := bz - az
		var dist := hypot(dx, dz)
		if dist < 1.0:
			continue
		var px_perp := -dz / dist
		var pz_perp := dx / dist
		var pts: Array[Vector2] = []
		for s in range(subdivs + 1):
			var t := float(s) / float(subdivs)
			var sin_env := sin(t * PI)
			var mx := ax + dx * t
			var mz := az + dz * t
			var off: float = float(fbm_fn.call(mx, mz, 95.0, 401, 2)) * minf(32.0, dist * 0.14) * sin_env
			pts.append(Vector2(mx + px_perp * off, mz + pz_perp * off))
		for s in range(pts.size() - 1):
			var p0 := pts[s]
			var p1 := pts[s + 1]
			segments.append({
				"ax": p0.x, "az": p0.y, "bx": p1.x, "bz": p1.y,
				"min_x": minf(p0.x, p1.x), "max_x": maxf(p0.x, p1.x),
				"min_z": minf(p0.y, p1.y), "max_z": maxf(p0.y, p1.y),
			})
	return segments


static func solve_wfc_district(settlements_cfg: Dictionary, seed_int: int, seed_label: String) -> Dictionary:
	var grid_n := int(settlements_cfg.get("wfc_grid_size", 6))
	var tiles: Array = settlements_cfg.get("wfc_tiles", [])
	if tiles.is_empty():
		return {"grid_size": grid_n, "cells": [], "contradictions_recovered": 0}

	var tile_ids: Array[String] = []
	var weights: Dictionary = {}
	var allowed_map: Dictionary = {}
	for t in tiles:
		var tid := str(t["id"])
		tile_ids.append(tid)
		weights[tid] = float(t.get("weight", 1.0))
		allowed_map[tid] = {}
		for n in t.get("allowed_neighbors", []):
			allowed_map[tid][str(n)] = true
	for tid in tile_ids:
		for other in allowed_map[tid].keys():
			if allowed_map.has(other):
				allowed_map[other][tid] = true

	var fallback_tile := tile_ids[0]
	for tid in tile_ids:
		if float(weights[tid]) > float(weights[fallback_tile]):
			fallback_tile = tid

	var contradictions := 0
	var rng := RandomNumberGenerator.new()
	for attempt in range(10):
		rng.seed = int(hash("%d:%s:%d" % [seed_int, seed_label, attempt]))
		var domain: Array = []
		var collapsed: Array = []
		for gy in range(grid_n):
			var d_row: Array = []
			var c_row: Array = []
			for gx in range(grid_n):
				var opts: Dictionary = {}
				for tid in tile_ids:
					opts[tid] = true
				d_row.append(opts)
				c_row.append("")
			domain.append(d_row)
			collapsed.append(c_row)

		# Seed central avenue spine point so every settlement has navigable roads
		if allowed_map.has("avenue"):
			var mid := grid_n / 2
			collapsed[mid][mid] = "avenue"
			domain[mid][mid] = {"avenue": true}
			var q0: Array[Vector2i] = [Vector2i(mid, mid)]
			_propagate_wfc(q0, grid_n, domain, collapsed, allowed_map)

		var failed := false
		while true:
			var best := Vector2i(-1, -1)
			var best_score := INF
			for gy in range(grid_n):
				for gx in range(grid_n):
					if not str(collapsed[gy][gx]).is_empty():
						continue
					var opts: Dictionary = domain[gy][gx]
					if opts.is_empty():
						failed = true
						break
					var ent := float(opts.size()) + rng.randf() * 0.05
					if ent < best_score:
						best_score = ent
						best = Vector2i(gx, gy)
				if failed:
					break
			if failed or best.x < 0:
				break

			var opts_list: Array = domain[best.y][best.x].keys()
			opts_list.sort()
			var chosen := _pick_weighted(opts_list, weights, rng)
			collapsed[best.y][best.x] = chosen
			domain[best.y][best.x] = {chosen: true}
			if not _propagate_wfc([best], grid_n, domain, collapsed, allowed_map):
				failed = true
				break

		if not failed:
			var out_grid: Array = []
			for gy in range(grid_n):
				var row: Array = []
				for gx in range(grid_n):
					var c := str(collapsed[gy][gx])
					row.append(c if not c.is_empty() else fallback_tile)
				out_grid.append(row)
			return {"grid_size": grid_n, "cells": out_grid, "contradictions_recovered": contradictions}
		contradictions += 1

	var fb_grid: Array = []
	for gy in range(grid_n):
		var row: Array = []
		for gx in range(grid_n):
			row.append("avenue" if (gy == 2 or gx == 2) else fallback_tile)
		fb_grid.append(row)
	return {"grid_size": grid_n, "cells": fb_grid, "contradictions_recovered": contradictions}


static func _propagate_wfc(queue: Array[Vector2i], grid_n: int, domain: Array, collapsed: Array, allowed_map: Dictionary) -> bool:
	var dirs: Array[Vector2i] = [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]
	while not queue.is_empty():
		var q: Vector2i = queue.pop_front()
		var q_opts: Dictionary = domain[q.y][q.x]
		var valid_nbr: Dictionary = {}
		for opt in q_opts.keys():
			for al in allowed_map.get(opt, {}).keys():
				valid_nbr[al] = true
		for d: Vector2i in dirs:
			var nx: int = q.x + d.x
			var ny: int = q.y + d.y
			if nx < 0 or nx >= grid_n or ny < 0 or ny >= grid_n:
				continue
			var before: Dictionary = domain[ny][nx]
			var after: Dictionary = {}
			for k in before.keys():
				if valid_nbr.has(k):
					after[k] = true
			if after.is_empty():
				return false
			if after.size() < before.size():
				domain[ny][nx] = after
				if after.size() == 1:
					collapsed[ny][nx] = str(after.keys()[0])
				queue.append(Vector2i(nx, ny))
	return true


static func _pick_weighted(opts: Array, weights: Dictionary, rng: RandomNumberGenerator) -> String:
	var total := 0.0
	for o in opts:
		total += maxf(0.01, float(weights.get(o, 1.0)))
	var pick := rng.randf() * total
	var acc := 0.0
	for o in opts:
		acc += maxf(0.01, float(weights.get(o, 1.0)))
		if pick <= acc:
			return str(o)
	return str(opts[opts.size() - 1])


static func hypot(a: float, b: float) -> float:
	return sqrt(a * a + b * b)


static func build_splat_rgba(splat_ch: int, road_w: float, slope_deg: float) -> Color:
	var cliff_w := smoothstep(28.0, 44.0, slope_deg)
	var ch0 := 1.0 if splat_ch == 0 else 0.0
	var ch1 := 1.0 if splat_ch >= 1 else 0.0
	var rem := maxf(0.0, 1.0 - cliff_w) * maxf(0.0, 1.0 - road_w)
	var r := ch0 * rem
	var g := ch1 * rem
	var b := road_w * maxf(0.0, 1.0 - cliff_w)
	var a := cliff_w
	var tot := maxf(r + g + b + a, 0.00001)
	return Color(r / tot, g / tot, b / tot, a / tot)


static func compute_biome_weights(biomes: Array, height_m: float, temp: float, moisture: float) -> PackedFloat32Array:
	var w := PackedFloat32Array()
	w.resize(7)
	for i in range(7):
		w[i] = 0.0
	var tot := 0.0
	for b in biomes:
		if str(b.get("id", "")) == "toxic_ash_basin":
			continue
		var ch := clampi(int(b.get("splat_channel", 0)), 0, 6)
		var er: Array = b.get("elevation_range", [-100.0, 200.0])
		var tr: Array = b.get("temp_range", [0.0, 1.0])
		var mr: Array = b.get("moisture_range", [0.0, 1.0])
		var e_pen := maxf(0.0, maxf(float(er[0]) - height_m, height_m - float(er[1]))) / 8.0
		var t_pen := maxf(0.0, maxf(float(tr[0]) - temp, temp - float(tr[1]))) * 3.0
		var m_pen := maxf(0.0, maxf(float(mr[0]) - moisture, moisture - float(mr[1]))) * 3.0
		var wt := exp(-(e_pen + t_pen + m_pen) * 11.0)
		w[ch] = maxf(w[ch], wt)
	for i in range(7):
		tot += w[i]
	if tot <= 1e-6:
		w[0] = 1.0
		return w
	for i in range(7):
		w[i] /= tot
	return w
