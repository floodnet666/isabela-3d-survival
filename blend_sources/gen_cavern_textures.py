"""Generates 1024x1024 PBR Trim Sheets, Astrolabe maps, and Holographic B&W Atlases for ENV_AncientCavern.
Run via Blender's bundled Python (has numpy):
  blender --background --python blend_sources/gen_cavern_textures.py
"""

import math
import os
import struct
import zlib
import numpy as np

OUT_DIR = r"D:\Godot\isabela_scene_test\assets\ENV_AncientCavern\textures"
SIZE = 1024


def write_png(path: str, arr_u8: np.ndarray) -> None:
    """Write an (H, W, 3) or (H, W) uint8 numpy array as a PNG file using stdlib zlib."""
    os.makedirs(os.path.dirname(path), exist_ok=True)
    if arr_u8.ndim == 2:
        h, w = arr_u8.shape
        color_type = 0  # Grayscale
        raw_rows = b"".join(b"\x00" + arr_u8[y].tobytes() for y in range(h))
    elif arr_u8.ndim == 3 and arr_u8.shape[2] == 3:
        h, w, _ = arr_u8.shape
        color_type = 2  # RGB
        raw_rows = b"".join(b"\x00" + arr_u8[y].tobytes() for y in range(h))
    elif arr_u8.ndim == 3 and arr_u8.shape[2] == 4:
        h, w, _ = arr_u8.shape
        color_type = 6  # RGBA
        raw_rows = b"".join(b"\x00" + arr_u8[y].tobytes() for y in range(h))
    else:
        raise ValueError(f"Unsupported shape {arr_u8.shape}")

    def chunk(tag: bytes, data: bytes) -> bytes:
        return struct.pack("!I", len(data)) + tag + data + struct.pack("!I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    ihdr = struct.pack("!IIBBBBB", w, h, 8, color_type, 0, 0, 0)
    idat = zlib.compress(raw_rows, level=6)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", idat) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)
    print(f"[CAV_TEX] Wrote {os.path.basename(path)} ({w}x{h})")


def fbm_grid(h: int, w: int, seed: int = 42, octaves: int = 5) -> np.ndarray:
    """Fast vectorized multi-octave value noise in [0, 1]."""
    rng = np.random.default_rng(seed)
    acc = np.zeros((h, w), dtype=np.float32)
    amp = 0.5
    norm = 0.0
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    for o in range(octaves):
        freq = 4 * (2 ** o)
        grid = rng.random((freq + 1, freq + 1), dtype=np.float32)
        grid[-1, :] = grid[0, :]
        grid[:, -1] = grid[:, 0]
        gx = (xx / w) * freq
        gy = (yy / h) * freq
        ix = np.floor(gx).astype(np.int32) % freq
        iy = np.floor(gy).astype(np.int32) % freq
        fx = gx - np.floor(gx)
        fy = gy - np.floor(gy)
        ux = fx * fx * (3.0 - 2.0 * fx)
        uy = fy * fy * (3.0 - 2.0 * fy)
        c00 = grid[iy, ix]
        c10 = grid[iy, (ix + 1) % freq]
        c01 = grid[(iy + 1) % freq, ix]
        c11 = grid[(iy + 1) % freq, (ix + 1) % freq]
        val = (c00 * (1 - ux) + c10 * ux) * (1 - uy) + (c01 * (1 - ux) + c11 * ux) * uy
        acc += val * amp
        norm += amp
        amp *= 0.5
    return acc / norm


def height_to_normal(height: np.ndarray, strength: float = 4.0) -> np.ndarray:
    """Convert [0,1] heightmap to tangent-space RGB uint8 normal map (OpenGL +Y up)."""
    dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * 0.5 * strength
    dy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * 0.5 * strength
    nx = -dx
    ny = dy
    nz = np.ones_like(height)
    length = np.sqrt(nx * nx + ny * ny + nz * nz) + 1e-6
    rgb = np.stack([(nx / length) * 0.5 + 0.5, (ny / length) * 0.5 + 0.5, (nz / length) * 0.5 + 0.5], axis=-1)
    return np.clip(rgb * 255.0, 0, 255).astype(np.uint8)


def draw_seg(canvas: np.ndarray, x0: float, y0: float, x1: float, y1: float, thickness: float = 2.0, val: float = 1.0) -> None:
    """Draw anti-aliased line segment onto normalized [0..1] float canvas in pixel coords."""
    h, w = canvas.shape
    pad = int(math.ceil(thickness + 2))
    minx = max(0, int(math.floor(min(x0, x1))) - pad)
    maxx = min(w - 1, int(math.ceil(max(x0, x1))) + pad)
    miny = max(0, int(math.floor(min(y0, y1))) - pad)
    maxy = min(h - 1, int(math.ceil(max(y0, y1))) + pad)
    if maxx < minx or maxy < miny:
        return
    yy, xx = np.mgrid[miny:maxy + 1, minx:maxx + 1].astype(np.float32)
    vx, vy = x1 - x0, y1 - y0
    l2 = vx * vx + vy * vy + 1e-6
    t = np.clip(((xx - x0) * vx + (yy - y0) * vy) / l2, 0.0, 1.0)
    px, py = x0 + t * vx, y0 + t * vy
    d = np.sqrt((xx - px) ** 2 + (yy - py) ** 2)
    alpha = np.clip(1.0 - (d - thickness * 0.5) * 0.9, 0.0, 1.0) * val
    canvas[miny:maxy + 1, minx:maxx + 1] = np.maximum(canvas[miny:maxy + 1, minx:maxx + 1], alpha)


def draw_circle(canvas: np.ndarray, cx: float, cy: float, r: float, thickness: float = 2.0, val: float = 1.0, filled: bool = False) -> None:
    h, w = canvas.shape
    pad = int(math.ceil(r + thickness + 2))
    minx = max(0, int(cx - pad))
    maxx = min(w - 1, int(cx + pad))
    miny = max(0, int(cy - pad))
    maxy = min(h - 1, int(cy + pad))
    if maxx < minx or maxy < miny:
        return
    yy, xx = np.mgrid[miny:maxy + 1, minx:maxx + 1].astype(np.float32)
    d = np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2)
    if filled:
        alpha = np.clip(1.0 - (d - r) * 0.9, 0.0, 1.0) * val
    else:
        alpha = np.clip(1.0 - (np.abs(d - r) - thickness * 0.5) * 0.9, 0.0, 1.0) * val
    canvas[miny:maxy + 1, minx:maxx + 1] = np.maximum(canvas[miny:maxy + 1, minx:maxx + 1], alpha)


