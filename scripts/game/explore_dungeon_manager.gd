class_name ExploreDungeonManager
extends Node3D
## Manages instanced Cave & Bunker portals, [E] enter/exit transitions at y = -450.0, vault guards, chest rewards, and persistence.

const BuilderRef := preload("res://scripts/game/explore_dungeon_builder.gd")
const PickupCrateRef := preload("res://scripts/game/pickup_crate.gd")

signal auto_save_requested()
signal interact_prompt_changed(prompt_text: String)
signal dungeon_state_changed(active: bool, dungeon_id: String)

var in_dungeon: bool = false
var active_dungeon_id: String = ""
var surface_return_pos: Vector3 = Vector3.ZERO
var cleared_dungeons: Dictionary = {}
var opened_chests: Dictionary = {}

var _wm: Node
var _player: Node3D
var _entities_root: Node3D
var _spawner: Node
var _progression: Variant
var _poi_registry: Variant
var _hud: Node
var _db: Variant

var _portals_root: Node3D
var _portal_nodes: Dictionary = {}
var _dungeon_root: Node3D
var _dungeon_info: Dictionary = {}
var _dungeon_enemies: Array[Node3D] = []
var _portal_accum: float = 0.0
var _prompt_text: String = ""


func setup(wm: Node, player: Node3D, entities_root: Node3D, spawner: Node, progression: Variant, poi_registry: Variant, hud: Node, db: Variant) -> void:
	_wm = wm; _player = player; _entities_root = entities_root; _spawner = spawner
	_progression = progression; _poi_registry = poi_registry; _hud = hud; _db = db
	if _portals_root == null:
		_portals_root = Node3D.new(); _portals_root.name = "SurfaceDungeonPortals"
		add_child(_portals_root)


func _process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		return
	_portal_accum += delta
	if _portal_accum >= 0.45:
		_portal_accum = 0.0
		if not in_dungeon:
			_sync_surface_portals()
		_refresh_interact_prompt()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("interact") and not get_tree().paused:
		if try_interact():
			get_viewport().set_input_as_handled()


func try_interact() -> bool:
	if _player == null or not is_instance_valid(_player):
		return false
	var p := _player.global_position
	if not in_dungeon:
		var near_poi := _find_nearest_surface_portal(p, 4.8)
		if not near_poi.is_empty():
			return enter_dungeon(near_poi)
		return false
	var exit_pos: Vector3 = _dungeon_info.get("exit_pos", Vector3.ZERO)
	if p.distance_to(exit_pos) <= 4.2:
		return exit_dungeon()
	var chest_pos: Vector3 = _dungeon_info.get("chest_pos", Vector3(0, -999, 0))
	if p.distance_to(chest_pos) <= 4.2:
		return _try_open_chest()
	return false


func enter_dungeon(poi: Dictionary) -> bool:
	if in_dungeon or _wm == null or _player == null:
		return false
	var kit: ExploreKitLibrary = _wm.get("kit")
	if kit == null:
		return false
	surface_return_pos = _player.global_position + Vector3(0.0, 0.3, 0.0)
	active_dungeon_id = str(poi.get("id", "dungeon"))
	in_dungeon = true
	if _portals_root != null:
		_portals_root.visible = false
	if _wm.has_method("set_dungeon_mode"):
		_wm.call("set_dungeon_mode", true)
	if _spawner != null and _spawner.has_method("set_dungeon_mode"):
		_spawner.call("set_dungeon_mode", true)

	var was_cleared := bool(cleared_dungeons.get(active_dungeon_id, false))
	var chest_done := bool(opened_chests.get(active_dungeon_id, false))
	_dungeon_info = BuilderRef.build_dungeon_interior(poi, kit, was_cleared, chest_done)
	_dungeon_root = _dungeon_info["root"] as Node3D
	add_child(_dungeon_root)

	var spawn_pos: Vector3 = _dungeon_info["spawn_pos"]
	_player.global_position = spawn_pos
	if _player is CharacterBody3D:
		(_player as CharacterBody3D).velocity = Vector3.ZERO
	_spawn_dungeon_guards(was_cleared)
	if _poi_registry != null and _poi_registry.has_method("mark_discovered"):
		_poi_registry.call("mark_discovered", active_dungeon_id)
	if _hud != null and _hud.has_method("show_banner"):
		_hud.call("show_banner", "EXPLORANDO: %s" % str(poi.get("name", "MASMORRA")).to_upper(), Color(0.55, 0.85, 1.0), 2.8)
	dungeon_state_changed.emit(true, active_dungeon_id)
	_refresh_interact_prompt()
	return true


