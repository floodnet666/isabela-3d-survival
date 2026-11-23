"""Extract and normalize Blade Runner 2049 kit primitives and 1K PBR textures for Explore Mode.

Run with Blender 5.3:
  blender.exe --factory-startup -b "C:\\Users\\thiag\\Documents\\Post apocalypse town blade-runner.blend" --python blend_sources/extract_blade_runner_kit.py
Does NOT modify or save the source .blend file.
"""

import math
import os
from pathlib import Path
import bpy
import bmesh
import mathutils

REPO_ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = REPO_ROOT / "assets" / "ENV_ExploreBR"
TEX_DIR = OUT_DIR / "textures"
SCRATCH_DIR = Path(r"C:\Users\thiag\.gemini\antigravity\brain\2582d9e1-7ccd-42a9-a738-e83ecd14d107\scratch")

TEX_MAP = {
    "br_earth_diff.jpg": ["aerial_ground_rock_diff"],
    "br_earth_nor.jpg": ["aerial_ground_rock_nor"],
    "br_earth_rough.jpg": ["aerial_ground_rock_rough"],
    "br_concrete_diff.jpg": ["rough_concrete_diff"],
    "br_concrete_nor.jpg": ["rough_concrete_nor"],
    "br_concrete_rough.jpg": ["rough_concrete_rough"],
    "br_brick_diff.jpg": ["concrete_brick_wall_001_Diffuse", "brick_wall_02_diff"],
    "br_brick_nor.jpg": ["concrete_brick_wall_001_GL_Nor", "brick_wall_02_nor"],
    "br_brick_rough.jpg": ["concrete_brick_wall_001_Rough", "brick_wall_02_rough"],
    "br_road_diff.jpg": ["gravel_road_diff", "gravel_embedded_concrete_diff"],
    "br_road_nor.jpg": ["gravel_road_nor", "gravel_embedded_concrete_nor"],
    "br_road_rough.jpg": ["gravel_road_rough", "gravel_embedded_concrete_rough"],
    "br_cliff_diff.jpg": ["aerial_rocks_04_diff"],
    "br_cliff_nor.jpg": ["aerial_rocks_04_nor"],
    "br_cliff_rough.jpg": ["aerial_rocks_04_rough"],
    "br_rust_diff.jpg": ["rust_coarse_01_diff"],
    "br_rust_nor.jpg": ["rust_coarse_01_nor"],
    "br_rust_rough.jpg": ["rust_coarse_01_rough"],
}

MAT_COLORS = {
    "MAT_BR_Concrete": (0.42, 0.33, 0.25, 1.0),
    "MAT_BR_Brick": (0.38, 0.26, 0.19, 1.0),
    "MAT_BR_DarkConcrete": (0.18, 0.14, 0.12, 1.0),
    "MAT_BR_Rust": (0.28, 0.14, 0.08, 1.0),
    "MAT_BR_Glass": (0.12, 0.15, 0.18, 1.0),
    "MAT_BR_Rock": (0.24, 0.15, 0.10, 1.0),
    "MAT_BR_Spinner": (0.14, 0.13, 0.12, 1.0),
    "MAT_BR_DeadWood": (0.16, 0.11, 0.08, 1.0),
    "MAT_BR_AccentAmber": (0.95, 0.52, 0.12, 1.0),
}


def get_or_make_mat(name: str) -> bpy.types.Material:
    mat = bpy.data.materials.get(name)
    if mat is None:
        mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    col = MAT_COLORS.get(name, (0.4, 0.3, 0.25, 1.0))
    bsdf.inputs["Base Color"].default_value = col
    bsdf.inputs["Roughness"].default_value = 0.22 if name == "MAT_BR_Glass" else (0.55 if name == "MAT_BR_Spinner" else 0.85)
    if name == "MAT_BR_AccentAmber":
        if "Emission Color" in bsdf.inputs:
            bsdf.inputs["Emission Color"].default_value = col
            bsdf.inputs["Emission Strength"].default_value = 2.4
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat


def find_packed_image(prefixes: list[str]) -> bpy.types.Image | None:
    for pref in prefixes:
        matches = [
            im for im in bpy.data.images
            if im.packed_file is not None and im.name.startswith(pref)
        ]
        if matches:
            matches.sort(key=lambda x: len(x.name))
            return matches[0]
    return None


def extract_textures() -> list[str]:
    TEX_DIR.mkdir(parents=True, exist_ok=True)
    saved: list[str] = []
    bpy.context.scene.render.image_settings.file_format = "JPEG"
    bpy.context.scene.render.image_settings.quality = 85
    for out_name, prefixes in TEX_MAP.items():
        src = find_packed_image(prefixes)
        if src is None:
            print(f"[TEX_WARN] missing source for {out_name} ({prefixes})")
            continue
        cp = src.copy()
        try:
            # Force pixel load into memory before scaling
            _ = len(cp.pixels)
            if cp.size[0] != 1024 or cp.size[1] != 1024:
                cp.scale(1024, 1024)
            out_path = TEX_DIR / out_name
            cp.filepath_raw = str(out_path)
            cp.file_format = "JPEG"
            cp.save()
            saved.append(out_name)
        finally:
            bpy.data.images.remove(cp, do_unlink=True)
    print(f"[TEX_DONE] extracted {len(saved)}/{len(TEX_MAP)} textures -> {TEX_DIR}")
    return saved


