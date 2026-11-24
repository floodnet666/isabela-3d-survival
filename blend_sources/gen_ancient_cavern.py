"""Generates all Ancient Cavern modular 3D GLB assets in assets/ENV_AncientCavern/ using Blender 5.2.
Includes:
  - CAV_Astrolabe.glb (separate concentric ring objects with centered (0,0,0) pivots!)
  - CAV_Pillar_Base.glb, CAV_Pillar_Shaft.glb, CAV_Arch_Ornate.glb, CAV_Wall_Trim.glb
  - CAV_Cave_Shell.glb (hollowed mountain + interior vault + 10m Oculus + South entrance + Poly Haven cliffs)
  - CAV_Cave_Floor.glb (sculpted floor with central dais, walkable paths & recessed water pool basins)
  - CAV_Stalagmite_A.glb, CAV_Stalagmite_B.glb, CAV_Rock_Debris.glb, CAV_Moss_Patch.glb
  - CAV_Crystal_Small.glb, CAV_Crystal_Medium.glb, CAV_Crystal_Wall.glb
  - CAV_Holo_Pedestal.glb, CAV_Holo_WallEmitter.glb
Run:
  blender --background --python blend_sources/gen_ancient_cavern.py
"""

import math
import os
import bpy
import bmesh
from mathutils import Vector, Matrix, noise

ROOT = r"D:\Godot\isabela_scene_test"
OUT_DIR = os.path.join(ROOT, "assets", "ENV_AncientCavern")
PH_CACHE = os.path.join(ROOT, "blend_sources", "polyhaven_cache")


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name, rgba=(0.5, 0.5, 0.5, 1.0), met=0.1, rgh=0.75, em=0.0):
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name=name)
    m.use_nodes = True
    bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = rgba
    bsdf.inputs["Metallic"].default_value = met
    bsdf.inputs["Roughness"].default_value = rgh
    if em > 0.0:
        bsdf.inputs["Emission Color"].default_value = rgba
        bsdf.inputs["Emission Strength"].default_value = em
    return m


def apply_box_uv(bm, uv_scale=0.35):
    uv_layer = bm.loops.layers.uv.verify()
    bm.normal_update()
    for f in bm.faces:
        n = f.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for loop in f.loops:
            co = loop.vert.co
            if az >= ax and az >= ay:
                u, v = co.x * uv_scale, co.y * uv_scale
            elif ax >= ay and ax >= az:
                u, v = co.y * uv_scale, co.z * uv_scale
            else:
                u, v = co.x * uv_scale, co.z * uv_scale
            loop[uv_layer].uv = (u, v)


def apply_trim_band_uv(bm, band_idx: int, u_scale: float = 0.28, mat_filter=None):
    """Map faces to a horizontal trim sheet band (0..3 -> v in [band*0.25, (band+1)*0.25])."""
    uv_layer = bm.loops.layers.uv.verify()
    bm.normal_update()
    v0 = 1.0 - (band_idx + 1) * 0.25
    v_span = 0.25
    # Compute bounding Z for filtered faces to normalize V within band
    zs = [v.co.z for f in bm.faces if (mat_filter is None or f.material_index == mat_filter) for v in f.verts]
    zmin = min(zs) if zs else 0.0
    zmax = max(zs) if zs else 1.0
    zspan = max(0.05, zmax - zmin)
    # Map faces cleanly onto horizontal trim band (0..3) preserving aspect ratio along the strip
    for f in bm.faces:
        if mat_filter is not None and f.material_index != mat_filter:
            continue
        n = f.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        zs = [loop.vert.co.z for loop in f.loops]
        zmin_f, zmax_f = min(zs), max(zs)
        zspan_f = max(0.05, zmax_f - zmin_f)
        for loop in f.loops:
            co = loop.vert.co
            if zspan_f > 2.0:
                # Vertical pillar channel: run trim strip vertically (V = band across horizontal width, U = height)
                h_coord = co.y if ax > ay else co.x
                u = co.z * u_scale
                v_norm = max(0.0, min(1.0, (h_coord + 0.82) / 1.64))
            else:
                u = (co.y if (ax > ay and ax >= az) else co.x) * u_scale
                v_norm = (co.z - zmin) / zspan
            v = v0 + v_norm * v_span
            loop[uv_layer].uv = (u, v)


def add_mats(obj, mats):
    for m in mats:
        obj.data.materials.append(m)


def export_glb(filename: str):
    os.makedirs(OUT_DIR, exist_ok=True)
    out_path = os.path.join(OUT_DIR, filename)
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        use_selection=False,
        export_materials="EXPORT",
        export_yup=True,
    )
    print(f"[GEN_CAV] Exported {filename}")


def load_ph_rock_bm(slug: str, target_faces: int = 450):
    gltf_path = os.path.join(PH_CACHE, slug, f"{slug}_1k.gltf")
    if not os.path.exists(gltf_path):
        return None
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=gltf_path)
    imported = [o for o in bpy.data.objects if o not in before]
    meshes = [o for o in imported if o.type == "MESH" and len(o.data.polygons) > 0]
    for o in imported:
        if o not in meshes:
            bpy.data.objects.remove(o, do_unlink=True)
    if not meshes:
        return None
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if len(obj.data.polygons) > target_faces:
        dec = obj.modifiers.new(name="Dec", type="DECIMATE")
        dec.ratio = max(0.01, float(target_faces) / float(len(obj.data.polygons)))
        bpy.ops.object.modifier_apply(modifier=dec.name)
    # Center XY, min Z = 0
    vs = [v.co for v in obj.data.vertices]
    cx = 0.5 * (min(v.x for v in vs) + max(v.x for v in vs))
    cy = 0.5 * (min(v.y for v in vs) + max(v.y for v in vs))
    mz = min(v.z for v in vs)
    for v in obj.data.vertices:
        v.co -= Vector((cx, cy, mz))
    obj.data.update()
    obj.data.materials.clear()
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bpy.data.objects.remove(obj, do_unlink=True)
    for img in list(bpy.data.images):
        bpy.data.images.remove(img)
    return bm