def draw_rune_glyph(canvas: np.ndarray, cx: float, cy: float, size: float, idx: int, thick: float = 2.4) -> None:
    """Draw geometric ancient-tech rune glyph centered at (cx, cy)."""
    s = size * 0.42
    pts_bank = [
        [(-s, -s), (0, -s * 1.1), (s, -s), (0, s), (-s, -s)],
        [(-s, s), (-s, -s), (s, -s), (s, 0), (0, 0), (0, s)],
        [(0, -s), (s, 0), (0, s), (-s, 0), (0, -s)],
        [(-s, -s), (s, s), (s, -s), (-s, s)],
        [(-s * 0.8, -s), (-s * 0.8, s), (s * 0.8, 0), (-s * 0.8, -s * 0.2)],
        [(-s, 0), (-s * 0.4, -s), (s * 0.4, -s), (s, 0), (s * 0.4, s), (-s * 0.4, s)],
        [(0, -s), (0, s), (-s * 0.7, -s * 0.3), (s * 0.7, s * 0.3)],
        [(-s, -s * 0.6), (0, -s), (s, -s * 0.6), (s, s * 0.6), (0, s), (-s, s * 0.6)],
    ]
    poly = pts_bank[idx % len(pts_bank)]
    for i in range(len(poly) - 1):
        draw_seg(canvas, cx + poly[i][0], cy + poly[i][1], cx + poly[i + 1][0], cy + poly[i + 1][1], thick, 1.0)
    if idx % 3 == 0:
        draw_circle(canvas, cx, cy, s * 0.22, thick * 0.8, 1.0, filled=True)


