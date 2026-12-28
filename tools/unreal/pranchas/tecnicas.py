"""Draws the technical plates of the Unreal plan: docs/unreal/imagens/pranchas/tec-*.png and diagrama-*.png.

The game itself is in the branch claude/ios-nativo-swift-250a68, not in main. Check it out next to this one first:

    git worktree add ../jogo claude/ios-nativo-swift-250a68
    python tools/unreal/pranchas/tecnicas.py --jogo ../jogo

Speeds, forces, body, camera, gestures and missions are read from its Swift and JSON files at every run. When a rule is no longer
written as it was, the script stops and says where, instead of drawing an old number. What the stages and the systems say in words
comes from docs/unreal/planta/00-planta.md.

The ten diagrams need mermaid.min.js and a Chromium browser as well:

    python tools/unreal/pranchas/tecnicas.py --jogo ../jogo --mermaid mermaid.min.js --navegador msedge

Needs Python 3.10 or newer with matplotlib and Pillow. The plates were drawn with Georgia and Segoe UI.
"""
import argparse
import html
import json
import math
import re
import shutil
import subprocess
import sys
import tempfile
import textwrap
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.font_manager import FontProperties, findfont, get_font
from matplotlib.patches import Arc, Circle, FancyBboxPatch, PathPatch, Polygon, Rectangle
from matplotlib.path import Path as Shape
from PIL import Image

REPO = Path(__file__).resolve().parents[3]

IVORY, BURGUNDY, GOLD, INK = "#FBF7EC", "#6B1F2E", "#A67C1F", "#2B2320"
WATER, PLANT, STONE = "#7FA3AE", "#7C8B57", "#CBBFA6"
# Steps of the same hues: a quieter ink, hairlines, soft fills, and the water dark enough to be read as a line.
SOFT, HAIR, SAND, DEEP, WHITE = "#6A5B50", "#DFD3BB", "#F4ECD8", "#3F6B78", "#FFFDF7"

# The water at 17% over the ivory: what the camera sees.
SEEN = "#E6E9E1"

SERIF, SANS = ["Georgia", "DejaVu Serif"], ["Segoe UI", "DejaVu Sans"]
FOOT = "Desenhado dos dados do jogo · Grand Testament Adventure"
PLACES = "Lugares: OpenBible.info (CC BY 4.0) · Relevo: AWS Terrain Tiles"


def br(value, digits=2):
    """A number as it is written in Brazil."""
    return f"{value:.{digits}f}".replace(".", ",").replace("-", "−")


# ---------------------------------------------------------------- the numbers of the game

class Game:
    """What the plates need, read from a checkout of the game."""

    def __init__(self, root):
        self.root = Path(root)
        self.core = self.root / "ios/GTACore/Sources/GTACore"
        if not self.core.is_dir():
            sys.exit(f"No game in {self.root}: ios/GTACore is missing. See the first lines of this script.")
        n = self.number
        self.radius = n("VillagePhysics.swift", r"bodyRadius = ([\d.]+)")
        self.height = n("VillagePhysics.swift", r"bodyHeight = ([\d.]+)")
        self.step = n("VillagePhysics.swift", r"bodyStep = ([\d.]+)")
        self.loose = n("VillagePhysics.swift", r"looseStep = ([\d.]+)")
        weight = "Game/Weight.swift"
        self.calm, self.walk = n(weight, r"calm = ([\d.]+)"), n(weight, r"walk = ([\d.]+)")
        self.run = n("Traversal.swift", r"runSpeed = ([\d.]+)")
        self.start, self.sprint = n(weight, r"start = ([\d.]+)"), n(weight, r"sprint = ([\d.]+)")
        self.brake = n(weight, r"brake = ([\d.]+)")
        self.fade = n(weight, r"\(1 - ([\d.]+) \* clamp\(speed / most\)\)")
        self.least = n(weight, r"max\(([\d.]+), push\(speed, runs: runs\)\)")
        self.calm_brake = n(weight, r"brake \* mix\(([\d.]+), 1, smoothstep\(speed, 1\.9, 3\.6\)\)")
        # The game takes 120 steps a second, which ends a few milliseconds early. In finer steps this is the rule itself, as in the table of the plan.
        self.tick = 1 / 2400
        framing = "Game/Framing.swift"
        self.pitch = n(framing, r"restingPitch = ([\d.]+)")
        self.lowest, self.highest = n(framing, r"\* 0\.003, (-[\d.]+), "), n(framing, r"\* 0\.003, -[\d.]+, ([\d.]+)\)")
        self.arm, self.arm_tall = n(framing, r"portrait \? [\d.]+ : ([\d.]+)\) \+ roomBehind"), n(framing, r"portrait \? ([\d.]+) : [\d.]+\) \+ roomBehind")
        self.lens, self.lens_tall = n(framing, r"fov = portrait \? [\d.]+ : ([\d.]+)"), n(framing, r"fov = portrait \? ([\d.]+) : ")
        self.pivot = n(framing, r"follow \+ ([\d.]+) \+ lift")
        self.back = n(framing, r"wanted = ([\d.]+) \* smoothstep")
        self.probe = n(framing, r"armRay\(root, eye, radius: ([\d.]+)")
        self.gestures = {}
        text = self.read("Game/FreeGestures.swift")
        for names, into, held, out in re.findall(r"case (\.[\w, .]+): return \(([\d.]+), ([\w.]+), ([\d.]+)\)", text):
            for name in re.findall(r"\.(\w+)", names):
                self.gestures[name] = (float(into), None if "infinity" in held else float(held), float(out))
        bless = re.search(r"default: return \(([\d.]+), ([\d.]+), ([\d.]+)\)", text)
        self.gestures["bless"] = tuple(map(float, bless.groups()))
        down, up = re.search(r"down = ([\d.]+), up = ([\d.]+)", text).groups()
        self.gestures["sit"] = (float(down), None, float(up))
        # When the street answers, in seconds from the beginning. His arms come evenly, so a share of the way is a share of the time.
        free, street = "Game/FreeGestures.swift", "Game/StreetGestures.swift"
        self.quiet = n(free, r"weight > ([\d.]+), g == \.pray") * self.gestures["pray"][0]
        self.verse = n(free, r"g == \.pray, !hasShown, age > ([\d.]+)")
        self.blessed = n(free, r"g == \.bless, !hasAnswered, age > ([\d.]+)")
        self.invites = n(street, r"guard weight > ([\d.]+), let circle") * self.gestures["teach"][0]
        self.lesson = self.invites + n(street, r"\(lesson\.isOpen, lesson\.pause\) = \(true, ([\d.]+)\)")
        self.breaks = n(street, r"loaf\.progress = clamp\(\(age - ([\d.]+)\)")
        self.gives = self.breaks + n(street, r"guard loaf\.progress >= ([\d.]+)") * n(street, r"loaf\.progress = clamp\(\(age - [\d.]+\) / ([\d.]+)\)")
        self.called = n(street, r"guard age > (1\.\d+) else")
        self.missions = sorted((json.loads(f.read_text("utf-8")) for f in (self.root / "ios/Dados/missoes").glob("mc-*.json")), key=lambda m: m["ordem"])
        self.first = json.loads((self.root / "src/data/mc-pescadores.json").read_text("utf-8"))
        self.temple = json.loads((self.root / "src/data/templo.json").read_text("utf-8"))

    def read(self, name):
        return (self.core / name).read_text("utf-8")

    def number(self, name, pattern):
        found = re.search(pattern, self.read(name))
        if not found:
            sys.exit(f"{name} no longer has: {pattern}")
        return float(found.group(1))

    # Weight.step along a straight way on flat ground, with the body already facing it.
    def pace(self, v, goal, runs, h):
        change = goal - v
        if abs(change) <= 1e-9:
            return goal
        if change <= 0 and (v > 0.15 or goal <= 0.01):
            force = self.halt(v)
        else:
            most = self.run if runs else self.walk
            force = max(self.least, (self.sprint if runs else self.start) * (1 - self.fade * min(1, max(0, v / most))))
        return v + change * min(1, h * force / abs(change))

    def halt(self, v):
        return self.brake * (self.calm_brake + (1 - self.calm_brake) * smoothstep(v, 1.9, 3.6))

    def reach(self, v, goal, runs):
        """Times and speeds until he has the speed that he wants, and how far he comes meanwhile."""
        times, speeds, way = [0.0], [v], 0.0
        while abs(speeds[-1] - goal) > 1e-9:
            v, h = speeds[-1], self.tick
            now = self.pace(v, goal, runs, h)
            # The last step ends at the instant at which he has that speed, and that is within it.
            if abs(now - goal) <= 1e-9:
                h *= abs(goal - v) / abs(self.pace(v, v + (goal - v) * 1e6, runs, h) - v) if goal > v else (v - goal) / (self.halt(v) * h)
            speeds.append(now)
            times.append(times[-1] + h)
            way += (now + v) / 2 * h
        return times, speeds, way


def smoothstep(x, lo, hi):
    t = min(1, max(0, (x - lo) / (hi - lo)))
    return t * t * (3 - 2 * t)


# ---------------------------------------------------------------- the sheet

