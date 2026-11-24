class_name ExploreAtmosphere
extends Node
## Drives 24h day/night sky, distance fog, directional sun, and per-biome weather particles in Explore Mode.

const WeatherRef := preload("res://scripts/game/biome_weather_vfx.gd")
const HOURS_PER_REAL_SEC: float = 2.0 / 60.0

var time_of_day_hours: float = 10.5
var current_biome_id: String = ""

var _world_root: Node
var _player: Node3D
var _sun: DirectionalLight3D
var _env: Environment
var _sky_mat: ShaderMaterial
var _weather_anchor: Node3D
var _weather_node: Node3D
var _weather_type: String = ""

var _base_atmo: Dictionary = {}
var _cur_zenith := Color(0.55, 0.70, 0.88)
var _cur_horizon := Color(0.93, 0.78, 0.56)
var _cur_fog := Color(0.88, 0.75, 0.56)
var _cur_fog_density: float = 0.0018

var _tgt_zenith := Color(0.55, 0.70, 0.88)
var _tgt_horizon := Color(0.93, 0.78, 0.56)
var _tgt_fog := Color(0.88, 0.75, 0.56)
var _tgt_fog_density: float = 0.0018
var _tgt_weather: String = ""
var _accum: float = 0.0
var _dungeon_mode: bool = false
var _cavern_blend: float = 0.0


func configure(world_root: Node, spec: Dictionary, player: Node3D, vp: Viewport) -> void:
	_world_root = world_root
	_player = player
	_base_atmo = spec.get("atmosphere", {})
	if _world_root == null:
		return
	var we := _world_root.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if we != null:
		we.set_meta("preserve_distance_fog", true)
		_env = we.environment if we.environment != null else Environment.new()
		we.environment = _env
		_sky_mat = ShaderMaterial.new()
		_sky_mat.shader = load("res://shaders/explore_sky_haze.gdshader") as Shader
		var sky := Sky.new()
		sky.sky_material = _sky_mat
		_env.background_mode = Environment.BG_SKY
		_env.sky = sky
		_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		_env.ambient_light_sky_contribution = 0.52
		_env.fog_enabled = true
		_env.fog_sky_affect = 0.30
		_env.volumetric_fog_enabled = false
	_sun = _world_root.get_node_or_null("DirectionalLight3D") as DirectionalLight3D
	if _sun != null:
		_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		_sun.directional_shadow_max_distance = 175.0
	var cam := vp.get_camera_3d() if vp != null else null
	if cam != null:
		var lod_cfg: Dictionary = spec.get("lod", {})
		cam.far = maxf(float(lod_cfg.get("camera_far_m", 1100.0)), 600.0)
	if _weather_anchor == null and DisplayServer.get_name() != "headless":
		_weather_anchor = Node3D.new()
		_weather_anchor.name = "ExploreWeatherAnchor"
		_world_root.add_child.call_deferred(_weather_anchor)
	_set_targets_from_cfg(_base_atmo, true)
	_apply_atmosphere()


func _exit_tree() -> void:
	if _weather_anchor != null and is_instance_valid(_weather_anchor):
		_weather_anchor.queue_free()
		_weather_anchor = null


func set_biome(biome_cfg: Dictionary, immediate: bool = false) -> void:
	if biome_cfg.is_empty():
		return
	var bid := str(biome_cfg.get("id", ""))
	if bid == current_biome_id and not immediate:
		return
	current_biome_id = bid
	_set_targets_from_cfg(biome_cfg, immediate)
	if immediate:
		_apply_atmosphere()


func set_time_hours(hours: float) -> void:
	time_of_day_hours = fposmod(hours, 24.0)
	_apply_atmosphere()


func get_time_hours() -> float:
	return time_of_day_hours


func get_time_string() -> String:
	var tot_min := int(floor(time_of_day_hours * 60.0)) % (24 * 60)
	return "%02d:%02d" % [int(tot_min / 60), tot_min % 60]


func get_weather_type() -> String:
	return _tgt_weather


func set_cavern_blend(val: float) -> void:
	var next_b := clampf(val, 0.0, 1.0)
	if absf(next_b - _cavern_blend) > 0.005:
		_cavern_blend = next_b
		_apply_atmosphere()


