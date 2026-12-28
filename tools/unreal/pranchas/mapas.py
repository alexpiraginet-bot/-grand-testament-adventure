"""Draws the four map plates of docs/unreal from the data of the game.

    python mapas.py                    draws all of them
    python mapas.py cafarnaum rua      draws some: regiao, cafarnaum, rua, dia
    python mapas.py extrair MUNDO DADOS IOS
                                       writes again the small extracts in dados/

MUNDO is the folder that WorldForUnrealTests writes (MUNDO=FOLDER swift test), DADOS the data folder of the app with
cenario.bin, IOS the folder ios/ of the repository. The plates need only the extracts and the public files of this repository.

Coordinates of the game: metres, x to the east, z to the south, heading 0 is north and grows clockwise.
Needs numpy, scipy, matplotlib and Pillow.
"""
import json
import re
import struct
import sys
import zlib
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
DADOS = HERE / "dados"
SAIDA = ROOT / "docs" / "unreal" / "imagens" / "pranchas"

# The town, and the part of it that the plate shows: west, east, north, south.
TOWN = (-172.0, 142.0, -160.0, 385.0)
START = (-9.1, 35.1)
RESIDENTS = [0, 169, 6196, 1191, 6198, 6199, 6200, 2315, 2257, 2132]
HALL = (-62.6, 174.0, -0.1, 14.4, 17.2)  # Hall.capernaum of Synagogue.swift: x, z, rot, width, depth

# ---------------------------------------------------------------- extracts


def load(path):
    return json.loads(Path(path).read_text(encoding="utf-8"))


def local(x, z, cx, cz, rot):
    """World to the plan of a house; +z of the plan is its door."""
    dx, dz = x - cx, z - cz
    return dx * np.cos(rot) - dz * np.sin(rot), dx * np.sin(rot) + dz * np.cos(rot)


