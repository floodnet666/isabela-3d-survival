class_name ExploreProgression
extends RefCounted
## RPG XP/Level-Up, UpgradeModalUI queueing, heal-on-kill, and save/restore progression for Explore Mode.

const BalanceDBRef := preload("res://scripts/game/balance_db.gd")
const UpgradeSystemRef := preload("res://scripts/game/upgrade_system.gd")
const WeaponLoadoutRef := preload("res://scripts/game/weapon_loadout.gd")

signal xp_changed(current_xp: int, xp_to_next: int, level: int)
signal score_changed(score: int, kills: int)
signal level_up(new_level: int)
signal upgrade_modal_opened(choices: Array)
signal upgrade_applied(result: Dictionary)
signal lifesteal_triggered(heal_amount: float)

var level: int = 1
var current_xp: int = 0
var xp_to_next: int = 80
var kills: int = 0
var score: int = 0
var pending_upgrade_drafts: int = 0
var current_choices: Array[Dictionary] = []

var _db: BalanceDBRef
var _upgrades: UpgradeSystemRef
var _loadout: WeaponLoadoutRef
var _player: Node3D
var _tree: SceneTree
var _rng := RandomNumberGenerator.new()
var _modal_open: bool = false
var _manage_pause: bool = true
var _queued_rarities: Array[String] = []


func setup(balance_db: BalanceDBRef, upg_sys: UpgradeSystemRef, w_loadout: WeaponLoadoutRef, player: Node3D, tree_or_pause: Variant = null, seed_i: int = 0) -> void:
	_db = balance_db
	_upgrades = upg_sys
	_loadout = w_loadout
	_player = player
	if tree_or_pause is SceneTree:
		_tree = tree_or_pause as SceneTree
		_manage_pause = true
	elif tree_or_pause is bool:
		_tree = null
		_manage_pause = bool(tree_or_pause)
	if seed_i != 0:
		_rng.seed = seed_i
	else:
		_rng.randomize()
	if _db != null:
		xp_to_next = _db.get_xp_for_next_level(level)
	xp_changed.emit(current_xp, xp_to_next, level)
	score_changed.emit(score, kills)


func set_manage_pause(enabled: bool) -> void:
	_manage_pause = enabled


func on_enemy_killed(_enemy_id: String, xp_reward: int, score_reward: int) -> void:
	kills += 1
	score += maxi(0, score_reward)
	score_changed.emit(score, kills)
	if _upgrades != null and _player != null and is_instance_valid(_player):
		var heal_kill := _upgrades.get_stat("heal_on_kill")
		if heal_kill > 0.0:
			if _player.has_method("heal"):
				_player.call("heal", heal_kill)
			lifesteal_triggered.emit(heal_kill)
	add_xp(maxi(1, xp_reward))


func on_poi_discovered(poi: Dictionary) -> void:
	var xp_bonus := int(poi.get("xp_reward", 100))
	score += xp_bonus * 2
	score_changed.emit(score, kills)
	add_xp(xp_bonus)


func add_xp(amount: int) -> void:
	if amount <= 0 or _db == null:
		return
	current_xp += amount
	while current_xp >= xp_to_next:
		current_xp -= xp_to_next
		level += 1
		xp_to_next = _db.get_xp_for_next_level(level)
		pending_upgrade_drafts += 1
		level_up.emit(level)
	xp_changed.emit(current_xp, xp_to_next, level)
	if pending_upgrade_drafts > 0 and not _modal_open:
		_open_next_upgrade_modal()


