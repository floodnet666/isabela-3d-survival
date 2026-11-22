class_name AAAVFXLibrary
extends RefCounted
## Pre-warmed AAA fire, heat-haze, shockwave, explosion, and muzzle-flash VFX library (Forward+, <= 18ms budget).

const SHD_FLAME := preload("res://shaders/vfx_fire_flame.gdshader")
const SHD_HAZE := preload("res://shaders/vfx_heat_haze.gdshader")
const SHD_SHOCK := preload("res://shaders/vfx_shockwave_ring.gdshader")
const SHD_MUZZLE := preload("res://shaders/vfx_muzzle_flash.gdshader")
const SettingsRef := preload("res://scripts/game/settings_manager.gd")

static var _ready_cache: bool = false
static var _quad: QuadMesh
static var _ring_quad: QuadMesh
static var _ember_quad: QuadMesh
static var _fade_curve: CurveTexture
static var _scale_curve: CurveTexture
static var _flame_mats: Dictionary = {}
static var _haze_mat: ShaderMaterial


static func has_shared_cache() -> bool:
	return _ready_cache and _quad != null and not _flame_mats.is_empty() and _haze_mat != null


static func warmup(scene_root: Node) -> void:
	_ensure_cache()
	if scene_root == null or not scene_root.is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	var p := Vector3(0.0, -50.0, 0.0)
	spawn_aaa_explosion(scene_root, p, 1.5, Color(1.0, 0.55, 0.16))
	spawn_aaa_muzzle_flash(scene_root, p, Color(1.0, 0.85, 0.35))


static func _ensure_cache() -> void:
	if _ready_cache:
		return
	_ready_cache = true
	_quad = QuadMesh.new()
	_quad.size = Vector2(1.0, 1.35)
	_ring_quad = QuadMesh.new()
	_ring_quad.size = Vector2(1.0, 1.0)

	var fc := Curve.new()
	fc.add_point(Vector2(0.0, 0.0)); fc.add_point(Vector2(0.18, 1.0))
	fc.add_point(Vector2(0.72, 0.78)); fc.add_point(Vector2(1.0, 0.0))
	_fade_curve = CurveTexture.new()
	_fade_curve.curve = fc

	var sc := Curve.new()
	sc.add_point(Vector2(0.0, 0.45)); sc.add_point(Vector2(0.32, 1.0)); sc.add_point(Vector2(1.0, 0.20))
	_scale_curve = CurveTexture.new()
	_scale_curve.curve = sc

	var ember_mat := StandardMaterial3D.new()
	ember_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ember_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ember_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	ember_mat.vertex_color_use_as_albedo = true
	ember_mat.albedo_texture = _build_streak_tex()
	ember_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	ember_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_ember_quad = QuadMesh.new()
	_ember_quad.size = Vector2(0.4, 0.9)
	_ember_quad.material = ember_mat

	_haze_mat = ShaderMaterial.new()
	_haze_mat.shader = SHD_HAZE
	_flame_mats["fire"] = _make_flame_mat(Color(1.0, 0.94, 0.68), Color(1.0, 0.40, 0.05), Color(0.55, 0.06, 0.01), 3.6)
	_flame_mats["solar"] = _make_flame_mat(Color(1.0, 0.96, 0.75), Color(1.0, 0.64, 0.10), Color(0.75, 0.24, 0.02), 3.8)
	_flame_mats["magma"] = _make_flame_mat(Color(1.0, 0.88, 0.45), Color(1.0, 0.24, 0.02), Color(0.45, 0.02, 0.01), 4.2)
	_flame_mats["plasma"] = _make_flame_mat(Color(0.85, 0.99, 1.0), Color(0.14, 0.82, 1.0), Color(0.04, 0.20, 0.75), 3.4)
	_flame_mats["frost"] = _make_flame_mat(Color(0.92, 0.98, 1.0), Color(0.32, 0.84, 1.0), Color(0.08, 0.34, 0.72), 2.4)


static func _make_flame_mat(c_core: Color, c_mid: Color, c_edge: Color, boost: float) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = SHD_FLAME
	sm.set_shader_parameter("core_color", c_core)
	sm.set_shader_parameter("mid_color", c_mid)
	sm.set_shader_parameter("edge_color", c_edge)
	sm.set_shader_parameter("emission_boost", boost)
	return sm


static func _build_streak_tex() -> Texture2D:
	var img := Image.create(32, 64, false, Image.FORMAT_RGBA8)
	for y in range(64):
		var vy := (float(y) / 63.0) * 2.0 - 1.0
		for x in range(32):
			var vx := (float(x) / 31.0) * 2.0 - 1.0
			var d := sqrt(vx * vx * 2.2 + vy * vy * 0.65)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, clampf(pow(maxf(0.0, 1.0 - d), 1.8), 0.0, 1.0)))
	return ImageTexture.create_from_image(img)


