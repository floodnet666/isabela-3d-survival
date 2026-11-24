"""Generates Monumental Portal, Stratified Sandstone Cliffs, Portal Stairs, and Ancient Debris GLBs in Blender 5.2.
Run:
  blender --background --python blend_sources/gen_cavern_exterior_v2.py
"""

import math
import os
import sys
import bpy
import bmesh
from mathutils import Vector, Matrix, noise

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import gen_ancient_cavern as base

OUT_DIR = base.OUT_DIR


def ensure_outward_normals(bm, center=Vector((0, 0, 0))):
    bm.normal_update()
    for f in bm.faces:
        c = f.calc_center_median() - center
        if f.normal.dot(c) < 0.0:
            f.normal_flip()


def add_stratified_butte(bm, center_xy, radii_xy, height, seed=1, mat_idx=0, strata_count=11, base_z=-2.8):
    """Build an angular stepped stratified sandstone cliff tower/butte with crisp horizontal ledges and vertical canyon facets."""
    cx, cy = center_xy
    rx0, ry0 = radii_xy
    segs = 20
    rings = []
    total_levels = strata_count * 2 + 1
    for lv in range(total_levels):
        s_idx = lv // 2
        is_ledge_top = (lv % 2 == 1)
        t = (s_idx + (0.88 if is_ledge_top else 0.06)) / float(strata_count)
        t = min(1.0, max(0.0, t))
        pz = base_z + t * (height - base_z)
        # Stepped mesa silhouette with sharp sedimentary benches and slight undercut shadow ledges
        ledge_step = (0.055 if is_ledge_top else -0.025) + 0.025 * math.sin(s_idx * 1.9 + seed)
        taper = 1.0 - 0.30 * (t ** 1.28) + ledge_step
        ring = []
        for i in range(segs):
            a = (i / float(segs)) * math.tau
            n_ang = noise.noise(Vector((math.cos(a) * 1.9 + seed * 3.1, math.sin(a) * 1.9 + seed * 1.7, s_idx * 0.42)))
            fissure = max(0.0, abs(math.sin(a * 3.5 + seed * 0.7)) - 0.80) * 2.4
            rad_mul = taper * (0.84 + 0.28 * n_ang - fissure * 0.26)
            px = cx + math.cos(a) * rx0 * rad_mul
            py = cy + math.sin(a) * ry0 * rad_mul
            ring.append(bm.verts.new((px, py, pz)))
        rings.append(ring)

    for lv in range(len(rings) - 1):
        for i in range(segs):
            i2 = (i + 1) % segs
            f = bm.faces.new((rings[lv][i], rings[lv][i2], rings[lv + 1][i2], rings[lv + 1][i]))
            f.material_index = mat_idx
            f.smooth = False
    # Cap both bottom (if elevated brow) and top mesa plateau
    if base_z > 0.0:
        f_bot = bm.faces.new(list(reversed(rings[0])))
        f_bot.material_index = mat_idx
        f_bot.smooth = False
    f_cap = bm.faces.new(rings[-1])
    f_cap.material_index = mat_idx
    f_cap.smooth = False


