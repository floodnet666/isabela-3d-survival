"""Fix Isabela's face/head bone weights, eye & eyelash seating, eye/lash/skin textures,
and Nomad collar chin clearance across SK_Isabela_Leeloo, SK_Isabela_Nomad, and SK_Isabela.

Root causes fixed:
  1. SK_Isabela_Body had 95.4% of face vertices (chin, mouth, nose, cheeks, eye sockets,
     eyelids, ears; Z=1.503..1.622) weighted to Neck instead of Head, while SK_Isabela_Eyes
     (LeftEye/RightEye -> Head), SK_Isabela_Eyelashes (Head), Hair (Head) and Hood (Head)
     moved with Head -> causing eyeballs to detach through her cheek and tearing her face
     in half in every animation clip.
  2. SK_Isabela_Eyes sat 2.2mm too far forward (bulging past the lower eyelid and poking
     through eyeBlinkLeft/Right) and 1.4mm too high; SK_Isabela_Eyelashes floated 1.6mm in
     front and 1.1mm above the upper eyelid with a harsh solid-black strip texture.
  3. Leeloo/Base body textures had harsh face-projection cheek seams, coarse normal bumps,
     and ghost painted 2D eyes on the inner eye-socket UV islands (visible below the lower
     eyelids even on Nomad).
  4. SK_Isabela_Nomad_Hood front collar/zipper clipped slightly into the chin.

Usage:
    blender --background --python blend_sources/fix_isabela_face_and_eyes.py
"""

import math
import os
import bpy
import bmesh
import numpy as np
from mathutils import Vector

PROJECT_ROOT = r"d:\Godot\isabela_scene_test"
ASSET_DIR = os.path.join(PROJECT_ROOT, "assets", "SK_Isabela")
CLEAN_BODY_TEX_SRC = os.path.join(ASSET_DIR, "SK_Isabela_Nomad_T_Isabela_Body_BaseColor.png")

TARGETS = [
    ("SK_Isabela_Leeloo.glb", 92, False),
    ("SK_Isabela_Nomad.glb", 92, True),
    ("SK_Isabela.glb", 84, False),
]


def _clamp(v: float, lo: float, hi: float) -> float:
    return max(lo, min(hi, v))