class Sheet:
    """A plate measured in points of the picture, from the upper left corner."""

    def __init__(self, width, height, title, line, places=False):
        self.w, self.h = width, height
        self.fig = plt.figure(figsize=(width / 100, height / 100), dpi=100, facecolor=IVORY)
        self.ax = self.fig.add_axes([0, 0, 1, 1])
        self.ax.set_xlim(0, width)
        self.ax.set_ylim(height, 0)
        self.ax.axis("off")
        self.text(80, 118, title, 62, BURGUNDY, serif=True, bold=True)
        self.block(80, 176, line, width - 160, 31, SOFT)
        y = height - 92
        self.line([80, width - 80], [y, y], GOLD, 2)
        self.text(80, height - 46, FOOT, 25, SOFT)
        if places:
            self.text(width - 80, height - 46, PLACES, 25, SOFT, ha="right")

    @staticmethod
    def font(size, serif=False, bold=False, italic=False):
        return FontProperties(family=SERIF if serif else SANS, weight="bold" if bold else "normal", style="italic" if italic else "normal", size=size * 0.72)

    def text(self, x, y, s, size=28, color=INK, serif=False, bold=False, italic=False, ha="left", turn=0, z=5, back=False):
        t = self.ax.text(x, y, s, color=color, fontproperties=self.font(size, serif, bold, italic), ha=ha, va="baseline" if not turn else "center", rotation=turn, zorder=z)
        if back:
            t.set_bbox(dict(facecolor=IVORY if back is True else back, edgecolor="none", pad=3))
        return t

    def width(self, s, size=28, serif=False, bold=False, italic=False):
        face = get_font(findfont(self.font(size, serif, bold, italic)))
        face.set_size(size, 72)
        face.set_text(s, 0.0)
        return face.get_width_height()[0] / 64

    def wrap(self, s, room, size, **kind):
        lines, now = [], ""
        # A number and its unit stay together.
        for word in re.sub(r"(\d) (cm|ms|m/s|m|s|kg)\b", "\\1\u00a0\\2", s).split(" "):
            longer = f"{now} {word}".strip()
            if now and self.width(longer, size, **kind) > room:
                lines.append(now)
                now = word
            else:
                now = longer
        return lines + [now]

    def even(self, s, room, size, **kind):
        """As few lines as it needs, and all of them about as long: no word is left alone."""
        lines = self.wrap(s, room, size, **kind)
        while len(lines) > 1 and len(tighter := self.wrap(s, room - 6, size, **kind)) == len(lines) and max(self.width(t, size, **kind) for t in tighter) <= room - 6:
            room, lines = room - 6, tighter
        return lines

    def block(self, x, y, s, room, size=28, color=INK, lead=1.36, **kind):
        """Text over as many lines as it needs. Gives the baseline of the next one."""
        for line in self.even(s, room, size, **kind):
            self.text(x, y, line, size, color, **kind)
            y += size * lead
        return y

    def line(self, xs, ys, color=INK, width=2, dash=None, z=3, alpha=1):
        self.ax.plot(xs, ys, color=color, lw=width * 0.72, zorder=z, alpha=alpha, solid_capstyle="round", solid_joinstyle="round", dash_capstyle="butt",
                     linestyle=(0, dash) if dash else "-")

    def box(self, x, y, w, h, fill, edge="none", width=0, round_by=0, z=2, alpha=1):
        if round_by:
            p = FancyBboxPatch((x + round_by, y + round_by), w - 2 * round_by, h - 2 * round_by, boxstyle=f"round,pad={round_by}", mutation_aspect=1)
        else:
            p = Rectangle((x, y), w, h)
        p.set(facecolor=fill, edgecolor=edge, linewidth=width * 0.72, zorder=z, alpha=alpha)
        self.ax.add_patch(p)

    def shape(self, points, fill, edge="none", width=0, z=2, alpha=1):
        self.ax.add_patch(Polygon(points, closed=True, facecolor=fill, edgecolor=edge, linewidth=width * 0.72, zorder=z, alpha=alpha, joinstyle="round"))

    def dot(self, x, y, r, fill, ring=IVORY, width=3, z=6):
        self.ax.add_patch(Circle((x, y), r, facecolor=fill, edgecolor=ring, linewidth=width * 0.72, zorder=z))

    def curve(self, points, fill="none", edge=INK, width=2, z=4, closed=True, alpha=1, clip=None):
        """A smooth line through the points. A point with a third value is a corner."""
        n = len(points)
        at = [(p[0], p[1]) for p in points]
        def slope(i):
            if len(points[i]) > 2 or not closed and i in (0, n - 1):
                return 0, 0
            a, b = at[(i - 1) % n], at[(i + 1) % n]
            return (b[0] - a[0]) / 6, (b[1] - a[1]) / 6
        path, codes = [at[0]], [Shape.MOVETO]
        for i in range(n if closed else n - 1):
            j = (i + 1) % n
            (ax, ay), (bx, by) = slope(i), slope(j)
            path += [(at[i][0] + ax, at[i][1] + ay), (at[j][0] - bx, at[j][1] - by), at[j]]
            codes += [Shape.CURVE4] * 3
        patch = PathPatch(Shape(path, codes), facecolor=fill, edgecolor=edge, linewidth=width * 0.72, zorder=z, alpha=alpha, capstyle="round", joinstyle="round")
        self.ax.add_patch(patch)
        if clip is not None:
            patch.set_clip_path(clip)
        return patch

    def arrow_head(self, x, y, angle, size, color, z=5):
        c, s = math.cos(angle), math.sin(angle)
        self.shape([(x, y), (x - size * c + size * 0.3 * s, y - size * s - size * 0.3 * c), (x - size * c - size * 0.3 * s, y - size * s + size * 0.3 * c)], color, z=z)

    def measure(self, x1, y1, x2, y2, label, size=28, color=BURGUNDY, aside=0, along=0.5, back=IVORY):
        """A dimension line with a head at both ends and its number in the middle."""
        self.line([x1, x2], [y1, y2], color, 2, z=5)
        a = math.atan2(y2 - y1, x2 - x1)
        self.arrow_head(x2, y2, a, 18, color)
        self.arrow_head(x1, y1, a + math.pi, 18, color)
        x, y = x1 + (x2 - x1) * along, y1 + (y2 - y1) * along
        x, y = x - math.sin(a) * aside, y + math.cos(a) * aside
        turn = -math.degrees(a)
        turn = turn + 180 if turn < -90.5 else turn - 180 if turn > 90.5 else turn
        self.ax.text(x, y, label, color=color, fontproperties=self.font(size, bold=True), ha="center", va="center", rotation=turn, rotation_mode="anchor", zorder=6,
                     bbox=dict(facecolor=back, edgecolor="none", pad=3) if not aside else None)

    def save(self, path):
        path.parent.mkdir(parents=True, exist_ok=True)
        self.fig.savefig(path, dpi=100, facecolor=IVORY)
        plt.close(self.fig)
        squeeze(path)


def squeeze(path):
    """The same picture with a palette of 256 colours, when that keeps it below what the page should load."""
    picture = Image.open(path).convert("RGB")
    picture.quantize(256, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE).save(path, optimize=True)
    print(f"{path.name}  {picture.width} x {picture.height}  {path.stat().st_size / 1024:.0f} KB")


# ---------------------------------------------------------------- 1. his body and the camera

