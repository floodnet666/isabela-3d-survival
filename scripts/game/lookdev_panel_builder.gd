class_name LookDevPanelBuilder
extends RefCounted
## Builds Dot-Z styled Look-Dev UI tabs (Skin SSS, Hair & Eyes, ARKit Expressions & Physics) synced to a profile dict.

const StoreRef := preload("res://scripts/game/lookdev_profile_store.gd")
const ThemeRef := preload("res://scripts/game/dotz_ui_theme.gd")


static func build_skin_tab(profile: Dictionary, on_change: Callable, on_preset: Callable) -> ScrollContainer:
	var sc := _make_scroll("Pele (SSS)")
	var v := sc.get_child(0) as VBoxContainer

	_add_hdr(v, "PRESETS LOOK-DEV (METAHUMAN STUDIO)")
	var prow := HFlowContainer.new()
	prow.add_theme_constant_override("h_separation", 8)
	v.add_child(prow)
	var presets := StoreRef.get_presets()
	for pid in ["default", "beauty", "golden_hour", "cyberpunk", "noir"]:
		var b := Button.new()
		b.text = str(pid).replace("_", " ").capitalize()
		b.pressed.connect(func() -> void: on_preset.call(presets[pid].duplicate(true)))
		prow.add_child(b)

	_add_hdr(v, "TOM DE PELE & EXPOSIÇÃO")
	var srow := HFlowContainer.new()
	srow.add_theme_constant_override("h_separation", 6)
	v.add_child(srow)
	for sw in StoreRef.SKIN_SWATCHES:
		var sb := _make_swatch_btn(str(sw["label"]), StoreRef.rgb_to_color(sw["rgb"]))
		sb.pressed.connect(func() -> void:
			profile["skin_tint"] = (sw["rgb"] as Array).duplicate(); on_change.call()
		)
		srow.add_child(sb)
	_add_color_row(v, "Tom Personalizado", StoreRef.rgb_to_color(profile.get("skin_tint")), func(c: Color) -> void:
		profile["skin_tint"] = [c.r, c.g, c.b]; on_change.call()
	)
	_add_slider(v, "Exposição da Pele", 0.6, 1.4, 0.02, float(profile.get("skin_exposure", 1.0)), func(val: float) -> void:
		profile["skin_exposure"] = val; on_change.call()
	)

	_add_hdr(v, "SUBSURFACE SCATTERING & SUPERFÍCIE (MIT)")
	_add_slider(v, "SSS Strength", 0.0, 1.0, 0.02, float(profile.get("sss_strength", 0.32)), func(val: float) -> void:
		profile["sss_strength"] = val; on_change.call()
	)
	_add_slider(v, "Suavidade Pele (Blur)", 0.0, 5.0, 0.1, float(profile.get("skin_smoothness", 1.8)), func(val: float) -> void:
		profile["skin_smoothness"] = val; on_change.call()
	)
	_add_slider(v, "Roughness", 0.15, 1.0, 0.02, float(profile.get("skin_roughness", 0.62)), func(val: float) -> void:
		profile["skin_roughness"] = val; on_change.call()
	)
	_add_slider(v, "Specular", 0.0, 1.0, 0.02, float(profile.get("skin_specular", 0.42)), func(val: float) -> void:
		profile["skin_specular"] = val; on_change.call()
	)
	_add_slider(v, "Força Normal Map", 0.0, 2.2, 0.05, float(profile.get("skin_normal_strength", 1.0)), func(val: float) -> void:
		profile["skin_normal_strength"] = val; on_change.call()
	)
	_add_slider(v, "Ambient Occlusion", 0.0, 1.6, 0.05, float(profile.get("skin_ao_strength", 0.55)), func(val: float) -> void:
		profile["skin_ao_strength"] = val; on_change.call()
	)
	_add_check(v, "Double Specularity (Brilho de Pele Realista)", bool(profile.get("double_specularity", true)), func(on: bool) -> void:
		profile["double_specularity"] = on; on_change.call()
	)
	_add_check(v, "Tinted Shadow Penumbra (Sombra Quente SSS)", bool(profile.get("tinted_shadow_penumbra", true)), func(on: bool) -> void:
		profile["tinted_shadow_penumbra"] = on; on_change.call()
	)
	return sc