def append_bm_transformed(dst_bm, src_bm, pos=(0, 0, 0), rot_deg=(0, 0, 0), scale=(1, 1, 1), mat_idx=0):
    m = (
        Matrix.Translation(Vector(pos))
        @ Matrix.Rotation(math.radians(rot_deg[2]), 4, "Z")
        @ Matrix.Rotation(math.radians(rot_deg[0]), 4, "X")
        @ Matrix.Rotation(math.radians(rot_deg[1]), 4, "Y")
        @ Matrix.Diagonal(Vector((scale[0], scale[1], scale[2], 1.0)))
    )
    v_map = {}
    for v in src_bm.verts:
        v_map[v.index] = dst_bm.verts.new(m @ v.co)
    for f in src_bm.faces:
        try:
            nf = dst_bm.faces.new([v_map[v.index] for v in f.verts])
            nf.material_index = mat_idx
            nf.smooth = True
        except ValueError:
            pass


def add_box(bm, size, pos, rot=(0, 0, 0), mat_idx=0, bevel=0.04, smooth=True):
    m = (
        Matrix.Translation(Vector(pos))
        @ Matrix.Rotation(math.radians(rot[2]), 4, "Z")
        @ Matrix.Rotation(math.radians(rot[0]), 4, "X")
        @ Matrix.Rotation(math.radians(rot[1]), 4, "Y")
        @ Matrix.Diagonal(Vector((size[0], size[1], size[2], 1.0)))
    )
    res = bmesh.ops.create_cube(bm, size=1.0, matrix=m)
    faces = list({f for v in res["verts"] for f in v.link_faces})
    for f in faces:
        f.material_index = mat_idx
        f.smooth = smooth
    if bevel > 0.0:
        edges = list({e for f in faces for e in f.edges})
        bmesh.ops.bevel(bm, geom=edges, offset=bevel, segments=2, affect="EDGES")
    return res["verts"]


def add_ring_mesh(bm, r_outer: float, r_inner: float, depth: float, segs: int = 48, mat_body: int = 0, mat_glow: int = 1):
    """Build a sculpted concentric ring centered at (0,0,0) lying in XY plane with inner glowing channel."""
    hd = depth * 0.5
    # Outer ring body (octagon-chamfered cross section)
    r_mid_o = r_outer - (r_outer - r_inner) * 0.16
    r_mid_i = r_inner + (r_outer - r_inner) * 0.16
    prof = [
        (r_inner, -hd * 0.72),
        (r_mid_i, -hd),
        (r_mid_o, -hd),
        (r_outer, -hd * 0.72),
        (r_outer, hd * 0.72),
        (r_mid_o, hd),
        (r_mid_i, hd),
        (r_inner, hd * 0.72),
    ]
    rings = []
    for s in range(segs):
        a = (s / float(segs)) * math.tau
        ca, sa = math.cos(a), math.sin(a)
        col = [bm.verts.new((ca * pr, sa * pr, pz)) for pr, pz in prof]
        rings.append(col)
    for s in range(segs):
        s2 = (s + 1) % segs
        for p in range(len(prof)):
            p2 = (p + 1) % len(prof)
            f = bm.faces.new((rings[s][p], rings[s2][p], rings[s2][p2], rings[s][p2]))
            f.material_index = mat_body
            f.smooth = True

    # Inner recessed cyan energy strip along inner & outer rim grooves
    for r_g, thick in [(r_inner + 0.04, 0.11), (0.5 * (r_inner + r_outer), 0.12)]:
        z_g = 0.0 if r_g < r_inner + 0.1 else hd + 0.02
        prof_g = [
            (r_g - thick * 0.5, z_g - 0.06),
            (r_g + thick * 0.5, z_g - 0.06),
            (r_g + thick * 0.5, z_g + 0.06),
            (r_g - thick * 0.5, z_g + 0.06),
        ]
        grings = []
        for s in range(segs):
            a = (s / float(segs)) * math.tau
            ca, sa = math.cos(a), math.sin(a)
            grings.append([bm.verts.new((ca * pr, sa * pr, pz)) for pr, pz in prof_g])
        for s in range(segs):
            s2 = (s + 1) % segs
            for p in range(4):
                p2 = (p + 1) % 4
                f = bm.faces.new((grings[s][p], grings[s2][p], grings[s2][p2], grings[s][p2]))
                f.material_index = mat_glow
                f.smooth = True


