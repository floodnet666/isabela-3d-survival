class_name ExploreMapModalUI
extends ColorRect
## [M] World Map modal with async WorkerThreadPool 128x128 topographic ImageTexture, vector roads/POIs, and discovery-gated Fast Travel.

const CompassRef := preload("res://scripts/game/explore_compass_bar.gd")

signal fast_travel_requested(poi: Dictionary, dist_m: float)
signal closed()

const MAP_RES := 128
const HOSTILE_BLOCK_RADIUS_M := 18.0

var _wm: Variant; var _player: Node3D; var _spawner: Variant; var _poi_registry: Variant; var _save_cb: Callable
var _map_tex: ImageTexture; var _road_segs: Array = []; var _pois: Array[Dictionary] = []
var _bounds_half_m: float = 2048.0; var _player_pos: Vector3 = Vector3.ZERO; var _player_yaw: float = 0.0
var _enemies: Array = []; var _selected_poi: Dictionary = {}
var _canvas: Control; var _poi_list: ItemList; var _info_lbl: Label; var _status_lbl: Label
var _travel_btn: Button; var _close_btn: Button; var _built: bool = false
var _task_id: int = -1; var _shutting_down: bool = false; var _map_ready: bool = false
var _pending_pixels: PackedByteArray = PackedByteArray(); var _mutex := Mutex.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS; visible = false; ensure_built()


func _exit_tree() -> void:
	_shutting_down = true
	if _task_id >= 0: WorkerThreadPool.wait_for_task_completion(_task_id); _task_id = -1


func bind(wm: Variant, player: Node3D, spawner: Variant, poi_registry: Variant, save_cb: Callable = Callable()) -> void:
	ensure_built(); _wm = wm; _player = player; _spawner = spawner; _poi_registry = poi_registry; _save_cb = save_cb
	if _wm != null and _wm.get("sampler") != null: start_async_map_generation(_wm.get("sampler"))


func _process(_delta: float) -> void:
	_poll_async_map()
	if visible and _canvas != null: _canvas.queue_redraw()


func _poll_async_map() -> void:
	if _task_id >= 0 and WorkerThreadPool.is_task_completed(_task_id):
		WorkerThreadPool.wait_for_task_completion(_task_id); _task_id = -1; _finalize_map_texture()


func start_async_map_generation(sampler: Variant) -> void:
	if sampler == null: return
	if _task_id >= 0: WorkerThreadPool.wait_for_task_completion(_task_id); _task_id = -1
	_map_ready = false; _bounds_half_m = float(sampler.world_bounds_half_m)
	_road_segs = sampler.road_segments_in_bounds(-_bounds_half_m, _bounds_half_m, -_bounds_half_m, _bounds_half_m)
	var half := _bounds_half_m; var sea := float(sampler.sea_level_m)
	_task_id = WorkerThreadPool.add_task(func() -> void:
		var buf := PackedByteArray(); buf.resize(MAP_RES * MAP_RES * 4); var span := half * 2.0
		for py in range(MAP_RES):
			if _shutting_down: return
			var wz := -half + ((float(py) + 0.5) / float(MAP_RES)) * span
			for px in range(MAP_RES):
				var wx := -half + ((float(px) + 0.5) / float(MAP_RES)) * span
				var rh: Dictionary = sampler.raw_height_and_river(wx, wz); var h := float(rh["height"])
				var clim: Dictionary = sampler.sample_climate(wx, wz)
				var adj_t := clampf(float(clim["temp"]) - maxf(0.0, h - 36.0) * 0.0018, 0.0, 1.0)
				var biome: Dictionary = sampler.classify_biome(h, adj_t, float(clim["moisture"]))
				var rgb: Array = biome.get("color_rgb", [180, 150, 100])
				var col := Color(float(rgb[0]) / 255.0, float(rgb[1]) / 255.0, float(rgb[2]) / 255.0, 1.0)
				if h <= sea or bool(rh["is_river"]):
					col = Color(0.10, 0.30, 0.48, 1.0) if bool(rh["is_river"]) else Color(0.12, 0.09, 0.07, 1.0)
				else:
					var sh := clampf(0.75 + h / 110.0, 0.62, 1.25)
					col = Color(clampf(col.r * sh, 0.0, 1.0), clampf(col.g * sh, 0.0, 1.0), clampf(col.b * sh, 0.0, 1.0), 1.0)
				var idx := (py * MAP_RES + px) * 4
				buf[idx] = int(col.r8); buf[idx + 1] = int(col.g8); buf[idx + 2] = int(col.b8); buf[idx + 3] = 255
		_mutex.lock(); _pending_pixels = buf; _mutex.unlock()
	)


