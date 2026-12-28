"""linho.py ENTRADA.glb SAIDA.glb perto|medio|longe
A skirt of heavy linen for the finished hero. The one he was sculpted with is a narrow tube; this takes it away below the belt and weaves
a new one: one clean grid with more cloth around the hem than there is way around him, laid in ten uneven folds. Its joints are a finer
grid, four columns to a fold, so that each fold can move by itself (`Weave.linen` in Hero/ClothSheet.swift). The ends of the mantle move
out by as much. The other islands of the maps are packed closer, and the skirt gets a strip of its own. Run it with the Python of Blender."""
import argparse, os, sys, tempfile
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import figura

COLUMNS, FOLDS = 40, 10
ROWS = np.array([1.068, .950, .832, .716, .605, .497, .395, .299, .213, .135])   # metres; the first is held by the hips
BELT = 1.083                                                                     # its lower edge
TOP = 1.092                                                                      # under the belt
# Half widths of the skirt to the side, ahead and behind, and metres of cloth around it.
SHAPE = np.array([[1.068, .000, .000, .000, 1.06], [.90, .190, .144, .154, 1.19], [.60, .196, .138, .150, 1.40], [.30, .192, .116, .128, 1.51], [.135, .187, .098, .108, 1.56]])
WIDE = np.array([1.50, .55, 1.35, .70, 1.60, .50, 1.10, .80, 1.45, .60]); WIDE = WIDE / WIDE.sum()
DEEP = np.array([1.30, .50, 1.15, .60, 1.35, .40, .95, .70, 1.20, .50])
LOW = np.array([1.50, .15, 1.20, .35, 1.45, .10, .90, .45, 1.30, .25])            # the same at the shins: some folds have run into their neighbours
STARTS = np.array([1.03, .80, .98, .72, 1.02, .78, .94, 1.00, .86, .70])          # the height at which each fold comes out of the gathers
SIZE = dict(perto=(4, 4), medio=(2, 2), longe=(1, 1))
HEM = .008                                                                       # metres by which its line goes up and down
STRIP = 672 / 4096                                                               # share of the maps that the skirt gets


def ease(x, a, b): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)


def raster(X, Y, w, h, put):
    """Calls put(rows, columns, weights) for the points of each triangle; X and Y are (triangles, 3) in pixels."""
    for t in range(len(X)):
        x, y = X[t], Y[t]; de = (x[1] - x[0]) * (y[2] - y[0]) - (y[1] - y[0]) * (x[2] - x[0])
        i = np.arange(max(0, int(np.ceil(x.min() - .5))), min(w - 1, int(np.floor(x.max() - .5))) + 1); j = np.arange(max(0, int(np.ceil(y.min() - .5))), min(h - 1, int(np.floor(y.max() - .5))) + 1)
        if abs(de) < 1e-12 or not len(i) or not len(j): continue
        gx, gy = np.meshgrid(i + .5, j + .5); a = ((x[1] - gx) * (y[2] - gy) - (y[1] - gy) * (x[2] - gx)) / de; b = ((x[2] - gx) * (y[0] - gy) - (y[2] - gy) * (x[0] - gx)) / de; c = 1 - a - b
        q = (a >= -1e-6) & (b >= -1e-6) & (c >= -1e-6)
        if q.any(): put(t, (gy - .5).astype(int)[q], (gx - .5).astype(int)[q], np.stack([a[q], b[q], c[q]], -1))


class Pictures:
    """Maps in and out as WebP, with the library that comes with Blender."""
    def read(self, data, end):
        import OpenImageIO as o
        p = os.path.join(tempfile.mkdtemp(), 'in' + end); open(p, 'wb').write(data); a = o.ImageBuf(p).get_pixels(o.UINT8)[..., :3].copy(); os.remove(p); return a
    def webp(self, a, quality):
        import OpenImageIO as o
        p = os.path.join(tempfile.mkdtemp(), 'out.webp'); h, w = a.shape[:2]; b = o.ImageBuf(o.ImageSpec(w, h, 3, o.UINT8)); b.set_pixels(o.ROI(0, w, 0, h, 0, 1, 0, 3), np.ascontiguousarray(a)); b.specmod().attribute('compression', f'webp:{quality}')
        if not b.write(p): raise SystemExit(b.geterror())
        d = open(p, 'rb').read(); os.remove(p); return d
    def png(self, a):
        """Without loss, for the steps in between."""
        import OpenImageIO as o
        p = os.path.join(tempfile.mkdtemp(), 'out.png'); h, w = a.shape[:2]; b = o.ImageBuf(o.ImageSpec(w, h, 3, o.UINT8)); b.set_pixels(o.ROI(0, w, 0, h, 0, 1, 0, 3), np.ascontiguousarray(a))
        if not b.write(p): raise SystemExit(b.geterror())
        d = open(p, 'rb').read(); os.remove(p); return d


# ---- the form of the skirt

