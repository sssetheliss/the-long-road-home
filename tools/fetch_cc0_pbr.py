#!/usr/bin/env python3
"""Fetch verified 1K CC0 PBR texture sets from Poly Haven (https://polyhaven.com/).

All textures downloaded are CC0 / Public Domain. Existing non-empty files are skipped.
"""

from __future__ import annotations

import json
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TEX_ROOT = ROOT / "assets_cc0" / "textures"
USER_AGENT = "TheLongRoadHome-GameJam/1.0 (https://github.com/sssetheliss/the-long-road-home)"

ASSETS = [
    "brown_mud_rocks_01",
    "aerial_rocks_04",
    "bark_brown_02",
    "dark_wooden_planks",
    "mossy_cobblestone",
    "wool_boucle",
]

MAPS = {
    "Diffuse": "albedo",
    "nor_gl": "normal",
    "Rough": "roughness",
    "AO": "ao",
}


def fetch_json(url: str) -> dict:
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(req, timeout=20) as resp:
        return json.loads(resp.read().decode("utf-8"))


def download_file(url: str, dest: Path) -> None:
    if dest.exists() and dest.stat().st_size > 1024:
        print(f"  [skip] {dest.relative_to(ROOT)} ({dest.stat().st_size // 1024} KB)")
        return
    dest.parent.mkdir(parents=True, exist_ok=True)
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(req, timeout=30) as resp:
        data = resp.read()
    dest.write_bytes(data)
    print(f"  [ok]   {dest.relative_to(ROOT)} ({len(data) // 1024} KB)")


def main() -> None:
    total_bytes = 0
    count = 0
    for asset_id in ASSETS:
        print(f"Fetching {asset_id} (1k jpg CC0)...")
        files_data = fetch_json(f"https://api.polyhaven.com/files/{asset_id}")
        for api_key, local_name in MAPS.items():
            entry = files_data.get(api_key, {}).get("1k", {})
            fmt = "jpg" if "jpg" in entry else ("png" if "png" in entry else "")
            if not fmt:
                raise RuntimeError(f"Missing 1k jpg/png for {asset_id}.{api_key}")
            url = entry[fmt]["url"]
            dest = TEX_ROOT / asset_id / f"{local_name}.{fmt}"
            download_file(url, dest)
            total_bytes += dest.stat().st_size
            count += 1
    print(f"Done. {count} CC0 PBR texture maps ready ({total_bytes / (1024 * 1024):.2f} MB total).")


if __name__ == "__main__":
    main()
