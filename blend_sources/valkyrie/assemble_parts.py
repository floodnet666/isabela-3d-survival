"""Fase 2.1 — Alinha as 8 partes 3D contra o gabarito boss1-v1.glb (2,15 m, frente -Y) via crop_boxes + ICP.

Uso:
  blender -b --python blend_sources/valkyrie/assemble_parts.py -- <gabarito.glb> <paint_dir> <crop_boxes.json> <out.blend> <preview_prefix>
"""
from __future__ import annotations

import json
import logging
import math
import sys
from pathlib import Path

import bpy
from mathutils import Euler, Matrix, Vector, kdtree

log = logging.getLogger("assemble_parts")
TARGET_HEIGHT_M = 2.15


def _bbox_world(objs: list[bpy.types.Object]) -> tuple[Vector, Vector]:
    pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
    return (
        Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts))),
        Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts))),
    )


def _join_imported(objs: list[bpy.types.Object], name: str) -> bpy.types.Object:
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    obj.name = name
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return obj


def _world_verts(obj: bpy.types.Object, step: int = 1) -> list[Vector]:
    mw = obj.matrix_world
    verts = obj.data.vertices
    return [mw @ verts[i].co for i in range(0, len(verts), step)]


def _best_rigid_transform(src: list[Vector], dst: list[Vector]) -> Matrix:
    """Kabsch + escala uniforme (Umeyama) de src -> dst."""
    n = len(src)
    if n < 6:
        return Matrix.Identity(4)
    cs = sum(src, Vector()) / n
    cd = sum(dst, Vector()) / n
    sc = [p - cs for p in src]
    dc = [p - cd for p in dst]
    # Covariância 3x3 H = sum(dc_i * sc_i^T)
    h = [[0.0] * 3 for _ in range(3)]
    var_s = 0.0
    for s, d in zip(sc, dc):
        var_s += s.length_squared
        for r in range(3):
            for c in range(3):
                h[r][c] += d[r] * s[c]
    # Polar decomposition via iterações de Newton-Schulz sobre M = H (evita numpy)
    m = Matrix((h[0], h[1], h[2]))
    # Normaliza pela norma de Frobenius
    fn = math.sqrt(sum(m[r][c] ** 2 for r in range(3) for c in range(3))) or 1.0
    q = m * (1.0 / fn)
    for _ in range(18):
        try:
            q_inv_t = q.inverted().transposed()
        except ValueError:
            q = Matrix.Identity(3)
            break
        q = 0.5 * (q + q_inv_t)
    if q.determinant() < 0:
        # Corrige reflexão no eixo de menor singularidade
        q = Matrix((q[0], q[1], -q[2]))
    rot = q.to_4x4()
    t = cd - rot.to_3x3() @ cs
    return Matrix.Translation(t) @ rot