def generate_trim_sheets() -> None:
    """4 horizontal trim bands (T1..T4, each 256px tall) matching reference sheet caverna trim kit."""
    noise_hi = fbm_grid(SIZE, SIZE, seed=101, octaves=5)
    noise_lo = fbm_grid(SIZE, SIZE, seed=202, octaves=3)

    emissive = np.zeros((SIZE, SIZE), dtype=np.float32)
    height = 0.55 + (noise_hi - 0.5) * 0.14
    bronze_mask = np.zeros((SIZE, SIZE), dtype=np.float32)

    yy, xx = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32)

    # Band dividers & bronze framing rails across T1..T4 (0, 256, 512, 768)
    for b in range(4):
        y0 = b * 256
        y1 = y0 + 256
        # Raised stone/bronze bevel margins at top & bottom of each band
        for edge_y in [y0 + 18, y1 - 18]:
            band_mask = np.exp(-((yy - edge_y) / 9.0) ** 2)
            height += band_mask * 0.22
            bronze_mask = np.maximum(bronze_mask, band_mask * 0.92)
        # Carved dark seam between bands
        seam = np.exp(-((yy - y0) / 3.5) ** 2) + np.exp(-((yy - (y1 - 1)) / 3.5) ** 2)
        height -= seam * 0.30

    # --- Band 0 (y 0..256): T1 Horizontal Architectural Circuit Rails ---
    for ry, th in [(54, 4.5), (86, 3.0), (170, 3.0), (202, 4.5)]:
        draw_seg(emissive, 0, ry, SIZE - 1, ry, th, 1.0)
    # Stepped circuit jogs & junction diamonds every 128px
    for x0 in range(0, SIZE, 128):
        draw_seg(emissive, x0, 128, x0 + 36, 128, 3.5, 1.0)
        draw_seg(emissive, x0 + 36, 128, x0 + 60, 102, 3.5, 1.0)
        draw_seg(emissive, x0 + 60, 102, x0 + 104, 102, 3.5, 1.0)
        draw_seg(emissive, x0 + 104, 102, x0 + 128, 128, 3.5, 1.0)
        draw_circle(emissive, x0 + 82, 148, 11.0, 2.8, 1.0, filled=False)
        draw_circle(emissive, x0 + 82, 148, 4.5, 2.0, 1.0, filled=True)
        bronze_mask[112:144, x0 + 66:x0 + 98] = np.maximum(bronze_mask[112:144, x0 + 66:x0 + 98], 0.85)

    # --- Band 1 (y 256..512): T2 Ornate Carved Runic Frieze ---
    cy_b1 = 256 + 128
    draw_seg(emissive, 0, 256 + 44, SIZE - 1, 256 + 44, 3.2, 0.9)
    draw_seg(emissive, 0, 256 + 212, SIZE - 1, 256 + 212, 3.2, 0.9)
    for i, x0 in enumerate(range(48, SIZE, 96)):
        draw_rune_glyph(emissive, x0, cy_b1, 56.0, i, thick=3.6)
        # Carved frame box around each rune
        draw_seg(height, x0 - 38, cy_b1 - 42, x0 + 38, cy_b1 - 42, 4.0, 0.85)
        draw_seg(height, x0 - 38, cy_b1 + 42, x0 + 38, cy_b1 + 42, 4.0, 0.85)

    # --- Band 2 (y 512..768): T3 Pillar Vertical/Horizontal Groove Channels ---
    cy_b2 = 512 + 128
    for ry in [512 + 52, 512 + 78, 512 + 178, 512 + 204]:
        draw_seg(emissive, 0, ry, SIZE - 1, ry, 4.0, 1.0)
    for i, x0 in enumerate(range(64, SIZE, 128)):
        # Junction octagon / diamond socket
        draw_circle(emissive, x0, cy_b2, 28.0, 3.5, 1.0, filled=False)
        draw_rune_glyph(emissive, x0, cy_b2, 32.0, i + 2, thick=2.6)
        draw_seg(emissive, x0 - 64, cy_b2, x0 - 28, cy_b2, 3.5, 1.0)
        draw_seg(emissive, x0 + 28, cy_b2, x0 + 64, cy_b2, 3.5, 1.0)
        bronze_mask[cy_b2 - 36:cy_b2 + 36, x0 - 36:x0 + 36] = np.maximum(
            bronze_mask[cy_b2 - 36:cy_b2 + 36, x0 - 36:x0 + 36], 0.78
        )

    # --- Band 3 (y 768..1024): T4 Dense Conduit & Concentric Node Band ---
    cy_b3 = 768 + 128
    for ry in [768 + 42, 768 + 214]:
        draw_seg(emissive, 0, ry, SIZE - 1, ry, 3.8, 1.0)
    for i, x0 in enumerate(range(0, SIZE, 256)):
        draw_circle(emissive, x0 + 128, cy_b3, 52.0, 3.5, 1.0, filled=False)
        draw_circle(emissive, x0 + 128, cy_b3, 34.0, 2.5, 0.9, filled=False)
        draw_rune_glyph(emissive, x0 + 128, cy_b3, 40.0, i + 5, thick=2.8)
        draw_seg(emissive, x0, cy_b3 - 26, x0 + 76, cy_b3 - 26, 3.0, 1.0)
        draw_seg(emissive, x0, cy_b3 + 26, x0 + 76, cy_b3 + 26, 3.0, 1.0)
        draw_seg(emissive, x0 + 180, cy_b3 - 26, x0 + 256, cy_b3 - 26, 3.0, 1.0)
        draw_seg(emissive, x0 + 180, cy_b3 + 26, x0 + 256, cy_b3 + 26, 3.0, 1.0)

    # Carve circuit grooves into heightmap
    height = np.clip(height - emissive * 0.32, 0.0, 1.0)

    # Albedo: weathered limestone/granite + oxidized bronze rails + verdigris patina
    stone_base = np.stack([
        0.26 + noise_hi * 0.14 + noise_lo * 0.06,
        0.25 + noise_hi * 0.13 + noise_lo * 0.05,
        0.23 + noise_hi * 0.11 + noise_lo * 0.04,
    ], axis=-1)
    bronze_col = np.stack([
        0.46 + noise_hi * 0.14,
        0.34 + noise_hi * 0.11,
        0.20 + noise_hi * 0.08,
    ], axis=-1)
    # Subtle verdigris in cavities
    patina = np.clip((0.52 - noise_hi) * 2.5, 0.0, 1.0) * bronze_mask
    bronze_col[..., 0] = bronze_col[..., 0] * (1.0 - patina * 0.45) + 0.14 * patina * 0.45
    bronze_col[..., 1] = bronze_col[..., 1] * (1.0 - patina * 0.35) + 0.42 * patina * 0.35
    bronze_col[..., 2] = bronze_col[..., 2] * (1.0 - patina * 0.35) + 0.38 * patina * 0.35

    bm3 = bronze_mask[..., None]
    albedo = stone_base * (1.0 - bm3) + bronze_col * bm3
    # Darken carved circuit grooves in albedo
    albedo = albedo * (1.0 - emissive[..., None] * 0.65)
    albedo[..., 1] += emissive * 0.08
    albedo[..., 2] += emissive * 0.10

    rough = 0.84 - bronze_mask * 0.42 + (noise_hi - 0.5) * 0.18 - emissive * 0.45
    rough = np.clip(rough, 0.12, 0.96)

    write_png(os.path.join(OUT_DIR, "cav_trim_albedo.png"), np.clip(albedo * 255.0, 0, 255).astype(np.uint8))
    write_png(os.path.join(OUT_DIR, "cav_trim_normal.png"), height_to_normal(height, strength=5.5))
    write_png(os.path.join(OUT_DIR, "cav_trim_rough.png"), np.clip(rough * 255.0, 0, 255).astype(np.uint8))
    write_png(os.path.join(OUT_DIR, "cav_trim_emissive.png"), np.clip(emissive * 255.0, 0, 255).astype(np.uint8))


