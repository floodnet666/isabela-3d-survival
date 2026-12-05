class_name MainMenuController
extends Control
## Dot-Z Tactical Sci-Fi Main Menu: ribbon navigation, holographic Play pedestal, operative status card, and modals.

const InputSetupRef := preload("res://scripts/game/input_setup.gd")
const SettingsManagerRef := preload("res://scripts/game/settings_manager.gd")
const SettingsModalRef := preload("res://scripts/game/settings_modal_ui.gd")
const AudioManagerRef := preload("res://scripts/game/audio_manager.gd")
const DuneBackdropRef := preload("res://scripts/game/dune_backdrop.gd")
const ThemeRef := preload("res://scripts/game/dotz_ui_theme.gd")
const WidgetsRef := preload("res://scripts/game/dotz_ui_widgets.gd")
const BackdropRef := preload("res://scripts/game/dotz_ui_backdrop.gd")

const ARENA_SCENE_PATH := "res://scenes/game/playable_arena.tscn"

var _play_btn: Button
var _explore_btn: Button
var _skin_btn: Button
var _settings_btn: Button
var _howto_btn: Button
var _quit_btn: Button
var _fullscreen_btn: Button
var _status_skin_lbl: Label
var _settings_modal: SettingsModalRef
var _skin_modal: ColorRect
var _explore_modal: ColorRect
var _howto_panel: ColorRect
var _howto_close_btn: Button
var _audio: AudioManagerRef
var _built: bool = false


func _ready() -> void:
	InputSetupRef.ensure_default_actions()
	SettingsManagerRef.ensure_loaded()
	SettingsManagerRef.apply_all(get_tree())
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_ensure_ui()
	_setup_audio()
	if _play_btn != null and is_inside_tree():
		_play_btn.grab_focus()


func ensure_built() -> void: _ensure_ui()
func get_explore_button() -> Button: return _explore_btn
func is_settings_open() -> bool: return _settings_modal != null and _settings_modal.visible
func is_howto_open() -> bool: return _howto_panel != null and _howto_panel.visible
func is_explore_modal_open() -> bool: return _explore_modal != null and _explore_modal.visible


func get_menu_buttons() -> Array[Button]:
	var arr: Array[Button] = []
	for b in [_play_btn, _settings_btn, _howto_btn, _quit_btn]:
		if b != null:
			arr.append(b)
	return arr


func _ensure_ui() -> void:
	if _built:
		return
	_built = true
	set_anchors_preset(Control.PRESET_FULL_RECT)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	ThemeRef.apply_theme(self)
	DuneBackdropRef.build_into(self)
	_build_top_header()
	_build_navigation_stack()
	BackdropRef.build_holo_pedestal(self, _on_play_pressed)
	_status_skin_lbl = BackdropRef.build_operative_status_card(self)
	_build_bottom_hint_bar()
	var hw := BackdropRef.build_howto_overlay(self, _on_submodal_closed)
	_howto_panel = hw["panel"] as ColorRect
	_howto_close_btn = hw["close_btn"] as Button

	_settings_modal = SettingsModalRef.new()
	_settings_modal.name = "SettingsModal"
	_settings_modal.closed.connect(_on_submodal_closed)
	add_child(_settings_modal)
	_skin_modal = preload("res://scripts/game/skin_selector_modal_ui.gd").new()
	_skin_modal.closed.connect(_on_submodal_closed)
	add_child(_skin_modal)
	_explore_modal = preload("res://scripts/game/explore_launch_modal_ui.gd").new()
	_explore_modal.name = "ExploreLaunchModal"
	_explore_modal.closed.connect(_on_submodal_closed)
	add_child(_explore_modal)
	_refresh_operative_status()


func _build_top_header() -> void:
	var hdr := HBoxContainer.new()
	hdr.set_anchors_preset(Control.PRESET_TOP_WIDE)
	hdr.offset_left = 48.0; hdr.offset_right = -36.0; hdr.offset_top = 26.0; hdr.offset_bottom = 122.0
	hdr.add_theme_constant_override("separation", 14)
	add_child(hdr)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", 2)
	hdr.add_child(title_box)

	var overline := Label.new()
	overline.text = "◆  ARENA DE SOBREVIVÊNCIA 3D  //  SISTEMA TÁTICO DOT-Z"
	ThemeRef.style_label(overline, 12, ThemeRef.CYAN, false, 2)
	title_box.add_child(overline)

	var title := Label.new()
	title.text = "I S A B E L A"
	ThemeRef.style_label(title, 48, ThemeRef.TEXT_MAIN, true, 6)
	title_box.add_child(title)

	var sub := Label.new()
	sub.text = "COSTA DO DESERTO  •  CERCO ORBITAL  •  PROJETO ISABELA 3D"
	ThemeRef.style_label(sub, 13, ThemeRef.TEXT_MUTED, false, 2)
	title_box.add_child(sub)

	var right_row := HBoxContainer.new()
	right_row.add_theme_constant_override("separation", 10)
	right_row.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	hdr.add_child(right_row)
	right_row.add_child(WidgetsRef.make_stat_counter("MODO", "SOBREVIVÊNCIA", ThemeRef.CYAN))
	right_row.add_child(WidgetsRef.make_stat_counter("ARSENAL", "7 SLOTS", ThemeRef.AMBER))

	_fullscreen_btn = WidgetsRef.make_action_button("TELA CHEIA [F11]", "cyan", Vector2(180.0, 38.0))
	_fullscreen_btn.name = "FullscreenToggleBtn"
	_fullscreen_btn.pressed.connect(toggle_fullscreen)
	right_row.add_child(_fullscreen_btn)
	_sync_fullscreen_label()


