"""manta.py ENTRADA.glb SAIDA.glb perto|medio|longe
A mantle of wool for the finished hero, after `linho.py`. The one he was sculpted with is a flat band down one side. This one is a single
woven cloth: from the belt in front over his left shoulder, across the whole back in folds that fan out from the shoulder, the inner ones
in a sagging bow to the right hip, where they are tucked in the belt, the outer ones plumb down to the left knee. It is laid on him as he
stands, with his arms down, and taken back to the bind pose. What lies on ribs and shoulder goes with them; what hangs has a grid of
joints (`cloth_mantle_back_CC_R`, ClothSheet.swift). A short end hangs from the belt in front. Run it with the Python of Blender."""
import argparse, copy, os, sys
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import figura, linho
from linho import ease, noise, raster

SIZE = dict(perto=(80, 40, 26), medio=(40, 22, 14), longe=(20, 11, 7))   # faces across, rows behind, rows in front
CORE = np.array([0, 1.33, -.02])                                       # everything is seen from here: below in rings, above as a ball
COLUMNS, ROWS = 9, 7                                                    # joints of the hanging part
FRONT = (4, 5)
# Where the hanging part leaves the body: degrees from the middle of his back, his right is plus, and metres.
HELD = np.array([[-66, 1.375], [-35, 1.315], [0, 1.220], [30, 1.130], [62, 1.075]])
STRIP = 704 / 4096
# The folds, from the edge at his neck to the one on his left arm: few, deep and none like the next, with quiet cloth between them. Where it lies across
# the cloth, metres that it stands up, half its foot on the gentle side, how much of that the steep side has (minus: the steep one is towards the
# neck), and from where to where on the way down it is there.
RIDGES = np.array([
    [.020, .009, .020,  .8, -.2, 2.0],
    [.120, .026, .028, -.5, -.2, 2.0],
    [.212, .040, .036, -.42, -.2, 2.0],
    [.326, .056, .044, -.40, -.2, 2.0],
    [.436, .028, .028,  .85,  .38, 2.0],
    [.560, .060, .040, -.72, -.2, 2.0],
    [.655, .020, .024, -.9,  .45, 2.0],
    [.780, .052, .044,  .42, -.2, 2.0],
    [.950, .042, .036, -.5, -.2, 2.0]])
TURN = .38                                                              # the folds before it go round to the right hip, those after it hang free


def cap(Q):
    """Angle around him (0 behind, a quarter to his right), height along the core and distance from it."""
    d = Q - [0, 0, CORE[2]]; y = Q[..., 1]; flat = np.hypot(d[..., 0], d[..., 2]); e = np.arctan2(y - CORE[1], flat); over = y > CORE[1]
    return np.arctan2(-d[..., 0], -d[..., 2]), np.where(over, CORE[1] + .2 * e, y), np.where(over, np.hypot(flat, y - CORE[1]), flat)


def place(th, h, r):
    e = np.maximum(0, h - CORE[1]) / .2; flat = r * np.cos(e); return np.stack([-np.sin(th) * flat, np.minimum(h, CORE[1]) + r * np.sin(e), CORE[2] - np.cos(th) * flat], -1)


class Hull:
    """How far his clothes stand from the core in every direction."""
    W, H, lo, hi = 360, 300, .38, 1.33 + .2 * np.pi / 2
    def __init__(self, P, F):
        th, h, r = cap(P); T = th[F]; T = np.where(T - T[:, :1] > np.pi, T - 2 * np.pi, np.where(T - T[:, :1] < -np.pi, T + 2 * np.pi, T)); X = (T + np.pi) / (2 * np.pi) * self.W; Y = (self.hi - h[F]) / (self.hi - self.lo) * self.H; D = np.zeros((self.H, self.W))
        def put(i, rr, c, w): np.maximum.at(D, (rr, c % self.W), w @ r[F[i % len(F)]])
        raster(np.concatenate([X, X + self.W, X - self.W]), np.concatenate([Y] * 3), self.W, self.H, put); self.seen = D > 0; self.D = self.filled(D)
    @staticmethod
    def filled(D):
        for _ in range(400):
            z = D == 0
            if not z.any(): break
            near = np.stack([np.roll(D, 1, 1), np.roll(D, -1, 1), np.pad(D, ((1, 0), (0, 0)))[:-1], np.pad(D, ((0, 1), (0, 0)))[1:]]); k = (near > 0).sum(0); D = np.where(z & (k > 0), near.sum(0) / np.maximum(k, 1), D)
        return D
    def soft(self, D, up, side):
        """Rounded by so many cells, and nowhere below what it was."""
        def blur(A, n, axis):
            g = np.exp(-.5 * (np.arange(-3 * n, 3 * n + 1) / n) ** 2); g /= g.sum(); out = np.zeros_like(A); m = len(g) // 2
            for k, w in enumerate(g): out += w * (np.roll(A, k - m, 1) if axis else A[np.clip(np.arange(len(A)) + k - m, 0, len(A) - 1)])
            return out
        B = blur(blur(D, up, 0), side, 1); return B + blur(blur(np.maximum(0, D - B), up, 0), side, 1) * 1.6
    def at(self, D, th, h):
        x = ((th + np.pi) / (2 * np.pi) * self.W - .5) % self.W; y = np.clip((self.hi - h) / (self.hi - self.lo) * self.H - .5, 0, self.H - 1.001); i, j = np.floor(x).astype(int), np.floor(y).astype(int); a, b = x - i, y - j
        return (D[j, i % self.W] * (1 - a) + D[j, (i + 1) % self.W] * a) * (1 - b) + (D[j + 1, i % self.W] * (1 - a) + D[j + 1, (i + 1) % self.W] * a) * b
    def heights(self): return self.hi - (np.arange(self.H) + .5) / self.H * (self.hi - self.lo)
    def angles(self): return (np.arange(self.W) + .5) / self.W * 2 * np.pi - np.pi


def curve(points, t):
    """A smooth line through places that are given with their share of the way."""
    k, p = points[:, 0], points[:, 1:]; m = np.gradient(p, k, axis=0); i = np.clip(np.searchsorted(k, t, side='right') - 1, 0, len(k) - 2); d = (k[i + 1] - k[i]); s = (t - k[i]) / d; s, d = s[..., None], d[..., None]
    return (2 * s ** 3 - 3 * s ** 2 + 1) * p[i] + (s ** 3 - 2 * s ** 2 + s) * d * m[i] + (-2 * s ** 3 + 3 * s ** 2) * p[i + 1] + (s ** 3 - s ** 2) * d * m[i + 1]


def along(points, t):
    """Evenly along a line through places, whatever their distances."""
    l = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(points, axis=0), axis=1))]); return curve(np.concatenate([l[:, None] / l[-1], points], 1), t)