def generate_astrolabe_maps() -> None:
    """Radial concentric circuit & glyph maps for the Central Astrolabe."""
    noise_hi = fbm_grid(SIZE, SIZE, seed=303, octaves=5)
    yy, xx = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32)
    cx, cy = SIZE * 0.5, SIZE * 0.5
    dx, dy = xx - cx, yy - cy
    r = np.sqrt(dx * dx + dy * dy) / (SIZE * 0.5)
    ang = np.arctan2(dy, dx)

    em = np.zeros((SIZE, SIZE), dtype=np.float32)
    h = 0.58 + (noise_hi - 0.5) * 0.16

    # Concentric engraved rings & ticks
    for rad_n, thick in [(0.18, 0.012), (0.34, 0.014), (0.52, 0.016), (0.72, 0.018), (0.88, 0.020)]:
        ring = np.exp(-((r - rad_n) / thick) ** 2)
        em = np.maximum(em, ring)
        h -= ring * 0.25

    # Degree ticks & radial spokes
    ticks = np.power(np.maximum(0.0, np.cos(ang * 36.0)), 14.0) * (
        np.exp(-((r - 0.43) / 0.03) ** 2) + np.exp(-((r - 0.80) / 0.03) ** 2)
    )
    spokes = np.power(np.maximum(0.0, np.cos(ang * 4.0)), 24.0) * np.clip(1.0 - np.abs(r - 0.52) * 1.4, 0.0, 1.0)
    em = np.maximum(em, np.maximum(ticks * 0.85, spokes))

    # Spiral energy channels
    spiral_phase = np.sin(ang * 3.0 + r * 14.0)
    spiral = np.power(np.maximum(0.0, spiral_phase), 16.0) * np.exp(-((r - 0.26) / 0.14) ** 2)
    em = np.maximum(em, spiral)
    h = np.clip(h - em * 0.25, 0.0, 1.0)

    rough = np.clip(0.38 + (noise_hi - 0.5) * 0.25 - em * 0.20, 0.12, 0.90)
    write_png(os.path.join(OUT_DIR, "cav_astrolabe_emissive.png"), np.clip(em * 255.0, 0, 255).astype(np.uint8))
    write_png(os.path.join(OUT_DIR, "cav_astrolabe_normal.png"), height_to_normal(h, strength=4.5))
    write_png(os.path.join(OUT_DIR, "cav_astrolabe_rough.png"), np.clip(rough * 255.0, 0, 255).astype(np.uint8))