# ==============================================================================
# 1. CENTRAL ASTROLABE (SEPARATE OBJECTS WITH CENTERED (0,0,0) PIVOTS)
# ==============================================================================
def build_astrolabe():
    clear_scene()
    m_bronze = make_mat("MAT_CAV_AstrolabeBronze", (0.42, 0.31, 0.19, 1.0), met=0.84, rgh=0.38)
    m_stone = make_mat("MAT_CAV_Stone", (0.28, 0.27, 0.25, 1.0), met=0.05, rgh=0.86)
    m_glow = make_mat("MAT_CAV_CyanGlow", (0.0, 1.0, 1.0, 1.0), met=0.1, rgh=0.15, em=4.5)

    def make_part(name, mats):
        mesh = bpy.data.meshes.new(name + "_Mesh")
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        for m in mats:
            obj.data.materials.append(m)
        return obj, mesh, bmesh.new()

    # Astrolabe_Base (cradle sitting below pivot (0,0,0))
    obj, mesh, bm = make_part("Astrolabe_Base", [m_stone, m_bronze, m_glow])
    res_cyl = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=24, radius1=9.0, radius2=7.8, depth=1.8, matrix=Matrix.Translation((0, 0, -5.0)))
    for v in res_cyl["verts"]:
        for f in v.link_faces:
            f.material_index = 0
            f.smooth = True
    # Two bronze cradle stanchions flanking X = +-8.1m up to pivot Z = 0
    for sx in [-8.25, 8.25]:
        add_box(bm, (1.1, 1.8, 5.4), (sx, 0.0, -2.5), mat_idx=1, bevel=0.08)
        add_box(bm, (1.25, 2.0, 0.45), (sx, 0.0, 0.0), mat_idx=2, bevel=0.04)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    apply_box_uv(bm, 0.22)
    bm.to_mesh(mesh); bm.free()

    # Astrolabe_Ring_Outer (centered at (0,0,0)!)
    obj, mesh, bm = make_part("Astrolabe_Ring_Outer", [m_bronze, m_glow])
    add_ring_mesh(bm, r_outer=7.8, r_inner=6.7, depth=0.88, segs=56, mat_body=0, mat_glow=1)
    for deg in [0, 90, 180, 270]:
        a = math.radians(deg)
        add_box(bm, (1.25, 1.45, 1.08), (math.cos(a) * 7.25, math.sin(a) * 7.25, 0.0), rot=(0, 0, deg), mat_idx=0, bevel=0.08)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    apply_box_uv(bm, 0.25)
    bm.to_mesh(mesh); bm.free()

    # Astrolabe_Ring_Mid (centered at (0,0,0)!)
    obj, mesh, bm = make_part("Astrolabe_Ring_Mid", [m_bronze, m_glow])
    add_ring_mesh(bm, r_outer=5.95, r_inner=5.05, depth=0.72, segs=48, mat_body=0, mat_glow=1)
    for deg in [45, 135, 225, 315]:
        a = math.radians(deg)
        add_box(bm, (0.95, 0.55, 0.85), (math.cos(a) * 5.5, math.sin(a) * 5.5, 0.0), rot=(0, 0, deg), mat_idx=1, bevel=0.04)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    apply_box_uv(bm, 0.25)
    bm.to_mesh(mesh); bm.free()

    # Astrolabe_Ring_Inner (centered at (0,0,0)!)
    obj, mesh, bm = make_part("Astrolabe_Ring_Inner", [m_bronze, m_glow])
    add_ring_mesh(bm, r_outer=4.25, r_inner=3.45, depth=0.58, segs=40, mat_body=0, mat_glow=1)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    apply_box_uv(bm, 0.25)
    bm.to_mesh(mesh); bm.free()

    # Astrolabe_Core (centered at (0,0,0)!)
    obj, mesh, bm = make_part("Astrolabe_Core", [m_bronze, m_glow])
    add_ring_mesh(bm, r_outer=2.45, r_inner=2.05, depth=0.38, segs=32, mat_body=0, mat_glow=1)
    res_s = bmesh.ops.create_icosphere(bm, subdivisions=2, radius=1.18)
    for v in res_s["verts"]:
        for f in v.link_faces:
            f.material_index = 1
            f.smooth = True
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    apply_box_uv(bm, 0.35)
    bm.to_mesh(mesh); bm.free()

    export_glb("CAV_Astrolabe.glb")


