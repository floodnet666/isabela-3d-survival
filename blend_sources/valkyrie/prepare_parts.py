"""Fase 0.1 — recorta o conceito da Valkyrie em 8 partes com sobreposição nas juntas.

Uso: uv run --with pillow python blend_sources/valkyrie/prepare_parts.py <conceito.png> <out_dir>
Gera <out_dir>/{part}_front.png (1024², RGBA) e <out_dir>/crop_boxes.json com o mapeamento
pixel_original -> canvas, usado no alinhamento da Fase 2.
"""
from __future__ import annotations

import json
import logging
import sys
from pathlib import Path

from PIL import Image

log = logging.getLogger("prepare_parts")

CANVAS = 1024
PAD_RATIO = 0.08
OVERLAP_PX = 14  # ~10% de um segmento de membro no conceito 764x1024

# Marcos medidos sobre grade no conceito original (pixels).
LANDMARKS = {
    "shoulder_right": (270, 235), "wrist_right": (138, 422),  # direita da personagem = esquerda da imagem
    "shoulder_left": (495, 235), "wrist_left": (625, 422),
    "crotch_y": 530, "neck_y": 205, "midline_x": 382,
}


def _axis_t(px: float, py: float, a: tuple, b: tuple) -> float:
    ax, ay = b[0] - a[0], b[1] - a[1]
    n2 = ax * ax + ay * ay
    return ((px - a[0]) * ax + (py - a[1]) * ay) / n2 * (n2 ** 0.5)


def _in_torso(x: int, y: int) -> bool:
    if y < 170 or y > 565:
        return False
    if y < 305:
        return 284 <= x <= 480
    if y < 350:
        return 290 <= x <= 474
    return 255 <= x <= 509


def _in_head(x: int, y: int) -> bool:
    if y < 20 or y > 225:
        return False
    return 280 <= x <= 485 if y <= 200 else 290 <= x <= 475


def _arm_side_region(x: int, y: int, side: str) -> bool:
    """Região do membro superior inteiro (braço+mão) de um lado, com sobreposição no ombro."""
    if y < 200 or y > 560:
        return False
    if side == "right":
        if y < 305:
            return x < 310
        if y < 350:
            return x < 285
        return x < 252
    if y < 305:
        return x > 454
    if y < 350:
        return x > 479
    return x > 512


def _make_mask_fn(part: str):
    lm = LANDMARKS
    if part == "01_head":
        return _in_head
    if part == "02_torso":
        return _in_torso
    if part in ("03_arm_right", "05_hand_right", "04_arm_left", "06_hand_left"):
        side = "right" if part.endswith("right") else "left"
        sh, wr = lm[f"shoulder_{side}"], lm[f"wrist_{side}"]
        t_w = _axis_t(*wr, sh, wr)
        is_arm = part.startswith(("03", "04"))

        def fn(x: int, y: int) -> bool:
            if not _arm_side_region(x, y, side):
                return False
            t = _axis_t(x, y, sh, wr)
            return t <= t_w + OVERLAP_PX if is_arm else t >= t_w - OVERLAP_PX
        return fn
    if part == "07_leg_right":
        return lambda x, y: 495 <= y <= 1012 and 240 <= x < lm["midline_x"]
    if part == "08_leg_left":
        return lambda x, y: 495 <= y <= 1012 and lm["midline_x"] <= x <= 524
    raise ValueError(f"parte desconhecida: {part}")


PARTS = ["01_head", "02_torso", "03_arm_right", "04_arm_left",
         "05_hand_right", "06_hand_left", "07_leg_right", "08_leg_left"]


def extract(img: Image.Image, part: str) -> tuple[Image.Image, dict]:
    w, h = img.size
    fn = _make_mask_fn(part)
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    src, dst = img.load(), out.load()
    for y in range(h):
        for x in range(w):
            if fn(x, y):
                dst[x, y] = src[x, y]
    bbox = out.getchannel("A").getbbox()
    if bbox is None:
        raise RuntimeError(f"{part}: máscara vazia")
    crop = out.crop(bbox)
    cw, ch = crop.size
    target = int(CANVAS * (1.0 - 2 * PAD_RATIO))
    scale = min(target / cw, target / ch)
    nw, nh = max(1, round(cw * scale)), max(1, round(ch * scale))
    ox, oy = (CANVAS - nw) // 2, (CANVAS - nh) // 2
    canvas = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    resized = crop.resize((nw, nh), Image.Resampling.LANCZOS)
    canvas.paste(resized, (ox, oy), resized)
    meta = {"bbox_src_px": list(bbox), "scale_src_to_canvas": scale,
            "canvas_offset_px": [ox, oy], "canvas_size": CANVAS}
    return canvas, meta


def main() -> int:
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(name)s: %(message)s")
    if len(sys.argv) != 3:
        log.error("uso: prepare_parts.py <conceito.png> <out_dir>")
        return 2
    src_path, out_dir = Path(sys.argv[1]), Path(sys.argv[2])
    try:
        img = Image.open(src_path).convert("RGBA")
    except (OSError, ValueError) as exc:
        log.error("falha ao abrir %s: %s", src_path, exc)
        return 1
    out_dir.mkdir(parents=True, exist_ok=True)
    boxes = {"source": str(src_path), "source_size": list(img.size),
             "overlap_px": OVERLAP_PX, "landmarks_px": LANDMARKS, "parts": {}}
    for part in PARTS:
        canvas, meta = extract(img, part)
        canvas.save(out_dir / f"{part}_front.png")
        boxes["parts"][part] = meta
        log.info("%s bbox=%s scale=%.3f", part, meta["bbox_src_px"], meta["scale_src_to_canvas"])
    (out_dir / "crop_boxes.json").write_text(json.dumps(boxes, indent=2), encoding="utf-8")
    log.info("PREPARE_PARTS_OK %d partes -> %s", len(PARTS), out_dir)
    return 0


if __name__ == "__main__":
    sys.exit(main())
