class_name LookDevProfileStore
extends RefCounted
## Persistent JSON store, validation, and MetaHumanGodot-inspired Look-Dev presets for Isabela.

const DEFAULT_PATH := "user://isabela_lookdev.json"
const VALID_SPRINGS := ["off", "subtle", "natural"]
const VALID_STUDIOS := ["studio", "beauty", "golden_hour", "cyberpunk", "noir"]

const EDITABLE_ARKIT := [
	{"name": "mouthSmileLeft", "label": "Sorriso Esq."},
	{"name": "mouthSmileRight", "label": "Sorriso Dir."},
	{"name": "jawOpen", "label": "Abrir Boca"},
	{"name": "browDownLeft", "label": "Sobrancelha Foco E"},
	{"name": "browDownRight", "label": "Sobrancelha Foco D"},
	{"name": "browInnerUp", "label": "Sobrancelha Surpresa"},
	{"name": "eyeSquintLeft", "label": "Olhar Cerrado E"},
	{"name": "eyeSquintRight", "label": "Olhar Cerrado D"},
	{"name": "cheekPuff", "label": "Bochecha"},
	{"name": "mouthPucker", "label": "Lábios Frond."},
]

const SKIN_SWATCHES := [
	{"label": "Original", "rgb": [1.0, 1.0, 1.0]},
	{"label": "Porcelana", "rgb": [1.08, 1.03, 1.01]},
	{"label": "Dourada", "rgb": [0.98, 0.89, 0.78]},
	{"label": "Bronze", "rgb": [0.86, 0.72, 0.58]},
	{"label": "Canela", "rgb": [0.70, 0.53, 0.40]},
	{"label": "Ébano", "rgb": [0.46, 0.34, 0.27]},
]

const HAIR_SWATCHES := [
	{"label": "Original", "rgb": [0.85, 0.30, 0.10], "strength": 0.0},
	{"label": "Ruivo Leeloo", "rgb": [0.95, 0.32, 0.08], "strength": 0.85},
	{"label": "Preto Ônix", "rgb": [0.09, 0.09, 0.11], "strength": 0.92},
	{"label": "Castanho", "rgb": [0.34, 0.20, 0.12], "strength": 0.85},
	{"label": "Loiro Platina", "rgb": [0.92, 0.86, 0.68], "strength": 0.88},
	{"label": "Ciano Cyber", "rgb": [0.12, 0.78, 0.96], "strength": 0.90},
	{"label": "Violeta", "rgb": [0.58, 0.22, 0.88], "strength": 0.88},
]

const EYE_SWATCHES := [
	{"label": "Original", "rgb": [0.22, 0.55, 0.85], "strength": 0.0},
	{"label": "Azul Gelo", "rgb": [0.24, 0.68, 0.98], "strength": 0.85},
	{"label": "Verde Esmeralda", "rgb": [0.18, 0.76, 0.42], "strength": 0.85},
	{"label": "Âmbar Dourado", "rgb": [0.92, 0.62, 0.18], "strength": 0.85},
	{"label": "Avelã", "rgb": [0.52, 0.34, 0.16], "strength": 0.80},
	{"label": "Carmesim", "rgb": [0.88, 0.18, 0.22], "strength": 0.85},
]

const EXPRESSION_PRESETS := {
	"neutral": {},
	"focused": {"browDownLeft": 0.55, "browDownRight": 0.55, "eyeSquintLeft": 0.35, "eyeSquintRight": 0.35},
	"smile": {"mouthSmileLeft": 0.75, "mouthSmileRight": 0.75, "eyeSquintLeft": 0.25, "eyeSquintRight": 0.25},
	"fierce": {"browDownLeft": 0.85, "browDownRight": 0.85, "jawOpen": 0.25, "eyeSquintLeft": 0.45, "eyeSquintRight": 0.45},
	"surprised": {"browInnerUp": 0.85, "jawOpen": 0.55},
}