def build_sandstone_cliffs():
    """Massive stratified sandstone cliff massif encasing cavern while keeping Portal Corridor (|x|<6.6, z<12.2) 100% open."""
    base.clear_scene()
    m_sand = base.make_mat("MAT_CAV_SandstoneCliff", (0.76, 0.48, 0.26, 1.0), met=0.02, rgh=0.88)
    mesh = bpy.data.meshes.new("CAV_Sandstone_Cliffs_Mesh")
    obj = bpy.data.objects.new("CAV_Sandstone_Cliffs", mesh)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(m_sand)
    bm = bmesh.new()

    # (center_xy, radii_xy, top_z, seed, base_z, side_lock: -1 left, +1 right, 0 brow/rear)
    buttes = [
        # Left cliff massif hugging portal left side & soaring high behind left (reference tall mesa!)
        ((-15.0, -26.5), (10.5, 9.5), 27.5, 11, -2.8, -1),
        ((-25.5, -18.0), (11.5, 11.0), 23.0, 23, -2.8, -1),
        ((-29.5, 1.0), (12.0, 14.5), 25.0, 79, -2.8, -1),
        ((-22.0, 17.5), (13.0, 12.0), 27.5, 31, -2.8, -1),
        # Right cliff massif hugging portal right side & stepping down cleanly toward distant pyramids
        ((15.2, -26.0), (10.5, 9.5), 21.0, 53, -2.8, 1),
        ((25.5, -16.0), (10.5, 10.5), 14.5, 67, -2.8, 1),
        ((29.0, 3.0), (11.5, 14.0), 22.0, 83, -2.8, 1),
        ((21.0, 18.0), (12.5, 11.5), 25.0, 41, -2.8, 1),
        # Rear mesas strictly behind cave back wall (r > 32.5m)
        ((-8.5, 31.5), (14.5, 12.0), 32.0, 37, -2.8, 0),
        ((9.5, 30.5), (14.0, 12.0), 28.5, 47, -2.8, 0),
        # Elevated cliff brow strictly ABOVE the 12.6m Monumental Portal lintel (base_z=12.4m -> NEVER blocks doorway!)
        ((-3.5, -24.5), (10.5, 8.2), 29.0, 91, 12.4, 0),
        ((4.2, -24.5), (10.2, 8.0), 24.5, 97, 12.4, 0),
    ]
    for c_xy, r_xy, h, sd, bz, side_lock in buttes:
        tbm = bmesh.new()
        add_stratified_butte(tbm, (0, 0), r_xy, h, seed=sd, mat_idx=0, strata_count=12, base_z=bz)
        bmesh.ops.recalc_face_normals(tbm, faces=tbm.faces)
        for v in tbm.verts:
            wx = v.co.x + c_xy[0]
            wy = v.co.y + c_xy[1]
            wz = v.co.z
            # Strictly prevent side towers from crossing portal corridor (no cross-X faces ever!)
            if wy < -8.0 and wz < 12.4:
                if side_lock < 0:
                    wx = min(wx, -6.6)
                elif side_lock > 0:
                    wx = max(wx, 6.6)
            # Keep ALL ground-based cliffs strictly outside interior cave shell (no mesa poking inside back wall!)
            if wz < 23.0 and bz < 5.0:
                ell = math.hypot(wx / 29.8, (wy - 0.5) / 31.8)
                if ell < 1.0:
                    sc = 1.02 / max(0.1, ell)
                    wx *= sc
                    wy = 0.5 + (wy - 0.5) * sc
            # Keep South face trimmed flush behind portal front (no overhanging slab blocking portal face!)
            if wy < -32.8 and abs(wx) < 8.0:
                wy = -32.8
            # Keep Oculus skylight cylinder open above z > 18m
            if wz > 18.0:
                doc = math.hypot(wx, wy - 2.0)
                if doc < 6.4:
                    sc = 6.5 / max(0.1, doc)
                    wx *= sc
                    wy = 2.0 + (wy - 2.0) * sc
            v.co = Vector((wx, wy, wz))
        base.append_bm_transformed(bm, tbm, pos=(0, 0, 0), mat_idx=0)
        tbm.free()

    # Poly Haven rock outcrops tucked along cliff flanks
    cliff_bm = base.load_ph_rock_bm("sand_rocks_small_01", 260) or base.load_ph_rock_bm("boulder_01", 240)
    if cliff_bm is not None:
        for px, py, rz, sc in [(-15.5, -34.0, 22, 2.1), (15.8, -33.5, -35, 2.0), (-25.5, -26.5, 55, 2.5), (26.0, -25.0, -60, 2.3)]:
            base.append_bm_transformed(bm, cliff_bm, pos=(px, py, -1.2), rot_deg=(0, 0, rz), scale=(sc, sc, sc * 1.15), mat_idx=0)
        cliff_bm.free()

    base.apply_box_uv(bm, 0.12)
    bm.to_mesh(mesh); bm.free()
    base.export_glb("CAV_Sandstone_Cliffs.glb")


