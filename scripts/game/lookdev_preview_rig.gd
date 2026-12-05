class_name LookDevPreviewRig
extends VBoxContainer
## Isolated 3D SubViewport studio for live MetaHumanGodot-style Look-Dev preview of Isabela.

const BalanceDBRef := preload("res://scripts/game/balance_db.gd")
const SkinHelperRef := preload("res://scripts/game/player_skin_helper.gd")
const LookDevApplierRef := preload("res://scripts/game/lookdev_applier.gd")
const AnimLoaderRef := preload("res://scripts/game/anim_library_loader.gd")

const STUDIO_LIGHTS := {
	"studio": {"bg": Color(0.08, 0.09, 0.12), "key": [2.0, Color(1.0, 0.96, 0.92)], "fill": [0.9, Color(0.75, 0.85, 1.0)], "rim": [1.3, Color(0.95, 0.78, 0.55)], "amb": 0.45},
	"beauty": {"bg": Color(0.14, 0.08, 0.14), "key": [2.3, Color(1.0, 0.90, 0.86)], "fill": [1.1, Color(1.0, 0.85, 0.90)], "rim": [1.6, Color(1.0, 0.72, 0.86)], "amb": 0.50},
	"golden_hour": {"bg": Color(0.14, 0.09, 0.06), "key": [2.5, Color(1.0, 0.76, 0.46)], "fill": [0.7, Color(0.55, 0.65, 0.88)], "rim": [1.8, Color(1.0, 0.62, 0.25)], "amb": 0.40},
	"cyberpunk": {"bg": Color(0.04, 0.06, 0.13), "key": [2.1, Color(0.32, 0.88, 1.0)], "fill": [1.0, Color(0.95, 0.28, 0.75)], "rim": [1.9, Color(0.20, 0.95, 0.85)], "amb": 0.38},
	"noir": {"bg": Color(0.03, 0.03, 0.04), "key": [2.4, Color(0.95, 0.96, 1.0)], "fill": [0.25, Color(0.65, 0.72, 0.82)], "rim": [1.7, Color(0.92, 0.95, 1.0)], "amb": 0.18},
}

var _vp_container: SubViewportContainer
var _viewport: SubViewport
var _stage: Node3D
var _visual_root: Node3D
var _cam_pivot: Node3D
var _camera: Camera3D
var _env_node: WorldEnvironment
var _key_light: DirectionalLight3D
var _fill_light: DirectionalLight3D
var _rim_light: DirectionalLight3D
var _anim_tree: AnimationTree

var _orbit_yaw: float = 0.0
var _orbit_pitch: float = -0.06
var _orbit_dist: float = 2.05
var _target_y: float = 1.05
var _dragging: bool = false
var _jog_enabled: bool = false
var _jog_btn: Button
var _built: bool = false


func ensure_built() -> void:
	if _built:
		return
	_built = true
	process_mode = Node.PROCESS_MODE_ALWAYS
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 6)

	_vp_container = SubViewportContainer.new()
	_vp_container.stretch = true
	_vp_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_vp_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_vp_container.custom_minimum_size = Vector2(360.0, 420.0)
	_vp_container.gui_input.connect(_on_vp_gui_input)
	add_child(_vp_container)

	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.handle_input_locally = false
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	_vp_container.add_child(_viewport)

	_stage = Node3D.new()
	_stage.name = "LookDevStage"
	_viewport.add_child(_stage)

	_env_node = WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.87, 0.92)
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_env_node.environment = env
	_stage.add_child(_env_node)

	_key_light = DirectionalLight3D.new()
	_key_light.rotation_degrees = Vector3(-28.0, 32.0, 0.0)
	_stage.add_child(_key_light)
	_fill_light = DirectionalLight3D.new()
	_fill_light.rotation_degrees = Vector3(-16.0, -52.0, 0.0)
	_stage.add_child(_fill_light)
	_rim_light = DirectionalLight3D.new()
	_rim_light.rotation_degrees = Vector3(-24.0, 155.0, 0.0)
	_stage.add_child(_rim_light)

	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	_stage.add_child(_visual_root)

	_cam_pivot = Node3D.new()
	_stage.add_child(_cam_pivot)
	_camera = Camera3D.new()
	_camera.fov = 38.0
	_camera.near = 0.03
	_camera.current = true
	_cam_pivot.add_child(_camera)

	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 6)
	add_child(bar)
	_add_cam_btn(bar, "Rosto", func() -> void: set_camera_preset("face"))
	_add_cam_btn(bar, "Corpo", func() -> void: set_camera_preset("body"))
	_add_cam_btn(bar, "Costas", func() -> void: set_camera_preset("back"))
	_jog_btn = _add_cam_btn(bar, "Testar Movimento: OFF", _toggle_jog)
	_jog_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var hint := Label.new()
	hint.text = "Arraste para girar 360°  •  Scroll para zoom"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", Color(0.72, 0.74, 0.80))
	add_child(hint)

	apply_studio_lighting("studio")
	_sync_camera()


