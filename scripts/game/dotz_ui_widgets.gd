class_name DotZUIWidgets
extends RefCounted
## Reusable Dot-Z Sci-Fi UI component builders (panels, ribbon buttons, segmented shader bars, hex crests, counters).

const ThemeRef := preload("res://scripts/game/dotz_ui_theme.gd")

const SHADER_PANEL_PATH := "res://shaders/ui_dotz_panel.gdshader"
const SHADER_BAR_PATH := "res://shaders/ui_dotz_bar.gdshader"

static var _panel_shader: Shader
static var _bar_shader: Shader


static func _get_panel_shader() -> Shader:
	if _panel_shader == null and ResourceLoader.exists(SHADER_PANEL_PATH):
		_panel_shader = ResourceLoader.load(SHADER_PANEL_PATH) as Shader
	return _panel_shader


static func _get_bar_shader() -> Shader:
	if _bar_shader == null and ResourceLoader.exists(SHADER_BAR_PATH):
		_bar_shader = ResourceLoader.load(SHADER_BAR_PATH) as Shader
	return _bar_shader


static func attach_panel_fx(panel: PanelContainer, accent: Color = ThemeRef.CYAN, hatch_w: float = 0.0, top_wash: float = 0.22) -> void:
	if panel == null:
		return
	var old_fx := panel.get_node_or_null("DotZPanelFX")
	if old_fx != null:
		old_fx.queue_free()
	var sh := _get_panel_shader()
	if sh == null:
		panel.add_theme_stylebox_override("panel", ThemeRef.panel_style(Color(accent.r, accent.g, accent.b, 0.85)))
		return
	panel.add_theme_stylebox_override("panel", ThemeRef.btn_style(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, 0))
	var fx := ColorRect.new()
	fx.name = "DotZPanelFX"
	fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx.show_behind_parent = true
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("accent_color", accent)
	mat.set_shader_parameter("hatch_width_px", hatch_w)
	mat.set_shader_parameter("top_wash_strength", top_wash)
	fx.material = mat
	panel.add_child(fx)


static func make_ribbon_button(txt: String, icon_path: String, primary: bool = false, danger: bool = false) -> Button:
	var accent := ThemeRef.CRIMSON if danger else ThemeRef.CYAN
	var b := Button.new()
	b.text = ""
	b.custom_minimum_size = Vector2(360.0, 56.0)
	b.focus_mode = Control.FOCUS_ALL

	var norm := ThemeRef.btn_style(Color(accent.r, accent.g, accent.b, 0.65 if primary else 0.30), Color(0.03, 0.09, 0.20, 0.84 if primary else 0.68), 1, 10, 4)
	var foc := ThemeRef.btn_style(accent, Color(0.05, 0.24, 0.38, 0.94) if not danger else Color(0.24, 0.05, 0.14, 0.94), 2, 10, 4)
	b.add_theme_stylebox_override("normal", norm)
	b.add_theme_stylebox_override("hover", foc)
	b.add_theme_stylebox_override("focus", foc)

	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 14)
	b.add_child(row)

	var ring_box := Control.new()
	ring_box.custom_minimum_size = Vector2(54.0, 54.0)
	ring_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(ring_box)

	var ring := TextureRect.new()
	ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ring.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ring.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ring.texture = ThemeRef.load_svg("res://assets/ui/dotz/ring_icon_crimson.svg" if danger else "res://assets/ui/dotz/ring_icon_cyan.svg")
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring_box.add_child(ring)

	var ico := TextureRect.new()
	ico.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	ico.offset_left = -13.0; ico.offset_top = -13.0; ico.offset_right = 13.0; ico.offset_bottom = 13.0
	ico.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ico.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ico.texture = ThemeRef.load_svg(icon_path)
	ico.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring_box.add_child(ico)

	var lbl := Label.new()
	lbl.text = txt
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ThemeRef.style_label(lbl, 16 if primary else 15, ThemeRef.TEXT_MAIN, true, 3)
	row.add_child(lbl)
	return b


static func make_action_button(txt: String, variant: String = "cyan", min_sz: Vector2 = Vector2(180.0, 40.0)) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = min_sz
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_font_override("font", ThemeRef.font_display())
	b.add_theme_font_size_override("font_size", 13)

	var accent := ThemeRef.CYAN
	var bg := Color(0.04, 0.16, 0.26, 0.90)
	if variant == "crimson":
		accent = ThemeRef.CRIMSON
		bg = Color(0.24, 0.05, 0.12, 0.92)
	elif variant == "amber":
		accent = ThemeRef.AMBER
		bg = Color(0.24, 0.13, 0.04, 0.92)
	elif variant == "secondary":
		accent = ThemeRef.SLATE
		bg = Color(0.05, 0.08, 0.16, 0.86)

	var norm := ThemeRef.btn_style(accent, bg, 1 if variant == "secondary" else 2)
	var foc := ThemeRef.btn_style(Color(accent.r, accent.g, accent.b, 1.0).lightened(0.25), bg.lightened(0.14), 2)
	b.add_theme_stylebox_override("normal", norm)
	b.add_theme_stylebox_override("hover", foc)
	b.add_theme_stylebox_override("focus", foc)
	return b