# ==============================================================================
# 2. MODULAR ARCHWAY & PILLAR SYSTEM
# ==============================================================================
def build_modular_arch_kit():
    m_stone = make_mat("MAT_CAV_Stone", (0.28, 0.27, 0.25, 1.0), met=0.05, rgh=0.86)
    m_trim = make_mat("MAT_CAV_TrimRune", (0.30, 0.36, 0.38, 1.0), met=0.25, rgh=0.55, em=1.5)

    # CAV_Pillar_Base.glb
    clear_scene()
    m_stone = make_mat("MAT_CAV_Stone", (0.28, 0.27, 0.25, 1.0), met=0.05, rgh=0.86)
    m_trim = make_mat("MAT_CAV_TrimRune", (0.30, 0.36, 0.38, 1.0), met=0.25, rgh=0.55, em=1.5)
    mesh = bpy.data.meshes.new("CAV_Pillar_Base_Mesh")
    obj = bpy.data.objects.new("CAV_Pillar_Base", mesh)
    bpy.context.collection.objects.link(obj)
    add_mats(obj, [m_stone, m_trim])
    bm = bmesh.new()
    add_box(bm, (2.8, 2.8, 0.55), (0, 0, 0.275), mat_idx=0, bevel=0.06)
    add_box(bm, (2.4, 2.4, 0.70), (0, 0, 0.90), mat_idx=1, bevel=0.04)
    add_box(bm, (2.6, 2.6, 0.45), (0, 0, 1.475), mat_idx=0, bevel=0.05)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    apply_box_uv(bm, 0.30)
    apply_trim_band_uv(bm, band_idx=0, u_scale=0.35, mat_filter=1)
    bm.to_mesh(mesh); bm.free()
    export_glb("CAV_Pillar_Base.glb")

    # CAV_Pillar_Shaft.glb
    clear_scene()
    m_stone = make_mat("MAT_CAV_Stone", (0.28, 0.27, 0.25, 1.0), met=0.05, rgh=0.86)
    m_trim = make_mat("MAT_CAV_TrimRune", (0.30, 0.36, 0.38, 1.0), met=0.25, rgh=0.55, em=1.5)
    mesh = bpy.data.meshes.new("CAV_Pillar_Shaft_Mesh")
    obj = bpy.data.objects.new("CAV_Pillar_Shaft", mesh)
    bpy.context.collection.objects.link(obj)
    add_mats(obj, [m_stone, m_trim])
    bm = bmesh.new()
    # Corner stone piers + recessed luminous trim channels on all 4 faces
    for cx, cy in [(-0.62, -0.62), (0.62, -0.62), (-0.62, 0.62), (0.62, 0.62)]:
        add_box(bm, (0.68, 0.68, 5.2), (cx, cy, 2.6), mat_idx=0, bevel=0.05)
    add_box(bm, (1.62, 1.62, 5.05), (0, 0, 2.6), mat_idx=1, bevel=0.02)
    add_box(bm, (2.35, 2.35, 0.50), (0, 0, 5.25), mat_idx=0, bevel=0.06)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    apply_box_uv(bm, 0.28)
    apply_trim_band_uv(bm, band_idx=2, u_scale=0.45, mat_filter=1)
    bm.to_mesh(mesh); bm.free()
    export_glb("CAV_Pillar_Shaft.glb")

    # CAV_Arch_Ornate.glb (span 6.8m, arch rise 3.8m)
    clear_scene()
    m_stone = make_mat("MAT_CAV_Stone", (0.28, 0.27, 0.25, 1.0), met=0.05, rgh=0.86)
    m_trim = make_mat("MAT_CAV_TrimRune", (0.30, 0.36, 0.38, 1.0), met=0.25, rgh=0.55, em=1.5)
    mesh = bpy.data.meshes.new("CAV_Arch_Ornate_Mesh")
    obj = bpy.data.objects.new("CAV_Arch_Ornate", mesh)
    bpy.context.collection.objects.link(obj)
    add_mats(obj, [m_stone, m_trim])
    bm = bmesh.new()
    segs = 18
    r_in, r_out, depth = 2.45, 3.45, 1.55
    for i in range(segs):
        a0 = (i / float(segs)) * math.pi
        a1 = ((i + 1) / float(segs)) * math.pi
        am = 0.5 * (a0 + a1)
        seg_len = (r_out - 0.3) * (math.pi / segs) * 1.15
        mx, mz = math.cos(am) * ((r_in + r_out) * 0.5), math.sin(am) * ((r_in + r_out) * 0.5)
        rot_y = -math.degrees(am) + 90.0
        add_box(bm, (seg_len, depth, r_out - r_in), (mx, 0.0, mz), rot=(0, rot_y, 0), mat_idx=0 if i % 2 == 0 else 1, bevel=0.04)
    # Keystone + upper horizontal lintel beam
    add_box(bm, (1.05, depth + 0.22, 1.25), (0.0, 0.0, r_out - 0.35), mat_idx=1, bevel=0.05)
    add_box(bm, (7.0, depth + 0.15, 0.75), (0.0, 0.0, r_out + 0.32), mat_idx=0, bevel=0.05)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    apply_box_uv(bm, 0.28)
    apply_trim_band_uv(bm, band_idx=1, u_scale=0.35, mat_filter=1)
    bm.to_mesh(mesh); bm.free()
    export_glb("CAV_Arch_Ornate.glb")

    # CAV_Wall_Trim.glb
    clear_scene()
    m_stone = make_mat("MAT_CAV_Stone", (0.28, 0.27, 0.25, 1.0), met=0.05, rgh=0.86)
    m_trim = make_mat("MAT_CAV_TrimRune", (0.30, 0.36, 0.38, 1.0), met=0.25, rgh=0.55, em=1.5)
    mesh = bpy.data.meshes.new("CAV_Wall_Trim_Mesh")
    obj = bpy.data.objects.new("CAV_Wall_Trim", mesh)
    bpy.context.collection.objects.link(obj)
    add_mats(obj, [m_stone, m_trim])
    bm = bmesh.new()
    add_box(bm, (6.8, 1.45, 0.35), (0, 0, 0.175), mat_idx=0, bevel=0.04)
    add_box(bm, (6.8, 1.32, 0.55), (0, 0, 0.60), mat_idx=1, bevel=0.03)
    add_box(bm, (6.8, 1.55, 0.30), (0, 0, 1.02), mat_idx=0, bevel=0.04)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    apply_box_uv(bm, 0.28)
    apply_trim_band_uv(bm, band_idx=3, u_scale=0.30, mat_filter=1)
    bm.to_mesh(mesh); bm.free()
    export_glb("CAV_Wall_Trim.glb")


