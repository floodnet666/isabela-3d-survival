class_name ExploreCompassBar
extends Control
## Dot-Z top-center tactical compass bar with cardinal directions, fine ruler ticks, and POI markers within 900m.

const ThemeRef := preload("res://scripts/game/dotz_ui_theme.gd")

const COMPASS_WIDTH_PX := 460.0
const COMPASS_HEIGHT_PX := 28.0
const COMPASS_FOV_RAD := PI * 0.68
const MAX_MARKER_DIST_M := 900.0

const CARDINALS := [
	{"label": "N", "ang": 0.0}, {"label": "NE", "ang": PI * 0.25},
	{"label": "E", "ang": PI * 0.50}, {"label": "SE", "ang": PI * 0.75},
	{"label": "S", "ang": PI}, {"label": "SW", "ang": -PI * 0.75},
	{"label": "W", "ang": -PI * 0.50}, {"label": "NW", "ang": -PI * 0.25},
]

var _player: Node3D
var _cam_rig: Node3D
var _poi_registry: Variant
var _world_events: Variant
var _player_pos: Vector3 = Vector3.ZERO
var _player_yaw: float = 0.0
var _nearby_pois: Array[Dictionary] = []
var _accum: float = 0.0
var _font: Font


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_CENTER_TOP)
	offset_left = -COMPASS_WIDTH_PX * 0.5
	offset_right = COMPASS_WIDTH_PX * 0.5
	offset_top = 58.0
	offset_bottom = 58.0 + COMPASS_HEIGHT_PX
	custom_minimum_size = Vector2(COMPASS_WIDTH_PX, COMPASS_HEIGHT_PX)
	_font = ThemeRef.font_display()


func bind(player: Node3D, cam_rig: Node3D, poi_registry: Variant) -> void:
	_player = player
	_cam_rig = cam_rig
	_poi_registry = poi_registry
	_refresh_from_bound()


func set_world_events(ev: Variant) -> void:
	_world_events = ev
	_refresh_from_bound()


func _process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		return
	_accum += delta
	if _accum >= 0.06:
		_accum = 0.0
		_refresh_from_bound()


func _refresh_from_bound() -> void:
	if _player == null or not is_instance_valid(_player):
		return
	var pos := _player.global_position if _player.is_inside_tree() else _player.position
	var yaw := float(_cam_rig.get("yaw")) if (_cam_rig != null and "yaw" in _cam_rig) else 0.0
	var pois: Array[Dictionary] = []
	if _poi_registry != null and _poi_registry.has_method("get_pois_near"):
		pois = (_poi_registry.call("get_pois_near", pos, MAX_MARKER_DIST_M) as Array[Dictionary]).duplicate()
	if _world_events != null and _world_events.has_method("get_compass_markers"):
		for bm in (_world_events.call("get_compass_markers", pos, MAX_MARKER_DIST_M) as Array):
			pois.append(bm as Dictionary)
	update_compass(pos, yaw, pois)


func update_compass(player_pos: Vector3, player_yaw: float, pois: Array[Dictionary]) -> void:
	_player_pos = player_pos
	_player_yaw = player_yaw
	_nearby_pois = pois
	queue_redraw()


static func project_bearing_to_x(target_pos: Vector3, player_pos: Vector3, player_yaw: float, width_px: float = COMPASS_WIDTH_PX, fov_rad: float = COMPASS_FOV_RAD) -> Dictionary:
	var dx := target_pos.x - player_pos.x
	var dz := target_pos.z - player_pos.z
	var sin_y := sin(player_yaw)
	var cos_y := cos(player_yaw)
	var fwd_proj := dx * (-sin_y) + dz * (-cos_y)
	var right_proj := dx * cos_y + dz * (-sin_y)
	var rel_ang := atan2(right_proj, fwd_proj)
	var half_fov := maxf(0.1, fov_rad * 0.5)
	if absf(rel_ang) > half_fov:
		return {"visible": false, "x": 0.0, "rel_angle": rel_ang}
	var usable_half := maxf(10.0, width_px * 0.5 - 16.0)
	var x := width_px * 0.5 + (rel_ang / half_fov) * usable_half
	return {"visible": true, "x": x, "rel_angle": rel_ang}


