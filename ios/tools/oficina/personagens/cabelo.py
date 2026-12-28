"""cabelo.py ENTRADA.glb SAIDA.glb perto|medio|longe
Hair to his shoulders for the finished hero, after `manta.py`. The one he was sculpted with ends at the nape in thick ropes. Face, beard and the
hair that frames the forehead stay as they are; behind the ears a dark cap follows the shape of the old hair and falls to the shoulders, and
on it lie some hundred locks, most of them three to five centimetres wide, in four layers. Each is a rounded band with two or three waves in its
shape, and its picture has light on the crest of those same waves: both are counted from the tip. Hairs differ little within a lock, or the crown
looks combed like corduroy. The ends roll in towards the neck, so that against the tunic one sees round bellies and no spikes; a few locks stand
off at the sides. No line goes round the head: each lock begins to wave at a height of its own, some of the topmost end on the way between crown
and jaw, thin and flat on those below, and the light turns from up to outwards over a hand's breadth (`outward`). It is laid on him as he stands
and taken back to the bind pose. Five chains of two joints (`hair_lock_CC_R`, ClothChains.swift) let the lower half swing. Its triangles are the last ones of the
figure, from the outermost to the innermost, and `hair` in the file says where they begin: they have a shader of their own. In its strip of
the maps the roughness is how much of a place is covered, and the normal says which way the hairs run. Run it with the Python of Blender."""
import argparse, os, sys
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import figura, linho, manga
from linho import ease, noise, raster
from manta import Pieces, closest, four, strip

CORE = np.array([0, 1.665, -.005])                    # the middle of his skull
EAR = 1.655                                           # above it hair lies on the skull, below it falls
STRIP = 768 / 4096                                    # share of the maps for the hair
CELLS = (4, 4)                                        # pictures of cards, below and beside each other: closed, dense, open, single hairs
# Locks of the four layers from within: how many, places along and across each. Then single wisps and places along those, panels of the cap and places down.
SIZE = dict(perto=(((34, 15, 3), (26, 27, 5), (24, 27, 5), (14, 22, 4)), 24, 14, 14, 10), medio=(((16, 9, 3), (17, 14, 3), (13, 14, 3), (8, 12, 3)), 10, 9, 10, 8), longe=(((9, 6, 2), (10, 8, 2), (7, 8, 2), (0, 0, 0)), 0, 0, 7, 6))
OUT = np.radians(88)                                  # how far to the front it reaches at the ears; 0 is behind
ARCH = (.093, .110, .122, 1.681)                      # half the width, the height, the depth behind and the foot of the crown under the cards
CHAINS, LINKS = 5, 2
PIVOTS = (1.640, 1.565, 1.490)                        # heights of the joints of a chain and of its end
DARK, BASE, LIGHT = np.array([38, 29, 22.]), np.array([77, 56, 42.]), np.array([142, 107, 80.])   # the print of the game darkens what is dark: brown needs this much
BARE, SCALP = .05, np.array([100, 70, 52.])           # share of the picture of the cap that shows skin at the parting, and its colour
WAVES = 3.4                                           # waves of a lock that its picture has: light on each crest, shade between them, counted from the tip


def stops(n):
    """Shares of the way of a lock: close together where it leaves the parting, few on the smooth crown, many where it waves."""
    x = np.linspace(0, 1, n); return np.interp(x, [0, .10, .32, 1], [0, .045, .37, 1])


def swell(way): return .22 * ease(way, .02, .08) + .78 * ease(way, .08, .20)      # how strong the wave is so far from the parting


SMOOTH = .35                                          # so far from the parting a lock has no waves, and its picture is laid from the root
ROLL = .055                                           # metres of its end that a lock rolls in


def way(a): return np.stack([np.sin(a), 0 * a, -np.cos(a)], -1)