def hero(s, x0, ground, k):
    """An upright man in a robe and a mantle, seen from his right side. Only the outline, to give the scale."""
    def at(points):
        return [(x0 + p[0] * k, ground - p[1] * k, *p[2:]) for p in points]
    robe = at([(0.045, 1.455), (0.088, 1.40), (0.118, 1.28), (0.118, 1.14), (0.112, 1.02), (0.128, 0.80), (0.145, 0.50), (0.158, 0.24), (0.165, 0.085, 1),
               (0.06, 0.065), (-0.06, 0.07), (-0.155, 0.095, 1), (-0.150, 0.30), (-0.140, 0.60), (-0.128, 0.90), (-0.100, 1.08), (-0.112, 1.24), (-0.122, 1.36), (-0.085, 1.45), (-0.03, 1.48)])
    foot = at([(0.02, 0.075, 1), (0.10, 0.072), (0.165, 0.045), (0.205, 0.018), (0.195, 0.0, 1), (-0.055, 0.0, 1), (-0.07, 0.03), (-0.055, 0.075, 1)])
    s.curve(foot, "#D9B48F", INK, 2.5, z=4)
    s.line([x0 - 0.06 * k, x0 + 0.20 * k], [ground - 2, ground - 2], INK, 5, z=4)
    body = s.curve(robe, "#EFE3C8", INK, 3, z=5)
    # Folds of the robe, from the belt to the hem.
    for a, b, c in [(0.075, 0.085, 0.118), (0.03, 0.035, 0.055), (-0.02, -0.02, -0.01)]:
        s.curve(at([(a, 0.98), (b, 0.60), (c, 0.13)]), edge="#B9A67E", width=2, z=5.1, closed=False)
    s.curve(at([(0.113, 1.035), (0.03, 1.02), (-0.108, 1.045)]), edge=GOLD, width=7, z=5.2, closed=False)
    # The mantle lies over the shoulder and falls down his back.
    s.curve(at([(0.03, 1.475), (0.070, 1.40), (0.060, 1.25), (0.022, 1.08), (-0.005, 0.86), (-0.020, 0.60), (-0.030, 0.36, 1), (-0.095, 0.33), (-0.168, 0.35, 1), (-0.163, 0.60),
                (-0.150, 0.88), (-0.128, 1.08), (-0.134, 1.24), (-0.140, 1.37), (-0.095, 1.465), (-0.03, 1.49)]), BURGUNDY, INK, 3, z=5.4)
    for a, b, c in [(-0.045, -0.075, -0.075), (-0.085, -0.115, -0.125)]:
        s.curve(at([(a, 1.38), (b, 0.95), (c, 0.40)]), edge="#93505C", width=2, z=5.5, closed=False)
    # The arm hangs at rest, the hand open.
    s.curve(at([(0.000, 1.42), (0.050, 1.36), (0.052, 1.20), (0.056, 1.06), (0.090, 0.90), (0.078, 0.845, 1), (0.018, 0.855, 1), (-0.012, 1.02), (-0.035, 1.18), (-0.040, 1.34)]), "#EFE3C8", INK, 2.5, z=5.6)
    s.curve(at([(0.032, 0.862, 1), (0.036, 0.80), (0.048, 0.735), (0.068, 0.725), (0.078, 0.775), (0.075, 0.858, 1)]), "#D9B48F", INK, 2.5, z=5.55)
    # Neck, face, beard and hair. He looks at the horizon.
    s.curve(at([(-0.045, 1.50, 1), (-0.04, 1.58), (0.03, 1.58), (0.055, 1.50), (0.055, 1.455, 1), (-0.03, 1.455, 1)]), "#D9B48F", INK, 2, z=5.7)
    s.curve(at([(0.0, 1.735), (0.055, 1.722), (0.083, 1.685), (0.086, 1.655), (0.093, 1.640), (0.112, 1.607), (0.107, 1.598), (0.094, 1.594), (0.098, 1.580), (0.095, 1.565), (0.090, 1.52),
                (0.030, 1.52), (-0.03, 1.60)]), "#D9B48F", INK, 2.5, z=5.8)
    s.curve(at([(0.094, 1.583, 1), (0.100, 1.565), (0.104, 1.530), (0.092, 1.490), (0.068, 1.462), (0.045, 1.480), (0.022, 1.530), (0.012, 1.590, 1), (0.030, 1.575), (0.060, 1.572)]), "#4A352A", INK, 2, z=5.9)
    s.curve(at([(0.079, 1.690, 1), (0.066, 1.738), (0.018, 1.766), (-0.045, 1.757), (-0.090, 1.715), (-0.104, 1.650), (-0.112, 1.570), (-0.128, 1.490), (-0.122, 1.425), (-0.070, 1.408), (-0.020, 1.430),
                (0.000, 1.500), (0.008, 1.580), (0.024, 1.640), (0.052, 1.672)]), "#5B4032", INK, 2.5, z=6)
    s.curve(at([(0.040, 1.725), (-0.030, 1.700), (-0.062, 1.60), (-0.075, 1.46)]), edge="#80604D", width=2, z=6.1, closed=False)
    s.curve(at([(0.010, 1.690), (-0.025, 1.62), (-0.032, 1.47)]), edge="#80604D", width=2, z=6.1, closed=False)
    s.line([x0 + 0.068 * k, x0 + 0.084 * k], [ground - 1.648 * k, ground - 1.646 * k], INK, 3, z=6.2)
    return body


def plate_camera(game, out):
    s = Sheet(2000, 1500, "O corpo dele e a câmera", "Vista de lado, com as medidas do jogo de hoje. A silhueta serve só para dar a escala.")
    k, x0, ground = 278, 985, 1262
    cos, sin = math.cos(game.pitch), math.sin(game.pitch)
    pivot = (x0, ground - game.pivot * k)
    eye = (x0 - game.arm * cos * k, pivot[1] - game.arm * sin * k)
    eye_high, eye_back = game.pivot + game.arm * sin, game.arm * cos
    # What the camera sees: the lens up and down around its axis, which goes through his head.
    right, half, tilt = 1395, math.radians(game.lens / 2), game.pitch
    up, low = tilt - half, tilt + half
    top_at, floor_x = eye[1] + math.tan(up) * (right - eye[0]), eye[0] + (ground - eye[1]) / math.tan(low)
    s.shape([eye, (right, top_at), (right, ground), (floor_x, ground)], WATER, alpha=0.17, z=1)
    s.line([eye[0], right], [eye[1], top_at], DEEP, 2, z=2)
    s.line([eye[0], floor_x], [eye[1], ground], DEEP, 2, z=2)
    # Ground.
    s.line([90, right], [ground, ground], INK, 3, z=4)
    for i in range(47):
        x = 108 + i * 28
        s.line([x, x - 16], [ground + 5, ground + 21], STONE, 2, z=1)
    # Where the player can take the eye.
    a0, a1 = math.degrees(game.lowest), math.degrees(game.highest)
    s.ax.add_patch(Arc(pivot, 2 * game.arm * k, 2 * game.arm * k, theta1=180 + a0, theta2=180 + a1, color=GOLD, lw=2.2, linestyle=(0, (7, 5)), zorder=2))
    ends = [(x0 - math.cos(a) * game.arm * k, pivot[1] - math.sin(a) * game.arm * k) for a in (game.lowest, game.highest)]
    for p in ends:
        s.dot(*p, 9, GOLD)
    s.text(ends[1][0] + 24, ends[1][1] + 8, f"o mais alto: {br(a1, 1)}°", 27, INK)
    s.text(ends[0][0] + 26, ends[0][1] + 40, f"o mais baixo: {br(a0, 1)}°", 27, INK)
    # The volume of his body.
    r, tall = game.radius * k, game.height * k
    capsule = FancyBboxPatch((x0 - r + r, ground - tall + r), 0.001, tall - 2 * r, boxstyle=f"round,pad={r}", facecolor=GOLD, alpha=0.13, edgecolor="none", zorder=3)
    s.ax.add_patch(capsule)
    s.ax.add_patch(FancyBboxPatch((x0, ground - tall + r), 0.001, tall - 2 * r, boxstyle=f"round,pad={r}", facecolor="none", edgecolor=GOLD, lw=2.4, linestyle=(0, (6, 4)), zorder=6.5))
    hero(s, x0, ground, k)
    # The arm, the axis and the camera at its end.
    s.line([eye[0], pivot[0]], [eye[1], pivot[1]], BURGUNDY, 3, z=7)
    s.dot(*pivot, 11, BURGUNDY, z=8)
    s.ax.add_patch(Circle(eye, game.probe * k, facecolor="none", edgecolor=DEEP, lw=1.8, linestyle=(0, (4, 3)), zorder=6))
    c, n = (math.cos(tilt), math.sin(tilt)), (-math.sin(tilt), math.cos(tilt))
    def cam(a, b):
        return eye[0] + a * c[0] + b * n[0], eye[1] + a * c[1] + b * n[1]
    s.shape([cam(-46, -20), cam(-8, -20), cam(-8, 20), cam(-46, 20)], INK, z=8)
    s.shape([cam(-10, -8), cam(8, -19), cam(8, 19), cam(-10, 8)], INK, z=8)
    # Angles at the eye.
    s.line([eye[0] + 20, eye[0] + 360], [eye[1], eye[1]], SOFT, 1.8, dash=(6, 4), z=3)
    s.ax.add_patch(Arc(eye, 560, 560, theta1=0, theta2=math.degrees(tilt), color=BURGUNDY, lw=1.9, zorder=5))
    s.text(eye[0] + 292, eye[1] + 48, f"{br(math.degrees(tilt), 0)}°", 30, BURGUNDY, bold=True)
    s.ax.add_patch(Arc(eye, 300, 300, theta1=math.degrees(up), theta2=math.degrees(low), color=DEEP, lw=1.9, zorder=5))
    s.text(eye[0] + 236, eye[1] + 190, f"campo de visão {br(game.lens, 0)}°", 28, INK, bold=True)
    # Dimensions.
    mid = 0.68
    ax, ay = eye[0] + (pivot[0] - eye[0]) * mid, eye[1] + (pivot[1] - eye[1]) * mid
    s.ax.text(ax + 8, ay - 28, f"braço {br(game.arm)} m", color=BURGUNDY, fontproperties=s.font(30, bold=True), ha="center", va="center", rotation=-math.degrees(tilt), rotation_mode="anchor", zorder=7)
    s.line([eye[0], eye[0]], [eye[1] + 50, ground + 78], HAIR, 2, z=1.5)
    s.line([x0, x0], [ground + 6, ground + 78], HAIR, 2, z=1.5)
    s.measure(eye[0], ground + 62, x0, ground + 62, f"{br(eye_back)} m atrás dele", 28)
    s.line([eye[0] - 60, 176], [eye[1], eye[1]], HAIR, 2, z=1.5)
    s.measure(190, ground, 190, eye[1], f"olho a {br(eye_high)} m do chão", 28)
    s.line([x0 + 14, x0 + 168], [pivot[1], pivot[1]], SOFT, 1.6, z=6.6)
    s.measure(x0 + 150, ground, x0 + 150, pivot[1], f"{br(game.pivot)} m", 28, back=SEEN)
    s.line([x0 + 20, x0 + 248], [ground - tall, ground - tall], SOFT, 1.6, z=2.5)
    s.measure(x0 + 230, ground, x0 + 230, ground - tall, f"{br(game.height)} m", 28, back=SEEN)
    s.line([x0 + r, x0 + r], [ground + 6, ground + 78], HAIR, 2, z=1.5)
    s.measure(x0 + r, ground + 62, x0, ground + 62, "", 28)
    s.text(x0 + r + 16, ground + 72, f"raio {br(game.radius)} m", 28, BURGUNDY, bold=True)
    # The highest step that he takes without a jump.
    st = game.step * k
    s.box(x0 + 300, ground - st, right - x0 - 300, st, STONE, z=3)
    s.line([x0 + 300, x0 + 300, right], [ground, ground - st, ground - st], INK, 3, z=4)
    s.text(x0 + 312, ground - st - 48, "degrau", 27, INK)
    s.text(x0 + 312, ground - st - 14, f"{br(game.step)} m", 28, BURGUNDY, bold=True)
    s.ax.annotate("", (pivot[0] - 6, pivot[1] - 14), (x0 - 150, pivot[1] - 372), arrowprops=dict(arrowstyle="-", color=SOFT, lw=1.4), zorder=8)
    s.text(x0 - 330, pivot[1] - 424, "a câmera gira em", 27, INK)
    s.text(x0 - 330, pivot[1] - 388, "volta da cabeça dele", 27, INK)
    # The same numbers in the words of the engine.
    x, y = 1470, 262
    s.text(x, y, "No Unreal", 40, BURGUNDY, serif=True, bold=True)
    y = s.block(x, y + 40, "Os valores que a planta pede, em centímetros e graus.", 450, 27, SOFT) + 18
    wide = math.degrees(2 * math.atan(math.tan(half) * 16 / 9))
    rows = [("Raio da cápsula", f"{br(game.radius * 100, 0)} cm"), ("Meia altura da cápsula", f"{br(game.height * 50, 0)} cm"), ("MaxStepHeight", f"{br(game.step * 100, 0)} cm"),
            ("Pivô, acima do centro", f"{br((game.pivot - game.height / 2) * 100, 0)} cm"), ("TargetArmLength", f"{br(game.arm * 100, 0)} cm"), ("com a tela em pé", f"{br(game.arm_tall * 100, 0)} cm"),
            ("a mais, quando ele corre", f"até {br(game.back * 100, 0)} cm"), ("ProbeSize", f"{br(game.probe * 100, 0)} cm"), ("Pitch em repouso", f"{br(-math.degrees(tilt), 0)}°"),
            ("Campo horizontal, 16:9", f"{br(wide, 1)}°"), ("Campo vertical, em pé", f"{br(game.lens_tall, 0)}°")]
    for name, value in rows:
        s.line([x, 1920], [y, y], HAIR, 2)
        s.text(x, y + 46, name, 27, INK)
        s.text(1920, y + 46, value, 28, BURGUNDY, bold=True, ha="right")
        y += 68
    s.line([x, 1920], [y, y], HAIR, 2)
    s.block(x, y + 44, "Sem espaço atrás dele, a câmera primeiro desce, depois vai um pouco para o lado. O tronco dele fica sempre ereto.", 450, 26, SOFT)
    s.save(out)