static func build_hair_eye_tab(profile: Dictionary, on_change: Callable) -> ScrollContainer:
	var sc := _make_scroll("Cabelo & Olhos")
	var v := sc.get_child(0) as VBoxContainer

	_add_hdr(v, "CABELO (LOOK-DEV SHADER)")
	var hrow := HFlowContainer.new()
	hrow.add_theme_constant_override("h_separation", 6)
	v.add_child(hrow)
	for sw in StoreRef.HAIR_SWATCHES:
		var hb := _make_swatch_btn(str(sw["label"]), StoreRef.rgb_to_color(sw["rgb"]))
		hb.pressed.connect(func() -> void:
			profile["hair_color"] = (sw["rgb"] as Array).duplicate()
			profile["hair_tint_strength"] = float(sw["strength"]); on_change.call()
		)
		hrow.add_child(hb)
	_add_color_row(v, "Cor do Cabelo", StoreRef.rgb_to_color(profile.get("hair_color")), func(c: Color) -> void:
		profile["hair_color"] = [c.r, c.g, c.b]
		if float(profile.get("hair_tint_strength", 0.0)) < 0.05: profile["hair_tint_strength"] = 0.85
		on_change.call()
	)
	_add_slider(v, "Intensidade da Cor", 0.0, 1.0, 0.02, float(profile.get("hair_tint_strength", 0.0)), func(val: float) -> void:
		profile["hair_tint_strength"] = val; on_change.call()
	)
	_add_slider(v, "Escurecer Raiz", 0.0, 0.85, 0.02, float(profile.get("hair_root_darkening", 0.35)), func(val: float) -> void:
		profile["hair_root_darkening"] = val; on_change.call()
	)
	_add_slider(v, "Roughness Cabelo", 0.15, 1.0, 0.02, float(profile.get("hair_roughness", 0.55)), func(val: float) -> void:
		profile["hair_roughness"] = val; on_change.call()
	)
	_add_slider(v, "Specular Cabelo", 0.0, 1.0, 0.02, float(profile.get("hair_specular", 0.32)), func(val: float) -> void:
		profile["hair_specular"] = val; on_change.call()
	)

	_add_hdr(v, "OLHOS (ÍRIS & CLEARCOAT)")
	var erow := HFlowContainer.new()
	erow.add_theme_constant_override("h_separation", 6)
	v.add_child(erow)
	for sw in StoreRef.EYE_SWATCHES:
		var eb := _make_swatch_btn(str(sw["label"]), StoreRef.rgb_to_color(sw["rgb"]))
		eb.pressed.connect(func() -> void:
			profile["eye_iris_color"] = (sw["rgb"] as Array).duplicate()
			profile["eye_tint_strength"] = float(sw["strength"]); on_change.call()
		)
		erow.add_child(eb)
	_add_color_row(v, "Cor da Íris", StoreRef.rgb_to_color(profile.get("eye_iris_color")), func(c: Color) -> void:
		profile["eye_iris_color"] = [c.r, c.g, c.b]
		if float(profile.get("eye_tint_strength", 0.0)) < 0.05: profile["eye_tint_strength"] = 0.80
		on_change.call()
	)
	_add_slider(v, "Intensidade Íris", 0.0, 1.0, 0.02, float(profile.get("eye_tint_strength", 0.0)), func(val: float) -> void:
		profile["eye_tint_strength"] = val; on_change.call()
	)
	_add_slider(v, "Brilho Úmido (Clearcoat)", 0.0, 1.0, 0.02, float(profile.get("eye_clearcoat", 0.90)), func(val: float) -> void:
		profile["eye_clearcoat"] = val; on_change.call()
	)
	_add_slider(v, "Anel Limbal", 0.0, 1.0, 0.02, float(profile.get("eye_limbal_amount", 0.35)), func(val: float) -> void:
		profile["eye_limbal_amount"] = val; on_change.call()
	)
	_add_slider(v, "Sombra da Pálpebra", 0.0, 1.0, 0.02, float(profile.get("eye_lid_shadow", 0.25)), func(val: float) -> void:
		profile["eye_lid_shadow"] = val; on_change.call()
	)
	return sc


