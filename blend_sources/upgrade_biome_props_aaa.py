"""Upgrades biome tiles and coastal rock clusters in Blender 5.2 using decimated Poly Haven photogrammetry meshes."""

import bpy
import bmesh
import math
import os
from mathutils import Vector, Matrix

ROOT = r"D:\Godot\isabela_scene_test"
PH_CACHE = os.path.join(ROOT, "blend_sources", "polyhaven_cache")
ASSETS = os.path.join(ROOT, "assets")


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name, rgba=(0.5, 0.5, 0.5, 1.0), met=0.1, rgh=0.6, em=0.0):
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


def load_ph_mesh(slug, target_faces=900, mat=None):
    gltf_path = os.path.join(PH_CACHE, slug, f"{slug}_1k.gltf")
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=gltf_path)
    imported = [o for o in bpy.data.objects if o not in before]
    mesh_objs = [o for o in imported if o.type == "MESH" and len(o.data.polygons) > 0]
    for o in imported:
        if o not in mesh_objs:
            bpy.data.objects.remove(o, do_unlink=True)
    if not mesh_objs:
        raise RuntimeError(f"No mesh imported from {gltf_path}")

    bpy.ops.object.select_all(action="DESELECT")
    for o in mesh_objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = mesh_objs[0]
    if len(mesh_objs) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    poly_cnt = len(obj.data.polygons)
    if poly_cnt > target_faces:
        dec = obj.modifiers.new(name="Decimate", type="DECIMATE")
        dec.ratio = max(0.005, float(target_faces) / float(poly_cnt))
        bpy.ops.object.modifier_apply(modifier=dec.name)

    # Center XY at origin and place bottom at Z=0
    verts = [obj.matrix_world @ v.co for v in obj.data.vertices]
    xs = [v.x for v in verts]
    ys = [v.y for v in verts]
    zs = [v.z for v in verts]
    cx = 0.5 * (min(xs) + max(xs))
    cy = 0.5 * (min(ys) + max(ys))
    min_z = min(zs)
    for v in obj.data.vertices:
        v.co -= Vector((cx, cy, min_z))
    obj.data.update()

    if not obj.data.uv_layers:
        obj.data.uv_layers.new(name="UVMap")
    obj.data.materials.clear()
    if mat is not None:
        obj.data.materials.append(mat)
    for p in obj.data.polygons:
        p.use_smooth = True
    return obj


def fit_object_to_box(obj, target_size, center_xy=(0.0, 0.0), base_z=0.0, rot_deg=(0.0, 0.0, 0.0)):
    obj.rotation_euler = (
        math.radians(rot_deg[0]),
        math.radians(rot_deg[1]),
        math.radians(rot_deg[2]),
    )
    bpy.context.view_layer.update()
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)

    verts = [v.co for v in obj.data.vertices]
    xs = [v.x for v in verts]
    ys = [v.y for v in verts]
    zs = [v.z for v in verts]
    sx = max(0.001, max(xs) - min(xs))
    sy = max(0.001, max(ys) - min(ys))
    sz = max(0.001, max(zs) - min(zs))
    scale_v = Vector((target_size[0] / sx, target_size[1] / sy, target_size[2] / sz))
    cx = 0.5 * (min(xs) + max(xs))
    cy = 0.5 * (min(ys) + max(ys))
    mz = min(zs)
    for v in obj.data.vertices:
        rel = Vector((v.co.x - cx, v.co.y - cy, v.co.z - mz))
        v.co = Vector((rel.x * scale_v.x + center_xy[0], rel.y * scale_v.y + center_xy[1], rel.z * scale_v.z + base_z))
    obj.data.update()