# ---------------------------------------------------------------- 2. from standing to running

def plate_pace(game, out):
    s = Sheet(2000, 1640, "Sair, andar, correr e parar", "A velocidade dele, em metros por segundo. Calculada com as forças do jogo, em chão plano.")
    x0, y0, w, h, span, most = 170, 800, 1700, 480, 11.0, 5.0
    def px(t):
        return x0 + t / span * w
    def py(v):
        return y0 - v / most * h
    # One walk: four fifths of the stick, all of it, the run button, and then nothing.
    plan = [(0.6, game.calm, False), (3.4, game.walk, False), (5.6, game.run, True), (8.8, 0.0, False)]
    t, v, times, speeds = 0.0, 0.0, [0.0], [0.0]
    while t < span:
        goal, runs = next(((g, r) for at, g, r in reversed(plan) if t >= at - 1e-9), (0.0, False))
        v = game.pace(v, goal, runs, game.tick)
        t += game.tick
        times.append(t)
        speeds.append(v)
    for g in range(6):
        s.line([x0, x0 + w], [py(g), py(g)], HAIR if g else INK, 2 if g else 2.5, z=1)
        s.text(x0 - 22, py(g) + 9, str(g), 27, SOFT, ha="right")
    s.text(x0 - 22, py(5) - 26, "m/s", 27, SOFT, ha="right")
    for sec in range(0, 12):
        s.text(px(sec), y0 + 40, f"{sec} s" if sec == 11 else str(sec), 27, SOFT, ha="center")
    s.shape([(px(a), py(b)) for a, b in zip(times, speeds)] + [(px(span), py(0)), (px(0), py(0))], BURGUNDY, alpha=0.08, z=1)
    s.line([px(a) for a in times], [py(b) for b in speeds], BURGUNDY, 5, z=4)
    notes = [(0.6, "analógico a 80%"), (3.4, "analógico todo"), (5.6, "botão de correr"), (8.8, "solta o analógico")]
    for at, label in notes:
        v = speeds[min(range(len(times)), key=lambda i: abs(times[i] - at))]
        s.line([px(at), px(at)], [py(0), py(5) - 34], GOLD, 1.8, z=2)
        s.dot(px(at), py(v), 9, GOLD, z=6)
        s.text(px(at) + 12, py(5) - 16, label, 27, INK)
    for at, v, name in [(1.15, game.calm, "caminhada calma"), (3.95, game.walk, "passo ligeiro"), (6.95, game.run, "corrida")]:
        y = py(v) - 56 if v < 4 else py(v) + 46
        s.text(px(at), y, f"{br(v, 2 if v < 1.5 else 1)} m/s", 32, INK, bold=True)
        s.text(px(at), y + 36, name, 27, SOFT)
    # The starts and the stops, side by side.
    colours = [(game.run, BURGUNDY, "corrida"), (game.walk, GOLD, "passo ligeiro"), (game.calm, DEEP, "calma")]
    for left, title, starts in [(170, "Arrancar, de parado", True), (1090, "Parar, ao soltar o analógico", False)]:
        wide, high, base, room = 480, 340, 1370, 1.5
        def qx(t):
            return left + t / room * wide
        def qy(v):
            return base - v / most * high
        s.text(left - 60, 942, title, 36, BURGUNDY, serif=True, bold=True)
        for g in range(6):
            s.line([left, left + wide], [qy(g), qy(g)], HAIR if g else INK, 2 if g else 2.5, z=1)
            s.text(left - 18, qy(g) + 9, str(g), 26, SOFT, ha="right")
        for m in (0, 0.5, 1.0, 1.5):
            s.text(qx(m), base + 38, br(m, 1) + (" s" if m == 1.5 else ""), 26, SOFT, ha="center")
        for i, (speed, colour, name) in enumerate(colours):
            times, speeds, way = game.reach(0 if starts else speed, speed if starts else 0, speed == game.run)
            s.line([qx(a) for a in times], [qy(b) for b in speeds], colour, 5, z=4)
            s.dot(qx(times[-1]), qy(speeds[-1]), 9, colour, z=6 - i * 0.1)
            y = 1066 + i * 98
            s.line([left + wide + 34, left + wide + 74], [y - 9, y - 9], colour, 6)
            s.text(left + wide + 90, y, f"{name}, {br(speed, 2 if speed < 1.5 else 1)} m/s", 27, INK)
            s.text(left + wide + 90, y + 38, f"{br(times[-1])} s · {br(way)} m", 29, INK, bold=True)
    s.block(110, 1476, f"O empurrão é de {br(game.start, 1)} m/s² andando e {br(game.sprint, 1)} correndo, e enfraquece com a velocidade, nunca abaixo de {br(game.least, 1)}. "
            f"O freio é de {br(game.brake, 1)} m/s². Andando, ele usa só {br(game.calm_brake * 100, 0)}% dessa força, para parar com calma.", 1780, 27, SOFT)
    s.save(out)


# ---------------------------------------------------------------- 3. the six gestures

