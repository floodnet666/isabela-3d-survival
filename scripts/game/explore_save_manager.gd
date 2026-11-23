class_name ExploreSaveManager
extends RefCounted
## JSON Save/Load manager for Explore Mode (user://explore_save.json) with isolated test path override.

const SaveHelperRef := preload("res://scripts/game/explore_save_helper.gd")
const ProfileRef := preload("res://scripts/game/explore_world_profile.gd")

const DEFAULT_SAVE_PATH := "user://explore_save.json"
const SCHEMA_VERSION := 1

static var _save_path_override: String = ""


static func set_save_path_for_test(path: String) -> void:
	_save_path_override = path


static func get_save_path() -> String:
	return _save_path_override if not _save_path_override.is_empty() else DEFAULT_SAVE_PATH


static func has_save() -> bool:
	var path := get_save_path()
	if not FileAccess.file_exists(path):
		return false
	return not load_save().is_empty()


static func load_save() -> Dictionary:
	var path := get_save_path()
	if not FileAccess.file_exists(path):
		return {}
	var txt := FileAccess.get_file_as_string(path)
	if txt.is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(txt)
	if not (parsed is Dictionary):
		return {}
	var d := parsed as Dictionary
	if int(d.get("schema_version", 0)) < 1:
		return {}
	if not d.has("seed") or not d.has("player"):
		return {}
	return d


static func delete_save() -> void:
	var path := get_save_path()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


static func write_save(payload: Dictionary) -> bool:
	var path := get_save_path()
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_error("ExploreSaveManager: failed to open %s for writing" % path)
		return false
	f.store_string(JSON.stringify(payload, "\t"))
	f.close()
	return true


static func build_save_payload(ctx: Dictionary) -> Dictionary:
	var prog: Dictionary = ctx.get("progression", {})
	var disc: Dictionary = ctx.get("discovery", {})
	return {
		"schema_version": SCHEMA_VERSION,
		"seed": str(ctx.get("seed", "BR2049_SECTOR_07")),
		"world_profile_id": ProfileRef.normalize_id(str(ctx.get("world_profile_id", "balanced"))),
		"saved_at_unix": int(Time.get_unix_time_from_system()),
		"world": {
			"time_of_day_hours": float(ctx.get("time_of_day_hours", 10.5)),
			"elapsed_s": float(ctx.get("elapsed_s", 0.0)),
		},
		"player": ctx.get("player", {}),
		"progression": {
			"level": int(prog.get("level", 1)),
			"xp": int(prog.get("xp", 0)),
			"xp_to_next": int(prog.get("xp_to_next", 80)),
			"kills": int(prog.get("kills", 0)),
			"score": int(prog.get("score", 0)),
			"upgrades_stacks": prog.get("upgrades_stacks", {}),
			"upgrade_stats": prog.get("upgrade_stats", {}),
		},
		"discovery": {
			"discovered_pois": disc.get("discovered_pois", {}),
			"cleared_dungeons": disc.get("cleared_dungeons", {}),
			"defeated_bosses": disc.get("defeated_bosses", {}),
			"opened_chests": disc.get("opened_chests", {}),
		},
	}


static func save_game(ctx: Dictionary) -> bool:
	return save_from_nodes(
		ctx.get("wm"), ctx.get("player"), ctx.get("loadout"),
		ctx.get("progression"), ctx.get("poi_registry"),
		float(ctx.get("elapsed_s", 0.0)),
		str(ctx.get("world_profile_id", "balanced")),
		ctx.get("discovery_extra", {})
	)