def build_monumental_portal():
    """12.6m-tall, 14.6m-wide, 3.2m-recessed Monumental Portal matching orthographic & emissive reference sheets."""
    base.clear_scene()
    m_stone = base.make_mat("MAT_CAV_PortalStone", (0.56, 0.42, 0.28, 1.0), met=0.05, rgh=0.84)
    m_bronze = base.make_mat("MAT_CAV_AstrolabeBronze", (0.48, 0.34, 0.19, 1.0), met=0.84, rgh=0.36)
    m_facade = base.make_mat("MAT_CAV_PortalFacade", (0.40, 0.42, 0.42, 1.0), met=0.28, rgh=0.52, em=2.0)
    m_crystal = base.make_mat("MAT_CAV_Crystal", (0.05, 0.95, 1.0, 1.0), met=0.12, rgh=0.10, em=4.0)

    mesh = bpy.data.meshes.new("CAV_Monumental_Portal_Mesh")
    obj = bpy.data.objects.new("CAV_Monumental_Portal", mesh)
    bpy.context.collection.objects.link(obj)
    base.add_mats(obj, [m_stone, m_bronze, m_facade, m_crystal])
    bm = bmesh.new()

    # 1. Outer & Inner Flanking Stepped Pillars (x = +-5.9m, y = -1.6..+1.6m, z = 0..11.2m)
    for sx in (-1.0, 1.0):
        px = sx * 5.85
        # Plinth base
        base.add_box(bm, (2.6, 3.2, 1.5), (px, 0.0, 0.75), mat_idx=0, bevel=0.06)
        base.add_box(bm, (2.3, 2.9, 0.45), (px, 0.0, 1.72), mat_idx=1, bevel=0.04)
        # Main vertical pillar body (3.2m deep recess!)
        base.add_box(bm, (2.05, 3.1, 9.2), (px, 0.0, 6.55), mat_idx=0, bevel=0.05)
        # Front bronze chevron bands & recessed cyan rune strip housing on front face (y = -1.58)
        for cz in (2.35, 2.85, 6.25, 8.55, 9.05):
            base.add_box(bm, (2.22, 0.24, 0.28), (px, -1.52, cz), mat_idx=1, bevel=0.03)
        # Glowing cyan diamond crystal sconce at z = 7.4m
        base.add_box(bm, (0.72, 0.40, 1.05), (px, -1.62, 7.40), rot=(0, 45, 0), mat_idx=1, bevel=0.03)
        base.add_box(bm, (0.48, 0.48, 0.76), (px, -1.72, 7.40), rot=(0, 45, 0), mat_idx=3, bevel=0.02)
        # Stepped inner pilaster pier framing the arch opening WITHOUT jutting flat beige walls (x = +-4.52)
        base.add_box(bm, (0.76, 3.35, 5.45), (sx * 4.52, 0.0, 2.725), mat_idx=0, bevel=0.04)
        base.add_box(bm, (0.88, 3.45, 0.42), (sx * 4.52, 0.0, 5.55), mat_idx=1, bevel=0.03)

    # 2. Wide Stepped Entablature / Upper Lintel (Verga Superior Larga: 14.8m wide, z = 11.1..12.6m)
    base.add_box(bm, (14.4, 3.5, 0.55), (0.0, 0.0, 11.35), mat_idx=0, bevel=0.05)
    base.add_box(bm, (14.8, 3.7, 0.36), (0.0, 0.0, 11.80), mat_idx=1, bevel=0.04)
    base.add_box(bm, (15.1, 3.9, 0.65), (0.0, -0.05, 12.30), mat_idx=0, bevel=0.06)

    # 3. Carved Spandrel Circuit Facade Panel (x in [-4.9..+4.9], z in [5.4..11.1] around arch r=4.15)
    # Built as a clean UV-mapped arch spandrel shell mapped 0..1 to cav_portal_emissive.png!
    uv_layer = bm.loops.layers.uv.verify()
    arch_cx, arch_cz, arch_r = 0.0, 5.4, 4.15
    sp_w = 4.95
    sp_top = 11.1
    sp_segs = 28
    for front_y, n_sign in [(-1.35, -1.0), (-0.85, 1.0)]:
        pass
    # Build front & back face of the spandrel wall cleanly from arch curve up to lintel/sides
    sp_verts_f_in, sp_verts_f_out = [], []
    sp_verts_b_in, sp_verts_b_out = [], []
    y_f, y_b = -1.25, -0.45
    for i in range(sp_segs + 1):
        a = (i / float(sp_segs)) * math.pi  # 0 (right) -> PI (left)
        ca, sa = math.cos(a), math.sin(a)
        ix, iz = ca * arch_r, arch_cz + sa * arch_r
        # Project ray from (0, arch_cz) to bounding box [-sp_w..sp_w] x [arch_cz..sp_top]
        tx = (sp_w / abs(ca)) if abs(ca) > 1e-4 else 1e6
        tz = ((sp_top - arch_cz) / abs(sa)) if abs(sa) > 1e-4 else 1e6
        t_box = min(tx, tz)
        ox, oz = ca * t_box, arch_cz + sa * t_box
        sp_verts_f_in.append(bm.verts.new((ix, y_f, iz)))
        sp_verts_f_out.append(bm.verts.new((ox, y_f, oz)))
        sp_verts_b_in.append(bm.verts.new((ix, y_b, iz)))
        sp_verts_b_out.append(bm.verts.new((ox, y_b, oz)))

    def sp_uv(vx, vz):
        u = (vx + 5.1) / 10.2
        v = vz / 11.4
        return (u, v)

    for i in range(sp_segs):
        ff = bm.faces.new((sp_verts_f_in[i], sp_verts_f_out[i], sp_verts_f_out[i + 1], sp_verts_f_in[i + 1]))
        ff.material_index = 2; ff.smooth = False
        ff.normal_update()
        if ff.normal.y > 0.0:
            ff.normal_flip()
        for lp in ff.loops:
            lp[uv_layer].uv = sp_uv(lp.vert.co.x, lp.vert.co.z)

        fb = bm.faces.new((sp_verts_b_in[i], sp_verts_b_in[i + 1], sp_verts_b_out[i + 1], sp_verts_b_out[i]))
        fb.material_index = 0; fb.smooth = False
        fb.normal_update()
        if fb.normal.y < 0.0:
            fb.normal_flip()

    # Vertical glowing rune strips embedded along front pillar faces (x = +-5.85, z = 3.2..6.0)
    for sx in (-1.0, 1.0):
        x0 = sx * 5.40
        x1 = sx * 6.30
        xa, xb = min(x0, x1), max(x0, x1)
        v0 = bm.verts.new((xa, -1.59, 3.1))
        v1 = bm.verts.new((xb, -1.59, 3.1))
        v2 = bm.verts.new((xb, -1.59, 6.0))
        v3 = bm.verts.new((xa, -1.59, 6.0))
        fp = bm.faces.new((v0, v1, v2, v3))
        fp.material_index = 2; fp.smooth = False
        fp.normal_update()
        if fp.normal.y > 0.0:
            fp.normal_flip()
        for lp in fp.loops:
            u = 0.915 if sx > 0 else 0.085
            if abs(lp.vert.co.x - x0) < 0.15:
                u = 0.855 if sx > 0 else 0.145
            lp[uv_layer].uv = (u, lp.vert.co.z / 11.4)

    # 4. Deep Recessed Concentric Arch Ribs (3.2m recess depth along Y = -1.45..+1.75)
    rib_specs = [
        (4.15, 4.68, -1.42, 0.42, 1),  # front bronze arch ring
        (4.02, 4.55, -0.55, 0.95, 0),  # mid sandstone arch ring
        (3.92, 4.48, 0.45, 1.15, 1),   # inner recessed bronze/stone arch ring
        (3.85, 4.55, 1.35, 0.95, 0),   # rear threshold arch
    ]
    for r_in, r_out, ry, r_depth, mat_i in rib_specs:
        for i in range(sp_segs):
            am = ((i + 0.5) / float(sp_segs)) * math.pi
            seg_len = (r_out - 0.15) * (math.pi / sp_segs) * 1.12
            mx = math.cos(am) * ((r_in + r_out) * 0.5)
            mz = arch_cz + math.sin(am) * ((r_in + r_out) * 0.5)
            rot_y = -math.degrees(am) + 90.0
            base.add_box(bm, (seg_len, r_depth, r_out - r_in), (mx, ry, mz), rot=(0, rot_y, 0), mat_idx=mat_i, bevel=0.03)

    # 5. Box UV for stone & bronze parts (keep mat_idx == 2 portal facade UVs intact!)
    bm.normal_update()
    for f in bm.faces:
        if f.material_index == 2:
            continue
        n = f.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for lp in f.loops:
            co = lp.vert.co
            if az >= ax and az >= ay:
                lp[uv_layer].uv = (co.x * 0.25, co.y * 0.25)
            elif ax >= ay and ax >= az:
                lp[uv_layer].uv = (co.y * 0.25, co.z * 0.25)
            else:
                lp[uv_layer].uv = (co.x * 0.25, co.z * 0.25)

    bm.to_mesh(mesh); bm.free()
    base.export_glb("CAV_Monumental_Portal.glb")