func set_dungeon_mode(active: bool) -> void:
	_dungeon_mode = active
	if _sun != null:
		_sun.visible = not active
	if _weather_anchor != null:
		_weather_anchor.visible = not active
	if _env != null:
		if active:
			_env.background_mode = Environment.BG_COLOR
			_env.background_color = Color(0.015, 0.018, 0.03)
			_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
			_env.ambient_light_color = Color(0.18, 0.22, 0.30)
			_env.ambient_light_energy = 0.55
			_env.fog_light_color = Color(0.03, 0.04, 0.07)
			_env.fog_density = 0.014
		else:
			_env.background_mode = Environment.BG_SKY
			_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
			_apply_atmosphere()


func _process(delta: float) -> void:
	if _dungeon_mode:
		return
	time_of_day_hours = fposmod(time_of_day_hours + delta * HOURS_PER_REAL_SEC, 24.0)
	var blend := clampf(delta * 2.2, 0.0, 1.0)
	_cur_zenith = _cur_zenith.lerp(_tgt_zenith, blend)
	_cur_horizon = _cur_horizon.lerp(_tgt_horizon, blend)
	_cur_fog = _cur_fog.lerp(_tgt_fog, blend)
	_cur_fog_density = lerpf(_cur_fog_density, _tgt_fog_density, blend)
	if _weather_anchor != null and _weather_anchor.is_inside_tree() and _player != null and is_instance_valid(_player) and _player.is_inside_tree():
		_weather_anchor.global_position = _player.global_position
	_accum += delta
	if _accum >= 0.08:
		_accum = 0.0
		_apply_atmosphere()


func _set_targets_from_cfg(cfg: Dictionary, immediate: bool) -> void:
	_tgt_zenith = _rgb_from(cfg.get("sky_zenith_rgb", _base_atmo.get("sky_zenith_rgb", [140, 178, 224])))
	_tgt_horizon = _rgb_from(cfg.get("sky_horizon_rgb", _base_atmo.get("sky_horizon_rgb", [238, 198, 142])))
	_tgt_fog = _rgb_from(cfg.get("fog_rgb", _base_atmo.get("fog_rgb", [228, 192, 142])))
	_tgt_fog_density = float(cfg.get("fog_density", _base_atmo.get("fog_density", 0.0020)))
	_tgt_weather = str(cfg.get("weather", ""))
	if immediate:
		_cur_zenith = _tgt_zenith
		_cur_horizon = _tgt_horizon
		_cur_fog = _tgt_fog
		_cur_fog_density = _tgt_fog_density
	_sync_weather(_tgt_weather)


func _sync_weather(next_w: String) -> void:
	if _weather_anchor == null or DisplayServer.get_name() == "headless":
		_weather_type = next_w
		return
	if next_w == _weather_type:
		return
	_weather_type = next_w
	if _weather_node != null and is_instance_valid(_weather_node):
		_weather_node.queue_free()
		_weather_node = null
	if not next_w.is_empty():
		_weather_node = WeatherRef.build_weather(_weather_anchor, next_w, false)


