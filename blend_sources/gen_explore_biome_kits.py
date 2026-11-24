"""Generates all 27 modular Explore Mode biome/POI/city/dungeon GLB kits in assets/ENV_ExploreBiomes/."""

import bpy
import bmesh
import math
import os
from mathutils import Vector, Matrix, noise

OUT_DIR = r"D:\Godot\isabela_scene_test\assets\ENV_ExploreBiomes"


def make_mat(name, rgba, metallic=0.1, roughness=0.7, emission=0.0):
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name=name)
    m.use_nodes = True
    bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = rgba
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if emission > 0.0:
        bsdf.inputs["Emission Color"].default_value = rgba
        bsdf.inputs["Emission Strength"].default_value = emission
    return m


def new_mesh_scene(name, mats_fn):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mesh = bpy.data.meshes.new(name + "_Mesh")
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    for m in mats_fn():
        obj.data.materials.append(m)
    return obj, mesh, bmesh.new()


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


def finalize_and_export(obj, mesh, bm, filename, uv_scale=0.35):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    apply_box_uv(bm, uv_scale=uv_scale)
    bm.to_mesh(mesh)
    bm.free()
    os.makedirs(OUT_DIR, exist_ok=True)
    out_path = os.path.join(OUT_DIR, filename)
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        use_selection=False,
        export_materials="EXPORT",
        export_yup=True,
    )
    print(f"[GEN_EXP] Exported {filename}")