def eval_object_to_mesh(obj_name: str, mat_name: str) -> bpy.types.Object | None:
    src = bpy.data.objects.get(obj_name)
    if src is None:
        print(f"[OBJ_WARN] missing source object: {obj_name}")
        return None
    deps = bpy.context.evaluated_depsgraph_get()
    ev = src.evaluated_get(deps)
    mesh = bpy.data.meshes.new_from_object(ev, preserve_all_data_layers=False, depsgraph=deps)
    mesh.transform(src.matrix_world)
    mesh.materials.clear()
    mesh.materials.append(get_or_make_mat(mat_name))
    for poly in mesh.polygons:
        poly.material_index = 0
    new_obj = bpy.data.objects.new(f"tmp_{obj_name}", mesh)
    bpy.context.scene.collection.objects.link(new_obj)
    return new_obj


def eval_curve_to_mesh(obj_name: str, mat_name: str) -> bpy.types.Object | None:
    src = bpy.data.objects.get(obj_name)
    if src is None:
        return None
    cp = src.copy()
    cp.data = src.data.copy()
    bpy.context.scene.collection.objects.link(cp)
    bpy.ops.object.select_all(action="DESELECT")
    cp.select_set(True)
    bpy.context.view_layer.objects.active = cp
    bpy.ops.object.convert(target="MESH")
    cp.data.transform(src.matrix_world)
    cp.matrix_world = mathutils.Matrix.Identity(4)
    cp.data.materials.clear()
    cp.data.materials.append(get_or_make_mat(mat_name))
    for poly in cp.data.polygons:
        poly.material_index = 0
    return cp


def decimate_if_needed(obj: bpy.types.Object, max_tris: int) -> None:
    tris = sum(max(1, len(p.vertices) - 2) for p in obj.data.polygons)
    if tris <= max_tris or tris <= 12:
        return
    ratio = max(0.05, min(0.95, float(max_tris) / float(tris)))
    mod = obj.modifiers.new(name="Decim", type="DECIMATE")
    mod.ratio = ratio
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier=mod.name)


def join_objects(objs: list[bpy.types.Object], final_name: str) -> bpy.types.Object:
    valid = [o for o in objs if o is not None and o.type == "MESH" and len(o.data.vertices) > 0]
    if not valid:
        raise RuntimeError(f"No valid meshes to join for {final_name}")
    if len(valid) == 1:
        valid[0].name = final_name
        return valid[0]
    bpy.ops.object.select_all(action="DESELECT")
    for o in valid:
        o.select_set(True)
    bpy.context.view_layer.objects.active = valid[0]
    bpy.ops.object.join()
    res = bpy.context.view_layer.objects.active
    res.name = final_name
    return res


def mesh_bounds(obj: bpy.types.Object) -> tuple[mathutils.Vector, mathutils.Vector]:
    verts = obj.data.vertices
    xs = [v.co.x for v in verts]
    ys = [v.co.y for v in verts]
    zs = [v.co.z for v in verts]
    return mathutils.Vector((min(xs), min(ys), min(zs))), mathutils.Vector((max(xs), max(ys), max(zs)))


def normalize_and_ground(
    obj: bpy.types.Object,
    target_height: float | None = None,
    target_max_xy: float | None = None,
    add_plinth_depth: float = 0.0,
    plinth_mat: str = "MAT_BR_DarkConcrete",
) -> bpy.types.Object:
    bmin, bmax = mesh_bounds(obj)
    size = bmax - bmin
    cx = (bmin.x + bmax.x) * 0.5
    cy = (bmin.y + bmax.y) * 0.5
    scale = 1.0
    if target_height is not None and size.z > 0.001:
        scale = target_height / size.z
    elif target_max_xy is not None and max(size.x, size.y) > 0.001:
        scale = target_max_xy / max(size.x, size.y)

    bm = bmesh.new()
    bm.from_mesh(obj.data)
    for v in bm.verts:
        v.co.x = (v.co.x - cx) * scale
        v.co.y = (v.co.y - cy) * scale
        v.co.z = (v.co.z - bmin.z) * scale
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()

    if add_plinth_depth > 0.01:
        pmin, pmax = mesh_bounds(obj)
        px = max(1.0, (pmax.x - pmin.x) * 0.94)
        py = max(1.0, (pmax.y - pmin.y) * 0.94)
        plinth = make_box_mesh(
            "tmp_plinth",
            (px, py, add_plinth_depth + 0.35),
            (0.0, 0.0, (-add_plinth_depth + 0.35) * 0.5),
            plinth_mat,
        )
        obj = join_objects([obj, plinth], obj.name)

    obj.location = (0.0, 0.0, 0.0)
    obj.rotation_euler = (0.0, 0.0, 0.0)
    obj.scale = (1.0, 1.0, 1.0)
    return obj


