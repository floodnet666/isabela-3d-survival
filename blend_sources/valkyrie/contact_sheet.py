"""Gera folha de contato (grade 4xN) de PNGs RGBA sobre fundo claro para gates de revisão.

Uso: uv run --with pillow python blend_sources/valkyrie/contact_sheet.py <out.png> <img1> [img2 ...]
"""
from __future__ import annotations

import logging
import sys
from pathlib import Path

from PIL import Image, ImageDraw

log = logging.getLogger("contact_sheet")
TILE, COLS = 384, 4


def main() -> int:
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(name)s: %(message)s")
    if len(sys.argv) < 3:
        log.error("uso: contact_sheet.py <out.png> <img...>")
        return 2
    out, paths = Path(sys.argv[1]), [Path(p) for p in sys.argv[2:]]
    rows = (len(paths) + COLS - 1) // COLS
    sheet = Image.new("RGBA", (COLS * TILE, rows * (TILE + 20)), (236, 236, 242, 255))
    draw = ImageDraw.Draw(sheet)
    for i, p in enumerate(paths):
        try:
            im = Image.open(p).convert("RGBA")
        except OSError as exc:
            log.error("falha ao abrir %s: %s", p, exc)
            return 1
        im.thumbnail((TILE - 8, TILE - 8), Image.Resampling.LANCZOS)
        ox = (i % COLS) * TILE + (TILE - im.width) // 2
        oy = (i // COLS) * (TILE + 20) + 20 + (TILE - im.height) // 2
        sheet.alpha_composite(im, (ox, oy))
        draw.text(((i % COLS) * TILE + 6, (i // COLS) * (TILE + 20) + 4), p.stem, fill=(20, 20, 30, 255))
    out.parent.mkdir(parents=True, exist_ok=True)
    sheet.convert("RGB").save(out)
    log.info("CONTACT_SHEET_OK %s", out)
    return 0


if __name__ == "__main__":
    sys.exit(main())
