"""Assemble the 33.50s 1080p60 Isabela 3D gameplay trailer with biome badges, title card, and music+SFX mix."""

from __future__ import annotations

import json
import re
import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parents[2]
CHOREOGRAPHY_GD = ROOT / "tools" / "trailer" / "trailer_choreography.gd"
CLIPS_DIR = ROOT / "builds" / "trailer_clips"
OUT_MP4 = ROOT / "builds" / "isabela_gameplay_trailer.mp4"
MUSIC_OGG = ROOT / "assets" / "audio" / "music" / "punk_rock_loop.ogg"
STINGER_OGG = ROOT / "assets" / "audio" / "sfx" / "wave_start.ogg"
MENU_BG_PNG = ROOT / "assets" / "ui" / "main_menu_bg.png"

WIDTH = 1920
HEIGHT = 1080
FPS = 60
CARD_DUR = 2.12

BADGE_SPECS: dict[str, dict] = {
    "shot_01": {"tag": "BIOMA 01", "line1": "COSTA", "line2": "ESPELHADA", "accent": "#38BDF8", "in": 0.30, "out": 2.45},
    "shot_04": {"tag": "BIOMA 02", "line1": "PIRÂMIDE", "line2": "SOLAR", "accent": "#FFB830", "in": 0.18, "out": 2.45},
    "shot_06": {"tag": "BIOMA 03", "line1": "NAVE-MÃE", "line2": "REATOR", "accent": "#22D3EE", "in": 0.18, "out": 2.35},
    "shot_08": {"tag": "BIOMA 04", "line1": "GELEIRA", "line2": "CRIOGÊNICA", "accent": "#38E8FF", "in": 0.18, "out": 2.35},
    "shot_10": {"tag": "BIOMA 05", "line1": "CALDEIRA", "line2": "VULCÂNICA", "accent": "#FF420A", "in": 0.18, "out": 2.35},
}


def parse_shot_specs() -> list[dict]:
    src = CHOREOGRAPHY_GD.read_text(encoding="utf-8")
    order_m = re.search(r"func get_shot_order\(\).*?return\s*\[(.*?)\]", src, re.S)
    if not order_m:
        raise RuntimeError("Could not parse get_shot_order() from trailer_choreography.gd")
    order = re.findall(r'"(shot_\d+)"', order_m.group(1))
    specs: list[dict] = []
    for sid in order:
        pat = rf'"{sid}":\s*\{{(.*?)\n\s*\}}'
        m = re.search(pat, src, re.S)
        if not m:
            raise RuntimeError(f"Could not find spec block for {sid}")
        block = m.group(1)
        dur_m = re.search(r'"dur":\s*([0-9.]+)', block)
        warm_m = re.search(r'"warmup":\s*([0-9.]+)', block)
        if not dur_m or not warm_m:
            raise RuntimeError(f"Missing dur/warmup for {sid}")
        specs.append({
            "id": sid,
            "dur": float(dur_m.group(1)),
            "warmup": float(warm_m.group(1)),
            "avi": CLIPS_DIR / f"{sid}.avi",
        })
    return specs


def load_font(candidates: list[str], size: int, bold: bool = False) -> ImageFont.FreeTypeFont:
    for p in candidates:
        fp = Path(p)
        if fp.exists():
            f = ImageFont.truetype(str(fp), size=size)
            if bold and fp.name.lower() == "bahnschrift.ttf":
                try:
                    f.set_variation_by_name("Bold")
                except Exception:
                    pass
            return f
    return ImageFont.load_default()


def hex_rgba(hex_str: str, alpha: int = 255) -> tuple[int, int, int, int]:
    h = hex_str.lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), alpha)


def render_biome_badges() -> dict[str, Path]:
    tag_font = load_font([r"C:\Windows\Fonts\segoeuib.ttf", r"C:\Windows\Fonts\bahnschrift.ttf"], 14, True)
    title_font = load_font([r"C:\Windows\Fonts\bahnschrift.ttf", r"C:\Windows\Fonts\segoeuib.ttf", r"C:\Windows\Fonts\impact.ttf"], 22, True)
    paths: dict[str, Path] = {}
    for sid, spec in BADGE_SPECS.items():
        img = Image.new("RGBA", (WIDTH, HEIGHT), (0, 0, 0, 0))
        draw = ImageDraw.Draw(img)
        x0, y0, w, h = 22, 18, 224, 72
        acc = hex_rgba(spec["accent"], 255)
        border = hex_rgba(spec["accent"], 175)
        draw.rounded_rectangle([x0, y0, x0 + w, y0 + h], radius=6, fill=(8, 12, 20, 204), outline=border, width=1)
        draw.rectangle([x0, y0 + 6, x0 + 5, y0 + h - 6], fill=acc)
        draw.text((x0 + 16, y0 + 9), spec["tag"], font=tag_font, fill=acc)
        draw.text((x0 + 16, y0 + 27), spec["line1"], font=title_font, fill=(246, 249, 255, 255))
        draw.text((x0 + 16, y0 + 48), spec["line2"], font=title_font, fill=(224, 234, 248, 245))
        out = CLIPS_DIR / f"badge_{sid}.png"
        img.save(out)
        paths[sid] = out
    return paths


