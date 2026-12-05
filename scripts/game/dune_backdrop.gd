class_name DuneBackdrop
extends Control
## Dot-Z Sci-Fi Menu Backdrop: blends main_menu_bg.png with midnight-navy/magenta-teal diamond grid atmosphere.

const BackdropRef := preload("res://scripts/game/dotz_ui_backdrop.gd")

const BG_IMAGE_PATH := "res://assets/ui/main_menu_bg.png"


static func _load_backdrop_texture() -> Texture2D:
	if ResourceLoader.exists(BG_IMAGE_PATH):
		var res_tex := ResourceLoader.load(BG_IMAGE_PATH) as Texture2D
		if res_tex != null:
			return res_tex
	if FileAccess.file_exists(BG_IMAGE_PATH):
		var img := Image.load_from_file(BG_IMAGE_PATH)
		if img != null and not img.is_empty():
			return ImageTexture.create_from_image(img)
	return null


static func build_into(parent: Control) -> void:
	var root := Control.new()
	root.name = "DuneBackdrop"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(root)

	var bg_tex := _load_backdrop_texture()
	if bg_tex != null:
		var art := TextureRect.new()
		art.name = "BackdropImage"
		art.set_anchors_preset(Control.PRESET_FULL_RECT)
		art.texture = bg_tex
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(art)

	BackdropRef.build_menu_overlay(root, bg_tex != null)
