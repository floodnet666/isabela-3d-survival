class_name ExploreSessionState
extends RefCounted
## Static session bridge between MainMenu/ExploreLaunchModalUI and ExploreWorldManager/ExploreCoordinator.

const ProfileRef := preload("res://scripts/game/explore_world_profile.gd")

static var has_pending: bool = false
static var seed_str: String = "BR2049_SECTOR_07"
static var world_profile_id: String = "balanced"
static var is_loading_save: bool = false
static var pending_save: Dictionary = {}
static var active_profile_id: String = "balanced"


static func start_new_world(seed_val: String, profile_id: String = "balanced") -> void:
	var clean_seed := seed_val.strip_edges()
	seed_str = clean_seed if not clean_seed.is_empty() else "BR2049_SECTOR_07"
	world_profile_id = ProfileRef.normalize_id(profile_id)
	active_profile_id = world_profile_id
	is_loading_save = false
	pending_save = {}
	has_pending = true


static func start_from_save(save_data: Dictionary) -> void:
	seed_str = str(save_data.get("seed", "BR2049_SECTOR_07"))
	world_profile_id = ProfileRef.normalize_id(str(save_data.get("world_profile_id", "balanced")))
	active_profile_id = world_profile_id
	is_loading_save = true
	pending_save = save_data.duplicate(true)
	has_pending = true


static func peek_session() -> Dictionary:
	return {
		"active": has_pending,
		"has_pending": has_pending,
		"seed": seed_str,
		"world_profile_id": world_profile_id,
		"is_loading_save": is_loading_save,
		"pending_save": pending_save,
	}


static func consume_session() -> Dictionary:
	var out := {
		"active": has_pending,
		"has_pending": has_pending,
		"seed": seed_str,
		"world_profile_id": world_profile_id,
		"is_loading_save": is_loading_save,
		"pending_save": pending_save.duplicate(true),
	}
	has_pending = false
	is_loading_save = false
	pending_save = {}
	return out


static func clear() -> void:
	has_pending = false
	seed_str = "BR2049_SECTOR_07"
	world_profile_id = "balanced"
	active_profile_id = "balanced"
	is_loading_save = false
	pending_save = {}


static func set_active_profile_id(pid: String) -> void:
	active_profile_id = ProfileRef.normalize_id(pid)


static func get_active_profile_id() -> String:
	return active_profile_id