def envelope(old, theta, y):
    """How far the skirt stands from the middle of him in the direction theta (0 ahead, a quarter to his left): as the old one under the belt, then an egg that widens."""
    a, f, b = (np.interp(-y, -SHAPE[1:, 0], SHAPE[1:, k]) for k in (1, 2, 3)); s, c = np.sin(theta), np.cos(theta); d = np.where(c > 0, f, b)
    egg = 1 / np.sqrt((s / a) ** 2 + (c / d) ** 2); t = ease(-y, -1.075, -.90); return old(theta, np.maximum(y, 1.06)) * (1 - t) + egg * t


class Skirt:
    def __init__(self, old):
        """`old` gives the radius of the old one. Everything is a function of the column q (in folds) and the height."""
        self.old = old; self.edge = np.concatenate([[0], np.cumsum(WIDE)]); self.q0 = -.18
        # The same way around the hem for the same share of cloth: from a share of the egg to an angle, for a row of heights.
        self.heights = np.linspace(TOP + .01, ROWS[-1] - .01, 64); th = np.linspace(0, 2 * np.pi, 721); self.turn = []
        for y in self.heights:
            r = envelope(old, th, np.full_like(th, y)); p = np.stack([r * np.sin(th), r * np.cos(th)], -1); l = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))]); self.turn.append((l / l[-1], th, l[-1]))
        # So deep that the cloth is as long as wanted.
        self.deep = np.zeros(len(self.heights)); q = np.linspace(0, FOLDS, FOLDS * 32 + 1)
        for i, y in enumerate(self.heights):
            want, lo, hi = np.interp(-y, -SHAPE[:, 0], SHAPE[:, 4]), 0., .045
            for _ in range(24):
                m = (lo + hi) / 2; self.deep[i] = m; p = self.at(q, np.full_like(q, y), only=i); l = np.linalg.norm(np.diff(p, axis=0), axis=1).sum()
                if l < want: lo = m
                else: hi = m
            self.deep[i] = (lo + hi) / 2

    def fold(self, q, y):
        """How the cloth stands out at a place, from -1 in a valley to 1 on a crest, and how deep this fold is here."""
        k = np.floor(q + .5).astype(int) % FOLDS; f = q + .5 - np.floor(q + .5); n, p = (k + 1) % FOLDS, (k - 1) % FOLDS   # crests are at whole q
        def own(v): e = ease(f, .70, 1.) * .5; g = (1 - ease(f, 0., .30)) * .5; return v[k] * (1 - e - g) + v[n] * e + v[p] * g
        w = 2 * np.pi * q; return .92 * np.cos(w) - .14 * np.cos(2 * w), (own(DEEP) + (own(LOW) - own(DEEP)) * ease(-y, -.70, -.34)) * ease(-y, -own(STARTS), -own(STARTS) + .34)

    def at(self, q, y, only=None):
        """The place of the cloth in metres."""
        q, y = np.asarray(q, float), np.asarray(y, float); whole = np.floor(q); k = whole.astype(int) % FOLDS; s = self.edge[k] + (q - whole) * WIDE[k]
        # The folds do not hang quite plumb.
        s = s + .010 * np.sin(5.1 * y + 2.3 * np.sin(2 * np.pi * s) + 1.) * ease(-y, -1.0, -.6) + self.q0 / FOLDS; s = s % 1
        if only is None:
            i = np.interp(-y, -self.heights, np.arange(len(self.heights))); a = np.clip(np.floor(i).astype(int), 0, len(self.heights) - 2); t = i - a; theta = np.zeros_like(s)
            for r in np.unique(a): m = a == r; lo, hi = (np.interp(s[m], self.turn[r + j][0], self.turn[r + j][1]) for j in (0, 1)); theta[m] = lo * (1 - t[m]) + hi * t[m]
            deep = np.interp(i, np.arange(len(self.heights)), self.deep)
        else: theta = np.interp(s, self.turn[only][0], self.turn[only][1]); deep = self.deep[only]
        f, much = self.fold(q, y); r = envelope(self.old, theta, y) + deep * much * f
        # The small gathers under the belt, as long as a hand, and none of them like the next.
        r = r + .0040 * np.cos(2 * np.pi * (3.1 * q + .35 * np.sin(2.7 * q))) * (.6 + .4 * np.sin(1.9 * q + 1)) * ease(y, .86, 1.03) * (1 - .6 * ease(y, 1.05, TOP))
        return np.stack([r * np.sin(theta), y, r * np.cos(theta)], -1)


def lift(y, x, z):
    """The hem is a little higher over the feet than at the heels, and nobody has cut it by a ruler."""
    a = np.arctan2(x, z); return y + (.020 * ease(z, -.04, .13) + HEM * (.6 * np.sin(2 * a + 1.1) + .5 * np.sin(5 * a + 2.4) + .35 * np.sin(9 * a + .3))) * ease(-y, -.45, -ROWS[-1])


# ---- maps