func exit_dungeon() -> bool:
	if not in_dungeon:
		return false
	_clear_dungeon_entities()
	if _dungeon_root != null and is_instance_valid(_dungeon_root):
		_dungeon_root.queue_free()
	_dungeon_root = null
	_dungeon_info.clear()
	in_dungeon = false
	var left_id := active_dungeon_id
	active_dungeon_id = ""
	if _portals_root != null:
		_portals_root.visible = true
	if _wm != null and _wm.has_method("set_dungeon_mode"):
		_wm.call("set_dungeon_mode", false)
	if _spawner != null and _spawner.has_method("set_dungeon_mode"):
		_spawner.call("set_dungeon_mode", false)
	if _player != null and is_instance_valid(_player):
		_player.global_position = surface_return_pos
		if _player is CharacterBody3D:
			(_player as CharacterBody3D).velocity = Vector3.ZERO
	if _wm != null and _wm.has_method("update_streaming_for_pos"):
		_wm.call("update_streaming_for_pos", surface_return_pos, true)
	dungeon_state_changed.emit(false, left_id)
	_refresh_interact_prompt()
	auto_save_requested.emit()
	return true


func _spawn_dungeon_guards(already_cleared: bool) -> void:
	if _spawner == null or not _spawner.has_method("spawn_enemy_at"):
		return
	var spots: Array = _dungeon_info.get("enemy_spawns", [])
	var max_g := 2 if already_cleared else spots.size()
	for i in range(mini(max_g, spots.size())):
		var eid := "droid_tall" if i % 2 == 1 else "droid_small"
		var e: Node3D = _spawner.call("spawn_enemy_at", eid, spots[i] as Vector3, true)
		if e != null:
			e.add_to_group("dungeon_entity")
			_dungeon_enemies.append(e)
	if not already_cleared:
		var boss_pos: Vector3 = _dungeon_info.get("boss_spawn", Vector3(0, -449.5, -52))
		var warden_id := "mech_stan" if str(_dungeon_info.get("kind", "cave")) == "bunker" else "mech_leela"
		var w: Node3D = _spawner.call("spawn_enemy_at", warden_id, boss_pos, true)
		if w != null:
			w.add_to_group("dungeon_entity")
			_dungeon_enemies.append(w)


func _alive_dungeon_guards() -> int:
	var kept: Array[Node3D] = []
	for e in _dungeon_enemies:
		if is_instance_valid(e) and not e.is_queued_for_deletion():
			kept.append(e)
	_dungeon_enemies = kept
	return _dungeon_enemies.size()