def render_title_card_layers() -> tuple[Path, Path]:
    bg_src = Image.open(MENU_BG_PNG).convert("RGB")
    bg_w, bg_h = 2160, 1215
    scale = max(bg_w / bg_src.width, bg_h / bg_src.height)
    resized = bg_src.resize((round(bg_src.width * scale), round(bg_src.height * scale)), Image.Resampling.LANCZOS)
    left = (resized.width - bg_w) // 2
    top = (resized.height - bg_h) // 2
    bg_crop = resized.crop((left, top, left + bg_w, top + bg_h))
    bg_out = CLIPS_DIR / "card_bg.png"
    bg_crop.save(bg_out)

    fg = Image.new("RGBA", (WIDTH, HEIGHT), (0, 0, 0, 0))
    vig = Image.new("RGBA", (WIDTH, HEIGHT), (0, 0, 0, 0))
    vd = ImageDraw.Draw(vig)
    vd.rectangle([0, 0, WIDTH, HEIGHT], fill=(6, 8, 14, 118))
    cx, cy = WIDTH // 2, HEIGHT // 2
    vd.ellipse([cx - 640, cy - 300, cx + 640, cy + 300], fill=(8, 10, 18, 175))
    vig = vig.filter(ImageFilter.GaussianBlur(radius=48))
    fg = Image.alpha_composite(fg, vig)

    draw = ImageDraw.Draw(fg)
    f_over = load_font([r"C:\Windows\Fonts\segoeuib.ttf", r"C:\Windows\Fonts\bahnschrift.ttf"], 22, True)
    f_title = load_font([r"C:\Windows\Fonts\bahnschrift.ttf", r"C:\Windows\Fonts\impact.ttf"], 136, True)
    f_sub = load_font([r"C:\Windows\Fonts\segoeuib.ttf", r"C:\Windows\Fonts\bahnschrift.ttf"], 28, True)
    f_cta = load_font([r"C:\Windows\Fonts\segoeuib.ttf", r"C:\Windows\Fonts\bahnschrift.ttf"], 24, True)

    over_txt = "A R E N A   D E   S O B R E V I V Ê N C I A   3 D"
    title_txt = "I S A B E L A"
    sub_txt = "5 BIOMAS   •   7 ARMAS   •   CERCO ORBITAL"
    cta_txt = "SOBREVIVA À ONDA ORBITAL"

    draw.line([(cx - 340, cy - 135), (cx + 340, cy - 135)], fill=(242, 184, 92, 160), width=2)
    draw.text((cx, cy - 165), over_txt, font=f_over, fill=(242, 184, 92, 245), anchor="mm")
    draw.text((cx + 4, cy - 26), title_txt, font=f_title, fill=(10, 6, 8, 220), anchor="mm")
    draw.text((cx, cy - 30), title_txt, font=f_title, fill=(250, 240, 220, 255), anchor="mm")
    draw.text((cx, cy + 80), sub_txt, font=f_sub, fill=(110, 214, 255, 245), anchor="mm")
    draw.line([(cx - 260, cy + 122), (cx + 260, cy + 122)], fill=(56, 189, 248, 160), width=2)

    pill_w, pill_h = 410, 48
    draw.rounded_rectangle(
        [cx - pill_w // 2, cy + 150, cx + pill_w // 2, cy + 150 + pill_h],
        radius=6,
        fill=(32, 20, 14, 215),
        outline=(242, 184, 92, 220),
        width=2,
    )
    draw.text((cx, cy + 174), cta_txt, font=f_cta, fill=(255, 232, 185, 255), anchor="mm")

    fg_out = CLIPS_DIR / "card_fg.png"
    fg.save(fg_out)
    return bg_out, fg_out


def probe_has_audio(path: Path) -> bool:
    res = subprocess.run(
        ["ffprobe", "-v", "error", "-select_streams", "a", "-show_entries", "stream=codec_type", "-of", "json", str(path)],
        capture_output=True, text=True, check=True,
    )
    data = json.loads(res.stdout or "{}")
    return len(data.get("streams", [])) > 0


def assemble() -> None:
    specs = parse_shot_specs()
    for s in specs:
        if not s["avi"].exists():
            raise FileNotFoundError(f"Missing captured clip: {s['avi']}")

    badges = render_biome_badges()
    card_bg, card_fg = render_title_card_layers()

    total_gameplay = sum(s["dur"] for s in specs)
    total_dur = round(total_gameplay + CARD_DUR, 2)
    print(f"Total timeline: gameplay={total_gameplay:.2f}s + card={CARD_DUR:.2f}s = {total_dur:.2f}s")

    cmd: list[str] = ["ffmpeg", "-y", "-hide_banner"]
    filter_parts: list[str] = []
    v_labels: list[str] = []
    a_labels: list[str] = []

    idx = 0
    shot_indices: dict[str, int] = {}
    for s in specs:
        cmd.extend(["-i", str(s["avi"])])
        shot_indices[s["id"]] = idx
        idx += 1

    badge_indices: dict[str, int] = {}
    for sid, bpath in badges.items():
        cmd.extend(["-loop", "1", "-t", "5.0", "-i", str(bpath)])
        badge_indices[sid] = idx
        idx += 1

    cmd.extend(["-loop", "1", "-t", str(CARD_DUR), "-i", str(card_bg)])
    card_bg_idx = idx
    idx += 1

    cmd.extend(["-loop", "1", "-t", str(CARD_DUR), "-i", str(card_fg)])
    card_fg_idx = idx
    idx += 1

    cmd.extend(["-stream_loop", "3", "-i", str(MUSIC_OGG)])
    music_idx = idx
    idx += 1

    stinger_idx = None
    if STINGER_OGG.exists():
        cmd.extend(["-i", str(STINGER_OGG)])
        stinger_idx = idx
        idx += 1

    for s in specs:
        sid = s["id"]
        si = shot_indices[sid]
        warm = s["warmup"]
        dur = s["dur"]
        v_chain = (
            f"[{si}:v]trim=start={warm:.4f}:duration={dur:.4f},setpts=PTS-STARTPTS,"
            f"fps={FPS},scale={WIDTH}:{HEIGHT}:flags=lanczos,setsar=1,"
            f"eq=contrast=1.04:saturation=1.06,unsharp=3:3:0.30"
        )
        if sid == "shot_04":
            v_chain += ",fade=t=in:st=0:d=0.18:color=0xA6F0FF"
        v_base = f"vb_{si}"
        filter_parts.append(f"{v_chain}[{v_base}]")

        if sid in badges:
            bi = badge_indices[sid]
            bspec = BADGE_SPECS[sid]
            t_in = bspec["in"]
            t_out = min(bspec["out"], dur - 0.25)
            b_lbl = f"bov_{si}"
            v_out = f"v_{si}"
            filter_parts.append(
                f"[{bi}:v]format=rgba,fade=t=in:st={t_in:.2f}:d=0.22:alpha=1,"
                f"fade=t=out:st={t_out:.2f}:d=0.24:alpha=1[{b_lbl}]"
            )
            filter_parts.append(f"[{v_base}][{b_lbl}]overlay=0:0:shortest=1[{v_out}]")
            v_labels.append(f"[{v_out}]")
        else:
            v_labels.append(f"[{v_base}]")

        if probe_has_audio(s["avi"]):
            a_out = f"a_{si}"
            fade_out_st = max(0.05, dur - 0.025)
            filter_parts.append(
                f"[{si}:a]atrim=start={warm:.4f}:duration={dur:.4f},asetpts=PTS-STARTPTS,"
                f"aformat=sample_fmts=fltp:sample_rates=48000:channel_layouts=stereo,"
                f"afade=t=in:st=0:d=0.025,afade=t=out:st={fade_out_st:.4f}:d=0.025[{a_out}]"
            )
            a_labels.append(f"[{a_out}]")
        else:
            a_out = f"a_{si}"
            filter_parts.append(f"anullsrc=r=48000:cl=stereo,atrim=0:{dur:.4f}[{a_out}]")
            a_labels.append(f"[{a_out}]")

    # Card Final (Shot 12): gentle slow zoom on background + crisp foreground overlay + fade from white + fade out black
    card_frames = round(CARD_DUR * FPS)
    filter_parts.append(
        f"[{card_bg_idx}:v]zoompan=z='1.0+0.07*on/{card_frames}':"
        f"x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':d={card_frames}:s={WIDTH}x{HEIGHT}:fps={FPS},setsar=1[cbg]"
    )
    filter_parts.append(
        f"[cbg][{card_fg_idx}:v]overlay=0:0:shortest=1,"
        f"fade=t=in:st=0:d=0.16:color=white,"
        f"fade=t=out:st={CARD_DUR - 0.35:.4f}:d=0.35:color=black[v_card]"
    )
    v_labels.append("[v_card]")

    if stinger_idx is not None:
        filter_parts.append(
            f"[{stinger_idx}:a]aformat=sample_fmts=fltp:sample_rates=48000:channel_layouts=stereo,"
            f"volume=-8dB,apad=whole_dur={CARD_DUR:.4f},atrim=0:{CARD_DUR:.4f},"
            f"afade=t=out:st={CARD_DUR - 0.35:.4f}:d=0.35[a_card]"
        )
    else:
        filter_parts.append(f"anullsrc=r=48000:cl=stereo,atrim=0:{CARD_DUR:.4f}[a_card]")
    a_labels.append("[a_card]")

    n_segs = len(v_labels)
    filter_parts.append(f"{''.join(v_labels)}concat=n={n_segs}:v=1:a=0,format=yuv420p[vout]")
    filter_parts.append(f"{''.join(a_labels)}concat=n={n_segs}:v=0:a=1,asplit=2[sfx_sc][sfx_mix]")
    filter_parts.append(
        f"[{music_idx}:a]aformat=sample_fmts=fltp:sample_rates=48000:channel_layouts=stereo,"
        f"atrim=0:{total_dur:.4f},asetpts=PTS-STARTPTS,"
        f"afade=t=in:st=0:d=0.18,afade=t=out:st={total_dur - 1.55:.4f}:d=1.55,volume=0.88[mus_trim]"
    )
    filter_parts.append(
        "[mus_trim][sfx_sc]sidechaincompress=threshold=0.08:ratio=2.2:attack=15:release=180:level_sc=1[mus_duck]"
    )
    filter_parts.append(
        "[mus_duck][sfx_mix]amix=inputs=2:duration=first:normalize=0,"
        "loudnorm=I=-14:TP=-1.5:LRA=9[aout]"
    )

    filter_script = CLIPS_DIR / "trailer_filter.txt"
    filter_script.write_text(";\n".join(filter_parts), encoding="utf-8")

    cmd.extend([
        "-filter_complex_script", str(filter_script),
        "-map", "[vout]", "-map", "[aout]",
        "-c:v", "libx264", "-preset", "slow", "-crf", "17", "-pix_fmt", "yuv420p",
        "-c:a", "aac", "-b:a", "320k", "-ar", "48000",
        "-movflags", "+faststart",
        str(OUT_MP4),
    ])
    print("Running FFmpeg assemble...")
    subprocess.run(cmd, check=True)
    generate_contact_sheet(specs)


def generate_contact_sheet(specs: list[dict]) -> None:
    thumbs: list[Image.Image] = []
    t_cursor = 0.0
    sample_fracs = {
        "shot_01": 0.72, "shot_02": 0.45, "shot_03": 0.78, "shot_04": 0.55,
        "shot_05": 0.35, "shot_06": 0.52, "shot_07": 0.50, "shot_08": 0.50,
        "shot_09": 0.52, "shot_10": 0.40, "shot_11": 0.65,
    }
    entries = [(s["id"], s["dur"], sample_fracs.get(s["id"], 0.5)) for s in specs]
    entries.append(("shot_12_card", CARD_DUR, 0.55))

    for sid, dur, frac in entries:
        ts = t_cursor + dur * frac
        t_cursor += dur
        png_path = CLIPS_DIR / f"audit_{sid}.png"
        subprocess.run(
            ["ffmpeg", "-y", "-hide_banner", "-loglevel", "error", "-ss", f"{ts:.3f}", "-i", str(OUT_MP4), "-frames:v", "1", str(png_path)],
            check=True,
        )
        im = Image.open(png_path).convert("RGB").resize((640, 360), Image.Resampling.LANCZOS)
        d = ImageDraw.Draw(im)
        font = load_font([r"C:\Windows\Fonts\consolab.ttf", r"C:\Windows\Fonts\arialbd.ttf"], 18)
        d.rectangle([8, 8, 220, 36], fill=(0, 0, 0))
        d.text((14, 12), f"{sid} @{ts:.2f}s", font=font, fill=(255, 220, 120))
        thumbs.append(im)

    sheet = Image.new("RGB", (640 * 4, 360 * 3), (12, 14, 18))
    for i, th in enumerate(thumbs):
        gx, gy = (i % 4) * 640, (i // 4) * 360
        sheet.paste(th, (gx, gy))
    sheet_path = CLIPS_DIR / "contact_sheet.png"
    sheet.save(sheet_path)
    print(f"Contact sheet written to {sheet_path}")


if __name__ == "__main__":
    try:
        assemble()
    except Exception as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        sys.exit(1)
