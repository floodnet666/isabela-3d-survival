"""Gate automático de validação da malha estática do boss (altura, tris, normais, texturas).

Uso: blender -b --python blend_sources/valkyrie/validate_mesh.py -- <SK_Boss_Valkyrie_static.glb>
"""
from __future__ import annotations

import logging
import sys

import bpy
from mathutils import Vector

log = logging.getLogger("validate_mesh")


def main() -> int:
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(name)s: %(message)s")
    glb = sys.argv[sys.argv.index("--") + 1]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=glb)
    objs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    if not objs:
        print("VALIDATE_FAIL: sem malhas")
        return 1
    pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
    height = max(p.z for p in pts) - min(p.z for p in pts)
    tris = sum(max(1, len(p.vertices) - 2) for o in objs for p in o.data.polygons)
    degen = sum(1 for o in objs for p in o.data.polygons if p.area <= 1e-10)
    max_tex = max((max(im.size) for im in bpy.data.images if im.size[0] > 0), default=0)

    ok = (2.13 <= height <= 2.17) and (tris <= 50000) and (degen == 0) and (max_tex <= 2048)
    print(f"METRICS height={height:.3f}m tris={tris} degen={degen} max_tex={max_tex}")
    print("VALIDATE_OK" if ok else "VALIDATE_FAIL")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
