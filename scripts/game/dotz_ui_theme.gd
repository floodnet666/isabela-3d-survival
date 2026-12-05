class_name DotZUITheme
extends RefCounted
## Centralized Dot-Z Tactical Sci-Fi Theme, color palette, cached fonts, and StyleBoxFlat flyweights.

const NAVY_BG := Color(0.031, 0.043, 0.141, 1.0)
const NAVY_PANEL := Color(0.031, 0.063, 0.141, 0.86)
const MAGENTA_GLOW := Color(0.431, 0.094, 0.349, 0.45)
const TEAL_GLOW := Color(0.047, 0.200, 0.345, 0.45)
const CYAN := Color(0.0, 0.941, 1.0, 1.0)
const CYAN_GLOW := Color(0.094, 0.847, 0.941, 0.28)
const CRIMSON := Color(1.0, 0.090, 0.333, 1.0)
const AMBER := Color(1.0, 0.541, 0.0, 1.0)
const LIME := Color(0.486, 1.0, 0.231, 1.0)
const SLATE := Color(0.361, 0.478, 0.600, 0.85)
const TEXT_MAIN := Color(0.95, 0.98, 1.0, 1.0)
const TEXT_MUTED := Color(0.541, 0.643, 0.745, 1.0)

const FONT_DISPLAY_PATH := "res://assets/ui/fonts/Orbitron-Bold.ttf"
const FONT_SUB_PATH := "res://assets/ui/fonts/Orbitron-SemiBold.ttf"
const FONT_BODY_PATH := "res://assets/ui/fonts/ChakraPetch-Medium.ttf"
const FONT_BOLD_PATH := "res://assets/ui/fonts/ChakraPetch-Bold.ttf"

static var _cached_theme: Theme
static var _cached_fonts: Dictionary = {}
static var _cached_styles: Dictionary = {}
static var _cached_tex: Dictionary = {}


static func _load_font(path: String) -> Font:
	if _cached_fonts.has(path):
		return _cached_fonts[path] as Font
	var f: Font = ResourceLoader.load(path) as Font if ResourceLoader.exists(path) else ThemeDB.fallback_font
	if f == null:
		f = ThemeDB.fallback_font
	_cached_fonts[path] = f
	return f


static func load_svg(path: String) -> Texture2D:
	if _cached_tex.has(path):
		return _cached_tex[path] as Texture2D
	var t: Texture2D = ResourceLoader.load(path) as Texture2D if ResourceLoader.exists(path) else null
	_cached_tex[path] = t
	return t


static func font_display() -> Font:
	return _load_font(FONT_DISPLAY_PATH)


static func font_subdisplay() -> Font:
	return _load_font(FONT_SUB_PATH)


static func font_body() -> Font:
	return _load_font(FONT_BODY_PATH)


static func font_bold() -> Font:
	return _load_font(FONT_BOLD_PATH)


static func panel_style(accent: Color = CYAN, bg: Color = NAVY_PANEL, border_w: int = 1, margin: int = 0) -> StyleBoxFlat:
	var key := "panel_%s_%s_%d_%d" % [accent.to_html(), bg.to_html(), border_w, margin]
	if _cached_styles.has(key):
		return _cached_styles[key] as StyleBoxFlat
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = accent
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(4)
	if margin > 0:
		sb.set_content_margin_all(margin)
	_cached_styles[key] = sb
	return sb


static func btn_style(accent: Color, bg: Color, border_w: int = 1, pad_h: int = 14, pad_v: int = 8) -> StyleBoxFlat:
	var key := "btn_%s_%s_%d_%d_%d" % [accent.to_html(), bg.to_html(), border_w, pad_h, pad_v]
	if _cached_styles.has(key):
		return _cached_styles[key] as StyleBoxFlat
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = accent
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	_cached_styles[key] = sb
	return sb


static func badge_style(accent: Color = CYAN) -> StyleBoxFlat:
	var key := "badge_%s" % accent.to_html()
	if _cached_styles.has(key):
		return _cached_styles[key] as StyleBoxFlat
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(accent.r * 0.14 + 0.02, accent.g * 0.14 + 0.03, accent.b * 0.16 + 0.07, 0.88)
	sb.border_color = Color(accent.r, accent.g, accent.b, 0.78)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	_cached_styles[key] = sb
	return sb


static func _make_tab_style(selected: bool) -> StyleBoxFlat:
	var key := "tab_sel" if selected else "tab_idle"
	if _cached_styles.has(key):
		return _cached_styles[key] as StyleBoxFlat
	var sb := StyleBoxFlat.new()
	if selected:
		sb.bg_color = Color(0.04, 0.22, 0.34, 0.94)
		sb.border_color = CYAN
		sb.border_width_top = 3
		sb.border_width_left = 1
		sb.border_width_right = 1
		sb.border_width_bottom = 0
		sb.content_margin_top = 8
	else:
		sb.bg_color = Color(0.04, 0.07, 0.16, 0.78)
		sb.border_color = Color(SLATE.r, SLATE.g, SLATE.b, 0.45)
		sb.set_border_width_all(1)
		sb.content_margin_top = 6
	sb.corner_radius_top_left = 8
	sb.corner_radius_top_right = 8
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_bottom = 6
	_cached_styles[key] = sb
	return sb


