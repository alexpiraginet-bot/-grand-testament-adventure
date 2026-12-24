"""cabelo.py ENTRADA.glb SAIDA.glb perto|medio|longe
Hair to his shoulders for the finished hero, after `manta.py`. The one he was sculpted with ends at the nape in thick ropes. Face, beard and the
hair that frames the forehead stay as they are; behind the ears a dark cap follows the shape of the old hair and falls to the shoulders, and
on it lie some hundred thin locks, each a narrow ridge that runs out in a point, in waves that neighbours share, with single hairs at
the outline. It is laid on him as he stands and taken back to the bind pose. Five chains of two joints (`hair_lock_CC_R`,
ClothChains.swift) let the lower half swing. Run it with the Python of Blender."""
import argparse, os, sys
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import figura, linho, manta
from linho import ease, noise, raster
from manta import Pieces, closest, four, strip

CORE = np.array([0, 1.665, -.005])                    # the middle of his skull
EAR = 1.655                                           # above it hair lies on the skull, below it falls
STRIP, CAP = 448 / 4096, 128 / 4096                   # share of the maps for the hair, and of that for the cap
CELLS = (8, 4)                                        # pictures of locks, below and beside each other
# locks, places along each, single hairs, places along those, cap around and down
SIZE = dict(perto=(186, 22, 16, 12, 36, 16), medio=(80, 13, 36, 9, 22, 10), longe=(40, 6, 0, 0, 14, 7))
OUT = np.radians(88)                                  # how far to the front it reaches at the ears; 0 is behind
CHAINS, LINKS = 5, 2
PIVOTS = (1.640, 1.565, 1.490)                        # heights of the joints of a chain and of its end
DARK, BASE, LIGHT = np.array([46, 34, 26.]), np.array([82, 60, 45.]), np.array([120, 94, 73.])   # the print of the game darkens what is dark: brown needs this much
TRESSES = 15                                          # locks gather in so many tresses towards the ends, and each has its own wave