def add_box(bm, size, pos, rot=(0, 0, 0), mat_idx=0, bevel=0.03, smooth=True):
    sx, sy, sz = size
    m = (
        Matrix.Translation(Vector(pos))
        @ Matrix.Rotation(math.radians(rot[2]), 4, "Z")
        @ Matrix.Rotation(math.radians(rot[0]), 4, "X")
        @ Matrix.Rotation(math.radians(rot[1]), 4, "Y")
        @ Matrix.Diagonal(Vector((sx, sy, sz, 1.0)))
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


def add_cone(bm, segs, r1, r2, h, pos, rot=(0, 0, 0), mat_idx=0, smooth=True):
    m = (
        Matrix.Translation(Vector(pos))
        @ Matrix.Rotation(math.radians(rot[2]), 4, "Z")
        @ Matrix.Rotation(math.radians(rot[0]), 4, "X")
        @ Matrix.Rotation(math.radians(rot[1]), 4, "Y")
    )
    res = bmesh.ops.create_cone(
        bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r1, radius2=r2, depth=h, matrix=m
    )
    for v in res["verts"]:
        for f in v.link_faces:
            f.material_index = mat_idx
            f.smooth = smooth
    return res["verts"]


def add_rock(bm, radius, pos, scale=(1, 1, 1), seed=1, mat_idx=0, subdivs=2, amp=0.30, smooth=True):
    res = bmesh.ops.create_icosphere(bm, subdivisions=subdivs, radius=radius)
    off = Vector((seed * 3.17, seed * 1.93, seed * 5.41))
    for v in res["verts"]:
        p = v.co * 1.2 + off
        n = noise.noise(p) + 0.4 * noise.noise(p * 2.4)
        v.co = Vector((v.co.x * scale[0], v.co.y * scale[1], v.co.z * scale[2])) * (1.0 + n * amp)
        if v.co.z < -radius * scale[2] * 0.4:
            v.co.z = -radius * scale[2] * 0.4
        v.co += Vector(pos)
        for f in v.link_faces:
            f.material_index = mat_idx
            f.smooth = smooth


def add_curved_trunk(bm, pts, r_bot, r_top, segs=7, mat_idx=0):
    rings = []
    n = len(pts)
    for i, p in enumerate(pts):
        t = i / float(max(1, n - 1))
        rad = r_bot * (1.0 - t) + r_top * t
        tang = (pts[min(n - 1, i + 1)] - pts[max(0, i - 1)]).normalized()
        up = Vector((0, 0, 1)) if abs(tang.z) < 0.92 else Vector((1, 0, 0))
        side = tang.cross(up).normalized()
        binorm = side.cross(tang).normalized()
        ring = []
        for s in range(segs):
            a = (s / float(segs)) * math.tau
            ring.append(bm.verts.new(p + (side * math.cos(a) + binorm * math.sin(a)) * rad))
        rings.append(ring)
    for i in range(len(rings) - 1):
        for s in range(segs):
            s2 = (s + 1) % segs
            f = bm.faces.new((rings[i][s], rings[i][s2], rings[i + 1][s2], rings[i + 1][s]))
            f.material_index = mat_idx
            f.smooth = True
    f_top = bm.faces.new(rings[-1])
    f_top.material_index = mat_idx


# ==============================================================================
# PHASE 1: BIOME PRIMITIVES (15 GLBs)
# ==============================================================================
def build_phase1_assets():
    # 1. EXP_Palm_Tree.glb (thick segmented trunk + 15 multi-tiered arched pinnate fronds)
    def palm_mats():
        return [
            make_mat("MAT_EXP_Bark", (0.44, 0.29, 0.17, 1.0), 0.0, 0.88),
            make_mat("MAT_EXP_FoliagePalm", (0.24, 0.48, 0.18, 1.0), 0.0, 0.68),
        ]
    obj, mesh, bm = new_mesh_scene("EXP_Palm_Tree", palm_mats)
    trunk_pts = [
        Vector((0.0, 0.0, 0.0)),
        Vector((0.18, 0.08, 1.6)),
        Vector((0.52, 0.18, 3.4)),
        Vector((0.86, 0.24, 5.2)),
        Vector((1.05, 0.28, 7.0)),
        Vector((1.12, 0.30, 8.2)),
    ]
    add_curved_trunk(bm, trunk_pts, 0.44, 0.20, segs=9, mat_idx=0)
    top = trunk_pts[-1]
    # Crown bulb + 3 tiers of arched feather-leaf palm fronds (15 total)
    add_rock(bm, 0.34, top, (1.0, 1.0, 1.15), seed=4, mat_idx=0, subdivs=1, amp=0.14)
    tiers = [
        (5, 0.15, 0.92, 2.6, 0.10),   # upper upright crown fronds
        (6, 0.55, 0.48, 3.5, -0.75),  # mid spreading fronds
        (5, 0.95, 0.10, 3.7, -1.45),  # lower drooping fronds
    ]
    for cnt, ang_off, lift_z, reach, drop_z in tiers:
        for k in range(cnt):
            ang = ang_off + k * (math.tau / float(cnt))
            dx, dy = math.cos(ang), math.sin(ang)
            side = Vector((-dy, dx, 0.0))
            pts = [
                top,
                top + Vector((dx * reach * 0.32, dy * reach * 0.32, lift_z)),
                top + Vector((dx * reach * 0.68, dy * reach * 0.68, lift_z * 0.45 + drop_z * 0.35)),
                top + Vector((dx * reach, dy * reach, drop_z)),
            ]
            # Central frond spine + pinnate serrated leaflet strip
            prev_l, prev_r = None, None
            segs_f = 7
            for s in range(segs_f + 1):
                t = s / float(segs_f)
                # Quadratic/cubic blend along pts
                idx = min(2, int(t * 3.0))
                lt = (t * 3.0) - idx
                p = pts[idx].lerp(pts[idx + 1], lt)
                w = 0.68 * math.sin(t * math.pi) * (1.0 - 0.18 * (s % 2))
                droop = 0.14 * (s % 2)
                vl = bm.verts.new(p - side * w - Vector((0, 0, droop)))
                vc = bm.verts.new(p + Vector((0, 0, 0.06)))
                vr = bm.verts.new(p + side * w - Vector((0, 0, droop)))
                if prev_l is not None:
                    f1 = bm.faces.new((prev_l, prev_c, vc, vl))
                    f2 = bm.faces.new((prev_c, prev_r, vr, vc))
                    f1.material_index = 1; f1.smooth = True
                    f2.material_index = 1; f2.smooth = True
                prev_l, prev_c, prev_r = vl, vc, vr
    finalize_and_export(obj, mesh, bm, "EXP_Palm_Tree.glb", 0.4)

    # 2. EXP_Oasis_Reeds.glb
    def reed_mats():
        return [
            make_mat("MAT_EXP_FoliageGrass", (0.28, 0.50, 0.20, 1.0), 0.0, 0.75),
            make_mat("MAT_EXP_Bark", (0.38, 0.22, 0.10, 1.0), 0.0, 0.85),
        ]
    obj, mesh, bm = new_mesh_scene("EXP_Oasis_Reeds", reed_mats)
    for k in range(9):
        a = k * (math.tau / 9.0)
        r = 0.15 + (k % 3) * 0.18
        bx, by = math.cos(a) * r, math.sin(a) * r
        h = 1.15 + (k % 4) * 0.25
        lean_x, lean_y = math.cos(a) * 0.22, math.sin(a) * 0.22
        add_curved_trunk(bm, [Vector((bx, by, 0.0)), Vector((bx + lean_x * 0.4, by + lean_y * 0.4, h * 0.5)), Vector((bx + lean_x, by + lean_y, h))], 0.04, 0.018, segs=5, mat_idx=0)
        if k % 2 == 0:
            add_cone(bm, 6, 0.045, 0.042, 0.22, (bx + lean_x * 0.88, by + lean_y * 0.88, h * 0.88), (0, 0, 0), mat_idx=1)
    finalize_and_export(obj, mesh, bm, "EXP_Oasis_Reeds.glb", 0.5)

    # 3. EXP_Pyramid_Landmark.glb
    def pyr_mats():
        return [
            make_mat("MAT_EXP_Sandstone", (0.76, 0.58, 0.34, 1.0), 0.02, 0.86),
            make_mat("MAT_EXP_Gold", (1.0, 0.78, 0.22, 1.0), 0.92, 0.18, emission=0.8),
        ]
    obj, mesh, bm = new_mesh_scene("EXP_Pyramid_Landmark", pyr_mats)
    add_cone(bm, 4, 16.0, 2.8, 13.5, (0, 0, 6.75), (0, 0, 45), mat_idx=0, smooth=False)
    add_cone(bm, 4, 2.85, 0.05, 3.2, (0, 0, 15.1), (0, 0, 45), mat_idx=1, smooth=False)
    add_box(bm, (6.0, 3.2, 2.4), (0, -11.8, 1.2), (0, 0, 0), mat_idx=0, bevel=0.05, smooth=False)
    finalize_and_export(obj, mesh, bm, "EXP_Pyramid_Landmark.glb", 0.15)

    # 4. EXP_Sandstone_Obelisk.glb
    def ob_mats():
        return [
            make_mat("MAT_EXP_Sandstone", (0.72, 0.54, 0.30, 1.0), 0.03, 0.84),
            make_mat("MAT_EXP_CyanGlow", (0.20, 0.90, 1.0, 1.0), 0.1, 0.15, emission=2.6),
        ]
    obj, mesh, bm = new_mesh_scene("EXP_Sandstone_Obelisk", ob_mats)
    add_box(bm, (2.2, 2.2, 0.9), (0, 0, 0.45), (0, 0, 0), mat_idx=0, bevel=0.06, smooth=False)
    add_cone(bm, 4, 1.15, 0.62, 7.2, (0, 0, 4.5), (0, 0, 45), mat_idx=0, smooth=False)
    add_cone(bm, 4, 0.63, 0.04, 1.1, (0, 0, 8.65), (0, 0, 45), mat_idx=1, smooth=False)
    finalize_and_export(obj, mesh, bm, "EXP_Sandstone_Obelisk.glb", 0.25)

    # 5. EXP_Pine_Tree.glb
    def pine_mats():
        return [
            make_mat("MAT_EXP_Bark", (0.34, 0.22, 0.14, 1.0), 0.0, 0.90),
            make_mat("MAT_EXP_FoliagePine", (0.14, 0.34, 0.14, 1.0), 0.0, 0.78),
        ]
    obj, mesh, bm = new_mesh_scene("EXP_Pine_Tree", pine_mats)
    add_cone(bm, 7, 0.38, 0.14, 5.2, (0, 0, 2.6), mat_idx=0)
    for tier_z, r_base, h_cone in [(2.4, 2.2, 2.6), (4.0, 1.75, 2.3), (5.4, 1.25, 2.0), (6.6, 0.78, 1.6)]:
        add_cone(bm, 8, r_base, 0.08, h_cone, (0, 0, tier_z + h_cone * 0.5), (0, 0, tier_z * 12), mat_idx=1, smooth=False)
    finalize_and_export(obj, mesh, bm, "EXP_Pine_Tree.glb", 0.35)

    # 6. EXP_Forest_Bush.glb
    def bush_mats():
        return [make_mat("MAT_EXP_FoliageGrass", (0.18, 0.40, 0.15, 1.0), 0.0, 0.80)]
    obj, mesh, bm = new_mesh_scene("EXP_Forest_Bush", bush_mats)
    add_rock(bm, 0.75, (0.0, 0.0, 0.42), (1.25, 1.15, 0.80), seed=11, mat_idx=0, subdivs=2, amp=0.28)
    add_rock(bm, 0.58, (0.55, 0.35, 0.32), (1.1, 1.0, 0.75), seed=12, mat_idx=0, subdivs=2, amp=0.25)
    add_rock(bm, 0.52, (-0.48, -0.32, 0.28), (1.0, 1.1, 0.72), seed=13, mat_idx=0, subdivs=2, amp=0.25)
    finalize_and_export(obj, mesh, bm, "EXP_Forest_Bush.glb", 0.45)

    # 7. EXP_Mossy_Boulder.glb
    def mossy_mats():
        return [
            make_mat("MAT_EXP_RockDark", (0.30, 0.32, 0.30, 1.0), 0.04, 0.86),
            make_mat("MAT_EXP_FoliageGrass", (0.20, 0.42, 0.16, 1.0), 0.0, 0.82),
        ]
    obj, mesh, bm = new_mesh_scene("EXP_Mossy_Boulder", mossy_mats)
    add_rock(bm, 1.35, (0.0, 0.0, 0.62), (1.30, 1.10, 0.78), seed=21, mat_idx=0, subdivs=2, amp=0.30)
    add_rock(bm, 0.85, (1.05, 0.45, 0.38), (1.1, 0.95, 0.68), seed=22, mat_idx=0, subdivs=2, amp=0.25)
    add_rock(bm, 0.65, (-0.2, 0.1, 1.12), (1.25, 1.15, 0.30), seed=23, mat_idx=1, subdivs=2, amp=0.20)
    finalize_and_export(obj, mesh, bm, "EXP_Mossy_Boulder.glb", 0.4)

    # 8. EXP_Frozen_Pine.glb
    def fpine_mats():
        return [
            make_mat("MAT_EXP_Bark", (0.28, 0.22, 0.18, 1.0), 0.0, 0.88),
            make_mat("MAT_EXP_Snow", (0.86, 0.94, 1.0, 1.0), 0.02, 0.72),
            make_mat("MAT_EXP_FoliagePine", (0.12, 0.24, 0.22, 1.0), 0.0, 0.78),
        ]
    obj, mesh, bm = new_mesh_scene("EXP_Frozen_Pine", fpine_mats)
    add_cone(bm, 7, 0.36, 0.12, 5.0, (0, 0, 2.5), mat_idx=0)
    for tz, rb, hc in [(2.3, 2.1, 2.4), (3.8, 1.65, 2.1), (5.2, 1.15, 1.8)]:
        add_cone(bm, 8, rb, 0.08, hc, (0, 0, tz + hc * 0.5), (0, 0, tz * 10), mat_idx=2, smooth=False)
        add_cone(bm, 8, rb * 0.96, 0.06, hc * 0.55, (0, 0, tz + hc * 0.68), (0, 0, tz * 10), mat_idx=1, smooth=False)
    finalize_and_export(obj, mesh, bm, "EXP_Frozen_Pine.glb", 0.35)

    # 9. EXP_Ice_Spire.glb
    def ice_mats():
        return [make_mat("MAT_EXP_Ice", (0.48, 0.84, 0.98, 1.0), 0.08, 0.18)]
    obj, mesh, bm = new_mesh_scene("EXP_Ice_Spire", ice_mats)
    add_cone(bm, 6, 1.55, 0.12, 6.8, (0, 0, 3.4), (8, -6, 0), mat_idx=0, smooth=False)
    add_cone(bm, 5, 0.95, 0.08, 4.4, (1.1, -0.6, 2.2), (-14, 12, 20), mat_idx=0, smooth=False)
    add_cone(bm, 5, 0.85, 0.06, 3.8, (-0.9, 0.8, 1.9), (12, 15, -15), mat_idx=0, smooth=False)
    finalize_and_export(obj, mesh, bm, "EXP_Ice_Spire.glb", 0.35)

    # 10. EXP_Cryo_Crystal.glb
    def cryo_mats():
        return [
            make_mat("MAT_EXP_CryoCrystal", (0.18, 0.94, 1.0, 1.0), 0.12, 0.12, emission=2.8),
            make_mat("MAT_EXP_Snow", (0.82, 0.90, 0.98, 1.0), 0.04, 0.72),
        ]
    obj, mesh, bm = new_mesh_scene("EXP_Cryo_Crystal", cryo_mats)
    add_rock(bm, 0.95, (0, 0, 0.30), (1.3, 1.2, 0.55), seed=31, mat_idx=1, subdivs=2, amp=0.25, smooth=False)
    for ox, oy, h, rot in [(0, 0, 2.8, (6, -4, 0)), (0.55, 0.3, 1.9, (18, 15, 25)), (-0.45, -0.35, 2.1, (-16, -12, -20))]:
        add_cone(bm, 6, 0.32, 0.02, h, (ox, oy, h * 0.5 + 0.15), rot, mat_idx=0, smooth=False)
    finalize_and_export(obj, mesh, bm, "EXP_Cryo_Crystal.glb", 0.5)

    # 11. EXP_Basalt_Column.glb
    def basalt_mats():
        return [make_mat("MAT_EXP_Basalt", (0.20, 0.19, 0.22, 1.0), 0.08, 0.62)]
    obj, mesh, bm = new_mesh_scene("EXP_Basalt_Column", basalt_mats)
    for ox, oy, r, h in [(0, 0, 0.65, 4.4), (0.85, 0.35, 0.52, 3.2), (-0.78, 0.42, 0.50, 2.6), (0.15, -0.82, 0.54, 3.6)]:
        add_cone(bm, 6, r, r * 0.92, h, (ox, oy, h * 0.5), (0, 0, 15), mat_idx=0, smooth=False)
    finalize_and_export(obj, mesh, bm, "EXP_Basalt_Column.glb", 0.4)

    # 12. EXP_Obsidian_Spire.glb
    def obs_mats():
        return [
            make_mat("MAT_EXP_Basalt", (0.10, 0.09, 0.12, 1.0), 0.18, 0.28),
            make_mat("MAT_EXP_Magma", (1.0, 0.42, 0.06, 1.0), 0.05, 0.25, emission=3.4),
        ]
    obj, mesh, bm = new_mesh_scene("EXP_Obsidian_Spire", obs_mats)
    add_cone(bm, 5, 1.4, 0.10, 7.6, (0, 0, 3.8), (6, -8, 12), mat_idx=0, smooth=False)
    add_cone(bm, 5, 0.85, 0.06, 4.6, (-0.95, 0.55, 2.3), (-14, 16, 0), mat_idx=0, smooth=False)
    add_box(bm, (0.45, 0.45, 3.8), (0, 0, 2.0), (6, -8, 12), mat_idx=1, bevel=0.0, smooth=False)
    finalize_and_export(obj, mesh, bm, "EXP_Obsidian_Spire.glb", 0.35)

    # 13. EXP_Magma_Vent.glb
    def vent_mats():
        return [
            make_mat("MAT_EXP_Basalt", (0.18, 0.15, 0.16, 1.0), 0.10, 0.72),
            make_mat("MAT_EXP_Magma", (1.0, 0.40, 0.05, 1.0), 0.02, 0.22, emission=4.2),
        ]
    obj, mesh, bm = new_mesh_scene("EXP_Magma_Vent", vent_mats)
    add_cone(bm, 10, 1.95, 0.95, 1.45, (0, 0, 0.72), mat_idx=0, smooth=False)
    add_cone(bm, 10, 0.82, 0.72, 0.35, (0, 0, 1.32), mat_idx=1, smooth=True)
    finalize_and_export(obj, mesh, bm, "EXP_Magma_Vent.glb", 0.45)

    # 14. EXP_Mothership_Pylon.glb
    def ms_mats():
        return [
            make_mat("MAT_EXP_Steel", (0.34, 0.40, 0.48, 1.0), 0.86, 0.34),
            make_mat("MAT_EXP_DarkSteel", (0.16, 0.20, 0.26, 1.0), 0.88, 0.30),
            make_mat("MAT_EXP_CyanGlow", (0.16, 0.92, 1.0, 1.0), 0.10, 0.14, emission=3.2),
        ]
    obj, mesh, bm = new_mesh_scene("EXP_Mothership_Pylon", ms_mats)
    add_box(bm, (1.8, 1.8, 0.7), (0, 0, 0.35), mat_idx=1, bevel=0.05)
    add_box(bm, (0.95, 0.95, 6.4), (0, 0, 3.55), mat_idx=0, bevel=0.04)
    add_box(bm, (1.12, 0.25, 4.8), (0, 0, 3.6), mat_idx=2, bevel=0.01)
    add_box(bm, (0.25, 1.12, 4.8), (0, 0, 3.6), mat_idx=2, bevel=0.01)
    add_box(bm, (1.5, 1.5, 0.45), (0, 0, 6.95), mat_idx=1, bevel=0.04)
    finalize_and_export(obj, mesh, bm, "EXP_Mothership_Pylon.glb", 0.45)

    # 15. EXP_Crash_Hull.glb
    obj, mesh, bm = new_mesh_scene("EXP_Crash_Hull", ms_mats)
    add_box(bm, (5.6, 2.8, 2.2), (0, 0, 0.9), (14, -18, 22), mat_idx=0, bevel=0.08)
    add_box(bm, (4.2, 3.2, 0.45), (0.4, 0.2, 1.45), (14, -18, 22), mat_idx=1, bevel=0.04)
    add_box(bm, (1.8, 0.9, 0.6), (-1.5, -1.1, 0.55), (14, -18, 22), mat_idx=2, bevel=0.02)
    finalize_and_export(obj, mesh, bm, "EXP_Crash_Hull.glb", 0.30)


# ==============================================================================
# PHASE 3 & 4: BEACON, CITIES, PORTALS, DUNGEONS (12 GLBs)
# ==============================================================================
def build_phase3_4_assets():
    def city_mats():
        return [
            make_mat("MAT_EXP_Concrete", (0.56, 0.54, 0.50, 1.0), 0.08, 0.78),
            make_mat("MAT_EXP_DarkSteel", (0.18, 0.22, 0.28, 1.0), 0.85, 0.32),
            make_mat("MAT_EXP_AmberGlow", (1.0, 0.62, 0.16, 1.0), 0.1, 0.15, emission=3.0),
            make_mat("MAT_EXP_CyanGlow", (0.18, 0.92, 1.0, 1.0), 0.1, 0.15, emission=3.0),
        ]

    # 16. EXP_FastTravel_Beacon.glb
    obj, mesh, bm = new_mesh_scene("EXP_FastTravel_Beacon", city_mats)
    add_cone(bm, 8, 1.4, 1.1, 0.55, (0, 0, 0.275), mat_idx=1)
    add_cone(bm, 6, 0.42, 0.22, 4.6, (0, 0, 2.85), mat_idx=1)
    add_cone(bm, 6, 0.48, 0.05, 1.2, (0, 0, 5.75), mat_idx=3, smooth=False)
    finalize_and_export(obj, mesh, bm, "EXP_FastTravel_Beacon.glb", 0.5)

    # 17. EXP_City_Gate.glb (10m wide arch for MST road clearance)
    obj, mesh, bm = new_mesh_scene("EXP_City_Gate", city_mats)
    add_box(bm, (2.6, 3.2, 8.8), (-4.8, 0, 4.4), mat_idx=0, bevel=0.06)
    add_box(bm, (2.6, 3.2, 8.8), (4.8, 0, 4.4), mat_idx=0, bevel=0.06)
    add_box(bm, (12.6, 3.6, 2.4), (0, 0, 9.6), mat_idx=1, bevel=0.08)
    add_box(bm, (7.4, 3.7, 0.35), (0, 0, 8.55), mat_idx=2, bevel=0.02)
    finalize_and_export(obj, mesh, bm, "EXP_City_Gate.glb", 0.22)

    # 18. EXP_City_Citadel.glb (Monumental multi-tier keep)
    obj, mesh, bm = new_mesh_scene("EXP_City_Citadel", city_mats)
    add_box(bm, (16.0, 16.0, 6.0), (0, 0, 3.0), mat_idx=0, bevel=0.10)
    add_box(bm, (11.5, 11.5, 8.0), (0, 0, 10.0), mat_idx=1, bevel=0.08)
    add_box(bm, (6.2, 6.2, 9.0), (0, 0, 18.5), mat_idx=0, bevel=0.08)
    add_cone(bm, 4, 4.6, 0.3, 6.0, (0, 0, 26.0), (0, 0, 45), mat_idx=3, smooth=False)
    finalize_and_export(obj, mesh, bm, "EXP_City_Citadel.glb", 0.14)

    # 19. EXP_City_Terrace_Tower.glb
    obj, mesh, bm = new_mesh_scene("EXP_City_Terrace_Tower", city_mats)
    add_box(bm, (5.4, 5.4, 7.2), (0, 0, 3.6), mat_idx=0, bevel=0.08)
    add_box(bm, (6.0, 6.0, 0.9), (0, 0, 7.65), mat_idx=1, bevel=0.05)
    add_box(bm, (4.2, 4.2, 5.2), (0, 0, 10.7), mat_idx=0, bevel=0.06)
    add_box(bm, (4.4, 4.4, 0.25), (0, 0, 13.4), mat_idx=2, bevel=0.02)
    finalize_and_export(obj, mesh, bm, "EXP_City_Terrace_Tower.glb", 0.22)

    # 20. EXP_City_Market_Stall.glb
    obj, mesh, bm = new_mesh_scene("EXP_City_Market_Stall", city_mats)
    add_box(bm, (3.8, 2.2, 0.95), (0, 0, 0.475), mat_idx=0, bevel=0.03)
    for ox in [-1.7, 1.7]:
        for oy in [-0.9, 0.9]:
            add_box(bm, (0.16, 0.16, 2.8), (ox, oy, 1.4), mat_idx=1, bevel=0.01)
    add_box(bm, (4.2, 2.6, 0.18), (0, 0, 2.85), (10, 0, 0), mat_idx=2, bevel=0.02)
    finalize_and_export(obj, mesh, bm, "EXP_City_Market_Stall.glb", 0.45)

    # 21. EXP_City_Bridge.glb
    obj, mesh, bm = new_mesh_scene("EXP_City_Bridge", city_mats)
    add_box(bm, (12.0, 4.4, 0.6), (0, 0, 0.3), mat_idx=0, bevel=0.04)
    add_box(bm, (12.0, 0.32, 1.15), (0, -2.05, 1.15), mat_idx=1, bevel=0.02)
    add_box(bm, (12.0, 0.32, 1.15), (0, 2.05, 1.15), mat_idx=1, bevel=0.02)
    finalize_and_export(obj, mesh, bm, "EXP_City_Bridge.glb", 0.25)

    # 22. EXP_Portal_Cave_Mouth.glb
    def cave_mats():
        return [
            make_mat("MAT_EXP_RockDark", (0.28, 0.27, 0.26, 1.0), 0.05, 0.88),
            make_mat("MAT_EXP_PortalVoid", (0.04, 0.05, 0.08, 1.0), 0.0, 0.95),
            make_mat("MAT_EXP_CyanGlow", (0.20, 0.92, 1.0, 1.0), 0.1, 0.15, emission=2.6),
        ]
    obj, mesh, bm = new_mesh_scene("EXP_Portal_Cave_Mouth", cave_mats)
    add_rock(bm, 2.4, (-2.3, 0, 1.6), (0.9, 1.1, 1.45), seed=51, mat_idx=0, subdivs=2, amp=0.28)
    add_rock(bm, 2.4, (2.3, 0, 1.6), (0.9, 1.1, 1.45), seed=52, mat_idx=0, subdivs=2, amp=0.28)
    add_rock(bm, 2.8, (0, 0, 3.8), (1.4, 1.1, 0.72), seed=53, mat_idx=0, subdivs=2, amp=0.25)
    add_box(bm, (3.2, 0.4, 3.6), (0, 0.2, 1.8), mat_idx=1, bevel=0.0, smooth=False)
    add_box(bm, (0.22, 0.22, 2.4), (-1.65, -0.5, 1.4), mat_idx=2, bevel=0.01)
    add_box(bm, (0.22, 0.22, 2.4), (1.65, -0.5, 1.4), mat_idx=2, bevel=0.01)
    finalize_and_export(obj, mesh, bm, "EXP_Portal_Cave_Mouth.glb", 0.30)

    # 23. EXP_Portal_Bunker_Hatch.glb
    obj, mesh, bm = new_mesh_scene("EXP_Portal_Bunker_Hatch", city_mats)
    add_box(bm, (5.2, 5.2, 1.2), (0, 0, 0.6), mat_idx=0, bevel=0.06)
    add_box(bm, (3.6, 3.6, 0.45), (0, 0, 1.35), (-18, 0, 0), mat_idx=1, bevel=0.04)
    add_box(bm, (3.2, 0.22, 0.16), (0, -1.65, 1.28), mat_idx=2, bevel=0.01)
    finalize_and_export(obj, mesh, bm, "EXP_Portal_Bunker_Hatch.glb", 0.35)

    # 24. EXP_Dungeon_Corridor.glb (12m long, 7m wide, 5.2m ceiling clearance >= 4.5m)
    obj, mesh, bm = new_mesh_scene("EXP_Dungeon_Corridor", city_mats)
    add_box(bm, (7.6, 12.0, 0.5), (0, 0, -0.25), mat_idx=0, bevel=0.02, smooth=False)
    add_box(bm, (7.6, 12.0, 0.5), (0, 0, 5.45), mat_idx=1, bevel=0.02, smooth=False)
    add_box(bm, (0.6, 12.0, 5.2), (-3.5, 0, 2.6), mat_idx=0, bevel=0.02, smooth=False)
    add_box(bm, (0.6, 12.0, 5.2), (3.5, 0, 2.6), mat_idx=0, bevel=0.02, smooth=False)
    for py in [-4.0, 0.0, 4.0]:
        add_box(bm, (0.35, 0.35, 5.2), (-3.1, py, 2.6), mat_idx=1, bevel=0.02)
        add_box(bm, (0.35, 0.35, 5.2), (3.1, py, 2.6), mat_idx=1, bevel=0.02)
        add_box(bm, (0.2, 0.2, 1.2), (-2.9, py, 3.2), mat_idx=3, bevel=0.01)
        add_box(bm, (0.2, 0.2, 1.2), (2.9, py, 3.2), mat_idx=3, bevel=0.01)
    finalize_and_export(obj, mesh, bm, "EXP_Dungeon_Corridor.glb", 0.25)

    # 25. EXP_Dungeon_Chamber.glb (22x22m arena room, 6.2m ceiling clearance, doorway openings)
    obj, mesh, bm = new_mesh_scene("EXP_Dungeon_Chamber", city_mats)
    add_box(bm, (22.0, 22.0, 0.6), (0, 0, -0.3), mat_idx=0, bevel=0.02, smooth=False)
    add_box(bm, (22.0, 22.0, 0.6), (0, 0, 6.5), mat_idx=1, bevel=0.02, smooth=False)
    # 4 walls with 7m doorways on -Y and +Y
    add_box(bm, (0.8, 22.0, 6.2), (-10.6, 0, 3.1), mat_idx=0, bevel=0.03, smooth=False)
    add_box(bm, (0.8, 22.0, 6.2), (10.6, 0, 3.1), mat_idx=0, bevel=0.03, smooth=False)
    for sy in [-10.6, 10.6]:
        add_box(bm, (7.5, 0.8, 6.2), (-7.25, sy, 3.1), mat_idx=0, bevel=0.03, smooth=False)
        add_box(bm, (7.5, 0.8, 6.2), (7.25, sy, 3.1), mat_idx=0, bevel=0.03, smooth=False)
        add_box(bm, (7.2, 0.8, 1.2), (0, sy, 5.6), mat_idx=1, bevel=0.02, smooth=False)
    # 4 corner pillars
    for px in [-5.5, 5.5]:
        for py in [-5.5, 5.5]:
            add_box(bm, (1.1, 1.1, 6.2), (px, py, 3.1), mat_idx=1, bevel=0.04)
            add_box(bm, (1.2, 0.25, 1.4), (px, py, 3.5), mat_idx=2, bevel=0.01)
    finalize_and_export(obj, mesh, bm, "EXP_Dungeon_Chamber.glb", 0.20)

    # 26. EXP_Dungeon_Altar.glb
    obj, mesh, bm = new_mesh_scene("EXP_Dungeon_Altar", city_mats)
    add_cone(bm, 8, 2.4, 2.0, 0.55, (0, 0, 0.275), mat_idx=0)
    add_box(bm, (1.8, 1.2, 1.1), (0, 0, 1.1), mat_idx=1, bevel=0.05)
    add_cone(bm, 6, 0.35, 0.05, 0.9, (0, 0, 2.1), mat_idx=3, smooth=False)
    finalize_and_export(obj, mesh, bm, "EXP_Dungeon_Altar.glb", 0.45)

    # 27. EXP_Loot_Chest.glb
    def chest_mats():
        return [
            make_mat("MAT_EXP_DarkSteel", (0.20, 0.24, 0.30, 1.0), 0.86, 0.30),
            make_mat("MAT_EXP_Gold", (1.0, 0.78, 0.20, 1.0), 0.94, 0.18, emission=0.6),
            make_mat("MAT_EXP_CyanGlow", (0.18, 0.94, 1.0, 1.0), 0.1, 0.15, emission=2.8),
        ]
    obj, mesh, bm = new_mesh_scene("EXP_Loot_Chest", chest_mats)
    add_box(bm, (1.5, 0.95, 0.65), (0, 0, 0.325), mat_idx=0, bevel=0.04)
    add_box(bm, (1.56, 1.0, 0.28), (0, 0, 0.78), mat_idx=1, bevel=0.04)
    add_box(bm, (0.35, 1.04, 0.22), (0, -0.02, 0.64), mat_idx=2, bevel=0.01)
    finalize_and_export(obj, mesh, bm, "EXP_Loot_Chest.glb", 0.6)


if __name__ == "__main__":
    build_phase1_assets()
    build_phase3_4_assets()
    print("GEN_EXPLORE_BIOME_KITS_OK")