static var _custom_path: String = ""
static var _cache: Dictionary = {}
static var _loaded: bool = false


static func set_path_for_test(path: String) -> void:
	_custom_path = path
	_loaded = false
	_cache.clear()


static func get_profile_path() -> String:
	return _custom_path if not _custom_path.is_empty() else DEFAULT_PATH


static func get_default_profile() -> Dictionary:
	return {
		"schema_version": 1,
		"preset_name": "default",
		"studio_lighting": "studio",
		"skin_tint": [1.0, 1.0, 1.0],
		"skin_exposure": 1.0,
		"sss_strength": 0.32,
		"skin_smoothness": 1.8,
		"skin_falloff": 1.05,
		"skin_roughness": 0.62,
		"skin_specular": 0.42,
		"skin_normal_strength": 1.0,
		"skin_ao_strength": 0.55,
		"double_specularity": true,
		"tinted_shadow_penumbra": true,
		"hair_color": [0.85, 0.30, 0.10],
		"hair_tint_strength": 0.0,
		"hair_root_darkening": 0.35,
		"hair_roughness": 0.55,
		"hair_specular": 0.32,
		"eye_iris_color": [0.22, 0.55, 0.85],
		"eye_tint_strength": 0.0,
		"eye_sclera_brightness": 0.96,
		"eye_limbal_amount": 0.35,
		"eye_lid_shadow": 0.25,
		"eye_clearcoat": 0.90,
		"spring_preset": "natural",
		"arkit_overrides": {},
	}


static func get_presets() -> Dictionary:
	var def := get_default_profile()
	var beauty := def.duplicate(true)
	beauty.merge({"preset_name": "beauty", "studio_lighting": "beauty", "sss_strength": 0.38, "skin_smoothness": 2.4, "skin_roughness": 0.56, "skin_specular": 0.48, "eye_clearcoat": 1.0, "eye_limbal_amount": 0.48}, true)
	var golden := def.duplicate(true)
	golden.merge({"preset_name": "golden_hour", "studio_lighting": "golden_hour", "skin_tint": [0.98, 0.90, 0.80], "sss_strength": 0.44, "skin_roughness": 0.52, "skin_specular": 0.52}, true)
	var cyber := def.duplicate(true)
	cyber.merge({"preset_name": "cyberpunk", "studio_lighting": "cyberpunk", "hair_color": [0.12, 0.78, 0.96], "hair_tint_strength": 0.88, "eye_iris_color": [0.20, 0.88, 0.96], "eye_tint_strength": 0.80, "skin_specular": 0.58, "double_specularity": true}, true)
	var noir := def.duplicate(true)
	noir.merge({"preset_name": "noir", "studio_lighting": "noir", "hair_color": [0.10, 0.10, 0.12], "hair_tint_strength": 0.90, "sss_strength": 0.22, "skin_roughness": 0.68, "skin_ao_strength": 0.85}, true)
	return {"default": def, "beauty": beauty, "golden_hour": golden, "cyberpunk": cyber, "noir": noir}