class Head:
    """The shape of the old hair without its ropes, and the clothes on which the ends come to lie."""
    W, H = 180, 90
    def __init__(self, P, F, ground, normals):
        d = P - CORE; r = np.linalg.norm(d, axis=1); az, el = np.arctan2(d[:, 0], -d[:, 2]), np.arcsin(d[:, 1] / r); T = az[F]; T = np.where(T - T[:, :1] > np.pi, T - 2 * np.pi, np.where(T - T[:, :1] < -np.pi, T + 2 * np.pi, T)); D = np.zeros((self.H, self.W))
        ok = np.ptp(T, 1) < 2; X, Y = (T[ok] + np.pi) / (2 * np.pi) * self.W, (np.pi / 2 - el[F[ok]]) / np.pi * self.H; f = F[ok]
        raster(np.concatenate([X, X + self.W, X - self.W]), np.concatenate([Y] * 3), self.W, self.H, lambda i, a, b, w: np.maximum.at(D, (a, b % self.W), w @ r[f[i % len(f)]]))
        # Even it out over eight degrees; what no hair covers counts nothing.
        has = (D > .05).astype(float); y, x = np.meshgrid(np.arange(self.H), np.arange(self.W), indexing='ij'); k = max(1, self.W // 45); num, den = np.zeros_like(D), np.zeros_like(D)
        for a in range(-2 * k, 2 * k + 1):
            rows = np.clip(np.arange(self.H) + a, 0, self.H - 1)
            for b in range(-3 * k, 3 * k + 1): w = np.exp(-(a * a + b * b) / (2 * k * k)); q = np.roll(has[rows] * D[rows], b, 1); num += w * q; den += w * np.roll(has[rows], b, 1)
        self.D = np.where(den > 1e-3, num / np.maximum(den, 1e-3), .10); self.D[:4] = self.D[4].mean()
        # The outside of the sculpted hair as it is, over its grooves: there the crown comes out of it.
        top = np.where(has > 0, D, 0); top = np.max([np.roll(top[np.clip(np.arange(self.H) + a, 0, self.H - 1)], b, 1) for a in (-1, 0, 1) for b in (-1, 0, 1)], 0); top = np.where(top > .05, top, self.D)
        for _ in range(2): top = (np.roll(top, 1, 1) + top + np.roll(top, -1, 1)) / 3; top = (top[np.maximum(np.arange(self.H) - 1, 0)] + top + top[np.minimum(np.arange(self.H) + 1, self.H - 1)]) / 3
        self.near = top; self.near[:4] = self.near[4].mean()
        # Seen from behind his crown is round: the furrow of the parting is only for the front.
        D = self.D
        for _ in range(3): D = sum(np.roll(D, b, 1) for b in range(-9, 10)) / 19; D = sum(D[np.clip(np.arange(self.H) + a, 0, self.H - 1)] for a in range(-5, 6)) / 11
        top = ease(np.pi / 2 - (np.arange(self.H) + .5) / self.H * np.pi, .5, .9)[:, None]; self.D = self.D + top * np.maximum(0, D + .007 - self.D); self.D = self.D + .014 * ease(np.pi / 2 - (np.arange(self.H) + .5) / self.H * np.pi, .85, 1.45)[:, None]; self.ground, self.normals = ground, normals
        # From behind the outline of his crown is an arch and not a table, and from the side it is round too: a vault that is as deep in front as he is.
        el, az = np.pi / 2 - (np.arange(self.H)[:, None] + .5) / self.H * np.pi, (np.arange(self.W)[None] + .5) / self.W * 2 * np.pi - np.pi; wide, high, deep, foot = ARCH; x, u, z = np.sin(az) * np.cos(el) / wide, np.sin(el) / high, np.maximum(np.cos(az) * np.cos(el), 0) / deep; b = (CORE[1] - foot) / high
        q = x * x + u * u + z * z; r = (np.sqrt(np.maximum(0, (b * u) ** 2 - q * (b * b - 1))) - b * u) / np.maximum(q, 1e-9); free = self.D + .008 * ease(el, .75, 1.15); soft = .004; both = -soft * np.logaddexp(-r / soft, -free / soft); self.D = np.where(u * r + b > 0, self.D + (both - self.D) * ease(u * r + b, 0, .12), self.D)
    def radius(self, d, D=None):
        D = self.D if D is None else D; d = figura.unit(d); x = ((np.arctan2(d[..., 0], -d[..., 2]) + np.pi) / (2 * np.pi) * self.W - .5) % self.W; y = np.clip((np.pi / 2 - np.arcsin(np.clip(d[..., 1], -1, 1))) / np.pi * self.H - .5, 0, self.H - 1.001)
        i, j = y.astype(int), x.astype(int); a, b = y - i, x - j; k = (j + 1) % self.W; return (D[i, j] * (1 - b) + D[i, k] * b) * (1 - a) + (D[i + 1, j] * (1 - b) + D[i + 1, k] * b) * a

    def fall(self, a, t, long, lift=0., wave=None, tip=0., ridge=0., apart=.0022):
        """Strands that hang at the angles `a`, at the shares `t` (rows) of their way; `long` is the height at which each ends."""
        side = np.abs(a) / OUT; s = np.sign(a) + (a == 0); root = np.stack([s * apart, .115 + 0 * a, -.045 + .100 * side ** 1.4], -1); root = figura.unit(root)
        low = figura.unit(way(a) + [0, -.08, 0]); w = np.arccos(np.clip((root * low).sum(-1), -1, 1)); over = w * .118; down = np.maximum(EAR - long, .02); way_ = t[:, None] * (over + down); k = np.clip(way_ / over, 0, 1)
        # On the skull it goes first aside and then down: the crown is full, and the hair of the temples is swept back over the ears.
        k = k + .10 * np.sin(np.pi * k) * side; d = (root * np.sin((1 - k) * w)[..., None] + low * np.sin(k * w)[..., None]) / np.sin(w)[:, None]; d = figura.unit(d)
        # All of them lie down flat at the parting and gain height on the way. The foremost lie on the sculpted hair itself and come out from under its
        # last ridge: from there the crown goes up little by little, and has no front end.
        rise = .12 + .88 * ease(way_, 0, .095); front = ease(side, .25, .95) * (1 - ease(k, .50, .95)); r = self.radius(d); r = r + (self.radius(d, self.near) - .0015 - r) * front
        X = CORE + d * (r - .005 * (1 - front) - .0035 * (1 - ease(way_, 0, .030)) * ease(side, .30, .65) + lift * rise * (1 - .65 * front) + ridge * ease(way_, .015, .08) - .004 * front * ease(side, .88, 1.) + .004 * rise * (1 - ease(way_, .02, .10)) * (1 - side ** 2))[..., None]
        fall = np.maximum(way_ - over, 0); hang = CORE + low * (self.radius(low) - .005 + lift + ridge)[:, None]; flat = hang * [1, 0, 1]; size = np.linalg.norm(flat, axis=-1, keepdims=True); shrink = 1 + (.065 * ease(side, .15, .65) - .01) * ease(way_, .06, .16); Y = flat * shrink[..., None]; Y[..., 0] *= 1 + .13 * ease(side, .08, .45) * (1 - .6 * ease(side, .75, 1.)) * ease(fall, .03, .12); Y[..., 1] = hang[:, 1] - fall
        X = np.where((fall > 0)[..., None], Y, X)
        out = figura.unit(np.where((X[..., 1] > EAR)[..., None], X - CORE, X * [1, 0, 1] + [0, 0, .01])); T = figura.unit(np.gradient(X, axis=0)); B = figura.unit(np.cross(T, out))
        if wave is not None:
            phase, much, long_, aside, bend, late = wave; grow = swell(way_ - late); turn = phase - (over + down - way_) / long_ * 2 * np.pi; X = X + B * (much * grow * np.sin(turn) + aside * .115 * .30 * ease(way_, .06, .28))[..., None] + out * (.55 * much * np.minimum(grow, swell(way_)) * np.cos(turn))[..., None]
            # The last inches turn aside and up a little: a curl, not a spike.
            end = ease(t, .62, 1.)[:, None] ** 1.6; X = X + B * (bend * .016 * end)[..., None]
        return X + out * (np.maximum(tip, 0) * ease(t, .80, 1.)[:, None])[..., None]

    def over(self, a, t, long, m):
        """The way out of the crown itself under strands at `a`; below the ears it is `m`. Laid level, bands on a slope are stairs, and each step has a black edge."""
        X, Y, Z = (self.fall(b, t, long) for b in (a, np.clip(a - .16, -OUT, OUT), np.clip(a + .16, -OUT, OUT))); n = np.cross(figura.unit(Z - Y), figura.unit(np.gradient(X, axis=0))); sure = np.linalg.norm(n, axis=-1, keepdims=True); n = n / np.maximum(sure, 1e-6) * np.where((n * m).sum(-1, keepdims=True) < 0, -1, 1)
        sure = ease(sure, .45, .85) * ease(np.linalg.norm(Z - Y, axis=-1, keepdims=True), .002, .010) * ease(X[..., 1:2], EAR + .01, EAR + .06)      # at the whorl all begin in one place
        n = figura.unit(m + (n - m) * sure); k = np.searchsorted(t, .08); n[:k] = n[k]; return n                     # in the furrow of the parting itself they lie as they do beside it

    def rest(self, X, clear):
        """Lays the strands (places, strands, 3) on neck, shoulders and mantle, as long as they are."""
        step = np.linalg.norm(np.diff(X, axis=0), axis=-1); X = X.copy()
        for _ in range(14):
            low = X[..., 1] < 1.60; p = X[low]; i, w = closest(p, self.ground, 4, .012); q, n = (self.ground[i] * w[..., None]).sum(1), figura.unit((self.normals[i] * w[..., None]).sum(1)); high = ((p - q) * n).sum(-1); c = np.broadcast_to(clear, X.shape[:2])[low]; X[low] = p + n * np.maximum(0, c - high)[:, None]
            for k in range(1, len(X)): d = X[k] - X[k - 1]; X[k] = X[k - 1] + d / np.linalg.norm(d, axis=-1, keepdims=True) * step[k - 1][:, None]
        return X


def rolled(X, deep):
    """Rolls the ends of the strands (places, strands, ..., 3) in under themselves, `deep` metres: the lowest one sees of a lock is then its round belly and not the tips. They go into the neck, where nobody sees them."""
    size = np.linalg.norm(np.diff(X, axis=0), axis=-1); left = np.concatenate([np.cumsum(size[::-1], 0)[::-1], np.zeros((1, *X.shape[1:-1]))]); turn = np.clip(1 - left / ROLL, 0, None) * 2.4; deep = np.reshape(deep, (1, -1) + (1,) * (X.ndim - 3))
    return X - outward(X) * (deep * (1 - np.cos(turn)))[..., None] + np.array([0, 1., 0]) * ((turn - np.sin(turn)) * ROLL / 2.4 * np.minimum(1, deep / .012))[..., None]


def outward(X):
    """Where light comes from on hair: the way out of head and neck, not of the single lock."""
    flat = X * [1, 0, 1] + [0, 0, .015]; size = np.linalg.norm(flat, axis=-1, keepdims=True); el = np.arctan2(X[..., 1:2] - CORE[1], size); up = .10 + .38 * np.log1p(np.exp(el / .38)); up = np.minimum(up, np.pi / 2)
    return flat / np.maximum(size, 1e-6) * np.cos(up) + np.array([0, 1., 0]) * np.sin(up)


# ---- maps

def hairs(rng, kind, phase, wide=1024, high=192, fine=2):
    """One lock from root (left) to tip: tone, share covered, slope of the hairs in millimetres and a number for each hair. `phase` is where in its wave it ends."""
    many, tufts, close, reach = ((230, 9, .25, (.93, 1.12)), (210, 4, .45, (1.00, 1.08)), (150, 3, .75, (.82, 1.0)), (22, 2, .80, (.70, .99)))[kind]
    u = (np.arange(wide) + .5) / wide; H = high * fine; y = (np.arange(H) + .5)[:, None] / H; edge = (-.02, .05, .07, .10)[kind]
    def sway(n, much, waves): a = rng.uniform(0, 2 * np.pi, (n, 3)); f = rng.uniform(*waves, (n, 3)); return much * sum(rng.normal(0, .6, (n, 1)) * np.sin(2 * np.pi * f[:, k:k + 1] * u + a[:, k:k + 1]) for k in range(3))
    root = np.sort(rng.uniform(edge, 1 - edge, many)); middle = .5 + ((np.arange(tufts) + .5 + rng.uniform(-.2, .2, tufts)) / tufts - .5) * (1 if kind == 0 else .72); own = np.argmin(np.abs(root[:, None] + rng.normal(0, .06, (many, 1)) - middle), 1)
    pull = close * ease(u, .22 if kind == 0 else .62, 1.08 if kind < 2 else 1.02)[None] * rng.uniform(.55, 1.1, (many, 1)); way = sway(tufts, .030, (.6, 2.2)) * ease(u, .1, .7); line = root[:, None] * (1 - pull) + middle[own][:, None] * pull + way[own] + sway(many, .012 if kind < 3 else .035, (1.5, 5.)) * ease(u, 0, .5)
    line = np.clip(line, edge * .6, 1 - edge * .6); last = rng.uniform(*reach, tufts)[own] - rng.exponential((.05, .025, .09, .10)[kind], many); first = rng.uniform(-.05, .10, many) if kind == 3 else rng.uniform(-.014, .018, many)
    thick = rng.uniform(*((.0052, .0100), (.0085, .0150), (.0080, .0140), (.0060, .0100))[kind], many)[:, None] * np.clip(1 - .80 * ease(u[None], last[:, None] - .30, last[:, None]), .2, 1) * (u < last[:, None]) * ease(u[None], first[:, None], first[:, None] + (.04 if kind == 3 else .015))
    # A lock is one soft body: its hairs differ little, a few lighter ones lie on top.
    deep = np.sort(rng.uniform(0, 1, many)); tone = -.42 + .50 * deep + rng.normal(0, .10, many) + rng.normal(0, .08, tufts)[own] + .34 * (rng.random(many) > .94); tone = tone + (-.62, .12, .20, .26)[kind]
    slope = np.gradient(line, axis=1) * high * .20 / .24; value = np.full((H, wide), -1.1 if kind == 0 else tone.mean()); cover = np.zeros((H, wide)); lean = np.zeros((H, wide)); shift = np.zeros((H, wide)); seen = np.zeros((H, wide)); total = np.zeros((H, wide))
    for i in range(many):   # from the deepest to the topmost
        d = np.abs(y - line[i]) * high; half = thick[i] * high / 2 + 1e-9; c = np.clip((half - d) * fine + .5, 0, 1) * np.minimum(1, half * 2.2); t = tone[i] - .16 * np.minimum(1, d / np.maximum(half, .3)); value = value * (1 - c) + t * c; cover = 1 - (1 - cover) * (1 - c); lean = lean * (1 - c) + slope[i] * c; shift = shift * (1 - c) + rng.uniform(-1, 1) * c
        total += t * c; seen += c
    if kind == 0: cover = np.maximum(cover, 1 - ease(u, .92, 1.)[None])
    # What is not covered takes the tone of the hairs beside it, or the small sizes of the picture would have a rim.
    def soft(a): k = np.exp(-np.linspace(-2, 2, 6 * fine * 2 + 1) ** 2); return np.apply_along_axis(lambda c: np.convolve(np.pad(c, len(k) // 2, mode='edge'), k, 'valid'), 0, a)
    around = soft(total) / np.maximum(soft(seen), 1e-3); around = np.where(soft(seen) > .02, around, tone.mean()); value = value * cover + around * (1 - cover)
    value = value - .18 * (1 - ease(u, 0, .16)) + .24 * ease(u, .55, 1.)
    if 0 < kind < 3:   # round across, and along it light on the crest of each wave
        turn = phase - (1 - u) * WAVES * 2 * np.pi; value = value - .34 * np.abs(2 * y - 1) ** 2.4 * (.15 + .85 * ease(u, .30, .62))[None] + .46 * (np.cos(turn) - .08)[None] * ease(u, .20, .62)[None]
    return [a.reshape(high, fine, wide).mean(1) for a in (value, cover, lean, shift)]


def painted():
    """Colour, way and cover of the strip: four pictures of each kind."""
    w, tall = 4096, int(STRIP * 4096); rng = np.random.default_rng(33); out = [np.zeros((tall, w, 3)) for _ in range(3)]; high, wide = tall // CELLS[0], w // CELLS[1]
    for i in range(CELLS[0]):
        for j in range(CELLS[1]):
            light, cover, lean, shift = hairs(rng, i, j * np.pi / 2, wide, high); at = slice(i * high, (i + 1) * high), slice(j * wide, (j + 1) * wide)
            out[0][at] = np.where(light[..., None] < 0, BASE + (BASE - DARK) * np.clip(light, -1.2, 0)[..., None], BASE + (LIGHT - BASE) * np.clip(light, 0, 1)[..., None])
            if i == 0:   # at the parting one sees the skin between the first hairs, a finger's breadth and no more
                far = .30 * BARE + BARE * .45 * np.interp(np.arange(high), np.linspace(0, high, 60), rng.random(60)); bare = 1 - ease(((np.arange(wide) + .5) / wide)[None], far[:, None] * .4, far[:, None] + .3 * BARE); out[0][at] += (SCALP - out[0][at]) * bare[..., None]
            out[1][at] = np.stack([127.5 + 127.5 * np.clip(lean, -1, 1), 127.5 + 127.5 * shift, 0 * lean + 255], -1); out[2][at] = 255 * cover[..., None]
    return [np.clip(o, 0, 255).astype(np.uint8) for o in out]


def tinted(picture, rough, UV, F, P, kept, line):
    """The sculpted fringe was printed much darker than the locks behind it: from its last ridge forwards it goes over from their brown to its own."""
    f = F[kept]; ahead = P[f][..., 2] - line[kept][:, None]; y = P[f][..., 1]; share = (1 - .42 * ease(ahead, .010, .060)) * ease(y, 1.655, 1.70) * (1 - ease(P[f][..., 2], .060, .080) * (1 - ease(y, 1.725, 1.74)))
    gain = 1 + share[..., None] * (np.stack([np.interp(y, [1.69, 1.745], g) for g in ((1.12, 1.45), (1.22, 1.56), (1.25, 1.56))], -1) - 1)
    h, w = picture.shape[:2]; G = np.zeros((h, w, 3)); T = UV[f] % 1; raster(T[..., 0] * w, T[..., 1] * h, w, h, lambda t, r, c, q: G.__setitem__((r, c), q @ gain[t]))
    for _ in range(max(2, w // 512)):   # a few points over the edge, for the smaller sizes of the maps
        for a, b in ((0, 1), (0, -1), (1, 1), (1, -1)): n = np.roll(G, b, a); G = np.where(G > 0, G, n)
    c = picture.astype(float); k = (G[..., :1] > 0) * (1 - ease(c.max(-1, keepdims=True), 95, 130)); G = np.where(G > 0, G, 1) - 1; o = rough.astype(float); o[..., 1:2] += k * np.minimum(G[..., :1] / .45, 1) * 22
    return [np.clip(x, 0, 255).round().astype(np.uint8) for x in (c * (1 + k * G), o)]


def cell(kind, k, u, v, S):
    """A place on a card as map coordinates: u from root to tip, v across it."""
    top = 1 - manga.UNDER - STRIP; hi, wi = STRIP / CELLS[0], 1 / CELLS[1]; m = 1.2 / S; return np.stack([k % CELLS[1] * wi + m + u * (wi - 2 * m), top + kind * hi + m + v * (hi - 2 * m)], -1)


# ---- the figure

def grow(source, target, level, pictures, end='webp'):
    fig = figura.Figure(source); names = np.array([fig.name(j) for j in fig.skin]); stand = fig.standing('walk'); P, N = fig.posed(stand); F = fig.F; hips = fig.find('Hips'); lift = fig.world(fig.rest())[hips][1, 3] - fig.world(stand)[hips][1, 3]; P[:, 1] += lift; maps = [pictures.read(*fig.picture(k)) for k in ('colour', 'normal', 'orm')]; S = maps[0].shape[0]
    def share(*a): m = np.array([any(n.startswith(x) for x in a) for n in names]); return (m[fig.J] * fig.W).sum(1)
    skull = share('Head', 'hair_', 'face_'); mid = fig.UV[F].mean(1) % 1; look = np.mean([maps[0][(q[:, 1] * S).astype(int) % S, (q[:, 0] * S).astype(int) % S].astype(float) for q in [mid] + [mid * .5 + (fig.UV[F[:, k]] % 1) * .5 for k in range(3)]], 0); C = P[F].mean(1)
    hair = (skull[F].max(1) > .5) & (look.max(1) < 112) & ((C[:, 1] > EAR + .045) | (C[:, 2] < .012))
    kept = np.unique(F[(skull[F].max(1) < .45)]); near = kept[(P[kept, 1] > 1.36) & (P[kept, 1] < 1.62)]; head = Head(P, F[hair], P[near], N[near])

    # Old hair goes where the new lies well over it: behind the foremost strand, by a thumb's breadth.
    layers, single, alongS, around, downC = SIZE[level]; edge = head.fall(np.array([OUT]), np.linspace(0, 1, 60), np.array([1.50]))[:, 0]
    d = np.abs(C) * [1, 0, 0] + C * [0, 1, 1]; line = np.interp(-C[:, 1], -edge[:, 1], edge[:, 2]); top = C[:, 1] > EAR; behind = np.where(top, line - C[:, 2] > .016, (C[:, 2] < .012)); gone = hair & behind | top & behind & (skull[F].min(1) > .5); gone |= linho.scraps(P, F, ~gone, 40) & hair & (C[:, 2] < .03)
    # On a finished body: whatever an earlier run laid on goes as a whole, cards by the number in the file, solid rolls by their strip of the maps.
    first = fig.g['meshes'][0]['primitives'][0].get('extras', {}).get('hair'); rolls = fig.UV[F][..., 1] - (1 - manga.UNDER)
    gone |= np.arange(len(F)) * 3 >= first if first is not None else ((rolls > -448 / 4096) & (rolls < 0)).all(1) & any(n.startswith('hair_lock_') for n in names)
    print('  cabelo velho', int(hair.sum()), 'fora', int(gone.sum()), 'raio', head.D[:, ::45].round(3)[[8, 25, 45]].tolist())

    maps[0], maps[2] = tinted(maps[0], maps[2], fig.UV, F, P, hair & ~gone, line)
    # Behind the foremost lock the last ridges of the sculpted hair go down under the others: cut off as they are they would end in steps.
    kept = np.unique(F[~gone & (skull[F].min(1) > .5)]); dark = np.isin(kept, F[hair & ~gone]); past = np.interp(-P[kept, 1], -edge[:, 1], edge[:, 2]) - P[kept, 2]; sunk = .010 * ease(past, .001, .014) * np.where(dark, ease(P[kept, 1], EAR + .03, EAR + .06), ease(P[kept, 1], EAR + .07, EAR + .09)); down = figura.unit(P[kept] - CORE) * sunk[:, None]; m = np.linalg.inv(np.einsum('vk,vkij->vij', fig.W[kept], fig.bones(stand)[fig.J[kept]])); fig.P[kept] -= np.einsum('vij,vj->vi', m[:, :3, :3], down); P[kept] -= down

    rng = np.random.default_rng(77); grid = np.linspace(-1.2, 1.2, 25)
    def even(wide): a = np.convolve(rng.standard_normal(25 + 2 * wide), np.hanning(2 * wide + 1), 'valid')[:25]; return a / a.std()
    turn, reach, group = even(2), even(3), even(1)                                                  # waves and lengths that neighbours share
    def strands(n, spread): a = (np.arange(n) + .5) / n * 2 - 1; a = a + rng.uniform(-.9, .9, n) / n; return np.clip(a, -1, 1) * OUT * spread
    # Where he has a shoulder under them they end just over it.
    under = P[near][N[near][:, 1] > .35]; seat = np.array([max([1.40] + under[np.hypot(under[:, 0] - x, under[:, 2] - z) < .024, 1].tolist()) for x, _, z in head.fall(grid * OUT, np.array([0, 1.]), np.full(25, 1.50))[1]]); seat = np.maximum(seat, np.maximum(np.roll(seat, 1), np.roll(seat, -1)) - .012)
    def collar(a): return ease(a / OUT, .20, .38) * (1 - ease(a / OUT, .52, .72))      # on his left the mantle stands off the neck: there the locks reach over its edge
    def ends(a): back = 1.476 + .010 * np.interp(a / OUT, grid, reach); return back + np.maximum(0, np.interp(a / OUT, grid, seat) - .002 - back) * ease(np.abs(a) / OUT, .45, .80) - .014 * ease(np.abs(a) / OUT, .28, .50) - .024 * collar(a)
    pieces = Pieces(); holds = []
    def hold(X, a):
        """The joints of rows of places: his head above, then two links of the nearest chains."""
        y = X[..., 1]; r = np.interp(-y, [-PIVOTS[0] - .02, -PIVOTS[0] + .015, -PIVOTS[1] - .015, -PIVOTS[1] + .025], [0, 1, 1, 2]); c = np.clip((a / OUT + 1) / 2 * (CHAINS - 1), 0, CHAINS - 1.0001); i = c.astype(int); f = c - i; full = np.zeros((*y.shape, 1 + CHAINS * LINKS)); full[..., 0] = np.clip(1 - r, 0, 1); one, two = np.where(r < 1, r, 2 - r), np.clip(r - 1, 0, 1)
        for q, w in ((i, 1 - f), (np.minimum(i + 1, CHAINS - 1), f)):
            for l, x in ((0, one), (1, two)): np.put_along_axis(full, (1 + q * LINKS + l)[..., None], np.take_along_axis(full, (1 + q * LINKS + l)[..., None], -1) + (x * w)[..., None], -1)
        return full

    # The cap: dark and closed down to the shoulders, in panels that take the closed picture in turn.
    a = (np.arange(around)[:, None] + np.linspace(0, 1, 3)) / around * 2 - 1; a = (a * OUT * .985).reshape(-1); t = np.interp(np.linspace(0, 1, downC + 1), [0, .16, 1], [0, .06, 1]); X = head.rest(head.fall(a, t, ends(a) + .042 + .026 * collar(a) - .010 * ease(np.abs(a) / OUT, .3, .7), -.014 if level == 'longe' else -.004, apart=0.), .005); X = rolled(X, .022 * (1 - .75 * ease(np.abs(a) / OUT, .25, .65))); m = outward(X)
    caps = Pieces()
    for i in range(around): k = slice(3 * i, 3 * i + 3); v = np.linspace(0, 1, 3)[::1 if i % 2 else -1]; caps.add(X[:, k], m[:, k], cell(0, i, 1 - (1 - t[:, None]) * (1 - BARE * (1 - ease(np.abs(a[k]) / OUT, .12, .40)))[None], v[None] * np.ones((len(t), 1)), S), hold(X[:, k], np.broadcast_to(a[k], X[:, k].shape[:2])), strip(len(t), 3))
    # Locks three to five centimetres wide, each a rounded band with two or three waves in its shape. The lowest close the gaps, the next two are what one sees, the last stand off at the sides.
    side_ = lambda n: np.where(np.arange(n) % 2, 1, -1); share = np.array([1., .95, .95, 1.])
    def locks(l, n, along, across):
        t = stops(along); a = strands(n, share[l]) if l < 3 else side_(n) * OUT * rng.uniform(.50, 1., n); far = np.abs(a) / OUT; rim = ease(far, .45, .9)
        phase = np.interp(a / OUT, grid, turn) * 1.6 + rng.normal(0, (.4, 1.3, 2.4, 1.6)[l], n); late = rng.uniform(*((-.03, .03), (-.04, .07), (-.04, .09), (-.04, .04))[l], n); pic = np.round(phase / (np.pi / 2)).astype(int); phase = pic * np.pi / 2
        much = rng.uniform(*((.006, .009), (.0095, .0135), (.0110, .0155), (.0130, .0190))[l], n); period = rng.uniform(.088, .140, n) * (1, 1, 1, .85)[l]; bend = rng.choice([-1, 1], n) * rng.uniform(.4, 1.3, n)
        long = ends(a) - .012 + (.004, .006, .030, .040)[l] + .012 * np.interp(a / OUT, grid, group) + rng.uniform(*((-.004, .008), (-.008, .018), (-.015, .045), (-.010, .085))[l], n); long = np.maximum(long, ends(a) - .022)
        # Some of the topmost end on the way, thin and flat on those below: the crown runs into the waves at many heights and has no rim.
        brief = (rng.random(n) < (.42 if l == 2 else 0)) & (far < .8); long = np.where(brief, rng.uniform(1.545, 1.690, n), long)
        up = np.array([.001, .0055, .0095, .0110])[l] + rng.uniform(0, .003, n); half = np.where(rng.random(n) < (0, .30, .45, 0)[l], rng.uniform(.016, .026, n), rng.uniform(*((.034, .044), (.036, .050), (.030, .044), (.013, .021))[l], n)) / 2 * dict(perto=1., medio=1.12, longe=1.7)[level]
        # The ends turn in towards the neck; those that stand off turn out.
        tips = (-.022, -.024, -.020, .010)[l] * rng.uniform(.7, 1.3, n) * (1 - .75 * (ease(far, .25, .65) if l < 3 else 0)) * np.where(brief, .35, 1); wave = (phase, much * np.where(brief, .5, 1), period, rng.normal(0, .10, n), bend, late)
        for _ in range(3): hang = head.fall(a, t, long, up, wave, tips); X = head.rest(hang, .006 + up); bent = np.linalg.norm(X[-1] - hang[-1], axis=-1); long = long + .8 * np.where(bent > .010, np.minimum(bent, .04), 0)
        X = head.fall(a, t, long, up, wave, tips); T = figura.unit(np.gradient(X, axis=0)); m = outward(X)
        if l == 3: X = X + m * (rng.uniform(.002, .009, n) * ease(t, .35, .8)[:, None])[..., None]; T = figura.unit(np.gradient(X, axis=0))
        n_ = head.over(a, t, long, m); flat = figura.unit(n_ - (n_ * T).sum(-1, keepdims=True) * T); B = np.cross(T, flat); tilt = np.radians(rng.normal(0, 11, n))[None, :, None] * ease(t, .06, .30)[:, None, None]; B, flat = B * np.cos(tilt) + flat * np.sin(tilt), flat * np.cos(tilt) - B * np.sin(tilt)
        q = np.linspace(-1, 1, across)[None, None, :, None]; wide = (half * (.55 + .45 * ease(t, 0, .22))[:, None] * (1 - np.where(brief, .80 * ease(t, .45, 1.)[:, None], .42 * ease(t, .66, 1.)[:, None])))[..., None, None]
        X = X[:, :, None] + B[:, :, None] * wide * q - flat[:, :, None] * wide * (.04 + .30 * ease(t, .02, .20))[:, None, None, None] * q ** 2; X = head.rest(X.reshape(along, -1, 3), np.repeat(.006 + up, across)).reshape(X.shape); X = rolled(X, np.maximum(-tips, 0))
        # In front no lock crosses the parting: a narrow line of skin stays free there, not quite straight. Well before the top of the crown it closes, or one would see the sky in it.
        hand = np.where(a < 0, -1, 1)[None, :, None]; free = .0017 * ease(far, .50, .80)[None, :, None]; early = (1 - ease(t, .10, .16))[:, None, None] * ease(far, .42, .60)[None, :, None]; mid = .0013 * np.sin(X[..., 2] * 95 + .6) + .0006 * np.sin(X[..., 2] * 260); X[..., 0] += (mid + hand * np.maximum(hand * (X[..., 0] - mid), free) - X[..., 0]) * early
        # Light follows the wave more than the band does, and goes round it.
        T = figura.unit(np.gradient(X[:, :, across // 2], axis=0)); m = outward(X[:, :, across // 2]); lean = m - 1.5 * (m * T).sum(-1, keepdims=True) * T; N_ = figura.unit(figura.unit(lean)[:, :, None] + ((.75, .65, .50, .75)[l] * (.12 + .88 * ease(t, .20, .50)))[:, None, None, None] * B[:, :, None] * q)
        way_ = np.linalg.norm(np.diff(X[:, :, across // 2], axis=0), axis=-1).sum(0); u = 1 - (1 - t[:, None]) * np.where(brief, .94, np.minimum(way_ / (period * WAVES), 1.30)); u = np.where(t[:, None] < SMOOTH, (1 - (1 - SMOOTH) * np.where(brief, .94, np.minimum(way_ / (period * WAVES), 1.30))) * t[:, None] / SMOOTH, u); v = np.linspace(0, 1, across); made = Pieces()
        for i in np.argsort(-up): kind = 1 if l < 2 else 2; made.add(X[:, i], N_[:, i], cell(kind, pic[i] % 4, u[:, i, None] * np.ones(across), (v if rng.random() < .5 else v[::-1])[None] * np.ones((along, 1)), S), hold(X[:, i], np.full((along, across), a[i])), strip(along, across))
        return made
    cards = [locks(l, *x) for l, x in enumerate(layers) if x[0]]
    # Wisps, most of them where one sees the outline.
    wisps = Pieces()
    if single:
        t = stops(alongS); a = strands(single, 1.); a = np.where((rng.random(single) < .60) | (np.abs(a) < .5 * OUT), np.sign(a) * OUT * rng.uniform(.60, 1.0, single), a); long = ends(a) + rng.uniform(.012, .12, single); wave = (rng.uniform(0, 6.3, single), rng.uniform(.012, .020, single), rng.uniform(.075, .105, single), rng.normal(0, .2, single), rng.choice([-1, 1], single) * rng.uniform(.6, 1.6, single), 0.)
        X = head.rest(head.fall(a, t, long, rng.uniform(.010, .016, single), wave, rng.uniform(-.015, .012, single)), .014); m = outward(X); T = figura.unit(np.gradient(X, axis=0)); B = figura.unit(np.cross(T, m)); half = (rng.uniform(.012, .022, single) / 2 * (1 + .3 * t[:, None]) * ease(t, .15, .45)[:, None])[..., None]      # on the crown a single hair is a dotted line: they begin at the ears
        for i in range(single): x = np.stack([X[:, i] - B[:, i] * half[:, i], X[:, i] + B[:, i] * half[:, i]], 1); wisps.add(x, np.stack([m[:, i]] * 2, 1), cell(3, rng.integers(4), t[:, None] * np.ones(2), np.array([[0., 1.]]) * np.ones((alongS, 1)), S), hold(x, np.full(x.shape[:2], a[i])), strip(alongS, 2))
    # The cap first: what lies behind it on the far side is not worth a look. Then from the outermost to the innermost.
    for e in [caps, wisps] + cards[::-1]:
        for x, m, uv, w, f in e.parts: pieces.parts.append((x, m, uv, w, f - f.min() + pieces.many)); pieces.many += len(x)

    XX, NN, UVN, WW, FN = pieces.all()

    # Joints: the old three go, what they held of the front goes with his head.
    body, slots = linho.without(fig, {n for n in (fig.nodes[j]['name'] for j in fig.skin) if n.startswith('hair_')}); stand = body.standing('walk'); world = body.world(stand); H = body.find('Head'); extra = []; a = np.linspace(-1, 1, CHAINS) * OUT; line = head.rest(head.fall(a, np.linspace(0, 1, 200), np.full(CHAINS, PIVOTS[-1])), .010); base = len(body.nodes)
    places = np.array([[line[np.argmin(np.abs(line[:, c, 1] - y)), c] for y in PIVOTS] for c in range(CHAINS)]); frames = {}
    def inside(m): r = m[:3, :3] / np.linalg.norm(m[:3, 0]); q = np.array([1 + r[0, 0] + r[1, 1] + r[2, 2]]); w = np.sqrt(max(1e-9, q[0])) / 2; return m[:3, 3], figura.unit(np.array([(r[2, 1] - r[1, 2]) / (4 * w), (r[0, 2] - r[2, 0]) / (4 * w), (r[1, 0] - r[0, 1]) / (4 * w), w]))
    for c in range(CHAINS):
        parent, frame = H, world[H]
        for l in range(LINKS):
            m = np.eye(4); m[:3, 3] = places[c, l] - [0, lift, 0]; extra.append((f'hair_lock_{c:02d}_{l}', parent, *inside(np.linalg.inv(frame) @ m))); parent = base + len(extra) - 1; frame = m
    M = len(body.skin); every = np.zeros((len(XX), M + len(extra))); every[:, body.slot('Head')] = WW[:, 0]; every[:, M:] = WW[:, 1:]; JN, WN = four(every)
    full = figura.grown(body, extra); bones = full.bones({**{i: (q['t'], q['r'], q['s']) for i, q in enumerate(full.nodes)}, **stand}); m = np.linalg.inv(np.einsum('vk,vkij->vij', WN, bones[JN])); XX = XX - [0, lift, 0]; PN = np.einsum('vij,vj->vi', m[:, :3, :3], XX) + m[:, :3, 3]; NN = figura.unit(np.einsum('vij,vj->vi', m[:, :3, :3], NN))
    F1 = F[~gone]; used = np.unique(F1); to = np.full(len(P), -1); to[used] = np.arange(len(used)); F1 = to[F1]; J1 = slots[fig.J[used]]; J1 = np.where(J1 < 0, body.slot('Head'), J1); W1 = fig.W[used]; UV1 = fig.UV[used]; woven = UV1[:, 1] > 1 - manga.UNDER
    own = ~woven[F1].any(1); room = int(np.floor(512 * (1 - manga.UNDER - STRIP))) - 1; moved, copies = linho.packed(UV1, F1[own], room=room); UV2 = np.where(woven[:, None], UV1, moved); out = []; low = int(round(S * manga.UNDER))
    for old, new, fill, quality in zip(maps, painted(), ((62, 42, 29), (128, 128, 255), (230, 168, 0)), (95, 97, 92)):
        b = linho.moved(old, copies, fill); b[S - low:] = old[S - low:]; k = 4096 // S; tall = int(round(S * STRIP)); q = new if k == 1 else new[:tall * k].reshape(tall, k, S, k, 3).astype(float).mean((1, 3)).round().astype(np.uint8); b[S - low - tall:S - low] = q; out.append(pictures.webp(b, quality) if end == 'webp' else pictures.png(b))
    info = figura.write(target, body, np.concatenate([fig.P[used], PN]), np.concatenate([fig.N[used], NN]), np.concatenate([UV2, UVN]), np.concatenate([F1, FN + len(used)]), np.concatenate([J1, JN]), np.concatenate([W1, WN]), [(d, 'image/' + end) for d in out], extra=extra, name='heroi', hair=3 * len(F1)); print(' ', os.path.basename(target), info, 'cabelo', len(FN), 'triângulos')


if __name__ == '__main__':
    a = argparse.ArgumentParser(); a.add_argument('entrada'); a.add_argument('saida'); a.add_argument('nivel', choices=list(SIZE)); a.add_argument('--mapas', default='webp', choices=('webp', 'png')); o = a.parse_args(); grow(o.entrada, o.saida, o.nivel, linho.Pictures(), o.mapas)