# Where the threads end: side (his left is plus), height, depth. Until TURN they run round his right side from behind to the front and are one there;
# after it they end evenly along the lower edge behind, and in the belt ahead.
ROUND = np.array([[-.172, 1.195, -.020], [-.174, 1.172, -.018], [-.175, 1.148, -.016], [-.176, 1.122, -.014]])
EDGE = np.array([[-.176, 1.122, -.014], [-.182, 1.050, -.060], [-.165, .945, -.120], [-.115, .830, -.170], [-.030, .695, -.200], [.070, .590, -.200], [.150, .522, -.160], [.205, .478, -.125]])
IN = np.array([[-.176, 1.122, -.014], [-.150, 1.108, .050], [-.085, 1.106, .105], [.005, 1.106, .125], [.090, 1.106, .100], [.145, 1.106, .055], [.165, 1.106, .020]])
# On the shoulder: the angle over the horizon, from the neck to the arm.
RIDGE = np.array([[0, 69.], [.25, 60.], [.5, 49.], [.75, 36.], [1, 20.]])
SAG = np.array([[0, .012], [.13, .058], [.26, .130], [TURN, .185], [.50, .215], [.62, .200], [.76, .140], [.88, .065], [1.0, .0]])   # how far a thread hangs below the straight way behind


class Mantle:
    """The cloth as a function of u, from the neck to the arm, and s, from -1 at the belt in front over 0 on the shoulder to 1 at the lower edge."""
    def __init__(self, hull, arm=None):
        self.hull = hull; y = hull.heights(); th = hull.angles()
        # The old mantle is as thick as a blanket. Under the new one he has the form that his right side shows.
        D = hull.soft(np.where(y[:, None] > 1.0, np.minimum(hull.D, hull.D[:, ::-1] + .008), hull.D), 5, 8)
        self.plain = D
        # Behind, the cloth does not go into the small of the back: from the shoulder blades it hangs, more on the left where nothing holds it.
        B = D.copy() if arm is None else np.where((th > np.radians(-100)) & (y[:, None] < 1.44), np.maximum(D, np.where((th < np.radians(-35)) & (y[:, None] > 1.12), arm.D * (arm.D < .30), 0)), D); B = hull.soft(B, 4, 6); left = 1 - ease(np.degrees(th), -35, 62)
        for k in range(1, hull.H):
            if y[k] < 1.36: B[k] = np.maximum(B[k], B[k - 1] - (y[k - 1] - y[k]) * (.34 - .27 * left + 1.4 * ease(np.degrees(th), 34, 62)))
        self.behind = hull.soft(B, 3, 5)
        # Ahead it draws in from the breast to the belt, and goes down behind it. The tunic under it gives way.
        belt = hull.soft(hull.D, 3, 6)[np.argmin(np.abs(y - 1.106))]; k = np.clip((1.36 - y) / .23, 0, 1)[:, None] ** 1.2; tuck = ease(-y, -1.142, -1.112)[:, None]; self.ahead = np.where(y[:, None] < 1.36, D * (1 - k) + np.minimum(D, belt + .012) * k - .022 * tuck, D)
        self.u = np.linspace(0, 1, 193); self.s = np.linspace(-1, 1, 257); self.TH, self.HH = self.lines()
        P = place(self.TH, self.HH, self.base(self.TH, self.HH, self.s)); du = np.linalg.norm(np.gradient(P, self.u, axis=0), axis=-1); self.spread = du
        self.length = np.linalg.norm(np.diff(P, axis=1), axis=-1).sum(1)

    def lines(self):
        u = self.u; e = np.radians(np.interp(u, RIDGE[:, 0], RIDGE[:, 1])); top = place(np.full_like(u, -np.pi / 2), CORE[1] + .2 * e, .24); TH, HH = np.zeros((len(u), len(self.s))), np.zeros((len(u), len(self.s)))
        for side, ends, way in ((1, EDGE, -.30), (-1, IN, .30)):
            end = np.where(u[:, None] < TURN, along(ROUND, np.minimum(u / TURN, 1)), along(ends, np.clip((u - TURN) / (1 - TURN), 0, 1))); sag = curve(SAG, u)[:, 0] * (side > 0); t = np.linspace(0, 1, 129)[None]; far = np.abs(end[:, 0] - top[:, 0])[:, None]
            Q = top[:, None] * (1 - t[..., None]) + end[:, None] * t[..., None]; Q[..., 1] -= sag[:, None] * 4 * t * (1 - t) * (.8 + .4 * t); Q[..., 2] += way * (.35 + 1.6 * far) * (1 - (1 - t) ** 4) * (1 - t ** 2) * .62; th, h, _ = cap(Q)
            # Even steps along the cloth.
            th = np.unwrap(th, axis=1); P = place(th, h, self.base(th, h, np.full_like(th, side))); l = np.concatenate([np.zeros((len(u), 1)), np.cumsum(np.linalg.norm(np.diff(P, axis=1), axis=-1), 1)], 1); l /= l[:, -1:]
            own = np.nonzero(self.s * side >= 0)[0]
            for i in range(len(u)): TH[i, own], HH[i, own] = np.interp(np.abs(self.s[own]), l[i], th[i]), np.interp(np.abs(self.s[own]), l[i], h[i])
        return TH, HH

    def base(self, th, h, s):
        a, b = self.hull.at(self.behind, th, h), self.hull.at(self.ahead, th, h); k = ease(s, -.10, .10); r = b * (1 - k) + a * k; flank = ease(np.abs(s), .72, 1) * ease(np.degrees(th), 55, 85) * ease(h, 1.05, 1.10); return r * (1 - flank) + np.minimum(a, b) * flank + .006

    def grid(self, X, u, s):
        i, j = np.clip(u, 0, 1) * (len(self.u) - 1), (np.clip(s, -1, 1) + 1) / 2 * (len(self.s) - 1); a, b = np.minimum(np.floor(i).astype(int), len(self.u) - 2), np.minimum(np.floor(j).astype(int), len(self.s) - 2); p, q = i - a, j - b
        return X[a, b] * (1 - p) * (1 - q) + X[a + 1, b] * p * (1 - q) + X[a, b + 1] * (1 - p) * q + X[a + 1, b + 1] * p * q

    def fold(self, u, s):
        """How high the cloth stands over the body, metres, and the height that counts as a full fold there."""
        # The folds wander a little, and those of the front are not quite those of the back.
        a = np.abs(s); u = np.clip(u + .012 * np.sin(5.2 * s + 9 * u) * ease(a, .05, .4) * (1 - ease(a, .75, .97)) * np.sin(np.pi * np.clip(u, 0, 1)), 0, 1); room = self.grid(self.spread, u, s); full = .32 + .68 * ease(a, -.05, .55) ** .9; out = np.zeros_like(u)
        for k, (c, high, foot, lean, start, end) in enumerate(RIDGES):
            # On the shoulder they lie close together: a fold takes no more than its share of the cloth there.
            foot = np.minimum(foot * (.75 + .6 * a), .080 * room); d = (u - c) * room; x = np.where(d * lean > 0, d / abs(lean), d) / foot; own = .86 + .14 * np.sin(3.1 * a + 2.2 * k)
            out = np.maximum(out, 0) + np.minimum(high * full * own, 1.25 * foot) * ease(a, start, start + .25) * np.exp(-1.7 * np.abs(x) ** 1.7)
        # And the quiet cloth is not a board.
        out += .0035 * ease(a, .1, .5) * (1 + np.sin(23 * u + 5 * s + 1.3 * np.sin(7 * s)) * np.sin(9 * a + 11 * u)); flat = ease(u, 0, .022) * (1 - ease(u, .985, 1)); return out * (1 - .68 * ease(-s, .25, .85)) * flat, .036 * full * (1 - .6 * ease(-s, .25, .85))

    def at(self, u, s):
        th, h = self.grid(self.TH, u, s), self.grid(self.HH, u, s); f, high = self.fold(u, s)
        # Where it goes round his right side his arm passes: the folds lie close there, and their valleys are shallow.
        k = ease(np.degrees(th), 38, 74); r = self.base(th, h, s) + f * (1 - k) + k * np.minimum(high, .020) * (.30 + .45 * np.clip(f / np.maximum(high, .004), 0, 1))
        return place(th, h, r)