static func sanitize_profile(raw: Dictionary) -> Dictionary:
	var out := get_default_profile()
	for k in out.keys():
		if raw.has(k):
			out[k] = raw[k]
	out["skin_tint"] = _clamp_rgb(out["skin_tint"], [1.0, 1.0, 1.0])
	out["hair_color"] = _clamp_rgb(out["hair_color"], [0.85, 0.30, 0.10])
	out["eye_iris_color"] = _clamp_rgb(out["eye_iris_color"], [0.22, 0.55, 0.85])
	out["skin_exposure"] = clampf(float(out["skin_exposure"]), 0.5, 1.6)
	out["sss_strength"] = clampf(float(out["sss_strength"]), 0.0, 1.0)
	out["skin_smoothness"] = clampf(float(out["skin_smoothness"]), 0.0, 6.0)
	out["skin_falloff"] = clampf(float(out["skin_falloff"]), 0.7, 2.0)
	out["skin_roughness"] = clampf(float(out["skin_roughness"]), 0.05, 1.0)
	out["skin_specular"] = clampf(float(out["skin_specular"]), 0.0, 1.0)
	out["skin_normal_strength"] = clampf(float(out["skin_normal_strength"]), 0.0, 3.0)
	out["skin_ao_strength"] = clampf(float(out["skin_ao_strength"]), 0.0, 2.0)
	out["double_specularity"] = bool(out["double_specularity"])
	out["tinted_shadow_penumbra"] = bool(out["tinted_shadow_penumbra"])
	out["hair_tint_strength"] = clampf(float(out["hair_tint_strength"]), 0.0, 1.0)
	out["hair_root_darkening"] = clampf(float(out["hair_root_darkening"]), 0.0, 1.0)
	out["hair_roughness"] = clampf(float(out["hair_roughness"]), 0.1, 1.0)
	out["hair_specular"] = clampf(float(out["hair_specular"]), 0.0, 1.0)
	out["eye_tint_strength"] = clampf(float(out["eye_tint_strength"]), 0.0, 1.0)
	out["eye_sclera_brightness"] = clampf(float(out["eye_sclera_brightness"]), 0.6, 1.25)
	out["eye_limbal_amount"] = clampf(float(out["eye_limbal_amount"]), 0.0, 1.0)
	out["eye_lid_shadow"] = clampf(float(out["eye_lid_shadow"]), 0.0, 1.0)
	out["eye_clearcoat"] = clampf(float(out["eye_clearcoat"]), 0.0, 1.0)
	if not (str(out["spring_preset"]) in VALID_SPRINGS):
		out["spring_preset"] = "natural"
	if not (str(out["studio_lighting"]) in VALID_STUDIOS):
		out["studio_lighting"] = "studio"
	var clean_ak := {}
	if out["arkit_overrides"] is Dictionary:
		for ak_key in (out["arkit_overrides"] as Dictionary).keys():
			clean_ak[str(ak_key)] = clampf(float((out["arkit_overrides"] as Dictionary)[ak_key]), 0.0, 1.0)
	out["arkit_overrides"] = clean_ak
	return out


static func load_profile() -> Dictionary:
	if _loaded and not _cache.is_empty():
		return _cache.duplicate(true)
	var p := get_profile_path()
	if FileAccess.file_exists(p):
		var txt := FileAccess.get_file_as_string(p)
		var parsed: Variant = JSON.parse_string(txt)
		if parsed is Dictionary:
			_cache = sanitize_profile(parsed as Dictionary)
			_loaded = true
			return _cache.duplicate(true)
	_cache = get_default_profile()
	_loaded = true
	return _cache.duplicate(true)


static func save_profile(profile: Dictionary) -> int:
	_cache = sanitize_profile(profile)
	_loaded = true
	var fa := FileAccess.open(get_profile_path(), FileAccess.WRITE)
	if fa == null:
		return FileAccess.get_open_error()
	fa.store_string(JSON.stringify(_cache, "\t"))
	fa.close()
	return OK


static func reset_to_defaults(save_now: bool = true) -> Dictionary:
	_cache = get_default_profile()
	_loaded = true
	if save_now:
		save_profile(_cache)
	return _cache.duplicate(true)


static func rgb_to_color(arr: Variant, fallback: Color = Color.WHITE) -> Color:
	if arr is Array and (arr as Array).size() >= 3:
		var a := arr as Array
		return Color(clampf(float(a[0]), 0.0, 1.5), clampf(float(a[1]), 0.0, 1.5), clampf(float(a[2]), 0.0, 1.5), 1.0)
	return fallback


static func _clamp_rgb(val: Variant, fallback: Array) -> Array:
	if val is Array and (val as Array).size() >= 3:
		var a := val as Array
		return [clampf(float(a[0]), 0.0, 1.3), clampf(float(a[1]), 0.0, 1.3), clampf(float(a[2]), 0.0, 1.3)]
	return fallback.duplicate()