def stops(n):
    """Shares of the way of a lock: few on the smooth crown, many where it waves."""
    x = np.linspace(0, 1, n); return np.interp(x, [0, .24, 1], [0, .36, 1])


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
        # Seen from behind his crown is round: the furrow of the parting is only for the front.
        D = self.D
        for _ in range(3): D = sum(np.roll(D, b, 1) for b in range(-9, 10)) / 19; D = sum(D[np.clip(np.arange(self.H) + a, 0, self.H - 1)] for a in range(-5, 6)) / 11
        top = ease(np.pi / 2 - (np.arange(self.H) + .5) / self.H * np.pi, .5, .9)[:, None]; self.D = self.D + top * np.maximum(0, D + .007 - self.D); self.ground, self.normals = ground, normals
    def radius(self, d):
        d = figura.unit(d); x = ((np.arctan2(d[..., 0], -d[..., 2]) + np.pi) / (2 * np.pi) * self.W - .5) % self.W; y = np.clip((np.pi / 2 - np.arcsin(np.clip(d[..., 1], -1, 1))) / np.pi * self.H - .5, 0, self.H - 1.001)
        i, j = y.astype(int), x.astype(int); a, b = y - i, x - j; k = (j + 1) % self.W; return (self.D[i, j] * (1 - b) + self.D[i, k] * b) * (1 - a) + (self.D[i + 1, j] * (1 - b) + self.D[i + 1, k] * b) * a

    def fall(self, a, t, long, lift=0., wave=None, tip=0., ridge=0.):
        """Strands that hang at the angles `a`, at the shares `t` (rows) of their way; `long` is the height at which each ends."""
        side = np.abs(a) / OUT; s = np.sign(a) + (a == 0); root = np.stack([s * .003, .115 + 0 * a, -.045 + .100 * side ** 1.4], -1); root = figura.unit(root)
        low = figura.unit(way(a) + [0, -.08, 0]); w = np.arccos(np.clip((root * low).sum(-1), -1, 1)); over = w * .118; down = np.maximum(EAR - long, .02); way_ = t[:, None] * (over + down); k = np.clip(way_ / over, 0, 1)
        # On the skull it goes first aside and then down: the crown is full, and the hair of the temples is swept back over the ears.
        k = k + .10 * np.sin(np.pi * k) * side; d = (root * np.sin((1 - k) * w)[..., None] + low * np.sin(k * w)[..., None]) / np.sin(w)[:, None]; d = figura.unit(d + way(a) * 0); rise = np.maximum(ease(way_, 0, .035), .55 * (1 - ease(side, .12, .40))); X = CORE + d * (self.radius(d) - .003 * (1 - rise) - .005 + lift * rise + ridge * ease(way_, .015, .08) + .009 * rise * (1 - ease(way_, .05, .13)) * (1 - side ** 2))[..., None]   # from behind the crown hides the furrow of the parting
        fall = np.maximum(way_ - over, 0); hang = CORE + low * (self.radius(low) - .005 + lift + ridge)[:, None]; flat = hang * [1, 0, 1]; size = np.linalg.norm(flat, axis=-1, keepdims=True); shrink = 1 - .045 * ease(fall, .02, .13); Y = flat * shrink[..., None]; Y[..., 1] = hang[:, 1] - fall
        X = np.where((fall > 0)[..., None], Y, X)
        out = figura.unit(np.where((X[..., 1] > EAR)[..., None], X - CORE, X * [1, 0, 1] + [0, 0, .01])); T = figura.unit(np.gradient(X, axis=0)); B = figura.unit(np.cross(T, out))
        if wave is not None:
            phase, much, long_, aside, bend = wave; grow = (.62 * ease(way_, .006, .045) + .38 * ease(way_, .05, .16)) * (.75 + .5 * t[:, None]) * (1 - .45 * ease(t[:, None], .70, 1.)); turn = way_ / long_ * 2 * np.pi + phase; X = X + B * (much * grow * np.sin(turn) + aside * .115 * .30 * ease(way_, .06, .28))[..., None] + out * (.60 * much * grow * np.cos(turn))[..., None]
            # The last inches turn aside and up a little: a curl, not a spike.
            end = ease(t, .62, 1.)[:, None] ** 1.6; X = X + B * (bend * .017 * end)[..., None] + np.array([0, 1., 0]) * (np.abs(bend) * .005 * end)[..., None] + out * (.005 * np.abs(bend) * end)[..., None]
        return X + out * (tip * ease(t, .80, 1.)[:, None])[..., None]

    def rest(self, X, clear):
        """Lays the strands (places, strands, 3) on neck, shoulders and mantle, as long as they are."""
        step = np.linalg.norm(np.diff(X, axis=0), axis=-1); X = X.copy()
        for _ in range(14):
            low = X[..., 1] < 1.60; p = X[low]; i, w = closest(p, self.ground, 4, .012); q, n = (self.ground[i] * w[..., None]).sum(1), figura.unit((self.normals[i] * w[..., None]).sum(1)); high = ((p - q) * n).sum(-1); c = np.broadcast_to(clear, X.shape[:2])[low]; X[low] = p + n * np.maximum(0, c - high)[:, None]
            for k in range(1, len(X)): d = X[k] - X[k - 1]; X[k] = X[k - 1] + d / np.linalg.norm(d, axis=-1, keepdims=True) * step[k - 1][:, None]
        return X


def outward(X):
    """Where light comes from on hair: the way out of head and neck, not of the single lock."""
    k = ease(X[..., 1], EAR - .03, EAR + .03)[..., None]; return figura.unit(figura.unit(X - CORE) * k + figura.unit(X * [1, 0, 1] + [0, 0, .015]) * (1 - k))


# ---- maps

