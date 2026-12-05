class_name DotZUIBackdrop
extends RefCounted
## Dot-Z atmospheric midnight-navy/magenta-teal diamond-grid backdrop & holographic pedestal portal.

const ThemeRef := preload("res://scripts/game/dotz_ui_theme.gd")
const WidgetsRef := preload("res://scripts/game/dotz_ui_widgets.gd")

const SHADER_BACKDROP_PATH := "res://shaders/ui_dotz_backdrop.gdshader"

static var _backdrop_shader: Shader


static func _get_shader() -> Shader:
	if _backdrop_shader == null and ResourceLoader.exists(SHADER_BACKDROP_PATH):
		_backdrop_shader = ResourceLoader.load(SHADER_BACKDROP_PATH) as Shader
	return _backdrop_shader


static func apply_modal_backdrop(rect: ColorRect, danger_tint: bool = false) -> void:
	if rect == null:
		return
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.color = Color(0.02, 0.03, 0.09, 0.88)
	var sh := _get_shader()
	if sh == null:
		return
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("base_alpha", 0.88)
	mat.set_shader_parameter("grid_alpha", 0.075)
	if danger_tint:
		mat.set_shader_parameter("magenta_glow", Color(0.68, 0.06, 0.24, 1.0))
		mat.set_shader_parameter("teal_glow", Color(0.18, 0.05, 0.16, 1.0))
	rect.material = mat


static func build_menu_overlay(root: Control, has_bg_art: bool) -> void:
	if root == null:
		return
	var overlay := ColorRect.new()
	overlay.name = "DotZAtmosphere"
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := _get_shader()
	if sh != null:
		var mat := ShaderMaterial.new()
		mat.shader = sh
		mat.set_shader_parameter("base_alpha", 0.68 if has_bg_art else 1.0)
		mat.set_shader_parameter("grid_alpha", 0.085)
		overlay.material = mat
	else:
		overlay.color = Color(0.031, 0.043, 0.141, 0.68 if has_bg_art else 1.0)
	root.add_child(overlay)

	var dust := CPUParticles2D.new()
	dust.position = Vector2(640, 360)
	dust.amount = 48
	dust.lifetime = 6.5
	dust.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	dust.emission_rect_extents = Vector2(720, 400)
	dust.direction = Vector2(0.0, -1.0)
	dust.spread = 22.0
	dust.gravity = Vector2.ZERO
	dust.initial_velocity_min = 14.0
	dust.initial_velocity_max = 38.0
	dust.scale_amount_min = 1.4
	dust.scale_amount_max = 3.0
	dust.color = Color(0.0, 0.941, 1.0, 0.36)
	root.add_child(dust)


static func build_holo_pedestal(parent: Control, on_play: Callable) -> Control:
	var stage := Control.new()
	stage.name = "DotZHoloPedestal"
	stage.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	stage.offset_left = -210.0
	stage.offset_right = 210.0
	stage.offset_top = -340.0
	stage.offset_bottom = -64.0
	stage.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(stage)

	var ped := TextureRect.new()
	ped.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	ped.offset_top = -170.0
	ped.offset_bottom = 0.0
	ped.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ped.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ped.texture = ThemeRef.load_svg("res://assets/ui/dotz/pedestal_holo.svg")
	ped.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(ped)

	var portal := Button.new()
	portal.name = "HoloPlayPortal"
	portal.set_anchors_preset(Control.PRESET_CENTER)
	portal.offset_left = -74.0
	portal.offset_right = 74.0
	portal.offset_top = -94.0
	portal.offset_bottom = 54.0
	portal.focus_mode = Control.FOCUS_ALL
	var empty := ThemeRef.btn_style(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, 0)
	portal.add_theme_stylebox_override("normal", empty)
	portal.add_theme_stylebox_override("hover", ThemeRef.btn_style(ThemeRef.CYAN, Color(0.0, 0.94, 1.0, 0.14), 1, 0, 0))
	portal.add_theme_stylebox_override("focus", ThemeRef.btn_style(ThemeRef.CYAN, Color(0.0, 0.94, 1.0, 0.14), 1, 0, 0))
	if on_play.is_valid():
		portal.pressed.connect(on_play)
	stage.add_child(portal)

	var ring := TextureRect.new()
	ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ring.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ring.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ring.texture = ThemeRef.load_svg("res://assets/ui/dotz/ring_play_portal.svg")
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portal.add_child(ring)

	var lbl := Label.new()
	lbl.text = "JOGAR"
	lbl.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	lbl.offset_left = -60.0
	lbl.offset_right = 60.0
	lbl.offset_top = -48.0
	lbl.offset_bottom = -22.0
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ThemeRef.style_label(lbl, 13, ThemeRef.CYAN, true, 3)
	stage.add_child(lbl)
	return stage