static func color_for_poi_type(ptype: String, discovered: bool) -> Color:
	if ptype == "boss": return Color(1.0, 0.22, 0.22, 1.0)
	if not discovered: return Color(0.75, 0.85, 0.96, 0.85)
	match ptype:
		"city": return Color(1.0, 0.82, 0.25, 1.0)
		"settlement": return Color(1.0, 0.541, 0.0, 1.0)
		"oasis": return Color(0.0, 0.941, 1.0, 1.0)
		"pyramid": return Color(0.98, 0.78, 0.36, 1.0)
		"cavern": return Color(0.0, 1.0, 1.0, 1.0)
		"cave": return Color(0.76, 0.48, 0.98, 1.0)
		"bunker": return Color(1.0, 0.34, 0.28, 1.0)
		"beacon": return Color(0.486, 1.0, 0.231, 1.0)
		_: return Color(0.92, 0.96, 1.0, 1.0)


func _draw() -> void:
	var w := size.x if size.x > 10.0 else COMPASS_WIDTH_PX
	var h := size.y if size.y > 10.0 else COMPASS_HEIGHT_PX
	var mid_y := h * 0.5

	draw_rect(Rect2(0.0, 0.0, w, h), Color(0.031, 0.063, 0.141, 0.78))
	draw_line(Vector2(0.0, 0.0), Vector2(w, 0.0), Color(0.0, 0.941, 1.0, 0.62), 1.2)
	draw_line(Vector2(0.0, h), Vector2(w, h), Color(0.0, 0.941, 1.0, 0.40), 1.0)
	var tri := PackedVector2Array([Vector2(w * 0.5 - 5.0, 1.0), Vector2(w * 0.5 + 5.0, 1.0), Vector2(w * 0.5, 8.0)])
	draw_colored_polygon(tri, Color(0.0, 0.941, 1.0, 0.96))

	# Fine ruler ticks across compass strip
	for ti in range(1, 24):
		var tx := (float(ti) / 24.0) * w
		var tick_h := 5.0 if ti % 4 == 0 else 3.0
		draw_line(Vector2(tx, 1.0), Vector2(tx, 1.0 + tick_h), Color(0.54, 0.68, 0.84, 0.35), 1.0)

	var heading := wrapf(-_player_yaw, -PI, PI)
	var half_fov := COMPASS_FOV_RAD * 0.5
	var usable_half := maxf(10.0, w * 0.5 - 16.0)
	for c in CARDINALS:
		var rel := wrapf(float(c["ang"]) - heading, -PI, PI)
		if absf(rel) <= half_fov:
			var cx := w * 0.5 + (rel / half_fov) * usable_half
			var lbl := str(c["label"])
			var is_main := lbl.length() == 1
			draw_line(Vector2(cx, h - 5.0), Vector2(cx, h - 1.0), Color(0.0, 0.941, 1.0, 0.72), 1.2)
			if _font != null:
				var fsize := 11 if is_main else 9
				var col := Color(0.0, 0.941, 1.0, 0.98) if lbl == "N" else Color(0.88, 0.94, 1.0, 0.88)
				draw_string(_font, Vector2(cx - (4.5 if is_main else 8.0), mid_y + 5.0), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, col)

	var max_sq := MAX_MARKER_DIST_M * MAX_MARKER_DIST_M
	for p in _nearby_pois:
		var px := float(p.get("x", 0.0)); var pz := float(p.get("z", 0.0))
		var dx := px - _player_pos.x; var dz := pz - _player_pos.z
		if (dx * dx + dz * dz) > max_sq:
			continue
		var proj := project_bearing_to_x(Vector3(px, 0.0, pz), _player_pos, _player_yaw, w, COMPASS_FOV_RAD)
		if not bool(proj["visible"]):
			continue
		var disc := bool(p.get("discovered", false))
		var ptype := str(p.get("type", "settlement"))
		_draw_poi_icon(Vector2(float(proj["x"]), mid_y + 2.0), ptype, disc, color_for_poi_type(ptype, disc))


func _draw_poi_icon(pos: Vector2, ptype: String, discovered: bool, col: Color) -> void:
	var r := 5.0 if ptype in ["city", "pyramid", "beacon"] else 4.2
	if ptype == "oasis":
		if discovered: draw_circle(pos, r, col)
		else: draw_arc(pos, r, 0.0, TAU, 14, col, 1.4)
		return
	var pts := PackedVector2Array([pos + Vector2(0.0, -r), pos + Vector2(r, 0.0), pos + Vector2(0.0, r), pos + Vector2(-r, 0.0)])
	if discovered: draw_colored_polygon(pts, col)
	else: draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), col, 1.4)