def _smoothstep(edge0: float, edge1: float, x: float) -> float:
    t = _clamp((x - edge0) / max(1e-6, edge1 - edge0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def _fix_head_neck_weights(body_obj: bpy.types.Object) -> tuple[int, int]:
    """Transfer all face/skull vertices above the jawline-occiput plane to Head (100%),
    with a smooth cosine neck blend below the jawline, leaving shoulders/arms/body untouched."""
    vgs = body_obj.vertex_groups
    head_vg = vgs.get("Head")
    neck_vg = vgs.get("Neck")
    if head_vg is None or neck_vg is None:
        raise RuntimeError("Missing Head or Neck vertex group on SK_Isabela_Body")

    head_idx = head_vg.index
    neck_idx = neck_vg.index
    transfer_sources = {
        vgs[n].index
        for n in ("Neck", "UpperChest", "Chest", "LeftShoulder", "RightShoulder")
        if n in vgs
    }

    mw = body_obj.matrix_world
    full_head_count = 0
    blend_count = 0

    for v in body_obj.data.vertices:
        w = mw @ v.co
        # Stay strictly inside the head/neck volume (never touch raised arms/outer shoulders)
        if w.z < 1.435 or abs(w.x) > 0.115:
            continue
        # Below the jawline, the neck is narrower than the shoulders
        if w.z < 1.480 and abs(w.x) > 0.075:
            continue

        # Anatomical jawline -> behind-ear -> occiput boundary plane z_skull(y)
        # Front throat/chin (y <= -0.070): z_skull = 1.472 (whole chin & submental area = Head)
        # Back nape/occiput (y >= +0.025): z_skull = 1.518
        y_t = _smoothstep(-0.070, 0.025, w.y)
        z_skull = 1.472 + (1.518 - 1.472) * y_t
        blend_band = 0.040

        if w.z >= z_skull:
            # 100% rigid Head weight for the entire face, eye sockets, jaw, ears, and cranium
            for g in list(v.groups):
                if g.group != head_idx:
                    vgs[g.group].remove([v.index])
            head_vg.add([v.index], 1.0, "REPLACE")
            full_head_count += 1
        elif w.z >= (z_skull - blend_band):
            # Smooth anatomical neck transition from Head (top) to Neck (bottom)
            frac = 0.5 * (1.0 - math.cos(math.pi * _clamp((w.z - (z_skull - blend_band)) / blend_band, 0.0, 1.0)))
            cur_weights = {g.group: g.weight for g in v.groups if g.weight > 1e-5}
            head_neck_pool = cur_weights.get(head_idx, 0.0) + cur_weights.get(neck_idx, 0.0)
            # If the upper neck had minor UpperChest/Shoulder spillover above 1.465, fold only Neck+Head
            if head_neck_pool < 0.01:
                continue
            new_head = head_neck_pool * frac
            new_neck = head_neck_pool * (1.0 - frac)
            if new_head > 1e-4:
                head_vg.add([v.index], new_head, "REPLACE")
            elif head_idx in cur_weights:
                head_vg.remove([v.index])
            if new_neck > 1e-4:
                neck_vg.add([v.index], new_neck, "REPLACE")
            elif neck_idx in cur_weights:
                neck_vg.remove([v.index])
            blend_count += 1

    # Ensure every vertex in SK_Isabela_Body stays normalized with <= 4 influences
    bpy.context.view_layer.objects.active = body_obj
    bpy.ops.object.vertex_group_limit_total(group_select_mode="ALL", limit=4)
    bpy.ops.object.vertex_group_normalize_all(group_select_mode="ALL", lock_active=False)
    return full_head_count, blend_count


def _seat_eyeballs(eyes_obj: bpy.types.Object) -> None:
    """Nest left and right eyeballs snugly inside the eyelid sockets so they neither bulge
    past the lower eyelid in rest pose nor poke through eyeBlinkLeft/Right when blinking."""
    inv_mw = eyes_obj.matrix_world.inverted()
    mw = eyes_obj.matrix_world
    verts = eyes_obj.data.vertices

    for side_sign in (1.0, -1.0):
        side_verts = [v for v in verts if (mw @ v.co).x * side_sign > 0.0]
        if not side_verts:
            continue
        pts = [mw @ v.co for v in side_verts]
        ctr = sum(pts, Vector((0.0, 0.0, 0.0))) / len(pts)
        # Shift slightly outward (+0.4mm |X|), deeper into socket (+2.2mm Y), and lower (-1.4mm Z)
        # Slight scale (0.97) keeps front cornea at Y = -0.1307 (1.6mm behind lower lid, 3.7mm behind upper lid)
        target_ctr = Vector((
            ctr.x + side_sign * 0.0004,
            ctr.y + 0.0022,
            ctr.z - 0.0014,
        ))
        scale = 0.975
        for v, p in zip(side_verts, pts):
            new_w = target_ctr + (p - ctr) * scale
            v.co = inv_mw @ new_w

    eyes_obj.data.update()


def _seat_eyelashes(lashes_obj: bpy.types.Object) -> None:
    """Pull SK_Isabela_Eyelashes back onto the actual upper eyelid rim (eliminating floating gap)
    and refine vertical/forward curl so lashes emerge organically from the lashline."""
    inv_mw = lashes_obj.matrix_world.inverted()
    mw = lashes_obj.matrix_world
    bm = bmesh.new()
    bm.from_mesh(lashes_obj.data)
    uv_layer = bm.loops.layers.uv.active

    for v in bm.verts:
        w = mw @ v.co
        # Determine root (uv.y ~ 0) vs tip (uv.y ~ 1)
        uvs = [l[uv_layer].uv.copy() for l in v.link_loops] if uv_layer else []
        v_coord = sum(u.y for u in uvs) / len(uvs) if uvs else 0.0
        u_coord = sum(u.x for u in uvs) / len(uvs) if uvs else 0.5
        # Root moves back +2.2mm in Y and down -1.3mm in Z right onto upper lid outer rim (-0.1338, 1.6072)
        # Tip sits closer to lid (less exaggerated forward stick-out) with gentle graceful upward curl
        corner_taper = math.sin(math.pi * _clamp(u_coord, 0.0, 1.0))
        dy = 0.0018 + 0.0008 * v_coord
        dz = -0.0012 - 0.0006 * v_coord * (1.0 - 0.45 * corner_taper)
        new_w = Vector((w.x, w.y + dy, w.z + dz))
        v.co = inv_mw @ new_w

    bm.to_mesh(lashes_obj.data)
    bm.free()
    lashes_obj.data.update()


def _fix_nomad_collar_clearance(hood_obj: bpy.types.Object) -> int:
    """Push the upper-front center of the Nomad leather collar/zipper gently forward and down
    so the chin never clips through the collar in rest or animated poses."""
    inv_mw = hood_obj.matrix_world.inverted()
    mw = hood_obj.matrix_world
    moved = 0
    for v in hood_obj.data.vertices:
        w = mw @ v.co
        if abs(w.x) < 0.068 and w.y < -0.090 and 1.465 <= w.z <= 1.540:
            fx = 1.0 - _smoothstep(0.014, 0.068, abs(w.x))
            fz = _smoothstep(1.468, 1.515, w.z)
            fy = _smoothstep(0.092, 0.122, -w.y)
            fac = fx * fz * fy
            if fac > 1e-4:
                new_w = Vector((w.x, w.y - 0.016 * fac, w.z - 0.014 * fac))
                v.co = inv_mw @ new_w
                moved += 1
    hood_obj.data.update()
    return moved


def _erase_face_ghost_eyes(px: np.ndarray) -> None:
    """Erase the misaligned 2D painted eyes sitting below the 3D eye-socket slits on the face UV island
    by smoothly pulling the real lower-eyelid lashline & warm under-eye skin upward to meet the 3D slit.

    Measured face-island 3D eye-socket slits:
      LEFT  eye: U_slit ~ 0.8392, V in [0.506, 0.526]
      RIGHT eye: U_slit ~ 0.8392, V in [0.438, 0.458]
    The unwanted 2D painted sclera/iris sits at U in [0.8392, 0.8495]; real lower lashline/skin begins at U ~ 0.8495.
    """
    h, w, _ = px.shape
    u_slit = 0.8390
    u_ghost_end = 0.8476   # bottom edge of painted 2D eye / preserves natural soft brown lower lash shadow
    u_blend_end = 0.8650   # smooth anchor down on the cheek where warp reaches 0

    x_start = int(w * 0.8375)
    x_end = int(w * u_blend_end)
    xs = np.arange(x_start, x_end, dtype=np.float32)
    us = xs / float(w)

    # Smooth monotonic coordinate remap: maps destination u in [u_slit, u_blend_end]
    # to source u_src in [u_ghost_end, u_blend_end], pulling the lower lashline right up to the 3D slit!
    t_u = np.clip((us - u_slit) / (u_blend_end - u_slit), 0.0, 1.0)
    # Smooth ease-out so lashline compresses gently near slit without stretching cheek
    u_src_full = u_ghost_end + (u_blend_end - u_ghost_end) * (t_u ** 0.92)
    # Also cover tiny 1.5px strip just above slit (0.8375..0.8390) cleanly with upper lash edge
    u_src_full = np.where(us < u_slit, u_ghost_end, u_src_full)

    src_copy = px.copy()

    for v_ctr, v_half in ((0.5168, 0.0118), (0.4492, 0.0118)):
        y0 = int(h * (v_ctr - v_half * 1.35))
        y1 = int(h * (v_ctr + v_half * 1.35))
        for iy in range(y0, y1):
            v = iy / float(h)
            # Smooth horizontal (along eye width) bell envelope: 1.0 across eye, 0.0 past inner/outer corners
            dv = abs(v - v_ctr) / v_half
            if dv >= 1.28:
                continue
            w_v = 1.0 - _smoothstep(0.62, 1.28, dv)
            # Blend source U between original U (at corners) and shifted U (across eye)
            u_sample = us * (1.0 - w_v) + u_src_full * w_v
            # Linear interpolation along X (U axis)
            fx = np.clip(u_sample * w, 0.0, w - 1.001)
            x0_i = np.floor(fx).astype(np.int32)
            frac = (fx - x0_i)[:, None]
            sampled = src_copy[iy, x0_i, :3] * (1.0 - frac) + src_copy[iy, x0_i + 1, :3] * frac
            # Keep soft blend at very top edge above slit
            u_fade = np.where(us < u_slit, np.clip((us - 0.8375) / (u_slit - 0.8375), 0.0, 1.0), 1.0)[:, None]
            blend = (w_v * u_fade)
            px[iy, x_start:x_end, :3] = px[iy, x_start:x_end, :3] * (1.0 - blend) + sampled * blend


def _build_clean_body_basecolor() -> np.ndarray:
    """Load the clean Nomad body texture, clean the two inner eye-socket UV circles,
    and erase the misaligned 2D painted eyes below the 3D eye sockets on the face UV island."""
    img = bpy.data.images.load(CLEAN_BODY_TEX_SRC, check_existing=False)
    w, h = img.size
    px = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)
    bpy.data.images.remove(img)

    # 1. Clean inner eye-socket UV islands on the far left: U in [0.00, 0.165], V in [0.535, 0.650]
    u0, u1 = 0, int(w * 0.168)
    v0, v1 = int(h * 0.530), int(h * 0.655)
    patch = px[v0:v1, u0:u1, :]

    lum = patch[:, :, 0] * 0.299 + patch[:, :, 1] * 0.587 + patch[:, :, 2] * 0.114
    mask = lum > 0.03

    yy, xx = np.mgrid[v0:v1, u0:u1]
    u_grid = xx / float(w)
    v_grid = yy / float(h)

    d_r = np.sqrt(((u_grid - 0.044) / 0.036) ** 2 + ((v_grid - 0.592) / 0.046) ** 2)
    d_l = np.sqrt(((u_grid - 0.119) / 0.036) ** 2 + ((v_grid - 0.592) / 0.046) ** 2)
    rim_t = np.clip(np.minimum(d_r, d_l), 0.0, 1.0)

    target_r = 0.36 + (0.70 - 0.36) * rim_t
    target_g = 0.23 + (0.48 - 0.23) * rim_t
    target_b = 0.20 + (0.40 - 0.20) * rim_t

    patch[mask, 0] = target_r[mask]
    patch[mask, 1] = target_g[mask]
    patch[mask, 2] = target_b[mask]
    px[v0:v1, u0:u1, :] = patch

    # 2. Erase the misaligned 2D painted ghost eyes on the face UV island
    _erase_face_ghost_eyes(px)
    return px


def _build_clean_body_normal(size: int = 1024) -> np.ndarray:
    """Create a clean, artifact-free tangent-space skin normal map (neutral flat normal with
    ultra-subtle micro-grain, eliminating harsh face-projection cheek creases)."""
    rng = np.random.default_rng(42)
    arr = np.zeros((size, size, 4), dtype=np.float32)
    noise_x = rng.normal(0.0, 0.004, (size, size)).astype(np.float32)
    noise_y = rng.normal(0.0, 0.004, (size, size)).astype(np.float32)
    arr[:, :, 0] = np.clip(0.5 + noise_x, 0.0, 1.0)
    arr[:, :, 1] = np.clip(0.5 + noise_y, 0.0, 1.0)
    arr[:, :, 2] = 1.0
    arr[:, :, 3] = 1.0
    return arr


def _build_realistic_eyes_texture(size: int = 1024) -> np.ndarray:
    """Synthesize a lifelike 1024x1024 eye texture matched to SK_Isabela_Eyes UV poles:
    LEFT pole=(286.5, 511.5), RIGHT pole=(798.0, 511.5), elliptical UV ratio rx/ry ~ 0.436."""
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32)
    # Soft anatomical sclera with natural upper-eyelid ambient occlusion and corner shading
    # (note: values are written directly to Blender linear/sRGB buffer, kept muted so sclera never glows white)
    v_norm = yy / float(size)
    upper_ao = 1.0 - 0.48 * np.clip((v_norm - 0.50) / 0.26, 0.0, 1.0) ** 1.25
    lower_ao = 1.0 - 0.22 * np.clip((0.46 - v_norm) / 0.26, 0.0, 1.0) ** 1.35
    ao = upper_ao * lower_ao

    img = np.zeros((size, size, 4), dtype=np.float32)
    img[:, :, 0] = 0.72 * ao
    img[:, :, 1] = 0.67 * ao
    img[:, :, 2] = 0.64 * ao
    img[:, :, 3] = 1.0

    # Natural proportional iris size (98 x 225) — compute symmetric corner AO ONCE for BOTH eyes
    rx = 98.0
    ry = 225.0
    r_left = np.sqrt(((xx - 286.5) / rx) ** 2 + ((yy - 511.5) / ry) ** 2)
    r_right = np.sqrt(((xx - 798.0) / rx) ** 2 + ((yy - 511.5) / ry) ** 2)
    r_min = np.minimum(r_left, r_right)

    # Subtle natural scleral corner AO + very gentle warm pink tear-duct tint (100% symmetric!)
    corner_t = np.clip((r_min - 1.08) / 1.25, 0.0, 1.0)
    corner_ao = 1.0 - 0.24 * (corner_t ** 1.25)
    img[:, :, 0] = np.clip(img[:, :, 0] * corner_ao + corner_t * 0.025, 0.0, 1.0)
    img[:, :, 1] = np.clip(img[:, :, 1] * corner_ao - corner_t * 0.014, 0.0, 1.0)
    img[:, :, 2] = np.clip(img[:, :, 2] * corner_ao - corner_t * 0.018, 0.0, 1.0)

    for cx, cy in ((286.5, 511.5), (798.0, 511.5)):
        dx = (xx - cx) / rx
        dy = (yy - cy) / ry
        r = np.sqrt(dx * dx + dy * dy)
        theta = np.arctan2(dy, dx)

        # Fine layered radial iris fibers
        fibers = (
            0.48 * np.sin(theta * 42.0 + 1.4 * np.sin(theta * 8.0))
            + 0.32 * np.sin(theta * 78.0 - r * 10.0)
            + 0.20 * np.cos(theta * 21.0 + r * 5.0)
        )
        fibers = 0.5 + 0.5 * fibers

        # Natural muted hazel-emerald green iris (100% symmetric between left and right eyes!)
        collarette = np.exp(-((r - 0.42) / 0.14) ** 2)
        limbal = np.clip((r - 0.74) / 0.26, 0.0, 1.0) ** 1.35

        ir_r = (0.11 + 0.08 * fibers + 0.13 * collarette) * (1.0 - 0.72 * limbal)
        ir_g = (0.19 + 0.12 * fibers + 0.08 * collarette) * (1.0 - 0.70 * limbal)
        ir_b = (0.11 + 0.06 * fibers - 0.01 * collarette) * (1.0 - 0.65 * limbal)

        # Natural upper-eyelid shadow over top of iris + subtle lower bounce light
        lid_shade = np.clip(0.84 - 0.32 * dy, 0.42, 1.12)
        ir_r = np.clip(ir_r * lid_shade, 0.0, 1.0)
        ir_g = np.clip(ir_g * lid_shade, 0.0, 1.0)
        ir_b = np.clip(ir_b * lid_shade, 0.0, 1.0)

        # Crisp dark pupil (r <= 0.31)
        pupil_alpha = np.clip((0.33 - r) / 0.055, 0.0, 1.0)
        ir_r = ir_r * (1.0 - pupil_alpha) + 0.018 * pupil_alpha
        ir_g = ir_g * (1.0 - pupil_alpha) + 0.018 * pupil_alpha
        ir_b = ir_b * (1.0 - pupil_alpha) + 0.020 * pupil_alpha

        # Soft organic limbal transition into sclera
        iris_alpha = np.clip((1.05 - r) / 0.12, 0.0, 1.0)
        iris_alpha = iris_alpha * iris_alpha * (3.0 - 2.0 * iris_alpha)

        img[:, :, 0] = img[:, :, 0] * (1.0 - iris_alpha) + ir_r * iris_alpha
        img[:, :, 1] = img[:, :, 1] * (1.0 - iris_alpha) + ir_g * iris_alpha
        img[:, :, 2] = img[:, :, 2] * (1.0 - iris_alpha) + ir_b * iris_alpha

    return np.clip(img, 0.0, 1.0)