func _apply_atmosphere() -> void:
	var tod := _sample_tod(time_of_day_hours)
	var day_f := float(tod["day_f"])
	var twilight := float(tod["twilight"])
	var pitch_deg := float(tod["pitch"])
	var yaw_deg := float(tod["yaw"])
	var night_z := Color(0.03, 0.05, 0.12)
	var night_h := Color(0.07, 0.10, 0.20)
	var warm_h := Color(0.98, 0.48, 0.20)

	var zen := night_z.lerp(_cur_zenith, day_f).lerp(Color(0.24, 0.20, 0.36), twilight * 0.45)
	var hor := night_h.lerp(_cur_horizon, day_f).lerp(warm_h, twilight * 0.55)
	var fog_c := night_h.lerp(_cur_fog, day_f).lerp(warm_h, twilight * 0.40)

	if _sun != null:
		_sun.rotation_degrees = Vector3(pitch_deg, yaw_deg, 0.0)
		_sun.light_color = (tod["sun_col"] as Color)
		_sun.light_energy = lerpf(float(tod["sun_energy"]), 0.12, _cavern_blend)
	if _env != null:
		_env.fog_enabled = true
		_env.fog_light_color = fog_c.lerp(Color(0.02, 0.08, 0.12), _cavern_blend * 0.90)
		_env.fog_density = lerpf(_cur_fog_density, 0.0068, _cavern_blend)
		_env.fog_sky_affect = lerpf(0.08, 0.72, _cavern_blend)
		_env.ambient_light_energy = lerpf(lerpf(0.24, 0.50, day_f), 0.08, _cavern_blend)
		var in_cav := _cavern_blend > 0.02
		_env.volumetric_fog_enabled = in_cav
		if in_cav:
			_env.volumetric_fog_density = lerpf(0.0, 0.022, _cavern_blend)
			_env.volumetric_fog_anisotropy = 0.72
			_env.volumetric_fog_albedo = Color(0.76, 0.88, 0.96)
			_env.volumetric_fog_emission = Color(0.01, 0.08, 0.11)
			_env.volumetric_fog_emission_energy = 0.24
		_env.glow_enabled = true
		_env.glow_intensity = lerpf(0.78, 1.18, _cavern_blend)
		_env.glow_bloom = lerpf(0.26, 0.42, _cavern_blend)
	if _sky_mat != null:
		_sky_mat.set_shader_parameter("zenith_color", zen)
		_sky_mat.set_shader_parameter("horizon_color", hor)
		_sky_mat.set_shader_parameter("celestial_color", tod["sun_col"])
		if _sun != null:
			var sun_dir := (_sun.global_transform.basis.z if _sun.is_inside_tree() else _sun.transform.basis.z).normalized()
			_sky_mat.set_shader_parameter("celestial_dir", sun_dir)
		_sky_mat.set_shader_parameter("cloud_coverage", float(_base_atmo.get("cloud_coverage", 0.50)))
		_sky_mat.set_shader_parameter("star_intensity", float(tod["stars"]))


static func _sample_tod(h: float) -> Dictionary:
	# [hour, day_f, twilight, sun_pitch, sun_energy, stars, sun_col]
	var keys := [
		[0.0,  0.14, 0.0, -35.0, 0.26, 0.90, Color(0.50, 0.64, 0.96)],
		[5.5,  0.38, 0.85, -14.0, 0.72, 0.25, Color(1.00, 0.62, 0.36)],
		[8.5,  0.96, 0.10, -34.0, 1.65, 0.00, Color(1.00, 0.94, 0.84)],
		[12.5, 1.00, 0.00, -58.0, 1.92, 0.00, Color(1.00, 0.97, 0.92)],
		[17.5, 0.72, 0.90, -16.0, 1.18, 0.05, Color(1.00, 0.60, 0.32)],
		[19.5, 0.20, 0.25, -24.0, 0.32, 0.72, Color(0.56, 0.66, 0.95)],
		[24.0, 0.14, 0.00, -35.0, 0.26, 0.90, Color(0.50, 0.64, 0.96)],
	]
	var a: Array = keys[0]; var b: Array = keys[keys.size() - 1]
	for i in range(keys.size() - 1):
		if h >= float(keys[i][0]) and h <= float(keys[i + 1][0]):
			a = keys[i]; b = keys[i + 1]; break
	var t := clampf((h - float(a[0])) / maxf(0.001, float(b[0]) - float(a[0])), 0.0, 1.0)
	return {
		"day_f": lerpf(float(a[1]), float(b[1]), t),
		"twilight": lerpf(float(a[2]), float(b[2]), t),
		"pitch": lerpf(float(a[3]), float(b[3]), t),
		"yaw": lerpf(-45.0, 135.0, h / 24.0),
		"sun_energy": lerpf(float(a[4]), float(b[4]), t),
		"stars": lerpf(float(a[5]), float(b[5]), t),
		"sun_col": (a[6] as Color).lerp(b[6] as Color, t),
	}


static func _rgb_from(arr: Array) -> Color:
	if arr.size() < 3:
		return Color.WHITE
	return Color(float(arr[0]) / 255.0, float(arr[1]) / 255.0, float(arr[2]) / 255.0)
