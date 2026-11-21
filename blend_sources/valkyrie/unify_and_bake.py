"""Fase 2.2 — Unifica as 8 partes com cabeça em alta resolução (14k tris + projeção ortográfica de 01_head_front/back.png em 1024x1024 + emissão nos olhos) e corpo em atlas 2048x2048.

Uso:
  blender -b SK_Boss_Valkyrie_assembly.blend --python blend_sources/valkyrie/unify_and_bake.py -- <out.glb> <tex_dir> <preview_prefix>
"""
from __future__ import annotations

import logging
import math
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector

log = logging.getLogger("unify_and_bake")
BODY_BUDGET = [
    ("02_torso", 8500),
    ("03_arm_right", 4000),
    ("04_arm_left", 4000),
    ("05_hand_right", 3500),
    ("06_hand_left", 3500),
    ("07_leg_right", 3500),
    ("08_leg_left", 3500),
]
HEAD_BUDGET = 13500
REF_HEAD_FRONT = Path(r"D:\Godot\isabela_scene_test\docs\references\valkyrie_parts\v2\qwen_edit\01_head_front.png")
REF_HEAD_BACK = Path(r"D:\Godot\isabela_scene_test\docs\references\valkyrie_parts\v2\qwen_edit\01_head_back.png")


def _taper_leg_tops(leg_objs: list[bpy.types.Object]) -> None:
    for obj in leg_objs:
        mw = obj.matrix_world
        mwi = mw.inverted()
        cx = sum((mw @ v.co).x for v in obj.data.vertices) / max(len(obj.data.vertices), 1)
        cy = sum((mw @ v.co).y for v in obj.data.vertices) / max(len(obj.data.vertices), 1)
        for v in obj.data.vertices:
            wco = mw @ v.co
            if wco.z > 0.94:
                t = min(1.0, (wco.z - 0.94) / 0.14)
                shrink = 1.0 - 0.25 * t
                wco.x = cx + (wco.x - cx) * shrink
                wco.y = cy + (wco.y - cy) * shrink
                v.co = mwi @ wco


def _find_part_texture(obj: bpy.types.Object, input_name: str) -> bpy.types.Image | None:
    for slot in obj.material_slots:
        mat = slot.material
        if not mat or not mat.use_nodes:
            continue
        bsdf = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
        if not bsdf:
            continue
        inp = bsdf.inputs.get(input_name)
        if not inp or not inp.is_linked:
            continue
        visited, stack = set(), [inp.links[0].from_node]
        while stack:
            node = stack.pop()
            if node in visited:
                continue
            visited.add(node)
            if node.type == "TEX_IMAGE" and node.image is not None:
                return node.image
            for i in node.inputs:
                for lk in i.links:
                    stack.append(lk.from_node)
    return None


def _pack_body_atlas(images: list[bpy.types.Image | None], out_path: Path,
                     darken_legs: bool = False, fill_rgba=(0.5, 0.5, 0.5, 1.0), is_color: bool = True) -> bpy.types.Image:
    """Empacota as 7 partes do corpo em atlas 4x2 (2048x2048 -> 512x1024 por célula)."""
    atlas_w, atlas_h = 2048, 2048
    cell_w, cell_h = 512, 1024
    atlas = bpy.data.images.new(out_path.stem, width=atlas_w, height=atlas_h, alpha=False)
    atlas.colorspace_settings.name = "sRGB" if is_color else "Non-Color"
    buf = [fill_rgba[0], fill_rgba[1], fill_rgba[2], 1.0] * (atlas_w * atlas_h)

    for idx, img in enumerate(images):
        col, row = idx % 4, idx // 4
        ox, oy = col * cell_w, row * cell_h
        if img is None:
            continue
        tmp = img.copy()
        tmp.scale(cell_w, cell_h)
        px = list(tmp.pixels)
        is_leg = idx in (5, 6) and darken_legs
        for y in range(cell_h):
            dst_row = ((oy + y) * atlas_w + ox) * 4
            src_row = (y * cell_w) * 4
            for x in range(cell_w):
                si, di = src_row + x * 4, dst_row + x * 4
                r, g, b = px[si], px[si + 1], px[si + 2]
                if is_leg:
                    redness = max(0.0, min(1.0, ((r - g) - 0.08) / 0.14))
                    scale = 0.45 * (1.0 - redness) + 1.0 * redness
                    r, g, b = r * scale, g * scale, b * scale
                buf[di], buf[di + 1], buf[di + 2], buf[di + 3] = r, g, b, 1.0
        bpy.data.images.remove(tmp)

    atlas.pixels.foreach_set(buf)
    atlas.filepath_raw = str(out_path)
    atlas.file_format = "PNG"
    atlas.save()
    return atlas