def generate_hologram_atlases() -> None:
    """High-contrast B&W Holographic Stellar Map & Glyph Interface Atlases (from image_79775a21.jpg)."""
    rng = np.random.default_rng(777)

    # 1. Stellar Map Atlas (1024x1024 B&W)
    stellar = np.zeros((SIZE, SIZE), dtype=np.float32)
    cx, cy = SIZE * 0.5, SIZE * 0.5
    for rad, th, val in [(140, 2.5, 0.95), (210, 1.8, 0.75), (290, 3.0, 1.0), (380, 1.6, 0.70), (455, 2.8, 0.92)]:
        draw_circle(stellar, cx, cy, rad, th, val)

    # Orbital ellipses & degree ticks
    for deg in range(0, 360, 10):
        a = math.radians(deg)
        r0 = 435 if deg % 30 == 0 else 445
        draw_seg(stellar, cx + math.cos(a) * r0, cy + math.sin(a) * r0, cx + math.cos(a) * 455, cy + math.sin(a) * 455, 1.8, 0.85)
    for deg in range(0, 360, 45):
        a = math.radians(deg)
        draw_seg(stellar, cx + math.cos(a) * 140, cy + math.sin(a) * 140, cx + math.cos(a) * 380, cy + math.sin(a) * 380, 1.4, 0.5)

    # Constellations in 4 quadrants
    constellations = [
        [(120, 140), (195, 105), (260, 155), (235, 235), (150, 225), (195, 105)],
        [(760, 120), (845, 145), (890, 220), (815, 265), (750, 200), (845, 145)],
        [(115, 760), (190, 725), (275, 780), (240, 865), (145, 850)],
        [(745, 770), (825, 735), (900, 790), (860, 880), (775, 855)],
    ]
    for pts in constellations:
        for i in range(len(pts) - 1):
            draw_seg(stellar, pts[i][0], pts[i][1], pts[i + 1][0], pts[i + 1][1], 1.6, 0.85)
        for px, py in pts:
            draw_circle(stellar, px, py, 5.0, 1.5, 1.0, filled=True)
            draw_circle(stellar, px, py, 10.0, 1.2, 0.65, filled=False)

    # Planetary orbit nodes on middle ring
    for a_deg, pr in [(32, 24), (158, 18), (242, 28)]:
        a = math.radians(a_deg)
        px, py = cx + math.cos(a) * 290, cy + math.sin(a) * 290
        draw_circle(stellar, px, py, pr, 2.0, 0.95, filled=False)
        draw_circle(stellar, px, py, pr * 0.45, 1.5, 0.85, filled=True)

    # Encrypted telemetry bars on left & right margins
    for side_x in [46, 860]:
        for row in range(12):
            ry = 340 + row * 28
            bar_w = float(rng.integers(32, 118))
            draw_seg(stellar, side_x, ry, side_x + bar_w, ry, 4.5, 0.82)
            draw_seg(stellar, side_x + bar_w + 10, ry, side_x + 124, ry, 2.0, 0.45)

    # Starfield pinpoints
    for _ in range(180):
        sx, sy = float(rng.integers(20, SIZE - 20)), float(rng.integers(20, SIZE - 20))
        draw_circle(stellar, sx, sy, float(rng.uniform(1.2, 2.6)), 1.0, float(rng.uniform(0.5, 1.0)), filled=True)

    write_png(os.path.join(OUT_DIR, "holo_stellar_map.png"), np.clip(stellar * 255.0, 0, 255).astype(np.uint8))

    # 2. Modular Glyph Interface Kit (4x4 grid, 1024x1024 B&W)
    kit = np.zeros((SIZE, SIZE), dtype=np.float32)
    cell = SIZE // 4
    for gy in range(4):
        for gx in range(4):
            ox, oy = gx * cell, gy * cell
            cx_c, cy_c = ox + cell * 0.5, oy + cell * 0.5
            # Outer cell frame brackets
            m = 18
            for sx, sy in [(ox + m, oy + m), (ox + cell - m, oy + m), (ox + m, oy + cell - m), (ox + cell - m, oy + cell - m)]:
                dx_s = 22 if sx < cx_c else -22
                dy_s = 22 if sy < cy_c else -22
                draw_seg(kit, sx, sy, sx + dx_s, sy, 2.4, 0.85)
                draw_seg(kit, sx, sy, sx, sy + dy_s, 2.4, 0.85)

            idx = gy * 4 + gx
            if idx % 4 == 0:
                draw_circle(kit, cx_c, cy_c, 74, 2.5, 0.95)
                draw_circle(kit, cx_c, cy_c, 48, 2.0, 0.80)
                draw_rune_glyph(kit, cx_c, cy_c, 58, idx, thick=3.2)
            elif idx % 4 == 1:
                # Telemetry spectrum & encrypted lines
                for r_i in range(7):
                    ry = oy + 46 + r_i * 26
                    bw = float(rng.integers(45, 175))
                    draw_seg(kit, ox + 36, ry, ox + 36 + bw, ry, 5.0, 0.92)
                for col_x in range(ox + 40, ox + cell - 40, 14):
                    bh = float(rng.integers(12, 46))
                    draw_seg(kit, col_x, oy + cell - 34, col_x, oy + cell - 34 - bh, 4.0, 0.78)
            elif idx % 4 == 2:
                # Waveform + orbital diamond
                prev_pt = None
                for k in range(18):
                    wx = ox + 32 + k * 11.2
                    wy = cy_c + math.sin(k * 0.75 + idx) * 44.0 * math.cos(k * 0.25)
                    if prev_pt is not None:
                        draw_seg(kit, prev_pt[0], prev_pt[1], wx, wy, 2.8, 0.95)
                    prev_pt = (wx, wy)
                draw_seg(kit, ox + 30, cy_c, ox + cell - 30, cy_c, 1.4, 0.45)
            else:
                # Constellation & targeting triangle
                pts = [
                    (cx_c - 64, cy_c + 42),
                    (cx_c - 18, cy_c - 58),
                    (cx_c + 58, cy_c - 22),
                    (cx_c + 24, cy_c + 56),
                    (cx_c - 64, cy_c + 42),
                ]
                for k in range(len(pts) - 1):
                    draw_seg(kit, pts[k][0], pts[k][1], pts[k + 1][0], pts[k + 1][1], 2.2, 0.92)
                for px, py in pts[:-1]:
                    draw_circle(kit, px, py, 5.5, 1.5, 1.0, filled=True)
                draw_rune_glyph(kit, cx_c, cy_c, 44, idx + 3, thick=2.6)

    write_png(os.path.join(OUT_DIR, "holo_glyph_kit.png"), np.clip(kit * 255.0, 0, 255).astype(np.uint8))