static func spawn_fire_emitter(parent: Node3D, pos: Vector3, scale_val: float = 1.0, preset: String = "fire", with_light: bool = true, with_haze: bool = true) -> Node3D:
	if parent == null:
		return null
	_ensure_cache()
	var holder := Node3D.new()
	holder.name = "AAAFire_" + preset
	holder.position = pos
	parent.add_child(holder)
	if DisplayServer.get_name() == "headless":
		return holder

	var q := int(SettingsRef.get_val("graphics_quality"))
	var flame_p := GPUParticles3D.new()
	flame_p.amount = 14 if q >= 2 else 8
	flame_p.lifetime = 0.85
	flame_p.fixed_fps = 30
	flame_p.preprocess = 0.35
	var fpm := ParticleProcessMaterial.new()
	fpm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	fpm.emission_sphere_radius = 0.22 * scale_val
	fpm.direction = Vector3.UP
	fpm.spread = 16.0
	fpm.initial_velocity_min = 1.1 * scale_val
	fpm.initial_velocity_max = 2.4 * scale_val
	fpm.gravity = Vector3(0.0, 1.4 * scale_val, 0.0)
	fpm.angle_min = -22.0; fpm.angle_max = 22.0
	fpm.scale_min = 0.72 * scale_val; fpm.scale_max = 1.22 * scale_val
	fpm.scale_curve = _scale_curve; fpm.alpha_curve = _fade_curve
	flame_p.process_material = fpm
	flame_p.draw_pass_1 = _quad
	flame_p.material_override = _flame_mats.get(preset, _flame_mats["fire"]) as Material
	flame_p.visibility_aabb = AABB(Vector3(-4, -1, -4) * scale_val, Vector3(8, 10, 8) * scale_val)
	holder.add_child(flame_p)

	var ember_p := GPUParticles3D.new()
	ember_p.amount = 14 if q >= 1 else 6
	ember_p.lifetime = 1.4
	ember_p.fixed_fps = 30
	var epm := ParticleProcessMaterial.new()
	epm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	epm.emission_sphere_radius = 0.28 * scale_val
	epm.direction = Vector3.UP; epm.spread = 32.0
	epm.initial_velocity_min = 1.8 * scale_val; epm.initial_velocity_max = 4.2 * scale_val
	epm.gravity = Vector3(0.0, 0.5, 0.0)
	epm.turbulence_enabled = true; epm.turbulence_noise_strength = 1.4
	epm.particle_flag_align_y = true
	epm.scale_min = 0.06 * scale_val; epm.scale_max = 0.13 * scale_val
	epm.alpha_curve = _fade_curve
	epm.color = Color(1.0, 0.65, 0.18) if preset != "plasma" and preset != "frost" else Color(0.35, 0.92, 1.0)
	ember_p.process_material = epm
	ember_p.draw_pass_1 = _ember_quad
	ember_p.visibility_aabb = AABB(Vector3(-5, -1, -5) * scale_val, Vector3(10, 12, 10) * scale_val)
	holder.add_child(ember_p)

	if with_haze and q >= 2:
		var haze := MeshInstance3D.new()
		haze.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		haze.mesh = _ring_quad
		haze.material_override = _haze_mat
		haze.position = Vector3(0.0, 0.95 * scale_val, 0.0)
		haze.scale = Vector3.ONE * (1.45 * scale_val)
		holder.add_child(haze)

	if with_light and q >= 1:
		var light := OmniLight3D.new()
		light.shadow_enabled = false
		light.light_volumetric_fog_energy = 0.0
		light.light_color = Color(1.0, 0.52, 0.16) if preset != "plasma" and preset != "frost" else Color(0.28, 0.88, 1.0)
		light.light_energy = 2.4 * clampf(scale_val, 0.6, 1.8)
		light.omni_range = 7.5 * clampf(scale_val, 0.7, 2.0)
		light.position = Vector3(0.0, 0.65 * scale_val, 0.0)
		holder.add_child(light)
	return holder