def plate_gestures(game, out):
    s = Sheet(2000, 1760, "Os seis gestos, segundo a segundo", "Quanto o gesto leva para chegar, quanto fica e quanto leva para voltar. Ao lado, o que a rua faz.")
    g = game.gestures
    x0, k = 420, 118
    rows = [
        ("Orar", "até 7 m", g["pray"], "até ele fazer outra coisa", [(game.quiet, "a rua se aquieta, um a cada 0,24 s"), (game.verse, "o versículo aparece")],
         "Quem está perto para e se aquieta. São 5 a 12 testemunhas, conforme a qualidade da imagem."),
        ("Abençoar", "até 4,4 m", g["bless"], None, [(game.blessed, "a pessoa responde")],
         "A pessoa mais próxima inclina a cabeça e responde. Ela passa a se lembrar dele."),
        ("Sentar-se", "no chão, no lugar", g["sit"], "até ele se levantar", [],
         "A rua segue como está. Sentado, ele ainda ora, abençoa, ensina e chama."),
        ("Ensinar", "de 9 a 26 m", g["teach"], "até o último versículo", [(game.invites, "chama gente, um a cada 1,7 a 2,2 s"), (game.lesson, "o primeiro versículo")],
         "Forma-se meia roda de até 6, 9, 12 ou 16 ouvintes. A primeira fila se senta."),
        ("Repartir o pão", "até 9 m", g["breakBread"], "até todos receberem", [(game.breaks, "parte o pão"), (game.gives, "entrega, 0,6 s cada")],
         "Vêm até 4 pessoas, os cansados primeiro. Gasta um pão da bolsa."),
        ("Chamar", "até 6,5 m", g["call"], None, [(game.called, "a pessoa responde")],
         "Quem está à frente vem junto. Até 3 o acompanham, por até 95 s e 75 m."),
    ]
    y = 262
    for i, (colour, name) in enumerate([(GOLD, "entra"), (BURGUNDY, "fica"), (DEEP, "sai")]):
        s.box(x0 + i * 170, y - 24, 34, 26, colour, round_by=5)
        s.text(x0 + i * 170 + 46, y, name, 28)
    s.dot(x0 + 540, y - 10, 11, INK)
    s.text(x0 + 562, y, "o que acontece na hora", 28)
    # One scale of seconds for all six.
    top, high = 330, 202
    for sec in range(0, 6):
        x = x0 + sec * k
        s.line([x, x], [top, top + high * 6 - 20], HAIR, 2, z=1)
        s.text(x, top - 14, f"{sec} s" if sec == 0 else str(sec), 26, SOFT, ha="center")
    s.text(x0 + 5 * k + 40, top - 14, "segundos desde o começo do gesto", 26, SOFT)
    for i, (name, reach, (into, held, out_), until, marks, street) in enumerate(rows):
        y = top + i * high
        if i:
            s.line([80, 1920], [y, y], HAIR, 2, z=1)
        s.text(80, y + 66, name, 38, BURGUNDY, serif=True, bold=True)
        s.text(80, y + 106, reach, 27, SOFT)
        b, tall = y + 34, 46
        def bar(a, z, colour, label):
            s.box(x0 + a * k + 1.5, b, (z - a) * k - 3, tall, colour, round_by=6, z=3)
            if s.width(label, 26, bold=True) < (z - a) * k - 14:
                s.text(x0 + (a + z) / 2 * k, b + 32, label, 26, WHITE, bold=True, ha="center")
        bar(0, into, GOLD, f"{seconds(into)} s")
        if held is None:
            # Nobody knows how long: the bar is cut and goes on.
            cut, end = 5.55, 6.55
            bar(into, cut, BURGUNDY, until)
            for d in (0, 16):
                x = x0 + cut * k + 16 + d
                s.line([x - 7, x + 7], [b + tall + 6, b - 6], BURGUNDY, 3, z=4)
            bar(cut + 0.42, cut + 0.42 + out_, DEEP, f"{seconds(out_)} s")
        else:
            bar(into, into + held, BURGUNDY, f"{seconds(held)} s")
            bar(into + held, into + held + out_, DEEP, f"{seconds(out_)} s")
        # The first of two hangs lower, and its line passes beside the words of the second.
        for j, (at, label) in enumerate(marks):
            x, drop = x0 + at * k, 34 + 38 * (len(marks) - 1 - j)
            s.line([x, x], [b + tall, b + tall + drop], INK, 2, z=4)
            s.dot(x, b + tall + drop, 9, INK)
            s.text(x + 18, b + tall + drop + 9, f"{seconds(round(at, 2) if at == game.called else round(at, 1))} s: {label}", 26, INK, back=True, z=3)
        s.block(1330, y + 56, street, 590, 27, INK)
    y = top + high * 6 + 14
    s.line([80, 1920], [y - 14, y - 14], HAIR, 2, z=1)
    s.block(80, y + 30, "Se a pessoa não está à frente, ele se vira antes, por até 1,3 s. O analógico interrompe qualquer gesto, e o braço sempre volta pelo caminho da saída. "
            "No jogo de hoje, Sentar-se está fora da escolha até a túnica cobrir as pernas de quem se senta.", 1840, 27, SOFT)
    s.save(out)


def seconds(value):
    return br(value, 2 if round(value * 10, 6) % 1 else 1)


# ---------------------------------------------------------------- 4. the missions

HOURS = {"morning": "manhã", "sunset": "entardecer", "night": "noite"}


def capital(words):
    return words[:1].upper() + words[1:]


def sky(s, x, y, period):
    """A small sun, a sun at the horizon or a moon."""
    if period == "night":
        s.dot(x, y, 13, DEEP, ring=DEEP, width=1)
        s.dot(x + 6, y - 5, 11, IVORY, ring=IVORY, width=1, z=6.1)
        return
    if period == "morning":
        s.dot(x, y, 8, GOLD, ring=GOLD, width=1)
        for i in range(8):
            a = i * math.pi / 4
            s.line([x + 12 * math.cos(a), x + 16 * math.cos(a)], [y + 12 * math.sin(a), y + 16 * math.sin(a)], GOLD, 3, z=5)
        return
    s.ax.add_patch(matplotlib.patches.Wedge((x, y + 7), 11, 180, 360, facecolor=BURGUNDY, zorder=5))
    s.line([x - 18, x + 18], [y + 9, y + 9], BURGUNDY, 3, z=5)
    for a in (-150, -90, -30):
        a = math.radians(a)
        s.line([x + 15 * math.cos(a), x + 19 * math.cos(a)], [y + 7 + 15 * math.sin(a), y + 7 + 19 * math.sin(a)], BURGUNDY, 3, z=5)


def plate_missions(game, out):
    def dash(ref):
        return ref.replace("-", "–")
    rows = [(game.first["titulo"], dash(game.first["ref_pt"]), None, capital(game.first["lugar"]), len(game.first["missoes"]))]
    for m in game.missions:
        hours = [m["hora"]]
        for step in m["passos"]:
            if step.get("hora") and step["hora"] != hours[-1]:
                hours.append(step["hora"])
        rows.append((m["titulo"], dash(m["ref"]), hours, m["lugar"], len(m["passos"])))
    rows.append((game.temple["titulo"], dash(game.temple["ref_pt"]), "temple", "Jerusalém, pátio do Templo", len(game.temple["missoes"])))
    middle = sum(r[4] for r in rows[1:-1])
    s = Sheet(2000, 1980, "As dezoito missões", f"{sum(r[4] for r in rows)} passos ao todo: {rows[0][4]} na primeira jornada, {middle} nas dezesseis de Marcos que já estão em tabela e {rows[-1][4]} no Templo.", places=True)
    cols = dict(n=128, title=170, ref=708, hour=920, place=1350, steps=1744)
    y = 262
    for key, label in [("title", "Missão"), ("ref", "Passagem"), ("hour", "Hora do dia"), ("place", "Lugar"), ("steps", "Passos")]:
        s.text(cols[key], y, label, 27, SOFT)
    y += 18
    high = 82
    for i, (title, ref, hours, place, steps) in enumerate(rows):
        s.line([80, 1920], [y, y], HAIR if i not in (0, 1, len(rows) - 1) else STONE, 2, z=1)
        b = y + 52
        mine = 0 < i < len(rows) - 1
        s.box(80, y + 14, 8, high - 26, BURGUNDY if mine else GOLD, z=3)
        s.text(cols["n"] + 14, b, str(i + 1), 30, SOFT, ha="right")
        s.text(cols["title"], b, title, 31, INK, serif=True, bold=True)
        s.text(cols["ref"], b, ref, 28)
        if hours is None:
            sky(s, cols["hour"] + 18, b - 10, "morning")
            s.text(cols["hour"] + 48, b, "de dia, sem hora fixa", 27)
        elif hours == "temple":
            s.text(cols["hour"] + 48, b, "luz própria do pátio", 27)
        else:
            for j, hour in enumerate(hours):
                sky(s, cols["hour"] + 18 + j * 41, b - 10, hour)
            x, words = cols["hour"] + 48 + (len(hours) - 1) * 41, [HOURS[h] for h in hours]
            s.text(x, b, " e ".join(words) if len(words) < 3 else f"{'da' if hours[0] != 'sunset' else 'do'} {words[0]} à {words[-1]}", 27)
        lines = s.even(place, cols["steps"] - cols["place"] - 14, 27)
        for j, line in enumerate(lines):
            s.text(cols["place"], b + (j - (len(lines) - 1) / 2) * 33 - 4 * (len(lines) - 1), line, 27)
        s.box(cols["steps"], b - 20, steps * 12, 20, BURGUNDY if mine else GOLD, round_by=3, z=3)
        s.text(cols["steps"] + steps * 12 + 12, b, str(steps), 28, INK, bold=True)
        y += high
    s.line([80, 1920], [y, y], HAIR, 2, z=1)
    s.box(80, y + 24, 34, 20, BURGUNDY, round_by=3)
    s.text(126, y + 43, "já em tabela para o Unreal", 27)
    s.box(560, y + 24, 34, 20, GOLD, round_by=3)
    s.text(606, y + 43, "ainda em código e em arquivo próprio", 27)
    s.text(1920, y + 43, "Os títulos são narrativa do jogo.", 27, SOFT, ha="right")
    s.save(out)


# ---------------------------------------------------------------- 5. the stages