def extract(world, data, ios):
    world, data, ios = Path(world), Path(data), Path(ios)
    DADOS.mkdir(parents=True, exist_ok=True)
    west, east, north, south = TOWN

    def inside(x, z, pad=0.0):
        return west - pad < x < east + pad and north - pad < z < south + pad

    # Solids of the town, by what they are on a floor plan.
    ashore = []
    kinds = {"parede": [], "laje": [], "degrau": [], "coisa": [], "pano": [], "muro": [], "poste": []}
    for o in load(world / "obstaculos.json"):
        x, z = o["x"], o["z"]
        if o["vila"] != "cafarnaum" or not inside(x, z, 10):
            continue
        hx, hz = o["meio_x"], o["meio_z"]
        thin, long, tall = min(hx, hz), max(hx, hz), o["topo"] - o["base"]
        lx, lz = local(x, z, *HALL[:3])
        in_hall = abs(lx) < HALL[3] / 2 + 0.3 and abs(lz) < HALL[4] / 2 + 0.3
        if o["pano"] and thin > 0.6 and abs(long / thin - 3.953) < 0.03:
            # A boat hauled ashore (Strand.swift): 0.92 of its half length by 0.84 of its half beam.
            ashore.append([round(x, 2), round(z, 2), round(o["rot"], 3), round(long / 0.92 / 4.15, 3)])
            continue
        if o["pano"]:
            kind = "pano"
        elif not o["para_corpo"]:
            # Floors of houses come from their outlines; what is narrow here are the steps before the doors.
            if thin > 0.2:
                continue
            kind = "degrau"
        elif in_hall:
            edge = abs(lx) > HALL[3] / 2 - 0.85 or abs(lz) > HALL[4] / 2 - 0.85
            if not o["para_pes"]:
                continue
            kind = "parede" if edge and abs(thin - 0.4) < 0.01 and tall > 2 else "coisa"
        elif not o["para_pes"]:
            # Lintels stay out, so that a doorway is open in the plan. Slabs are the roofs of the rooms and porches.
            if thin < 0.6 or tall > 0.23:
                continue
            kind = "laje"
        elif o["poste"]:
            kind = "poste"
        elif abs(thin - 0.17) < 0.001:
            kind = "parede"
        elif thin <= 0.3 and long >= 0.9:
            kind = "muro"
        else:
            kind = "coisa"
        kinds[kind].append([round(v, 2) for v in (x, z, hx, hz)] + [round(o["rot"], 3)])

    raw = (data / "cenario.bin").read_bytes()
    size, packed, full = struct.unpack("<3I", raw[4:16])
    head = json.loads(raw[16:16 + size])
    kinds["coisa"] = [b for b in kinds["coisa"] if not any(abs(b[0] - a[0]) < 0.02 and abs(b[1] - a[1]) < 0.02 for a in ashore)]
    homes = [[round(v, 2) for v in h[:4]] + [round(h[4], 3)] for h in head["solids"]["homes"]]

    # Worn earth, one byte a texel, three texels a metre: kept at one and a half.
    body = zlib.decompress(raw[16 + size:16 + size + packed], -15)
    soil = head["soil"]
    first = head["chunks"] * 128 + head["instances"] * 32 + head["vertices"] * 24 + head["indices"] * 2
    texels = np.frombuffer(body, np.uint8, soil["columns"] * soil["rows"] * 2, first).reshape(soil["rows"], soil["columns"], 2)[..., 0]
    small = texels.reshape(soil["rows"] // 2, 2, soil["columns"] // 2, 2).mean((1, 3))
    from PIL import Image
    Image.fromarray((np.round(small / 17) * 17).astype(np.uint8)).save(DADOS / "mapas-solo.png", optimize=True)

    stalls = [[s["id"], s["servico"], round(s["lugar"][0], 2), round(s["lugar"][2], 2), round(s["rot"], 3), int(s["toldo"])]
              for s in load(world / "bancas.json") if inside(s["lugar"][0], s["lugar"][2], 300)]
    crowns = [[round(c["x"], 1), round(c["z"], 1), round(c["raio"], 1)] for c in load(world / "copas.json") if c["vila"] == "cafarnaum"]
    doors = [[d["casa"], int(d["e_dele"]), int(d["comeca_aberta"])] + [round(v, 2) for v in d["fechada"][:2]] + [round(d["fechada"][2], 3)]
             + [round(v, 2) for v in d["aberta"][:2]] + [round(d["aberta"][2], 3)] for d in load(world / "portas.json") if d["casa"] < len(homes)]
    near = [o for o in load(world / "objetos.json") if np.hypot(o["centro"][0] - START[0], o["centro"][2] - START[1]) <= 60]
    goods = [[o["tipo"], round(o["centro"][0], 2), round(o["centro"][2], 2), round(max(o["meio"][0], o["meio"][2]), 2)] for o in near]
    cloths = [[round(t["lugar"][0], 2), round(t["lugar"][2], 2)] for t in load(world / "toldos.json")
              if np.hypot(t["lugar"][0] - START[0], t["lugar"][2] - START[1]) <= 60]

    boats = re.findall(r"BoatPlan\(([-\d., ]+), \.", (ios / "GTACore/Sources/GTACore/Boats/Hull.swift").read_text(encoding="utf-8"))
    road = (ios / "GTACore/Sources/GTACore/Galilee/GalileeRoads.swift").read_text(encoding="utf-8")
    steps = re.search(r"northSteps[^=]*= \[(.*?)\n    \]", road, re.S).group(1)
    out = {
        "fonte": "tools/unreal/pranchas/mapas.py extrair, dos dados do jogo na branch claude/ios-nativo-swift-250a68",
        "medidas": "metros; x leste, z sul; caixas em [x, z, meia largura, meio fundo, giro em radianos]",
        "casas": homes, **kinds,
        "portas": doors, "bancas": stalls, "copas": crowns, "objetos_60m": goods, "toldos_60m": cloths,
        "caixas_60m": int(sum(np.hypot(o["x"] - START[0], o["z"] - START[1]) <= 60 for o in load(world / "obstaculos.json"))),
        "piers": [[p["x"], p["z"], p["length"], p["half"]] for p in head["quay"]["piers"]],
        "encalhados": ashore,
        "barcos": [[float(v) for v in b.split(",")[:4]] for b in boats],
        "estrada_do_norte": [[-8.87, 40.66]] + [[float(a), float(b)] for a, b in re.findall(r"\(([-\d.]+), ([-\d.]+)\)", steps)],
    }
    lines = [f'"{k}":' + json.dumps(v, ensure_ascii=False, separators=(",", ":")) for k, v in out.items()]
    (DADOS / "mapas-cafarnaum.json").write_text("{\n" + ",\n".join(lines) + "\n}\n", encoding="utf-8")

    # The people: place, trade of the day and the hours on the street. The ten of stage 1 in full.
    crowd = load(world / "moradores.json")
    town = [p for p in crowd if abs(p["lugar"][0]) <= 420 and abs(p["lugar"][2]) <= 420]
    ten = {p["id"]: p for p in crowd if p["id"] in RESIDENTS}
    people = {
        "fonte": out["fonte"],
        "pessoas_no_mundo": len(crowd),
        "colunas": ["id", "x", "z", "motivo", "horas na rua"],
        "pessoas": [[p["id"], round(p["lugar"][0], 1), round(p["lugar"][2], 1), p["motivo"], p["na_rua_h"]] for p in town],
        "etapa_1": [{k: ten[i][k] for k in ("id", "figura", "mulher", "motivo", "banca", "carga", "lugar", "rumo", "rota", "conversa_com")} for i in RESIDENTS],
    }
    lines = [f'"{k}":' + json.dumps(v, ensure_ascii=False, separators=(",", ":")) for k, v in people.items()]
    (DADOS / "mapas-moradores.json").write_text("{\n" + ",\n".join(lines) + "\n}\n", encoding="utf-8")

    # The wider land, two metres a step, written as differences so that it packs well.
    high = np.fromfile(ios / "Dados/mundo.bin", "<i2").reshape(1281, 1281)
    part = high[276:1281, 0:1026]
    metres = np.where(part <= 0, -1, np.maximum(np.round(part / 20), 0)).astype(np.int16)
    np.savez_compressed(DADOS / "mapas-relevo.npz", passo=48, x0=-30720, z0=276 * 48 - 30720, unidade_m=2,
                        difs=np.diff(np.diff(metres, axis=1, prepend=0), axis=0, prepend=0).astype(np.int16))
    land = load(ios / "Dados/mundo.json")
    near = load(ios / "Dados/galileia.json")
    ports = re.findall(r'label: "([^"]+)", at: Vec2\(([-\d]+), ([-\d]+)\)', (ios / "GTACore/Sources/GTACore/Galilee/RegionalPorts.swift").read_text(encoding="utf-8"))
    squares = re.findall(r'GalileeSite\(id: "(\w+)", name: "([^"]+)", place: Vec2\([^)]*\), square: Vec2\(([-\d.]+), ([-\d.]+)\)', road)
    count = {t["id"]: len(t["lots"]) for t in near["towns"] + land["towns"]}
    region = {
        "fonte": out["fonte"],
        "vilas": [["Cafarnaum", 0, 0, len(homes)]] + [[n, float(x), float(z), count[i]] for i, n, x, z in squares],
        "portos": [[n, float(x), float(z)] for n, x, z in ports],
        "marcos": [[m["name"], *m["at"]] for m in land["marks"]],
        "estradas": [[t["id"], t["width"], t["points"]] for t in land["trails"]],
        "missoes": sorted([m["ordem"], m["titulo"], m["ref"], m["lugar"], m["inicio"]["x"], m["inicio"]["z"]]
                          for m in map(load, (ios / "Dados/missoes").glob("mc-*.json"))),
    }
    lines = [f'"{k}":' + json.dumps(v, ensure_ascii=False, separators=(",", ":")) for k, v in region.items()]
    (DADOS / "mapas-regiao.json").write_text("{\n" + ",\n".join(lines) + "\n}\n", encoding="utf-8")
    for f in sorted(DADOS.glob("mapas-*")):
        print(f"{f.name}: {f.stat().st_size / 1024:.0f} KB")


# ---------------------------------------------------------------- the sheet

IVORY, BURGUNDY, GOLD, INK = "#FBF7EC", "#6B1F2E", "#A67C1F", "#2B2320"
WATER, GREEN, STONE = "#7FA3AE", "#7C8B57", "#CBBFA6"
SHALLOW, DEEP = "#D9E4E3", "#C3D5D8"
EARTH, YARD, ROOF, WALL = "#E3D2AE", "#FFFDF7", "#D8C6A5", "#40322C"
QUIET = "#6F6258"  # words of second rank
SERIF, SANS = ["Georgia", "Palatino Linotype", "DejaVu Serif"], ["Segoe UI", "Calibri", "DejaVu Sans"]
FOOT = "Desenhado dos dados do jogo · Grand Testament Adventure"
SOURCES = "Lugares: OpenBible.info (CC BY 4.0) · Relevo: AWS Terrain Tiles"


class Sheet:
    """A plate. Everything is placed in pixels, x to the right and y down; letters are measured in pixels too."""

    def __init__(self, width, height):
        import matplotlib
        matplotlib.use("Agg")
        import matplotlib.pyplot as plt
        self.w, self.h = width, height
        self.fig = plt.figure(figsize=(width / 100, height / 100), dpi=100, facecolor=IVORY)
        self.ax = self.fig.add_axes([0, 0, 1, 1])
        self.ax.set_xlim(0, width)
        self.ax.set_ylim(height, 0)
        self.ax.axis("off")

    def text(self, x, y, words, size, color=INK, serif=False, ha="left", va="baseline", halo=None, clip=None, **more):
        t = self.ax.text(x, y, words, fontsize=size * 0.72, color=color, family=SERIF if serif else SANS, ha=ha, va=va, **more)
        if halo:
            import matplotlib.patheffects as pe
            t.set_path_effects([pe.withStroke(linewidth=halo * 0.72, foreground=IVORY, alpha=0.92)])
        if clip:
            t.set_clip_path(clip)
        return t

    def width_of(self, t):
        box = t.get_window_extent(self.fig.canvas.get_renderer())
        return box.width

    def line(self, xs, ys, color=INK, width=2.0, clip=None, z=3, **more):
        l, = self.ax.plot(xs, ys, color=color, lw=width * 0.72, zorder=z, **more)
        if clip:
            l.set_clip_path(clip)
        return l

    def polygons(self, points, face, edge="none", width=0.0, alpha=None, clip=None, z=3):
        from matplotlib.collections import PolyCollection
        if len(points) == 0:
            return
        c = PolyCollection(points, facecolors=face, edgecolors=edge, linewidths=width * 0.72, alpha=alpha, zorder=z)
        self.ax.add_collection(c, autolim=False)
        if clip:
            c.set_clip_path(clip)

    def circles(self, centers, radii, face, edge="none", width=0.0, alpha=None, clip=None, z=4):
        from matplotlib.collections import PatchCollection
        from matplotlib.patches import Circle
        c = PatchCollection([Circle(p, r) for p, r in zip(centers, radii)], facecolors=face, edgecolors=edge, linewidths=width * 0.72, alpha=alpha, zorder=z)
        self.ax.add_collection(c, autolim=False)
        if clip:
            c.set_clip_path(clip)

    def box(self, x, y, w, h, face="none", edge="none", width=0.0, z=1, **more):
        from matplotlib.patches import Rectangle
        r = Rectangle((x, y), w, h, facecolor=face, edgecolor=edge, lw=width * 0.72, zorder=z, **more)
        self.ax.add_patch(r)
        return r

    def head(self, title, says, size=92):
        self.text(80, 138, title, size, BURGUNDY, serif=True)
        self.text(82, 196, says, 35, INK)
        self.line([80, self.w - 80], [226, 226], GOLD, 3)

    def foot(self, *notes, places=True):
        y = self.h - 44
        self.text(80, y, FOOT, 27, QUIET)
        if places:
            self.text(self.w - 80, y, SOURCES, 27, QUIET, ha="right")
        self.line([80, self.w - 80], [y - 42, y - 42], GOLD, 1.5)
        for i, n in enumerate(reversed(notes)):
            self.text(80, y - 66 - 40 * i, n, 30, INK)

    def disc(self, x, y, mark, color=BURGUNDY, radius=21, size=27, z=12):
        """A numbered place."""
        self.circles([(x, y)], [radius + 3.5], IVORY, z=z)
        self.circles([(x, y)], [radius], color, z=z)
        self.text(x, y + size * 0.36, str(mark), size, IVORY, ha="center", weight="bold", zorder=z + 1)

    def arrow(self, x0, y0, x1, y1, color=INK, width=2.4, z=9, head=16):
        self.ax.annotate("", (x1, y1), (x0, y0), zorder=z, arrowprops=dict(arrowstyle="-|>", color=color, lw=width * 0.72, mutation_scale=head, shrinkA=0, shrinkB=0))

    def anchor(self, x, y, z=8):
        """A harbour: an anchor on a round field."""
        self.circles([(x, y)], [15], "#3F6C7A", IVORY, 2.5, z=z)
        self.line([x, x], [y - 7, y + 8], IVORY, 2.6, z=z + 0.1)
        self.line([x - 4.5, x + 4.5], [y - 3, y - 3], IVORY, 2.4, z=z + 0.1)
        a = np.linspace(0.15, np.pi - 0.15, 12)
        self.line(x + 7.5 * np.cos(a), y + 1.5 + 6.5 * np.sin(a), IVORY, 2.4, z=z + 0.1)
        self.circles([(x, y - 9)], [2.2], IVORY, z=z + 0.1)

    def north(self, x, y, size=46):
        self.polygons([[(x, y - size), (x - size * 0.34, y + size * 0.55), (x, y + size * 0.25)]], INK, z=14)
        self.polygons([[(x, y - size), (x + size * 0.34, y + size * 0.55), (x, y + size * 0.25)]], IVORY, INK, 2, z=14)
        self.text(x, y - size - 12, "N", 34, INK, serif=True, ha="center", weight="bold", zorder=14)

    def scale(self, x, y, pixels, marks, unit):
        """A bar of alternate fields. `marks` are the lengths written over it, `pixels` those of one unit."""
        for i, (a, b) in enumerate(zip(marks, marks[1:])):
            self.box(x + a * pixels, y, (b - a) * pixels, 12, INK if i % 2 == 0 else IVORY, INK, 2, z=14)
        for m in marks:
            self.text(x + m * pixels, y - 12, f"{m:g}".replace(".", ","), 27, INK, ha="center", zorder=14)
        self.text(x + marks[-1] * pixels + 26, y - 12, unit, 27, INK, zorder=14)

    def save(self, name, colors=160):
        from io import BytesIO

        from PIL import Image
        raw = BytesIO()
        self.fig.savefig(raw, dpi=100, facecolor=IVORY)
        picture = Image.open(raw).convert("RGB")
        SAIDA.mkdir(parents=True, exist_ok=True)
        path = SAIDA / name
        picture.quantize(colors, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE, kmeans=1).save(path, optimize=True)
        print(f"{name}: {picture.width} x {picture.height}, {path.stat().st_size / 1024:.0f} KB")


class Window:
    """A rectangle of the world on the sheet."""

    def __init__(self, sheet, x, y, width, west, north, metres_wide, metres_high, round_=False):
        self.s, self.x, self.y, self.ppm = sheet, x, y, width / metres_wide
        self.w, self.h = width, metres_high * self.ppm
        self.west, self.north, self.wide, self.high = west, north, metres_wide, metres_high
        from matplotlib.patches import Circle, Rectangle
        place = dict(transform=sheet.ax.transData, facecolor="none", edgecolor="none")
        self.clip = Circle((x + self.w / 2, y + self.h / 2), self.w / 2, **place) if round_ else Rectangle((x, y), self.w, self.h, **place)
        sheet.ax.add_patch(self.clip)

    def at(self, x, z):
        return self.x + (np.asarray(x, float) - self.west) * self.ppm, self.y + (np.asarray(z, float) - self.north) * self.ppm

    def boxes(self, rows, grow=0.0):
        """Corners of boxes [x, z, half width, half depth, turn]."""
        b = np.asarray(rows, float)
        if len(b) == 0:
            return b
        out = np.empty((len(b), 4, 2))
        c, s = np.cos(b[:, 4]), np.sin(b[:, 4])
        for i, (u, v) in enumerate(((-1, -1), (1, -1), (1, 1), (-1, 1))):
            lx, lz = u * (b[:, 2] + grow), v * (b[:, 3] + grow)
            out[:, i, 0], out[:, i, 1] = self.at(b[:, 0] + c * lx + s * lz, b[:, 1] - s * lx + c * lz)
        return out

    def way(self, points, **more):
        p = np.asarray(points, float)
        return self.s.line(*self.at(p[:, 0], p[:, 1]), clip=self.clip, solid_capstyle="round", solid_joinstyle="round", **more)

    def image(self, picture, west, north, east, south, z=1, **more):
        (x0, y0), (x1, y1) = self.at(west, north), self.at(east, south)
        i = self.s.ax.imshow(picture, extent=(x0, x1, y1, y0), zorder=z, aspect="auto", **more)
        i.set_clip_path(self.clip)
        self.s.ax.set_xlim(0, self.s.w)
        self.s.ax.set_ylim(self.s.h, 0)

    def frame(self, color=INK, width=2.5):
        from matplotlib.patches import Circle
        if isinstance(self.clip, Circle):
            self.s.ax.add_patch(Circle(self.clip.center, self.clip.radius, facecolor="none", edgecolor=color, lw=width * 0.72, zorder=11))
        else:
            self.s.box(self.x, self.y, self.w, self.h, "none", color, width, z=11)


def town_heights():
    """The relief of the town, 12 m a step, in metres over the lake."""
    import base64
    j = load(ROOT / "public/world/cafarnaum-heights.json")
    return np.frombuffer(base64.b64decode(j["b64"]), "<i2").reshape(j["n"], j["n"]) / 100.0


def ground(w, step=1.0, contours=2.0, waves=(2, 5, 9, 14, 20, 27, 35), soil=1.0, line=1.2):
    """Relief, lake and worn earth of the town in a window."""
    from matplotlib.colors import to_rgb
    from scipy import ndimage as nd
    ax, s = w.s.ax, w.s
    high, x0 = town_heights(), -1536.0
    xs = np.arange(w.west - 20, w.west + w.wide + 20, step)
    zs = np.arange(w.north - 20, w.north + w.high + 20, step)
    gx, gz = np.meshgrid(xs, zs)
    h = nd.map_coordinates(high, [(gz - x0) / 12, (gx - x0) / 12], order=1)
    px, py = w.at(xs, zs)

    def lines(field, levels, color, width, z):
        c = ax.contour(px, py, field, levels=levels, colors=[color], linewidths=width * 0.72, zorder=z)
        c.set_clip_path(w.clip)
        return c

    if contours:
        soft = nd.gaussian_filter(nd.map_coordinates(high, [(gz - x0) / 12, (gx - x0) / 12], order=3), 6 / step)
        top = int(high.max())
        lines(np.where(soft < 0.6, np.nan, soft), np.arange(contours, top, contours), STONE, line, 1.6)
        lines(soft, np.arange(10, top, 10), "#A8977A", line * 1.7, 1.7)
    if soil:
        from PIL import Image
        worn = np.asarray(Image.open(DADOS / "mapas-solo.png"), float) / 255
        paint = np.ones(worn.shape + (4,))
        paint[..., :3] = to_rgb(EARTH)
        paint[..., 3] = np.clip(worn * 1.15, 0, 1) ** 1.2 * soil
        w.image(paint, -432, -176, 176, 592, z=1.4, interpolation="bilinear")
    sea = ax.contourf(px, py, h, levels=[-50, 0], colors=[SHALLOW], zorder=1.8)
    sea.set_clip_path(w.clip)
    if waves:
        far = nd.distance_transform_edt(h < 0) * step
        smooth = nd.gaussian_filter(far, 1.6 / step)
        deep = ax.contourf(px, py, smooth, levels=[waves[-1], 1e4], colors=[DEEP], zorder=1.85)
        deep.set_clip_path(w.clip)
        for i, d in enumerate(waves):
            lines(smooth, [d], WATER, line * (1.5 - 0.13 * i), 1.9)
    lines(h, [0], "#54808D", line * 2.2, 2)


def hull(x, z, yaw, scale, n=9):
    """A boat of 8.3 by 2.3 m from above; its bow is +x of its own plan."""
    t = np.linspace(-1, 1, n)
    side = 1.15 * np.power(np.clip(1 - t * t, 0, 1), 0.66)
    lx, lz = np.concatenate([t * 4.15, t[::-1] * 4.15]) * scale, np.concatenate([side, -side[::-1]]) * scale
    return x + np.cos(yaw) * lx + np.sin(yaw) * lz, z - np.sin(yaw) * lx + np.cos(yaw) * lz


def main_street():
    """The way from the start to the beach: missionRoutes of WorldLayout.swift."""
    (ax, az), (bx, bz) = START, (-12.0, 335.0)
    dx, dz = bx - ax, bz - az
    long = np.hypot(dx, dz)
    middle = [(ax + dx * u + dz / long * o, az + dz * u - dx / long * o) for u, o in ((0.24, 10), (0.51, -9), (0.77, 6))]
    return np.array([START, *middle, (bx, bz)])


def houses(w, d, wall=WALL, roof=ROOF, yard=YARD, special=(), detail=True):
    """Floors, covered rooms, walls, and what stands about."""
    s, homes = w.s, d["casas"]
    s.polygons(w.boxes(d["degrau"]), YARD, "#B5A587", 0.6, clip=w.clip, z=3)
    s.polygons(w.boxes(homes), yard, clip=w.clip, z=3.1)
    s.polygons(w.boxes(d["laje"]), roof, clip=w.clip, z=3.2)
    if special:
        mine = [homes[i] for i in special]
        s.polygons(w.boxes(mine), "#F0D9D2", clip=w.clip, z=3.25)
        rooms = [b for b in d["laje"] if any(abs(p[0]) <= m[2] + 0.1 and abs(p[1]) <= m[3] + 0.1 for m in mine for p in [local(b[0], b[1], m[0], m[1], m[4])])]
        s.polygons(w.boxes(rooms), "#C98C86", clip=w.clip, z=3.3)
    if detail:
        s.polygons(w.boxes(d["coisa"]), "#B39F7E", clip=w.clip, z=3.4)
        s.polygons(w.boxes(d["muro"]), "#8D7B62", clip=w.clip, z=3.4)
    s.polygons(w.boxes(d["parede"]), wall, clip=w.clip, z=3.6)


def home_near(d, x, z):
    c = np.array(d["casas"])
    p = local(x, z, c[:, 0], c[:, 1], c[:, 4])
    return int(np.argmin(np.hypot(np.maximum(abs(p[0]) - c[:, 2], 0), np.maximum(abs(p[1]) - c[:, 3], 0))))


def quay(w, d, boats=True):
    s = w.s
    for x, z, long, half in d["piers"]:
        s.polygons(w.boxes([[x, z + long / 2, half, long / 2, 0]]), "#C39E63", "#5E4527", 1.4, clip=w.clip, z=3.7)
        for k in np.arange(1.5, long, 1.5):
            w.way([(x - half, z + k), (x + half, z + k)], color="#8A6A3C", width=0.8, z=3.75)
    if boats:
        for x, z, yaw, scale in d["barcos"] + d["encalhados"]:
            px, py = w.at(*hull(x, z, yaw, scale))
            s.polygons([np.column_stack([px, py])], "#8A623B", "#3E2A18", 1.2, clip=w.clip, z=3.9)
            ax, az = hull(x, z, yaw, scale * 0.62)
            px, py = w.at(ax, az)
            s.polygons([np.column_stack([px, py])], "#C9A271", clip=w.clip, z=3.95)


def trees(w, d, edge="#5C6A3C", alpha=0.62):
    c = np.array(d["copas"])
    x, y = w.at(c[:, 0], c[:, 1])
    w.s.circles(np.column_stack([x, y]), c[:, 2] * w.ppm, GREEN, "none", 0, alpha, w.clip, z=5)
    w.s.circles(np.column_stack([x, y]), c[:, 2] * w.ppm, "none", edge, 1, 0.8, w.clip, z=5)


# ---------------------------------------------------------------- the plates

GOODS = ("bakery", "grains", "potter", "fruit", "fish")
# Places that the missions of the town use, from the north to the south: name, missions, where the disc stands. Beside a
# house, so that its rooms are seen; the places themselves are in DT_Lugares and in ios/Dados/missoes.
PLACES = [
    ("Começo do jogo", "junto da casa onde Jesus mora", START),
    ("Posto do vigia", "Ainda escuro", (-151.4, 36.2)),
    ("Última casa da vila", "Ainda escuro", (-107.6, 72.7)),
    ("Sinagoga", "O sábado na sinagoga · A mão que ele escondia", (-75.5, 164.5)),
    ("Casa de Simão", "A cidade à porta · Ainda escuro", (-25.0, 249.5)),
    ("Largo da rua", "A mão na roupa", (-8.6, 270.0)),
    ("Casa de Levi", "A mesa de Levi", (-50.5, 292.5)),
    ("Campo semeado", "O semeador na praia", (47.8, 312.6)),
    ("Mesa dos impostos", "A mesa de Levi", (27.1, 313.5)),
    ("Casa do telhado aberto", "Pelo telhado", (-27.0, 322.0)),
    ("Segundo cais", "O semeador na praia · A travessia da tarde", (24.5, 346.0)),
]
YARDS = [("Pátio dos oleiros", 2, -90), ("Mercado das oliveiras", -93, 19), ("Praça do poço", 92, 47),
         ("Praça central", -39, 86), ("Pátio do trigo", -55, 245), ("Feira dos pescadores", -95, 305)]


def plate_town():
    d, people = load(DADOS / "mapas-cafarnaum.json"), load(DADOS / "mapas-moradores.json")
    s = Sheet(2400, 3100)
    s.head("Cafarnaum", "A vila do jogo vista de cima: casas com seus cômodos, portas, bancas, toldos, árvores, cais e os lugares das missões.")
    west, east, north, south = TOWN
    w = Window(s, 80, 262, 1500, west, north, east - west, south - north)
    ground(w)

    # Ways: the road to the north and the street to the lake.
    w.way(d["estrada_do_norte"][4:], color="#E3D2AE", width=9, z=2.2)
    w.way(d["estrada_do_norte"][4:], color="#A88A55", width=1.6, z=2.3, linestyle=(0, (7, 5)))
    street = main_street()
    w.way(street, color="#EBD9AE", width=14, z=2.3)
    w.way(street, color=GOLD, width=1.8, z=2.4, linestyle=(0, (9, 5)))

    special = [home_near(d, *p) for p in ((-3, 31.5), (-107.6, 72.7), (-14.75, 243.4), (-49.8, 302.4), (-17.7, 319.6))]
    houses(w, d, special=special)
    s.polygons(w.boxes([list(HALL[:2]) + [HALL[3] / 2 - 0.8, HALL[4] / 2 - 0.8, HALL[2]]]), "#F0D9D2", clip=w.clip, z=3.25)
    quay(w, d)
    stalls = [b for b in d["bancas"] if b[1] in GOODS]
    s.polygons(w.boxes([[b[2], b[3], 1.25, 0.6, b[4]] for b in stalls]), "#D8A93C", "#7A5A12", 1, clip=w.clip, z=4.1)
    s.polygons(w.boxes(d["pano"]), "#E0B44C", "#7A5A12", 1, clip=w.clip, z=4.2)
    wells = np.array([[b[2], b[3]] for b in d["bancas"] if b[1] == "well"])
    x, y = w.at(wells[:, 0], wells[:, 1])
    s.circles(np.column_stack([x, y]), [7] * len(x), "#4F7F8E", INK, 1.6, clip=w.clip, z=4.6)
    trees(w, d)
    w.frame()

    for i, (_, _, (px, pz)) in enumerate(PLACES):
        s.disc(*w.at(px, pz), i + 1)
    for i, (_, px, pz) in enumerate(YARDS):
        s.disc(*w.at(px, pz), "ABCDEF"[i], GOLD)

    a, b = street[1], street[2]
    turn = np.degrees(np.arctan2(b[0] - a[0], b[1] - a[1]))
    x, y = w.at(*(a + (b - a) * 0.52 + (7.5, 0)))
    s.text(x, y, "Rua do lago", 34, BURGUNDY, serif=True, style="italic", ha="center", va="center", rotation=-90 + turn, halo=7, zorder=9)
    s.text(*w.at(-98, 372.5), "M A R   D A   G A L I L E I A", 34, "#3F6C7A", serif=True, style="italic", ha="center", zorder=9)
    x, y = w.at(-15.5, -150)
    s.arrow(x + 34, y + 22, x + 34, y - 26)
    s.text(x + 54, y + 8, "para Corazim e Betsaida", 28, INK, serif=True, style="italic", halo=7, zorder=9)
    x, y = w.at(-172, -14)
    s.arrow(x + 58, y, x + 12, y)
    s.text(x + 70, y + 9, "para o monte", 28, INK, serif=True, style="italic", halo=7, zorder=9)
    s.north(*w.at(132, 354))
    s.scale(w.at(77, 0)[0], w.at(0, 377)[1], w.ppm, [0, 10, 20, 50], "m")

    # ---- the column
    x, y = 1640, 296

    def heading(words):
        nonlocal y
        s.text(x, y, words, 36, BURGUNDY, serif=True, weight="bold")
        s.line([x, 2320], [y + 14, y + 14], GOLD, 1.5)
        y += 60

    heading("Lugares das missões")
    for i, (name, missions, _) in enumerate(PLACES):
        s.disc(x + 24, y + 4, i + 1)
        s.text(x + 64, y - 2, name, 32, INK, weight="bold")
        s.text(x + 64, y + 33, missions, 28, QUIET)
        y += 80
    y += 18
    heading("Praças e pátios")
    for i, (name, _, _) in enumerate(YARDS):
        s.disc(x + 24 + 345 * (i % 2), y, "ABCDEF"[i], GOLD, 19, 25)
        s.text(x + 58 + 345 * (i % 2), y + 10, name, 28)
        y += 54 * (i % 2)
    y += 22
    heading("Como ler")
    keys = ["casa", "missao", "banca", "poco", "arvore", "barco", "nivel", "rua"]
    names = {"casa": "cômodos e pátio", "missao": "casa de uma missão", "banca": "banca ou toldo", "poco": "poço",
             "arvore": "árvore", "barco": "barco e cais", "nivel": "nível, a cada 2 m", "rua": "Rua do lago"}
    for i, k in enumerate(keys):
        kx, ky = x + 345 * (i % 2), y
        if k in ("casa", "missao"):
            a, b = (YARD, ROOF) if k == "casa" else ("#F0D9D2", "#C98C86")
            s.box(kx + 2, ky - 17, 44, 34, a, WALL, 3.5, z=3)
            s.box(kx + 4, ky - 15, 40, 14, b, z=4)
            s.line([kx + 4, kx + 44], [ky, ky], WALL, 3, z=5)
        elif k == "banca":
            s.box(kx + 6, ky - 12, 36, 24, "#E0B44C", "#7A5A12", 1.5, z=3)
        elif k == "poco":
            s.circles([(kx + 24, ky)], [10], "#4F7F8E", INK, 2)
        elif k == "arvore":
            s.circles([(kx + 24, ky)], [15], GREEN, "#5C6A3C", 1.4, 0.75)
        elif k == "barco":
            px, py = hull(0, 0, 0.3, 1)
            s.polygons([np.column_stack([kx + 24 + px * 5, ky + py * 5])], "#8A623B", "#3E2A18", 1.4)
        elif k == "nivel":
            s.line([kx, kx + 16, kx + 32, kx + 48], [ky + 8, ky - 2, ky + 4, ky - 8], "#A8977A", 2.4)
        else:
            s.line([kx, kx + 48], [ky, ky], "#EBD9AE", 16)
            s.line([kx, kx + 48], [ky, ky], GOLD, 2, z=4, linestyle=(0, (7, 4)))
        s.text(kx + 62, ky + 10, names[k], 28)
        y += 52 * (i % 2)
    y += 22
    heading("A vila em números")
    length = np.hypot(*np.diff(street, axis=0).T).sum()
    many = lambda n: f"{n:,}".replace(",", ".")
    facts = [(many(len(d["casas"])), "casas"), (many(len(people["pessoas"])), "moradores"), (many(len(stalls)), "bancas de feira"),
             (many(len(wells)), "poços"), (many(len(d["copas"])), "árvores"), (f"{length:.0f} m", "de rua até o lago")]
    for i, (n, what) in enumerate(facts):
        fx = x + 232 * (i % 3)
        s.text(fx, y + 26, n, 50, INK, weight="bold")
        s.text(fx, y + 62, what, 28, QUIET)
        y += 108 * (i % 3 == 2)
    y += 14

    # ---- the land about the town
    heading("Em volta da vila")
    top = y - 22
    high = w.y + w.h - top
    v = Window(s, x, top, 680, -545, -385, 1005 * 680 / high, 1005)
    ground(v, step=2.0, contours=10, waves=(8, 22, 42, 70), line=1)
    s.polygons(v.boxes(d["casas"]), "#A88F70", clip=v.clip, z=3)
    v.way(np.array(d["estrada_do_norte"][4:]), color="#A88A55", width=2, z=2.3)
    (x0, y0), (x1, y1) = v.at(west, north), v.at(east, south)
    s.box(x0, y0, x1 - x0, y1 - y0, "none", BURGUNDY, 2.5, z=8)
    for name, mission, px, pz, side in (("alto do monte", "Os doze", -316, -338, 1), ("fogueira", "Os doze", -225, -130, -1),
                                        ("lugar deserto", "Ainda escuro", -205, -32, -1), ("caminho do norte", "Se quiseres", -22, -190, 1),
                                        ("barco de Simão", "", -204.5, 433.8, 1), ("barco de Zebedeu", "", -386.5, 551.8, 1)):
        cx, cy = v.at(px, pz)
        s.circles([(cx, cy)], [8], BURGUNDY, IVORY, 2.5, z=9)
        cy -= 22 if name == "caminho do norte" else 0
        s.text(cx + 18 * side, cy + 9, name, 28, INK, ha="left" if side > 0 else "right", halo=6, zorder=10)
        if mission:
            s.text(cx + 18 * side, cy + 36, mission, 25, QUIET, ha="left" if side > 0 else "right", halo=6, zorder=10)
    s.scale(x + 440, top + high - 26, v.ppm, [0, 100, 200], "m")
    v.frame(width=2)
    out = sum(not (west < h[0] < east and north < h[1] < south) for h in d["casas"])
    s.foot("A planta da vila é uma composição do jogo sobre o relevo de hoje. Não é uma reconstrução histórica.",
           f"Moradores contados a até 420 m do centro. {out} das {len(d['casas'])} casas ficam no caminho da margem, fora do quadro maior.")
    s.save("mapa-cafarnaum.png")


WARES = {"bakery": "pão", "grains": "grãos", "potter": "cerâmica", "fruit": "frutas", "fish": "peixe"}
# The ten of stage 1 as the plan has them: figure, what each one is there for, where the number stands (metres from the person).
TEN = {
    0: ("forneira", "vende na banca 0", (1.35, 0.5)), 169: ("estivador", "vende na banca 333", (-1.25, 0.25)),
    6196: ("tecelã", "parada, olha a banca", (-1.35, -0.55)), 1191: ("ancião", "andar de idoso", (0.3, 1.05)),
    6198: ("hortelã", "leva figos, rota de 2 pontos", (-1.6, -0.2)), 6199: ("pastor", "conversa com 6200", (0.2, -0.95)),
    6200: ("estivador", "conversa com 6199", (-0.6, 0.95)), 2315: ("matriarca", "vizinha, rota de 4 pontos", (1.6, 0.0)),
    2257: ("viajante", "vizinho, rota de 3 pontos", (-1.6, 0.0)), 2132: ("oleiro", "leva pão, rota longa", (1.55, 0.35)),
}
# The camera at the first frame, from GameSimulation.firstLook and Framing.swift: arm of 2.55 m, 0.28 rad down.
CAMERA = dict(back=2.45, height=2.25, heading=172.65)


def plate_street():
    d, people = load(DADOS / "mapas-cafarnaum.json"), load(DADOS / "mapas-moradores.json")
    s = Sheet(2400, 2440)
    s.head("A rua da etapa 1", "O trecho da Rua do lago onde a construção começa: o herói, a câmera e dez moradores, cada um no lugar que tem no jogo.", 84)
    w = Window(s, 80, 262, 1400, -21, 16, 24, 33.6)
    ground(w, step=0.25, contours=0.5, waves=(), soil=0.9, line=1.4)
    x0, z0 = START
    from matplotlib.patches import Circle, Wedge
    street = main_street()
    w.way(street, color="#EBD9AE", width=58, z=2.3, alpha=0.8)
    w.way(street, color=GOLD, width=2.4, z=2.4, linestyle=(0, (9, 5)))
    houses(w, d, special=[home_near(d, -3, 31.5)])
    s.polygons(w.boxes([[b[2], b[3], 1.25, 0.6, b[4]] for b in d["bancas"] if b[1] in GOODS]), "#E7C066", "#7A5A12", 1.6, clip=w.clip, z=4.1)
    goods = np.array([[o[1], o[2], o[3]] for o in d["objetos_60m"] if o[0] not in ("bench", "stall")])
    x, y = w.at(goods[:, 0], goods[:, 1])
    s.circles(np.column_stack([x, y]), goods[:, 2] * w.ppm, "#9C6B3C", "#5E4527", 1, clip=w.clip, z=4.2)
    s.polygons(w.boxes(d["pano"]), "#F2D58E", "none", 0, 0.45, clip=w.clip, z=4.3)
    s.polygons(w.boxes(d["pano"]), "none", "#A67C1F", 2, clip=w.clip, z=4.35)
    trees(w, d, alpha=0.3)

    # Doors: the leaf shut and the leaf open.
    for _, _, _, ax, az, ar, bx, bz, br in d["portas"]:
        if not (w.west < ax < w.west + w.wide and w.north < az < w.north + w.high):
            continue
        ends = [[(px + u * 0.7475 * np.cos(r), pz - u * 0.7475 * np.sin(r)) for u in (-1, 1)] for px, pz, r in ((ax, az, ar), (bx, bz, br))]
        pairs = [(np.hypot(a[0] - b[0], a[1] - b[1]), i, j) for i, a in enumerate(ends[0]) for j, b in enumerate(ends[1])]
        _, i, j = min(pairs)
        hinge, shut, wide = ends[0][i], ends[0][1 - i], ends[1][1 - j]
        turn = [np.arctan2(p[1] - hinge[1], p[0] - hinge[0]) for p in (shut, wide)]
        sweep = (turn[1] - turn[0] + np.pi) % (2 * np.pi) - np.pi
        arc = [(hinge[0] + 1.495 * np.cos(turn[0] + sweep * t), hinge[1] + 1.495 * np.sin(turn[0] + sweep * t)) for t in np.linspace(0, 1, 16)]
        w.way([hinge, shut], color=GOLD, width=5, z=4.6)
        w.way([hinge, wide], color="#7B4A22", width=5, z=4.6)
        w.way(arc, color="#7B4A22", width=1.4, z=4.6)

    # Rings of distance, the look of the camera, the hero.
    cx, cy = w.at(x0, z0)
    for r in (5, 10):
        s.ax.add_patch(Circle((cx, cy), r * w.ppm, facecolor="none", edgecolor=BURGUNDY, lw=1.3, linestyle=(0, (6, 5)), zorder=5.5, clip_path=w.clip))
        a = np.radians(-85 if r == 5 else -75)
        s.text(cx + r * w.ppm * np.cos(a), cy + r * w.ppm * np.sin(a) + 10, f"{r} m", 30, BURGUNDY, ha="center", halo=9, zorder=8)
    h = np.radians(CAMERA["heading"])
    ex, ez = x0 - np.sin(h) * CAMERA["back"], z0 + np.cos(h) * CAMERA["back"]
    px, py = w.at(ex, ez)
    s.ax.add_patch(Wedge((px, py), 9.5 * w.ppm, CAMERA["heading"] - 90 - 41, CAMERA["heading"] - 90 + 41, facecolor="#E0B44C", alpha=0.2, edgecolor="none", zorder=5.4, clip_path=w.clip))
    for side in (-41, 41):
        a = np.radians(CAMERA["heading"] - 90 + side)
        s.line([px, px + 9.5 * w.ppm * np.cos(a)], [py, py + 9.5 * w.ppm * np.sin(a)], GOLD, 1.6, w.clip, 5.5)
    s.line([px, cx], [py, cy], GOLD, 3, w.clip, 6)
    s.box(px - 21, py - 15, 42, 30, GOLD, IVORY, 3, z=9)
    s.polygons([[(px - 9, py + 15), (px + 9, py + 15), (px + 15, py + 29), (px - 15, py + 29)]], GOLD, IVORY, 2, z=9)
    s.circles([(cx, cy)], [30], IVORY, z=9)
    s.circles([(cx, cy)], [25], BURGUNDY, z=9)
    s.arrow(cx, cy, cx + 78 * np.sin(h), cy - 78 * np.cos(h), BURGUNDY, 6, 9, 30)
    s.text(cx - 46, cy + 4, "herói", 34, BURGUNDY, serif=True, weight="bold", ha="right", halo=9, zorder=10)
    s.text(px + 38, py + 10, "câmera", 34, "#7A5A12", serif=True, weight="bold", halo=9, zorder=10)

    def pill(x, y, words, size=29):
        t = s.text(x, y + size * 0.36, words, size, IVORY, ha="center", weight="bold", zorder=13)
        half = s.width_of(t) / 2 + 13
        from matplotlib.patches import FancyBboxPatch
        s.ax.add_patch(FancyBboxPatch((x - half, y - 20), 2 * half, 40, boxstyle="round,pad=0,rounding_size=19", facecolor=INK, edgecolor=IVORY, lw=2, zorder=12))

    for p in people["etapa_1"]:
        x, z, r = p["lugar"][0], p["lugar"][2], p["rumo"]
        px, py = w.at(x, z)
        if len(p["rota"]) > 1:
            q = np.array(p["rota"])
            q[0] = (x, z)
            w.way(q, color=INK, width=3.4, z=7, linestyle=(0, (1, 2.2)))
            qx, qy = w.at(q[1:, 0], q[1:, 1])
            s.circles(np.column_stack([qx, qy]), [7] * len(qx), IVORY, INK, 2.6, z=7.2)
        s.polygons([[(px + 40 * np.sin(r + a), py - 40 * np.cos(r + a)) if k == 1 else (px + 19 * np.sin(r + a), py - 19 * np.cos(r + a))
                     for k, a in ((0, -0.95), (1, 0), (0, 0.95))]], INK, z=10)
        s.circles([(px, py)], [20], IVORY, INK, 6, z=10.5)
        dx, dz = TEN[p["id"]][2]
        pill(px + dx * w.ppm, py + dz * w.ppm, str(p["id"]))
    for b in d["bancas"]:
        if b[1] in GOODS and w.west + 1 < b[2] < w.west + w.wide - 1 and w.north + 1 < b[3] < w.north + w.high - 1:
            bx, by = w.at(b[2], b[3])
            a = np.degrees(b[4]) % 180
            a = a - 180 if a > 90 else a
            s.text(bx, by, WARES[b[1]], 27, "#4A3408", ha="center", va="center", rotation=a, zorder=7.5, halo=5)
    sx, sy = w.at(-0.2, 25.0)
    s.line([sx - 40, sx - 62], [sy + 44, sy + 96], BURGUNDY, 2, w.clip, 9)
    s.text(sx, sy - 2, "casa onde", 28, BURGUNDY, serif=True, style="italic", ha="center", halo=8, zorder=9)
    s.text(sx, sy + 32, "Jesus mora", 28, BURGUNDY, serif=True, style="italic", ha="center", halo=8, zorder=9)
    s.north(w.x + 70, w.y + 100)
    s.box(w.x + 34, w.y + w.h - 84, 5 * w.ppm + 110, 64, IVORY, "none", 0, 13, alpha=0.9)
    s.scale(w.x + 58, w.y + w.h - 42, w.ppm, [0, 1, 2, 5], "m")
    w.frame()

    # ---- the column
    x, y, right = 1540, 296, 2320

    def heading(words):
        nonlocal y
        s.text(x, y, words, 36, BURGUNDY, serif=True, weight="bold")
        s.line([x, right], [y + 14, y + 14], GOLD, 1.5)
        y += 62

    heading("Os dez moradores")
    for p in sorted(people["etapa_1"], key=lambda p: np.hypot(p["lugar"][0] - x0, p["lugar"][2] - z0)):
        name, does, _ = TEN[p["id"]]
        far = np.hypot(p["lugar"][0] - x0, p["lugar"][2] - z0)
        pill(x + 52, y + 8, str(p["id"]))
        s.text(x + 122, y + 2, name, 32, INK, weight="bold")
        s.text(x + 122, y + 37, does, 28, QUIET)
        s.text(right, y + 20, f"{far:.1f} m".replace(".", ","), 34, INK, ha="right", weight="bold")
        y += 82
    y += 24
    heading("60 metros em volta")
    size = 520
    v = Window(s, x, y - 22, size, x0 - 60, z0 - 60, 120, 120, round_=True)
    ground(v, step=0.8, contours=2, waves=(), line=1)
    v.way(street, color="#EBD9AE", width=16, z=2.3)
    houses(v, d, special=[home_near(d, -3, 31.5)], detail=False)
    s.polygons(v.boxes([[b[2], b[3], 1.25, 0.6, b[4]] for b in d["bancas"] if b[1] in GOODS]), "#D8A93C", clip=v.clip, z=4.1)
    s.polygons(v.boxes(d["pano"]), "#D8A93C", clip=v.clip, z=4.2)
    trees(v, d)
    (ax, ay), (bx, by) = v.at(w.west, w.north), v.at(w.west + w.wide, w.north + w.high)
    s.box(ax, ay, bx - ax, by - ay, "none", BURGUNDY, 3, z=9)
    s.circles([v.at(x0, z0)], [8], BURGUNDY, IVORY, 2, z=10)
    v.frame()
    near = lambda rows, i=0: sum(np.hypot(r[i] - x0, r[i + 1] - z0) <= 60 for r in rows)
    facts = [(near(d["bancas"], 2), "bancas"), (near(d["portas"], 3), "portas"), (len(d["objetos_60m"]), "objetos soltos"),
             (len(d["toldos_60m"]), "toldos"), (d["caixas_60m"], "caixas de obstáculo")]
    for i, (n, what) in enumerate(facts):
        s.text(x + size + 28, y + 10 + 104 * i, f"{n:,}".replace(",", "."), 46, INK, weight="bold")
        s.text(x + size + 28, y + 42 + 104 * i, what, 26, QUIET)
    y += size + 26
    heading("Como ler")
    keys = [("pessoa", "morador e seu olhar"), ("rota", "rota do morador"), ("porta", "porta e seu giro"), ("toldo", "banca sob o toldo"),
            ("casa", "cômodo e pátio"), ("coisa", "obstáculo"), ("objeto", "objeto solto"), ("copa", "copa de árvore"),
            ("nivel", "desnível de 0,5 m"), ("anel", "distância do herói")]
    for i, (k, words) in enumerate(keys):
        kx, ky = x + 26 + 400 * (i % 2), y
        if k == "pessoa":
            s.polygons([[(kx + 10, ky - 12), (kx + 32, ky), (kx + 10, ky + 12)]], INK)
            s.circles([(kx, ky)], [13], IVORY, INK, 5)
        elif k == "rota":
            s.line([kx - 16, kx + 26], [ky, ky], INK, 3.4, linestyle=(0, (1, 2.2)))
            s.circles([(kx + 28, ky)], [6], IVORY, INK, 2.6)
        elif k == "porta":
            a = np.linspace(0, np.pi / 2, 12)
            s.line([kx - 12, kx + 26], [ky + 16, ky + 16], GOLD, 5)
            s.line([kx - 12, kx - 12], [ky + 16, ky - 22], "#7B4A22", 5)
            s.line(kx - 12 + 38 * np.cos(a), ky + 16 - 38 * np.sin(a), "#7B4A22", 1.4)
        elif k == "toldo":
            s.box(kx - 12, ky - 8, 40, 20, "#E7C066", "#7A5A12", 1.6)
            s.box(kx - 16, ky - 16, 48, 24, "none", GOLD, 2, z=4)
        elif k == "casa":
            s.box(kx - 14, ky - 15, 22, 30, ROOF, WALL, 3.5)
            s.box(kx + 8, ky - 15, 22, 30, YARD, WALL, 3.5)
        elif k == "coisa":
            s.box(kx - 8, ky - 11, 30, 22, "#B39F7E")
        elif k == "objeto":
            s.circles([(kx + 8, ky)], [12], "#9C6B3C", "#5E4527", 1)
        elif k == "copa":
            s.circles([(kx + 8, ky)], [17], GREEN, "#5C6A3C", 1, 0.45)
        elif k == "nivel":
            s.line([kx - 16, kx, kx + 16, kx + 32], [ky + 8, ky - 2, ky + 4, ky - 8], "#B9AB8C", 2.4)
        else:
            s.line([kx - 16, kx + 32], [ky, ky], BURGUNDY, 1.8, linestyle=(0, (6, 5)))
        s.text(kx + 52, ky + 10, words, 27)
        y += 54 * (i % 2)
    s.foot("O herói começa em x −9,1 e z 35,1. A câmera fica 2,45 m atrás dele e 2,25 m acima do chão, com o telefone deitado.",
           "Das 43 bancas, 3 são poços e 11 são assentos.")
    s.save("mapa-rua-etapa-1.png")


# Three groups, with colours that people who see few colours can tell apart on ivory (checked for all pairs).
GROUPS = [("trabalha ali", "#8F2A3F", ("vendor", "labour", "shore")), ("compra ou conversa", "#B3801C", ("shopper", "conversation")),
          ("mora ao lado ou passa", "#0A7BA0", ("neighbour", "traveller"))]


def plate_day():
    d, people = load(DADOS / "mapas-cafarnaum.json"), load(DADOS / "mapas-moradores.json")
    folk = people["pessoas"]
    hour = lambda h: f"{int(h)}h{round(h % 1 * 60):02d}" if h % 1 else f"{int(h)}h"
    # The hours were written in steps of 0.1, the last one of the day being 23.9.
    out = lambda p, h: any(a - 0.01 <= h % 24 <= b + 0.01 for a, b in p[4])
    s = Sheet(2400, 1980)
    s.head("Um dia dos moradores", f"Quem está na rua em quatro horas do dia. Cada ponto é uma das {len(folk):,} pessoas de Cafarnaum, no lugar onde o dia dela começa.".replace(",", ".", 1), 84)
    hours, wide, gap = (5.5, 12, 19, 22), 530, 40
    group = {m: i for i, (_, _, ms) in enumerate(GROUPS) for m in ms}
    x = 80
    for name, color, _ in GROUPS:
        s.circles([(x + 12, 282)], [12], color)
        t = s.text(x + 36, 293, name, 31)
        x += 36 + s.width_of(t) + 60
    top = 330
    for i, h in enumerate(hours):
        w = Window(s, 80 + i * (wide + gap), top + 84, wide, TOWN[0], TOWN[2], TOWN[1] - TOWN[0], TOWN[3] - TOWN[2])
        night = h in (22,)
        ground(w, step=1.5, contours=0, waves=(5, 14, 27), soil=0.8, line=1)
        s.polygons(w.boxes(d["casas"]), "#D9CDB4", clip=w.clip, z=3)
        for x0, z0, long, half in d["piers"]:
            s.polygons(w.boxes([[x0, z0 + long / 2, half, long / 2, 0]]), "#A58A5E", clip=w.clip, z=3.7)
        here = [p for p in folk if out(p, h)]
        rng = np.random.default_rng(4)
        order = rng.permutation(len(here))
        xs, ys = w.at([here[k][1] for k in order], [here[k][2] for k in order])
        s.circles(np.column_stack([xs, ys]), [5.4] * len(here), [GROUPS[group[here[k][3]]][1] for k in order], IVORY, 0.9, clip=w.clip, z=6)
        w.frame(width=2)
        s.text(w.x, top + 58, hour(h), 60, BURGUNDY, serif=True)
        s.text(w.x + wide, top + 32, f"{len(here):,}".replace(",", ".") + " na rua", 34, INK, ha="right", weight="bold")
        s.text(w.x + wide, top + 66, f"{100 * len(here) / len(folk):.0f}% dos moradores", 28, QUIET, ha="right")
        if i == 0:
            s.scale(w.x + 22, w.y + w.h - 26, w.ppm, [0, 100], "m")
            s.north(w.x + wide - 36, w.y + 86, 30)
        bottom = w.y + w.h

    # One line for the whole day, counted from the hours of each person.
    y0, y1 = bottom + 402, bottom + 150
    left, right = 210, 2290
    s.text(80, bottom + 76, "O dia inteiro", 36, BURGUNDY, serif=True, weight="bold")
    s.text(330, bottom + 76, "pessoas na rua, hora por hora", 30, QUIET)
    t = np.linspace(0, 24, 241)
    n = np.array([sum(out(p, h) for p in folk) for h in t])
    px, py = left + (right - left) * t / 24, y0 - (y0 - y1) * n / 1400
    for v in (0, 500, 1000):
        yy = y0 - (y0 - y1) * v / 1400
        s.line([left, right], [yy, yy], STONE, 1.4, z=2)
        s.text(left - 18, yy + 10, f"{v:,}".replace(",", "."), 28, QUIET, ha="right")
    s.polygons([np.column_stack([np.r_[px, px[::-1]], np.r_[py, np.full_like(py, y0)]])], "#E9D5C9", z=2.5)
    s.line(px, py, BURGUNDY, 4, z=4)
    for h in range(0, 25, 3):
        s.text(left + (right - left) * h / 24, y0 + 40, f"{h}h", 28, QUIET, ha="center")
    for h in hours:
        k = int(round(h * 10))
        s.line([px[k]] * 2, [y0, py[k]], BURGUNDY, 2, z=4, linestyle=(0, (4, 3)))
        s.circles([(px[k], py[k])], [11], BURGUNDY, IVORY, 3.5, z=6)
        side = -1 if h < 12 else 1
        s.text(px[k] + (22 * side if h != 12 else 0), py[k] - (22 if h == 12 else 14), f"{hour(h)}: {n[k]:,}".replace(",", "."), 31, INK, weight="bold", ha="center" if h == 12 else "right" if side < 0 else "left", halo=8, zorder=7)
    print({hour(h): sum(out(p, h) for p in folk) for h in hours}, n.max())
    beyond = sum(not (TOWN[0] < p[1] < TOWN[1] and TOWN[2] < p[2] < TOWN[3]) for p in folk)
    s.foot(f"Contado dos horários de cada morador a até 420 m do centro da vila; {beyond} deles ficam fora do quadro. Quem tem rota anda a partir do seu ponto.")
    s.save("mapa-dia-moradores.png")


# Where the name of each town stands beside its mark, in pixels, and to which side it grows.
NAMES = {
    "Cafarnaum": (14, 84, "left"), "Betsaida": (28, -14, "left"), "Corazim": (-26, -8, "right"), "Genesaré": (-14, 42, "right"),
    "Magdala": (18, 82, "right"), "Tibérias": (-6, 90, "right"), "Nazaré": (-26, 0, "right"), "Caná": (10, -64, "left"),
    "Naim": (50, -32, "left"), "Daberate": (-16, -56, "right"), "Gadara": (24, 0, "left"), "Gergesa": (-28, 0, "right"),
}
MARKS = {"Monte Tabor": (22, 12, "left"), "Séforis": (20, 10, "left"), "Colina de Moré": (20, 10, "left"), "Hipos": (20, 10, "left"),
         "Vale de Jezreel": (56, -34, "center"), "Vale de Bete-Netofa": (10, 104, "center"), "Rio Jordão": (-30, 8, "right"),
         "Desfiladeiro do Jarmuque": (0, 0, "center"), "Hazor": (-20, 34, "right"), "Monte Meron": (20, 10, "left")}


def plate_region():
    from matplotlib.colors import to_rgb
    from scipy import ndimage as nd
    r = load(DADOS / "mapas-regiao.json")
    s = Sheet(2400, 2700)
    s.head("A região em volta do lago", "O lago, as vilas, os portos e as estradas por onde se anda no jogo, com a sombra do relevo.")
    w = Window(s, 80, 262, 2240, -30600, -17000, 48900, 47600)

    # Heights over the lake: 24 m a step inside the survey, 48 m around it.
    z = np.load(DADOS / "mapas-relevo.npz")
    wide = np.cumsum(np.cumsum(z["difs"].astype(np.int64), axis=0), axis=1) * float(z["unidade_m"])
    near = np.fromfile(ROOT / "public/world/galilee-r17.bin", "<i2").reshape(1281, 1281) / 10
    cols, rows = int(w.w), int(round(w.h))
    gx = w.west + (np.arange(cols) + 0.5) / w.ppm
    gz = w.north + (np.arange(rows) + 0.5) / w.ppm
    mx, mz = np.meshgrid(gx, gz)
    h = nd.map_coordinates(wide, [(mz - float(z["z0"])) / 48, (mx - float(z["x0"])) / 48], order=1, mode="nearest")
    inner = (np.abs(mx) < 15360) & (np.abs(mz) < 15360)
    h[inner] = nd.map_coordinates(near, [(mz[inner] + 15360) / 24, (mx[inner] + 15360) / 24], order=1)
    sea = h <= 0
    soft = nd.gaussian_filter(np.maximum(h, 0), 1.6)
    dz, dx = np.gradient(soft, 1 / w.ppm)
    # Light from the north-west, 45 degrees high, relief raised a little so that the hills are read.
    lift = 1.9
    shade = (1 + lift * (dx + dz) / np.sqrt(2)) / np.sqrt(2) / np.sqrt(1 + lift ** 2 * (dx ** 2 + dz ** 2))
    shade = np.clip((shade - 0.7071) * 1.05, -0.42, 0.24)
    shade = np.round(shade / 0.05) * 0.05
    steps = [0, 200, 400, 600, 800, 1000]
    tints = ["#F6EFDC", "#EBDFC2", "#DECDA8", "#CFBA91", "#BEA67C", "#AC9169"]
    paint = np.array([to_rgb(c) for c in tints])[np.clip(np.digitize(soft, steps) - 1, 0, len(tints) - 1)]
    dark, light = np.array(to_rgb("#4A3A2C")), np.array([1.0, 0.995, 0.97])
    a = np.abs(shade)[..., None]
    paint = np.where(shade[..., None] < 0, paint * (1 - a) + dark * a, paint * (1 - a) + light * a)
    paint[sea] = to_rgb(SHALLOW)
    w.image(np.clip(paint, 0, 1), w.west, w.north, w.west + w.wide, w.north + w.high, interpolation="nearest")
    far = nd.gaussian_filter(nd.distance_transform_edt(sea), 2)
    px, py = w.at(gx, gz)
    deep = s.ax.contourf(px, py, far, levels=[78, 1e5], colors=[DEEP], zorder=1.5)
    deep.set_clip_path(w.clip)
    for i, d in enumerate((9, 21, 37, 56, 78)):
        c = s.ax.contour(px, py, far, levels=[d], colors=[WATER], linewidths=1.3 - 0.15 * i, zorder=1.6)
        c.set_clip_path(w.clip)
    c = s.ax.contour(px, py, nd.gaussian_filter(sea.astype(float), 0.8), levels=[0.5], colors=["#54808D"], linewidths=1.7, zorder=1.7)
    c.set_clip_path(w.clip)

    # The square of the survey.
    (x0, y0), (x1, y1) = w.at(-15360, -15360), w.at(15360, 15360)
    s.box(x0, y0, x1 - x0, y1 - y0, "none", INK, 2, z=2, linestyle=(0, (10, 7)))
    s.text(x1 - 16, y0 + 38, "relevo medido", 28, INK, serif=True, style="italic", ha="right", halo=7, zorder=6)

    roads = [(t["points"], t["width"]) for t in load(ROOT / "src/data/galilee-roads-r17.json")["trails"]] + [(p, b) for _, b, p in r["estradas"]]
    for points, _ in roads:
        w.way(points, color=IVORY, width=8, z=3)
    for points, _ in roads:
        w.way(points, color="#8E3B2B", width=3.2, z=3.1)

    # Harbours a few pixels into the water where the mark of the town would cover them.
    for name, x, z_ in r["portos"] + [["Cais de Cafarnaum", 24.5, 345]]:
        cx, cy = w.at(x, z_)
        dx, dy = {"Cais de Cafarnaum": (6, 14), "Porto de Tibérias": (16, -10), "Porto de Magdala": (8, 0)}.get(name, (0, 0))
        s.anchor(cx + dx, cy + dy)
    for name, x, z_, n in r["vilas"]:
        cx, cy = w.at(x, z_)
        first = name == "Cafarnaum"
        s.circles([(cx, cy)], [15 if first else 12], IVORY, BURGUNDY, 5, z=8)
        s.circles([(cx, cy)], [7 if first else 4], BURGUNDY, z=8.1)
        dx, dy, side = NAMES[name]
        s.text(cx + dx, cy + dy + 6, name, 40 if first else 36, BURGUNDY, serif=True, weight="bold", ha=side, halo=14, zorder=10)
        s.text(cx + dx, cy + dy + 38, f"{n} casas", 27, INK, ha=side, halo=12, zorder=10)
    for name, x, z_ in r["marcos"]:
        cx, cy = w.at(x, z_)
        dx, dy, side = MARKS[name]
        if side != "center" and name != "Rio Jordão":
            s.polygons([[(cx, cy - 13), (cx - 12, cy + 9), (cx + 12, cy + 9)]], INK, IVORY, 2, z=8)
        s.text(cx + dx, cy + dy, name, 31, INK, serif=True, style="italic", ha=side, halo=12, zorder=9)
    away = [m for m in r["missoes"] if max(abs(m[4]), abs(m[5])) > 700]
    # Two missions begin on the same slope: one letter for both.
    spots = []
    for m in away:
        same = next((q for q in spots if np.hypot(q[0] - m[4], q[1] - m[5]) < 200), None)
        if same:
            same[2].append(m)
        else:
            spots.append([m[4], m[5], [m]])
    shift = {"A": (30, 30), "B": (-26, 34), "C": (-34, 0), "D": (-34, 24)}
    for k, (x, z_, _) in zip("ABCD", spots):
        cx, cy = w.at(x, z_)
        dx, dy = shift[k]
        s.line([cx, cx + dx], [cy, cy + dy], GOLD, 3, z=8.5)
        s.disc(cx + dx, cy + dy, k, GOLD, 19, 25, z=9)
    s.text(*w.at(850, 8000), "MAR DA", 42, "#3F6C7A", serif=True, style="italic", ha="center", zorder=7)
    x, y = w.at(850, 8000)
    s.text(x, y + 52, "GALILEIA", 42, "#3F6C7A", serif=True, style="italic", ha="center", zorder=7)
    s.text(x, y + 96, "213 m abaixo", 28, "#3F6C7A", ha="center", zorder=7)
    s.text(x, y + 130, "do nível do mar", 28, "#3F6C7A", ha="center", zorder=7)
    w.frame()

    # ---- the key, on the quiet hills of the north-west
    kx, ky, kw, kh = w.x + 26, w.y + 26, 600, 624
    s.box(kx, ky, kw, kh, IVORY, GOLD, 2, z=12)
    y = ky + 54
    s.text(kx + 28, y, "Como ler", 36, BURGUNDY, serif=True, weight="bold", zorder=13)
    y += 50
    s.circles([(kx + 48, y - 9)], [12], IVORY, BURGUNDY, 5, z=13)
    s.circles([(kx + 48, y - 9)], [4], BURGUNDY, z=13.1)
    s.text(kx + 88, y, "vila", 29, zorder=13)
    s.anchor(kx + 318, y - 9, z=13)
    s.text(kx + 352, y, "porto", 29, zorder=13)
    y += 50
    s.line([kx + 26, kx + 70], [y - 9, y - 9], "#8E3B2B", 4, z=13)
    s.text(kx + 88, y, "estrada", 29, zorder=13)
    s.polygons([[(kx + 318, y - 23), (kx + 306, y - 1), (kx + 330, y - 1)]], INK, z=13)
    s.text(kx + 352, y, "marco", 29, zorder=13)
    y += 58
    s.text(kx + 28, y, "Metros acima do lago", 29, INK, weight="bold", zorder=13)
    y += 20
    for i, c in enumerate(tints):
        s.box(kx + 28 + 88 * i, y, 88, 26, c, INK, 1.2, z=13)
        s.text(kx + 28 + 88 * i, y + 56, f"{steps[i]:,}".replace(",", "."), 26, INK, ha="center" if i else "left", zorder=13)
    y += 112
    s.text(kx + 28, y, "Missões longe de Cafarnaum", 29, INK, weight="bold", zorder=13)
    y += 50
    for k, (_, _, ms) in zip("ABCD", spots):
        for i, m in enumerate(ms):
            if i == 0:
                s.disc(kx + 48, y - 9, k, GOLD, 17, 23, z=13)
            s.text(kx + 88, y, m[1], 28, zorder=14)
            y += 42
    print("key ends", y - ky, "of", kh, [(k, [m[1] for m in q[2]]) for k, q in zip("ABCD", spots)])
    s.box(w.x + w.w - 620, w.y + w.h - 104, 594, 80, IVORY, GOLD, 2, 12)
    s.scale(w.x + w.w - 586, w.y + w.h - 48, w.ppm * 1000, [0, 1, 2, 5, 10], "km")
    s.north(w.x + w.w - 60, w.y + 90)
    s.foot(f"{len(r['vilas'])} vilas com {sum(v[3] for v in r['vilas']):,} casas e {len(roads)} estradas. Fora do quadro tracejado o relevo é modelado pelo jogo e não serve como mapa.".replace(",", ".", 1),
           "As casas e as estradas são desenho do jogo, não reconstrução arqueológica. O lugar de Caná é discutido.")
    s.save("mapa-regiao.png", 128)


PLATES = {"regiao": plate_region, "cafarnaum": plate_town, "rua": plate_street, "dia": plate_day}

if __name__ == "__main__":
    if sys.argv[1:2] == ["extrair"]:
        extract(*sys.argv[2:5])
    else:
        for name in sys.argv[1:] or PLATES:
            PLATES[name]()