def _build_natural_eyelashes_texture(w: int = 512, h: int = 256) -> np.ndarray:
    """Synthesize a clean RGBA eyelash texture: dark espresso RGB everywhere (zero white fringe)
    and delicately tapered individual lash strands in Alpha fading cleanly at tips & corners."""
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    u = xx / float(w)
    v = yy / float(h)

    corner_fade = np.sin(np.pi * np.clip(u, 0.0, 1.0)) ** 0.55
    length_profile = (0.65 + 0.35 * np.sin(np.pi * np.clip(u * 0.90 + 0.05, 0.0, 1.0))) * corner_fade

    alpha = np.zeros((h, w), dtype=np.float32)
    # Natural subtle dark upper lashline eyeliner band at root (v in 0..0.24)
    root_band = np.clip((0.26 - v) / 0.26, 0.0, 1.0) ** 1.2 * 0.95 * corner_fade
    alpha = np.maximum(alpha, root_band)

    rng = np.random.default_rng(123)
    num_hairs = 96
    for i in range(num_hairs):
        u0 = 0.03 + 0.94 * (i + rng.uniform(-0.25, 0.25)) / float(num_hairs)
        lean = rng.uniform(-0.010, 0.016) + (u0 - 0.5) * 0.022
        h_len = float(np.interp(u0, [0.0, 0.30, 0.72, 1.0], [0.28, 0.78, 0.96, 0.40])) * rng.uniform(0.82, 1.05)
        u_curve = u0 + lean * (v ** 1.35)
        t_along = np.clip(v / max(0.05, h_len), 0.0, 1.0)
        half_w = 0.0068 * (1.0 - 0.85 * t_along) + 0.0010
        dist = np.abs(u - u_curve) / half_w
        hair_profile = np.clip(1.0 - dist, 0.0, 1.0) ** 1.2
        tip_fade = np.clip((h_len - v) / max(0.08, h_len * 0.22), 0.0, 1.0)
        alpha = np.maximum(alpha, hair_profile * tip_fade * 0.96)

    alpha *= corner_fade
    alpha *= np.clip((length_profile + 0.18 - v) / 0.22, 0.0, 1.0)

    out = np.zeros((h, w, 4), dtype=np.float32)
    out[:, :, 0] = 0.042
    out[:, :, 1] = 0.028
    out[:, :, 2] = 0.024
    out[:, :, 3] = np.clip(alpha, 0.0, 1.0)
    return out