# 00-planta.md, section 7. The last two values are what can be played at the end, and what has to be true.
STAGES = [
    ("0", "O chão firme", "A vila de hoje, com paredes, muros e bancas que seguram.", "As 23 tabelas entram inteiras. Ele sobe um degrau de 26 cm e não sobe um de 27."),
    ("1", "Uma rua de Cafarnaum", "Andar, correr, parar, virar e pular na Rua do lago, entre dez pessoas.", "Velocidades, pés e câmera dentro dos números, e um filme de 20 segundos aprovado pela direção do projeto."),
    ("1b", "A mesma rua num iPhone", "O mesmo passeio, no aparelho.", "Quadros por segundo, memória e calor medidos em 10 minutos e anotados."),
    ("2", "Coisas que se pegam e quebram", "A feira: pegar um pão, chutar um cesto, arremessar uma pedra, quebrar um jarro.", "Em 3.600 arremessos, nada atravessa o chão. O jarro solto de 60 cm fica inteiro; de 65 cm, quebra."),
    ("3", "Os seis gestos", "Ensinar na feira, abençoar, repartir o pão, andar com quem ele chamou.", "Os tempos do jogo, com um quadro de folga. Corpo ereto nos seis. Todo versículo aparece."),
    ("4", "O dia e a vila cheia", "Um dia inteiro em Cafarnaum, da madrugada à noite, com chuva.", "O dia dura 28,5 minutos. Há 100 pessoas ativas, e nenhuma aparece nem some à vista."),
    ("5", "O lago", "Entrar na água, nadar, subir num barco, remar, içar a vela, atracar.", "O casco afunda 36,5 cm, com 2 de folga. Em 40 saídas da água, ninguém fica preso."),
    ("6", "Telas, salvar e a primeira missão", "O sábado na sinagoga, do começo ao fim, com sair no meio e voltar.", "Os dez passos terminam como no jogo. Voltar em qualquer um deles monta a mesma cena."),
    ("7", "As outras missões e as curas", "A primeira jornada e todas as missões do Evangelho de Marcos.", "17 missões jogadas à mão, cada uma com filme. 148 passos provados com sair e voltar."),
    ("8", "A região e as outras cidades", "Ir de Cafarnaum a Magdala a pé, a jumento ou de barco.", "Correndo a 4,6 m/s, nenhum quadro passa de 50 ms. O jumento anda a 1,8 e trota a 4,0 m/s."),
    ("9", "Abertura, Templo e acabamento", "O jogo de hoje, inteiro.", "A lista de critérios toda marcada, os créditos na tela e a aprovação da direção do projeto."),
]


def plate_stages(game, out):
    s = Sheet(2000, 2230, "As onze etapas da construção", "Uma etapa só começa quando a anterior foi aceita. É um plano: nenhuma foi cumprida ainda.")
    x, y, high = 142, 300, 160
    left, right = 640, 1270
    s.text(left, 252, "No fim, se joga", 27, SOFT)
    s.text(right, 252, "Passa quando", 27, SOFT)
    s.line([x, x], [y + 60, y + high * (len(STAGES) - 1) + 60], STONE, 5, z=2)
    for i, (number, name, play, proof) in enumerate(STAGES):
        b, key = y + i * high, number == "1"
        if key:
            s.box(80, b - 14, 1840, high - 6, SAND, GOLD, 3, round_by=14, z=1)
        elif i > 2:
            s.line([220, 1920], [b - 12, b - 12], HAIR, 2, z=1)
        s.dot(x, b + 60, 40, BURGUNDY if key else WHITE, ring=BURGUNDY if key else GOLD, width=5)
        s.text(x, b + 73, number, 36, WHITE if key else INK, bold=True, ha="center", z=7)
        lines = s.even(name, 370, 34, serif=True, bold=True)
        top = b + 60 - (len(lines) - 1) * 21 + (12 if not key else -4)
        for j, line in enumerate(lines):
            s.text(220, top + j * 42, line, 34, BURGUNDY, serif=True, bold=True)
        if key:
            s.text(220, top + len(lines) * 42 - 2, "decide se o projeto segue", 27, INK)
        for column, words, room in [(left, play, 570), (right, proof, 615)]:
            lines = s.even(words, room, 28)
            for j, line in enumerate(lines):
                s.text(column, b + 70 + (j - (len(lines) - 1) / 2) * 37, line, 28)
    s.text(80, 2230 - 128, "São sugestão da planta, ainda sem prova: os 50 ms da etapa 8 e as 40 saídas da água da etapa 5.", 26, SOFT)
    s.save(out)


# ---------------------------------------------------------------- 6. the systems

# 00-planta.md, section 2.3. For each letter: what the game gives, and what the engine does with it.
SYSTEMS = [
    ("O corpo dele", [
        ("A", "Corpo e chão", "velocidades, peso, degrau de 26 cm e 92.633 caixas de obstáculo", "Character Movement: anda, desliza na parede, sobe degrau, pula"),
        ("B", "Animação", "parado, andar e correr já gravados; faltam sair, frear e virar", "Motion Matching escolhe a pose de cada instante"),
        ("C", "Pés, mãos e postura", "os limites que o mantêm ereto, andando e correndo", "Control Rig: pé no chão, mão no alvo e, por último, a postura"),
        ("D", "Contato", "só conta esbarrão acima de 0,32 m/s; a pessoa cede um passo", "Physics Control nos braços e ombros dos moradores, nunca no tronco dele"),
        ("E", "Roupa", "parado, andar e correr já trazem o pano gravado, em 543 ossos", "Chaos Cloth no PC, com túnica por dentro e manto por fora"),
        ("F", "Cabelo", "mechas com recorte e 10 juntas", "um nó Rigid Body move as juntas"),
        ("G", "Gestos", "seis clipes, os tempos e a regra de quem pode vir", "montagem por gesto, mão levada ao alvo, lugares da roda")]),
    ("As coisas", [
        ("H", "Objetos soltos", "6.584 objetos com massa, atrito e quique; até 5 kg na mão", "corpos rígidos do Chaos"),
        ("I", "Coisas que quebram", "só o barro: jarro a 3,5 m/s, ânfora a 1,9", "Geometry Collection, com interior nos pedaços")]),
    ("O lago", [
        ("J", "Água", "uma só onda para a imagem, o barco e o nadador; o fundo do lago", "plugin Water, ainda experimental, com reserva própria"),
        ("K", "Barcos", "casco de 8,3 por 2,3 m, que afunda 36,5 cm; 19 lugares", "corpo rígido com quatro flutuadores; remo e vela são forças")]),
    ("Animais e gente", [
        ("L", "Jumento e galinha", "passo a 1,8 e trote a 4,0 m/s; montar leva 2,16 s", "Character Movement próprio; quem monta segue a sela"),
        ("M", "Gente da rua", "17.261 moradores com rota, ofício e horário", "State Tree e Smart Objects; até 240 pessoas ativas")]),
    ("O olhar", [
        ("N", "Câmera", "braço de 2,55 m; sem espaço, primeiro desce, depois vai de lado", "braço de mola com varredura; a regra do desvio é nossa")]),
    ("A vila e o céu", [
        ("O", "Portas", "2.599 folhas, abertas ou fechadas; 90° em 0,69 s", "folha que gira por tempo e passagem para os moradores"),
        ("P", "Sol, vento e chuva", "dia de 28,5 minutos e cinco tempos", "Sky Atmosphere, nuvens e Niagara"),
        ("Q", "Som", "os sons do jogo; até 8 vozes na vila", "MetaSounds, com distância e prioridade"),
        ("R", "Plantas e chão", "árvores já colocadas; capim até 24 m", "cópias em lote; PCG e vento no capim")]),
    ("A história", [
        ("S", "Missões, textos, salvar e telas", "148 passos, 276 falas e 154 versículos em tabela", "código nosso em C++, SaveGame e Common UI")]),
]


def plate_systems(game, out):
    count = sum(len(items) for _, items in SYSTEMS)
    s = Sheet(2000, 2780, f"Os {count} sistemas, de A a S", "Se a coisa tem corpo, quem a move é o motor. Se é uma decisão, um texto ou um número, vem do jogo.")
    y, high, gap = 350, 98, 62
    mid, wide = 1000, 390
    s.text(mid - wide / 2 - 44, 284, "Vem do jogo", 38, GOLD_INK, serif=True, bold=True, ha="right")
    s.text(mid + wide / 2 + 44, 284, "O motor do Unreal faz", 38, BURGUNDY, serif=True, bold=True)
    for group, items in SYSTEMS:
        end = y + len(items) * high
        s.text(84, y - 14, group, 27, SOFT)
        s.box(80, y, 1840, end - y - 6, SAND, round_by=12, z=1)
        for letter, name, gives, does in items:
            c = y + high / 2 - 3
            if letter != items[0][0]:
                s.line([100, mid - wide / 2 - 20], [y - 3, y - 3], HAIR, 2, z=2)
                s.line([mid + wide / 2 + 20, 1900], [y - 3, y - 3], HAIR, 2, z=2)
            s.box(mid - wide / 2, y + 7, wide, high - 20, WHITE, STONE, 2, round_by=10, z=3)
            s.dot(mid - wide / 2 + 38, c, 25, BURGUNDY, ring=BURGUNDY, width=1)
            s.text(mid - wide / 2 + 38, c + 10, letter, 29, WHITE, bold=True, ha="center", z=7)
            lines = s.even(name, wide - 96, 29, serif=True, bold=True)
            for j, line in enumerate(lines):
                s.text(mid - wide / 2 + 78, c + 10 + (j - (len(lines) - 1) / 2) * 33, line, 29, INK, serif=True, bold=True)
            # The game gives, the engine moves: both arrows go to the right.
            for x, colour in [(mid - wide / 2 - 30, GOLD), (mid + wide / 2 + 6, BURGUNDY)]:
                s.line([x, x + 16], [c, c], colour, 4, z=4)
                s.arrow_head(x + 26, c, 0, 17, colour)
            for x, words, ha in [(mid - wide / 2 - 46, gives, "right"), (mid + wide / 2 + 46, does, "left")]:
                lines = s.even(words, 650, 27)
                for j, line in enumerate(lines):
                    s.text(x, c + 9 + (j - (len(lines) - 1) / 2) * 34, line, 27, ha=ha)
            y += high
        y = end + gap
    s.save(out)


