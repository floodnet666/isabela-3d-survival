"""Synthesize razor-sharp 2048x2048 PBR texture maps (BaseColor, NormalGL, ORM)
for the Isabela Nomad quilted leather & dark-panel tactical jumpsuit using pure
Blender bpy.data.images + NumPy (zero external Pillow dependency).

Rasterizes SK_Isabela_Body's exact UV -> 3D (X, Y, Z) surface coordinates and
evaluates anti-aliased signed-distance tailoring patterns blended with real CC0
AmbientCG 2K leather grain (Leather037 + Leather026).
"""
import math
import os
import bpy
import numpy as np

PROJECT_ROOT = r"d:\Godot\isabela_scene_test"
PBR_DIR = os.path.join(PROJECT_ROOT, "blend_sources", "polyhaven_cache", "nomad_suit")
OUT_TEX_DIR = os.path.join(PROJECT_ROOT, "assets", "SK_Isabela")
RES = 2048


def smoothstep_np(e0, e1, x):
    diff = e1 - e0
    safe_diff = np.where(np.abs(diff) < 1e-6, np.where(diff >= 0.0, 1e-6, -1e-6), diff)
    t = np.clip((x - e0) / safe_diff, 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def load_tiled_bpy_img(path, tile_repeat, size=RES, grayscale=False):
    img = bpy.data.images.load(path, check_existing=True)
    w, h = img.size[0], img.size[1]
    buf = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(buf)
    # bpy image pixels are bottom-to-top (row 0 = V=0), matching our UV rasterization!
    arr = buf.reshape((h, w, 4))[:, :, :3]
    # Fast downsample via stride/block slicing to (size // tile_repeat)
    sub = max(64, size // tile_repeat)
    yi = (np.arange(sub) * h // sub)
    xi = (np.arange(sub) * w // sub)
    small = arr[np.ix_(yi, xi)]
    if grayscale:
        small_g = small[:, :, 0]
        tiled = np.tile(small_g, (tile_repeat + 1, tile_repeat + 1))[:size, :size]
        return tiled
    tiled = np.tile(small, (tile_repeat + 1, tile_repeat + 1, 1))[:size, :size, :]
    return tiled


def save_rgb_png_bpy(path, rgb_float, colorspace="sRGB"):
    h, w, _ = rgb_float.shape
    rgba = np.ones((h, w, 4), dtype=np.float32)
    rgba[:, :, :3] = np.clip(rgb_float, 0.0, 1.0)
    name = os.path.basename(path)
    if name in bpy.data.images:
        bpy.data.images.remove(bpy.data.images[name])
    img = bpy.data.images.new(name, width=w, height=h, alpha=False, float_buffer=False)
    img.colorspace_settings.name = colorspace
    img.pixels.foreach_set(rgba.ravel())
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    return img


def rasterize_uv_xyz_map(verts_xyz, uvs, tris, res=RES):
    """Rasterize mesh triangles in UV space [0,1]^2 into a (res, res, 3) float32 3D position map
    (row 0 = V=0, row res-1 = V=1, matching bpy.data.images bottom-up convention)."""
    pos_map = np.zeros((res, res, 3), dtype=np.float32)
    mask = np.zeros((res, res), dtype=bool)

    uv_px = np.empty_like(uvs, dtype=np.float32)
    uv_px[:, 0] = uvs[:, 0] * (res - 1)
    uv_px[:, 1] = uvs[:, 1] * (res - 1)

    for i0, i1, i2 in tris:
        p0, p1, p2 = uv_px[i0], uv_px[i1], uv_px[i2]
        x0 = max(0, int(math.floor(min(p0[0], p1[0], p2[0]))))
        x1 = min(res - 1, int(math.ceil(max(p0[0], p1[0], p2[0]))))
        y0 = max(0, int(math.floor(min(p0[1], p1[1], p2[1]))))
        y1 = min(res - 1, int(math.ceil(max(p0[1], p1[1], p2[1]))))
        if x1 < x0 or y1 < y0:
            continue

        denom = (p1[1] - p2[1]) * (p0[0] - p2[0]) + (p2[0] - p1[0]) * (p0[1] - p2[1])
        if abs(denom) < 1e-8:
            continue
        inv_d = 1.0 / denom

        xs = np.arange(x0, x1 + 1, dtype=np.float32)
        ys = np.arange(y0, y1 + 1, dtype=np.float32)
        gx, gy = np.meshgrid(xs, ys)

        w0 = ((p1[1] - p2[1]) * (gx - p2[0]) + (p2[0] - p1[0]) * (gy - p2[1])) * inv_d
        w1 = ((p2[1] - p0[1]) * (gx - p2[0]) + (p0[0] - p2[0]) * (gy - p2[1])) * inv_d
        w2 = 1.0 - w0 - w1

        inside = (w0 >= -1e-4) & (w1 >= -1e-4) & (w2 >= -1e-4)
        if not np.any(inside):
            continue

        sub_pos = pos_map[y0:y1 + 1, x0:x1 + 1]
        sub_msk = mask[y0:y1 + 1, x0:x1 + 1]
        v0, v1, v2 = verts_xyz[i0], verts_xyz[i1], verts_xyz[i2]
        sub_pos[inside] = w0[inside][:, None] * v0 + w1[inside][:, None] * v1 + w2[inside][:, None] * v2
        sub_msk[inside] = True

    # Dilate valid border pixels 10 iterations so mipmapping never bleeds black UV seams
    for _ in range(10):
        invalid = ~mask
        if not np.any(invalid):
            break
        acc = np.zeros_like(pos_map)
        cnt = np.zeros((res, res), dtype=np.float32)
        for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
            sm = np.roll(np.roll(mask, dy, axis=0), dx, axis=1)
            sp = np.roll(np.roll(pos_map, dy, axis=0), dx, axis=1)
            take = invalid & sm
            acc[take] += sp[take]
            cnt[take] += 1.0
        fill = cnt > 0
        pos_map[fill] = acc[fill] / cnt[fill, None]
        mask[fill] = True

    return pos_map


def synthesize_suit_pbr_maps(body_obj):
    """Extract SK_Isabela_Body UV/XYZ triangulation and bake crisp 2K PBR maps."""
    mesh = body_obj.data
    uv_layer = mesh.uv_layers.active.data
    mw = body_obj.matrix_world

    # Build per-loop vertex arrays (preserves UV seams cleanly!)
    verts_list = []
    uvs_list = []
    tris = []
    for poly in mesh.polygons:
        l_ids = list(poly.loop_indices)
        base = len(verts_list)
        for li in l_ids:
            vi = mesh.loops[li].vertex_index
            co = mw @ mesh.vertices[vi].co
            uv = uv_layer[li].uv
            verts_list.append((co.x, co.y, co.z))
            uvs_list.append((uv.x, uv.y))
        for k in range(1, len(l_ids) - 1):
            tris.append((base, base + k, base + k + 1))

    verts_xyz = np.asarray(verts_list, dtype=np.float32)
    uvs = np.asarray(uvs_list, dtype=np.float32)

    print(f"[SuitTex] Rasterizing {len(tris)} UV triangles into {RES}x{RES} 3D position map...")
    pos = rasterize_uv_xyz_map(verts_xyz, uvs, tris, RES)
    X = pos[:, :, 0]
    Y = pos[:, :, 1]
    Z = pos[:, :, 2]
    AX = np.abs(X)

    # Load real CC0 AmbientCG 2K leather grain textures!
    brown_col = load_tiled_bpy_img(os.path.join(PBR_DIR, "Leather037", "Leather037_2K-JPG_Color.jpg"), 8, RES, False)
    brown_rgh = load_tiled_bpy_img(os.path.join(PBR_DIR, "Leather037", "Leather037_2K-JPG_Roughness.jpg"), 8, RES, True)
    brown_nrm = load_tiled_bpy_img(os.path.join(PBR_DIR, "Leather037", "Leather037_2K-JPG_NormalGL.jpg"), 8, RES, False)

    dark_col = load_tiled_bpy_img(os.path.join(PBR_DIR, "Leather026", "Leather026_2K-JPG_Color.jpg"), 10, RES, False)
    dark_rgh = load_tiled_bpy_img(os.path.join(PBR_DIR, "Leather026", "Leather026_2K-JPG_Roughness.jpg"), 10, RES, True)
    dark_nrm = load_tiled_bpy_img(os.path.join(PBR_DIR, "Leather026", "Leather026_2K-JPG_NormalGL.jpg"), 10, RES, False)

    aa = 0.0028  # ~2.8mm razor-sharp anti-aliased tailoring seam transition

    # 1) Glossy corrugated/ribbed panel behind knees & upper calves (Back view!)
    leg_cx = 0.168
    dx_leg = np.abs(AX - leg_cx)
    z_kn = (Z - 0.435) / 0.105
    knee_w = 0.068 * np.maximum(0.05, 1.0 - 0.55 * z_kn * z_kn)
    knee_mask = (
        smoothstep_np(1.0, 0.88, np.abs(z_kn))
        * smoothstep_np(knee_w + aa, knee_w - aa, dx_leg)
        * smoothstep_np(-0.024 - aa, -0.012 + aa, Y)
    )

    # 2) Outer vertical dark leather side-seam panel down hip & thigh (Side view!)
    z_side_t = np.clip((Z - 0.44) / 0.72, 0.0, 1.0)
    side_y_w = 0.044 * np.power(np.maximum(0.0, np.sin(z_side_t * math.pi)), 0.75)
    side_y_c = -0.014 - 0.010 * smoothstep_np(0.55, 0.90, Z)
    outer_x_ref = 0.155 + 0.028 * smoothstep_np(0.52, 0.84, Z) - 0.022 * smoothstep_np(0.95, 1.15, Z)
    side_x_ok = smoothstep_np(outer_x_ref - 0.042, outer_x_ref - 0.026, AX)
    side_z_ok = smoothstep_np(0.43, 0.46, Z) * smoothstep_np(1.17, 1.13, Z)
    side_dist_y = np.abs(Y - side_y_c)
    side_panel = side_x_ok * side_z_ok * smoothstep_np(side_y_w + aa, side_y_w - aa, side_dist_y)
    # Warm tan stitched piping along front edge of side panel (Side view!)
    tan_piping = (
        side_x_ok
        * side_z_ok
        * smoothstep_np(0.0055, 0.0015, np.abs(Y - (side_y_c - side_y_w)))
    )

    # 3) Front groin inverted-V dark panel + sweeping outer thigh frame arches (Front view!)
    front_ok = smoothstep_np(-0.015, -0.038, Y)
    t_groin = np.clip((Z - 0.73) / 0.21, 0.0, 1.0)
    groin_half = 0.082 * (1.0 - 0.86 * t_groin) + 0.008
    groin_panel = (
        front_ok
        * smoothstep_np(0.71, 0.745, Z)
        * smoothstep_np(0.955, 0.935, Z)
        * smoothstep_np(groin_half + aa, groin_half - aa, AX)
    )

    # Sweeping curved arch framing outer front thighs from crotch apex down to knees (Front view!)
    t_arch = np.clip((Z - 0.46) / 0.48, 0.0, 1.0)
    arch_curve_x = 0.014 + 0.168 * (1.0 - np.power(t_arch, 0.70))
    front_arch_band = (
        front_ok
        * smoothstep_np(0.48, 0.52, Z)
        * smoothstep_np(0.945, 0.920, Z)
        * smoothstep_np(0.015, 0.009, np.abs(AX - arch_curve_x))
    )

    # 4) Two sleek parallel diagonal dark wrap bands across thighs (Front & Back views!)
    diag_coord = Z - 0.46 * (AX - 0.125)
    thigh_z_ok = smoothstep_np(0.49, 0.53, Z) * smoothstep_np(0.86, 0.82, Z)
    band_upper = thigh_z_ok * smoothstep_np(0.023, 0.017, np.abs(diag_coord - 0.742))
    band_lower = thigh_z_ok * smoothstep_np(0.025, 0.019, np.abs(diag_coord - 0.620))

    # 5) Back glute sweeping chevron arch (Back view!)
    back_ok = smoothstep_np(0.015, 0.035, Y)
    glute_arch_z = 0.962 - 0.88 * np.power(np.maximum(AX, 1e-4), 1.32)
    glute_arch = (
        back_ok
        * smoothstep_np(0.74, 0.78, Z)
        * smoothstep_np(0.99, 0.965, Z)
        * smoothstep_np(0.019, 0.013, np.abs(Z - glute_arch_z))
    )
    glute_center = (
        back_ok
        * smoothstep_np(0.75, 0.79, Z)
        * smoothstep_np(0.895, 0.860, Z)
        * smoothstep_np(0.060, 0.045, AX)
    )

    # 6) Subtle vertical center seam on abdomen & lower calf dark contour
    front_center_seam = front_ok * smoothstep_np(0.91, 0.94, Z) * smoothstep_np(1.12, 1.09, Z) * smoothstep_np(0.005, 0.0018, AX)
    lower_shin_dark = (
        smoothstep_np(0.14, 0.22, Z)
        * smoothstep_np(0.50, 0.42, Z)
        * smoothstep_np(0.030, 0.018, np.abs(AX - 0.188))
        * smoothstep_np(-0.04, 0.01, Y)
    )

    dark_mask = np.clip(
        np.maximum.reduce([
            side_panel,
            groin_panel,
            front_arch_band,
            band_upper,
            band_lower,
            glute_arch,
            glute_center,
            lower_shin_dark,
        ]),
        0.0,
        1.0,
    )
    dark_mask = np.nan_to_num(dark_mask * (1.0 - knee_mask), nan=0.0)
    knee_mask = np.nan_to_num(knee_mask, nan=0.0)
    tan_piping = np.nan_to_num(tan_piping, nan=0.0)
    brown_mask = np.clip(1.0 - dark_mask - knee_mask, 0.0, 1.0)

    # Horizontal Quilted Matelasse Padding & Recessed Stitched Grooves!
    pitch = 0.027
    phase = (Z / pitch) * math.pi * 2.0
    s_half = np.abs(np.sin(phase * 0.5))
    quilt_h = np.power(np.clip(s_half, 1e-4, 1.0), 0.52)
    quilt_dz = np.sin(phase) / np.maximum(0.14, s_half)
    quilt_zone = brown_mask * smoothstep_np(0.22, 0.30, Z) * smoothstep_np(1.48, 1.40, Z)

    groove_ao = 1.0 - 0.38 * quilt_zone * np.exp(-((s_half / 0.11) ** 2))
    gy_d, gx_d = np.gradient(dark_mask)
    seam_edge = np.clip(np.hypot(gx_d, gy_d) * 5.0, 0.0, 1.0)
    seam_ao = 1.0 - 0.34 * seam_edge - 0.32 * front_center_seam

    knee_phase = (Z / 0.0105) * math.pi * 2.0
    knee_rib = 0.5 + 0.5 * np.sin(knee_phase)
    knee_dz = np.cos(knee_phase)

    # Rich warm saddle-brown leather matching reference turnaround!
    c_brown = brown_col * np.array([0.82, 0.48, 0.29], dtype=np.float32) * (0.88 + 0.18 * quilt_h[:, :, None])
    c_dark = dark_col * np.array([0.11, 0.068, 0.048], dtype=np.float32)
    c_knee = (0.022 + 0.040 * knee_rib[:, :, None]) * np.array([1.0, 0.94, 0.90], dtype=np.float32)
    c_tan = np.array([0.55, 0.30, 0.14], dtype=np.float32)

    base_col = (
        c_brown * brown_mask[:, :, None]
        + c_dark * dark_mask[:, :, None]
        + c_knee * knee_mask[:, :, None]
    )
    base_col = base_col * (1.0 - tan_piping[:, :, None]) + c_tan * tan_piping[:, :, None]
    total_ao = np.clip(groove_ao * seam_ao, 0.22, 1.0)
    base_col = np.clip(base_col * total_ao[:, :, None], 0.0, 1.0)

    # Roughness: warm matte leather (0.58..0.78), satin dark leather (0.28..0.44), glossy knee ribs (0.12..0.24)
    r_brown = np.clip(0.54 + 0.28 * brown_rgh + 0.08 * (1.0 - quilt_h), 0.48, 0.88)
    r_dark = np.clip(0.26 + 0.20 * dark_rgh, 0.20, 0.54)
    r_knee = np.clip(0.12 + 0.14 * (1.0 - knee_rib), 0.10, 0.32)
    rough = np.clip(r_brown * brown_mask + r_dark * dark_mask + r_knee * knee_mask, 0.08, 0.95)
    metal = np.clip(0.24 * knee_mask, 0.0, 1.0)

    # Tangent-space NormalGL
    n_brown = brown_nrm * 2.0 - 1.0
    n_dark = dark_nrm * 2.0 - 1.0
    nx = n_brown[:, :, 0] * brown_mask * 0.85 + n_dark[:, :, 0] * (dark_mask + knee_mask) * 0.65
    ny = n_brown[:, :, 1] * brown_mask * 0.85 + n_dark[:, :, 1] * (dark_mask + knee_mask) * 0.65
    ny += quilt_zone * np.clip(quilt_dz * 0.38, -0.68, 0.68)
    ny += knee_mask * knee_dz * 0.70
    nx -= gx_d * 2.0
    ny += gy_d * 2.0
    nz = np.sqrt(np.maximum(0.05, 1.0 - np.clip(nx * nx + ny * ny, 0.0, 0.94)))
    n_len = np.sqrt(nx * nx + ny * ny + nz * nz)
    n_rgb = np.stack([(nx / n_len) * 0.5 + 0.5, (ny / n_len) * 0.5 + 0.5, (nz / n_len) * 0.5 + 0.5], axis=-1)

    os.makedirs(OUT_TEX_DIR, exist_ok=True)
    p_col = os.path.join(OUT_TEX_DIR, "T_Isabela_Nomad_Suit_BaseColor.png")
    p_nrm = os.path.join(OUT_TEX_DIR, "T_Isabela_Nomad_Suit_Normal.png")
    p_orm = os.path.join(OUT_TEX_DIR, "T_Isabela_Nomad_Suit_ORM.png")

    save_rgb_png_bpy(p_col, base_col, colorspace="sRGB")
    save_rgb_png_bpy(p_nrm, n_rgb, colorspace="Non-Color")
    orm = np.stack([total_ao, rough, metal], axis=-1)
    save_rgb_png_bpy(p_orm, orm, colorspace="Non-Color")

    print(f"[SuitTex] Saved 2K anti-aliased PBR maps:\n  {p_col}\n  {p_nrm}\n  {p_orm}")
    return p_col, p_nrm, p_orm