func _build_navigation_stack() -> void:
	var nav := VBoxContainer.new()
	nav.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	nav.offset_left = 48.0; nav.offset_right = 430.0
	nav.offset_top = 156.0; nav.offset_bottom = -80.0
	nav.add_theme_constant_override("separation", 12)
	add_child(nav)

	_play_btn = WidgetsRef.make_ribbon_button("INICIAR MISSÃO", "res://assets/ui/dotz/icon_play.svg", true)
	_play_btn.pressed.connect(_on_play_pressed)
	nav.add_child(_play_btn)

	_explore_btn = WidgetsRef.make_ribbon_button("MODO EXPLORAÇÃO", "res://assets/ui/dotz/icon_explore.svg", true)
	_explore_btn.pressed.connect(_on_explore_pressed)
	nav.add_child(_explore_btn)

	_skin_btn = WidgetsRef.make_ribbon_button("VISUAL & ARQUÉTIPOS", "res://assets/ui/dotz/icon_character.svg", false)
	_skin_btn.pressed.connect(func() -> void:
		if _skin_modal != null: _skin_modal.call("open")
	)
	nav.add_child(_skin_btn)

	_settings_btn = WidgetsRef.make_ribbon_button("CONFIGURAÇÕES", "res://assets/ui/dotz/icon_settings.svg", false)
	_settings_btn.pressed.connect(_on_settings_pressed)
	nav.add_child(_settings_btn)

	_howto_btn = WidgetsRef.make_ribbon_button("COMO JOGAR & CONTROLES", "res://assets/ui/dotz/icon_howto.svg", false)
	_howto_btn.pressed.connect(_on_howto_pressed)
	nav.add_child(_howto_btn)

	_quit_btn = WidgetsRef.make_ribbon_button("SAIR", "res://assets/ui/dotz/icon_quit.svg", false, true)
	_quit_btn.pressed.connect(_on_quit_pressed)
	nav.add_child(_quit_btn)


func _build_bottom_hint_bar() -> void:
	var bar := PanelContainer.new()
	bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_left = 48.0; bar.offset_right = -36.0
	bar.offset_top = -54.0; bar.offset_bottom = -16.0
	bar.add_theme_stylebox_override("panel", ThemeRef.panel_style(Color(ThemeRef.CYAN.r, ThemeRef.CYAN.g, ThemeRef.CYAN.b, 0.35), Color(0.02, 0.05, 0.12, 0.78), 1, 8))
	add_child(bar)
	var hint := Label.new()
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.text = "[W/S] ou [D-Pad] Navegar   •   [Enter / A] Confirmar   •   [F11] Tela Cheia   •   [V / Y] 3ª/1ª Pessoa"
	ThemeRef.style_label(hint, 13, ThemeRef.TEXT_MUTED, false, 2)
	bar.add_child(hint)


func _refresh_operative_status() -> void:
	if _status_skin_lbl == null:
		return
	var sk := SettingsManagerRef.get_selected_skin().to_upper().replace("_", " ")
	var hm := str(SettingsManagerRef.get_val("selected_helmet")).to_upper().replace("_", " ")
	_status_skin_lbl.text = "Traje Ativo: %s\nProteção Craniana: %s" % [sk, "SEM CAPACETE" if hm == "NONE" else hm]


func _sync_fullscreen_label() -> void:
	if _fullscreen_btn != null:
		_fullscreen_btn.text = "JANELA [F11]" if bool(SettingsManagerRef.get_val("fullscreen")) else "TELA CHEIA [F11]"


func toggle_fullscreen() -> void:
	SettingsManagerRef.set_val("fullscreen", not bool(SettingsManagerRef.get_val("fullscreen")), true)
	SettingsManagerRef.apply_video()
	_sync_fullscreen_label()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var k := event as InputEventKey
		if k.keycode == KEY_F11 or (k.keycode == KEY_ENTER and k.alt_pressed):
			toggle_fullscreen()
			get_viewport().set_input_as_handled()


func _setup_audio() -> void:
	_audio = AudioManagerRef.new()
	_audio.name = "AudioManager"
	add_child(_audio)
	SettingsManagerRef.apply_audio(get_tree())
	_audio.start_music()


func _on_play_pressed() -> void:
	if is_inside_tree():
		get_tree().paused = false
		get_tree().change_scene_to_file(ARENA_SCENE_PATH)

func _on_explore_pressed() -> void:
	if _explore_modal != null: _explore_modal.call("open")
func _on_settings_pressed() -> void:
	if _settings_modal != null: _settings_modal.open()
func _on_howto_pressed() -> void:
	if _howto_panel != null: _howto_panel.visible = true
	if _howto_panel != null and _howto_close_btn != null and is_inside_tree(): _howto_close_btn.grab_focus()
func _on_submodal_closed() -> void:
	if _howto_panel != null: _howto_panel.visible = false
	_sync_fullscreen_label()
	_refresh_operative_status()
	if _play_btn != null and is_inside_tree(): _play_btn.grab_focus()
func _on_quit_pressed() -> void:
	if is_inside_tree(): get_tree().quit()