def make_box_mesh(name: str, size: tuple[float, float, float], center: tuple[float, float, float], mat_name: str) -> bpy.types.Object:
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    sx, sy, sz = size
    cx, cy, cz = center
    for v in bm.verts:
        v.co.x = v.co.x * sx + cx
        v.co.y = v.co.y * sy + cy
        v.co.z = v.co.z * sz + cz
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(get_or_make_mat(mat_name))
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def make_cyl_mesh(name: str, r1: float, r2: float, depth: float, segs: int, center: tuple[float, float, float], mat_name: str, rot_euler=(0.0, 0.0, 0.0)) -> bpy.types.Object:
    mesh = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r1, radius2=r2, depth=depth)
    rot_m = mathutils.Euler(rot_euler).to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=rot_m, verts=bm.verts)
    cx, cy, cz = center
    for v in bm.verts:
        v.co += mathutils.Vector((cx, cy, cz))
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(get_or_make_mat(mat_name))
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def ensure_box_uv(obj: bpy.types.Object, uv_scale: float = 0.22) -> None:
    mesh = obj.data
    if not mesh.uv_layers:
        mesh.uv_layers.new(name="UVMap")
    uv_layer = mesh.uv_layers.active.data
    for poly in mesh.polygons:
        n = poly.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for li in poly.loop_indices:
            co = mesh.vertices[mesh.loops[li].vertex_index].co
            if az >= ax and az >= ay:
                uv_layer[li].uv = (co.x * uv_scale, co.y * uv_scale)
            elif ax >= ay:
                uv_layer[li].uv = (co.y * uv_scale, co.z * uv_scale)
            else:
                uv_layer[li].uv = (co.x * uv_scale, co.z * uv_scale)


def export_all_isolated(items: list[tuple[bpy.types.Object, str]]) -> list[dict]:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    keep_objs = {obj for obj, _ in items}
    keep_meshes = {obj.data for obj, _ in items}
    keep_mats = {mat for obj, _ in items for mat in obj.data.materials if mat is not None}

    for obj, _ in items:
        obj.parent = None
        obj.modifiers.clear()
        obj.constraints.clear()
        if obj.name not in bpy.context.scene.collection.objects:
            bpy.context.scene.collection.objects.link(obj)
        obj.hide_set(False)
        obj.hide_viewport = False
        obj.hide_render = False
        ensure_box_uv(obj)

    # Purge every unrelated object, collection, image, action, mesh, and material
    # so each exported GLB contains strictly its own normalized single-mesh primitive.
    for o in list(bpy.data.objects):
        if o not in keep_objs:
            bpy.data.objects.remove(o, do_unlink=True)
    for col in list(bpy.data.collections):
        bpy.data.collections.remove(col)
    for im in list(bpy.data.images):
        bpy.data.images.remove(im, do_unlink=True)
    for act in list(bpy.data.actions):
        bpy.data.actions.remove(act, do_unlink=True)
    for mat in list(bpy.data.materials):
        if mat not in keep_mats:
            bpy.data.materials.remove(mat, do_unlink=True)
    for me in list(bpy.data.meshes):
        if me not in keep_meshes:
            bpy.data.meshes.remove(me, do_unlink=True)
    bpy.ops.outliner.orphans_purge(do_local_ids=True, do_linked_ids=True, do_recursive=True)

    manifest: list[dict] = []
    for obj, filename in items:
        bmin, bmax = mesh_bounds(obj)
        tris = sum(max(1, len(p.vertices) - 2) for p in obj.data.polygons)
        out_path = OUT_DIR / filename
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.export_scene.gltf(
            filepath=str(out_path),
            export_format="GLB",
            use_selection=True,
            export_apply=True,
            export_yup=True,
            export_materials="EXPORT",
            export_cameras=False,
            export_lights=False,
            export_animations=False,
        )
        size_kb = round(out_path.stat().st_size / 1024.0, 1) if out_path.exists() else 0.0
        entry = {
            "file": filename,
            "tris": tris,
            "size_kb": size_kb,
            "size_m": [round(bmax.x - bmin.x, 2), round(bmax.y - bmin.y, 2), round(bmax.z - bmin.z, 2)],
            "min_z": round(bmin.z, 2),
        }
        print(f"[GLB_EXPORT] {entry}")
        manifest.append(entry)
    return manifest