func load_character(skin_id: String, helmet_id: String, db: BalanceDBRef, profile: Dictionary) -> void:
	ensure_built()
	_anim_tree = null
	var dummy := Node3D.new()
	_stage.add_child(dummy)
	_visual_root.reparent(dummy, false)
	SkinHelperRef.apply_skin_and_helmet(dummy, skin_id, helmet_id, db)
	_visual_root.reparent(_stage, false)
	dummy.queue_free()

	var model := _visual_root.get_node_or_null("SK_Isabela") as Node3D
	if model != null:
		model.rotation.y = 0.0
		LookDevApplierRef.apply_profile(model, profile, 2)
		var sk := model.get_node_or_null("Armature_Isabela/Skeleton3D") as Skeleton3D
		if sk != null and sk.find_bone("Hips") >= 0:
			var res := AnimLoaderRef.setup_isabela_anim_tree(model, "res://assets/SK_Isabela/SK_Isabela_Anims.glb")
			_anim_tree = res.get("tree") as AnimationTree
			if _anim_tree != null:
				_anim_tree.set("parameters/UpperBlend/blend_amount", 0.0)
				_anim_tree.set("parameters/GripBlend/blend_amount", 0.0)
				_anim_tree.set("parameters/Loco/transition_request", "jog" if _jog_enabled else "idle")
	apply_studio_lighting(str(profile.get("studio_lighting", "studio")))


func apply_live_profile(profile: Dictionary) -> void:
	if not _built:
		return
	var model := _visual_root.get_node_or_null("SK_Isabela") as Node3D
	if model != null:
		LookDevApplierRef.apply_profile(model, profile, 2)
	apply_studio_lighting(str(profile.get("studio_lighting", "studio")))


func apply_studio_lighting(preset_name: String) -> void:
	if _env_node == null:
		return
	var cfg: Dictionary = STUDIO_LIGHTS.get(preset_name, STUDIO_LIGHTS["studio"])
	_env_node.environment.background_color = cfg["bg"]
	_env_node.environment.ambient_light_energy = float(cfg["amb"])
	_key_light.light_energy = float(cfg["key"][0]); _key_light.light_color = cfg["key"][1]
	_fill_light.light_energy = float(cfg["fill"][0]); _fill_light.light_color = cfg["fill"][1]
	_rim_light.light_energy = float(cfg["rim"][0]); _rim_light.light_color = cfg["rim"][1]


func set_camera_preset(preset: String) -> void:
	if preset == "face":
		_orbit_yaw = 0.0; _orbit_pitch = -0.02; _orbit_dist = 0.72; _target_y = 1.54
	elif preset == "back":
		_orbit_yaw = PI; _orbit_pitch = -0.06; _orbit_dist = 2.05; _target_y = 1.02
	else:
		_orbit_yaw = 0.0; _orbit_pitch = -0.05; _orbit_dist = 2.15; _target_y = 0.96
	_sync_camera()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if _anim_tree != null:
		_anim_tree.advance(minf(delta, 0.05))


func _toggle_jog() -> void:
	_jog_enabled = not _jog_enabled
	if _jog_btn != null:
		_jog_btn.text = "Testar Movimento: ON" if _jog_enabled else "Testar Movimento: OFF"
	if _anim_tree != null:
		_anim_tree.set("parameters/Loco/transition_request", "jog" if _jog_enabled else "idle")


func _on_vp_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_MIDDLE:
			_dragging = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_orbit_dist = clampf(_orbit_dist - 0.14, 0.55, 3.2)
			_sync_camera()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_orbit_dist = clampf(_orbit_dist + 0.14, 0.55, 3.2)
			_sync_camera()
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		_orbit_yaw -= mm.relative.x * 0.012
		_orbit_pitch = clampf(_orbit_pitch - mm.relative.y * 0.008, -0.55, 0.45)
		_sync_camera()


func _sync_camera() -> void:
	if _cam_pivot == null or _camera == null:
		return
	_cam_pivot.position = Vector3(0.0, _target_y, 0.0)
	_cam_pivot.rotation = Vector3(_orbit_pitch, _orbit_yaw, 0.0)
	_camera.position = Vector3(0.0, 0.0, _orbit_dist)


func _add_cam_btn(parent: Control, txt: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	b.pressed.connect(cb)
	parent.add_child(b)
	return b