# ==============================================================================
# 3. CAVE SHELL (EXTERIOR MOUNTAIN + INTERIOR VAULT + OCULUS + SOUTH ENTRY)
# ==============================================================================
def build_cave_shell():
    clear_scene()
    m_rock_in = make_mat("MAT_CAV_CaveRock", (0.20, 0.20, 0.22, 1.0), met=0.02, rgh=0.92)
    m_rock_out = make_mat("MAT_CAV_SandstoneCliff", (0.76, 0.48, 0.26, 1.0), met=0.02, rgh=0.88)
    mesh = bpy.data.meshes.new("CAV_Cave_Shell_Mesh")
    obj = bpy.data.objects.new("CAV_Cave_Shell", mesh)
    bpy.context.collection.objects.link(obj)
    add_mats(obj, [m_rock_in, m_rock_out])
    bm = bmesh.new()

    # Parametric hollowed dome/ellipsoid with Oculus skylight at top (r_oculus ~ 5.2m)
    # and clean South (-Y in Blender = +Z in Godot) walk-in doorway gap (|x| < 5.6, z < 8.2)
    n_az = 56
    n_el = 16
    rx_in, ry_in, h_in = 27.5, 29.0, 24.5
    thick_xy, thick_z = 4.8, 3.2

    def shell_pt(a, t, is_outer):
        rx = rx_in + (thick_xy if is_outer else 0.0)
        ry = ry_in + (thick_xy if is_outer else 0.0)
        hz = h_in + (thick_z if is_outer else 0.0)
        oc_r = 8.4 if is_outer else 5.2
        profile_r = math.cos(t * math.pi * 0.44)
        rad_x = oc_r + (rx - oc_r) * profile_r
        rad_y = oc_r + (ry - oc_r) * profile_r
        off_y = 2.0 * t
        px = math.cos(a) * rad_x
        py = math.sin(a) * rad_y + off_y
        pz = -2.6 + math.sin(t * math.pi * 0.5) * (hz + 2.6)
        n_vec = Vector((px * 0.09, py * 0.09, pz * 0.09))
        disp = noise.noise(n_vec) * (1.8 if is_outer else 1.55) + noise.noise(n_vec * 2.3) * 0.60
        radial = Vector((math.cos(a), math.sin(a), 0.15 * t)).normalized()
        pt = Vector((px, py, pz)) + radial * disp
        if is_outer:
            pt.z = math.floor(pt.z / 2.2) * 2.2 + (pt.z % 2.2) * 0.35
        if t < 0.03:
            pt.z = -2.6
        return pt

    in_grid = []
    out_grid = []
    for j in range(n_el + 1):
        t = j / float(n_el)
        row_i = []
        row_o = []
        for i in range(n_az):
            a = (i / float(n_az)) * math.tau
            row_i.append(bm.verts.new(shell_pt(a, t, False)))
            row_o.append(bm.verts.new(shell_pt(a, t, True)))
        in_grid.append(row_i)
        out_grid.append(row_o)

    def is_entrance_gap(a, t):
        # Clear wide opening for Monumental Portal (|x| < 7.2, z < 11.4) so zero shell wall blocks portal
        return math.sin(a) < -0.78 and abs(math.cos(a)) < 0.27 and t < 0.42

    def ensure_face_dir(face, target_dir):
        face.normal_update()
        if face.normal.dot(target_dir) < 0.0:
            face.normal_flip()

    for j in range(n_el):
        for i in range(n_az):
            i2 = (i + 1) % n_az
            am = ((i + 0.5) / float(n_az)) * math.tau
            tm = (j + 0.5) / float(n_el)
            if is_entrance_gap(am, tm):
                continue
            out_dir = Vector((math.cos(am), math.sin(am), 0.35 * tm)).normalized()
            # Inner shell face (normal strictly INWARD)
            fi = bm.faces.new((in_grid[j][i], in_grid[j + 1][i], in_grid[j + 1][i2], in_grid[j][i2]))
            fi.material_index = 0; fi.smooth = True
            ensure_face_dir(fi, -out_dir)
            # Outer shell face (normal strictly OUTWARD, sandstone material slot 1)
            fo = bm.faces.new((out_grid[j][i], out_grid[j][i2], out_grid[j + 1][i2], out_grid[j + 1][i]))
            fo.material_index = 1; fo.smooth = False
            ensure_face_dir(fo, out_dir)

    # Stitch bottom ring (j=0) and Oculus rim (j=n_el) with verified normals
    for i in range(n_az):
        i2 = (i + 1) % n_az
        f_oc = bm.faces.new((in_grid[n_el][i], in_grid[n_el][i2], out_grid[n_el][i2], out_grid[n_el][i]))
        f_oc.material_index = 0; f_oc.smooth = True
        ensure_face_dir(f_oc, Vector((0.0, 0.0, 1.0)))
        am = ((i + 0.5) / float(n_az)) * math.tau
        if not is_entrance_gap(am, 0.02):
            f_bot = bm.faces.new((in_grid[0][i], out_grid[0][i], out_grid[0][i2], in_grid[0][i2]))
            f_bot.material_index = 0; f_bot.smooth = True
            ensure_face_dir(f_bot, Vector((0.0, 0.0, -1.0)))

    # Stitch entrance portal jambs & lintel facing INTO the doorway
    for j in range(n_el):
        for i in range(n_az):
            i2 = (i + 1) % n_az
            am = ((i + 0.5) / float(n_az)) * math.tau
            tm = (j + 0.5) / float(n_el)
            if not is_entrance_gap(am, tm):
                continue
            am_l = ((i - 0.5) / float(n_az)) * math.tau
            am_r = ((i + 1.5) / float(n_az)) * math.tau
            if not is_entrance_gap(am_l, tm):
                fj = bm.faces.new((in_grid[j][i], in_grid[j + 1][i], out_grid[j + 1][i], out_grid[j][i]))
                fj.material_index = 0; fj.smooth = True
                ensure_face_dir(fj, Vector((1.0, 0.0, 0.0)))
            if not is_entrance_gap(am_r, tm):
                fj = bm.faces.new((in_grid[j][i2], out_grid[j][i2], out_grid[j + 1][i2], in_grid[j + 1][i2]))
                fj.material_index = 0; fj.smooth = True
                ensure_face_dir(fj, Vector((-1.0, 0.0, 0.0)))
            tm_up = (j + 1.5) / float(n_el)
            if j + 1 < n_el and not is_entrance_gap(am, tm_up):
                fl = bm.faces.new((in_grid[j + 1][i], out_grid[j + 1][i], out_grid[j + 1][i2], in_grid[j + 1][i2]))
                fl.material_index = 0; fl.smooth = True
                ensure_face_dir(fl, Vector((0.0, 0.0, -1.0)))

    # Keep explicit outward/inward shell normals
    apply_box_uv(bm, 0.14)
    bm.to_mesh(mesh); bm.free()
    export_glb("CAV_Cave_Shell.glb")