func wait_for_map_generation() -> bool:
	return wait_for_generation_for_test()


func wait_for_generation_for_test() -> bool:
	if _task_id >= 0: WorkerThreadPool.wait_for_task_completion(_task_id); _task_id = -1
	_finalize_map_texture(); return _map_ready

func is_map_ready() -> bool: _poll_async_map(); return _map_ready
func get_map_texture() -> ImageTexture: _poll_async_map(); return _map_tex

func _finalize_map_texture() -> void:
	_mutex.lock(); var px := _pending_pixels; _pending_pixels = PackedByteArray(); _mutex.unlock()
	if px.size() != MAP_RES * MAP_RES * 4: return
	_map_tex = ImageTexture.create_from_image(Image.create_from_data(MAP_RES, MAP_RES, false, Image.FORMAT_RGBA8, px))
	_map_ready = true
	if _canvas != null: _canvas.queue_redraw()


func toggle() -> bool:
	if visible: close(); return false
	var ppos := _player.global_position if (_player != null and is_instance_valid(_player)) else Vector3.ZERO
	var cam := _player.get_node_or_null("CameraPivot") if _player != null else null
	var pyaw := float(cam.get("yaw")) if (cam != null and "yaw" in cam) else 0.0
	var pois: Array[Dictionary] = _poi_registry.call("get_all_pois") if (_poi_registry != null and _poi_registry.has_method("get_all_pois")) else []
	open_map(ppos, pyaw, pois, get_tree().get_nodes_in_group("enemies") if is_inside_tree() else [])
	return true


func open_map(player_pos: Vector3, player_yaw: float, pois: Array[Dictionary], enemies: Array = []) -> void:
	ensure_built(); _poll_async_map()
	_player_pos = player_pos; _player_yaw = player_yaw; _pois = pois; _enemies = enemies
	_rebuild_poi_list(); _refresh_selection_ui(); visible = true
	if _canvas != null: _canvas.queue_redraw()


func close() -> void: visible = false; closed.emit()


func select_poi_by_id(poi_id: String) -> bool:
	for p in _pois:
		if str(p.get("id", "")) == poi_id:
			_selected_poi = p; _refresh_selection_ui()
			if _canvas != null: _canvas.queue_redraw()
			return true
	return false


func try_fast_travel() -> bool:
	var chk := can_fast_travel(_selected_poi, _player_pos, _enemies)
	if bool(chk["allowed"]) and _spawner != null and _spawner.has_method("has_hostile_within") and bool(_spawner.call("has_hostile_within", _player_pos, HOSTILE_BLOCK_RADIUS_M)):
		chk = {"allowed": false, "reason": "Não é possível viajar rapidamente com inimigos por perto"}
	if not bool(chk["allowed"]):
		if _status_lbl != null: _status_lbl.text = str(chk["reason"])
		return false
	var dist := Vector2(float(_selected_poi["x"]) - _player_pos.x, float(_selected_poi["z"]) - _player_pos.z).length()
	var chosen := _selected_poi.duplicate()
	if _wm != null and _wm.has_method("get_atmosphere"):
		var atmo: Node = _wm.call("get_atmosphere")
		if atmo != null and atmo.has_method("get_time_hours") and atmo.has_method("set_time_hours"):
			atmo.call("set_time_hours", float(atmo.call("get_time_hours")) + clampf(dist / 450.0, 0.25, 6.0))
	if _wm != null and _wm.has_method("teleport_to_coords") and _player != null:
		var tx := float(chosen.get("spawn_x", chosen["x"]))
		var tz := float(chosen.get("spawn_z", chosen["z"]))
		_wm.call("teleport_to_coords", tx, tz, _player)
	close()
	if _save_cb.is_valid(): _save_cb.call()
	fast_travel_requested.emit(chosen, dist)
	return true