static func build_operative_status_card(parent: Control) -> Label:
	var card := PanelContainer.new()
	card.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	card.offset_left = -396.0; card.offset_right = -36.0
	card.offset_top = 156.0; card.offset_bottom = -96.0
	WidgetsRef.attach_panel_fx(card, ThemeRef.CYAN, 4.0, 0.20)
	parent.add_child(card)

	var m := MarginContainer.new()
	for s in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		m.add_theme_constant_override(s, 18)
	card.add_child(m)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	m.add_child(v)

	var over := Label.new()
	over.text = "STATUS DA OPERATIVA // PRONTIDÃO"
	ThemeRef.style_label(over, 11, ThemeRef.CYAN, false, 2)
	v.add_child(over)

	var name_lbl := Label.new()
	name_lbl.text = "AGENTE ISABELA"
	ThemeRef.style_label(name_lbl, 22, ThemeRef.TEXT_MAIN, true, 3)
	v.add_child(name_lbl)

	var status_skin_lbl := Label.new()
	status_skin_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ThemeRef.style_label(status_skin_lbl, 13, ThemeRef.TEXT_MUTED, false, 2)
	v.add_child(status_skin_lbl)

	v.add_child(HSeparator.new())

	var wp_hdr := Label.new()
	wp_hdr.text = "ARSENAL TÁTICO (7 SLOTS)"
	ThemeRef.style_label(wp_hdr, 12, ThemeRef.CYAN, false, 2)
	v.add_child(wp_hdr)

	var wp_desc := Label.new()
	wp_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	wp_desc.text = "[1] Pistola • [2] Sniper 10× • [3] Escopeta\n[4] Foguetes • [5] Katana • [6] Laser • [7] SMG"
	ThemeRef.style_label(wp_desc, 13, ThemeRef.TEXT_MAIN, false, 2)
	v.add_child(wp_desc)

	var ammo_lbl := Label.new()
	ammo_lbl.text = "CARGA DE MUNIÇÃO // PRONTA"
	ThemeRef.style_label(ammo_lbl, 11, ThemeRef.CRIMSON.lightened(0.25), false, 2)
	v.add_child(ammo_lbl)
	v.add_child(WidgetsRef.make_segmented_bar(Vector2(0.0, 12.0), 100.0, ThemeRef.CRIMSON, 16))

	var badges := HBoxContainer.new()
	badges.add_theme_constant_override("separation", 8)
	v.add_child(badges)
	badges.add_child(WidgetsRef.make_pill_badge("TPS / FPS", ThemeRef.CYAN))
	badges.add_child(WidgetsRef.make_pill_badge("5 BIOMAS WFC", ThemeRef.AMBER))
	badges.add_child(WidgetsRef.make_pill_badge("4096m MUNDO", ThemeRef.LIME))
	return status_skin_lbl


static func build_howto_overlay(parent: Control, on_close: Callable) -> Dictionary:
	var panel_bg := ColorRect.new()
	apply_modal_backdrop(panel_bg)
	panel_bg.visible = false
	parent.add_child(panel_bg)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel_bg.add_child(center)

	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(700.0, 410.0)
	WidgetsRef.attach_panel_fx(p, ThemeRef.CYAN, 6.0)
	center.add_child(p)

	var m := MarginContainer.new()
	for s in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		m.add_theme_constant_override(s, 26)
	p.add_child(m)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	m.add_child(v)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 12)
	v.add_child(hdr)
	hdr.add_child(WidgetsRef.make_hex_crest("res://assets/ui/dotz/hex_crest_cyan.svg", 42.0))
	var t := Label.new()
	t.text = "GUIA TÁTICO DE COMBATE"
	ThemeRef.style_label(t, 22, ThemeRef.CYAN, true, 3)
	hdr.add_child(t)

	var body := Label.new()
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.text = (
		"• MOVIMENTO: [WASD / Analógico Esq]  •  CORRER: [Shift / L3]  •  DASH (Iframes): [Q / B]\n"
		+ "• COMBATE: [LMB / RT] Atirar  •  [RMB / LT] Mira Precisa  •  [R / X] Recarregar / Ventilar Laser\n"
		+ "• ARSENAL (1–7 / RB-LB): Pistola, Sniper 10×, Escopeta, Lança-Foguetes, Katana, Laser e SMG.\n"
		+ "• CÂMERA: [V / Y] Alterna 3ª Pessoa ↔ 1ª Pessoa  •  [H / R3] Modo Doom  •  [MMB] Câmera Livre.\n"
		+ "• DICA: Use barris de plasma para explosões em cadeia e colete capacetes para +30% de escudo!"
	)
	ThemeRef.style_label(body, 15, ThemeRef.TEXT_MAIN, false, 2)
	v.add_child(body)

	var close_btn := WidgetsRef.make_action_button("VOLTAR [ESC / B]", "cyan", Vector2(220.0, 42.0))
	if on_close.is_valid():
		close_btn.pressed.connect(on_close)
	v.add_child(close_btn)
	return {"panel": panel_bg, "close_btn": close_btn}