# ==============================================================================
# 4. SCULPTED CAVE FLOOR (CENTRAL DAIS + WALKWAYS + SHALLOW POOL BASINS)
# ==============================================================================
def build_cave_floor():
    clear_scene()
    m_floor = make_mat("MAT_CAV_CaveFloor", (0.24, 0.23, 0.21, 1.0), met=0.04, rgh=0.82)
    mesh = bpy.data.meshes.new("CAV_Cave_Floor_Mesh")
    obj = bpy.data.objects.new("CAV_Cave_Floor", mesh)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(m_floor)
    bm = bmesh.new()

    nx, ny = 56, 62
    w, l = 62.0, 72.0
    ox, oy = -31.0, -39.0  # -39..-3 is South entrance apron (+Z in Godot), +33 is North wall

    def smoothstep(e0, e1, x):
        t = max(0.0, min(1.0, (x - e0) / max(1e-5, e1 - e0)))
        return t * t * (3.0 - 2.0 * t)

    grid = []
    for j in range(ny + 1):
        py = oy + (j / float(ny)) * l
        row = []
        for i in range(nx + 1):
            px = ox + (i / float(nx)) * w
            r = math.hypot(px, py)
            # Base uneven rock floor
            n = noise.noise(Vector((px * 0.11, py * 0.11, 2.3))) * 0.28 + noise.noise(Vector((px * 0.28, py * 0.28, 7.1))) * 0.10
            pz = 0.22 + n

            # Central raised Astrolabe dais (r <= 11.5m)
            dais_w = 1.0 - smoothstep(9.2, 12.0, r)
            pz = pz * (1.0 - dais_w) + (0.62 + n * 0.35) * dais_w

            # Walkable South entrance causeway rising smoothly from +0.25m up to +0.92m portal threshold
            south_path_w = (1.0 - smoothstep(4.2, 7.2, abs(px))) * (1.0 - smoothstep(-2.0, 2.0, py))
            if south_path_w > 0.05:
                corridor_t = smoothstep(14.0, 32.8, -py)
                pz = max(pz, 0.24 + n * 0.20 + corridor_t * 0.68)

            # Recessed shallow water basins in flanking East/West/North channels (r 13..23m, away from South causeway)
            if r > 12.2 and r < 24.0 and south_path_w < 0.25:
                pool_env = smoothstep(12.2, 14.2, r) * (1.0 - smoothstep(21.5, 24.0, r)) * (1.0 - south_path_w)
                # Leave rocky bridge islands along X axis (|py| < 3.2)
                bridge_w = 1.0 - smoothstep(2.2, 4.5, abs(py))
                pool_w = pool_env * (1.0 - bridge_w * 0.85)
                pz -= pool_w * 0.62

            # Keep floor strictly inside cave shell except central portal threshold (|px| < 5.6, py in [-34.5..-28])
            if py < -28.0:
                edge_t = smoothstep(28.0, 34.5, -py)
                in_corridor = abs(px) < 5.2
                ramp_sink = 0.88 if in_corridor else -1.85
                pz = pz * (1.0 - edge_t) + ramp_sink * edge_t
            if r > 26.8 and (py >= -28.0 or abs(px) >= 5.6):
                rim_t = smoothstep(26.8, 30.0, r)
                pz = pz * (1.0 - rim_t) - 1.85 * rim_t

            row.append(bm.verts.new((px, py, pz)))
        grid.append(row)

    for j in range(ny):
        for i in range(nx):
            f = bm.faces.new((grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]))
            f.material_index = 0
            f.smooth = True

    # Explicitly orient open floor sheet normals strictly UP (+Z Blender) so floor is never backface-culled
    bm.normal_update()
    for f in bm.faces:
        f.normal_update()
        if f.normal.z < 0.0:
            f.normal_flip()
    apply_box_uv(bm, 0.22)
    bm.to_mesh(mesh); bm.free()
    export_glb("CAV_Cave_Floor.glb")