func _try_open_chest() -> bool:
	if _alive_dungeon_guards() > 0:
		if _hud != null and _hud.has_method("show_banner"):
			_hud.call("show_banner", "DERROTE TODOS OS GUARDIÕES (%d RESTANTES)!" % _alive_dungeon_guards(), Color(1.0, 0.42, 0.25), 2.2)
		return true
	var first_time := not bool(opened_chests.get(active_dungeon_id, false))
	cleared_dungeons[active_dungeon_id] = true
	opened_chests[active_dungeon_id] = true
	if _progression != null:
		if first_time and _progression.has_method("grant_rarity_draft"):
			_progression.call("grant_rarity_draft", "epic")
		if _progression.has_method("add_xp"):
			_progression.call("add_xp", 350 if first_time else 90)
	if _db != null and _entities_root != null:
		var crate := PickupCrateRef.new()
		crate.position = (_dungeon_info.get("chest_pos", Vector3.ZERO) as Vector3) + Vector3(1.4, 0.3, 1.0)
		_entities_root.add_child(crate); crate.add_to_group("dungeon_entity")
		crate.configure("ammo_crate", _db.call("get_pickup", "ammo_crate"))
	if _hud != null and _hud.has_method("show_banner"):
		_hud.call("show_banner", "BAÚ DO COFRE SAQUEADO! (+RECOMPENSA ÉPICA)" if first_time else "BAÚ JÁ SAQUEADO (+90 XP)", Color(1.0, 0.84, 0.28), 3.0)
	auto_save_requested.emit()
	return true


func _sync_surface_portals() -> void:
	if _poi_registry == null or _wm == null or not _poi_registry.has_method("get_pois_near"):
		return
	var kit: ExploreKitLibrary = _wm.get("kit")
	if kit == null: return
	var near: Array = _poi_registry.call("get_pois_near", _player.global_position, 320.0)
	var wanted: Dictionary = {}
	for p in near:
		var pt := str(p.get("type", ""))
		if pt == "cave" or pt == "bunker":
			var pid := str(p["id"])
			wanted[pid] = p
			if not _portal_nodes.has(pid):
				var node := BuilderRef.build_surface_portal_node(p, kit, true)
				_portals_root.add_child(node)
				_portal_nodes[pid] = {"node": node, "poi": p}
	for pid in _portal_nodes.keys():
		if not wanted.has(pid):
			(_portal_nodes[pid]["node"] as Node).queue_free()
			_portal_nodes.erase(pid)


func _find_nearest_surface_portal(pos: Vector3, max_d: float) -> Dictionary:
	var best_d := max_d
	var best: Dictionary = {}
	for pid in _portal_nodes.keys():
		var poi: Dictionary = _portal_nodes[pid]["poi"]
		var d := Vector2(pos.x - float(poi["x"]), pos.z - float(poi["z"])).length()
		if d <= best_d:
			best_d = d; best = poi
	return best


func _refresh_interact_prompt() -> void:
	var next_p := ""
	var p := _player.global_position
	if not in_dungeon:
		var poi := _find_nearest_surface_portal(p, 4.8)
		if not poi.is_empty():
			next_p = "[E] ENTRAR EM %s" % str(poi.get("name", "MASMORRA")).to_upper()
	else:
		if p.distance_to(_dungeon_info.get("exit_pos", Vector3.ZERO) as Vector3) <= 4.2:
			next_p = "[E] RETORNAR À SUPERFÍCIE"
		elif p.distance_to(_dungeon_info.get("chest_pos", Vector3(0, -999, 0)) as Vector3) <= 4.2:
			var rem := _alive_dungeon_guards()
			next_p = "[E] SAQUEAR BAÚ DO COFRE" if rem == 0 else "DERROTE %d GUARDIÕES PARA ABRIR" % rem
	if next_p != _prompt_text:
		_prompt_text = next_p
		interact_prompt_changed.emit(_prompt_text)


func _clear_dungeon_entities() -> void:
	for e in _dungeon_enemies:
		if is_instance_valid(e): e.queue_free()
	_dungeon_enemies.clear()
	if is_inside_tree():
		for n in get_tree().get_nodes_in_group("dungeon_entity"):
			if is_instance_valid(n): n.queue_free()


func export_state() -> Dictionary:
	return {"cleared_dungeons": cleared_dungeons.duplicate(), "opened_chests": opened_chests.duplicate()}


func import_state(data: Dictionary) -> void:
	cleared_dungeons = (data.get("cleared_dungeons", {}) as Dictionary).duplicate()
	opened_chests = (data.get("opened_chests", {}) as Dictionary).duplicate()