def add_prim_box(name, size, center_xy=(0.0, 0.0), base_z=0.0, bevel=0.04, mat=None):
    mesh = bpy.data.meshes.new(name + "_Mesh")
    bm = bmesh.new()
    m = Matrix.Translation((center_xy[0], center_xy[1], base_z + size[2] * 0.5)) @ Matrix.Diagonal((size[0], size[1], size[2], 1.0))
    res = bmesh.ops.create_cube(bm, size=1.0, matrix=m)
    if bevel > 0.0:
        edges = list({e for v in res["verts"] for e in v.link_faces for e in v.link_edges})
        bmesh.ops.bevel(bm, geom=edges, offset=bevel, segments=2, affect="EDGES")
    uv_layer = bm.loops.layers.uv.verify()
    bm.normal_update()
    for f in bm.faces:
        f.smooth = True
        n = f.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for loop in f.loops:
            co = loop.vert.co
            if az >= ax and az >= ay:
                loop[uv_layer].uv = (co.x * 0.3, co.y * 0.3)
            elif ax >= ay and ax >= az:
                loop[uv_layer].uv = (co.y * 0.3, co.z * 0.3)
            else:
                loop[uv_layer].uv = (co.x * 0.3, co.z * 0.3)
    bm.to_mesh(mesh)
    bm.free()
    if mat is not None:
        mesh.materials.append(mat)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def add_prim_cone(name, segs, r1, r2, h, center_xy=(0.0, 0.0), base_z=0.0, rot_z=0.0, mat=None):
    mesh = bpy.data.meshes.new(name + "_Mesh")
    bm = bmesh.new()
    m = Matrix.Translation((center_xy[0], center_xy[1], base_z + h * 0.5)) @ Matrix.Rotation(math.radians(rot_z), 4, "Z")
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r1, radius2=r2, depth=h, matrix=m)
    uv_layer = bm.loops.layers.uv.verify()
    bm.normal_update()
    for f in bm.faces:
        f.smooth = True
        n = f.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for loop in f.loops:
            co = loop.vert.co
            if az >= ax and az >= ay:
                loop[uv_layer].uv = (co.x * 0.3, co.y * 0.3)
            elif ax >= ay and ax >= az:
                loop[uv_layer].uv = (co.y * 0.3, co.z * 0.3)
            else:
                loop[uv_layer].uv = (co.x * 0.3, co.z * 0.3)
    bm.to_mesh(mesh)
    bm.free()
    if mat is not None:
        mesh.materials.append(mat)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def join_and_export(objs, out_path, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    joined = bpy.context.view_layer.objects.active
    joined.name = name
    joined.data.name = name + "_Mesh"
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_materials="EXPORT",
    )


def upgrade_coast_rocks():
    clear_scene()
    m_basalt = make_mat("MAT_CoastBasalt", (0.24, 0.26, 0.30, 1.0), 0.08, 0.42)
    r1 = load_ph_mesh("moon_rock_01", 950, m_basalt)
    fit_object_to_box(r1, (2.6, 2.3, 1.28), (-0.45, 0.05), 0.04, (0, 0, 15))
    r2 = load_ph_mesh("moon_rock_02", 800, m_basalt)
    fit_object_to_box(r2, (2.1, 1.9, 0.98), (1.15, -0.25), 0.04, (0, 0, -40))
    join_and_export([r1, r2], os.path.join(ASSETS, "ENV_CoastProps", "SM_CoastRockCluster.glb"), "SM_CoastRockCluster")


