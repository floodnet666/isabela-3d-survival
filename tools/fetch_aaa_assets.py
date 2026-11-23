#!/usr/bin/env python3
"""Fetches curated CC0 PBR packs (AmbientCG) and 1K glTF 3D photogrammetry models (Poly Haven)."""

from __future__ import annotations

import json
import os
import urllib.parse
import urllib.request
import zipfile
from pathlib import Path

UA = "Assets2Godot/0.7.2 (Godot editor plugin)"
ROOT = Path(__file__).resolve().parent.parent
PBR_OUT = ROOT / "assets" / "textures" / "pbr_aaa"
PH_OUT = ROOT / "blend_sources" / "polyhaven_cache"

AMBIENTCG_IDS = [
    ("Ground054", "2K-JPG"),
    ("Rock061", "2K-JPG"),
    ("Rock064", "2K-JPG"),
    ("Snow014", "2K-JPG"),
    ("Ice003", "1K-JPG"),
    ("Lava004", "2K-JPG"),
    ("Bricks106A", "1K-JPG"),
    ("CorrugatedSteel009", "1K-JPG"),
    ("Metal064", "1K-JPG"),
    ("Grass004", "1K-JPG"),
    ("Ground048", "1K-JPG"),
    ("Bark012", "1K-JPG"),
    ("Concrete034", "1K-JPG"),
]

KEEP_SUFFIXES = (
    "_Color.jpg",
    "_NormalGL.jpg",
    "_Roughness.jpg",
    "_AmbientOcclusion.jpg",
    "_Displacement.jpg",
    "_Emission.jpg",
    "_Metalness.jpg",
)

POLYHAVEN_MODELS = [
    "coast_rocks_01",
    "coast_rocks_02",
    "coastal_cliff_01",
    "namaqualand_boulder_02",
    "namaqualand_cliff_01",
    "sand_rocks_small_01",
    "moon_rock_01",
    "moon_rock_02",
    "boulder_01",
    "modular_industrial_pipes_01",
    "old_military_crate",
    "Barrel_01",
]


def _get_json(url: str) -> dict:
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=30) as resp:
        return json.loads(resp.read().decode("utf-8"))


def _encode_url(url: str) -> str:
    parts = urllib.parse.urlsplit(url)
    path = urllib.parse.quote(urllib.parse.unquote(parts.path), safe="/")
    query = parts.query
    return urllib.parse.urlunsplit((parts.scheme, parts.netloc, path, query, parts.fragment))


def _download_file(url: str, dst: Path) -> None:
    dst.parent.mkdir(parents=True, exist_ok=True)
    if dst.exists() and dst.stat().st_size > 1024:
        return
    req = urllib.request.Request(_encode_url(url), headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=60) as resp:
        data = resp.read()
    tmp = dst.with_suffix(dst.suffix + ".tmp")
    tmp.write_bytes(data)
    tmp.replace(dst)


def fetch_ambientcg() -> None:
    PBR_OUT.mkdir(parents=True, exist_ok=True)
    for aid, pref_attr in AMBIENTCG_IDS:
        out_dir = PBR_OUT / aid
        existing = list(out_dir.glob("*.jpg")) if out_dir.exists() else []
        if len(existing) >= 3:
            print(f"[AmbientCG] {aid}: cached ({len(existing)} maps)")
            continue
        out_dir.mkdir(parents=True, exist_ok=True)
        meta = _get_json(f"https://ambientcg.com/api/v3/assets?id={aid}&include=downloads")
        downloads = meta["assets"][0]["downloads"]
        picked = None
        for attr in (pref_attr, "1K-JPG", "2K-JPG"):
            for d in downloads:
                if d.get("attributes") == attr and d.get("extension") == "zip":
                    picked = d
                    break
            if picked:
                break
        if not picked:
            raise RuntimeError(f"No JPG zip found for AmbientCG asset {aid}")
        zip_path = out_dir / f"{aid}.zip"
        print(f"[AmbientCG] Downloading {aid} ({picked['attributes']}, {picked['size'] / 1e6:.1f} MB)...")
        _download_file(picked["url"], zip_path)
        kept = 0
        with zipfile.ZipFile(zip_path, "r") as zf:
            for member in zf.namelist():
                base = os.path.basename(member)
                if base.endswith(KEEP_SUFFIXES):
                    target = out_dir / base
                    target.write_bytes(zf.read(member))
                    kept += 1
        zip_path.unlink(missing_ok=True)
        print(f"[AmbientCG] {aid}: extracted {kept} maps")


def fetch_polyhaven() -> None:
    PH_OUT.mkdir(parents=True, exist_ok=True)
    for slug in POLYHAVEN_MODELS:
        out_dir = PH_OUT / slug
        gltf_dst = out_dir / f"{slug}_1k.gltf"
        if gltf_dst.exists() and gltf_dst.stat().st_size > 200:
            print(f"[PolyHaven] {slug}: cached")
            continue
        tree = _get_json(f"https://api.polyhaven.com/files/{slug}")
        entry = tree["gltf"]["1k"]["gltf"]
        out_dir.mkdir(parents=True, exist_ok=True)
        print(f"[PolyHaven] Downloading {slug} 1k glTF...")
        _download_file(entry["url"], gltf_dst)
        for rel, inc in entry.get("include", {}).items():
            rel_clean = rel.replace("\\", "/").lstrip("/")
            if ".." in rel_clean.split("/"):
                continue
            _download_file(inc["url"], out_dir / rel_clean)
        print(f"[PolyHaven] {slug}: OK ({len(entry.get('include', {}))} includes)")


if __name__ == "__main__":
    fetch_ambientcg()
    fetch_polyhaven()
    print("FETCH_AAA_ASSETS_OK")