def build_casino_rotunda() -> bpy.types.Object:
    parts = []
    # Main 24m diameter stepped brutalist concrete drum (Z -2.5 to +10.0)
    parts.append(make_cyl_mesh("cr_base", 12.2, 12.0, 12.5, 24, (0, 0, 3.75), "MAT_BR_Concrete"))
    # Recessed dark belt + upper parapet
    parts.append(make_cyl_mesh("cr_belt", 12.45, 12.45, 1.4, 24, (0, 0, 7.6), "MAT_BR_DarkConcrete"))
    parts.append(make_cyl_mesh("cr_rim", 12.6, 12.2, 1.2, 24, (0, 0, 9.8), "MAT_BR_Concrete"))
    # Tiered octagonal stepped lantern dome (+10.0 to +16.5)
    parts.append(make_cyl_mesh("cr_tier1", 8.8, 8.2, 2.2, 12, (0, 0, 11.1), "MAT_BR_DarkConcrete"))
    parts.append(make_cyl_mesh("cr_tier2", 6.4, 5.4, 2.3, 12, (0, 0, 13.3), "MAT_BR_Concrete"))
    parts.append(make_cyl_mesh("cr_cupola", 3.6, 1.6, 2.1, 12, (0, 0, 15.4), "MAT_BR_DarkConcrete"))
    parts.append(make_cyl_mesh("cr_finial", 0.5, 0.2, 1.8, 8, (0, 0, 17.0), "MAT_BR_Rust"))
    # 12 radial vertical buttress ribs around drum and dome
    for i in range(12):
        ang = (2.0 * math.pi * i) / 12.0
        rx = math.cos(ang) * 11.9
        ry = math.sin(ang) * 11.9
        rib = make_box_mesh(f"cr_rib_{i}", (1.1, 0.85, 10.6), (0, 0, 5.0), "MAT_BR_Rust")
        rib.rotation_euler = (0.0, 0.0, ang)
        rib.location = (rx, ry, 0.0)
        bpy.context.view_layer.update()
        rib.data.transform(rib.matrix_world)
        rib.matrix_world = mathutils.Matrix.Identity(4)
        parts.append(rib)
    return join_objects(parts, "BR_Casino_Rotunda")


def build_viaduct_span() -> bpy.types.Object:
    parts = []
    # Road deck at Z = 9.8 .. 11.2, X span = 22.0m, Y width = 8.4m
    # Use Plane.003 evaluated & cropped or sculpted weathered slab with concrete ribs
    deck_src = eval_object_to_mesh("Plane.003", "MAT_BR_Rock")
    if deck_src is not None:
        # Normalize Plane.003 to a 22m x 8.6m x 1.3m span centered at Z=10.4
        bmin, bmax = mesh_bounds(deck_src)
        sz = bmax - bmin
        bm = bmesh.new()
        bm.from_mesh(deck_src.data)
        for v in bm.verts:
            nx = ((v.co.y - bmin.y) / max(0.01, sz.y) - 0.5) * 22.0
            ny = ((v.co.x - bmin.x) / max(0.01, sz.x) - 0.5) * 8.6
            nz = ((v.co.z - bmin.z) / max(0.01, sz.z)) * 1.45 + 9.75
            v.co = mathutils.Vector((nx, ny, nz))
        bm.to_mesh(deck_src.data)
        bm.free()
        decimate_if_needed(deck_src, 1800)
        parts.append(deck_src)
    else:
        parts.append(make_box_mesh("vd_deck", (22.0, 8.6, 1.4), (0, 0, 10.4), "MAT_BR_Concrete"))

    # Under-deck concrete girder beam
    parts.append(make_box_mesh("vd_girder", (21.6, 4.4, 1.3), (0, 0, 9.1), "MAT_BR_DarkConcrete"))

    # Two pairs of damaged concrete piers rooted at Z = -4.5 up to Z = 9.4
    for sx in (-7.2, 7.2):
        pier_obj = eval_object_to_mesh("Cube.041_dmg", "MAT_BR_Concrete")
        if pier_obj is not None:
            bmin, bmax = mesh_bounds(pier_obj)
            sz = bmax - bmin
            bm = bmesh.new()
            bm.from_mesh(pier_obj.data)
            for v in bm.verts:
                v.co.x = ((v.co.x - (bmin.x + bmax.x) * 0.5) / max(0.01, sz.x)) * 2.4 + sx
                v.co.y = ((v.co.y - (bmin.y + bmax.y) * 0.5) / max(0.01, sz.y)) * 3.8
                v.co.z = ((v.co.z - bmin.z) / max(0.01, sz.z)) * 14.0 - 4.5
            bm.to_mesh(pier_obj.data)
            bm.free()
            decimate_if_needed(pier_obj, 900)
            parts.append(pier_obj)
        else:
            parts.append(make_box_mesh(f"vd_pier_{sx}", (2.2, 3.6, 14.0), (sx, 0, 2.5), "MAT_BR_Concrete"))
        # Crosshead cap beam
        parts.append(make_box_mesh(f"vd_cap_{sx}", (2.8, 7.8, 1.1), (sx, 0, 8.9), "MAT_BR_DarkConcrete"))

    # Rusted guardrails along both sides of deck
    for sy in (-4.05, 4.05):
        parts.append(make_box_mesh(f"vd_rail_top_{sy}", (21.8, 0.14, 0.14), (0, sy, 12.1), "MAT_BR_Rust"))
        parts.append(make_box_mesh(f"vd_rail_mid_{sy}", (21.8, 0.10, 0.10), (0, sy, 11.55), "MAT_BR_Rust"))
        for px in range(-10, 11, 4):
            parts.append(make_box_mesh(f"vd_post_{sy}_{px}", (0.14, 0.14, 1.3), (float(px), sy, 11.5), "MAT_BR_Rust"))

    return join_objects(parts, "BR_Viaduct_Span")