def upgrade_sand_pyramid():
    out = os.path.join(ASSETS, "ENV_SandPyramid")
    def mats():
        return (
            make_mat("MAT_SandstoneRuins", (0.88, 0.72, 0.48, 1.0), 0.03, 0.85),
            make_mat("MAT_SandstoneBlocks", (0.82, 0.66, 0.44, 1.0), 0.04, 0.82),
            make_mat("MAT_GoldCapstone", (1.0, 0.78, 0.22, 1.0), 0.95, 0.16, 0.2),
            make_mat("MAT_DarkRelicMetal", (0.28, 0.24, 0.20, 1.0), 0.74, 0.44),
            make_mat("MAT_SciFiCyan", (0.20, 0.92, 1.0, 1.0), 0.1, 0.14, 2.8),
        )

    # TILE_Open: small photogrammetry sand rocks near corners
    clear_scene()
    m_ruin, m_blk, m_gold, m_met, m_cyan = mats()
    r1 = load_ph_mesh("sand_rocks_small_01", 320, m_ruin)
    fit_object_to_box(r1, (1.1, 0.9, 0.16), (-1.75, 1.45), -0.01, (0, 0, 22))
    r2 = load_ph_mesh("sand_rocks_small_01", 280, m_blk)
    fit_object_to_box(r2, (0.95, 0.8, 0.14), (1.65, -1.55), -0.01, (0, 0, -110))
    join_and_export([r1, r2], os.path.join(out, "TILE_Open.glb"), "TILE_Open")

    # TILE_CoverLow: carved sandstone relic wall + desert boulder cluster
    clear_scene()
    m_ruin, m_blk, m_gold, m_met, m_cyan = mats()
    objs = [
        add_prim_box("Base", (3.6, 1.15, 0.92), (0.0, 0.0), 0.0, 0.05, m_blk),
        add_prim_box("Cap", (3.4, 0.95, 0.22), (0.0, 0.0), 0.88, 0.03, m_ruin),
        add_prim_box("Trim", (2.6, 1.20, 0.10), (0.0, 0.0), 0.68, 0.01, m_cyan),
    ]
    b1 = load_ph_mesh("namaqualand_boulder_02", 650, m_ruin)
    fit_object_to_box(b1, (1.45, 1.25, 1.12), (-1.25, 0.05), 0.0, (0, 0, 35))
    objs.append(b1)
    join_and_export(objs, os.path.join(out, "TILE_CoverLow.glb"), "TILE_CoverLow")

    # TILE_Pillar: stepped obelisk + photogrammetry sandstone boulders around base
    clear_scene()
    m_ruin, m_blk, m_gold, m_met, m_cyan = mats()
    objs = [
        add_prim_box("Plinth", (1.92, 1.92, 0.65), (0.0, 0.0), 0.0, 0.05, m_blk),
        add_prim_cone("Shaft", 4, 0.82, 0.56, 4.35, (0.0, 0.0), 0.62, 45.0, m_ruin),
        add_prim_cone("Apex", 4, 0.56, 0.02, 1.05, (0.0, 0.0), 4.95, 45.0, m_gold),
        add_prim_box("Brazier", (1.40, 1.40, 0.24), (0.0, 0.0), 0.62, 0.02, m_met),
    ]
    join_and_export(objs, os.path.join(out, "TILE_Pillar.glb"), "TILE_Pillar")

    # TILE_WallStraight: weathered sandstone fortress wall + carved buttresses
    clear_scene()
    m_ruin, m_blk, m_gold, m_met, m_cyan = mats()
    objs = [
        add_prim_box("WallBody", (6.0, 1.18, 2.38), (0.0, 0.0), 0.0, 0.04, m_blk),
        add_prim_box("WallCoping", (6.0, 1.32, 0.24), (0.0, 0.0), 2.32, 0.03, m_ruin),
        add_prim_box("RuneStrip", (5.8, 1.24, 0.11), (0.0, 0.0), 1.80, 0.01, m_cyan),
    ]
    for sx in (-2.2, 2.2):
        b = load_ph_mesh("sand_rocks_small_01", 320, m_ruin)
        fit_object_to_box(b, (1.1, 1.34, 1.05), (sx, 0.0), 0.0, (0, 0, sx * 30.0))
        objs.append(b)
    join_and_export(objs, os.path.join(out, "TILE_WallStraight.glb"), "TILE_WallStraight")

    # TILE_WallCorner: L-shaped sandstone bastion (+X and -Y in Blender -> +X and -Z in Godot; keep -X/+Y SW quadrant clear!)
    clear_scene()
    m_ruin, m_blk, m_gold, m_met, m_cyan = mats()
    objs = [
        add_prim_box("ArmX", (3.0, 1.18, 2.45), (1.5, 0.0), 0.0, 0.04, m_blk),
        add_prim_box("ArmY", (1.18, 3.0, 2.45), (0.0, 1.5), 0.0, 0.04, m_blk),
        add_prim_box("Bastion", (1.65, 1.65, 3.40), (0.0, 0.0), 0.0, 0.05, m_ruin),
        add_prim_cone("BastionTop", 4, 0.95, 0.05, 0.95, (0.0, 0.0), 3.38, 45.0, m_gold),
    ]
    join_and_export(objs, os.path.join(out, "TILE_WallCorner.glb"), "TILE_WallCorner")

    # TILE_Arch: monumental temple gateway (open center |x| < 1.32, height < 3.6)
    clear_scene()
    m_ruin, m_blk, m_gold, m_met, m_cyan = mats()
    objs = [
        add_prim_box("PierL", (1.28, 1.32, 3.95), (-2.36, 0.0), 0.0, 0.05, m_blk),
        add_prim_box("PierR", (1.28, 1.32, 3.95), (2.36, 0.0), 0.0, 0.05, m_blk),
        add_prim_box("Lintel", (6.0, 1.44, 0.95), (0.0, 0.0), 3.92, 0.05, m_ruin),
        add_prim_box("GoldFrieze", (5.6, 1.48, 0.22), (0.0, 0.0), 4.82, 0.02, m_gold),
    ]
    join_and_export(objs, os.path.join(out, "TILE_Arch.glb"), "TILE_Arch")