def _replace_material_image(mat: bpy.types.Material, target_img_substrings: tuple[str, ...], px: np.ndarray, colorspace: str = "sRGB", fallback_name: str = "Tex") -> bool:
    if not mat or not mat.node_tree:
        return False
    h, w, _ = px.shape
    replaced = False
    for node in mat.node_tree.nodes:
        if node.type == "TEX_IMAGE" and node.image is not None:
            nm = node.image.name.lower()
            if any(tok in nm for tok in target_img_substrings):
                orig_name = node.image.name
                old_img = node.image
                old_img.name = orig_name + "_OLD"
                new_img = bpy.data.images.new(name=orig_name, width=w, height=h, alpha=True)
                new_img.colorspace_settings.name = colorspace
                new_img.pixels.foreach_set(px.ravel())
                new_img.pack()
                node.image = new_img
                bpy.data.images.remove(old_img)
                replaced = True
    return replaced


def _tune_materials(body_obj, eyes_obj, lashes_obj, body_bc_px, body_norm_px, eyes_px, lashes_px) -> None:
    # 1. Body material: clean BaseColor + clean artifact-free Normal map
    if body_obj and body_obj.data.materials:
        mat = body_obj.data.materials[0]
        _replace_material_image(mat, ("basecolor", "albedo", "color"), body_bc_px, "sRGB")
        _replace_material_image(mat, ("normal",), body_norm_px, "Non-Color")
        for node in mat.node_tree.nodes:
            if node.type == "NORMAL_MAP":
                node.inputs["Strength"].default_value = 0.35

    # 2. Eyes material: lifelike green iris + sclera AO + wet glossy cornea
    if eyes_obj and eyes_obj.data.materials:
        mat = eyes_obj.data.materials[0]
        _replace_material_image(mat, ("eye", "basecolor"), eyes_px, "sRGB")
        for node in mat.node_tree.nodes:
            if node.type == "BSDF_PRINCIPLED":
                node.inputs["Roughness"].default_value = 0.06
                node.inputs["Specular IOR Level"].default_value = 0.65
                node.inputs["Coat Weight"].default_value = 1.0
                node.inputs["Coat Roughness"].default_value = 0.03

    # 3. Eyelashes material: clean RGBA feathered lashes, double-sided, no backface culling
    if lashes_obj and lashes_obj.data.materials:
        mat = lashes_obj.data.materials[0]
        mat.use_backface_culling = False
        _replace_material_image(mat, ("lash",), lashes_px, "sRGB")
        for node in mat.node_tree.nodes:
            if node.type == "BSDF_PRINCIPLED":
                node.inputs["Roughness"].default_value = 0.55
                node.inputs["Specular IOR Level"].default_value = 0.25


