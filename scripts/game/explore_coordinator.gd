class_name ExploreCoordinator
extends Node3D
## Root coordinator for explore_world.tscn: wires ExploreWorldManager, Player, Spawner, Progression, POIRegistry, Save/Load, and HUD.

const InputSetupRef := preload("res://scripts/game/input_setup.gd")
const BalanceDBRef := preload("res://scripts/game/balance_db.gd")
const UpgradeSystemRef := preload("res://scripts/game/upgrade_system.gd")
const WeaponLoadoutRef := preload("res://scripts/game/weapon_loadout.gd")
const SettingsManagerRef := preload("res://scripts/game/settings_manager.gd")
const AudioManagerRef := preload("res://scripts/game/audio_manager.gd")
const PlayerControllerRef := preload("res://scripts/game/player_controller.gd")
const EnemySpawnerRef := preload("res://scripts/game/explore_enemy_spawner.gd")
const WeaponVFXRef := preload("res://scripts/game/weapon_vfx.gd")
const DestructionVFXRef := preload("res://scripts/game/droid_destruction_vfx.gd")
const ProgressionRef := preload("res://scripts/game/explore_progression.gd")
const POIRegistryRef := preload("res://scripts/game/explore_poi_registry.gd")
const SessionRef := preload("res://scripts/game/explore_session_state.gd")
const SaveMgrRef := preload("res://scripts/game/explore_save_manager.gd")
const DungeonMgrRef := preload("res://scripts/game/explore_dungeon_manager.gd")
const WorldEventsRef := preload("res://scripts/game/explore_world_events.gd")

const AUTOSAVE_INTERVAL_S := 45.0

var _db: BalanceDBRef
var _upgrades: UpgradeSystemRef
var _loadout: WeaponLoadoutRef
var _player: PlayerControllerRef
var _wm: Node
var _hud: Node
var _audio: AudioManagerRef
var _spawner: EnemySpawnerRef
var _progression: ProgressionRef
var _poi_registry: POIRegistryRef
var _dungeon_mgr: DungeonMgrRef
var _world_events: WorldEventsRef
var _entities: Node3D

var _elapsed_s: float = 0.0
var _autosave_accum: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	InputSetupRef.ensure_default_actions()

	_db = BalanceDBRef.new()
	_db.load_from_file("res://data/game_balance.json")
	_upgrades = UpgradeSystemRef.new(_db)
	_loadout = WeaponLoadoutRef.new(_db, _upgrades)

	WeaponVFXRef.warmup(self)
	DestructionVFXRef.warmup(self)

	_entities = Node3D.new()
	_entities.name = "Entities"
	add_child(_entities)

	_wm = get_node_or_null("ExploreWorldManager")
	_player = get_node_or_null("Player") as PlayerControllerRef
	_hud = get_node_or_null("ExploreHUD")

	var sess := SessionRef.consume_session()
	var is_loading := bool(sess.get("is_loading_save", false))

	if _player != null:
		_player.set_meta("unbounded_movement", true)
		_player.configure(_db, _upgrades, _loadout)
		var cam_rig := _player.get_node_or_null("CameraPivot")
		var far_m := 1100.0
		if _wm != null and _wm.get("sampler") != null:
			var lod_cfg: Dictionary = _wm.get("sampler").spec.get("lod", {})
			far_m = maxf(600.0, float(lod_cfg.get("camera_far_m", 1100.0)))
		if cam_rig != null and cam_rig.has_method("set_camera_far"):
			cam_rig.call("set_camera_far", far_m)
		if not is_loading and _wm != null and _wm.has_method("get_spawn_point"):
			_player.global_position = _wm.call("get_spawn_point")
			_wm.call("update_streaming_for_pos", _player.global_position, true)
		if not _player.died.is_connected(_on_player_died):
			_player.died.connect(_on_player_died)
	if _wm != null and _wm.has_method("get_cavern_node") and _wm.get_cavern_node() != null:
		_wm.get_cavern_node().call("bind_runtime", _player, _wm.call("get_atmosphere"))

	_spawner = EnemySpawnerRef.new()
	_spawner.name = "ExploreEnemySpawner"
	add_child(_spawner)
	_spawner.setup(_db, _wm, _player, _entities)

	_progression = ProgressionRef.new()
	var seed_i := int(_wm.get("sampler").seed_int) if (_wm != null and _wm.get("sampler") != null) else 0
	_progression.setup(_db, _upgrades, _loadout, _player, get_tree(), seed_i)
	_spawner.enemy_killed.connect(_progression.on_enemy_killed)

	_poi_registry = POIRegistryRef.new()
	if _wm != null and _wm.get("sampler") != null:
		_poi_registry.build_from_sampler(_wm.get("sampler"))
	_poi_registry.poi_discovered.connect(_on_poi_discovered)

	_audio = AudioManagerRef.new()
	_audio.name = "AudioManager"
	add_child(_audio)

	_dungeon_mgr = DungeonMgrRef.new(); _dungeon_mgr.name = "ExploreDungeonManager"; add_child(_dungeon_mgr)
	_dungeon_mgr.setup(_wm, _player, _entities, _spawner, _progression, _poi_registry, _hud, _db)
	_dungeon_mgr.auto_save_requested.connect(func() -> void: save_exploration(false))
	_dungeon_mgr.interact_prompt_changed.connect(func(txt: String) -> void:
		if _hud != null and _hud.has_method("set_interact_prompt"): _hud.call("set_interact_prompt", txt)
	)

	_world_events = WorldEventsRef.new(); _world_events.name = "ExploreWorldEvents"; add_child(_world_events)
	_world_events.setup(_db, _wm, _player, _entities, _spawner, _progression, _poi_registry, _hud)
	_world_events.auto_save_requested.connect(func() -> void: save_exploration(false))

	if is_loading:
		var applied := SaveMgrRef.apply_save_to_runtime(sess.get("pending_save", {}), _build_save_ctx())
		_elapsed_s = float(applied.get("elapsed_s", 0.0))

	if _hud != null:
		_hud.call("bind", _player, _wm, _spawner, _loadout, _progression, _poi_registry, Callable(self, "save_exploration").bind(false))
		if _hud.has_method("set_world_events"):
			_hud.call("set_world_events", _world_events)
		_hud.connect("pause_toggled", _on_pause_toggled)
		_hud.connect("save_explore_requested", func() -> void: save_exploration(true))
		_hud.connect("upgrade_card_selected", _progression.choose_upgrade)
		_hud.connect("restart_requested", _on_restart)
		_hud.connect("menu_requested", _on_return_to_menu)
		_progression.upgrade_modal_opened.connect(func(choices: Array) -> void:
			_hud.call("show_upgrade_choices", choices)
		)

	SettingsManagerRef.apply_all(get_tree())
	if not is_loading and bool(SettingsManagerRef.get_val("default_fps_mode")) and _player != null and not _player.is_fps_mode():
		_player.toggle_view_mode()
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _process(delta: float) -> void:
	if is_inside_tree() and get_tree().paused:
		return
	_elapsed_s += delta
	if _poi_registry != null and _player != null:
		_poi_registry.tick(delta, _player.global_position)
	_autosave_accum += delta
	if _autosave_accum >= AUTOSAVE_INTERVAL_S:
		_autosave_accum = 0.0
		save_exploration(false)


