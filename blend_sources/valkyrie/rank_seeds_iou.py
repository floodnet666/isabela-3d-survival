"""Calcula IoU de silhueta ortográfica frontal de candidatos .glb contra o recorte 2D de referência.

Uso:
  blender -b --python blend_sources/valkyrie/rank_seeds_iou.py -- <ref_front.png> <cand1.glb> [cand2.glb ...]
"""
from __future__ import annotations

import logging
import math
import os
import sys
import tempfile
from pathlib import Path

import bpy
from mathutils import Vector

log = logging.getLogger("rank_seeds_iou")


def _clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def _render_mask(glb_path: str, out_png: str, res: int = 512) -> None:
    _clear_scene()
    bpy.ops.import_scene.gltf(filepath=glb_path)
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    if not meshes:
        raise RuntimeError(f"Sem malha em {glb_path}")
    pts = [o.matrix_world @ Vector(c) for o in meshes for c in o.bound_box]
    mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    ctr = (mn + mx) * 0.5
    span = max(mx.x - mn.x, mx.z - mn.z, 0.01)

    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x = res
    sc.render.resolution_y = res
    sc.render.film_transparent = True
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"

    cam_data = bpy.data.cameras.new("Cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = span * 1.18
    cam = bpy.data.objects.new("Cam", cam_data)
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.location = ctr + Vector((0.0, -3.0, 0.0))
    cam.rotation_euler = (math.radians(90.0), 0.0, 0.0)

    sc.render.filepath = out_png
    bpy.ops.render.render(write_still=True)


def _silhouette_iou(ref_png: str, cand_png: str) -> float:
    ref_img = bpy.data.images.load(ref_png, check_existing=False)
    cand_img = bpy.data.images.load(cand_png, check_existing=False)
    rw, rh = ref_img.size
    cw, ch = cand_img.size
    if rw != cw or rh != ch:
        ref_img.scale(cw, ch)
    r_px = list(ref_img.pixels)
    c_px = list(cand_img.pixels)
    # ref pode ter fundo branco RGB (sem alpha) -> foreground onde min(r,g,b) < 0.94
    r_mask = [
        (r_px[i + 3] > 0.1) and (min(r_px[i], r_px[i + 1], r_px[i + 2]) < 0.94)
        for i in range(0, len(r_px), 4)
    ]
    c_mask = [c_px[i + 3] > 0.1 for i in range(0, len(c_px), 4)]
    inter = sum(1 for a, b in zip(r_mask, c_mask) if a and b)
    union = sum(1 for a, b in zip(r_mask, c_mask) if a or b)
    return (inter / union) if union > 0 else 0.0


def main() -> int:
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(name)s: %(message)s")
    argv = sys.argv[sys.argv.index("--") + 1:]
    if len(argv) < 2:
        log.error("uso: rank_seeds_iou.py <ref_front.png> <cand1.glb> [...]")
        return 2
    ref_png, cands = argv[0], argv[1:]
    scores = []
    with tempfile.TemporaryDirectory() as tmp:
        for glb in cands:
            png = os.path.join(tmp, Path(glb).stem + ".png")
            _render_mask(glb, png)
            iou = _silhouette_iou(ref_png, png)
            scores.append((iou, glb))
            print(f"IOU {iou:.4f} {Path(glb).name}")
    scores.sort(reverse=True)
    print(f"BEST_SEED {scores[0][1]} (IoU={scores[0][0]:.4f})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