def noise(rng, h, w, tall, wide):
    """Even noise with grains so many pixels high and wide, the same at both ends."""
    a = np.fft.rfft2(rng.standard_normal((h, w))); fy, fx = np.fft.fftfreq(h)[:, None], np.fft.rfftfreq(w)[None]
    b = np.fft.irfft2(a * np.exp(-2 * (np.pi * fy * tall * .5) ** 2 - 2 * (np.pi * fx * wide * .5) ** 2), (h, w)); return b / b.std()


def linen(skirt, colour, rough, w=4096, h=672):
    """Colour, normal and roughness of the unrolled skirt: threads with slubs, crumpled a little, the four stripes, dust at the hem and dusk in the valleys."""
    rng = np.random.default_rng(1610); y = TOP + (ROWS[-1] - TOP) * (np.arange(h) + .5) / h; q = (np.arange(w) + .5) / w * FOLDS; mm = 1000 * SHAPE[-1, -1] / w, (TOP - ROWS[-1]) * 1000 / h   # millimetres a pixel
    warp = noise(rng, h, w, 46 / mm[1], 1.5 / mm[0]) + .7 * noise(rng, h, w, 160 / mm[1], 2.6 / mm[0]); weft = noise(rng, h, w, 1.7 / mm[1], 40 / mm[0]) + .6 * noise(rng, h, w, 3 / mm[1], 130 / mm[0])
    slub = np.maximum(0, noise(rng, h, w, 30 / mm[1], 2.4 / mm[0]) - 1.7) + np.maximum(0, noise(rng, h, w, 2.6 / mm[1], 28 / mm[0]) - 1.7); high = .55 * warp + .5 * weft + 1.2 * slub
    crush = noise(rng, h, w, 75 / mm[1], 26 / mm[0]) + .7 * noise(rng, h, w, 32 / mm[1], 34 / mm[0]) + .8 * noise(rng, h, w, 190 / mm[1], 40 / mm[0])
    Q, Y = np.meshgrid(q, y); f, much = skirt.fold(Q, Y); deep = np.interp(-Y, -skirt.heights, skirt.deep) * much
    valley = ease(-f, -.25, 1.0) * np.clip(deep / .026, 0, 1.2); shade = 1 - .40 * valley
    dusk = 1 - .17 * valley   # little in the colour: a fold that the leg has opened keeps its place in the picture, and dark it would be a painted band
    age = noise(rng, h, w, 260 / mm[1], 200 / mm[0]) * .5 + noise(rng, h, w, 90 / mm[1], 60 / mm[0]) * .5; low = Y - ROWS[-1]
    c = np.array(colour, float)[None, None] * (1 + .030 * high + .030 * age - .012 * crush)[..., None]
    red = np.zeros((h, w)); place = skirt.at(q, np.full(w, .95)); th = np.degrees(np.arctan2(place[:, 0], place[:, 2])) % 360; around = np.linalg.norm(np.diff(np.concatenate([skirt.at(q, np.full(w, .4)), skirt.at(q[:1] + FOLDS, np.array([.4]))]), axis=0), axis=1); way = np.concatenate([[0], np.cumsum(around)[:-1]]) * 1000
    for angle, a in ((326.5, 1), (215.5, -1), (143.0, 1), (37.0, -1)):   # as those on his breast and back
        x = (way - way[np.argmin(np.abs((th - angle + 180) % 360 - 180))]) * a; fray = .8 * warp + .5 * weft
        for lo, hi in ((-15, -4), (9, 13)): red = np.maximum(red, ease(x[None] + fray * .5, lo - .8, lo + .8) * (1 - ease(x[None] + fray * .5, hi - .8, hi + .8)))
        pale = ease(x, -3.5, -2) * (1 - ease(x, 7.5, 9)); c = c * (1 + .10 * pale[None, :, None])
    c = c * (1 - red[..., None]) + red[..., None] * np.array([150, 66, 42.]) * (1 + .08 * high + .05 * age)[..., None]
    dust = (1 - ease(low, .0, .20 + .07 * age)) * (.80 + .16 * age + .10 * crush) + .30 * (1 - ease(low, .10, .42 + .10 * age)); c = c * (1 - np.clip(dust, 0, 1.1)[..., None] * np.array([.30, .36, .43]))
    seam = np.exp(-((low - .021) / .0016) ** 2); c = c * (1 - .22 * seam)[..., None] * dusk[..., None] ** np.array([.92, 1., 1.08])
    # Slopes in metres a metre: threads of a tenth of a millimetre, and creases a hand long and two or three millimetres high.
    lie = high * .055e-3 + crush * 1.05e-3 * ease(low, .0, .10) * (1 - .4 * ease(Y, .9, 1.05)) + .5e-3 * ease(low, .019, .022); gx = (np.roll(lie, -1, 1) - np.roll(lie, 1, 1)) / (2e-3 * mm[0]); gy = np.gradient(lie, axis=0) / (1e-3 * mm[1])
    n = np.stack([-gx, gy, np.ones_like(gx)], -1); n /= np.linalg.norm(n, axis=-1, keepdims=True)
    r = np.clip(rough + 6 * high + 5 * age, 0, 255); orm = np.stack([255 * shade, r, np.zeros_like(r)], -1)
    return [np.clip(v, 0, 255).astype(np.uint8) for v in (c, n * 127.5 + 127.5, orm)]


