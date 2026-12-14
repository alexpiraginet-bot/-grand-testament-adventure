#!/usr/bin/env python3
"""Rebuild the outer height field around the original, unchanged Capernaum tile.

Run after build_world.py: python3 -I tools/build_galilee.py ../gta-src
See docs/RELEVO-GALILEIA.md for the input revisions and elevation conventions.
"""
import argparse
import base64
import hashlib
import json
import math
import subprocess
import zipfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = Path(__file__).resolve().parents[1]
WORLD = ROOT / "public/world"
CACHE = ROOT / "tools/.cache/galilee"
SUMS = ROOT / "data/galilee-tiles.sha256"
URL = "https://s3.amazonaws.com/elevation-tiles-prod/terrarium/{z}/{x}/{y}.png"
PLACES = "estudos/biblia-grand-testament-adventure/data/passagens.json"
SCRIPTURE = "fontes/blivre/porbr2018_vpl.zip"
INPUTS = {
    PLACES: "fcc5b5ac08caf78223e1de05e2b5811aa1ddf0ebe21bc406cb3795b0389b44f1",
    SCRIPTURE: "99b62593c3cc6387bbd4aa6aff11103a5c3f5bda87d6257155bdb6576e3e1231",
}
ZOOM = 13
N, STEP = 1281, 24
SIZE = (N - 1) * STEP
RING = 72  # decay distance of the correction between the two source resolutions, in metres


def sha(data):
    return hashlib.sha256(data).hexdigest()


def mercator(lon, lat):
    n = 256 * 2**ZOOM
    s = math.sin(math.radians(lat))
    return (lon + 180) / 360 * n, (0.5 - math.log((1 + s) / (1 - s)) / (4 * math.pi)) * n


def read_tile(point, known):
    x, y = point
    name = f"{ZOOM}/{x}_{y}.png"
    path = CACHE / name.replace("/", "_")
    if not path.exists():
        tmp = path.with_suffix(".part")
        try:
            subprocess.run(["curl", "-fsS", "--max-time", "60", "--retry", "3", "-o", str(tmp),
                            URL.format(z=ZOOM, x=x, y=y)], check=True)
            if known and sha(tmp.read_bytes()) != known[name]:
                raise ValueError(f"Unexpected tile digest: {name}")
            tmp.replace(path)
        finally:
            tmp.unlink(missing_ok=True)
    digest = sha(path.read_bytes())
    if known and known[name] != digest:
        raise ValueError(f"Tile differs from the recorded digest: {name}")
    with Image.open(path) as image:
        if image.format != "PNG" or image.size != (256, 256) or image.mode not in ("RGB", "RGBA"):
            raise ValueError(f"Invalid Terrarium tile: {name}")
        r, g, b = np.asarray(image.convert("RGB"), dtype=np.float32).transpose(2, 0, 1)
    return name, digest, r * 256 + g + b / 256 - 32768