def painted(rough):
    """Colour, normal and roughness of the strip: the cap above, 32 locks below, all with their hairs lengthwise."""
    w, tall, cap = 4096, int(STRIP * 4096), int(CAP * 4096); rng = np.random.default_rng(33); out = [np.zeros((tall, w, 3)) for _ in range(3)]
    def lay(rows, columns, light, high, r, mm, turn):
        c = np.where(light[..., None] < 0, BASE + (BASE - DARK) * np.clip(light, -1, 0)[..., None], BASE + (LIGHT - BASE) * np.clip(light, 0, 1)[..., None]); gx = np.gradient(high, axis=1) / mm[0]; gy = np.gradient(high, axis=0) / mm[1]; n = np.stack([-gx, gy, np.ones_like(gx)], -1); n /= np.linalg.norm(n, axis=-1, keepdims=True)
        for o, v in zip(out, (c, n * 127.5 + 127.5, np.stack([np.full_like(r, 230), r, 0 * r], -1))): o[rows, columns] = v
    fine, broad = noise(rng, cap, w, 160, 3.0), noise(rng, cap, w, 220, 16); lay(slice(0, cap), slice(None), -.72 + .16 * fine + .14 * broad, .035 * fine + .10 * broad, rough + 14 + 5 * fine, (.09, 2.6), True)
    high, wide = (tall - cap) // CELLS[0], w // CELLS[1]; v = np.abs((np.arange(high) + .5) / high * 2 - 1)[:, None]; u = ((np.arange(wide) + .5) / wide)[None]
    for i in range(CELLS[0]):
        for j in range(CELLS[1]):
            hair, lock, long = noise(rng, high, wide, 1.7, 420), noise(rng, high, wide, 7, 700), noise(rng, high, wide, 60, 190)
            light = (-.62, -.22, -.02, .14)[j] + .17 * hair + .15 * lock + .10 * long - .42 * ease(v, .45, 1.) - .30 * (1 - ease(u, 0, .22)) + .12 * ease(u, .55, 1.); lay(slice(cap + i * high, cap + (i + 1) * high), slice(j * wide, (j + 1) * wide), light, .045 * hair + .11 * lock, rough + 6 * hair + 6 * ease(v, .3, 1.) + 0 * u, (.30, .33), False)
    return [np.clip(o, 0, 255).astype(np.uint8) for o in out]


def cell(k, u, v, S):
    """A place on a lock as map coordinates: u from root to tip, v across it."""
    top = 1 - linho.STRIP - manta.STRIP - STRIP + CAP; hi, wi = (STRIP - CAP) / CELLS[0], 1 / CELLS[1]; i, j = k % CELLS[0], k // CELLS[0] % CELLS[1]; m = 1.2 / S; return np.stack([j * wi + m + u * (wi - 2 * m), top + i * hi + m + v * (hi - 2 * m)], -1)


# ---- the figure