static func spawn_biome_vfx(parent: Node3D, biome_id: String) -> void:
	if parent == null:
		return
	match biome_id:
		"volcanic_caldera":
			spawn_fire_emitter(parent, Vector3(-18.5, 0.25, -17.5), 1.35, "magma", true, true)
			spawn_fire_emitter(parent, Vector3(18.5, 0.25, -17.5), 1.35, "magma", true, true)
			spawn_fire_emitter(parent, Vector3(-18.5, 0.25, 17.5), 1.15, "fire", false, false)
			spawn_fire_emitter(parent, Vector3(18.5, 0.25, 17.5), 1.15, "fire", false, false)
			spawn_fire_emitter(parent, Vector3(16.0, 53.0, -96.0), 3.8, "magma", false, false)
		"sand_dunes_pyramid":
			spawn_fire_emitter(parent, Vector3(-16.5, 0.45, -16.5), 1.0, "solar", true, false)
			spawn_fire_emitter(parent, Vector3(16.5, 0.45, -16.5), 1.0, "solar", true, false)
			spawn_fire_emitter(parent, Vector3(-16.5, 0.45, 16.5), 0.9, "solar", false, false)
			spawn_fire_emitter(parent, Vector3(16.5, 0.45, 16.5), 0.9, "solar", false, false)
		"desert_coast":
			spawn_fire_emitter(parent, Vector3(-6.1, 0.14, -4.7), 0.62, "fire", true, false)
			spawn_fire_emitter(parent, Vector3(2.6, 0.14, -15.3), 0.62, "fire", false, false)
		"mothership_interior":
			spawn_fire_emitter(parent, Vector3(-16.5, 0.35, -16.5), 0.95, "plasma", true, false)
			spawn_fire_emitter(parent, Vector3(16.5, 0.35, -16.5), 0.95, "plasma", true, false)
		"cryo_glacier":
			spawn_fire_emitter(parent, Vector3(-17.5, 0.25, -17.5), 0.90, "frost", false, false)
			spawn_fire_emitter(parent, Vector3(17.5, 0.25, -17.5), 0.90, "frost", false, false)


static func spawn_aaa_explosion(scene_root: Node, center: Vector3, radius: float, col: Color) -> void:
	if scene_root == null or not scene_root.is_inside_tree():
		return
	_ensure_cache()
	if DisplayServer.get_name() == "headless":
		return
	var ring := MeshInstance3D.new()
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.mesh = _ring_quad
	var rmat := ShaderMaterial.new()
	rmat.shader = SHD_SHOCK
	rmat.set_shader_parameter("ring_color", col)
	rmat.set_shader_parameter("progress", 0.02)
	ring.material_override = rmat
	scene_root.add_child(ring)
	ring.global_position = Vector3(center.x, maxf(0.08, center.y - 0.35), center.z)
	ring.rotation_degrees.x = -90.0
	ring.scale = Vector3.ONE * (radius * 0.45)
	var rtw := ring.create_tween()
	rtw.set_parallel(true)
	rtw.tween_property(ring, "scale", Vector3.ONE * (radius * 2.2), 0.26)
	rtw.tween_method(func(v: float) -> void: rmat.set_shader_parameter("progress", v), 0.02, 1.0, 0.26)
	rtw.chain().tween_callback(ring.queue_free)

	var burst := GPUParticles3D.new()
	burst.one_shot = true
	burst.explosiveness = 0.94
	burst.amount = 10
	burst.lifetime = 0.42
	burst.fixed_fps = 30
	var bpm := ParticleProcessMaterial.new()
	bpm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	bpm.emission_sphere_radius = radius * 0.22
	bpm.direction = Vector3.UP; bpm.spread = 85.0
	bpm.initial_velocity_min = 1.4; bpm.initial_velocity_max = 4.0
	bpm.gravity = Vector3(0.0, 2.2, 0.0)
	bpm.scale_min = radius * 0.55; bpm.scale_max = radius * 0.92
	bpm.scale_curve = _scale_curve; bpm.alpha_curve = _fade_curve
	burst.process_material = bpm
	burst.draw_pass_1 = _quad
	burst.material_override = _flame_mats.get("plasma" if col.b > col.r else "fire") as Material
	scene_root.add_child(burst)
	burst.global_position = center
	burst.emitting = true
	burst.finished.connect(burst.queue_free)


static func spawn_aaa_muzzle_flash(scene_root: Node, pos: Vector3, col: Color) -> void:
	if scene_root == null or not scene_root.is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	_ensure_cache()
	var l := OmniLight3D.new()
	l.shadow_enabled = false; l.light_color = col; l.light_energy = 4.0
	l.omni_range = 4.5; l.light_volumetric_fog_energy = 0.0
	scene_root.add_child(l); l.global_position = pos
	var tw := l.create_tween(); tw.tween_property(l, "light_energy", 0.0, 0.08); tw.tween_callback(l.queue_free)

	var q := MeshInstance3D.new()
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	q.mesh = _ring_quad
	var fm := ShaderMaterial.new()
	fm.shader = SHD_MUZZLE; fm.set_shader_parameter("flash_color", col); fm.set_shader_parameter("fade", 1.0)
	q.material_override = fm
	scene_root.add_child(q); q.global_position = pos; q.scale = Vector3.ONE * 0.34
	var qtw := q.create_tween(); qtw.set_parallel(true)
	qtw.tween_property(q, "scale", Vector3.ONE * 0.56, 0.065)
	qtw.tween_method(func(v: float) -> void: fm.set_shader_parameter("fade", v), 1.0, 0.0, 0.075)
	qtw.chain().tween_callback(q.queue_free)