static func save_from_nodes(
	wm: Node,
	player: Node3D,
	loadout: Variant,
	progression: Variant,
	poi_registry: Variant,
	elapsed_s: float,
	profile_id: String = "balanced",
	discovery_extra: Dictionary = {}
) -> bool:
	var seed_val := "BR2049_SECTOR_07"
	var tod := 10.5
	var resolved_profile := profile_id
	if wm != null:
		var smplr: Variant = wm.get("sampler")
		if smplr != null:
			seed_val = str(smplr.spec.get("seed", seed_val))
			if smplr.spec.has("world_profile_id"):
				resolved_profile = str(smplr.spec.get("world_profile_id", resolved_profile))
		if wm.has_method("get_atmosphere"):
			var atmo: Node = wm.call("get_atmosphere")
			if atmo != null and atmo.has_method("get_time_hours"):
				tod = float(atmo.call("get_time_hours"))
	var prog_dict := {}
	if progression != null and progression.has_method("export_state"):
		prog_dict = progression.call("export_state")
	var disc_pois := {}
	if poi_registry != null and poi_registry.has_method("export_discovered"):
		disc_pois = poi_registry.call("export_discovered")
	var p_dict := SaveHelperRef.capture_player_state(player, loadout)
	if discovery_extra.has("surface_pos_override"):
		var sp: Vector3 = discovery_extra["surface_pos_override"]
		p_dict["pos"] = [sp.x, sp.y, sp.z]
	var payload := build_save_payload({
		"seed": seed_val,
		"world_profile_id": resolved_profile,
		"time_of_day_hours": tod,
		"elapsed_s": elapsed_s,
		"player": p_dict,
		"progression": prog_dict,
		"discovery": {
			"discovered_pois": disc_pois,
			"cleared_dungeons": discovery_extra.get("cleared_dungeons", {}),
			"defeated_bosses": discovery_extra.get("defeated_bosses", {}),
			"opened_chests": discovery_extra.get("opened_chests", {}),
		},
	})
	return write_save(payload)


static func apply_save_to_runtime(save_data: Dictionary, ctx: Dictionary) -> Dictionary:
	if save_data.is_empty():
		return {"elapsed_s": 0.0, "restored": false}
	var wm: Node = ctx.get("wm")
	var player: Node3D = ctx.get("player")
	var loadout: Variant = ctx.get("loadout")
	var progression: Variant = ctx.get("progression")
	var poi_registry: Variant = ctx.get("poi_registry")
	var world_d: Dictionary = save_data.get("world", {})

	if wm != null and wm.has_method("get_atmosphere"):
		var atmo: Node = wm.call("get_atmosphere")
		if atmo != null and atmo.has_method("set_time_hours"):
			atmo.call("set_time_hours", float(world_d.get("time_of_day_hours", 10.5)))
	if progression != null and progression.has_method("import_state"):
		progression.call("import_state", save_data.get("progression", {}), false)
	if player != null:
		SaveHelperRef.apply_player_state(player, save_data.get("player", {}), loadout)
	if poi_registry != null and poi_registry.has_method("import_discovered"):
		var disc: Dictionary = save_data.get("discovery", {})
		poi_registry.call("import_discovered", disc.get("discovered_pois", {}))
		if ctx.get("dungeon_mgr") != null and ctx.get("dungeon_mgr").has_method("import_state"):
			ctx.get("dungeon_mgr").call("import_state", disc)
		if ctx.get("world_events") != null and ctx.get("world_events").has_method("import_state"):
			ctx.get("world_events").call("import_state", disc)
	if wm != null and player != null and wm.has_method("update_streaming_for_pos"):
		wm.call("update_streaming_for_pos", player.global_position if player.is_inside_tree() else player.position, true)
	return {"elapsed_s": float(world_d.get("elapsed_s", 0.0)), "restored": true}


static func get_save_preview() -> Dictionary:
	var data := load_save()
	if data.is_empty():
		return {"exists": false}
	var prog: Dictionary = data.get("progression", {})
	var world: Dictionary = data.get("world", {})
	var disc: Dictionary = data.get("discovery", {})
	var pois: Dictionary = disc.get("discovered_pois", {})
	return {
		"exists": true,
		"seed": str(data.get("seed", "BR2049_SECTOR_07")),
		"world_profile_id": ProfileRef.normalize_id(str(data.get("world_profile_id", "balanced"))),
		"level": int(prog.get("level", 1)),
		"kills": int(prog.get("kills", 0)),
		"discovered_count": pois.size(),
		"elapsed_s": float(world.get("elapsed_s", 0.0)),
		"saved_at_unix": int(data.get("saved_at_unix", 0)),
	}