def grow(source, target, level, pictures, end='webp'):
    fig = figura.Figure(source); names = np.array([fig.name(j) for j in fig.skin]); stand = fig.standing('walk'); P, N = fig.posed(stand); F = fig.F; hips = fig.find('Hips'); lift = fig.world(fig.rest())[hips][1, 3] - fig.world(stand)[hips][1, 3]; P[:, 1] += lift; maps = [pictures.read(*fig.picture(k)) for k in ('colour', 'normal', 'orm')]; S = maps[0].shape[0]
    def share(*a): m = np.array([any(n.startswith(x) for x in a) for n in names]); return (m[fig.J] * fig.W).sum(1)
    skull = share('Head', 'hair_', 'face_'); mid = fig.UV[F].mean(1) % 1; look = np.mean([maps[0][(q[:, 1] * S).astype(int) % S, (q[:, 0] * S).astype(int) % S].astype(float) for q in [mid] + [mid * .5 + (fig.UV[F[:, k]] % 1) * .5 for k in range(3)]], 0); C = P[F].mean(1)
    hair = (skull[F].max(1) > .5) & (look.max(1) < 112) & ((C[:, 1] > EAR + .045) | (C[:, 2] < .012))
    kept = np.unique(F[(skull[F].max(1) < .45)]); near = kept[(P[kept, 1] > 1.36) & (P[kept, 1] < 1.62)]; head = Head(P, F[hair], P[near], N[near])

    # Old hair goes where the new lies well over it: behind the foremost strand, by a thumb's breadth.
    locks, along, single, alongS, around, downC = SIZE[level]; edge = head.fall(np.array([OUT]), np.linspace(0, 1, 60), np.array([1.50]))[:, 0]
    d = np.abs(C) * [1, 0, 0] + C * [0, 1, 1]; line = np.interp(-C[:, 1], -edge[:, 1], edge[:, 2]); top = C[:, 1] > EAR; behind = np.where(top, line - C[:, 2] > .016, (C[:, 2] < .012)); gone = hair & behind | top & behind & (skull[F].min(1) > .5); gone |= linho.scraps(P, F, ~gone, 40) & hair & (C[:, 2] < .03)
    print('  cabelo velho', int(hair.sum()), 'fora', int(gone.sum()), 'raio', head.D[:, ::45].round(3)[[8, 25, 45]].tolist())

    rng = np.random.default_rng(77); grid = np.linspace(-1.2, 1.2, 25)
    def even(wide): a = np.convolve(rng.standard_normal(25 + 2 * wide), np.hanning(2 * wide + 1), 'valid')[:25]; return a / a.std()
    turn, reach = even(2), even(3)                                                  # waves and lengths that neighbours share
    def strands(n, spread): a = (np.arange(n) + .5) / n * 2 - 1; a = a + rng.uniform(-.9, .9, n) / n; return np.clip(a, -1, 1) * OUT * spread
    # Where he has a shoulder under them they end just over it.
    under = P[near][N[near][:, 1] > .35]; seat = np.array([max([1.40] + under[np.hypot(under[:, 0] - x, under[:, 2] - z) < .024, 1].tolist()) for x, _, z in head.fall(grid * OUT, np.array([0, 1.]), np.full(25, 1.50))[1]]); seat = np.maximum(seat, np.maximum(np.roll(seat, 1), np.roll(seat, -1)) - .012)
    def ends(a): back = 1.476 + .010 * np.interp(a / OUT, grid, reach); return back + np.maximum(0, np.interp(a / OUT, grid, seat) + .014 - back) * ease(np.abs(a) / OUT, .45, .80)
    def picture(a): f = np.abs(a) / OUT + rng.normal(0, .08); return rng.integers(8) + 8 * (rng.integers(2) if f > .80 else rng.integers(1, 3) if f > .55 else rng.integers(1, 4))   # at the temples it is as dark as the hair ahead of it
    pieces = Pieces(); holds = []
    def hold(X, a):
        """The joints of rows of places: his head above, then two links of the nearest chains."""
        y = X[..., 1]; r = np.interp(-y, [-PIVOTS[0] - .02, -PIVOTS[0] + .015, -PIVOTS[1] - .015, -PIVOTS[1] + .025], [0, 1, 1, 2]); c = np.clip((a / OUT + 1) / 2 * (CHAINS - 1), 0, CHAINS - 1.0001); i = c.astype(int); f = c - i; full = np.zeros((*y.shape, 1 + CHAINS * LINKS)); full[..., 0] = np.clip(1 - r, 0, 1); one, two = np.where(r < 1, r, 2 - r), np.clip(r - 1, 0, 1)
        for q, w in ((i, 1 - f), (np.minimum(i + 1, CHAINS - 1), f)):
            for l, x in ((0, one), (1, two)): np.put_along_axis(full, (1 + q * LINKS + l)[..., None], np.take_along_axis(full, (1 + q * LINKS + l)[..., None], -1) + (x * w)[..., None], -1)
        return full

    centre = (np.arange(TRESSES) + .5 + rng.uniform(-.3, .3, TRESSES)) / TRESSES * 2 * OUT - OUT; sway = np.interp(centre / OUT, grid, turn) * 1.5 + rng.normal(0, .22, TRESSES); strong = rng.uniform(.0105, .0165, TRESSES); period = rng.uniform(.098, .132, TRESSES); bend = rng.choice([-1, 1], TRESSES) * rng.uniform(.45, 1.1, TRESSES); curl = rng.normal(.003, .006, TRESSES); short = rng.normal(0, .010, TRESSES)
    def waves(a, loose):
        g = np.argmin(np.abs(a[:, None] + rng.normal(0, .03, len(a))[:, None] - centre[None]), 1); n = len(a); return g, (sway[g] + rng.normal(0, loose, n), strong[g] * rng.uniform(.75, 1.25, n), period[g] * rng.uniform(.97, 1.03, n), centre[g] - a, bend[g] + rng.normal(0, .18, n))

    # The cap: dark, closed, a little shorter than the locks.
    a = np.linspace(-1, 1, around + 1) * OUT * .985; t = np.linspace(0, 1, downC + 1); X = head.rest(head.fall(a, t, ends(a) + .028, -.014 if level == 'longe' else -.003), .006); uv = np.stack(np.broadcast_arrays((a / OUT * .5 + .5)[None], 1 - linho.STRIP - manta.STRIP - STRIP + 1.5 / S + t[:, None] * (CAP - 3 / S)), -1)
    pieces.add(X, outward(X), uv, hold(X, np.broadcast_to(a, X.shape[:2])), strip(*X.shape[:2]))
    # Locks: long ones first, then two layers of shorter ones that lie higher.
    t = stops(along)
    layer = rng.permutation(locks) % 3; a = strands(locks, 1.); g, wave = waves(a, .22); long = ends(a) + short[g] + np.array([0, .016, .050])[layer] * rng.uniform(.5, 1.5, locks) + rng.normal(0, .005, locks); long = np.maximum(long, ends(a) - .004); up = np.array([.001, .0035, .006])[layer] + rng.uniform(0, .002, locks)
    # From the crown on the hair lies in strands, high in the middle and with a furrow to the next.
    beside = np.clip(wave[3] / (OUT / TRESSES), -1, 1); ridge = .0048 * (1 - beside ** 2)
    phase = wave[0]; tips = curl[g] + rng.normal(0, .003, locks)
    # A lock that the mantle would bend flat ends where it meets it.
    for _ in range(3): hang = head.fall(a, t, long, up, wave, tips, ridge); X = head.rest(hang, .008 + up + ridge); bent = np.linalg.norm(X[-1] - hang[-1], axis=-1); long = long + .8 * np.where(bent > .010, np.minimum(bent, .04), 0)
    hang = head.fall(a, t, long, up, wave, tips, ridge); X = head.rest(hang, .008 + up + ridge)
    width = rng.uniform(.0125, .0205, locks) * (dict(perto=1., medio=1.45, longe=2.1)[level]); profile = (.50 + .50 * ease(t, 0, .30) + .14 * ease(t, .45, .80))[:, None] * (1 - .72 * ease(t[:, None], rng.uniform(.80, .90, locks)[None], 1.04) ** 1.8)
    n = outward(X); T = figura.unit(np.gradient(X, axis=0)); n = figura.unit(n - (n * T).sum(-1, keepdims=True) * T); B = np.cross(T, n); n = figura.unit(n - B * (beside * .55)[None, :, None]); B = np.cross(T, n); tilt = np.radians(rng.normal(0, 12, locks))[None] + np.radians(12) * np.sin(t[:, None] * 5 + phase); half = (width * profile / 2)[..., None]; flat = B * np.cos(tilt)[..., None] + n * np.sin(tilt)[..., None]
    for i in range(locks):
        if layer[i] == 0:   # the lowest are hardly seen: flat
            pieces.add(np.stack([X[:, i] - flat[:, i] * half[:, i], X[:, i] + flat[:, i] * half[:, i]], 1), np.stack([n[:, i] * .84 - B[:, i] * .54, n[:, i] * .84 + B[:, i] * .54], 1), cell(np.full((along, 2), picture(a[i])), t[:, None] * np.ones(2), np.array([[.02, .98]]) * np.ones((along, 1)), S), hold(X[:, i, None] * np.ones((1, 2, 1)), np.full((along, 2), a[i])), strip(along, 2)); continue
        x = np.stack([X[:, i] - flat[:, i] * half[:, i] - n[:, i] * half[:, i] * .28, X[:, i] + n[:, i] * half[:, i] * .16, X[:, i] + flat[:, i] * half[:, i] - n[:, i] * half[:, i] * .28], 1); m = np.stack([n[:, i] * .84 - B[:, i] * .54, n[:, i] + .25 * np.sin(tilt[:, i])[:, None] * B[:, i], n[:, i] * .84 + B[:, i] * .54], 1)
        pieces.add(x, m, cell(np.full((along, 3), picture(a[i])), t[:, None] * np.ones(3), np.array([[.02, .5, .98]]) * np.ones((along, 1)), S), hold(x, np.full(x.shape[:2], a[i])), strip(along, 3))
    # Single hairs, most of them where one sees the outline, some standing off.
    if single:
        t = stops(alongS); a = strands(single, 1.); a = np.where(rng.random(single) < .55, np.sign(a) * OUT * rng.uniform(.72, 1.0, single), a); g, wave = waves(a, .8); long = ends(a) + short[g] + rng.uniform(-.002, .11, single); wave = (wave[0], wave[1] * 1.25, wave[2], wave[3] * .8, wave[4])
        X = head.rest(head.fall(a, t, long, rng.uniform(.005, .009, single), wave, curl[g] + rng.normal(.003, .005, single)), .012); n = outward(X); T = figura.unit(np.gradient(X, axis=0)); B = figura.unit(np.cross(T, n)); half = (rng.uniform(.0022, .0040, single) * (1 - .6 * ease(t[:, None], .5, 1.)) / 2)[..., None]
        for i in range(single): x = np.stack([X[:, i] - B[:, i] * half[:, i], X[:, i] + B[:, i] * half[:, i]], 1); pieces.add(x, np.stack([n[:, i]] * 2, 1), cell(np.full((alongS, 2), picture(a[i])), t[:, None] * np.ones(2), np.array([[.42, .58]]) * np.ones((alongS, 1)), S), hold(x, np.full(x.shape[:2], a[i])), strip(alongS, 2))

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
    F1 = F[~gone]; used = np.unique(F1); to = np.full(len(P), -1); to[used] = np.arange(len(used)); F1 = to[F1]; J1 = slots[fig.J[used]]; J1 = np.where(J1 < 0, body.slot('Head'), J1); W1 = fig.W[used]; UV1 = fig.UV[used]; woven = UV1[:, 1] > 1 - linho.STRIP - manta.STRIP
    own = ~woven[F1].any(1); room = int(np.floor(512 * (1 - linho.STRIP - manta.STRIP - STRIP))) - 1; moved, copies = linho.packed(UV1, F1[own], room=room); UV2 = np.where(woven[:, None], UV1, moved); out = []; low = int(round(S * linho.STRIP)) + int(round(S * manta.STRIP))
    for old, new, fill, quality in zip(maps, painted(205), ((62, 42, 29), (128, 128, 255), (230, 168, 0)), (95, 97, 92)):
        b = linho.moved(old, copies, fill); b[S - low:] = old[S - low:]; k = 4096 // S; tall = int(round(S * STRIP)); q = new if k == 1 else new[:tall * k].reshape(tall, k, S, k, 3).astype(float).mean((1, 3)).round().astype(np.uint8); b[S - low - tall:S - low] = q; out.append(pictures.webp(b, quality) if end == 'webp' else pictures.png(b))
    info = figura.write(target, body, np.concatenate([fig.P[used], PN]), np.concatenate([fig.N[used], NN]), np.concatenate([UV2, UVN]), np.concatenate([F1, FN + len(used)]), np.concatenate([J1, JN]), np.concatenate([W1, WN]), [(d, 'image/' + end) for d in out], extra=extra, name='heroi'); print(' ', os.path.basename(target), info, 'cabelo', len(FN), 'triângulos')


if __name__ == '__main__':
    a = argparse.ArgumentParser(); a.add_argument('entrada'); a.add_argument('saida'); a.add_argument('nivel', choices=list(SIZE)); a.add_argument('--mapas', default='webp', choices=('webp', 'png')); o = a.parse_args(); grow(o.entrada, o.saida, o.nivel, linho.Pictures(), o.mapas)