def _icp_align(part_obj: bpy.types.Object, ref_verts: list[Vector],
               init_pos: Vector, init_scale: float, allow_yaw: list[float]) -> float:
    kd = kdtree.KDTree(len(ref_verts))
    for i, v in enumerate(ref_verts):
        kd.insert(v, i)
    kd.balance()

    mn, mx = _bbox_world([part_obj])
    local_ctr = (mn + mx) * 0.5
    for v in part_obj.data.vertices:
        v.co -= local_ctr

    sample_step = max(1, len(part_obj.data.vertices) // 1800)
    best_rms = 1e9
    best_mat = Matrix.Identity(4)

    for yaw_deg in allow_yaw:
        rot = Euler((0.0, 0.0, math.radians(yaw_deg)), "XYZ").to_matrix().to_4x4()
        part_obj.matrix_world = Matrix.Translation(init_pos) @ rot @ Matrix.Scale(init_scale, 4)
        for _ in range(18):
            pts = _world_verts(part_obj, sample_step)
            pairs_s, pairs_d = [], []
            for p in pts:
                co, _, dist = kd.find(p)
                if dist < 0.30:
                    pairs_s.append(p)
                    pairs_d.append(co)
            if len(pairs_s) < 20:
                break
            delta = _best_rigid_transform(pairs_s, pairs_d)
            part_obj.matrix_world = delta @ part_obj.matrix_world
        pts = _world_verts(part_obj, sample_step)
        dists = sorted(kd.find(p)[2] for p in pts)
        trim = dists[:max(1, int(len(dists) * 0.85))]
        rms = math.sqrt(sum(d * d for d in trim) / len(trim))
        if rms < best_rms:
            best_rms = rms
            best_mat = part_obj.matrix_world.copy()

    part_obj.matrix_world = best_mat
    return best_rms


def _render_views(objs: list[bpy.types.Object], prefix: str) -> None:
    mn, mx = _bbox_world(objs)
    ctr = (mn + mx) * 0.5
    h = mx.z - mn.z
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x, sc.render.resolution_y = 640, 960
    w = bpy.data.worlds.new("W"); sc.world = w; w.color = (0.35, 0.35, 0.40)
    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
    sc.collection.objects.link(sun)
    sun.rotation_euler = (math.radians(50), 0, math.radians(30))
    sun.data.energy = 3.0
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    sc.collection.objects.link(cam); sc.camera = cam
    cam.data.type = "ORTHO"; cam.data.ortho_scale = h * 1.12
    for tag, ang in [("front", 0), ("side", 90), ("back", 180)]:
        a = math.radians(ang)
        cam.location = ctr + Vector((math.sin(a) * 4.0, -math.cos(a) * 4.0, 0.0))
        cam.rotation_euler = (math.radians(90), 0, a)
        sc.render.filepath = f"{prefix}_{tag}.png"
        bpy.ops.render.render(write_still=True)


def main() -> int:
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(name)s: %(message)s")
    ref_glb, paint_dir, boxes_json, out_blend, preview_prefix = sys.argv[sys.argv.index("--") + 1:][:5]
    boxes = json.loads(Path(boxes_json).read_text(encoding="utf-8"))

    bpy.ops.wm.read_factory_settings(use_empty=True)
    # 1. Gabarito escalado para 2.15m com pés em Z=0
    bpy.ops.import_scene.gltf(filepath=ref_glb)
    ref_objs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    ref = _join_imported(ref_objs, "REF_Gabarito")
    mn, mx = _bbox_world([ref])
    s = TARGET_HEIGHT_M / max(mx.z - mn.z, 1e-4)
    ref.scale = (s, s, s)
    bpy.context.view_layer.update()
    mn, mx = _bbox_world([ref])
    ref.location = Vector((-(mn.x + mx.x) * 0.5, -(mn.y + mx.y) * 0.5, -mn.z))
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    ref_mn, ref_mx = _bbox_world([ref])
    all_ref_verts = _world_verts(ref, 1)

    # Mapeamento conceito 2D (top=34, bottom=1005, mid=382) -> mundo Blender
    src_top, src_bot, src_mid = 34.0, 1005.0, 382.0
    px_to_m = TARGET_HEIGHT_M / (src_bot - src_top)

    assembled = []
    for part in ["01_head", "02_torso", "03_arm_right", "04_arm_left",
                 "05_hand_right", "06_hand_left", "07_leg_right", "08_leg_left"]:
        glb = Path(paint_dir) / f"{part}_painted.glb"
        if not glb.exists():
            raise FileNotFoundError(glb)
        before = set(bpy.context.scene.objects)
        bpy.ops.import_scene.gltf(filepath=str(glb))
        imported = [o for o in bpy.context.scene.objects if o not in before and o.type == "MESH"]
        obj = _join_imported(imported, part)

        x0, y0, x1, y1 = boxes["parts"][part]["bbox_src_px"]
        cx_m = ((x0 + x1) * 0.5 - src_mid) * px_to_m
        cz_m = (src_bot - (y0 + y1) * 0.5) * px_to_m
        target_h = (y1 - y0) * px_to_m
        target_w = (x1 - x0) * px_to_m
        pmn, pmx = _bbox_world([obj])
        p_span = max(pmx.z - pmn.z, pmx.x - pmn.x, pmx.y - pmn.y, 1e-4)
        t_span = max(target_h, target_w)
        init_scale = t_span / p_span
        pad = 0.14
        rx0, rx1 = (x0 - src_mid) * px_to_m - pad, (x1 - src_mid) * px_to_m + pad
        rz0, rz1 = (src_bot - y1) * px_to_m - pad, (src_bot - y0) * px_to_m + pad
        reg_verts = [v for v in all_ref_verts if rx0 <= v.x <= rx1 and rz0 <= v.z <= rz1]
        if len(reg_verts) < 50:
            reg_verts = all_ref_verts

        yaws = [0, 90, -90, 180, 45, -45, 135, -135]
        rms = _icp_align(obj, reg_verts, Vector((cx_m, 0.0, cz_m)), init_scale, yaws)
        assembled.append(obj)
        print(f"ALIGNED {part}: rms={rms*100:.2f}cm bbox_h={( _bbox_world([obj])[1].z - _bbox_world([obj])[0].z ):.3f}m")

    ref.hide_render = True
    ref.hide_viewport = True
    Path(out_blend).parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=out_blend)
    _render_views(assembled, preview_prefix)
    print("ASSEMBLE_OK")
    return 0


if __name__ == "__main__":
    sys.exit(main())