func save_exploration(show_banner_msg: bool = false) -> bool:
	var ok := SaveMgrRef.save_game(_build_save_ctx())
	if ok and show_banner_msg and _hud != null and _hud.has_method("show_banner"):
		_hud.call("show_banner", "EXPLORAÇÃO SALVA!", Color(0.35, 1.0, 0.65), 2.2)
	return ok


func get_progression() -> ProgressionRef: return _progression
func get_poi_registry() -> POIRegistryRef: return _poi_registry
func get_elapsed_s() -> float: return _elapsed_s


func _build_save_ctx() -> Dictionary:
	var extra: Dictionary = {}
	if _dungeon_mgr != null:
		extra.merge(_dungeon_mgr.export_state(), true)
		if _dungeon_mgr.in_dungeon:
			extra["surface_pos_override"] = _dungeon_mgr.surface_return_pos
	if _world_events != null:
		extra.merge(_world_events.export_state(), true)
	return {
		"wm": _wm, "player": _player, "loadout": _loadout,
		"progression": _progression, "poi_registry": _poi_registry,
		"spawner": _spawner, "elapsed_s": _elapsed_s,
		"dungeon_mgr": _dungeon_mgr, "world_events": _world_events,
		"discovery_extra": extra,
	}


func _on_poi_discovered(poi: Dictionary) -> void:
	if _progression != null:
		_progression.on_poi_discovered(poi)
	if _audio != null and _audio.has_method("play_sfx"):
		_audio.play_sfx("pickup", 0.03, -2.0)
	if _hud != null and _hud.has_method("show_banner"):
		_hud.call("show_banner", "LOCAL DESCOBERTO: %s (+%d XP)" % [str(poi.get("name", "")).to_upper(), int(poi.get("xp_reward", 100))], Color(0.42, 0.94, 1.0), 3.0)
	save_exploration(false)


func _on_pause_toggled() -> void:
	if not is_inside_tree():
		return
	var next_paused := not get_tree().paused
	get_tree().paused = next_paused
	if _hud != null:
		_hud.call("show_paused", next_paused)
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if next_paused else Input.MOUSE_MODE_CAPTURED


func _on_player_died() -> void:
	if not is_inside_tree():
		return
	get_tree().paused = true
	if _hud != null:
		var summary := {
			"wave": 1,
			"level": _progression.level if _progression != null else 1,
			"elapsed_s": _elapsed_s,
			"kills": _progression.kills if _progression != null else (_spawner.get_kills() if _spawner != null else 0),
			"score": _progression.score if _progression != null else 0,
			"total_damage": 0.0,
			"upgrades": _upgrades.get_all_stacks() if _upgrades != null else {},
		}
		_hud.call("show_game_over", summary)
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _on_restart() -> void:
	if not is_inside_tree():
		return
	if _wm != null and _wm.get("sampler") != null:
		var smp: Variant = _wm.get("sampler")
		SessionRef.start_new_world(str(smp.spec.get("seed", "BR2049_SECTOR_07")), str(smp.get("world_profile_id")))
	get_tree().paused = false
	get_tree().reload_current_scene()


func _on_return_to_menu() -> void:
	if _player != null and not _player.is_dead:
		save_exploration(false)
	if is_inside_tree():
		get_tree().paused = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_tree().change_scene_to_file("res://scenes/game/main_menu.tscn")