def upgrade_cryo_glacier():
    out = os.path.join(ASSETS, "ENV_CryoGlacier")
    def mats():
        return (
            make_mat("MAT_GlacierMountain", (0.76, 0.85, 0.94, 1.0), 0.04, 0.65),
            make_mat("MAT_DeepGlacierIce", (0.34, 0.72, 0.92, 1.0), 0.06, 0.22),
            make_mat("MAT_CryoCrystal", (0.16, 0.96, 1.0, 1.0), 0.08, 0.12, 4.2),
        )

    clear_scene()
    m_rock, m_ice, m_crys = mats()
    r1 = load_ph_mesh("moon_rock_02", 320, m_rock)
    fit_object_to_box(r1, (0.95, 0.85, 0.28), (1.75, -1.55), -0.02, (0, 0, 20))
    c1 = add_prim_cone("Crys1", 6, 0.22, 0.02, 0.44, (1.85, -1.50), 0.05, 12.0, m_crys)
    join_and_export([r1, c1], os.path.join(out, "TILE_Open.glb"), "TILE_Open")

    clear_scene()
    m_rock, m_ice, m_crys = mats()
    r1 = load_ph_mesh("moon_rock_02", 700, m_rock)
    fit_object_to_box(r1, (2.4, 1.55, 1.38), (-0.55, 0.0), -0.05, (0, 0, 28))
    r2 = load_ph_mesh("moon_rock_01", 600, m_ice)
    fit_object_to_box(r2, (1.85, 1.45, 1.22), (0.85, 0.05), -0.05, (0, 0, -48))
    c1 = add_prim_cone("Crys1", 6, 0.28, 0.03, 1.55, (0.2, 0.1), 0.15, 15.0, m_crys)
    join_and_export([r1, r2, c1], os.path.join(out, "TILE_CoverLow.glb"), "TILE_CoverLow")

    clear_scene()
    m_rock, m_ice, m_crys = mats()
    r1 = load_ph_mesh("moon_rock_01", 800, m_rock)
    fit_object_to_box(r1, (2.5, 2.5, 1.8), (0.0, 0.0), -0.05, (0, 0, 14))
    sp = add_prim_cone("IceSpire", 6, 1.05, 0.18, 5.4, (0.0, 0.0), 0.6, 22.0, m_ice)
    c1 = add_prim_cone("CoreCrys", 6, 0.45, 0.04, 3.6, (0.55, -0.35), 0.4, 5.0, m_crys)
    join_and_export([r1, sp, c1], os.path.join(out, "TILE_Pillar.glb"), "TILE_Pillar")

    clear_scene()
    m_rock, m_ice, m_crys = mats()
    objs = []
    for sx, slug, w, h in [(-1.85, "moon_rock_01", 2.3, 2.45), (0.0, "moon_rock_02", 2.4, 2.68), (1.85, "moon_rock_01", 2.3, 2.35)]:
        o = load_ph_mesh(slug, 650, m_rock)
        fit_object_to_box(o, (w, 1.65, h), (sx, 0.0), -0.05, (0, 0, sx * 35.0))
        objs.append(o)
    objs.append(add_prim_cone("CrysShard", 6, 0.36, 0.03, 2.1, (0.0, 0.2), 0.4, 0.0, m_crys))
    join_and_export(objs, os.path.join(out, "TILE_WallStraight.glb"), "TILE_WallStraight")

    clear_scene()
    m_rock, m_ice, m_crys = mats()
    objs = []
    for cx, cy, w, d, h in [(1.5, 0.0, 2.9, 1.6, 2.85), (0.0, 1.5, 1.6, 2.9, 2.85), (0.0, 0.0, 2.0, 2.0, 3.55)]:
        o = load_ph_mesh("moon_rock_02", 650, m_rock)
        fit_object_to_box(o, (w, d, h), (cx, cy), -0.04, (0, 0, (cx + cy) * 20.0))
        objs.append(o)
    objs.append(add_prim_cone("CornerCrys", 6, 0.48, 0.04, 3.1, (0.2, 0.2), 0.4, 15.0, m_crys))
    join_and_export(objs, os.path.join(out, "TILE_WallCorner.glb"), "TILE_WallCorner")

    clear_scene()
    m_rock, m_ice, m_crys = mats()
    pL = load_ph_mesh("moon_rock_02", 650, m_rock)
    fit_object_to_box(pL, (1.45, 1.55, 4.1), (-2.28, 0.0), -0.04, (0, 0, 10))
    pR = load_ph_mesh("moon_rock_01", 650, m_rock)
    fit_object_to_box(pR, (1.45, 1.55, 4.1), (2.28, 0.0), -0.04, (0, 0, -25))
    top = load_ph_mesh("moon_rock_02", 650, m_ice)
    fit_object_to_box(top, (6.0, 1.6, 1.25), (0.0, 0.0), 3.78, (0, 0, 90))
    crys = add_prim_cone("KeyCrys", 6, 0.42, 0.03, 1.8, (0.0, 0.0), 3.85, 0.0, m_crys)
    join_and_export([pL, pR, top, crys], os.path.join(out, "TILE_Arch.glb"), "TILE_Arch")