def closest(A, B, many=8, wide=.022):
    """For each place of A the nearest of B and their shares."""
    I, S = [], []
    for part in np.array_split(A, max(1, len(A) // 300)):
        d = ((part[:, None] - B[None]) ** 2).sum(-1); i = np.argpartition(d, many, 1)[:, :many]; e = np.take_along_axis(d, i, 1); w = np.exp(-(e - e.min(1, keepdims=True)) / (2 * wide ** 2)); I.append(i); S.append(w / w.sum(1, keepdims=True))
    return np.concatenate(I), np.concatenate(S)


def four(full):
    """The four strongest joints of rows of shares."""
    j = np.argsort(-full, 1)[:, :4]; w = np.take_along_axis(full, j, 1); w = w / w.sum(1, keepdims=True); return np.where(w > 0, j, 0), w


def strip(rows, columns): i = np.arange(rows * columns).reshape(rows, columns); a, b, c, d = i[:-1, :-1], i[:-1, 1:], i[1:, :-1], i[1:, 1:]; return np.concatenate([np.stack([a, c, b], -1).reshape(-1, 3), np.stack([b, c, d], -1).reshape(-1, 3)])


class Pieces:
    """Surfaces that become one mesh: places, normals, maps, weights over all joints, faces."""
    def __init__(self): self.parts = []; self.many = 0
    def add(self, X, N, UV, W, F):
        X, N = X.reshape(-1, 3), figura.unit(N.reshape(-1, 3)); s = np.cross(X[F[:, 1]] - X[F[:, 0]], X[F[:, 2]] - X[F[:, 0]]); turned = (s * N[F].mean(1)).sum(1) < 0; F = np.where(turned[:, None], F[:, ::-1], F); self.parts.append((X, N, UV.reshape(-1, 2), W.reshape(len(X), -1), F + self.many)); self.many += len(X)
    def all(self): return [np.concatenate(e) for e in zip(*self.parts)]


# ---- maps

RUST, WORN = np.array([112, 64, 46.]), np.array([142, 88, 66.])                # a dark brick red: a seventh of the light of the linen beside it


def wool(seed, high, mm, edge):
    """Colour, normal and roughness of a piece: `high` is how far each place stands up in its fold (0 to 1), `mm` millimetres of a pixel, `edge` metres to the next free edge."""
    h, w = high.shape; rng = np.random.default_rng(seed); g = lambda tall, wide: noise(rng, h, w, max(1.2, tall / mm[1]), max(1.2, wide / mm[0]))
    warp = g(1.6, 26) + .6 * g(3, 90); weft = g(26, 1.6) + .6 * g(80, 3); slub = np.maximum(0, g(2.4, 24) - 1.6) + np.maximum(0, g(20, 2.4) - 1.7); thread = .5 * warp + .5 * weft + slub; crush = g(26, 60) + .7 * g(16, 24) + .6 * g(40, 170); age = .6 * g(160, 220) + .4 * g(50, 70)
    # Against the cloth around it: a crest stands over it, a fold lies under it, and quiet cloth does neither.
    n = max(2, int(17 / mm[1])); round_ = high
    for _ in range(3): q = np.concatenate([np.repeat(round_[:1], n + 1, 0), round_, np.repeat(round_[-1:], n, 0)]).cumsum(0); round_ = (q[2 * n + 1:] - q[:-2 * n - 1]) / (2 * n + 1)
    over = high - round_
    c = RUST[None, None] * (1 + .045 * thread + .055 * age - .03 * crush)[..., None]
    # Worn and bleached where the cloth stands out and at its edges; deep and a little darker where it lies in.
    worn = np.clip(ease(over, .06, .42) * (.75 + .25 * age), 0, 1.2); rim = np.exp(-(edge / .010) ** 2) * (.7 + .3 * weft.clip(-1, 1)); pale = np.clip(.34 * worn + .55 * rim, 0, 1)[..., None]; c = c * (1 - pale) + WORN * (1 + .05 * thread)[..., None] * pale
    valley = ease(-over, .04, .34); c = c * (1 - .34 * valley)[..., None] ** np.array([.9, 1., 1.1])
    lie = thread * .10e-3 + crush * .75e-3 + rim * .5e-3; gx = (np.roll(lie, -1, 1) - np.roll(lie, 1, 1)) / (2e-3 * mm[0]); gy = np.gradient(lie, axis=0) / (1e-3 * mm[1]); n = np.stack([-gx, gy, np.ones_like(gx)], -1); n /= np.linalg.norm(n, axis=-1, keepdims=True)
    r = np.clip(222 + 6 * thread + 4 * age, 0, 255); orm = np.stack([255 * (1 - .35 * valley), r, np.zeros_like(r)], -1); return [np.clip(v, 0, 255).astype(np.uint8) for v in (c, n * 127.5 + 127.5, orm)]


# Where the pieces lie in the strip, in pixels of 4096: the great cloth, the end in front, the sash, the threads of tassels and fringe.
GREAT, END, SASH, YARN = (0, 3120), (3136, 3680), (3696, 3920), (3936, 4096)


def painted(cloth, end, linen):
    tall = int(round(STRIP * 4096)); out = [np.zeros((tall, 4096, 3), np.uint8) for _ in range(3)]
    def lay(at, pictures):
        for o, p in zip(out, pictures): o[:, at[0]:at[1]] = p
    w = GREAT[1] - GREAT[0]; u, s = np.meshgrid((np.arange(tall) + .5) / tall, (np.arange(w) + .5) / w * 2 - 1, indexing='ij'); f, high = cloth.fold(u, s); wide = cloth.spread.mean(0); girth = np.interp(s, cloth.s, wide); edge = np.minimum(np.minimum(u, 1 - u) * girth, np.where((s > 0) & (u > TURN), (1 - s) * 1.1, 9)); lay(GREAT, wool(41, np.clip(f / np.maximum(high, .004), 0, 1.1), (2700 / w, 700 / tall), edge))
    w = END[1] - END[0]; u, s = np.meshgrid((np.arange(tall) + .5) / tall, (np.arange(w) + .5) / w, indexing='ij'); f, high = end.fold(u, s); lay(END, wool(43, np.clip(f / high, 0, 1), (end.LONG * 1000 / w, 260 / tall), np.minimum(np.minimum(u, 1 - u) * .22, (1 - s) * end.LONG)))
    # The sash is his old one in colour: raw linen, laid in creases along itself.
    w = SASH[1] - SASH[0]; rng = np.random.default_rng(5); y = noise(rng, tall, w, 40, 2.2) + .7 * noise(rng, tall, w, 70, 7); t = noise(rng, tall, w, 1.3, 9) + noise(rng, tall, w, 9, 1.3); c = np.array(linen)[None, None] * (.93 + .05 * y + .03 * t)[..., None]; gx = np.gradient(y * .55 + t * .12, axis=1); gy = np.gradient(y * .55 + t * .12, axis=0); n = np.stack([-gx, gy, np.ones_like(gx)], -1); n /= np.linalg.norm(n, axis=-1, keepdims=True); lay(SASH, [np.clip(v, 0, 255).astype(np.uint8) for v in (c, n * 127.5 + 127.5, np.stack([np.clip(245 + 12 * y, 0, 255), np.full_like(y, 215), 0 * y], -1))])
    w = YARN[1] - YARN[0]; rng = np.random.default_rng(7); y = noise(rng, tall, w, 1.4, 30); c = (RUST * .92)[None, None] * (1 + .16 * y)[..., None]; gy = np.gradient(y * .9, axis=0); n = np.stack([0 * gy, gy, np.ones_like(gy)], -1); n /= np.linalg.norm(n, axis=-1, keepdims=True); lay(YARN, [np.clip(v, 0, 255).astype(np.uint8) for v in (c, n * 127.5 + 127.5, np.stack([np.full_like(y, 235), np.full_like(y, 225), 0 * y], -1))])
    return out


def on(at, u, s, S):
    """A place of the strip as map coordinates: u across it from the top, s along it, both from 0 to 1."""
    top = 1 - linho.STRIP - STRIP; m = 2.5 / S; return np.stack([(at[0] + 3 + s * (at[1] - at[0] - 6)) / 4096, top + m + u * (STRIP - 2 * m)], -1)


class End:
    """The end that hangs from the belt in front, gathered at the top: u across, s down. Far enough to the middle that nobody sees it from behind."""
    LONG = .52; RIDGES = np.array([[.16, .014, .035], [.56, .026, .050], [.86, .012, .030]])
    def __init__(self, hull, cloth): self.hull, self.cloth = hull, cloth; self.D = hull.soft(hull.D, 6, 7)
    def fold(self, u, s):
        full = .30 + .70 * ease(s, .05, .8); wide = .092 + .062 * ease(s, 0, .9); return sum(h * full * np.exp(-1.7 * np.abs((u - c) * wide / (f * (.55 + .45 * s))) ** 1.7) for c, h, f in self.RIDGES) + .002, .024 * full
    def at(self, u, s):
        x = -.022 + u * .092 + (u - .42) * .062 * ease(s, 0, .9) + .008 * np.sin(3 * s); y = 1.100 - s * self.LONG * (.90 + .16 * u); th = np.pi - np.arcsin(np.clip(x / .15, -1, 1)); th = np.where(th > np.pi, th - 2 * np.pi, th)
        th = -np.pi + np.arcsin(np.clip(x / .165, -1, 1)); r = self.hull.at(self.D, th, y); belt = self.hull.at(self.hull.D, th, np.full_like(y, 1.106)) - .010; k = ease(-y, -1.100, -1.04); return place(th, y, np.where(y > 1.04, np.minimum(belt, r + .004) * (1 - k) + (r + .009) * k, r + .009) + self.fold(u, s)[0])


# ---- the figure

def scraps(P, F, gone, few=60):
    """Faces that hang together with fewer than so many others once the rest is gone."""
    _, same = np.unique(P.round(5), axis=0, return_inverse=True); G = same.reshape(-1)[F]; group = np.arange(G.max() + 1); left = np.nonzero(~gone)[0]
    while True:
        least = group[G[left]].min(1); new = group.copy(); [np.minimum.at(new, G[left, k], least) for k in range(3)]; new = new[new]
        if (new == group).all(): break
        group = new
    many = np.bincount(group[G[left, 0]], minlength=len(group)); out = np.zeros(len(F), bool); out[left] = many[group[G[left, 0]]] < few; return out


def weave(source, target, level, pictures, end='webp'):
    fig = figura.Figure(source); names = np.array([fig.name(j) for j in fig.skin]); stand = fig.standing('walk'); P, N = fig.posed(stand); F = fig.F; hips = fig.find('Hips'); lift = fig.world(fig.rest())[hips][1, 3] - fig.world(stand)[hips][1, 3]; P[:, 1] += lift; maps = [pictures.read(*fig.picture(k)) for k in ('colour', 'normal', 'orm')]; S = maps[0].shape[0]
    def share(*a): m = np.array([any(n.startswith(x) or n.endswith(x) for x in a) for n in names]); return (m[fig.J] * fig.W).sum(1)
    hands = share(*[n for n in names if 'Hand' in n]); limb = np.maximum(share('LeftForeArm', 'RightForeArm', 'cloth_sleeve'), hands); upper = share('LeftArm', 'RightArm'); head = share('Head', 'Neck', 'hair_', 'face_'); ends, robe = share('cloth_mantle'), share('cloth_tunic')
    mid = fig.UV[F].mean(1) % 1; look = np.mean([maps[0][(q[:, 1] * S).astype(int) % S, (q[:, 0] * S).astype(int) % S].astype(float) for q in [mid] + [mid * .6 + (fig.UV[F[:, k]] % 1) * .4 for k in range(3)]], 0)
    solid = (limb[F].max(1) < .2) & (head[F].max(1) < .5) & (ends[F].max(1) < .02) & (P[F][:, :, 1].max(1) > .3)
    hull = Hull(P, F[solid & (upper[F].max(1) < .97)]); arm = Hull(P, F[(P[F][:, :, 0].min(1) > .12) & (P[F][:, :, 1].min(1) > 1.10) & (P[F][:, :, 2].mean(1) < -.02) & (head[F].max(1) < .2) & (ends[F].max(1) < .02)]); arm.D = np.where(arm.seen, arm.D, 0); cloth = Mantle(hull, arm); front = End(hull, cloth)

    across, behind, ahead = SIZE[level]; e = np.linspace(0, 1, 2001); dense = 1 + sum(2.4 * min(1, k[1] / .034) * np.exp(-((e - k[0]) / .034) ** 2) for k in RIDGES); dense = np.concatenate([[0], np.cumsum(dense[1:] + dense[:-1])]); u = np.interp(np.linspace(0, 1, across + 1), dense / dense[-1], e); sb, sf = np.linspace(0, 1, behind + 1) ** .92, np.linspace(0, 1, ahead + 1); s = np.concatenate([-sf[:0:-1], sb]); U, V = np.meshgrid(u, s, indexing='ij')
    def faced(at, U, V, lo, d=.004): return figura.unit(np.cross(at(np.clip(U + d, 0, 1), V) - at(np.clip(U - d, 0, 1), V), at(U, np.clip(V + d, lo, 1)) - at(U, np.clip(V - d, lo, 1))))
    def outwards(X, n): out = figura.unit(X - place(*cap(X)[:2], cap(X)[2] - .01)); return n * np.sign((n * out).sum(-1).mean())
    X = cloth.at(U, V); normal = outwards(X, faced(cloth.at, U, V, -1))
    UE, VE = np.meshgrid(np.linspace(0, 1, 3 * across // 10 + 1), np.linspace(0, 1, dict(perto=15, medio=8, longe=6)[level]), indexing='ij'); XE = front.at(UE, VE); NE = outwards(XE, faced(front.at, UE, VE, 0))
    print('  manto', X.shape, 'comprimento', np.round(cloth.length[::48], 2))

    # What the new cloth covers of the old figure goes, what lies near its edge goes in under it.
    th, h, r = cap(P); new = Hull.__new__(Hull); G = strip(*U.shape); T = X.reshape(-1, 3); D = np.zeros((hull.H, hull.W)); TH, HH, RR = cap(T); t = TH[G]; t = np.where(t - t[:, :1] > np.pi, t - 2 * np.pi, np.where(t - t[:, :1] < -np.pi, t + 2 * np.pi, t)); x = (t + np.pi) / (2 * np.pi) * hull.W; y = (hull.hi - HH[G]) / (hull.hi - hull.lo) * hull.H
    def put(i, rr, c, w): np.maximum.at(D, (rr, c % hull.W), w @ RR[G[i % len(G)]])
    raster(np.concatenate([x, x + hull.W, x - hull.W]), np.concatenate([y] * 3), hull.W, hull.H, put); cover = D > 0; deep = cover.copy()
    for _ in range(4): deep = deep & np.roll(deep, 1, 1) & np.roll(deep, -1, 1) & np.roll(deep, 1, 0) & np.roll(deep, -1, 0)
    i, j = np.clip(((hull.hi - h) / (hull.hi - hull.lo) * hull.H).astype(int), 0, hull.H - 1), ((th + np.pi) / (2 * np.pi) * hull.W).astype(int) % hull.W; least = D.copy(); least[~cover] = 9
    for _ in range(2): least = np.min([least] + [np.roll(least, a, b) for a, b in ((1, 0), (-1, 0), (1, 1), (-1, 1))], 0)
    skull = share('Head', 'hair_', 'face_'); trunk = (limb < .05) & (np.where(cover[i, j], skull, head) < .5) & (robe < .02) & (h > .9); red = (look[:, 0] > 1.75 * look[:, 1]) & (robe[F].max(1) < .02) & (limb[F].max(1) < .3) & (head[F].max(1) < .5) & (P[F][:, :, 1].min(1) > .3) & (P[F][:, :, 0].mean(1) > -.01); own = np.zeros(len(P), bool); own[F[red]] = True
    # His left arm swings forward under the front edge: there the sleeve lies a thumb deep, or it comes out through the cloth.
    swings = (upper > .2) & cover[i, j] & (np.abs(th + 1.65) < .40) & (h > 1.29)
    held = np.interp(np.degrees(th), HELD[:, 0], HELD[:, 1]) + .04; low = np.minimum(r, least[i, j] - np.where(swings, .042, np.where(own | (np.abs(th - 1.5) < .5) | (upper > .2), .018, .007))); move = trunk & (low < r) & (least[i, j] < 9) & (r - low < .09); low = np.where(move, np.maximum(low, .06), r); P2 = P.copy(); P2[move] = place(th[move], h[move], low[move])
    # His old faces are long: between corners that lie deep enough they can still cross a valley of the cloth.
    many = F[trunk[F].all(1) & cover[i, j][F].any(1) & (upper[F].max(1) < .6)]; dots = np.array([(a, b, 5 - a - b) for a in range(6) for b in range(6 - a)]) / 5
    for _ in range(12):
        q = np.einsum('dk,fkx->fdx', dots, P2[many]); tq, hq, rq = cap(q); iq, jq = np.clip(((hull.hi - hq) / (hull.hi - hull.lo) * hull.H).astype(int), 0, hull.H - 1), ((tq + np.pi) / (2 * np.pi) * hull.W).astype(int) % hull.W
        much = np.clip(rq - least[iq, jq] + .008, 0, .03) * (least[iq, jq] < 9) * (rq - least[iq, jq] < .06); need = np.zeros(len(P)); [np.maximum.at(need, many[:, k], (much * (dots[None, :, k] > .15)).max(1)) for k in range(3)]; need *= cover[i, j]
        if need.max() < .001: break
        low = np.maximum(low - need, .06); move = move | (need > 0); P2[move] = place(th[move], h[move], low[move])
    pokes = own & cover[i, j] & (r > least[i, j] - .010) & ~move; gone = (ends[F].max(1) > .02) | red & (pokes[F].any(1) | (h[F].max(1) > 1.50)) | red & deep[i, j][F].all(1) | red & (P[F][:, :, 1].max(1) < 1.095) | (trunk[F].all(1) & deep[i, j][F].all(1) & (h[F].min(1) > held[F].max(1) - np.where(th[F].min(1) > .35, .035, 0)) & (upper[F].max(1) < .85))
    # Behind his right armpit, where the arm stirs both, one corner deep under the cloth is enough.
    gone |= trunk[F].all(1) & cover[i, j][F].all(1) & deep[i, j][F].any(1) & (th[F].min(1) > .45) & (th[F].max(1) < 1.25) & (h[F].min(1) > 1.19) & (upper[F].max(1) < .5)
    # In his left armpit pieces of the old tunic stand on edge before the shirt that is made below, and catch no light.
    gone |= trunk[F].all(1) & (th[F].max(1) < -1.40) & (th[F].min(1) > -2.15) & (h[F].min(1) > 1.08) & (h[F].max(1) < 1.36) & (upper[F].max(1) < .55)
    # At the neck there are scraps of it that go with his head, and would come up through the cloth when he looks round.
    side = (P[F][:, :, 0].min(1) > .03) & (P[F][:, :, 1].max(1) < 1.54); under = (cover[i, j] & ((r < least[i, j] + .002) | move))[F]; gone |= side & (under.all(1) & deep[i, j][F].all(1) | under.any(1) & (look[:, 0] > 1.5 * look[:, 1])); gone |= (look[:, 0] > 1.6 * look[:, 1]) & (robe[F].max(1) < .02) & (hands[F].max(1) < .02) & (share('hair_', 'face_')[F].max(1) < .3) & (P[F][:, :, 0].mean(1) > .02) & (P[F][:, :, 1].min(1) > 1.09) & (P[F][:, :, 1].max(1) < 1.56) & cover[i, j][F].any(1)
    gone &= ~(fig.UV[F][:, :, 1] > 1 - linho.STRIP).all(1)   # the skirt stays whole: the mantle swings away from it when he turns
    gone |= scraps(P, F, gone) & (P[F][:, :, 0].mean(1) > .02) & (P[F][:, :, 1].min(1) > 1.09) & (P[F][:, :, 1].max(1) < 1.56); print('  velho manto fora', int((gone & red).sum()), 'de', int(red.sum()), 'faces; túnica coberta', int((gone & ~red).sum()), 'empurrados', int(move.sum()))

    # How ribs, shoulder and hips take the cloth along: as the clothes under it, evened out over the cloth.
    names1 = np.array([n if not n.startswith('cloth_') and not n.endswith(('UpLeg', 'Leg')) else 'Hips' for n in names]); kinds = np.unique(names1[np.unique(fig.J[trunk])]); at = np.full(len(names), -1)
    for k, n in enumerate(kinds): at[names1 == n] = k
    full = np.zeros((len(P), len(kinds)))
    for k in range(4): ok = at[fig.J[:, k]] >= 0; full[np.nonzero(ok)[0], at[fig.J[ok, k]]] += fig.W[ok, k]
    base = np.nonzero(trunk & (ends < .02) & (full.sum(1) > .9))[0]
    def carried(X, grid=None, arm=True):
        I, w = closest(X.reshape(-1, 3), P[base]); W = (full[base][I] * w[..., None]).sum(1); _, h, _ = cap(X.reshape(-1, 3)); spine = list(kinds).index('Spine2')
        for n, k in (('RightArm', 0 * h), ('RightShoulder', 0 * h), ('LeftArm', .6 * ease(h, 1.30, 1.43)), ('Neck', 0 * h), ('Head', 0 * h)):
            if n in kinds: q = list(kinds).index(n); W[:, spine] += W[:, q] * (1 - k); W[:, q] *= k
        W = W / W.sum(1, keepdims=True)
        # Under his right arm the cloth goes a part of the way with it: left behind, its folds would come out through the sleeve that swings back.
        if arm and 'RightArm' in kinds: th, h, _ = cap(X.reshape(-1, 3)); k = (.38 * ease(np.degrees(th), 5, 62) * (1 - ease(np.degrees(th), 66, 92)) * ease(h, 1.06, 1.20))[:, None]; W = W * (1 - k); W[:, list(kinds).index('RightArm')] += k[:, 0]
        if grid is None: return W
        W = W.reshape(*grid, -1)
        for _ in range(int(3 * (across / 4) ** 2) + 1): W = np.pad(W, ((1, 1), (1, 1), (0, 0)), mode='edge'); W = (W[1:-1, 1:-1] * 2 + W[:-2, 1:-1] + W[2:, 1:-1] + W[1:-1, :-2] + W[1:-1, 2:]) / 6
        return W

    # The tunic just under the cloth goes where the cloth goes: held by his arm it would come through at the armpit.
    inner, ring_ = np.zeros(cover.shape), cover.copy()
    for _ in range(6): ring_ = ring_ & np.roll(ring_, 1, 1) & np.roll(ring_, -1, 1) & np.roll(ring_, 1, 0) & np.roll(ring_, -1, 0); inner += ring_ / 6
    like = np.nonzero(trunk & (inner[i, j] > 0) & (h > held) & (r < least[i, j] + .03) & (full.sum(1) > .9))[0]; k = inner[i[like], j[like]][:, None]; both, there = four(full[like] * (1 - k) + carried(P2[like]) * k); spot = np.array([next(q for q, n in enumerate(names) if n == e) for e in kinds]); JF, WF = fig.J.copy(), fig.W.copy(); JF[like], WF[like] = spot[both], there; print('  túnica que vai com o manto', len(like))

    linen = np.median(look[trunk[F].all(1) & ~red & (h[F].min(1) > 1.2)], 0); print('  linho', linen.round())
    ring = dict(perto=44, medio=24, longe=12)[level]; prof = np.array([[1.131, -.008], [1.127, .005], [1.117, .010], [1.107, .005], [1.097, .010], [1.086, .006], [1.081, -.008]])[slice(None) if level == 'perto' else [0, 1, 5, 6]]; ta, pk = np.meshgrid(np.linspace(-np.pi, np.pi, ring + 1), np.arange(len(prof)), indexing='ij'); tb = ta % (2 * np.pi) - np.pi; around = hull.soft(hull.D, 3, 6)
    sash = lambda t: place(t, prof[pk, 0] + .004 * np.sin(2 * t + .6), hull.at(around, t, np.full_like(t, 1.106)) + prof[pk, 1]); XS = sash(tb); jj = ((tb + np.pi) / (2 * np.pi) * hull.W).astype(int) % hull.W; ii = np.clip(((hull.hi - prof[pk, 0]) / (hull.hi - hull.lo) * hull.H).astype(int), 0, hull.H - 1); XS = place(tb, XS[..., 1], np.where((np.abs(tb) < 2.0) & (least[ii, jj] < 9), np.minimum(cap(XS)[2], least[ii, jj] - .010), cap(XS)[2])); NS = XS - place(tb, np.full_like(tb, 1.106), np.full_like(tb, .02)); NS[..., 1] = (prof[pk, 0] - 1.106) * 3.; NS = figura.unit(NS); XS[-1], NS[-1] = XS[0], NS[0]

    # The old figure is one skin over everything: where the old mantle lay there never was a tunic. This is the piece of it that one sees past his left arm.
    wide, tall = dict(perto=(26, 13), medio=(14, 8), longe=(8, 5))[level]; tp, hp = np.meshgrid(np.radians(np.linspace(-172, -8, wide)), np.linspace(1.095, 1.50, tall), indexing='ij'); ip, jp = np.clip(((hull.hi - hp) / (hull.hi - hull.lo) * hull.H).astype(int), 0, hull.H - 1), ((tp + np.pi) / (2 * np.pi) * hull.W).astype(int) % hull.W
    shirt = lambda t, y: np.minimum(hull.at(cloth.plain, t, y) - .004, np.where(least[ip, jp] < 9, least[ip, jp] - .012, 9)); XP = place(tp, hp, shirt(tp, hp)); NP = figura.unit(XP - place(tp, hp, np.full_like(tp, .02)))

    # Joints: a grid that hangs plumb, from where the cloth leaves the body to its lower edge.
    body, slots = linho.without(fig, {n for n in (fig.nodes[j]['name'] for j in fig.skin) if n.startswith('cloth_mantle')}); stand = body.standing('walk'); world = body.world(stand); rowsE = np.linspace(0, 1, 65); hem = cap(cloth.at(np.linspace(TURN, 1, 65), np.ones(65))); order = np.argsort(hem[0]); hemAt = lambda a: np.interp(a, hem[0][order], hem[1][order]); heldAt = lambda a: np.interp(np.degrees(a), HELD[:, 0], HELD[:, 1])
    smooth = hull.soft(Hull.filled(D), 3, 5); middle = (smooth + hull.filled(D)) / 2; W0 = carried(X, U.shape); extra = []; parents = []; lo, hi = np.radians(HELD[0, 0]), np.radians(HELD[-1, 0])
    def local(parent, p, up, back):
        up = figura.unit(up); right = figura.unit(np.cross(up, back)); back = np.cross(right, up); m = np.eye(4); m[:3, :3] = np.stack([right, up, back], -1); m[:3, 3] = p - [0, lift, 0]; m = np.linalg.inv(world[parent]) @ m; r = m[:3, :3] * np.linalg.norm(world[parent][:3, 0]); tr = np.trace(r); w = np.sqrt(max(0, 1 + tr)) / 2
        z = np.array([np.copysign(np.sqrt(max(0, 1 + 2 * r[i, i] - tr)) / 2, r[(i + 2) % 3, (i + 1) % 3] - r[(i + 1) % 3, (i + 2) % 3]) for i in range(3)]); return m[:3, 3], figura.unit(np.concatenate([z, [w]]))
    def joints(name, places, parent):
        """`places` are (columns, rows + 1, 3); the first row is held and has none."""
        C, R = places.shape[:2]
        for c in range(C):
            for q in range(1, R):
                up = places[c, q - 1] - places[c, min(q + 1, R - 1)]; side = places[min(c + 1, C - 1), q] - places[max(c - 1, 0), q]; out = np.cross(side, up); out = out if out @ (places[c, q] * [1, 0, 1]) > 0 else -out; extra.append((f'{name}_{c:02d}_{q}', parent[c], *local(parent[c], places[c, q], up, out)))
    a = np.linspace(lo, hi, COLUMNS)[:, None]; k = np.arange(ROWS + 1)[None] / ROWS; high = heldAt(a) + (hemAt(a) - heldAt(a)) * k; a = np.broadcast_to(a, high.shape); grid = place(a, high, hull.at(middle, a, high)); near, _ = closest(grid[:, 0], T, 3); lead = W0.reshape(len(T), -1)[near].mean(1)
    # The arm does not hold what hangs on the back.
    for q, n in enumerate(kinds):
        if 'Arm' in n or 'Shoulder' in n: lead[:, q] = 0
    carrier = [body.find(kinds[q]) for q in lead.argmax(1)]; print('  presas em', [str(kinds[q]) for q in lead.argmax(1)]); joints('cloth_mantle_back', grid, carrier)
    fc, fr = FRONT; ce, re = np.meshgrid(np.linspace(0, 1, fc), np.linspace(.16, 1, fr + 1), indexing='ij'); gridE = np.stack([front.at(np.clip(ce + d, 0, 1), re) for d in (-.12, -.06, 0, .06, .12)]).mean(0); joints('cloth_mantle_front', gridE, [body.find('Hips')] * fc)

    # Weights over all joints of the new figure.
    M = len(body.skin); every = M + len(extra); to = [next(q for q, j in enumerate(body.skin) if body.name(j) == n) for n in kinds]
    def spread(W, dyn, first, C, R, col, row):
        """The body's share, and what the grid of joints takes of it: `col` and `row` count in joints, row 0 is held."""
        n = len(col); A = np.zeros((n, every)); A[:, to] = W.reshape(n, -1) * (1 - dyn)[:, None]; c0, r0 = np.clip(np.floor(col).astype(int), 0, C - 2), np.clip(np.floor(row).astype(int), 1, R - 1); cf, rf = np.clip(col - c0, 0, 1), np.clip(row - r0, 0, 1); q = np.arange(n)
        for dc, dr, w in ((0, 0, (1 - cf) * (1 - rf)), (1, 0, cf * (1 - rf)), (0, 1, (1 - cf) * rf), (1, 1, cf * rf)): np.add.at(A, (q, first + (c0 + dc) * R + r0 + dr - 1), w * dyn)
        return A
    vt, vh, _ = cap(T); sv = V.reshape(-1); row = (heldAt(vt) - vh) / np.maximum(heldAt(vt) - hemAt(vt), .05) * ROWS; dyn = ease(row, .0, 1.) * ease(sv, .02, .12) * (1 - ease(np.degrees(vt), HELD[-1, 0], HELD[-1, 0] + 26)) * (sv > 0); A = spread(W0, dyn, M, COLUMNS, ROWS, (vt - lo) / (hi - lo) * (COLUMNS - 1), row)
    w = np.zeros((UE.size, len(kinds))); w[:, list(kinds).index('Hips')] = 1; rowE = (VE.reshape(-1) - .16) / .84 * fr; loose = ease(rowE, 0, 1); AE = spread(w, loose, M + COLUMNS * ROWS, fc, fr, UE.reshape(-1) * (fc - 1), rowE)
    # Just under the belt the end lies on the skirt and goes where that goes: held by the hips alone, the skirt would swell through it.
    skirt = np.nonzero(robe > .5)[0]; I, near_ = closest(XE.reshape(-1, 3), P[skirt]); under = np.zeros_like(AE); q = np.arange(len(I))
    for a in range(I.shape[1]):
        for b in range(4): np.add.at(under, (q, slots[fig.J[skirt[I[:, a]], b]]), near_[:, a] * fig.W[skirt[I[:, a]], b])
    AE[:, to] -= w * (1 - loose)[:, None]; AE += under * (1 - loose)[:, None]

    pieces = Pieces(); pieces.add(X, normal, on(GREAT, U, (V + 1) / 2, S), A, G); pieces.add(XE, NE, on(END, UE, VE, S), AE, strip(*UE.shape))
    # It hangs free, and the sun falls on its inner side as well. The game takes the back of a face for the inside of a robe, so here it has a face of its own.
    pieces.add(XE - NE * .003, -NE, on(END, UE, VE, S), AE, strip(*UE.shape))
    AS = np.zeros((XS.size // 3, every)); AS[:, to] = carried(XS, XS.shape[:2]).reshape(-1, len(kinds)); pieces.add(XS, NS, on(SASH, np.linspace(0, 1, ring + 1)[:, None] * np.ones(len(prof)), np.linspace(0, 1, len(prof))[None] * np.ones((ring + 1, 1)), S), AS, strip(*XS.shape[:2]))
    AP = np.zeros((XP.size // 3, every)); AP[:, to] = carried(XP, XP.shape[:2], False).reshape(-1, len(kinds)); pieces.add(XP, NP, on(SASH, np.linspace(0, 1, wide)[:, None] * np.ones(tall), np.linspace(0, 1, tall)[None] * np.ones((wide, 1)), S), AP, strip(*XP.shape[:2]))
    def rim(X, N, UV, A, inwards):
        """The edge of a cloth is turned in: a narrow face across its thickness and one behind it."""
        t = figura.unit(inwards - (inwards * N).sum(-1, keepdims=True) * N); rows = [(X, N), (X - N * .0035 - t * .0008, -t - N * .3)] + ([(X - N * .0045 + t * .014, -N)] if level != 'longe' else []); n = len(rows)
        for a, b in zip(rows[:-1], rows[1:]): pieces.add(np.stack([a[0], b[0]]), np.stack([b[1], b[1]]), np.stack([UV, UV]), np.stack([A, A]), strip(2, len(X)))
    g = A.reshape(*U.shape, -1); uv = on(GREAT, U, (V + 1) / 2, S); free = np.nonzero(u > TURN - .02)[0]
    rim(X[0], normal[0], uv[0], g[0], X[2] - X[0]); rim(X[-1], normal[-1], uv[-1], g[-1], X[-3] - X[-1]); rim(X[free, -1], normal[free, -1], uv[free, -1], g[free, -1], X[free, -2] - X[free, -1])
    gE = AE.reshape(*UE.shape, -1); uE = on(END, UE, VE, S); rim(XE[:, -1], NE[:, -1], uE[:, -1], gE[:, -1], XE[:, -2] - XE[:, -1]); rim(XE[0], NE[0], uE[0], gE[0], XE[1] - XE[0]); rim(XE[-1], NE[-1], uE[-1], gE[-1], XE[-2] - XE[-1])

    # Tassels at the free corners, and threads that have come out of the lower edges.
    rng = np.random.default_rng(11); sides = dict(perto=8, medio=5, longe=3)[level]
    def tassel(p, n, w):
        turn = np.linspace(0, 2 * np.pi, sides + 1); shape = np.array([[0, .0016], [.016, .0022], [.020, .0062], [.028, .0070], [.034, .0042], [.040, .0058], [.082, .0100], [.083, .002]])[slice(None) if level == 'perto' else [0, 1, 3, 4, 6, 7]]; d = figura.unit(np.array([0, -1., 0]) + .10 * n); a = figura.unit(np.cross(d, n)); b = np.cross(d, a); y = np.array([[p + d * (l - .004) + (a * np.cos(q) + b * np.sin(q)) * z for l, z in shape] for q in turn]); out = np.array([[a * np.cos(q) + b * np.sin(q) - d * .2 for _ in shape] for q in turn])
        i, l = np.meshgrid(turn / 6.3, shape[:, 0] / .084, indexing='ij'); pieces.add(y, out, on(YARN, i, l, S), np.broadcast_to(w, (y.size // 3, every)), strip(sides + 1, len(shape)))
    tassel(X[-1, -1], normal[-1, -1], g[-1, -1]); tassel(XE[0, -1], NE[0, -1], gE[0, -1]); tassel(XE[-1, -1], NE[-1, -1], gE[-1, -1])
    if level == 'perto':
        def fringe(X, N, A, inwards):
            l = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(X, axis=0), axis=1))]); at = np.arange(.006, l[-1] - .006, .0062); at = at + rng.uniform(-.0025, .0025, len(at)); k = np.interp(at, l, np.arange(len(l))); i = np.minimum(k.astype(int), len(X) - 2); f = (k - i)[:, None]; mix = lambda Q: Q[i] * (1 - f) + Q[i + 1] * f; p, n, t = mix(X), figura.unit(mix(N)), figura.unit(mix(-inwards)); side = figura.unit(np.cross(n, t)); long = rng.gamma(4, .0033, (len(at), 1)).clip(.005, .030); thick = rng.uniform(.0009, .0018, (len(at), 1)); way = figura.unit(t + side * rng.normal(0, .35, (len(at), 1)) + n * rng.normal(0, .25, (len(at), 1)) + np.array([0, -.35, 0])); q = np.stack([p - side * thick - t * .002, p + side * thick - t * .002, p + way * long], 1)
            uv = on(YARN, np.stack([k % 1, k % 1, k % 1], 1), np.tile([[.1, .1, .9]], (len(at), 1)), S); pieces.add(q, np.repeat(n[:, None], 3, 1), uv, np.repeat(mix(A)[:, None], 3, 1), np.arange(3 * len(at)).reshape(-1, 3))
        fringe(X[free, -1], normal[free, -1], g[free, -1], X[free, -2] - X[free, -1]); fringe(XE[:, -1], NE[:, -1], gE[:, -1], XE[:, -2] - XE[:, -1])
    XX, NN, UVN, WW, FN = pieces.all(); JN, WN = four(WW)

    # Back to the bind pose, into the space of the file.
    full_ = figura.grown(body, extra); bones = full_.bones({**{i: (q['t'], q['r'], q['s']) for i, q in enumerate(full_.nodes)}, **stand}); m = np.linalg.inv(np.einsum('vk,vkij->vij', WN, bones[JN])); XX = XX - [0, lift, 0]; PN = np.einsum('vij,vj->vi', m[:, :3, :3], XX) + m[:, :3, 3]; NN = figura.unit(np.einsum('vij,vj->vi', m[:, :3, :3], NN))
    # What was pushed in of the old one goes the same way back.
    # What was pushed in, and also what only got other weights: with those its old place in the cut is another place on him, up to 3 cm out through the mantle.
    put = move.copy(); put[like] = True; old = figura.unit(fig.N); m = np.linalg.inv(np.einsum('vk,vkij->vij', WF[put], fig.bones(fig.standing('walk'))[JF[put]])); PO = fig.P.copy(); PO[put] = np.einsum('vij,vj->vi', m[:, :3, :3], P2[put] - [0, lift, 0]) + m[:, :3, 3]
    old[put] = figura.unit(np.einsum('vij,vj->vi', m[:, :3, :3], N[put]))
    m = np.einsum('vk,vkij->vij', WF, fig.bones(fig.standing('walk'))[JF]); slip = np.linalg.norm(np.einsum('vij,vj->vi', m[:, :3, :3], PO) + m[:, :3, 3] + [0, lift, 0] - P2, axis=1)[F[~gone]].max(); assert slip < .001, f'a corner of the tunic stands {slip * 1000:.1f} mm from its place'
    F1 = F[~gone]; used = np.unique(F1); to_ = np.full(len(P), -1); to_[used] = np.arange(len(used)); F1 = to_[F1]; J1 = slots[JF[used]]; J1 = np.where(J1 < 0, body.slot('Hips'), J1); UV1 = fig.UV[used]; skirt = UV1[:, 1] > 1 - linho.STRIP

    # Maps: the scraps of the old mantle that still show are linen like the tunic, the islands move together, and the strips go below them.
    rest = np.zeros((S, S), bool); keepRed = (F[red & ~gone])
    if len(keepRed):
        z = (fig.UV[keepRed] % 1) * S; raster(z[..., 0], z[..., 1], S, S, lambda i, a, b, w: rest.__setitem__((a, b), True))
        for _ in range(3): rest = rest | np.roll(rest, 1, 0) | np.roll(rest, -1, 0) | np.roll(rest, 1, 1) | np.roll(rest, -1, 1)
        c = maps[0].astype(float); is_ = rest & (c[..., 0] > 1.5 * c[..., 1]); maps[0] = maps[0].copy(); maps[0][is_] = np.clip(linen * np.clip(c[is_].max(-1, keepdims=True) / np.median(c[is_].max(-1)), .75, 1.1), 0, 255)
    own = ~skirt[F1].any(1); room = int(np.floor(512 * (1 - linho.STRIP - STRIP))) - 1; moved, copies = linho.packed(UV1, F1[own], room=room); UV2 = np.where(skirt[:, None], UV1, moved); out = []; paint = painted(cloth, front, linen)
    for old_, strip_, fill, quality in zip(maps, paint, ((200, 178, 150), (128, 128, 255), (255, 220, 0)), (95, 97, 92)):
        a = linho.moved(old_, copies, fill); n = int(round(S * linho.STRIP)); a[S - n:] = old_[S - n:]; k = 4096 // S; tall = int(round(S * STRIP)); q = strip_ if k == 1 else strip_[:tall * k].reshape(tall, k, S, k, 3).astype(float).mean((1, 3)).round().astype(np.uint8); a[S - n - tall:S - n] = q; out.append(pictures.webp(a, quality) if end == 'webp' else pictures.png(a))
    info = figura.write(target, body, np.concatenate([PO[used], PN]), np.concatenate([old[used], NN]), np.concatenate([UV2, UVN]), np.concatenate([F1, FN + len(used)]), np.concatenate([J1, JN]), np.concatenate([WF[used], WN]), [(d, 'image/' + end) for d in out], extra=extra, name='heroi'); print(' ', os.path.basename(target), info, 'manto', len(FN), 'triângulos')


if __name__ == '__main__':
    a = argparse.ArgumentParser(); a.add_argument('entrada'); a.add_argument('saida'); a.add_argument('nivel', choices=list(SIZE)); a.add_argument('--mapas', default='webp', choices=('webp', 'png')); o = a.parse_args(); weave(o.entrada, o.saida, o.nivel, linho.Pictures(), o.mapas)