static func get_theme() -> Theme:
	if _cached_theme != null:
		return _cached_theme
	var th := Theme.new()
	th.default_font = font_body()
	th.default_font_size = 15
	th.set_color("font_color", "Label", TEXT_MAIN)

	# Buttons
	th.set_font("font", "Button", font_bold())
	th.set_font_size("font_size", "Button", 14)
	th.set_color("font_color", "Button", TEXT_MAIN)
	th.set_color("font_hover_color", "Button", Color(0.86, 0.99, 1.0))
	th.set_color("font_focus_color", "Button", Color(0.86, 0.99, 1.0))
	th.set_color("font_disabled_color", "Button", Color(0.55, 0.62, 0.72, 0.65))
	th.set_stylebox("normal", "Button", btn_style(Color(CYAN.r, CYAN.g, CYAN.b, 0.62), Color(0.04, 0.09, 0.20, 0.88), 1))
	th.set_stylebox("hover", "Button", btn_style(CYAN, Color(0.06, 0.22, 0.36, 0.96), 2))
	th.set_stylebox("focus", "Button", btn_style(CYAN, Color(0.06, 0.22, 0.36, 0.96), 2))
	th.set_stylebox("pressed", "Button", btn_style(Color.WHITE, Color(0.08, 0.32, 0.48, 0.98), 2))
	th.set_stylebox("disabled", "Button", btn_style(Color(CRIMSON.r, CRIMSON.g, CRIMSON.b, 0.45), Color(0.08, 0.04, 0.09, 0.72), 1))

	# Panels & Tabs
	th.set_stylebox("panel", "PanelContainer", panel_style(Color(CYAN.r, CYAN.g, CYAN.b, 0.78)))
	th.set_font("font", "TabContainer", font_bold())
	th.set_font_size("font_size", "TabContainer", 14)
	th.set_color("font_selected_color", "TabContainer", CYAN)
	th.set_color("font_unselected_color", "TabContainer", TEXT_MUTED)
	th.set_stylebox("tab_selected", "TabContainer", _make_tab_style(true))
	th.set_stylebox("tab_hovered", "TabContainer", _make_tab_style(true))
	th.set_stylebox("tab_unselected", "TabContainer", _make_tab_style(false))
	th.set_stylebox("panel", "TabContainer", panel_style(Color(CYAN.r, CYAN.g, CYAN.b, 0.68), Color(0.03, 0.06, 0.14, 0.76), 1, 14))

	# Sliders & Toggles
	var thumb := load_svg("res://assets/ui/dotz/slider_thumb_cyan.svg")
	if thumb != null:
		th.set_icon("grabber", "HSlider", thumb)
		th.set_icon("grabber_highlight", "HSlider", thumb)
	th.set_stylebox("slider", "HSlider", btn_style(Color(SLATE.r, SLATE.g, SLATE.b, 0.6), Color(0.04, 0.08, 0.16, 0.95), 1, 0, 3))
	th.set_stylebox("grabber_area", "HSlider", btn_style(CYAN, Color(0.0, 0.85, 0.98, 0.92), 1, 0, 3))
	th.set_stylebox("grabber_area_highlight", "HSlider", btn_style(Color.WHITE, CYAN, 1, 0, 3))

	var t_on := load_svg("res://assets/ui/dotz/toggle_on.svg")
	var t_off := load_svg("res://assets/ui/dotz/toggle_off.svg")
	if t_on != null and t_off != null:
		th.set_icon("checked", "CheckBox", t_on)
		th.set_icon("unchecked", "CheckBox", t_off)
	th.set_font("font", "CheckBox", font_body())
	th.set_color("font_color", "CheckBox", TEXT_MAIN)

	# Inputs, Lists, Separators
	var inp := btn_style(Color(CYAN.r, CYAN.g, CYAN.b, 0.65), Color(0.025, 0.05, 0.12, 0.94), 1, 10, 6)
	th.set_stylebox("normal", "LineEdit", inp)
	th.set_stylebox("focus", "LineEdit", btn_style(CYAN, Color(0.04, 0.10, 0.22, 0.98), 2, 10, 6))
	th.set_stylebox("panel", "ItemList", inp)
	th.set_stylebox("selected", "ItemList", btn_style(CYAN, Color(0.04, 0.24, 0.36, 0.90), 1, 8, 4))
	th.set_stylebox("separator", "HSeparator", btn_style(Color(CYAN.r, CYAN.g, CYAN.b, 0.38), Color(CYAN.r, CYAN.g, CYAN.b, 0.25), 1, 0, 0))
	_cached_theme = th
	return th


static func apply_theme(ctrl: Control) -> void:
	if ctrl != null:
		ctrl.theme = get_theme()


static func style_label(lbl: Label, size: int, col: Color = TEXT_MAIN, use_display: bool = false, outline_sz: int = 3) -> Label:
	lbl.add_theme_font_override("font", font_display() if use_display else font_bold())
	lbl.add_theme_font_size_override("font_size", size)
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_outline_color", Color(0.015, 0.02, 0.06, 0.92))
	lbl.add_theme_constant_override("outline_size", outline_sz)
	return lbl