def upgrade_volcanic_caldera():
    out = os.path.join(ASSETS, "ENV_VolcanicCaldera")
    def mats():
        return (
            make_mat("MAT_ObsidianRock", (0.14, 0.10, 0.10, 1.0), 0.14, 0.56),
            make_mat("MAT_BasaltRock", (0.22, 0.15, 0.14, 1.0), 0.10, 0.68),
            make_mat("MAT_MagmaGlow", (1.0, 0.46, 0.06, 1.0), 0.1, 0.20, 5.4),
        )

    clear_scene()
    m_obs, m_bas, m_mag = mats()
    r1 = load_ph_mesh("moon_rock_02", 320, m_bas)
    fit_object_to_box(r1, (0.95, 0.80, 0.18), (-1.70, 1.50), -0.01, (0, 0, 40))
    join_and_export([r1], os.path.join(out, "TILE_Open.glb"), "TILE_Open")

    clear_scene()
    m_obs, m_bas, m_mag = mats()
    r1 = load_ph_mesh("moon_rock_01", 700, m_obs)
    fit_object_to_box(r1, (2.2, 1.35, 1.24), (-0.45, 0.0), 0.0, (0, 0, 18))
    r2 = load_ph_mesh("moon_rock_02", 650, m_bas)
    fit_object_to_box(r2, (1.8, 1.25, 1.05), (0.82, -0.08), 0.0, (0, 0, -52))
    vein = add_prim_box("MagmaVein", (2.1, 0.24, 0.12), (0.0, 0.0), 0.02, 0.0, m_mag)
    join_and_export([r1, r2, vein], os.path.join(out, "TILE_CoverLow.glb"), "TILE_CoverLow")

    clear_scene()
    m_obs, m_bas, m_mag = mats()
    objs = []
    for ox, oy, r, h, m in [(0.0, 0.0, 0.68, 4.75, m_bas), (0.78, 0.34, 0.54, 3.6, m_obs), (-0.76, 0.38, 0.50, 3.2, m_bas), (0.15, -0.78, 0.52, 2.8, m_obs)]:
        objs.append(add_prim_cone(f"Col_{ox}", 6, r, r * 0.92, h, (ox, oy), 0.0, 12.0, m))
    rb = load_ph_mesh("moon_rock_01", 700, m_obs)
    fit_object_to_box(rb, (2.6, 2.3, 1.65), (0.0, 0.0), 0.0, (0, 0, 30))
    objs.append(rb)
    objs.append(add_prim_cone("MagmaCore", 6, 0.42, 0.16, 1.2, (0.0, 0.0), 3.6, 0.0, m_mag))
    join_and_export(objs, os.path.join(out, "TILE_Pillar.glb"), "TILE_Pillar")

    clear_scene()
    m_obs, m_bas, m_mag = mats()
    objs = []
    for sx, slug, w, h in [(-1.9, "moon_rock_01", 2.25, 2.55), (0.0, "moon_rock_02", 2.35, 2.72), (1.9, "moon_rock_01", 2.25, 2.42)]:
        o = load_ph_mesh(slug, 650, m_obs if sx != 0 else m_bas)
        fit_object_to_box(o, (w, 1.38, h), (sx, 0.0), 0.0, (0, 0, sx * 42.0))
        objs.append(o)
    objs.append(add_prim_box("LavaSeam", (5.4, 0.30, 0.18), (0.0, 0.0), 0.95, 0.0, m_mag))
    join_and_export(objs, os.path.join(out, "TILE_WallStraight.glb"), "TILE_WallStraight")

    clear_scene()
    m_obs, m_bas, m_mag = mats()
    objs = []
    for cx, cy, w, d, h in [(1.5, 0.0, 2.8, 1.4, 2.9), (0.0, 1.5, 1.4, 2.8, 2.9), (0.0, 0.0, 1.6, 1.6, 3.35)]:
        o = load_ph_mesh("moon_rock_02", 600, m_bas)
        fit_object_to_box(o, (w, d, h), (cx, cy), 0.0, (0, 0, cx * 25.0))
        objs.append(o)
    join_and_export(objs, os.path.join(out, "TILE_WallCorner.glb"), "TILE_WallCorner")

    clear_scene()
    m_obs, m_bas, m_mag = mats()
    pL = load_ph_mesh("moon_rock_01", 650, m_obs)
    fit_object_to_box(pL, (1.42, 1.45, 4.05), (-2.30, 0.0), 0.0, (0, 0, 18))
    pR = load_ph_mesh("moon_rock_02", 650, m_bas)
    fit_object_to_box(pR, (1.42, 1.45, 4.05), (2.30, 0.0), 0.0, (0, 0, -28))
    top = load_ph_mesh("moon_rock_01", 650, m_obs)
    fit_object_to_box(top, (6.0, 1.52, 1.15), (0.0, 0.0), 3.72, (0, 0, 90))
    vein = add_prim_box("ArchMagma", (4.8, 0.42, 0.24), (0.0, 0.0), 4.10, 0.0, m_mag)
    join_and_export([pL, pR, top, vein], os.path.join(out, "TILE_Arch.glb"), "TILE_Arch")


