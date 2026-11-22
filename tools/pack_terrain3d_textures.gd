extends SceneTree

const PBR_DIR := "res://assets/textures/pbr_aaa"
const OUT_DIR := "res://assets/textures/terrain3d"
const PACKS := [
	{"id": "Ground054", "tag": "2K-JPG", "ao": true},
	{"id": "Rock061", "tag": "2K-JPG", "ao": true},
	{"id": "Rock064", "tag": "2K-JPG", "ao": true},
	{"id": "Snow014", "tag": "2K-JPG", "ao": true},
	{"id": "Ice003", "tag": "1K-JPG", "ao": false},
	{"id": "Lava004", "tag": "2K-JPG", "ao": false},
	{"id": "Bricks106A", "tag": "1K-JPG", "ao": true},
]

func _init() -> void:
	call_deferred("_run")

func _load_img(path: String, size_px: int = 1024) -> Image:
	var img := Image.new()
	var err := img.load(ProjectSettings.globalize_path(path))
	if err != OK or img.is_empty():
		return null
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	if img.get_width() != size_px or img.get_height() != size_px:
		img.resize(size_px, size_px, Image.INTERPOLATE_LANCZOS)
	return img

func _run() -> void:
	if not ClassDB.class_exists("Terrain3DUtil"):
		print("TERRAIN3D_UTIL_MISSING")
		quit(1)
		return
	var abs_out := ProjectSettings.globalize_path(OUT_DIR)
	DirAccess.make_dir_recursive_absolute(abs_out)

	for p in PACKS:
		var pid: String = str(p["id"])
		var tag: String = str(p["tag"])
		var base := "%s/%s/%s_%s" % [PBR_DIR, pid, pid, tag]
		var col := _load_img(base + "_Color.jpg")
		var disp := _load_img(base + "_Displacement.jpg")
		var nrm := _load_img(base + "_NormalGL.jpg")
		var rgh := _load_img(base + "_Roughness.jpg")
		var ao: Image = _load_img(base + "_AmbientOcclusion.jpg") if bool(p["ao"]) else null
		if col == null or disp == null or nrm == null or rgh == null:
			push_error("Missing maps for " + pid)
			quit(1)
			return
		var ah: Image = Terrain3DUtil.pack_image(col, disp, null, false, false, true, 0, 0)
		var nr: Image = Terrain3DUtil.pack_image(nrm, rgh, ao, false, false, false, 0, 0)
		ah.save_png(abs_out.path_join(pid + "_albedo_height.png"))
		nr.save_png(abs_out.path_join(pid + "_normal_rough.png"))
		print("PACKED_T3D=", pid)
	quit(0)