GOLD_INK = "#80600F"


# ---------------------------------------------------------------- 7. the diagrams of the documents

DIAGRAMS = [
    ("heroi-estados", "Do chão ao pulo e à água", "O que o corpo dele faz enquanto o jogador o conduz."),
    ("quem-move-o-corpo", "Quem move o corpo dele", "O jogador, quase sempre. Gesto, sela, barco, escada, banco e cama tomam o corpo por um tempo e sempre devolvem."),
    ("missao", "Uma missão, do convite ao fim", "Ela é oferecida, jogada e pode ser guardada no meio. Depois de vivida, deixa gente no mundo."),
    ("passo-de-missao", "Um passo de missão", "Quem chama quem, da primeira fala até salvar o progresso."),
    ("gesto", "Um gesto, do começo ao fim", "Ele se vira, entra, fica e sai. O analógico interrompe sempre pela saída."),
    ("ensinar", "Ensinar na rua", "Quem é convidado, quem se senta e quando a lição conta como dada."),
    ("dia-do-morador", "O dia de um morador", "Banca, compra, trabalho, conversa e a volta para casa pela porta."),
    ("salvar", "Salvar o jogo", "São dois lugares guardados. Um defeito nunca apaga o último que estava bom."),
    ("abrir-o-jogo", "Abrir um jogo salvo", "O que acontece quando o arquivo é mais novo ou está estragado."),
    ("maquina-das-missoes", "A máquina das missões do jogo de hoje", "Os estados do código em Swift, com os nomes que ele usa."),
]

PAGE = """<!doctype html><html lang="pt-BR"><meta charset="utf-8"><style>
*{{box-sizing:border-box}}html,body{{margin:0;background:{ivory}}}
body{{width:1000px;padding:44px 40px 0;font-family:"Segoe UI",sans-serif;color:{ink}}}
h1{{font:700 33px/1.2 Georgia,serif;color:{burgundy};margin:0 0 8px}}
.line{{font-size:17px;line-height:1.4;color:{soft};margin:0 0 26px;max-width:900px}}
#d{{display:flex;justify-content:center}}#d svg{{display:block;max-width:none!important;height:auto;overflow:visible}}
#d foreignObject{{overflow:visible}}#d foreignObject div{{text-wrap:balance;white-space:normal!important}}
#d svg[aria-roledescription="sequence"]{{overflow:hidden}}
/* Only the words of an arrow cover what is behind them, not a whole box around them. */
#d .edgeLabel,#d .labelBkg,#d .edgeLabel rect{{background:none!important;background-color:transparent!important;fill:none!important}}
#d .edgeLabel p{{display:inline;background:none!important}}
#d .edgeLabel foreignObject div{{line-height:1.33!important}}
#d .messageText,#d .loopText,#d .loopText tspan{{paint-order:stroke;stroke:{ivory}!important;stroke-width:7px!important;stroke-linejoin:round}}
footer{{border-top:1px solid {gold};margin-top:30px;padding:14px 0 24px;font-size:13.5px;color:{soft}}}
</style><h1>{title}</h1><p class="line">{line}</p><div id="d"></div><footer>{foot}</footer>
<script src="mermaid.min.js"></script><script>
mermaid.initialize({{startOnLoad:false,theme:"base",securityLevel:"loose",
 themeVariables:{{fontFamily:"Segoe UI, sans-serif",fontSize:"17px",background:"{ivory}",primaryColor:"{sand}",primaryBorderColor:"{gold}",primaryTextColor:"{ink}",
  secondaryColor:"{white}",tertiaryColor:"{white}",lineColor:"{burgundy}",textColor:"{ink}",edgeLabelBackground:"{ivory}",labelBackgroundColor:"{ivory}",
  actorBkg:"{sand}",actorBorder:"{gold}",actorTextColor:"{ink}",actorLineColor:"{stone}",signalColor:"{burgundy}",signalTextColor:"{ink}",
  labelBoxBkgColor:"{sand}",labelBoxBorderColor:"{gold}",labelTextColor:"{ink}",loopTextColor:"{ink}",noteBkgColor:"{white}",noteBorderColor:"{stone}",noteTextColor:"{ink}",
  clusterBkg:"{white}",clusterBorder:"{stone}",compositeBackground:"{ivory}",compositeTitleBackground:"{sand}",compositeBorder:"{stone}",stateLabelColor:"{ink}",
  transitionColor:"{burgundy}",transitionLabelColor:"{ink}",specialStateColor:"{burgundy}"}},
 flowchart:{{useMaxWidth:false,htmlLabels:true,wrappingWidth:{wrapping},nodeSpacing:34,rankSpacing:44,curve:"{curve}"}},state:{{useMaxWidth:false,nodeSpacing:{gap},rankSpacing:{step}}},
 sequence:{{useMaxWidth:false,actorMargin:{margin},width:{actor},wrap:true,messageFontSize:17,actorFontSize:16,noteFontSize:16,messageMargin:30,boxMargin:8,mirrorActors:false}}}});

// Mermaid puts the words of an arrow in its middle, also where they cover other words or another arrow.
// Each one moves along its own arrow to where it covers least.
function settle(svg) {{
  const words = e => {{
    const r = document.createRange(); r.selectNodeContents(e);
    const all = [...r.getClientRects()].filter(q => q.width > 1);
    return all.length && {{l: Math.min(...all.map(q => q.left)) - 5, r: Math.max(...all.map(q => q.right)) + 5, t: Math.min(...all.map(q => q.top)) - 2, b: Math.max(...all.map(q => q.bottom)) + 2}};
  }};
  const scale = svg.getScreenCTM().a;
  // A box that was measured with one row more keeps its words in the middle.
  for (const f of svg.querySelectorAll(".node foreignObject")) {{
    const q = f.getBoundingClientRect(), w = words(f), off = w ? (q.top + q.bottom - w.t - w.b) / 2 : 0;
    if (Math.abs(off) > 5) f.setAttribute("y", f.y.baseVal.value + off / scale);
  }}
  const lines = new Map([...svg.querySelectorAll(".edgePaths path[data-id]")].map(path => {{
    const m = path.getScreenCTM(), long = path.getTotalLength(), at = [];
    for (let i = 0; i <= 160; i++) {{ const q = path.getPointAtLength(long * i / 160).matrixTransform(m); at.push([q.x, q.y]); }}
    return [path.dataset.id, at];
  }}));
  const nodes = [...svg.querySelectorAll(".node, .cluster-label")].map(n => n.getBoundingClientRect()).map(q => ({{l: q.left - 6, r: q.right + 6, t: q.top - 6, b: q.bottom + 6}}));
  const labels = [...svg.querySelectorAll(".edgeLabels .edgeLabel")].filter(e => e.tagName === "g").map(g => {{
    const id = g.querySelector("[data-id]")?.dataset.id, box = words(g);
    return box && lines.has(id) && {{g, id, box, x: 0, y: 0}};
  }}).filter(Boolean);
  const common = (a, b) => Math.max(0, Math.min(a.r, b.r) - Math.max(a.l, b.l)) * Math.max(0, Math.min(a.b, b.b) - Math.max(a.t, b.t));
  const moved = (l, x, y) => ({{l: l.box.l + x, r: l.box.r + x, t: l.box.t + y, b: l.box.b + y}});
  const returns = id => {{ const q = lines.get(id), a = q[0], b = q[q.length - 1]; let long = 0; for (let i = 1; i < q.length; i++) long += Math.hypot(q[i][0] - q[i - 1][0], q[i][1] - q[i - 1][1]); return Math.hypot(a[0] - b[0], a[1] - b[1]) < long * 0.45; }};
  for (let round = 0; round < 6; round++) for (const l of labels) {{
    const cx = (l.box.l + l.box.r) / 2, cy = (l.box.t + l.box.b) / 2, w = l.box.r - l.box.l, h = l.box.b - l.box.t;
    const loop = returns(l.id), places = [];
    let best = null;
    if (loop) {{
      // An arrow that comes back to its own box: the words go under it or beside it, never over it.
      const xs = lines.get(l.id).map(q => q[0]), ys = lines.get(l.id).map(q => q[1]);
      const [a, b, c, d] = [Math.min(...xs), Math.max(...xs), Math.min(...ys), Math.max(...ys)];
      places.push([(a + b) / 2, d + h / 2 + 1, 0], [b + w / 2 + 9, (c + d) / 2 + 8, 10], [a - w / 2 - 4, (c + d) / 2 + 8, 10]);
    }} else lines.get(l.id).forEach(([px, py], i) => {{
      if (i > 11 && i < 149) for (const side of [0, -0.1, 0.1, -0.2, 0.2, -0.3, 0.3, -0.42, 0.42]) places.push([px + side * w, py, Math.abs(side) * 40]);
    }});
    for (const [px, py, aside] of places) {{
      const x = px - cx, y = py - cy, q = moved(l, x, y);
      let cost = Math.hypot(x, y) * 0.5 + aside;
      if (!loop) lines.get(l.id).forEach(([ax, ay], n) => {{ if ((n < 14 || n > 142) && ax > q.l && ax < q.r && ay > q.t - 8 && ay < q.b + 8) cost += 8; }});
      for (const n of nodes) cost += 4 * common(q, n);
      for (const o of labels) if (o !== l) cost += 6 * common(q, moved(o, o.x, o.y));
      for (const [id, at] of lines) if (id !== l.id) for (const [ax, ay] of at) if (ax > q.l && ax < q.r && ay > q.t && ay < q.b) cost += 25;
      if (!best || cost < best.cost) best = {{cost, x, y}};
    }}
    [l.x, l.y] = [best.x, best.y];
  }}
  for (const l of labels) {{
    const m = l.g.transform.baseVal.consolidate()?.matrix;
    l.g.setAttribute("transform", `translate(${{(m?.e ?? 0) + l.x / scale}},${{(m?.f ?? 0) + l.y / scale}})`);
  }}
  // Behind each row of words, a piece of the paper.
  for (const f of svg.querySelectorAll(".edgeLabels foreignObject")) {{
    const back = f.parentNode.getScreenCTM().inverse(), rows = [], walk = document.createTreeWalker(f, NodeFilter.SHOW_TEXT);
    while (walk.nextNode()) {{ const range = document.createRange(); range.selectNodeContents(walk.currentNode); rows.push(...range.getClientRects()); }}
    for (const q of rows.filter(q => q.width > 1)) {{
      const at = new DOMPoint(q.left - 5, q.top - 1).matrixTransform(back), piece = document.createElementNS(svg.namespaceURI, "rect");
      for (const [k, v] of Object.entries({{x: at.x, y: at.y, width: (q.width + 10) / scale, height: (q.height + 2) / scale}})) piece.setAttribute(k, v);
      piece.style.cssText = "fill:{ivory}!important;stroke:none!important;opacity:1!important";
      f.before(piece);
    }}
  }}
}}

// A step of less than a point turns the arrow head aside: such an arrow is one straight line.
function straighten(svg) {{
  for (const path of svg.querySelectorAll(".edgePaths path[data-id]")) {{
    const a = path.getPointAtLength(0), b = path.getPointAtLength(path.getTotalLength());
    if (Math.abs(a.y - b.y) < 3) path.setAttribute("d", `M${{a.x}},${{b.y}}L${{b.x}},${{b.y}}`);
  }}
}}

const source={source};
mermaid.render("m",source).then(r=>{{const d=document.getElementById("d");d.innerHTML=r.svg;const g=d.querySelector("svg"),b=g.viewBox.baseVal,
 k=Math.min(920/b.width,1.3,{tall}/b.height);g.setAttribute("width",b.width*k);g.setAttribute("height",b.height*k);g.style.maxWidth="none";
 if(g.getAttribute("aria-roledescription")!=="sequence"){{if("{curve}"==="stepBefore")straighten(g);settle(g);
  // The words may have moved past the edge of the drawing: frame it again.
  const q=g.getBBox(),w=q.width+12,h=q.height+12,z=Math.min(920/w,1.3,{tall}/h);
  g.setAttribute("viewBox",`${{q.x-6}} ${{q.y-6}} ${{w}} ${{h}}`);g.setAttribute("width",w*z);g.setAttribute("height",h*z)}}}})
 .catch(e=>{{document.getElementById("d").textContent="ERRO "+e}});
</script></html>"""