def build_wrecked_spinner() -> bpy.types.Object:
    parts = []
    # Main wedge hull (X = -2.4 .. +2.4, Y = -1.05 .. +1.05, Z = 0.25 .. 1.25)
    mesh = bpy.data.meshes.new("sp_hull")
    bm = bmesh.new()
    # Sleek tapered Blade Runner 2049 Spinner body vertices
    front_bot = [bm.verts.new((-2.45, -0.78, 0.30)), bm.verts.new((-2.45, 0.78, 0.30))]
    front_top = [bm.verts.new((-2.30, -0.72, 0.62)), bm.verts.new((-2.30, 0.72, 0.62))]
    mid_bot = [bm.verts.new((-0.40, -1.02, 0.22)), bm.verts.new((-0.40, 1.02, 0.22))]
    mid_top = [bm.verts.new((-0.65, -0.88, 1.18)), bm.verts.new((-0.65, 0.88, 1.18))]
    cabin_top = [bm.verts.new((0.75, -0.82, 1.28)), bm.verts.new((0.75, 0.82, 1.28))]
    rear_top = [bm.verts.new((2.35, -0.94, 0.96)), bm.verts.new((2.35, 0.94, 0.96))]
    rear_bot = [bm.verts.new((2.40, -0.96, 0.32)), bm.verts.new((2.40, 0.96, 0.32))]

    rings = [front_bot, front_top, mid_top, cabin_top, rear_top, rear_bot, mid_bot]
    for i in range(len(rings)):
        a0, a1 = rings[i]
        b0, b1 = rings[(i + 1) % len(rings)]
        bm.faces.new([a0, a1, b1, b0])
    # Side caps
    bm.faces.new([front_bot[0], mid_bot[0], rear_bot[0], rear_top[0], cabin_top[0], mid_top[0], front_top[0]])
    bm.faces.new([front_top[1], mid_top[1], cabin_top[1], rear_top[1], rear_bot[1], mid_bot[1], front_bot[1]])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(get_or_make_mat("MAT_BR_Spinner"))
    hull = bpy.data.objects.new("sp_hull", mesh)
    bpy.context.scene.collection.objects.link(hull)
    parts.append(hull)

    # Rear engine louvers + twin thruster pods + undercarriage struts
    for i in range(5):
        parts.append(make_box_mesh(f"sp_louver_{i}", (0.14, 1.10, 0.08), (1.25 + i * 0.20, 0.0, 1.06 - i * 0.03), "MAT_BR_Rust"))
    parts.append(make_box_mesh("sp_rear_grille", (0.20, 1.56, 0.42), (2.38, 0.0, 0.64), "MAT_BR_Rust"))
    parts.append(make_box_mesh("sp_amber_strip", (0.12, 1.36, 0.09), (2.42, 0.0, 0.88), "MAT_BR_AccentAmber"))
    # Recessed single center rear landing wheel + front thruster skids
    parts.append(make_cyl_mesh("sp_rear_wheel", 0.36, 0.36, 0.30, 14, (1.95, 0.0, 0.24), "MAT_BR_Rust", (math.pi * 0.5, 0.0, 0.0)))
    for sy in (-0.82, 0.82):
        parts.append(make_cyl_mesh(f"sp_pod_{sy}", 0.28, 0.32, 0.85, 10, (-1.65, sy, 0.34), "MAT_BR_Rust", (0.0, math.pi * 0.5, 0.0)))
    # Iconic steeply opened left gull-wing door (matching Ref 2!)
    door = make_box_mesh("sp_open_door", (1.25, 0.10, 0.92), (0.0, 0.0, 0.46), "MAT_BR_Spinner")
    door.location = (-0.15, -0.94, 1.18)
    door.rotation_euler = (math.radians(-18.0), math.radians(6.0), 0.0)
    bpy.context.view_layer.update()
    door.data.transform(door.matrix_world)
    door.matrix_world = mathutils.Matrix.Identity(4)
    parts.append(door)
    # Windshield tinted glass
    ws = make_box_mesh("sp_windshield", (1.15, 1.52, 0.12), (-0.70, 0.0, 1.05), "MAT_BR_Glass")
    ws.rotation_euler = (0.0, math.radians(-24.0), 0.0)
    bpy.context.view_layer.update()
    ws.data.transform(ws.matrix_world)
    ws.matrix_world = mathutils.Matrix.Identity(4)
    parts.append(ws)

    sp = join_objects(parts, "BR_Wrecked_Spinner")
    normalize_and_ground(sp, target_max_xy=4.85, add_plinth_depth=0.0)
    return sp