static func build_arkit_physics_tab(profile: Dictionary, on_change: Callable, on_rebuild: Callable) -> ScrollContainer:
	var sc := _make_scroll("ARKit & Física")
	var v := sc.get_child(0) as VBoxContainer

	_add_hdr(v, "ILUMINAÇÃO DO ESTÚDIO & FÍSICA CORPORAL")
	var lrow := HBoxContainer.new(); v.add_child(lrow)
	var llbl := Label.new(); llbl.text = "Luz do Estúdio: "; lrow.add_child(llbl)
	var lopt := OptionButton.new()
	for i in range(StoreRef.VALID_STUDIOS.size()):
		var st := str(StoreRef.VALID_STUDIOS[i])
		lopt.add_item(st.replace("_", " ").capitalize(), i)
		if st == str(profile.get("studio_lighting", "studio")): lopt.selected = i
	lopt.item_selected.connect(func(idx: int) -> void:
		profile["studio_lighting"] = StoreRef.VALID_STUDIOS[idx]; on_change.call()
	)
	lrow.add_child(lopt)

	var sprow := HBoxContainer.new(); v.add_child(sprow)
	var splbl := Label.new(); splbl.text = "Física Corporal (SpringBones): "; sprow.add_child(splbl)
	var spopt := OptionButton.new()
	var sp_labels := ["Desligada (Off)", "Sutil (Subtle)", "Natural"]
	for i in range(StoreRef.VALID_SPRINGS.size()):
		spopt.add_item(sp_labels[i], i)
		if StoreRef.VALID_SPRINGS[i] == str(profile.get("spring_preset", "natural")): spopt.selected = i
	spopt.item_selected.connect(func(idx: int) -> void:
		profile["spring_preset"] = StoreRef.VALID_SPRINGS[idx]; on_change.call()
	)
	sprow.add_child(spopt)

	_add_hdr(v, "EXPRESSÃO FACIAL (52 ARKIT BLENDSHAPES)")
	var erow := HFlowContainer.new(); erow.add_theme_constant_override("h_separation", 8); v.add_child(erow)
	for ename in ["neutral", "focused", "smile", "fierce", "surprised"]:
		var b := Button.new(); b.text = str(ename).capitalize()
		b.pressed.connect(func() -> void:
			profile["arkit_overrides"] = (StoreRef.EXPRESSION_PRESETS[ename] as Dictionary).duplicate(true)
			on_change.call(); on_rebuild.call()
		)
		erow.add_child(b)

	var ak: Dictionary = profile.get("arkit_overrides", {})
	for item in StoreRef.EDITABLE_ARKIT:
		var bname := str(item["name"])
		_add_slider(v, str(item["label"]), 0.0, 1.0, 0.02, float(ak.get(bname, 0.0)), func(val: float) -> void:
			var cur: Dictionary = profile.get("arkit_overrides", {})
			cur[bname] = val; profile["arkit_overrides"] = cur; on_change.call()
		)
	return sc


static func _make_scroll(tab_title: String) -> ScrollContainer:
	var sc := ScrollContainer.new()
	sc.name = tab_title
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL; sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL; v.add_theme_constant_override("separation", 8)
	sc.add_child(v)
	return sc


static func _add_hdr(parent: Control, txt: String) -> void:
	var l := Label.new(); l.text = txt
	ThemeRef.style_label(l, 12, ThemeRef.CYAN, true, 2)
	parent.add_child(l)


static func _make_swatch_btn(txt: String, col: Color) -> Button:
	var b := Button.new(); b.text = txt
	b.add_theme_font_size_override("font_size", 11)
	b.add_theme_color_override("font_color", ThemeRef.TEXT_MAIN)
	b.add_theme_stylebox_override("normal", ThemeRef.btn_style(col, col.darkened(0.45), 2, 10, 5))
	return b


static func _add_color_row(parent: Control, label: String, col: Color, cb: Callable) -> void:
	var row := HBoxContainer.new(); parent.add_child(row)
	var l := Label.new(); l.text = label; l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(l)
	var cp := ColorPickerButton.new(); cp.color = col; cp.edit_alpha = false; cp.custom_minimum_size = Vector2(72.0, 26.0)
	cp.color_changed.connect(cb); row.add_child(cp)


static func _add_slider(parent: Control, label: String, mn: float, mx: float, st: float, val: float, cb: Callable) -> void:
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 8); parent.add_child(row)
	var l := Label.new(); l.text = label; l.custom_minimum_size = Vector2(154.0, 0.0)
	ThemeRef.style_label(l, 12, ThemeRef.TEXT_MAIN, false, 2); row.add_child(l)
	var sl := HSlider.new(); sl.min_value = mn; sl.max_value = mx; sl.step = st; sl.value = clampf(val, mn, mx)
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var vl := Label.new(); vl.text = "%.2f" % sl.value; vl.custom_minimum_size = Vector2(44.0, 0.0)
	ThemeRef.style_label(vl, 12, ThemeRef.CYAN, true, 2)
	sl.value_changed.connect(func(nv: float) -> void: vl.text = "%.2f" % nv; cb.call(nv))
	row.add_child(sl); row.add_child(vl)


static func _add_check(parent: Control, label: String, pressed: bool, cb: Callable) -> void:
	var ck := CheckBox.new(); ck.text = "  " + label; ck.button_pressed = pressed
	ck.toggled.connect(cb); parent.add_child(ck)