static func can_fast_travel(poi: Dictionary, player_pos: Vector3, enemies: Array) -> Dictionary:
	if poi.is_empty(): return {"allowed": false, "reason": "Selecione um local descoberto no mapa."}
	if not bool(poi.get("discovered", false)): return {"allowed": false, "reason": "Local não descoberto — explore para desbloquear."}
	for e in enemies:
		if e != null and is_instance_valid(e) and not e.is_queued_for_deletion():
			if "is_dead" in e and bool(e.get("is_dead")): continue
			var ep: Vector3 = e.global_position if e.is_inside_tree() else e.position
			if Vector2(ep.x - player_pos.x, ep.z - player_pos.z).length() < HOSTILE_BLOCK_RADIUS_M:
				return {"allowed": false, "reason": "Não é possível viajar rapidamente com inimigos por perto"}
	return {"allowed": true, "reason": "Viagem Rápida pronta."}


func ensure_built() -> void:
	if _built: return
	_built = true; set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); color = Color(0.01, 0.02, 0.04, 0.84)
	var center := CenterContainer.new(); center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); add_child(center)
	var panel := PanelContainer.new(); panel.custom_minimum_size = Vector2(900.0, 580.0)
	var sb := StyleBoxFlat.new(); sb.bg_color = Color(0.05, 0.07, 0.11, 0.96); sb.border_color = Color(0.32, 0.84, 0.98, 0.90)
	sb.set_border_width_all(2); sb.set_corner_radius_all(10); sb.set_content_margin_all(18); panel.add_theme_stylebox_override("panel", sb); center.add_child(panel)
	var root_v := VBoxContainer.new(); root_v.add_theme_constant_override("separation", 10); panel.add_child(root_v)
	var hdr := Label.new(); hdr.text = "MAPA TÁTICO DO SETOR (4096 × 4096 m)   •   [M / ESC] Fechar"
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; hdr.add_theme_font_size_override("font_size", 19)
	hdr.add_theme_color_override("font_color", Color(0.98, 0.82, 0.44)); root_v.add_child(hdr)
	var hbox := HBoxContainer.new(); hbox.add_theme_constant_override("separation", 14); hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL; root_v.add_child(hbox)
	_canvas = Control.new(); _canvas.custom_minimum_size = Vector2(500.0, 500.0)
	_canvas.draw.connect(_draw_map_canvas); _canvas.gui_input.connect(_on_canvas_input); hbox.add_child(_canvas)
	var side := VBoxContainer.new(); side.size_flags_horizontal = Control.SIZE_EXPAND_FILL; side.add_theme_constant_override("separation", 8); hbox.add_child(side)
	var list_lbl := Label.new(); list_lbl.text = "LOCAIS DESCOBERTOS:"; list_lbl.add_theme_font_size_override("font_size", 13)
	list_lbl.add_theme_color_override("font_color", Color(0.42, 0.90, 1.0)); side.add_child(list_lbl)
	_poi_list = ItemList.new(); _poi_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_poi_list.item_selected.connect(func(idx: int) -> void: select_poi_by_id(str(_poi_list.get_item_metadata(idx)))); side.add_child(_poi_list)
	_info_lbl = Label.new(); _info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; _info_lbl.add_theme_font_size_override("font_size", 13); side.add_child(_info_lbl)
	_status_lbl = Label.new(); _status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; _status_lbl.add_theme_font_size_override("font_size", 12)
	_status_lbl.add_theme_color_override("font_color", Color(1.0, 0.72, 0.35)); side.add_child(_status_lbl)
	var btn_row := HBoxContainer.new(); btn_row.add_theme_constant_override("separation", 10); side.add_child(btn_row)
	_travel_btn = Button.new(); _travel_btn.text = "VIAGEM RÁPIDA"; _travel_btn.custom_minimum_size = Vector2(180.0, 38.0); _travel_btn.pressed.connect(try_fast_travel); btn_row.add_child(_travel_btn)
	_close_btn = Button.new(); _close_btn.text = "FECHAR [M]"; _close_btn.custom_minimum_size = Vector2(120.0, 38.0); _close_btn.pressed.connect(close); btn_row.add_child(_close_btn)