def build_all_primitives() -> list[dict]:
    items: list[tuple[bpy.types.Object, str]] = []

    # 1. BR_Monolith_Slant.glb
    m1 = eval_object_to_mesh("Cube.144", "MAT_BR_DarkConcrete")
    decimate_if_needed(m1, 3200)
    m1 = normalize_and_ground(m1, target_height=72.0, add_plinth_depth=3.0, plinth_mat="MAT_BR_DarkConcrete")
    items.append((m1, "BR_Monolith_Slant.glb"))

    # 2. BR_Tower_Tiered.glb (keep intact low-poly structure + solid brutalist core)
    m2_shell = eval_object_to_mesh("Cube.003", "MAT_BR_Rust")
    m2_shell = normalize_and_ground(m2_shell, target_height=42.0)
    b2min, b2max = mesh_bounds(m2_shell)
    c2x = (b2max.x - b2min.x) * 0.72
    c2y = (b2max.y - b2min.y) * 0.72
    m2_core = make_box_mesh("t2_core", (c2x, c2y, 40.5), (0.0, 0.0, 20.25), "MAT_BR_DarkConcrete")
    m2_crown = make_box_mesh("t2_crown", (c2x * 0.65, c2y * 0.65, 5.5), (0.0, 0.0, 41.0), "MAT_BR_Concrete")
    m2 = join_objects([m2_shell, m2_core, m2_crown], "BR_Tower_Tiered")
    m2 = normalize_and_ground(m2, target_height=42.0, add_plinth_depth=2.5, plinth_mat="MAT_BR_DarkConcrete")
    items.append((m2, "BR_Tower_Tiered.glb"))

    # 3. BR_Tower_Spire.glb (solid core + clean glass/rust crown, avoid broken decimated wireframe)
    m3_core = eval_object_to_mesh("Cube.067", "MAT_BR_Concrete")
    m3_glass = eval_object_to_mesh("Cube.245", "MAT_BR_Glass")
    p3 = [x for x in (m3_core, m3_glass) if x is not None]
    m3 = join_objects(p3, "BR_Tower_Spire")
    m3 = normalize_and_ground(m3, target_height=54.0, add_plinth_depth=2.5, plinth_mat="MAT_BR_DarkConcrete")
    b3min, b3max = mesh_bounds(m3)
    w3x = max(4.0, (b3max.x - b3min.x) * 0.78)
    w3y = max(4.0, (b3max.y - b3min.y) * 0.78)
    m3_inner = make_box_mesh("t3_inner_core", (w3x, w3y, 50.0), (0.0, 0.0, 25.0), "MAT_BR_DarkConcrete")
    m3_spire = make_cyl_mesh("t3_spire", 0.45, 0.10, 11.0, 8, (0.0, 0.0, 56.0), "MAT_BR_Rust")
    m3 = join_objects([m3, m3_inner, m3_spire], "BR_Tower_Spire")
    items.append((m3, "BR_Tower_Spire.glb"))

    # 4. BR_Ruin_Apartment.glb (damaged skeletal shell + solid gutted brick/concrete core & floor slabs)
    p4 = [
        eval_object_to_mesh("Cube.078_dmg.002", "MAT_BR_Brick"),
        eval_object_to_mesh("Plane.013", "MAT_BR_Rust"),
    ]
    m4 = join_objects(p4, "BR_Ruin_Apartment")
    decimate_if_needed(m4, 4200)
    m4 = normalize_and_ground(m4, target_height=24.0)
    b4min, b4max = mesh_bounds(m4)
    w4x = max(4.0, (b4max.x - b4min.x) * 0.72)
    w4y = max(4.0, (b4max.y - b4min.y) * 0.72)
    m4_core = make_box_mesh("ra_core", (w4x * 0.78, w4y * 0.78, 19.5), (0.0, 0.0, 9.75), "MAT_BR_DarkConcrete")
    m4_slabs = [m4, m4_core]
    for fl in range(1, 6):
        m4_slabs.append(make_box_mesh(f"ra_slab_{fl}", (w4x, w4y, 0.45), (0.0, 0.0, float(fl) * 3.8), "MAT_BR_Brick"))
    m4 = join_objects(m4_slabs, "BR_Ruin_Apartment")
    m4 = normalize_and_ground(m4, target_height=24.0, add_plinth_depth=2.2, plinth_mat="MAT_BR_DarkConcrete")
    items.append((m4, "BR_Ruin_Apartment.glb"))

    # 5. BR_Ruin_Civic.glb
    p5 = [
        eval_object_to_mesh("Cube.011", "MAT_BR_Rust"),
        eval_object_to_mesh("Cube.012", "MAT_BR_Rock"),
        eval_object_to_mesh("Cube.013", "MAT_BR_Concrete"),
        eval_object_to_mesh("Cube.014", "MAT_BR_DarkConcrete"),
    ]
    m5 = join_objects(p5, "BR_Ruin_Civic")
    decimate_if_needed(m5, 2200)
    m5 = normalize_and_ground(m5, target_height=7.8, add_plinth_depth=1.8, plinth_mat="MAT_BR_DarkConcrete")
    items.append((m5, "BR_Ruin_Civic.glb"))

    # 6. BR_Casino_Rotunda.glb
    m6 = build_casino_rotunda()
    items.append((m6, "BR_Casino_Rotunda.glb"))

    # 7. BR_Viaduct_Span.glb
    m7 = build_viaduct_span()
    items.append((m7, "BR_Viaduct_Span.glb"))

    # 8. BR_Rock_Cluster_A.glb
    ra = []
    offsets_a = [(0.0, 0.0, 0.0, 1.4), (0.85, 0.45, -0.08, 1.15), (-0.75, 0.35, -0.05, 1.1), (0.15, -0.75, -0.1, 0.95)]
    for name, (ox, oy, oz, sc) in zip(["rock", "rock.001", "rock.002", "rock.003"], offsets_a):
        ro = eval_object_to_mesh(name, "MAT_BR_Rock")
        if ro:
            decimate_if_needed(ro, 120)
            ro = normalize_and_ground(ro, target_max_xy=sc)
            bm = bmesh.new()
            bm.from_mesh(ro.data)
            for v in bm.verts:
                v.co += mathutils.Vector((ox, oy, oz))
            bm.to_mesh(ro.data)
            bm.free()
            ra.append(ro)
    m8 = join_objects(ra, "BR_Rock_Cluster_A")
    m8 = normalize_and_ground(m8, target_max_xy=2.5, add_plinth_depth=0.0)
    items.append((m8, "BR_Rock_Cluster_A.glb"))

    # 9. BR_Rock_Cluster_B.glb
    rb = []
    offsets_b = [(0.0, 0.0, 0.0, 1.9), (1.1, -0.45, -0.1, 1.45), (-0.95, 0.55, -0.1, 1.1)]
    for name, (ox, oy, oz, sc) in zip(["rock.004", "rock.005", "rock.006"], offsets_b):
        ro = eval_object_to_mesh(name, "MAT_BR_Rock")
        if ro:
            decimate_if_needed(ro, 140)
            ro = normalize_and_ground(ro, target_max_xy=sc)
            bm = bmesh.new()
            bm.from_mesh(ro.data)
            for v in bm.verts:
                v.co += mathutils.Vector((ox, oy, oz))
            bm.to_mesh(ro.data)
            bm.free()
            rb.append(ro)
    m9 = join_objects(rb, "BR_Rock_Cluster_B")
    m9 = normalize_and_ground(m9, target_max_xy=3.4, add_plinth_depth=0.0)
    items.append((m9, "BR_Rock_Cluster_B.glb"))

    # 10. BR_Streetlamp.glb (sturdy tapered rust pole + concrete footing + cantilevered amber hood)
    foot = make_cyl_mesh("lamp_foot", 0.34, 0.24, 0.9, 8, (0.0, 0.0, 0.15), "MAT_BR_DarkConcrete")
    pole = make_cyl_mesh("lamp_pole", 0.14, 0.08, 6.2, 8, (0.0, 0.0, 3.2), "MAT_BR_Rust")
    arm = make_box_mesh("lamp_arm", (1.35, 0.12, 0.12), (0.62, 0.0, 6.25), "MAT_BR_Rust")
    hood = make_box_mesh("lamp_hood", (0.65, 0.32, 0.14), (1.15, 0.0, 6.18), "MAT_BR_DarkConcrete")
    bulb = make_box_mesh("lamp_bulb", (0.52, 0.24, 0.08), (1.15, 0.0, 6.08), "MAT_BR_AccentAmber")
    m10 = join_objects([foot, pole, arm, hood, bulb], "BR_Streetlamp")
    m10 = normalize_and_ground(m10, target_height=6.6, add_plinth_depth=0.35, plinth_mat="MAT_BR_DarkConcrete")
    items.append((m10, "BR_Streetlamp.glb"))

    # 11. BR_Dead_Tree.glb
    m11 = eval_curve_to_mesh("tree.001", "MAT_BR_DeadWood")
    decimate_if_needed(m11, 1600)
    m11 = normalize_and_ground(m11, target_height=7.5, add_plinth_depth=0.0)
    items.append((m11, "BR_Dead_Tree.glb"))

    # 12. BR_Billboard_Ruin.glb
    board = eval_object_to_mesh("Plane.004", "MAT_BR_DarkConcrete")
    board = normalize_and_ground(board, target_max_xy=9.2)
    bmin, bmax = mesh_bounds(board)
    bm = bmesh.new()
    bm.from_mesh(board.data)
    for v in bm.verts:
        v.co.z += 3.6
    bm.to_mesh(board.data)
    bm.free()
    leg_l = make_box_mesh("bb_leg_l", (0.35, 0.35, 5.2), (-2.6, 0.0, 2.0), "MAT_BR_Rust")
    leg_r = make_box_mesh("bb_leg_r", (0.35, 0.35, 5.2), (2.6, 0.0, 2.0), "MAT_BR_Rust")
    cross = make_box_mesh("bb_cross", (5.5, 0.22, 0.22), (0.0, 0.0, 2.4), "MAT_BR_Rust")
    m12 = join_objects([board, leg_l, leg_r, cross], "BR_Billboard_Ruin")
    items.append((m12, "BR_Billboard_Ruin.glb"))

    # 13. BR_Wrecked_Spinner.glb
    m13 = build_wrecked_spinner()
    items.append((m13, "BR_Wrecked_Spinner.glb"))

    return export_all_isolated(items)


