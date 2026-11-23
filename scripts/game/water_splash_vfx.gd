class_name WaterSplashVFX
extends RefCounted
## Gerencia ondas de impacto na água e respingos 3D (GPUParticles3D) em saltos, pousos, dashes e passos.

static var _impact_age: float = 99.0
static var _impact_strength: float = 0.0
static var _droplet_mesh: QuadMesh = null
static var _droplet_mat: StandardMaterial3D = null


static func reset() -> void:
	_impact_age = 99.0
	_impact_strength = 0.0


static func on_ripple(scene_root: Node, water_mat: ShaderMaterial, world_pos: Vector3, strength: float) -> void:
	if water_mat != null:
		water_mat.set_shader_parameter("ripple_center_0", Vector2(world_pos.x, world_pos.z))
		if strength >= 1.0:
			_impact_age = 0.0
			_impact_strength = clampf(strength, 1.0, 2.0)
			water_mat.set_shader_parameter("impact_center", Vector2(world_pos.x, world_pos.z))
			water_mat.set_shader_parameter("impact_age", 0.0)
			water_mat.set_shader_parameter("impact_strength", _impact_strength)
	if DisplayServer.get_name() == "headless":
		return
	if scene_root == null or not scene_root.is_inside_tree():
		return
	_spawn_splash_particles(scene_root, world_pos, strength)


static func tick(water_mat: ShaderMaterial, delta: float) -> void:
	if water_mat == null or _impact_age >= 2.0:
		return
	_impact_age += delta
	water_mat.set_shader_parameter("impact_age", _impact_age)


static func _ensure_assets() -> void:
	if _droplet_mesh != null and _droplet_mat != null:
		return
	var grad := Gradient.new()
	grad.set_color(0, Color(0.92, 0.98, 1.0, 0.92))
	grad.set_color(1, Color(0.65, 0.88, 0.98, 0.0))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 32
	tex.height = 32

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = tex
	mat.albedo_color = Color(0.85, 0.96, 1.0, 0.88)
	_droplet_mat = mat

	var qm := QuadMesh.new()
	qm.size = Vector2(0.11, 0.14)
	qm.material = mat
	_droplet_mesh = qm


static func _spawn_splash_particles(scene_root: Node, world_pos: Vector3, strength: float) -> void:
	_ensure_assets()
	var is_major: bool = strength >= 1.0
	var p := GPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = 20 if is_major else 6
	p.lifetime = 0.58 if is_major else 0.34
	p.emitting = true
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.draw_pass_1 = _droplet_mesh

	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_height = 0.04
	pm.emission_ring_radius = 0.34 if is_major else 0.16
	pm.emission_ring_inner_radius = 0.08
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = 52.0 if is_major else 36.0
	pm.initial_velocity_min = 3.2 if is_major else 1.4
	pm.initial_velocity_max = 5.4 if is_major else 2.4
	pm.gravity = Vector3(0.0, -14.0, 0.0)
	pm.scale_min = 0.7 if is_major else 0.45
	pm.scale_max = 1.45 if is_major else 0.85
	pm.color = Color(0.88, 0.97, 1.0, 0.9)
	p.process_material = pm

	p.position = Vector3(world_pos.x, 0.05, world_pos.z)
	scene_root.add_child(p)
	p.finished.connect(p.queue_free)