def _remap_uv_to_cell(obj: bpy.types.Object, idx: int) -> None:
    col, row = idx % 4, idx // 4
    uv_layer = obj.data.uv_layers.active
    if not uv_layer:
        return
    mu, mv = 2.0 / 2048.0, 2.0 / 2048.0
    u0, v0 = col * 0.25 + mu, row * 0.5 + mv
    uw, vh = 0.25 - 2.0 * mu, 0.5 - 2.0 * mv
    for loop in uv_layer.data:
        u = max(0.0, min(1.0, loop.uv.x))
        v = max(0.0, min(1.0, loop.uv.y))
        loop.uv.x, loop.uv.y = u0 + u * uw, v0 + v * vh


def _fg_bbox_norm(img: bpy.types.Image) -> tuple[float, float, float, float]:
    """Retorna (u_min, v_min, u_max, v_max) da silhueta não-branca em [0..1]."""
    w, h = img.size
    px = list(img.pixels)
    x0, y0, x1, y1 = w, h, 0, 0
    for y in range(0, h, 2):
        row = y * w * 4
        for x in range(0, w, 2):
            i = row + x * 4
            if px[i] < 0.94 or px[i + 1] < 0.94 or px[i + 2] < 0.94:
                x0, y0, x1, y1 = min(x0, x), min(y0, y), max(x1, x), max(y1, y)
    return x0 / w, y0 / h, max(x1, x0 + 1) / w, max(y1, y0 + 1) / h