def render_contact_sheet(filenames: list[str]) -> None:
    # Fresh empty scene for crisp neutral lighting contact sheet
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scn = bpy.context.scene
    scn.render.engine = "BLENDER_EEVEE"
    scn.render.resolution_x = 1600
    scn.render.resolution_y = 900
    scn.eevee.taa_render_samples = 16

    world = bpy.data.worlds.new("ContactWorld")
    scn.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs[0].default_value = (0.85, 0.48, 0.18, 1.0)
        bg.inputs[1].default_value = 0.7

    sun_d = bpy.data.lights.new("Sun", type="SUN")
    sun_d.energy = 3.2
    sun_o = bpy.data.objects.new("Sun", sun_d)
    scn.collection.objects.link(sun_o)
    sun_o.rotation_euler = (math.radians(52.0), math.radians(15.0), math.radians(-35.0))

    # Ground strip
    ground = make_box_mesh("Ground", (240.0, 120.0, 0.5), (45.0, 0.0, -0.25), "MAT_BR_Rock")
    ground.data.materials[0].node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.38, 0.20, 0.10, 1.0)

    # 1.72m Isabela scale reference marker
    ref = make_box_mesh("ScaleRef_172cm", (0.5, 0.5, 1.72), (-14.0, -24.0, 0.86), "MAT_BR_AccentAmber")

    # Import all 13 GLBs on two rows scaled cleanly for inspection
    positions = [
        (-56.0, 24.0), (-26.0, 24.0), (2.0, 24.0), (26.0, 24.0), (48.0, 24.0), (76.0, 24.0), (108.0, 24.0),
        (-36.0, -24.0), (-22.0, -24.0), (-8.0, -24.0), (6.0, -24.0), (24.0, -24.0), (42.0, -24.0),
    ]
    for idx, fn in enumerate(filenames):
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=str(OUT_DIR / fn))
        imported = [o for o in bpy.data.objects if o not in before and o.type == "MESH"]
        px, py = positions[idx]
        for o in imported:
            o.location = (px, py, 0.0)
            for m in o.data.materials:
                if m and m.name in MAT_COLORS:
                    m.use_nodes = True
                    bsdf = m.node_tree.nodes.get("Principled BSDF")
                    if bsdf:
                        bsdf.inputs["Base Color"].default_value = MAT_COLORS[m.name]

    cam_d = bpy.data.cameras.new("CSCam")
    cam_d.clip_end = 1200.0
    cam_d.lens = 26.0
    cam_o = bpy.data.objects.new("CSCam", cam_d)
    scn.collection.objects.link(cam_o)
    cam_o.location = (22.0, -152.0, 56.0)
    direction = mathutils.Vector((20.0, 4.0, 16.0)) - cam_o.location
    cam_o.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    scn.camera = cam_o
    SCRATCH_DIR.mkdir(parents=True, exist_ok=True)
    scn.render.filepath = str(SCRATCH_DIR / "br_primitives_contact_sheet.png")
    bpy.ops.render.render(write_still=True)
    print(f"[CONTACT_SHEET] saved -> {scn.render.filepath}")


def main() -> None:
    extract_textures()
    manifest = build_all_primitives()
    render_contact_sheet([m["file"] for m in manifest])
    print("EXTRACT_BLADE_RUNNER_KIT_COMPLETE")


if __name__ == "__main__":
    main()