def sample(cx, cy, metres):
    # Same spherical Mercator projection and pixel-centre convention as build_world.py.
    # Include enough data for the interpolation at both ends of the closed interval.
    half = SIZE / 2 / metres + 2
    x0, x1 = math.floor((cx - half) / 256), math.floor((cx + half) / 256)
    y0, y1 = math.floor((cy - half) / 256), math.floor((cy + half) / 256)
    grid = np.empty(((y1 - y0 + 1) * 256, (x1 - x0 + 1) * 256), np.float32)
    points = [(x, y) for x in range(x0, x1 + 1) for y in range(y0, y1 + 1)]
    known = {}
    if SUMS.exists():
        for line in SUMS.read_text(encoding="ascii").splitlines():
            digest, name = line.split()
            known[name] = digest
        if set(known) != {f"{ZOOM}/{x}_{y}.png" for x, y in points}:
            raise ValueError(f"Tile coverage inconsistent with {SUMS.name}")
    CACHE.mkdir(parents=True, exist_ok=True)
    sums = {}
    with ThreadPoolExecutor(max_workers=4) as pool:
        for (x, y), (name, digest, tile) in zip(points, pool.map(lambda p: read_tile(p, known), points)):
            i, j = (y - y0) * 256, (x - x0) * 256
            grid[i:i+256, j:j+256] = tile
            sums[name] = digest
    axis = np.arange(-(N // 2), N // 2 + 1) * STEP
    u, v = np.meshgrid(axis / metres + (cx - x0 * 256) - 0.5, axis / metres + (cy - y0 * 256) - 0.5)
    heights = ndimage.map_coordinates(grid, [v, u], order=1, mode="nearest")
    return heights, sums


def bed(h, level):
    # The DEM reports the flat water surface. Identify the largest connected
    # plateau in the rift. Do not turn isolated flat inland samples into lakes.
    gy, gx = np.gradient(h, STEP)
    flat = ndimage.binary_opening(np.hypot(gx, gy) < 0.004, iterations=2) & (h < -150)
    labels, _ = ndimage.label(flat)
    counts = np.bincount(labels.ravel())
    counts[0] = 0
    lake = labels == counts.argmax()
    if counts.max() < h.size * 0.05 or abs(float(np.median(h[lake])) - level) > 0.1:
        raise ValueError("Lake elevation and extent disagree with the core terrain")
    water = ndimage.binary_fill_holes(ndimage.binary_closing(lake, iterations=2))
    water |= (h <= level + 0.05) & ndimage.binary_dilation(water, iterations=3)
    water = ndimage.binary_fill_holes(water)
    # Continue the synthetic 1:14 bed slope. The southern world edge cuts
    # through the lake, so extend boundary values before the distance pass.
    pad = 8
    framed = np.pad(water, pad, mode="edge")
    distance = ndimage.distance_transform_edt(framed) * STEP
    depth = np.minimum(9.0, 0.25 + distance[pad:-pad, pad:-pad] / 14.0)
    rel = np.where(water, -depth, np.maximum(h - level, 0.15))
    rim = ndimage.binary_dilation(framed) ^ ndimage.binary_erosion(framed, border_value=1)
    edge = ndimage.distance_transform_edt(~rim)[pad:-pad, pad:-pad] * STEP
    strength = np.clip(1 - (edge - 30) / 30, 0, 1)
    return rel * (1 - strength) + ndimage.gaussian_filter(rel, 19.2 / STEP, mode="nearest") * strength


def fit_core(h, core, cm):
    # Co-located samples every 24 m. The runtime uses the original 12 m grid
    # inside the square and resamples all four boundary lines at full precision.
    if core["size"] != 3072 or core["step"] != STEP / 2 or core["n"] != 257:
        raise ValueError("Unexpected core dimensions")
    subset = cm.reshape((core["n"], core["n"]))[::2, ::2] / 100
    a = (N - len(subset)) // 2
    b = a + len(subset)
    d = RING // STEP
    diff = subset - h[a:b, a:b]
    # Extend the difference, not the terrain, so no flat apron appears on slopes.
    indices = np.arange(a - d, b + d)
    radius = np.maximum(np.maximum(a - indices, indices - b + 1), 0)
    t = np.maximum.outer(radius, radius) / d
    h[a-d:b+d, a-d:b+d] += np.pad(diff, d, mode="edge") * (1 - t * t * (3 - 2 * t))
    h[a:b, a:b] = subset


def referenced_places(entries, bible, cx, cy, metres):
    # Keep the source spelling and coordinate even if the play destination must
    # move slightly for a passable slope or nearest dry landing.
    with zipfile.ZipFile(bible) as archive:
        lines = archive.read("porbr2018_vpl.txt").decode("utf-8").splitlines()
    books = {"Matt": "MAT", "Mark": "MAR", "Luke": "LUK", "John": "JOH"}
    places = []
    for item in entries:
        u, v = mercator(item["lon"], item["lat"])
        x, z = (u - cx) * metres, (v - cy) * metres
        if max(abs(x), abs(z)) >= SIZE / 2:
            continue
        book, chapter, number = item["ref"].split(".")
        prefix = f"{books[book]} {chapter}:{number} "
        texts = [s[len(prefix):] for s in lines if s.startswith(prefix)]
        if len(texts) != 1 or item["nome"] not in texts[0]:
            raise ValueError(f'Place name differs from the referenced BLIVRE verse: {item["id"]}')
        places.append({**item, "x": round(x, 1), "z": round(z, 1)})
    return places


def generate(repo):
    for source, expected in INPUTS.items():
        if sha((repo / source).read_bytes()) != expected:
            raise ValueError(f"Unexpected source revision: {source}")
    sources = json.loads((repo / PLACES).read_text(encoding="utf-8"))
    origin = next(item for item in sources["lugares"] if item["id"] == "Capernaum")
    core = json.loads((WORLD / "cafarnaum.json").read_text(encoding="utf-8"))
    data = json.loads((WORLD / "cafarnaum-heights.json").read_text(encoding="utf-8"))
    raw = base64.b64decode(data["b64"], validate=True)
    if data["sha256"] != sha(raw) or data["unit"] != "cm":
        raise ValueError("Corrupt or incompatible core heights")
    if any(origin[k] != core["center"][k] for k in ("lat", "lon", "nome")):
        raise ValueError("The two grids must share a centre")
    cx, cy = mercator(origin["lon"], origin["lat"])
    metres = 40075016.686 * math.cos(math.radians(origin["lat"])) / (256 * 2**ZOOM)
    places = referenced_places(sources["lugares"], repo / SCRIPTURE, cx, cy, metres)
    h, sums = sample(cx, cy, metres)
    rel = bed(h, core["lake_level_m"])
    fit_core(rel, core, np.frombuffer(raw, dtype="<i2"))
    dm = np.rint(rel * 10)
    if not np.all(np.isfinite(dm)) or dm.min() < -32768 or dm.max() > 32767:
        raise ValueError("Height out of range")
    field = dm.astype("<i2")
    output = field.tobytes()
    metadata = {
        "id": "galilee-r17", "size": SIZE, "n": N, "step": STEP,
        "format": "int16 little-endian, row-major, row 0 = north, x east, z south",
        "unit": "dm", "bytes": len(output), "sha256": sha(output),
        "center": core["center"], "lake_level_m": core["lake_level_m"],
        "relief_range_m": [int(field.min()) / 10, int(field.max()) / 10],
        "water_cells": int(np.count_nonzero(field < 0)), "places": places,
        "core": {"size": core["size"], "step": core["step"], "heights_sha256": sha(raw)},
        "level_design": {
            "sea_bed": "synthetic, depth 0.25 m plus distance to land / 14, capped at 9 m; smoothed shore",
            "seam": f"original Capernaum grid inside core, height differences tapered over {RING} metres outside",
        },
        "sources": {
            "relief": f"AWS Terrain Tiles, terrarium z{ZOOM}: SRTM/GMTED2010 (USGS), ETOPO1 (NOAA), Mapzen",
            "url": URL, "pixel_m_at_center": round(metres, 6),
            "tiles": len(sums), "tiles_sha256": "data/galilee-tiles.sha256",
            "places": sources["fonte_lugares"], "text": sources["fonte_texto"],
            "inputs": INPUTS,
        },
    }
    return {
        SUMS: "".join(f"{digest}  {key}\n" for key, digest in sorted(sums.items())).encode("ascii"),
        WORLD / "galilee-r17.bin": output,
        WORLD / "galilee-r17.json": (json.dumps(metadata, ensure_ascii=False, indent=2) + "\n").encode("utf-8"),
    }


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("repo", nargs="?", type=Path, default=ROOT.parent / "gta-src")
    parser.add_argument("--check", action="store_true", help="compare generated files byte for byte")
    args = parser.parse_args()
    for path, content in generate(args.repo).items():
        if args.check:
            if path.read_bytes() != content:
                raise SystemExit(f"Different output: {path}")
        else:
            path.write_bytes(content)
        print(sha(content), path.relative_to(ROOT))