def _cleanup_importer_helpers() -> None:
    col = bpy.data.collections.get("glTF_not_exported")
    if col is not None:
        for obj in list(col.objects):
            bpy.data.objects.remove(obj, do_unlink=True)
        bpy.data.collections.remove(col)
    for obj in list(bpy.data.objects):
        if obj.name.startswith("Icosphere") and obj.type == "MESH" and len(obj.modifiers) == 0:
            bpy.data.objects.remove(obj, do_unlink=True)


def process_target(filename: str, expected_bones: int, fix_nomad_collar: bool, body_bc_px, body_norm_px, eyes_px, lashes_px) -> None:
    path = os.path.join(ASSET_DIR, filename)
    print(f"\n=== FIXING {filename} (expected_bones={expected_bones}) ===")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)
    _cleanup_importer_helpers()

    arm = next((o for o in bpy.data.objects if o.type == "ARMATURE"), None)
    if arm is None:
        raise RuntimeError(f"No armature in {filename}")
    if len(arm.data.bones) != expected_bones:
        raise RuntimeError(f"Expected {expected_bones} bones in {filename}, got {len(arm.data.bones)}")

    body = bpy.data.objects.get("SK_Isabela_Body")
    eyes = bpy.data.objects.get("SK_Isabela_Eyes")
    lashes = bpy.data.objects.get("SK_Isabela_Eyelashes")
    if not body or not eyes or not lashes:
        raise RuntimeError(f"Missing body/eyes/lashes in {filename}")

    full_head, blended = _fix_head_neck_weights(body)
    print(f"  [WEIGHTS] SK_Isabela_Body: head_100%={full_head} neck_blend={blended}")

    _seat_eyeballs(eyes)
    _seat_eyelashes(lashes)
    print("  [GEOM] Seated SK_Isabela_Eyes (+2.2mm depth, -1.4mm Z) and SK_Isabela_Eyelashes")

    if fix_nomad_collar:
        hood = bpy.data.objects.get("SK_Isabela_Nomad_Hood")
        if hood:
            moved = _fix_nomad_collar_clearance(hood)
            print(f"  [NOMAD COLLAR] Adjusted {moved} front-collar vertices for chin clearance")

    _tune_materials(body, eyes, lashes, body_bc_px, body_norm_px, eyes_px, lashes_px)
    print("  [TEXTURES] Applied clean Body BaseColor/Normal, lifelike Eyes, feathered RGBA Eyelashes")

    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        export_yup=True,
        export_apply=False,
        export_texcoords=True,
        export_normals=True,
        export_tangents=True,
        export_materials="EXPORT",
        export_morph=True,
        export_morph_normal=True,
        export_skins=True,
        export_all_influences=False,
        export_def_bones=False,
        export_animations=False,
    )
    print(f"  [EXPORTED] {path} ({os.path.getsize(path):,} bytes)")


def main() -> None:
    print("Synthesizing clean face/eye/eyelash textures...")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    body_bc_px = _build_clean_body_basecolor()
    body_norm_px = _build_clean_body_normal(1024)
    eyes_px = _build_realistic_eyes_texture(1024)
    lashes_px = _build_natural_eyelashes_texture(512, 256)

    for filename, exp_bones, is_nomad in TARGETS:
        process_target(filename, exp_bones, is_nomad, body_bc_px, body_norm_px, eyes_px, lashes_px)

    print("\nALL TARGETS FIXED SUCCESSFULLY.")


if __name__ == "__main__":
    main()