def build_portal_stairs_and_debris():
    """Stepped sandstone stairs + flanking terrace plinths + broken column/urn debris."""
    # 1. CAV_Portal_Stairs.glb
    base.clear_scene()
    m_stone = base.make_mat("MAT_CAV_PortalStone", (0.58, 0.44, 0.29, 1.0), met=0.04, rgh=0.86)
    mesh = bpy.data.meshes.new("CAV_Portal_Stairs_Mesh")
    obj = bpy.data.objects.new("CAV_Portal_Stairs", mesh)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(m_stone)
    bm = bmesh.new()

    # 8 broad stepped sandstone steps rising cleanly from desert sand (+0.12m) up to portal threshold (+0.98m)
    steps = 8
    for s in range(steps):
        t = s / float(steps - 1)
        w = 10.6 + t * 5.8
        y_c = -1.5 - s * 0.72
        z_top = 0.98 - s * 0.12
        h = z_top + 0.85
        base.add_box(bm, (w, 0.88, h), (0.0, y_c, z_top - h * 0.5), mat_idx=0, bevel=0.03)

    # Flanking broad sandstone terrace wings on left & right supporting leading-line crystal clusters
    for sx in (-1.0, 1.0):
        for s in range(3):
            z_top = 0.85 - s * 0.24
            h = z_top + 0.95
            base.add_box(bm, (8.6 + s * 1.8, 3.6 + s * 1.1, h), (sx * (9.8 + s * 0.8), -1.8 - s * 0.55, z_top - h * 0.5), mat_idx=0, bevel=0.05)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    base.apply_box_uv(bm, 0.22)
    bm.to_mesh(mesh); bm.free()
    base.export_glb("CAV_Portal_Stairs.glb")

    # 2. CAV_Ancient_Debris.glb (fallen column drum + sandstone blocks + weathered ancient amphora/urns)
    base.clear_scene()
    m_stone = base.make_mat("MAT_CAV_PortalStone", (0.58, 0.44, 0.29, 1.0), met=0.04, rgh=0.86)
    m_urn = base.make_mat("MAT_CAV_AstrolabeBronze", (0.44, 0.30, 0.18, 1.0), met=0.35, rgh=0.62)
    mesh = bpy.data.meshes.new("CAV_Ancient_Debris_Mesh")
    obj = bpy.data.objects.new("CAV_Ancient_Debris", mesh)
    bpy.context.collection.objects.link(obj)
    base.add_mats(obj, [m_stone, m_urn])
    bm = bmesh.new()

    # Fallen broken fluted column segment + weathered block
    res_c = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=12, radius1=0.58, radius2=0.54, depth=2.6, matrix=Matrix.Translation((-0.6, 0.2, 0.35)) @ Matrix.Rotation(math.radians(82), 4, "Y") @ Matrix.Rotation(math.radians(18), 4, "Z"))
    for v in res_c["verts"]:
        for f in v.link_faces:
            f.material_index = 0; f.smooth = True
    base.add_box(bm, (1.1, 0.85, 0.65), (0.85, -0.35, 0.22), rot=(6, -12, 28), mat_idx=0, bevel=0.06)

    # Lathe-spun ancient urn/amphora (upright + tilted broken one)
    def add_urn(pos, rot_deg, scale_f):
        prof = [(0.16, 0.0), (0.28, 0.16), (0.34, 0.44), (0.20, 0.72), (0.12, 0.88), (0.18, 1.02), (0.15, 1.06)]
        segs = 14
        m = (
            Matrix.Translation(Vector(pos))
            @ Matrix.Rotation(math.radians(rot_deg[2]), 4, "Z")
            @ Matrix.Rotation(math.radians(rot_deg[0]), 4, "X")
            @ Matrix.Rotation(math.radians(rot_deg[1]), 4, "Y")
            @ Matrix.Diagonal((scale_f, scale_f, scale_f, 1.0))
        )
        rings = []
        for r, z in prof:
            ring = []
            for s in range(segs):
                a = (s / float(segs)) * math.tau
                ring.append(bm.verts.new(m @ Vector((math.cos(a) * r, math.sin(a) * r, z))))
            rings.append(ring)
        for j in range(len(rings) - 1):
            for s in range(segs):
                s2 = (s + 1) % segs
                f = bm.faces.new((rings[j][s], rings[j][s2], rings[j + 1][s2], rings[j + 1][s]))
                f.material_index = 1; f.smooth = True
        f_bot = bm.faces.new(list(reversed(rings[0])))
        f_bot.material_index = 1

    add_urn((1.45, 0.45, 0.0), (0, 0, 10), 1.25)
    add_urn((2.25, -0.15, 0.28), (76, 12, -32), 1.15)
    add_urn((-1.45, -0.45, 0.24), (-68, 22, 48), 1.02)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    base.apply_box_uv(bm, 0.40)
    bm.to_mesh(mesh); bm.free()
    base.export_glb("CAV_Ancient_Debris.glb")


if __name__ == "__main__":
    build_sandstone_cliffs()
    build_monumental_portal()
    build_portal_stairs_and_debris()
    print("[GEN_CAV_V2] Sandstone cliffs, Monumental Portal, Stairs & Ancient Debris exported.")