func _world_to_canvas(wx: float, wz: float, sz: Vector2) -> Vector2:
	return Vector2(clampf((wx + _bounds_half_m) / maxf(1.0, _bounds_half_m * 2.0), 0.0, 1.0) * sz.x, clampf((wz + _bounds_half_m) / maxf(1.0, _bounds_half_m * 2.0), 0.0, 1.0) * sz.y)


func _draw_map_canvas() -> void:
	if _canvas == null: return
	var sz := _canvas.size; _canvas.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.06, 0.08, 0.12, 1.0))
	if _map_tex != null: _canvas.draw_texture_rect(_map_tex, Rect2(Vector2.ZERO, sz), false)
	for seg in _road_segs:
		_canvas.draw_line(_world_to_canvas(float(seg["ax"]), float(seg["az"]), sz), _world_to_canvas(float(seg["bx"]), float(seg["bz"]), sz), Color(0.85, 0.72, 0.50, 0.45), 1.2)
	for p in _pois:
		var pt := _world_to_canvas(float(p["x"]), float(p["z"]), sz); var disc := bool(p.get("discovered", false))
		if disc: _canvas.draw_circle(pt, 4.5, CompassRef.color_for_poi_type(str(p.get("type", "")), true))
		else: _canvas.draw_arc(pt, 4.0, 0.0, TAU, 12, Color(0.75, 0.78, 0.84, 0.65), 1.2)
		if not _selected_poi.is_empty() and str(_selected_poi.get("id", "")) == str(p.get("id", "")):
			_canvas.draw_arc(pt, 8.0, 0.0, TAU, 16, Color(1.0, 0.95, 0.40, 1.0), 2.0)
	var pl_pt := _world_to_canvas(_player_pos.x, _player_pos.z, sz)
	var fwd := Vector2(-sin(_player_yaw), -cos(_player_yaw)); var right := Vector2(cos(_player_yaw), -sin(_player_yaw))
	_canvas.draw_colored_polygon(PackedVector2Array([pl_pt + fwd * 8.0, pl_pt - fwd * 5.0 + right * 5.0, pl_pt - fwd * 5.0 - right * 5.0]), Color(0.25, 1.0, 0.55, 1.0))


func _on_canvas_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var click := (event as InputEventMouseButton).position; var sz := _canvas.size; var best: Dictionary = {}; var best_d := 18.0
		for p in _pois:
			var d := click.distance_to(_world_to_canvas(float(p["x"]), float(p["z"]), sz))
			if d < best_d: best_d = d; best = p
		if not best.is_empty(): _selected_poi = best; _refresh_selection_ui(); _canvas.queue_redraw()


func _rebuild_poi_list() -> void:
	_poi_list.clear()
	for p in _pois:
		if bool(p.get("discovered", false)):
			var idx := _poi_list.add_item("%s (%dm)" % [str(p["name"]), roundi(Vector2(float(p["x"]) - _player_pos.x, float(p["z"]) - _player_pos.z).length())])
			_poi_list.set_item_metadata(idx, str(p["id"]))
			if _selected_poi.is_empty(): _selected_poi = p


func _refresh_selection_ui() -> void:
	if _selected_poi.is_empty(): _info_lbl.text = "Nenhum local selecionado."
	else:
		var d := Vector2(float(_selected_poi["x"]) - _player_pos.x, float(_selected_poi["z"]) - _player_pos.z).length()
		var st := "Descoberto" if bool(_selected_poi.get("discovered", false)) else "Não descoberto"
		_info_lbl.text = "%s (%s)\nTipo: %s  •  Distância: %dm" % [str(_selected_poi["name"]), st, str(_selected_poi["type"]).to_upper(), roundi(d)]
	var chk := can_fast_travel(_selected_poi, _player_pos, _enemies)
	_travel_btn.disabled = not bool(chk["allowed"]); _status_lbl.text = str(chk["reason"])