func choose_upgrade(index: int) -> bool:
	if not _modal_open or index < 0 or index >= current_choices.size() or _upgrades == null:
		return false
	var chosen := current_choices[index]
	var res := _upgrades.apply_upgrade(chosen)
	if float(res.get("ammo_refill_ratio", 0.0)) > 0.0 and _loadout != null:
		_loadout.refill_ammo_percent(float(res["ammo_refill_ratio"]), 0.5)
	if _player != null and is_instance_valid(_player) and _player.has_method("apply_upgrade_result"):
		_player.call("apply_upgrade_result", res)
	upgrade_applied.emit(res)

	pending_upgrade_drafts = maxi(0, pending_upgrade_drafts - 1)
	if pending_upgrade_drafts > 0:
		_open_next_upgrade_modal()
	else:
		_modal_open = false
		current_choices.clear()
		if _manage_pause and _tree != null:
			_tree.paused = false
			if DisplayServer.get_name() != "headless":
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	return true


func is_modal_open() -> bool:
	return _modal_open


func grant_rarity_draft(min_rarity: String) -> void:
	pending_upgrade_drafts += 1
	_queued_rarities.append(min_rarity)
	if not _modal_open:
		_open_next_upgrade_modal()


func _open_next_upgrade_modal() -> void:
	if _upgrades == null or _db == null:
		return
	var forced_r: String = _queued_rarities.pop_front() if not _queued_rarities.is_empty() else ""
	current_choices = _upgrades.roll_choices(level, _rng, forced_r)
	if current_choices.is_empty():
		pending_upgrade_drafts = 0
		_modal_open = false
		if _manage_pause and _tree != null:
			_tree.paused = false
			if DisplayServer.get_name() != "headless":
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	_modal_open = true
	if _manage_pause and _tree != null:
		_tree.paused = true
		if DisplayServer.get_name() != "headless":
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	upgrade_modal_opened.emit(current_choices)


func export_state() -> Dictionary:
	return {
		"level": level,
		"xp": current_xp,
		"xp_to_next": xp_to_next,
		"kills": kills,
		"score": score,
		"upgrades_stacks": _upgrades.get_all_stacks() if _upgrades != null else {},
		"upgrade_stats": (_upgrades.get("_stats") as Dictionary).duplicate() if _upgrades != null else {},
	}


func import_state(data: Dictionary, preserve_player_hp: bool = true) -> void:
	if data.is_empty():
		return
	level = maxi(1, int(data.get("level", 1)))
	current_xp = maxi(0, int(data.get("xp", 0)))
	xp_to_next = maxi(10, int(data.get("xp_to_next", _db.get_xp_for_next_level(level) if _db != null else 80)))
	kills = maxi(0, int(data.get("kills", 0)))
	score = maxi(0, int(data.get("score", 0)))
	if _upgrades != null and _db != null:
		_upgrades.reset()
		var stacks: Dictionary = data.get("upgrades_stacks", {})
		var saved_stats: Dictionary = data.get("upgrade_stats", {})
		if not saved_stats.is_empty():
			var st_dict: Dictionary = _upgrades.get("_stacks")
			for uid in stacks.keys(): st_dict[str(uid)] = int(stacks[uid])
			var stat_dict: Dictionary = _upgrades.get("_stats")
			for sk in saved_stats.keys(): stat_dict[str(sk)] = float(saved_stats[sk])
		else:
			for uid in stacks.keys():
				var def := _db.get_upgrade_def(str(uid))
				if def.is_empty():
					continue
				var cnt := mini(int(stacks[uid]), int(def.get("max_stacks", 99)))
				for _i in range(cnt):
					_upgrades.apply_upgrade({"id": str(uid), "multiplier": 1.0, "rarity": "common"})
		if _player != null and is_instance_valid(_player):
			var prev_hp := float(_player.get("current_hp")) if "current_hp" in _player else 120.0
			if _player.has_method("apply_upgrade_result"):
				_player.call("apply_upgrade_result", {"id": "_restore", "heal_amount": 0.0})
			if preserve_player_hp and "current_hp" in _player and "max_hp" in _player:
				_player.set("current_hp", clampf(prev_hp, 1.0, float(_player.get("max_hp"))))
				if _player.has_signal("hp_changed"):
					_player.emit_signal("hp_changed", float(_player.get("current_hp")), float(_player.get("max_hp")))
	xp_changed.emit(current_xp, xp_to_next, level)
	score_changed.emit(score, kills)