def packed(UV, F, side=512, room=None):
    """Moves every island of the maps by whole blocks so that they leave the strip at the bottom free. Gives the new places and the blocks to copy."""
    room = room or int(np.floor(side * (1 - STRIP))) - 1; p = np.arange(len(UV))
    while True:
        o = p.copy(); np.minimum.at(o, F.reshape(-1), np.repeat(p[F].min(1), 3)); o = o[o]
        if (o == p).all(): break
        p = o
    own = p[F[:, 0]]; cover = {}
    U = (UV % 1.0) * side; T = U[F]
    # A block belongs to an island when one of its sixteen points does; one more all around for the smaller sizes of the maps.
    marks = {k: set() for k in np.unique(own)}
    raster(T[..., 0] * 4, T[..., 1] * 4, side * 4, side * 4, lambda t, r, c, w: marks[own[t]].update(set(((r // 4) * side + c // 4).tolist())))
    for t in range(len(F)): marks[own[t]].update((np.clip(T[t, :, 1].astype(int), 0, side - 1) * side + np.clip(T[t, :, 0].astype(int), 0, side - 1)).tolist())
    parts = []
    for k, m in marks.items():
        m = np.array(sorted(m)); r, c = m // side, m % side; box = np.zeros((np.ptp(r) + 3, np.ptp(c) + 3), bool)
        for a in (-1, 0, 1):
            for b in (-1, 0, 1): box[r - r.min() + 1 + a, c - c.min() + 1 + b] = True
        parts.append((k, r.min() - 1, c.min() - 1, box))
    parts.sort(key=lambda e: (-max(e[3].shape), -e[3].sum(), e[0])); full = np.zeros((room, side), bool); move = {}; copies = []
    print('  ilhas', len(parts), 'blocos', sum(int(e[3].sum()) for e in parts), 'de', full.size)
    for k, r, c, box in parts:
        H, W = box.shape; hits = np.fft.irfft2(np.fft.rfft2(full.astype(float)) * np.conj(np.fft.rfft2(box.astype(float), full.shape)), full.shape); free = hits[:room - H + 1, :side - W + 1] < .5
        if not free.any(): raise SystemExit('the islands do not fit')
        rr, cc = np.nonzero(free); i = np.argmin(rr * 1000 + cc); a, b = rr[i], cc[i]; full[a:a + H, b:b + W] |= box; move[k] = (a - r, b - c); copies.append((r, c, a, b, box))
    d = np.array([move[k] for k in p]) if False else np.zeros((len(UV), 2)); used = np.unique(F)
    for v in used: d[v] = move[p[v]]
    print('  altura usada', int(np.nonzero(full.any(1))[0].max()) + 1, 'de', room); return (U + d[:, ::-1]) / side, copies


def moved(picture, copies, fill, side=512):
    b = picture.shape[0] // side; out = np.empty_like(picture); out[:] = np.array(fill, np.uint8)
    for r, c, a, d, box in copies:
        for i, j in zip(*np.nonzero(box)):
            y, x = (r + i) % side, (c + j) % side; out[(a + i) * b:(a + i + 1) * b, (d + j) * b:(d + j + 1) * b] = picture[y * b:(y + 1) * b, x * b:(x + 1) * b]
    return out


# ---- the figure

def without(fig, names):
    """The same figure without some joints that no vertex holds any more."""
    gone = {i for i, q in enumerate(fig.nodes) if q['name'] in names}; keep = [i for i in range(len(fig.nodes)) if i not in gone]; to = {o: n for n, o in enumerate(keep)}; import copy, json
    g = copy.copy(fig); g.g = json.loads(json.dumps(fig.g)); g.g['nodes'] = [{**{k: v for k, v in fig.g['nodes'][i].items() if k != 'children'}, **({'children': [to[c] for c in fig.g['nodes'][i]['children'] if c in to]} if fig.g['nodes'][i].get('children') else {})} for i in keep]
    for q in g.g['nodes']:
        if not q.get('children', [1]): q.pop('children')
    g.nodes = [dict(fig.nodes[i], children=[to[c] for c in fig.nodes[i]['children'] if c in to]) for i in keep]; g.top = [to[i] for i in fig.top]; g.parent = [-1] * len(keep)
    for i, q in enumerate(g.nodes):
        for c in q['children']: g.parent[c] = i
    slots = [s for s, j in enumerate(fig.skin) if j not in gone]; g.skin = [to[fig.skin[s]] for s in slots]; g.IB = fig.IB[slots]; new = np.full(len(fig.skin), -1); new[slots] = np.arange(len(slots))
    g.clips = {k: [(to[n], *rest) for n, *rest in v if n in to] for k, v in fig.clips.items()}; return g, new


def trimmed(fig, P, N, cross):
    """Cuts the marked faces at the edge of the belt and keeps what is over it."""
    keep = [fig.F[~cross]]; new = {}; J, W, UV = [fig.J], [fig.W], [fig.UV]; PP, NN = [P], [N]; count = len(P)
    def cut(a, b):
        nonlocal count
        k = (min(a, b), max(a, b))
        if k not in new:
            a, b = k; t = (BELT - P[a, 1]) / (P[b, 1] - P[a, 1]); both = {}
            for v, w in ((a, 1 - t), (b, t)):
                for j, x in zip(fig.J[v], fig.W[v]): both[int(j)] = both.get(int(j), 0) + x * w
            four = sorted(both.items(), key=lambda e: -e[1])[:4]; four += [(0, 0.)] * (4 - len(four)); w = np.array([e[1] for e in four])
            for l, x in ((J, [e[0] for e in four]), (W, w / w.sum()), (UV, fig.UV[a] * (1 - t) + fig.UV[b] * t), (PP, P[a] * (1 - t) + P[b] * t), (NN, figura.unit(N[a] * (1 - t) + N[b] * t))): l.append(np.array(x)[None])
            new[k] = count; count += 1
        return new[k]
    for f in fig.F[cross]:
        over = [P[v, 1] > BELT for v in f]; i = over.index(sum(over) == 1); a, b, c = f[i], f[(i + 1) % 3], f[(i + 2) % 3]
        if sum(over) == 1: keep.append(np.array([[a, cut(a, b), cut(a, c)]]))
        else: p, q = cut(a, b), cut(a, c); keep.append(np.array([[p, b, c], [p, c, q]]))
    fig.F, fig.J, fig.W, fig.UV = np.concatenate(keep), np.concatenate(J), np.concatenate(W), np.concatenate(UV); return np.concatenate(PP), np.concatenate(NN)


def scraps(P, F, use, least=60):
    """The faces of pieces with fewer faces than that, of those in use; corners in the same place belong together."""
    _, same = np.unique(np.round(P * 5000).astype(np.int64), axis=0, return_inverse=True); G = same.reshape(-1)[F]; p = np.arange(G.max() + 1); H = G[use]
    while True:
        o = p.copy(); np.minimum.at(o, H.reshape(-1), np.repeat(p[H].min(1), 3)); o = o[o]
        if (o == p).all(): break
        p = o
    size = np.bincount(p[H[:, 0]], minlength=len(p)); return use & (size[p[G[:, 0]]] < least)


def sew(source, target, level, pictures, end='webp'):
    fig = figura.Figure(source); names = np.array([fig.name(j) for j in fig.skin]); rest = fig.rest(); P, N = fig.posed(rest); maps = [pictures.read(*fig.picture(k)) for k in ('colour', 'normal', 'orm')]; S = maps[0].shape[0]
    def classes():
        """Of each vertex the share of the mantle, of each face whether it is the old skirt, and the red ones."""
        def share(*a): m = np.array([any(n.startswith(x) or n.endswith(x) for x in a) for n in names]); return (m[fig.J] * fig.W).sum(1)
        F, mantle, leg = fig.F, share('cloth_mantle'), share('UpLeg', 'Leg', 'Foot', 'ToeBase', 'Toe_End'); arm = np.maximum(share('Arm', 'cloth_sleeve'), share(*[n for n in names if 'Hand' in n]))
        mid = fig.UV[F].mean(1) % 1; look = np.mean([seen(mid * .6 + (fig.UV[F[:, k]] % 1) * .4) for k in range(3)] + [seen(mid)], 0); red = look[:, 0] > 1.75 * look[:, 1]
        top, low, a = P[F][:, :, 1].max(1), P[F][:, :, 1].min(1), (np.degrees(np.arctan2(P[:, 0], P[:, 2])) % 360)[F[:, 0]]
        stripe = ((a > 312) & (a < 342) | (a > 200) & (a < 228)) & (mantle[F].max(1) < .02); cloth = (mantle[F].max(1) < .30) & (leg[F].max(1) < .40) & (arm[F].max(1) < .30) & (np.abs(P[F][:, :, 0]).max(1) < .27)
        old = cloth & (top < BELT + 1e-4) & (~red | stripe | (low < .52)) & (top > .1); return share('cloth_tunic'), mantle, arm, red, old, cloth & (~red | stripe) & (low < BELT - 1e-4) & (top > BELT + 1e-4), old | cloth & ~red & (low > 1.05) & (top < 1.12)
    def seen(uv): return maps[0][np.clip((uv[:, 1] * maps[0].shape[0]).astype(int), 0, maps[0].shape[0] - 1), np.clip((uv[:, 0] * maps[0].shape[1]).astype(int), 0, maps[0].shape[1] - 1)].astype(float)
    # Cut clean along the lower edge of the belt, so that no teeth of the old one hang from it.
    P, N = trimmed(fig, P, N, classes()[5]); tunic, mantle, arm, red, old, _, outer = classes(); F = fig.F; mid = fig.UV[F].mean(1) % 1
    old |= scraps(P, F, ~old) & ~red & (P[F][:, :, 1].min(1) < 1.13)
    # The end of the mantle in front went under those teeth: its upper edge goes up behind the belt.
    _, same = np.unique(np.round(P * 5000).astype(np.int64), axis=0, return_inverse=True); same = same.reshape(-1); G = same[F[red & ~old]]; E = np.sort(np.concatenate([G[:, [0, 1]], G[:, [1, 2]], G[:, [2, 0]]]), 1); edge, many = np.unique(E, axis=0, return_counts=True)
    rim = np.isin(same, edge[many == 1]) & (P[:, 1] > BELT - .045) & (P[:, 1] < BELT) & (P[:, 2] > 0) & (np.abs(P[:, 0]) < .2); P[rim, 1] = BELT + .008
    # The old skirt as a radius by angle and height; what the mantle hid is taken from beside it.
    W, H, lo, hi = 180, 104, .15, 1.12; D = np.zeros((H, W)); R = np.hypot(P[:, 0], P[:, 2]); t = F[outer]; th = np.arctan2(P[t][:, :, 0], P[t][:, :, 2]); th = np.where(th - th[:, :1] > np.pi, th - 2 * np.pi, np.where(th - th[:, :1] < -np.pi, th + 2 * np.pi, th))
    def put(i, r, c, w):
        np.maximum.at(D, (r, c % W), w @ R[t[i % len(t)]])
    X, Y = (th / (2 * np.pi)) * W, (hi - P[t][:, :, 1]) / (hi - lo) * H
    raster(np.concatenate([X, X + W, X - W]), np.concatenate([Y] * 3), W, H, put)
    D[D < .08] = 0
    for _ in range(200):
        z = D == 0
        if not z.any(): break
        near = np.stack([np.roll(D, s, a) for s, a in ((1, 1), (-1, 1))] + [np.pad(D, ((1, 0), (0, 0)))[:-1], np.pad(D, ((0, 1), (0, 0)))[1:]]); k = (near > 0).sum(0); D = np.where(z & (k > 0), near.sum(0) / np.maximum(k, 1), D)
    for _ in range(2): D = (np.roll(D, 1, 1) + 2 * D + np.roll(D, -1, 1)) / 4
    def radius(theta, y):
        x = (np.asarray(theta) / (2 * np.pi) * W - .5) % W; v = np.clip((hi - np.asarray(y)) / (hi - lo) * H - .5, 0, H - 1.001); i, j = np.floor(x).astype(int), np.floor(v).astype(int); a, b = x - i, v - j
        return (D[j, i % W] * (1 - a) + D[j, (i + 1) % W] * a) * (1 - b) + (D[j + 1, i % W] * (1 - a) + D[j + 1, (i + 1) % W] * a) * b
    skirt = Skirt(radius); print('  prega', np.round(np.interp(-ROWS, -skirt.heights, skirt.deep), 4))

    # The new surface.
    across, along = SIZE[level]; C = COLUMNS * across; q = np.arange(C + 1) / across / (COLUMNS // FOLDS); v = np.concatenate([[TOP]] + [ROWS[r] + (ROWS[r + 1] - ROWS[r]) * np.arange(along) / along for r in range(9)] + [ROWS[-1:]])
    def rows(q, y): p = skirt.at(q, y); p[..., 1] = lift(p[..., 1], p[..., 0], p[..., 2]); return p
    grid = np.stack([rows(q, np.full(C + 1, y)) for y in v]); fine = np.stack([[rows(q + dq, np.full(C + 1, y + dy)) for dq, dy in ((.02, 0), (-.02, 0), (0, .004), (0, -.004))] for y in v])
    normal = figura.unit(np.cross(fine[:, 0] - fine[:, 1], fine[:, 2] - fine[:, 3])); normal *= np.sign((normal[:, :, [0, 2]] * grid[:, :, [0, 2]]).sum(-1).mean())
    # The hem is turned in: the edge has the thickness of two cloths.
    turned = [(.0030, .000, .3), (.0045, .016, -1.)][:1 if level == 'longe' else 2]; edge = grid[-1]
    for inn, over, face in turned: p = edge - normal[-1] * inn; p[:, 1] = edge[:, 1] + over; grid = np.concatenate([grid, p[None]]); normal = np.concatenate([normal, figura.unit(normal[len(v) - 1] * face - np.array([0, .8 if face > 0 else 0, 0]))[None]])
    grid[:, -1], normal[:, -1] = grid[:, 0], normal[:, 0]   # to the last bit: a hair's breadth between the two sides of the seam is a dotted line in the picture
    vv = np.concatenate([v, [v[-1] + e[1] for e in turned]]); vt = np.concatenate([v, [v[-1] + max(e[1], .002) for e in turned]]); rowsN = len(vv); index = np.arange(rowsN * (C + 1)).reshape(rowsN, C + 1); a, b, c, d = index[:-1, :-1], index[:-1, 1:], index[1:, :-1], index[1:, 1:]
    faces = np.concatenate([np.stack([a, c, b], -1).reshape(-1, 3), np.stack([b, c, d], -1).reshape(-1, 3)]); g = grid.reshape(-1, 3); s = np.cross(g[faces[:, 1]] - g[faces[:, 0]], g[faces[:, 2]] - g[faces[:, 0]]); n0 = normal.reshape(-1, 3)[faces].mean(1); wrong = ((s * n0).sum(1) < 0)[:len(faces)]
    if wrong.mean() > .5: faces = faces[:, ::-1]
    margin = 2.5 / S; tu = np.broadcast_to(q / FOLDS, (rowsN, C + 1)); tv = 1 - STRIP + margin + (TOP - vt[:, None]) / (TOP - ROWS[-1]) * (STRIP - 2 * margin); uv = np.stack([tu, np.broadcast_to(tv, tu.shape)], -1)

    # New joints: in the middle of the cloth of their column and row, up along it and out of its face.
    hips = fig.find('Hips'); w0 = fig.world(rest)[hips]; jq = np.arange(COLUMNS) / (COLUMNS // FOLDS); place = np.stack([rows(jq, np.full(COLUMNS, y)) for y in ROWS]); extra = []
    def local(p, up, back):
        up = figura.unit(up); right = figura.unit(np.cross(up, back)); back = np.cross(right, up); m = np.eye(4); m[:3, :3] = np.stack([right, up, back], -1); m[:3, 3] = p; h = w0.copy(); k = np.linalg.norm(h[:3, 0]); m = np.linalg.inv(h) @ m; r = m[:3, :3] * k; tr = np.trace(r)
        w = np.sqrt(max(0, 1 + tr)) / 2; z = np.array([np.copysign(np.sqrt(max(0, 1 + 2 * r[i, i] - tr)) / 2, r[(i + 2) % 3, (i + 1) % 3] - r[(i + 1) % 3, (i + 2) % 3]) for i in range(3)]); return m[:3, 3], figura.unit(np.concatenate([z, [w]]))
    for c in range(COLUMNS):
        for r in range(1, len(ROWS)):
            up = place[r - 1, c] - place[min(r + 1, len(ROWS) - 1), c]; side = place[r, (c + 1) % COLUMNS] - place[r, c - 1]; out = np.cross(side, up); out = out if out @ (place[r, c] * [1, 0, 1]) > 0 else -out; t, turn = local(place[r, c], up, out); extra.append((f'cloth_tunic_{c:02d}_{r}', t, turn))

    # The mantle goes out with the skirt under it.
    body, new = without(fig, {n for n in (fig.nodes[j]['name'] for j in fig.skin) if n.startswith('cloth_tunic')}); keep = ~old; F1 = F[keep]; used = np.unique(F1); to = np.full(len(P), -1); to[used] = np.arange(len(used)); P1, N1, J1, W1, UV1 = P[used].copy(), N[used], new[fig.J[used]], fig.W[used].copy(), fig.UV[used]
    slot = body.skin.index(next(i for i, e in enumerate(body.nodes) if e['name'].endswith('Hips'))); J1 = np.where(J1 < 0, slot, J1); F1 = to[F1]
    def outward(p):
        th = np.arctan2(p[:, 0], p[:, 2]) % (2 * np.pi); more = envelope(radius, th, p[:, 1]) + .55 * np.interp(-p[:, 1], -skirt.heights, skirt.deep) - radius(th, p[:, 1]); return p + (np.maximum(0, more) * ease(-p[:, 1], -1.06, -.92))[:, None] * np.stack([np.sin(th), 0 * th, np.cos(th)], -1)
    isRed = np.zeros(len(P), bool); isRed[F[red & keep]] = True; ends = (mantle[used] > .02) | isRed[used] & (P1[:, 1] < 1.07) & (np.abs(P1[:, 0]) < .30); P1[ends] = outward(P1[ends])
    world = body.world(body.rest()); inv = np.linalg.inv(world[hips0 := next(i for i, e in enumerate(body.nodes) if e['name'].endswith('Hips'))])
    for i, e in enumerate(body.nodes):
        if e['name'].startswith('cloth_mantle'): p = (inv @ np.append(outward(world[i][:3, 3][None])[0], 1))[:3]; e['t'] = p; body.g['nodes'][i]['translation'] = p.tolist()
    space = world[body.skin[0]] @ body.IB[0]; world = body.world(body.rest()); body.IB = np.stack([np.linalg.inv(world[j]) @ space if body.nodes[j]['name'].startswith('cloth_mantle') else b for j, b in zip(body.skin, body.IB)])
    body.clips = {k: [e for e in tr if not body.nodes[e[0]]['name'].startswith('cloth_mantle')] for k, tr in body.clips.items()} if level != 'longe' else body.clips
    # The mesh is written in the space of the file, which the skin turns into metres.
    back = np.linalg.inv(space); P1 = P1 @ back[:3, :3].T + back[:3, 3]; N1 = figura.unit(N1 @ np.linalg.inv(back[:3, :3])); G = g @ back[:3, :3].T + back[:3, 3]; GN = figura.unit(normal.reshape(-1, 3) @ np.linalg.inv(back[:3, :3]))

    # Weights: four joints around each corner; over the first row the hips and what holds the belt take over.
    base = len(body.skin); GJ, GW = np.zeros((rowsN, C + 1, 4), int), np.zeros((rowsN, C + 1, 4)); belt = np.nonzero((np.abs(P1 @ space[:3, :3].T + space[:3, 3] - [0, 1.09, 0])[:, 1] < .03) & (mantle[used] < .02) & (np.abs(P[used][:, 0]) < .22) & (arm[used] < .05))[0]; B = (P1 @ space[:3, :3].T + space[:3, 3])[belt]
    col = np.arange(C + 1) / across; c0 = np.floor(col).astype(int); cf = col - c0
    for r in range(rowsN):
        y = vv[r]; h = np.clip(np.interp(-y, -ROWS, np.arange(len(ROWS))), 0, len(ROWS) - 1); r0 = min(int(np.floor(h)), len(ROWS) - 2); rf = h - r0
        def joint(row, c): return base + (c % COLUMNS) * (len(ROWS) - 1) + row - 1
        if r0 >= 1:
            for k, (rr, cc, ww) in enumerate(((r0, c0, (1 - rf) * (1 - cf)), (r0, c0 + 1, (1 - rf) * cf), (r0 + 1, c0, rf * (1 - cf)), (r0 + 1, c0 + 1, rf * cf))): GJ[r, :, k] = joint(rr, cc); GW[r, :, k] = ww
        else:
            t = ease(rf, 0, 1) if y < ROWS[0] else 0; near = belt[np.argmin(((grid[r][:, None] - B[None]) ** 2).sum(-1), 1)]; order = np.argsort(-W1[near], 1)[:, :2]; bw = np.take_along_axis(W1[near], order, 1); bw = bw / bw.sum(1, keepdims=True); GJ[r, :, :2] = np.take_along_axis(J1[near], order, 1); GW[r, :, :2] = bw * (1 - t)
            GJ[r, :, 2], GJ[r, :, 3], GW[r, :, 2], GW[r, :, 3] = joint(1, c0), joint(1, c0 + 1), t * (1 - cf), t * cf
    GJ = np.where(GW > 0, GJ, 0)

    # Maps.
    UV2, copies = packed(UV1, F1); old_uv = mid[old & ~red & (tunic[F].min(1) > .5)]; tone = np.median(seen(old_uv), 0); orm = maps[2]; rough = float(np.median(orm[(old_uv[:, 1] * orm.shape[0]).astype(int), (old_uv[:, 0] * orm.shape[1]).astype(int), 1])); print('  cor', tone, 'aspereza', rough)
    strips = linen(skirt, tone, rough); out = []
    for m, strip, fill, quality in zip(maps, strips, (tone, (128, 128, 255), (255, rough, 0)), (95, 97, 92)):
        s = m.shape[0]; m2 = moved(m, copies, fill); t = strips_to(strip, s, pictures); m2[s - t.shape[0]:] = t; out.append((pictures.webp(m2, quality) if end == 'webp' else pictures.png(m2), 'image/' + end))
    n1 = len(P1); info = figura.write(target, body, np.concatenate([P1, G]), np.concatenate([N1, GN]), np.concatenate([UV2, uv.reshape(-1, 2)]), np.concatenate([F1, faces + n1]), np.concatenate([J1, GJ.reshape(-1, 4)]), np.concatenate([W1, GW.reshape(-1, 4)]), out, extra=[(n, hips0, t, r) for n, t, r in extra], name='heroi')
    print(' ', os.path.basename(target), info)


def strips_to(strip, side, pictures):
    h = int(round(side * STRIP)); k = strip.shape[1] // side
    return strip if k == 1 else strip[:h * k].reshape(h, k, side, k, 3).astype(float).mean((1, 3)).round().astype(np.uint8)


if __name__ == '__main__':
    a = argparse.ArgumentParser(); a.add_argument('entrada'); a.add_argument('saida'); a.add_argument('nivel', choices=list(SIZE)); a.add_argument('--mapas', default='webp', choices=('webp', 'png')); o = a.parse_args(); sew(o.entrada, o.saida, o.nivel, Pictures(), o.mapas)
