class_name ExploreCavernFXHelper
extends RefCounted
## Builds atmospheric entrance GPUParticles3D (sunlit golden dust motes + cool cyan portal mist), Oculus god rays, water, and lighting.

const MatsRef := preload("res://scripts/game/explore_cavern_materials.gd")


static func build_water_lighting_and_particles(root: Node3D, water_local_y: float) -> Dictionary:
	# 1. Shallow reflective cave pool inside chamber
	var wp := CylinderMesh.new(); wp.top_radius = 23.0; wp.bottom_radius = 23.0; wp.height = 0.04; wp.radial_segments = 40; wp.rings = 8
	var water_mi := MeshInstance3D.new(); water_mi.name = "CavernShallowWater"
	water_mi.mesh = wp; water_mi.material_override = MatsRef.get_water_material()
	water_mi.position = Vector3(0.0, water_local_y - 0.02, -3.5)
	water_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(water_mi)

	# 2. Volumetric Oculus God-Ray Cone above recessed Astrolabe
	var ray_m := CylinderMesh.new()
	ray_m.top_radius = 4.6; ray_m.bottom_radius = 10.2; ray_m.height = 25.0; ray_m.radial_segments = 32; ray_m.cap_top = false; ray_m.cap_bottom = false
	var ray_mi := MeshInstance3D.new(); ray_mi.name = "OculusGodRayBeam"; ray_mi.mesh = ray_m
	ray_mi.material_override = MatsRef.get_godray_material()
	ray_mi.position = Vector3(0.0, 12.6, -3.0)
	ray_mi.rotation_degrees = Vector3(6.0, 0.0, 0.0)
	ray_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ray_mi)

	var oculus_spot: SpotLight3D = null
	if DisplayServer.get_name() != "headless":
		var probe := ReflectionProbe.new(); probe.name = "CavernReflectionProbe"
		probe.size = Vector3(60.0, 28.0, 64.0); probe.position = Vector3(0.0, 10.0, -2.0)
		probe.box_projection = true; probe.interior = true; probe.intensity = 1.15
		probe.update_mode = ReflectionProbe.UPDATE_ONCE
		root.add_child(probe)

		oculus_spot = SpotLight3D.new(); oculus_spot.name = "OculusSunSpotLight"
		var spot_pos := Vector3(0.0, 24.8, -3.8)
		var spot_dir := (Vector3(0.0, 1.5, -3.2) - spot_pos).normalized()
		oculus_spot.transform = Transform3D(Basis.looking_at(spot_dir, Vector3.FORWARD), spot_pos)
		oculus_spot.light_color = Color(1.0, 0.90, 0.72)
		oculus_spot.light_energy = 24.0
		oculus_spot.light_volumetric_fog_energy = 6.2
		oculus_spot.spot_range = 44.0
		oculus_spot.spot_angle = 25.0
		oculus_spot.spot_attenuation = 0.80
		oculus_spot.shadow_enabled = true
		oculus_spot.shadow_blur = 2.0
		root.add_child(oculus_spot)

		# Astrolabe core + exterior portal cyan accent lights (keep chamber shadows deep & mysterious!)
		add_omni(root, Vector3(0.0, 5.2, -3.5), Color(0.0, 0.94, 1.0), 4.6, 20.0)
		add_omni(root, Vector3(0.0, 10.8, -3.5), Color(0.18, 0.96, 1.0), 2.8, 22.0)
		add_omni(root, Vector3(0.0, 6.0, 27.5), Color(0.0, 0.90, 1.0), 2.0, 14.0)

		_spawn_entrance_particles(root)

	return {"godray": ray_mi, "oculus": oculus_spot}


static func add_omni(root: Node3D, pos: Vector3, col: Color, energy: float, rng: float) -> void:
	var l := OmniLight3D.new()
	l.position = pos; l.light_color = col; l.light_energy = energy; l.omni_range = rng; l.shadow_enabled = false
	root.add_child(l)


static func _make_soft_radial_tex(inner: Color, outer: Color) -> GradientTexture2D:
	var grad := Gradient.new()
	grad.set_color(0, inner)
	grad.set_color(1, outer)
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(0.98, 0.5)
	gt.width = 64
	gt.height = 64
	return gt


static func _spawn_entrance_particles(root: Node3D) -> void:
	# 1. Sunlit golden dust motes drifting across the portal forecourt (soft radial circles!)
	var soft_tex := _make_soft_radial_tex(Color(1.0, 1.0, 1.0, 1.0), Color(1.0, 1.0, 1.0, 0.0))
	var dust := GPUParticles3D.new()
	dust.name = "PortalSunDustParticles"
	dust.amount = 72
	dust.lifetime = 4.2
	dust.preprocess = 1.5
	dust.position = Vector3(0.0, 4.8, 36.5)
	var d_pm := ParticleProcessMaterial.new()
	d_pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	d_pm.emission_box_extents = Vector3(11.5, 4.5, 7.0)
	d_pm.direction = Vector3(0.3, 0.22, 0.15)
	d_pm.spread = 35.0
	d_pm.initial_velocity_min = 0.25
	d_pm.initial_velocity_max = 0.70
	d_pm.gravity = Vector3(0.0, 0.04, 0.0)
	d_pm.scale_min = 0.06
	d_pm.scale_max = 0.16
	d_pm.color = Color(1.0, 0.88, 0.56, 0.85)
	dust.process_material = d_pm
	var d_mesh := QuadMesh.new(); d_mesh.size = Vector2(0.18, 0.18)
	var d_mat := StandardMaterial3D.new()
	d_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	d_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	d_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	d_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	d_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	d_mat.vertex_color_use_as_albedo = true
	d_mat.albedo_texture = soft_tex
	d_mat.albedo_color = Color(1.0, 0.86, 0.56, 0.90)
	d_mesh.material = d_mat
	dust.draw_pass_1 = d_mesh
	root.add_child(dust)

	# 2. Low-lying soft cyan mist drifting out of the dark portal threshold (no sharp quad edges!)
	var mist := GPUParticles3D.new()
	mist.name = "PortalCyanMistParticles"
	mist.amount = 24
	mist.lifetime = 4.0
	mist.preprocess = 1.4
	mist.position = Vector3(0.0, 1.5, 30.8)
	var m_pm := ParticleProcessMaterial.new()
	m_pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m_pm.emission_box_extents = Vector3(3.2, 0.9, 2.0)
	m_pm.direction = Vector3(0.0, 0.06, 1.0)
	m_pm.spread = 20.0
	m_pm.initial_velocity_min = 0.30
	m_pm.initial_velocity_max = 0.70
	m_pm.gravity = Vector3(0.0, -0.02, 0.0)
	m_pm.scale_min = 2.2
	m_pm.scale_max = 3.6
	m_pm.color = Color(0.0, 0.90, 1.0, 0.09)
	mist.process_material = m_pm
	var m_mesh := QuadMesh.new(); m_mesh.size = Vector2(1.6, 1.6)
	var m_mat := StandardMaterial3D.new()
	m_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m_mat.vertex_color_use_as_albedo = true
	m_mat.albedo_texture = soft_tex
	m_mat.albedo_color = Color(0.04, 0.88, 1.0, 0.14)
	m_mesh.material = m_mat
	mist.draw_pass_1 = m_mesh
	root.add_child(mist)