def generate_portal_facade_textures() -> None:
    """Monumental Portal Spandrel & Arch Frame PBR + High-Contrast Cyan Emissive Mask (from reference sheet)."""
    noise_hi = fbm_grid(SIZE, SIZE, seed=505, octaves=4)
    em = np.zeros((SIZE, SIZE), dtype=np.float32)
    h = 0.56 + (noise_hi - 0.5) * 0.14
    bronze = np.zeros((SIZE, SIZE), dtype=np.float32)

    cx = SIZE * 0.5
    # Central top keystone emblem (above arch crown: y in 60..220)
    draw_circle(em, cx, 130, 34.0, 4.0, 1.0, False)
    draw_circle(em, cx, 130, 15.0, 3.0, 1.0, False)
    draw_seg(em, cx, 78, cx, 182, 3.8, 1.0)
    draw_seg(em, cx - 54, 130, cx + 54, 130, 3.8, 1.0)
    draw_seg(em, cx - 320, 130, cx - 64, 130, 4.2, 1.0)
    draw_seg(em, cx + 64, 130, cx + 320, 130, 4.2, 1.0)

    # Symmetrical spandrel circuit traces (left & right corners above arch)
    for side in (-1.0, 1.0):
        # Corner nodal ring
        nx, ny = cx + side * 380, 145
        draw_circle(em, nx, ny, 48.0, 3.8, 1.0, False)
        draw_circle(em, nx, ny, 24.0, 3.0, 0.9, False)
        draw_circle(em, nx, ny, 8.0, 2.0, 1.0, True)
        # Stepped circuit conduits
        pts = [
            (cx + side * 66, 98),
            (cx + side * 240, 98),
            (cx + side * 285, 145),
            (cx + side * 332, 145),
        ]
        for k in range(len(pts) - 1):
            draw_seg(em, pts[k][0], pts[k][1], pts[k + 1][0], pts[k + 1][1], 3.4, 1.0)
        pts2 = [
            (cx + side * 380, 195),
            (cx + side * 380, 340),
            (cx + side * 310, 400),
            (cx + side * 260, 400),
        ]
        for k in range(len(pts2) - 1):
            draw_seg(em, pts2[k][0], pts2[k][1], pts2[k + 1][0], pts2[k + 1][1], 3.6, 1.0)
        draw_circle(em, cx + side * 246, 400, 10.0, 2.5, 1.0, True)
        # Vertical side pillar runic conduits
        px = cx + side * 442
        draw_seg(em, px, 60, px, SIZE - 60, 4.0, 0.95)
        for ry in range(260, 920, 110):
            draw_rune_glyph(em, px - side * 26, ry, 42.0, ry // 110, thick=3.2)
            draw_seg(em, px, ry, px - side * 12, ry, 3.0, 0.9)
            bronze[ry - 48:ry + 48, int(min(px, px - side * 48)):int(max(px, px - side * 48))] = 0.85

    # Horizontal & vertical stone frame molding
    for y_bar in [44, 224, 980]:
        draw_seg(h, 0, y_bar, SIZE - 1, y_bar, 18.0, 0.88)
        bronze[max(0, y_bar - 14):min(SIZE, y_bar + 14), :] = 0.82

    h = np.clip(h - em * 0.32, 0.0, 1.0)
    # Rich weathered dark slate-sandstone & bronze framing so #00FFFF circuits pop with crisp contrast
    stone = np.stack([0.24 + noise_hi * 0.14, 0.21 + noise_hi * 0.11, 0.17 + noise_hi * 0.08], axis=-1)
    brz = np.stack([0.48 + noise_hi * 0.14, 0.34 + noise_hi * 0.10, 0.19 + noise_hi * 0.06], axis=-1)
    alb = stone * (1.0 - bronze[..., None]) + brz * bronze[..., None]
    alb = alb * (1.0 - em[..., None] * 0.65)
    rgh = np.clip(0.86 - bronze * 0.44 - em * 0.42 + (noise_hi - 0.5) * 0.10, 0.14, 0.96)

    write_png(os.path.join(OUT_DIR, "cav_portal_albedo.png"), np.clip(alb * 255.0, 0, 255).astype(np.uint8))
    write_png(os.path.join(OUT_DIR, "cav_portal_normal.png"), height_to_normal(h, strength=5.0))
    write_png(os.path.join(OUT_DIR, "cav_portal_rough.png"), np.clip(rgh * 255.0, 0, 255).astype(np.uint8))
    write_png(os.path.join(OUT_DIR, "cav_portal_emissive.png"), np.clip(em * 255.0, 0, 255).astype(np.uint8))


def generate_stylized_sandstone_and_ripples() -> None:
    """Crisp stratified desert sandstone (horizontal sedimentary ledges + fine mineral grain, zero dark veins) + 512x512 sand ripples."""
    n_lo = fbm_grid(SIZE, SIZE, seed=811, octaves=4)
    n_mid = fbm_grid(SIZE, SIZE, seed=853, octaves=5)
    n_hi = fbm_grid(SIZE, SIZE, seed=823, octaves=6)
    yy, xx = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32)
    u = xx / SIZE
    v = yy / SIZE

    # Sedimentary horizontal sandstone layers with terraced color steps & subtle wind-eroded bedding planes
    warp_v = (n_lo - 0.5) * 0.075 + (n_mid - 0.5) * 0.025
    v_str = (v + warp_v) * 6.0
    step_idx = np.floor(v_str)
    step_frac = v_str - step_idx
    # Subtle horizontal bedding cracks strictly along strata boundaries (no meandering contour worms)
    bed_seam = np.exp(-((step_frac - 0.0) / 0.045) ** 2) + np.exp(-((step_frac - 1.0) / 0.045) ** 2)
    fine_seam = np.exp(-((np.abs(np.sin(v_str * math.pi * 3.0 + (n_mid - 0.5) * 0.4))) / 0.08) ** 2) * 0.45
    strata = np.clip(0.5 + 0.34 * np.sin(v_str * math.tau * 0.5 + 0.4) + 0.18 * np.sin(v_str * math.tau * 2.0) + (n_lo - 0.5) * 0.25, 0.0, 1.0)
    # Soft stepped cliff grain & subtle vertical canyon joint shadows
    joint_v = np.clip(1.0 - np.abs(np.sin((u + n_lo * 0.15) * math.tau * 3.0)) * 7.0, 0.0, 1.0) * 0.35
    ao = np.clip(1.0 - bed_seam * 0.44 - fine_seam * 0.22 - joint_v * 0.30, 0.42, 1.0)

    h = np.clip(0.52 + strata * 0.30 + (n_hi - 0.5) * 0.16 - bed_seam * 0.34 - joint_v * 0.20, 0.0, 1.0)
    # Warm sunlit golden-ochre & terracotta desert sandstone palette (stylized, crisp contrast)
    r = (0.88 * strata + 0.68 * (1.0 - strata) + (n_hi - 0.5) * 0.10) * ao
    g = (0.60 * strata + 0.43 * (1.0 - strata) + (n_hi - 0.5) * 0.08) * ao
    b = (0.34 * strata + 0.23 * (1.0 - strata) + (n_hi - 0.5) * 0.05) * ao
    alb = np.stack([r, g, b], axis=-1)
    rgh = np.clip(0.84 + (1.0 - ao) * 0.10 - strata * 0.05, 0.68, 0.96)

    write_png(os.path.join(OUT_DIR, "cav_sandstone_albedo.png"), np.clip(alb * 255.0, 0, 255).astype(np.uint8))
    write_png(os.path.join(OUT_DIR, "cav_sandstone_normal.png"), height_to_normal(h, strength=6.0))
    write_png(os.path.join(OUT_DIR, "cav_sandstone_rough.png"), np.clip(rgh * 255.0, 0, 255).astype(np.uint8))

    # Seamless 512x512 Wind-Swept Sand Ripples
    rsz = 512
    rn = fbm_grid(rsz, rsz, seed=907, octaves=3)
    ry, rx = np.mgrid[0:rsz, 0:rsz].astype(np.float32)
    ru, rv = rx / rsz, ry / rsz
    phase = (rv * 12.0 + np.sin(ru * math.tau * 2.0) * 0.35 + (rn - 0.5) * 0.45) * math.tau
    # Asymmetric wind ripple profile (sharp crest, gentle windward slope)
    rip = 0.5 + 0.38 * np.sin(phase) + 0.12 * np.sin(phase * 2.0 + 0.6)
    sand_rgh = np.clip(0.76 - rip * 0.24 + (rn - 0.5) * 0.08, 0.44, 0.88)
    write_png(os.path.join(OUT_DIR, "sand_ripples_normal.png"), height_to_normal(rip, strength=3.6))
    write_png(os.path.join(OUT_DIR, "sand_ripples_rough.png"), np.clip(sand_rgh * 255.0, 0, 255).astype(np.uint8))


if __name__ == "__main__":
    os.makedirs(OUT_DIR, exist_ok=True)
    generate_trim_sheets()
    generate_astrolabe_maps()
    generate_hologram_atlases()
    generate_portal_facade_textures()
    generate_stylized_sandstone_and_ripples()
    print("[CAV_TEX] All Ancient Cavern textures generated successfully.")