static func make_back_button(cb: Callable) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(44.0, 44.0)
	b.focus_mode = Control.FOCUS_ALL
	var empty_sb := ThemeRef.btn_style(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, 0)
	b.add_theme_stylebox_override("normal", empty_sb)
	b.add_theme_stylebox_override("hover", ThemeRef.btn_style(ThemeRef.CYAN, Color(0.04, 0.18, 0.28, 0.5), 1, 0, 0))
	b.add_theme_stylebox_override("focus", ThemeRef.btn_style(ThemeRef.CYAN, Color(0.04, 0.18, 0.28, 0.5), 1, 0, 0))
	var ico := TextureRect.new()
	ico.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ico.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ico.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ico.texture = ThemeRef.load_svg("res://assets/ui/dotz/ring_back_btn.svg")
	ico.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(ico)
	if cb.is_valid():
		b.pressed.connect(cb)
	return b


static func make_segmented_bar(min_sz: Vector2, max_v: float, fill_col: Color = ThemeRef.CRIMSON, segments: int = 16, init_v: float = -1.0) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.custom_minimum_size = min_sz
	bar.max_value = maxf(0.001, max_v)
	var start_v := max_v if init_v < 0.0 else clampf(init_v, 0.0, bar.max_value)
	bar.value = start_v
	bar.show_percentage = false
	var empty := ThemeRef.btn_style(Color(0, 0, 0, 0), Color(0.02, 0.04, 0.10, 0.35), 0, 0, 0)
	bar.add_theme_stylebox_override("background", empty)
	bar.add_theme_stylebox_override("fill", ThemeRef.btn_style(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, 0))

	var sh := _get_bar_shader()
	if sh != null:
		var fx := ColorRect.new()
		fx.name = "DotZBarFill"
		fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var mat := ShaderMaterial.new()
		mat.shader = sh
		mat.set_shader_parameter("fill_color", fill_col)
		mat.set_shader_parameter("glow_color", fill_col.lightened(0.45))
		mat.set_shader_parameter("segments", float(segments))
		mat.set_shader_parameter("fill_ratio", clampf(start_v / bar.max_value, 0.0, 1.0))
		fx.material = mat
		bar.add_child(fx)

		var sync := func(_val: float = 0.0) -> void:
			var r := clampf(bar.value / maxf(0.0001, bar.max_value), 0.0, 1.0)
			mat.set_shader_parameter("fill_ratio", r)
		bar.value_changed.connect(sync)
		bar.changed.connect(sync)
		bar.ready.connect(sync)
	return bar


static func set_bar_color(bar: ProgressBar, fill_col: Color) -> void:
	if bar == null:
		return
	var fx := bar.get_node_or_null("DotZBarFill") as ColorRect
	if fx != null and fx.material is ShaderMaterial:
		var mat := fx.material as ShaderMaterial
		mat.set_shader_parameter("fill_color", fill_col)
		mat.set_shader_parameter("glow_color", fill_col.lightened(0.45))


static func make_hex_crest(svg_path: String, size_px: float = 84.0) -> TextureRect:
	var tr := TextureRect.new()
	tr.custom_minimum_size = Vector2(size_px, size_px)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.texture = ThemeRef.load_svg(svg_path)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


static func make_hazard_divider(col: Color = ThemeRef.CRIMSON, height_px: float = 4.0) -> ColorRect:
	var r := ColorRect.new()
	r.custom_minimum_size = Vector2(0.0, height_px)
	r.color = Color(col.r, col.g, col.b, 0.72)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func make_pill_badge(txt: String, accent: Color = ThemeRef.CYAN) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", ThemeRef.badge_style(accent))
	var l := Label.new()
	l.text = txt
	ThemeRef.style_label(l, 12, accent.lightened(0.35), false, 2)
	p.add_child(l)
	return p


static func make_stat_counter(lbl_txt: String, val_txt: String, accent: Color = ThemeRef.CYAN) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", ThemeRef.badge_style(accent))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	p.add_child(h)
	var k := Label.new()
	k.text = lbl_txt
	ThemeRef.style_label(k, 11, ThemeRef.TEXT_MUTED, false, 2)
	h.add_child(k)
	var v := Label.new()
	v.text = val_txt
	ThemeRef.style_label(v, 13, accent.lightened(0.25), true, 2)
	h.add_child(v)
	return p