def _weld_and_fix_normals(obj: bpy.types.Object, dist: float = 0.0005) -> None:
    """Solda vértices duplicados (Hunyuan3D exporta triângulos soltos) e recalcula normais externas."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=dist)
    bmesh.ops.dissolve_degenerate(bm, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.shade_smooth()


def _project_head_textures(head_obj: bpy.types.Object, tex_dir: Path) -> tuple[bpy.types.Image, bpy.types.Image, bpy.types.Image | None, bpy.types.Image | None]:
    """Projeta 01_head_front.png e 01_head_back.png por Position.Y (imune a normais invertidas) e gera Emission nos olhos."""
    bpy.ops.object.select_all(action="DESELECT")
    head_obj.select_set(True)
    bpy.context.view_layer.objects.active = head_obj
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60.0), island_margin=0.002)
    bpy.ops.object.mode_set(mode="OBJECT")

    pts = [head_obj.matrix_world @ Vector(c) for c in head_obj.bound_box]
    mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    ctr = (mn + mx) * 0.5
    span_x = max(mx.x - mn.x, 1e-4)
    span_z = max(mx.z - mn.z, 1e-4)

    img_f = bpy.data.images.load(str(REF_HEAD_FRONT))
    img_b = bpy.data.images.load(str(REF_HEAD_BACK))
    # Substitui fundo branco puro fora dos olhos por cinza escuro da armadura
    w, h = img_f.size
    fpx = list(img_f.pixels)
    for y in range(h):
        for x in range(w):
            i = (y * w + x) * 4
            if fpx[i] > 0.94 and fpx[i + 1] > 0.94 and fpx[i + 2] > 0.94:
                in_eyes = (0.36 * w < x < 0.64 * w) and (0.45 * h < y < 0.64 * h)
                if not in_eyes:
                    fpx[i], fpx[i + 1], fpx[i + 2] = 0.14, 0.14, 0.16
    img_f.pixels.foreach_set(fpx)

    fu0, fv0, fu1, fv1 = _fg_bbox_norm(img_f)
    bu0, bv0, bu1, bv1 = _fg_bbox_norm(img_b)

    uv_main = head_obj.data.uv_layers.active
    uv_f = head_obj.data.uv_layers.new(name="ProjFront")
    uv_b = head_obj.data.uv_layers.new(name="ProjBack")
    mw = head_obj.matrix_world
    verts = head_obj.data.vertices
    for poly in head_obj.data.polygons:
        for li in poly.loop_indices:
            wco = mw @ verts[head_obj.data.loops[li].vertex_index].co
            nx = (wco.x - mn.x) / span_x
            nz = (wco.z - mn.z) / span_z
            uv_f.data[li].uv = (fu0 + nx * (fu1 - fu0), fv0 + nz * (fv1 - fv0))
            uv_b.data[li].uv = (bu0 + (1.0 - nx) * (bu1 - bu0), bv0 + nz * (bv1 - bv0))

    mat = bpy.data.materials.new("TempHeadProj")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out_n = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    nt.links.new(em.outputs["Emission"], out_n.inputs["Surface"])

    geom = nt.nodes.new("ShaderNodeNewGeometry")
    sep_p = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(geom.outputs["Position"], sep_p.inputs["Vector"])

    mr = nt.nodes.new("ShaderNodeMapRange")
    mr.inputs["From Min"].default_value = ctr.y - 0.02
    mr.inputs["From Max"].default_value = ctr.y + 0.03
    nt.links.new(sep_p.outputs["Y"], mr.inputs["Value"])

    uv_node_f = nt.nodes.new("ShaderNodeUVMap"); uv_node_f.uv_map = "ProjFront"
    uv_node_b = nt.nodes.new("ShaderNodeUVMap"); uv_node_b.uv_map = "ProjBack"
    tex_f = nt.nodes.new("ShaderNodeTexImage"); tex_f.image = img_f; tex_f.extension = "EXTEND"
    tex_b = nt.nodes.new("ShaderNodeTexImage"); tex_b.image = img_b; tex_b.extension = "EXTEND"
    nt.links.new(uv_node_f.outputs["UV"], tex_f.inputs["Vector"])
    nt.links.new(uv_node_b.outputs["UV"], tex_b.inputs["Vector"])

    mix = nt.nodes.new("ShaderNodeMix"); mix.data_type = "RGBA"
    nt.links.new(mr.outputs["Result"], mix.inputs["Factor"])
    nt.links.new(tex_f.outputs["Color"], mix.inputs[6])
    nt.links.new(tex_b.outputs["Color"], mix.inputs[7])
    nt.links.new(mix.outputs[2], em.inputs["Color"])

    head_obj.data.materials.clear()
    head_obj.data.materials.append(mat)
    head_obj.data.uv_layers.active = uv_main

    bc_out = bpy.data.images.new("SK_Boss_Valkyrie_Head_BaseColor", width=1024, height=1024, alpha=False)
    bc_out.colorspace_settings.name = "sRGB"
    t_dst = nt.nodes.new("ShaderNodeTexImage"); t_dst.image = bc_out
    nt.nodes.active = t_dst

    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 4
    sc.cycles.use_denoising = False

    bpy.ops.object.select_all(action="DESELECT")
    head_obj.select_set(True)
    bpy.context.view_layer.objects.active = head_obj
    bpy.ops.object.bake(type="EMIT", margin=4)

    bc_path = tex_dir / "SK_Boss_Valkyrie_Head_BaseColor.png"
    bc_out.filepath_raw = str(bc_path)
    bc_out.file_format = "PNG"
    bc_out.save()

    em_out = bpy.data.images.new("SK_Boss_Valkyrie_Head_Emission", width=1024, height=1024, alpha=False)
    em_out.colorspace_settings.name = "sRGB"
    px = list(bc_out.pixels)
    em_px = [0.0] * len(px)
    for i in range(0, len(px), 4):
        r, g, b = px[i], px[i + 1], px[i + 2]
        if r > 0.85 and g > 0.85 and b > 0.85:
            em_px[i], em_px[i + 1], em_px[i + 2], em_px[i + 3] = 1.0, 0.96, 0.96, 1.0
        else:
            em_px[i + 3] = 1.0
    em_out.pixels.foreach_set(em_px)
    em_path = tex_dir / "SK_Boss_Valkyrie_Head_Emission.png"
    em_out.filepath_raw = str(em_path)
    em_out.file_format = "PNG"
    em_out.save()

    head_obj.data.uv_layers.remove(uv_f)
    head_obj.data.uv_layers.remove(uv_b)
    return bc_out, em_out, None, None


def _render_views(obj: bpy.types.Object, prefix: str) -> None:
    pts = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
    mn = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    mx = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    ctr = (mn + mx) * 0.5
    h = mx.z - mn.z
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x, sc.render.resolution_y = 640, 960
    if not sc.world:
        sc.world = bpy.data.worlds.new("W")
    sc.world.color = (0.35, 0.35, 0.40)
    for ang, energy in [(30, 3.0), (-140, 1.5)]:
        sun = bpy.data.objects.new(f"SunB{ang}", bpy.data.lights.new(f"SunB{ang}", "SUN"))
        sc.collection.objects.link(sun)
        sun.rotation_euler = (math.radians(50), 0, math.radians(ang))
        sun.data.energy = energy
    cam = bpy.data.objects.new("CamBake", bpy.data.cameras.new("CamBake"))
    sc.collection.objects.link(cam); sc.camera = cam
    cam.data.type = "ORTHO"; cam.data.ortho_scale = h * 1.12
    for tag, ang in [("front", 0), ("side", 90), ("back", 180)]:
        a = math.radians(ang)
        cam.location = ctr + Vector((math.sin(a) * 4.0, -math.cos(a) * 4.0, 0.0))
        cam.rotation_euler = (math.radians(90), 0, a)
        sc.render.filepath = f"{prefix}_{tag}.png"
        bpy.ops.render.render(write_still=True)

    # Close-up do rosto!
    cam.data.ortho_scale = 0.52
    cam.location = Vector((0.0, -3.0, mx.z - 0.18))
    cam.rotation_euler = (math.radians(90), 0, 0)
    sc.render.resolution_x, sc.render.resolution_y = 512, 512
    sc.render.filepath = f"{prefix}_head.png"
    bpy.ops.render.render(write_still=True)


def main() -> int:
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(name)s: %(message)s")
    out_glb, tex_dir_s, preview_prefix = sys.argv[sys.argv.index("--") + 1:][:3]
    tex_dir = Path(tex_dir_s)
    tex_dir.mkdir(parents=True, exist_ok=True)

    _taper_leg_tops([bpy.data.objects["07_leg_right"], bpy.data.objects["08_leg_left"]])

    # 1. Cabeça: usa malha limpa 01_head_s202.glb (sem Z-fighting do Hi3D), solda e projeta 1024x1024
    h_src = bpy.data.objects["01_head"]
    pts_h = [h_src.matrix_world @ Vector(c) for c in h_src.bound_box]
    h_mn = Vector((min(p.x for p in pts_h), min(p.y for p in pts_h), min(p.z for p in pts_h)))
    h_mx = Vector((max(p.x for p in pts_h), max(p.y for p in pts_h), max(p.z for p in pts_h)))
    h_ctr = (h_mn + h_mx) * 0.5
    s202_glb = Path(r"C:\Users\thiag\.gemini\antigravity\brain\365e5e1b-1456-4304-a704-d36ef272b73c\scratch\trellis_out\01_head_s202.glb")
    if s202_glb.exists():
        before_h = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=str(s202_glb))
        head = next(o for o in bpy.data.objects if o not in before_h and o.type == "MESH")
        head.name = "01_head_low"
        bpy.context.view_layer.objects.active = head
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        npts = [head.matrix_world @ Vector(c) for c in head.bound_box]
        nmn = Vector((min(p.x for p in npts), min(p.y for p in npts), min(p.z for p in npts)))
        nmx = Vector((max(p.x for p in npts), max(p.y for p in npts), max(p.z for p in npts)))
        head.scale *= (h_mx.z - h_mn.z) / max(nmx.z - nmn.z, 1e-4)
        bpy.context.view_layer.update()
        npts = [head.matrix_world @ Vector(c) for c in head.bound_box]
        nmn = Vector((min(p.x for p in npts), min(p.y for p in npts), min(p.z for p in npts)))
        nmx = Vector((max(p.x for p in npts), max(p.y for p in npts), max(p.z for p in npts)))
        head.location += h_ctr - (nmn + nmx) * 0.5
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    else:
        head = h_src.copy(); head.data = h_src.data.copy(); head.name = "01_head_low"
        bpy.context.collection.objects.link(head)
    _weld_and_fix_normals(head, 0.0005)
    bm_h = bmesh.new(); bm_h.from_mesh(head.data)
    for f in bm_h.faces:
        fc = f.calc_center_median()
        if abs(fc.x - h_ctr.x) < 0.11 and fc.z > h_ctr.z - 0.12 and fc.y < h_ctr.y - 0.02 and f.normal.y > 0.0:
            f.normal_flip()
    bm_h.to_mesh(head.data); bm_h.free(); head.data.update()
    bpy.context.view_layer.objects.active = head
    h_tris = sum(max(1, len(p.vertices) - 2) for p in head.data.polygons)
    if h_tris > HEAD_BUDGET:
        dec = head.modifiers.new("Decimate", "DECIMATE")
        dec.ratio = HEAD_BUDGET / float(h_tris)
        bpy.ops.object.modifier_apply(modifier=dec.name)
    h_bc, h_em, _, _ = _project_head_textures(head, tex_dir)

    mat_head = bpy.data.materials.new("M_Boss_Valkyrie_Head")
    mat_head.use_nodes = True
    nt_h = mat_head.node_tree; nt_h.nodes.clear()
    oh = nt_h.nodes.new("ShaderNodeOutputMaterial")
    bh = nt_h.nodes.new("ShaderNodeBsdfPrincipled")
    bh.inputs["Roughness"].default_value = 0.55
    bh.inputs["Metallic"].default_value = 0.10
    bh.inputs["Emission Strength"].default_value = 2.5
    nt_h.links.new(bh.outputs["BSDF"], oh.inputs["Surface"])
    th_bc = nt_h.nodes.new("ShaderNodeTexImage"); th_bc.image = h_bc
    th_em = nt_h.nodes.new("ShaderNodeTexImage"); th_em.image = h_em
    nt_h.links.new(th_bc.outputs["Color"], bh.inputs["Base Color"])
    nt_h.links.new(th_em.outputs["Color"], bh.inputs["Emission Color"])
    head.data.materials.clear()
    head.data.materials.append(mat_head)

    # 2. Corpo (7 partes em atlas 4x2 2048x2048)
    body_srcs = [bpy.data.objects[name] for name, _ in BODY_BUDGET]
    bc_imgs = [_find_part_texture(p, "Base Color") for p in body_srcs]
    rg_imgs = [_find_part_texture(p, "Roughness") for p in body_srcs]
    nm_imgs = [_find_part_texture(p, "Normal") for p in body_srcs]

    bc_atlas = _pack_body_atlas(bc_imgs, tex_dir / "SK_Boss_Valkyrie_BaseColor.png",
                                darken_legs=True, fill_rgba=(0.15, 0.15, 0.16, 1.0), is_color=True)
    rg_atlas = _pack_body_atlas(rg_imgs, tex_dir / "SK_Boss_Valkyrie_Roughness.png",
                                darken_legs=False, fill_rgba=(0.45, 0.45, 0.45, 1.0), is_color=False)
    nm_atlas = _pack_body_atlas(nm_imgs, tex_dir / "SK_Boss_Valkyrie_Normal.png",
                                darken_legs=False, fill_rgba=(0.5, 0.5, 1.0, 1.0), is_color=False)

    mat_body = bpy.data.materials.new("M_Boss_Valkyrie_Body")
    mat_body.use_nodes = True
    nt_b = mat_body.node_tree; nt_b.nodes.clear()
    ob = nt_b.nodes.new("ShaderNodeOutputMaterial")
    bb = nt_b.nodes.new("ShaderNodeBsdfPrincipled")
    bb.inputs["Metallic"].default_value = 0.25
    nt_b.links.new(bb.outputs["BSDF"], ob.inputs["Surface"])
    tb_bc = nt_b.nodes.new("ShaderNodeTexImage"); tb_bc.image = bc_atlas
    tb_rg = nt_b.nodes.new("ShaderNodeTexImage"); tb_rg.image = rg_atlas
    tb_nm = nt_b.nodes.new("ShaderNodeTexImage"); tb_nm.image = nm_atlas
    nb_map = nt_b.nodes.new("ShaderNodeNormalMap")
    nt_b.links.new(tb_bc.outputs["Color"], bb.inputs["Base Color"])
    nt_b.links.new(tb_rg.outputs["Color"], bb.inputs["Roughness"])
    nt_b.links.new(tb_nm.outputs["Color"], nb_map.inputs["Color"])
    nt_b.links.new(nb_map.outputs["Normal"], bb.inputs["Normal"])

    low_parts = [head]
    for idx, (name, target) in enumerate(BODY_BUDGET):
        p = bpy.data.objects[name]
        d = p.copy(); d.data = p.data.copy(); d.name = f"{name}_low"
        bpy.context.collection.objects.link(d)
        bpy.context.view_layer.objects.active = d
        tris = sum(max(1, len(poly.vertices) - 2) for poly in d.data.polygons)
        if tris > target:
            dec = d.modifiers.new("Decimate", "DECIMATE")
            dec.ratio = target / float(tris)
            bpy.ops.object.modifier_apply(modifier=dec.name)
        _remap_uv_to_cell(d, idx)
        d.data.materials.clear()
        d.data.materials.append(mat_body)
        low_parts.append(d)

    bpy.ops.object.select_all(action="DESELECT")
    for lp in low_parts:
        lp.select_set(True)
    bpy.context.view_layer.objects.active = low_parts[0]
    bpy.ops.object.join()
    low = bpy.context.view_layer.objects.active
    low.name = "SK_Boss_Valkyrie"
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    bm = bmesh.new()
    bm.from_mesh(low.data)
    bmesh.ops.dissolve_degenerate(bm, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(low.data)
    bm.free()
    low.data.update()
    bpy.ops.object.shade_smooth()

    pts = [low.matrix_world @ Vector(c) for c in low.bound_box]
    min_z = min(p.z for p in pts)
    cur_h = max(p.z for p in pts) - min_z
    s = 2.15 / max(cur_h, 1e-4)
    low.scale *= s
    bpy.context.view_layer.update()
    pts2 = [low.matrix_world @ Vector(c) for c in low.bound_box]
    cx = (min(p.x for p in pts2) + max(p.x for p in pts2)) * 0.5
    cy = (min(p.y for p in pts2) + max(p.y for p in pts2)) * 0.5
    low.location = Vector((-cx, -cy, -min(p.z for p in pts2)))
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    final_tris = sum(max(1, len(p.vertices) - 2) for p in low.data.polygons)
    print(f"LOW_POLY verts={len(low.data.vertices)} tris={final_tris}")

    for o in list(bpy.data.objects):
        if o != low:
            bpy.data.objects.remove(o, do_unlink=True)

    Path(out_glb).parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    low.select_set(True)
    bpy.context.view_layer.objects.active = low
    bpy.ops.export_scene.gltf(
        filepath=out_glb,
        use_selection=True,
        export_format="GLB",
        export_yup=True,
        export_materials="EXPORT",
    )
    _render_views(low, preview_prefix)
    print(f"UNIFY_HEAD_PROJ_OK {out_glb}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