def diagram_sources(plan):
    found = []
    for name in ("00-planta.md", "04-missoes.md"):
        found += re.findall(r"```mermaid\n(.*?)```", (plan / name).read_text("utf-8"), re.S)
    if len(found) != len(DIAGRAMS):
        sys.exit(f"{plan} has {len(found)} diagrams, not {len(DIAGRAMS)}")
    return found


def break_messages(source, most):
    """The words of a message stay between the two that speak: `most` letters for each column they cross."""
    who = re.findall(r"participant (\w+)", source)

    def message(found):
        start, a, b, text = found.groups()
        room = most * max(1, abs(who.index(a) - who.index(b)))
        rows = textwrap.wrap(text, room)
        while len(rows) > 1 and len(textwrap.wrap(text, room - 1)) == len(rows):  # rows of about the same length
            room -= 1
        return start + "<br/>".join(textwrap.wrap(text, room))
    return re.sub(r"(?m)^(\s*(\w+)-?->>(\w+): )(.+)$", message, source) if who else source


def draw_diagrams(plan, mermaid, browser, out, only):
    where = shutil.which(browser) or browser
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as box:
        box = Path(box)
        shutil.copy(mermaid, box / "mermaid.min.js")
        for i, (source, (name, title, line)) in enumerate(zip(diagram_sources(plan), DIAGRAMS), 1):
            if only and name not in only and "diagramas" not in only:
                continue
            many = source.count("participant") > 5
            # A number stays with its unit, and a long name of a class breaks between its words.
            source = re.sub(r"(\d) (m/s|cm|m|s|h|rad)\b", "\\1\u00a0\\2", source)
            source = re.sub(r" ([·—]) ", "\u00a0\\1 ", source)
            source = re.sub(r"(participant \w+ as \w+?)(Component|Controller)\b", r"\1<br/>\2", source)
            source = re.sub(r"(?m)^(\s*(\w+) --> \2\s*:.+)\u00a0— ", r"\1<br/>— ", source)
            source = break_messages(source, 19 if many else 24)
            page, shot = box / f"{name}.html", box / f"{name}.png"
            page.write_text(PAGE.format(title=html.escape(title), line=html.escape(line), foot=FOOT, source=json.dumps(source).replace("</", "<\\/"), ivory=IVORY, ink=INK, burgundy=BURGUNDY, soft=SOFT,
                                        gold=GOLD, sand=SAND, white=WHITE, stone=STONE, margin=14 if many else 30, actor=140 if many else 165,
                                        curve="stepBefore" if "flowchart LR" in source else "basis",
                                        wrapping=330 if "flowchart LR" in source else 230, gap=80, step=84, tall=1300), "utf-8")
            subprocess.run([where, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--force-device-scale-factor=2", f"--user-data-dir={box / 'profile'}", "--allow-file-access-from-files",
                            "--virtual-time-budget=9000", "--window-size=1000,2600", f"--screenshot={shot}", page.as_uri()], check=True, capture_output=True, timeout=120)
            picture = Image.open(shot).convert("RGB")
            # The window is higher than the page: keep what is written on and a margin below.
            flat = Image.new("RGB", picture.size, picture.getpixel((2, picture.height - 2)))
            from PIL import ImageChops
            last = ImageChops.difference(picture, flat).getbbox()[3]
            target = out / f"diagrama-{i:02}-{name}.png"
            picture.crop((0, 0, picture.width, min(picture.height, last + 40))).save(target)
            squeeze(target)


# ---------------------------------------------------------------- all of them

PLATES = {"heroi-camera": plate_camera, "andar-correr": plate_pace, "gestos": plate_gestures, "missoes": plate_missions, "etapas": plate_stages, "sistemas": plate_systems}


def main():
    p = argparse.ArgumentParser(description="Draws the technical plates of the Unreal plan.")
    p.add_argument("--jogo", type=Path, default=REPO, help="a checkout of the branch with the game (ios/ and src/data)")
    p.add_argument("--planta", type=Path, default=REPO / "docs/unreal/planta", help="the folder with the documents of the plan")
    p.add_argument("--saida", type=Path, default=REPO / "docs/unreal/imagens/pranchas")
    p.add_argument("--so", nargs="*", default=[], help=f"only these: {', '.join(PLATES)}, diagramas, or the name of one diagram")
    p.add_argument("--mermaid", type=Path, help="mermaid.min.js, for the diagrams")
    p.add_argument("--navegador", default="msedge", help="a Chromium browser, for the diagrams")
    a = p.parse_args()
    a.saida.mkdir(parents=True, exist_ok=True)
    wanted = [n for n in PLATES if not a.so or n in a.so]
    if wanted:
        game = Game(a.jogo)
        for name in wanted:
            PLATES[name](game, a.saida / f"tec-{name}.png")
    if a.mermaid and (not a.so or set(a.so) - set(PLATES)):
        draw_diagrams(a.planta, a.mermaid, a.navegador, a.saida, a.so)
    elif not a.mermaid and not a.so:
        print("The diagrams were left out: they need --mermaid.")


if __name__ == "__main__":
    main()