def upgrade_mothership_interior():
    out = os.path.join(ASSETS, "ENV_MothershipInterior")
    def mats():
        return (
            make_mat("MAT_DeckMetal", (0.48, 0.54, 0.64, 1.0), 0.80, 0.36),
            make_mat("MAT_HullArmor", (0.58, 0.66, 0.78, 1.0), 0.76, 0.38),
            make_mat("MAT_DarkTitanium", (0.34, 0.40, 0.48, 1.0), 0.84, 0.32),
            make_mat("MAT_ReactorCyan", (0.14, 0.88, 1.0, 1.0), 0.1, 0.15, 2.6),
            make_mat("MAT_WarningAmber", (1.0, 0.48, 0.10, 1.0), 0.1, 0.18, 2.4),
        )

    clear_scene()
    m_deck, m_hull, m_ti, m_cyan, m_amb = mats()
    plate = add_prim_box("DeckVent", (2.35, 0.42, 0.03), (0.0, 1.80), 0.0, 0.005, m_ti)
    join_and_export([plate], os.path.join(out, "TILE_Open.glb"), "TILE_Open")

    clear_scene()
    m_deck, m_hull, m_ti, m_cyan, m_amb = mats()
    c1 = load_ph_mesh("old_military_crate", 750, m_hull)
    fit_object_to_box(c1, (1.65, 0.98, 1.18), (-0.65, 0.0), 0.0, (0, 0, 0))
    c2 = load_ph_mesh("old_military_crate", 750, m_ti)
    fit_object_to_box(c2, (1.35, 0.92, 0.92), (0.95, 0.0), 0.0, (0, 0, 90))
    strip = add_prim_box("CoverLight", (3.2, 1.04, 0.10), (0.0, 0.0), 0.82, 0.01, m_cyan)
    join_and_export([c1, c2, strip], os.path.join(out, "TILE_CoverLow.glb"), "TILE_CoverLow")

    clear_scene()
    m_deck, m_hull, m_ti, m_cyan, m_amb = mats()
    objs = [
        add_prim_box("Base", (2.10, 2.10, 0.55), (0.0, 0.0), 0.0, 0.04, m_ti),
        add_prim_box("Core", (1.42, 1.42, 4.30), (0.0, 0.0), 0.52, 0.05, m_hull),
        add_prim_box("ReactorBand", (1.50, 1.50, 0.42), (0.0, 0.0), 2.35, 0.02, m_cyan),
    ]
    pipes = load_ph_mesh("modular_industrial_pipes_01", 850, m_deck)
    fit_object_to_box(pipes, (1.85, 1.85, 3.8), (0.0, 0.0), 0.55, (0, 90, 0))
    objs.append(pipes)
    join_and_export(objs, os.path.join(out, "TILE_Pillar.glb"), "TILE_Pillar")

    clear_scene()
    m_deck, m_hull, m_ti, m_cyan, m_amb = mats()
    objs = [
        add_prim_box("Bulkhead", (6.0, 1.02, 2.48), (0.0, 0.0), 0.0, 0.04, m_hull),
        add_prim_box("BasePlinth", (6.0, 1.12, 0.36), (0.0, 0.0), 0.0, 0.02, m_ti),
        add_prim_box("GlowBand", (5.8, 1.06, 0.14), (0.0, 0.0), 1.85, 0.01, m_cyan),
    ]
    pipes = load_ph_mesh("modular_industrial_pipes_01", 750, m_deck)
    fit_object_to_box(pipes, (5.4, 1.10, 0.68), (0.0, 0.0), 0.85, (0, 0, 0))
    objs.append(pipes)
    join_and_export(objs, os.path.join(out, "TILE_WallStraight.glb"), "TILE_WallStraight")

    clear_scene()
    m_deck, m_hull, m_ti, m_cyan, m_amb = mats()
    objs = [
        add_prim_box("ArmX", (3.0, 1.02, 2.55), (1.5, 0.0), 0.0, 0.04, m_hull),
        add_prim_box("ArmY", (1.02, 3.0, 2.55), (0.0, 1.5), 0.0, 0.04, m_hull),
        add_prim_box("CornerTower", (1.65, 1.65, 3.30), (0.0, 0.0), 0.0, 0.05, m_ti),
        add_prim_box("CornerLight", (1.70, 1.70, 0.22), (0.0, 0.0), 2.75, 0.01, m_cyan),
    ]
    join_and_export(objs, os.path.join(out, "TILE_WallCorner.glb"), "TILE_WallCorner")

    clear_scene()
    m_deck, m_hull, m_ti, m_cyan, m_amb = mats()
    objs = [
        add_prim_box("PierL", (1.28, 1.32, 3.92), (-2.34, 0.0), 0.0, 0.05, m_ti),
        add_prim_box("PierR", (1.28, 1.32, 3.92), (2.34, 0.0), 0.0, 0.05, m_ti),
        add_prim_box("Header", (5.95, 1.38, 0.82), (0.0, 0.0), 3.90, 0.05, m_hull),
        add_prim_box("LightStrip", (5.5, 1.42, 0.16), (0.0, 0.0), 4.18, 0.01, m_cyan),
    ]
    join_and_export(objs, os.path.join(out, "TILE_Arch.glb"), "TILE_Arch")


if __name__ == "__main__":
    upgrade_coast_rocks()
    upgrade_sand_pyramid()
    upgrade_cryo_glacier()
    upgrade_volcanic_caldera()
    upgrade_mothership_interior()
    print("BLENDER_AAA_UPGRADE_OK")