# ==============================================================================
# 5. STALAGMITES, BOULDERS, MOSS, CRYSTALS & HOLOGRAM PROJECTORS
# ==============================================================================
def build_natural_and_crystal_props():
    # Stalagmite A (tall spire cluster)
    for fname, specs in [
        ("CAV_Stalagmite_A.glb", [(0.0, 0.0, 0.72, 0.16, 4.4), (-0.75, 0.45, 0.52, 0.12, 2.9), (0.68, -0.35, 0.46, 0.11, 2.3)]),
        ("CAV_Stalagmite_B.glb", [(0.0, 0.0, 0.85, 0.24, 2.7), (-0.82, -0.32, 0.55, 0.16, 1.8), (0.72, 0.50, 0.50, 0.15, 1.6)]),
    ]:
        clear_scene()
        m_rock = make_mat("MAT_CAV_CaveRock", (0.25, 0.24, 0.22, 1.0), met=0.02, rgh=0.88)
        mesh = bpy.data.meshes.new(fname + "_Mesh")
        obj = bpy.data.objects.new(fname[:-4], mesh)
        bpy.context.collection.objects.link(obj)
        obj.data.materials.append(m_rock)
        bm = bmesh.new()
        for px, py, r1, r2, h in specs:
            res = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=9, radius1=r1, radius2=r2, depth=h, matrix=Matrix.Translation((px, py, h * 0.46)))
            for v in res["verts"]:
                n = noise.noise(v.co * 1.4 + Vector((px * 3.1, py * 2.7, 1.2)))
                v.co.x += n * 0.14
                v.co.y += n * 0.14
                for f in v.link_faces:
                    f.material_index = 0; f.smooth = True
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        apply_box_uv(bm, 0.35)
        bm.to_mesh(mesh); bm.free()
        export_glb(fname)

    # CAV_Rock_Debris.glb (photogrammetry boulders)
    clear_scene()
    m_rock = make_mat("MAT_CAV_CaveRock", (0.24, 0.23, 0.22, 1.0), met=0.02, rgh=0.90)
    mesh = bpy.data.meshes.new("CAV_Rock_Debris_Mesh")
    obj = bpy.data.objects.new("CAV_Rock_Debris", mesh)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(m_rock)
    bm = bmesh.new()
    rbm = load_ph_rock_bm("sand_rocks_small_01", 260) or load_ph_rock_bm("boulder_01", 240)
    if rbm is not None:
        append_bm_transformed(bm, rbm, (0, 0, -0.1), (0, 0, 12), (1.3, 1.1, 0.95), 0)
        append_bm_transformed(bm, rbm, (1.1, -0.5, -0.1), (8, 5, 78), (0.75, 0.8, 0.65), 0)
        append_bm_transformed(bm, rbm, (-0.9, 0.6, -0.1), (-6, 4, 145), (0.65, 0.6, 0.55), 0)
        rbm.free()
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    apply_box_uv(bm, 0.35)
    bm.to_mesh(mesh); bm.free()
    export_glb("CAV_Rock_Debris.glb")

    # CAV_Moss_Patch.glb
    clear_scene()
    m_moss = make_mat("MAT_CAV_Moss", (0.14, 0.32, 0.14, 1.0), met=0.0, rgh=0.88)
    mesh = bpy.data.meshes.new("CAV_Moss_Patch_Mesh")
    obj = bpy.data.objects.new("CAV_Moss_Patch", mesh)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(m_moss)
    bm = bmesh.new()
    for i in range(6):
        a = (i / 6.0) * math.tau
        rad = 0.55 + (i % 2) * 0.25
        res = bmesh.ops.create_icosphere(bm, subdivisions=2, radius=rad)
        for v in res["verts"]:
            v.co = Vector((v.co.x * 1.4, v.co.y * 1.2, max(0.0, v.co.z * 0.26))) + Vector((math.cos(a) * 0.75, math.sin(a) * 0.75, 0.0))
            for f in v.link_faces:
                f.material_index = 0; f.smooth = True
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    apply_box_uv(bm, 0.6)
    bm.to_mesh(mesh); bm.free()
    export_glb("CAV_Moss_Patch.glb")

    # Crystal Clusters: Small, Medium, Wall
    crystal_defs = [
        ("CAV_Crystal_Small.glb", [(0, 0, 0.22, 1.25, (0, 0, 0)), (0.20, 0.14, 0.15, 0.85, (16, -12, 35)), (-0.18, 0.12, 0.14, 0.75, (-14, 15, 110))]),
        ("CAV_Crystal_Medium.glb", [(0, 0, 0.34, 2.35, (4, -3, 0)), (0.35, 0.22, 0.24, 1.65, (20, -14, 42)), (-0.34, 0.18, 0.22, 1.50, (-18, 16, 125)), (0.10, -0.36, 0.20, 1.25, (-22, -10, 220)), (-0.25, -0.25, 0.16, 0.95, (14, 24, 300))]),
        ("CAV_Crystal_Wall.glb", [(0, 0, 0.42, 3.10, (28, 0, 0)), (0.48, 0.15, 0.30, 2.25, (34, -18, 25)), (-0.45, 0.12, 0.28, 2.15, (32, 20, -25)), (0.20, 0.40, 0.24, 1.75, (12, -14, 65)), (-0.22, -0.35, 0.22, 1.50, (44, 8, 15))]),
    ]
    for fname, shards in crystal_defs:
        clear_scene()
        m_crys = make_mat("MAT_CAV_Crystal", (0.05, 0.95, 1.0, 1.0), met=0.12, rgh=0.10, em=3.8)
        m_base = make_mat("MAT_CAV_CaveRock", (0.20, 0.20, 0.22, 1.0), met=0.04, rgh=0.90)
        mesh = bpy.data.meshes.new(fname + "_Mesh")
        obj = bpy.data.objects.new(fname[:-4], mesh)
        bpy.context.collection.objects.link(obj)
        add_mats(obj, [m_crys, m_base])
        bm = bmesh.new()
        # Stone base
        res_b = bmesh.ops.create_icosphere(bm, subdivisions=2, radius=shards[0][2] * 2.1)
        for v in res_b["verts"]:
            v.co.z = max(-0.08, v.co.z * 0.42)
            for f in v.link_faces:
                f.material_index = 1; f.smooth = True
        # Faceted hexagonal crystal prisms with pointed pyramidal tips
        for px, py, rad, h, rot in shards:
            m = (
                Matrix.Translation((px, py, 0.0))
                @ Matrix.Rotation(math.radians(rot[2]), 4, "Z")
                @ Matrix.Rotation(math.radians(rot[0]), 4, "X")
                @ Matrix.Rotation(math.radians(rot[1]), 4, "Y")
            )
            r_shaft = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=6, radius1=rad, radius2=rad * 0.78, depth=h * 0.76, matrix=m @ Matrix.Translation((0, 0, h * 0.38)))
            r_tip = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=6, radius1=rad * 0.78, radius2=0.015, depth=h * 0.28, matrix=m @ Matrix.Translation((0, 0, h * 0.89)))
            for grp in (r_shaft["verts"], r_tip["verts"]):
                for v in grp:
                    for f in v.link_faces:
                        f.material_index = 0; f.smooth = False  # flat crystal facets!
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        apply_box_uv(bm, 0.5)
        bm.to_mesh(mesh); bm.free()
        export_glb(fname)

    # CAV_Holo_Pedestal.glb
    clear_scene()
    m_stone = make_mat("MAT_CAV_Stone", (0.28, 0.27, 0.25, 1.0), met=0.05, rgh=0.86)
    m_bronze = make_mat("MAT_CAV_AstrolabeBronze", (0.42, 0.31, 0.19, 1.0), met=0.84, rgh=0.38)
    m_glow = make_mat("MAT_CAV_CyanGlow", (0.0, 1.0, 1.0, 1.0), met=0.1, rgh=0.15, em=4.5)
    mesh = bpy.data.meshes.new("CAV_Holo_Pedestal_Mesh")
    obj = bpy.data.objects.new("CAV_Holo_Pedestal", mesh)
    bpy.context.collection.objects.link(obj)
    add_mats(obj, [m_stone, m_bronze, m_glow])
    bm = bmesh.new()
    add_box(bm, (1.45, 1.45, 0.35), (0, 0, 0.175), mat_idx=0, bevel=0.05)
    add_box(bm, (1.05, 1.05, 0.75), (0, 0, 0.72), mat_idx=0, bevel=0.04)
    add_box(bm, (1.28, 1.28, 0.22), (0, 0, 1.18), mat_idx=1, bevel=0.04)
    res_d = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=16, radius1=0.45, radius2=0.35, depth=0.12, matrix=Matrix.Translation((0, 0, 1.32)))
    for v in res_d["verts"]:
        for f in v.link_faces:
            f.material_index = 2; f.smooth = True
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    apply_box_uv(bm, 0.45)
    bm.to_mesh(mesh); bm.free()
    export_glb("CAV_Holo_Pedestal.glb")

    # CAV_Holo_WallEmitter.glb
    clear_scene()
    m_stone = make_mat("MAT_CAV_Stone", (0.28, 0.27, 0.25, 1.0), met=0.05, rgh=0.86)
    m_bronze = make_mat("MAT_CAV_AstrolabeBronze", (0.42, 0.31, 0.19, 1.0), met=0.84, rgh=0.38)
    m_glow = make_mat("MAT_CAV_CyanGlow", (0.0, 1.0, 1.0, 1.0), met=0.1, rgh=0.15, em=4.5)
    mesh = bpy.data.meshes.new("CAV_Holo_WallEmitter_Mesh")
    obj = bpy.data.objects.new("CAV_Holo_WallEmitter", mesh)
    bpy.context.collection.objects.link(obj)
    add_mats(obj, [m_stone, m_bronze, m_glow])
    bm = bmesh.new()
    add_box(bm, (1.75, 0.38, 1.75), (0, 0, 0), mat_idx=0, bevel=0.05)
    res_f = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=8, radius1=0.68, radius2=0.62, depth=0.22, matrix=Matrix.Translation((0, -0.22, 0)) @ Matrix.Rotation(math.radians(90), 4, "X"))
    for v in res_f["verts"]:
        for f in v.link_faces:
            f.material_index = 1; f.smooth = False
    res_l = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=16, radius1=0.42, radius2=0.42, depth=0.12, matrix=Matrix.Translation((0, -0.30, 0)) @ Matrix.Rotation(math.radians(90), 4, "X"))
    for v in res_l["verts"]:
        for f in v.link_faces:
            f.material_index = 2; f.smooth = True
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    apply_box_uv(bm, 0.45)
    bm.to_mesh(mesh); bm.free()
    export_glb("CAV_Holo_WallEmitter.glb")


if __name__ == "__main__":
    build_astrolabe()
    build_modular_arch_kit()
    build_cave_shell()
    build_cave_floor()
    build_natural_and_crystal_props()
    print("[GEN_CAV] All Ancient Cavern GLB assets generated.")
