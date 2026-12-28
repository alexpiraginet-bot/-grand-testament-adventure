"""manga.py ENTRADA.glb SAIDA.glb perto|medio|longe
Wide sleeves for the finished hero, after `manta.py` and before `cabelo.py`. The figure he was sculpted with is one skin over everything: its
narrow sleeves are torn from the body in both armpits. Here each sleeve is a woven tube, wide to the middle of the forearm and open there.
On the right the tunic of the sculpture is good cloth up to the shoulder seam: all of it stays, neckline and both stripes, up to one smooth line around the
arm (`cava.py`), and the sleeve is sewn to the very corners of that line and is painted from the same linen. On the left, where the old mantle lay and a tunic
never was made, it begins under the mantle and goes with it. A woven flank hangs behind the torn end of the old tunic under the mantle, so that a raised arm
shows no hole, and his forearm, which was hollow, gets a skin up to the elbow. Rings of joints (`cloth_sleeve_L_CC_R`, SleeveCloth.swift) hang the cloth from the
arm. Run it with the Python of Blender."""
import argparse, os, sys
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cava, figura, linho, manta
from linho import ease, noise, raster
from manta import Pieces, cap, closest, four, place, strip

CRINKLE = .42                                         # of the crinkle of his sculpted linen in the rest of the sleeve, under the threads: all of it looks like plaster
STRIP = 448 / 4096                                    # of the maps: the sleeve, the shirt under it, the forearm
SLEEVE, SHIRT, SKIN = (0, 2304), (2320, 3568), (3584, 4096)
SIZE = dict(perto=(40, 26), medio=(24, 15), longe=(12, 8))          # faces around, faces along
COLUMNS, ROWS = 10, np.array([.10, .19, .28, .375, .465])           # joints: around, and metres from the shoulder along the arm
UNDER = linho.STRIP + manta.STRIP + STRIP                # of the maps that is woven: skirt, mantle, sleeves, from below
END = .472                                            # of the cuff; his wrist is at .54
# Metres from the shoulder: how wide the tube is (its radius), and how far over the middle of the arm it lies on top.
WIDE = np.array([[-.03, .040, .010], [0, .048, .024], [.03, .055, .034], [.06, .061, .039], [.10, .067, .042], [.19, .075, .045], [.28, .082, .049], [.375, .091, .052], [.465, .100, .055], [.50, .103, .055]])
# Folds that run down from the arm: metres from the shoulder on top, how much farther down the arm they come out below, how much of that in front only,
# height, half foot. Steep, because an arm mostly hangs, and then its cloth is pulled along it: folds across it look like a quilted coat.
FALLS = np.array([[.040, .200, .020, .0080, .027], [.125, .220, -.030, .0090, .028], [.215, .190, .025, .0100, .028], [.290, .200, -.020, .0095, .027], [.375, .170, .015, .0070, .025]])
# And along it: angle from the top (front is plus), height, half foot in radians, from where.
LONG = np.array([[48, .0060, .22, .05], [-58, .0070, .24, .06], [108, .0080, .26, .13], [-112, .0085, .27, .10], [168, .0075, .26, .20]])


class Arm:
    """One arm as he was cut, in metres: `at` gives places on the tube around it."""
    def __init__(self, fig, side):
        w = fig.world(fig.rest()); self.s = 1 if side == 'Left' else -1; self.S, self.E, self.W = [w[fig.find(side + n)][:3, 3] for n in ('Arm', 'ForeArm', 'Hand')]
        self.L = np.linalg.norm(self.E - self.S); self.a, self.b = figura.unit(self.E - self.S), figura.unit(self.W - self.E)
    def axis(self, s):
        """The middle of the arm, rounded at the elbow, and its direction."""
        s = np.asarray(s, float); b = .06; t = np.clip((s - self.L + b) / (2 * b), 0, 1)[..., None]; k = (s - self.L)[..., None]
        p = np.where(k < -b, self.E + self.a * k, np.where(k > b, self.E + self.b * k, self.E - self.a * b * (1 - t) ** 2 + self.b * b * t ** 2)); return p, figura.unit(self.a * (1 - t) + self.b * t)
    def ring(self, s):
        """Middle of the arm, out and up from it, to the front, and the two measures."""
        p, d = self.axis(s); up = np.array([0, 1., 0]); e = figura.unit(up - (d * up).sum(-1, keepdims=True) * d); f = np.cross(d, e) * self.s; return p, d, e, f, np.interp(s, WIDE[:, 0], WIDE[:, 1]), np.interp(s, WIDE[:, 0], WIDE[:, 2])
    def at(self, a, s, high=0.):
        p, d, e, f, R, r = self.ring(s); c = p - e * (R - r)[..., None]; return c + (e * np.cos(a)[..., None] + f * np.sin(a)[..., None]) * (R + high)[..., None]


def folds(a, s):
    """How high the cloth of a sleeve stands, metres, and the height of a full fold there. `a` from -pi to pi, 0 on top, plus in front."""
    k = np.abs(a) / np.pi; much = .22 + .78 * ease(k, .10, .65); here = ease(s, .03, .11); out = np.zeros(np.broadcast(a, s).shape)
    for i, (at, drop, front, high, foot) in enumerate(FALLS):                     # the same at -pi and pi, or the sleeve is slit open under the arm
        x = s - at - drop * (1 - np.cos(a)) / 2 - front * np.sin(a) - .006 * np.sin(5 * a + 2 * i); x = np.where(x > 0, x / .55, x) / foot; out = np.maximum(out, 0) + high * much * (.85 + .15 * np.sin(2 * a + i)) * np.exp(-1.7 * np.abs(x) ** 1.7)
    for at, high, foot, start in LONG: x = ((a - np.radians(at) - .35 * (s - .25) - .10 * np.sin(17 * s + at) + np.pi) % (2 * np.pi) - np.pi) / foot; out = out + high * ease(s, start, start + .12) * np.exp(-1.5 * np.abs(x) ** 1.8)
    return (out - .0025) * here, .0025 + .0095 * much


# ---- maps

def painted(linen, skin, his):
    """Colour, normal and roughness of the strip. The linen is his own: `his` is what he was sculpted with (cava.py), which goes on into the sleeve at the armhole."""
    tall = int(round(STRIP * 4096)); out = [np.zeros((tall, 4096, 3), np.uint8) for _ in range(3)]; long = END + .03
    def cloth(at, detail, mean, stand, mm, more=0.):
        high, full = stand; valley = ease(-(high / np.maximum(full, .002)), -.12, .30); w = at[1] - at[0]; c = (mean[..., :3] + detail[..., :3]) * (1 - .05 * valley)[..., None] ** np.array([.85, 1., 1.2]); g = detail[..., 3:5]
        c = c * (1 - .30 * more)[..., None] if np.ndim(more) else c; dip = np.gradient(-.0009 * more, axis=0) / (1e-3 * mm[1]) if np.ndim(more) else 0; n = np.stack([g[..., 0], g[..., 1] + dip, np.ones(g.shape[:2])], -1); n /= np.linalg.norm(n, axis=-1, keepdims=True)
        orm = np.stack([255 * (1 - .20 * valley), np.clip(mean[..., 3] + detail[..., 5], 0, 255), 0 * valley], -1)
        for o, v in zip(out, (c, n * 127.5 + 127.5, orm)): o[:, at[0]:at[1]] = np.clip(v, 0, 255).round().astype(np.uint8)
    def threads(seed, w, mm, plain):
        """Warp and weft as in the skirt (linho.py), in his own colour: colour, slopes and roughness of a strip."""
        rng = np.random.default_rng(seed); g = lambda a, b: noise(rng, tall, w, max(1.2, a / mm[1]), max(1.2, b / mm[0])); high = .55 * (g(46, 1.3) + .7 * g(150, 2.4)) + .5 * (g(1.6, 40) + .6 * g(2.6, 130)) + 1.1 * (np.maximum(0, g(28, 2.2) - 1.7) + np.maximum(0, g(2.4, 26) - 1.7))
        lie = high * .070e-3 + g(30, 26) * .22e-3; return np.concatenate([plain[None, None, :3] * (.026 * high)[..., None], np.stack([-np.gradient(lie, axis=1) / (1e-3 * mm[0]), np.gradient(lie, axis=0) / (1e-3 * mm[1]), 5 * high], -1)], -1)
    w = SLEEVE[1] - SLEEVE[0]; a, s = np.meshgrid(((np.arange(w) + .5) / w * 2 - 1) * np.pi, (np.arange(tall) + .5) / tall * long - .03); mm = 500 / w, long * 1000 / tall; detail, low, k = his.on(w, tall); plain = np.array([*linen, his.rough]); old = low[..., [0, 1, 2, 5]]
    # Near the armhole also the broad shades of the old cloth and its broad slopes; the seam itself is a fine line where the thread draws the cloth in.
    begin = his.begin(a[0]); seam = np.exp(-((s - begin - .0022) / .0011) ** 2); detail = detail * (k + CRINKLE * (1 - k)) + threads(71, w, mm, plain) * (1 - k); detail[..., 3:5] += low[..., 3:5] * k; cloth(SLEEVE, detail, plain * (1 - k) + old * k, folds(a, s), mm, seam)
    # The seam of the cuff: turned in by a finger and held with threads.
    i = int(tall * .955); out[0][i:i + 3, :w] = (out[0][i:i + 3, :w] * .90).astype(np.uint8)
    w = SHIRT[1] - SHIRT[0]; mm = 420 / w, 400 / tall; cloth(SHIRT, threads(73, w, mm, plain), np.broadcast_to(plain, (tall, w, 4)), (np.zeros((tall, w)), .006), mm)
    w = SKIN[1] - SKIN[0]; rng = np.random.default_rng(75); n = noise(rng, tall, w, 3, 3) * .5 + noise(rng, tall, w, 40, 30); y = (np.arange(tall) + .5)[:, None] / tall
    c = np.array(skin)[None, None] * (1 + .022 * n)[..., None]; m = np.stack([0 * n, 0 * n, 0 * n + 1], -1)
    for o, v in zip(out, (c, m * 127.5 + 127.5, np.stack([np.broadcast_to(255 * (.45 + .55 * y), n.shape), np.full_like(n, 150), 0 * n], -1))): o[:, SKIN[0]:SKIN[1]] = np.clip(v, 0, 255).astype(np.uint8)
    return out


def on(at, x, y, S):
    """A place of the strip as map coordinates: x along it, y down it, both from 0 to 1."""
    top = 1 - UNDER; m = 2.5 / S; return np.stack([(at[0] + 4 + x * (at[1] - at[0] - 8)) / 4096, top + m + y * (STRIP - 2 * m)], -1)


# ---- the figure

def sew(source, target, level, pictures, end='webp'):
    fig = figura.Figure(source); names = np.array([fig.name(j) for j in fig.skin]); rest = fig.rest(); P, N = fig.posed(rest); maps = [pictures.read(*fig.picture(k)) for k in ('colour', 'normal', 'orm')]; S = maps[0].shape[0]; arms = [Arm(fig, 'Left'), Arm(fig, 'Right')]; line = 1 - linho.STRIP - manta.STRIP
    # The right sleeve goes along one line around the arm, before anything else is asked of the faces. All that lies above it is good cloth and stays.
    of = np.array([any(n.startswith(x) for x in ('Head', 'Neck', 'hair_', 'face_')) for n in names]); use = (fig.UV[fig.F][:, :, 1].min(1) <= line - 1e-6) & (P[fig.F][:, :, 0].mean(1) < -.06) & ((of[fig.J] * fig.W).sum(1)[fig.F].max(1) < .3)
    maps = cava.lit(maps, fig, arms[1], P, use); his = cava.Linen(fig, arms[1], P, N, use, maps, -.03, END + .03); edge_ = cava.opened(fig, arms[1], P, use); P, N = fig.posed(rest); F, UV = fig.F, fig.UV
    stand = fig.standing('walk'); PS, NS = fig.posed(stand); hips = fig.find('Hips'); lift = fig.world(rest)[hips][1, 3] - fig.world(stand)[hips][1, 3]; PS[:, 1] += lift
    def share(*a): m = np.array([any(n.startswith(x) for x in a) for n in names]); return (m[fig.J] * fig.W).sum(1)
    upper = share('LeftArm', 'RightArm'); limb = share('LeftForeArm', 'RightForeArm', 'cloth_sleeve'); hand = share('LeftHand', 'RightHand'); head = share('Head', 'Neck', 'hair_', 'face_'); hangs = share('cloth_mantle'); C = P[F].mean(1)
    mid = UV[F].mean(1) % 1; look = np.mean([maps[0][(q[:, 1] * S).astype(int) % S, (q[:, 0] * S).astype(int) % S].astype(float) for q in [mid] + [mid * .6 + (UV[F[:, k]] % 1) * .4 for k in range(3)]], 0)
    great = (UV[F][:, :, 1].min(1) > line - 1e-6) & (UV[F][:, :, 1].max(1) < 1 - linho.STRIP + 1e-6); woven = UV[F][:, :, 1].min(1) > line - 1e-6; wool = great & (UV[F][:, :, 0].max(1) < manta.GREAT[1] / 4096)
    around, along = SIZE[level]

    # The old sleeves go, down to the skin of the wrist.
    skin = (look[:, 0] > 1.25 * look[:, 2]) & (look[:, 0] > 1.17 * look[:, 1]); gone = np.zeros(len(F), bool); reach = np.zeros(len(F)); off = np.zeros(len(F))
    # The shaded inside of the old cuff has the colour of skin: no face with a corner before .226 along the forearm is his.
    for arm, side in zip(arms, ('Left', 'Right')):
        own = C[:, 0] * arm.s > .06; d = C - arm.S; u = d @ arm.a; v = (C - arm.E) @ arm.b; s = np.where(v > 0, arm.L + v, np.minimum(u, arm.L)); r = np.where(v > 0, np.linalg.norm(C - arm.E - np.outer(v, arm.b), axis=1), np.linalg.norm(d - np.outer(u, arm.a), axis=1)); reach = np.where(own, s, reach); off = np.where(own, r, off)
        far = own & ~woven & (np.maximum(np.maximum(upper, limb), hand)[F].max(1) > .1)
        gone |= far & (s > arm.L) & (v < .30) & ~(skin & (r < .046) & (((P[F] - arm.E) @ arm.b).min(1) > .226)) & ((v < .235) | ~skin)
        if side == 'Left': gone |= far & (s <= arm.L) & (s > .052)
    left = (C[:, 0] > .085) & (C[:, 1] > 1.09) & (C[:, 1] < 1.56) & ~woven & (hand[F].max(1) < .3) & (limb[F].max(1) < .3) & (head[F].max(1) < .5); gone |= left
    # And what is left of them loose. A light body has whole pieces of a dozen faces, but one or two alone on the right are bits of the old sleeve: they stood out at the hip when he raised the arm.
    side_ = np.abs(C[:, 0]) > .06 if level == 'perto' else C[:, 0] < -.06
    gone |= linho.scraps(P, F, ~gone & ~woven, 30 if level == 'perto' else 4) & ~woven & side_ & (C[:, 1] > 1.09) & (C[:, 1] < 1.56) & (hand[F].max(1) < .3)
    print('  velhas mangas fora', int(gone.sum()), 'faces')

    trunk = ~woven & ~gone & (head[F].max(1) < .3) & (hand[F].max(1) < .1) & (C[:, 1] > 1.0) & (C[:, 1] < 1.56); linen = np.median(look[trunk & (look[:, 0] < 1.3 * look[:, 1]) & (C[:, 1] > 1.36) & (C[:, 0] < -.05)], 0); flesh = np.median(look[skin & (hand[F].max(1) > .3) & (reach > arms[0].L + .235) & (reach < arms[0].L + .27)], 0); his.rough = np.median(maps[2][(q := mid[trunk & (C[:, 1] > 1.36) & (C[:, 0] < -.05)])[:, 1].__mul__(S).astype(int) % S, (q[:, 0] * S).astype(int) % S, 1]); print('  linho', linen.round(), his.rough, 'pele', flesh.round())

    # Joints: rings around the arm, each place a child of the bone that it hangs from.
    body, slots = linho.without(fig, {n for n in (fig.nodes[j]['name'] for j in fig.skin) if n.startswith('cloth_sleeve')}); world = body.world(body.rest()); extra = []; grids = []
    def local(parent, p, up, back):
        up = figura.unit(up); right = figura.unit(np.cross(up, back)); back = np.cross(right, up); m = np.eye(4); m[:3, :3] = np.stack([right, up, back], -1); m[:3, 3] = p; m = np.linalg.inv(world[parent]) @ m; r = m[:3, :3] * np.linalg.norm(world[parent][:3, 0]); tr = np.trace(r); w = np.sqrt(max(0, 1 + tr)) / 2
        z = np.array([np.copysign(np.sqrt(max(0, 1 + 2 * r[i, i] - tr)) / 2, r[(i + 2) % 3, (i + 1) % 3] - r[(i + 1) % 3, (i + 2) % 3]) for i in range(3)]); return m[:3, 3], figura.unit(np.concatenate([z, [w]]))
    for arm, side in zip(arms, ('Left', 'Right')):
        for c in range(COLUMNS):
            for q, s in enumerate(ROWS):
                a = np.array(c / COLUMNS * 2 * np.pi); p, d, e, f, R, r = arm.ring(s); out = e * np.cos(a) + f * np.sin(a); extra.append((f'cloth_sleeve_{side[0]}_{c:02d}_{q + 1}', body.find(side + ('Arm' if s < arm.L - .03 else 'ForeArm')), *local(body.find(side + ('Arm' if s < arm.L - .03 else 'ForeArm')), arm.at(a, np.array(s)), -d, out)))
    M = len(body.skin); every = M + len(extra); R_ = len(ROWS)
    old = np.zeros((len(P), M)); keptJ = slots[fig.J]
    for k in range(4): j = np.where(keptJ[:, k] < 0, body.slot('Spine2'), keptJ[:, k]); np.add.at(old, (np.arange(len(P)), j), fig.W[:, k])
    lies = np.unique(F[wool & (hangs[F].max(1) < .02)]); hem = cava.rim(F, edge_, P, arms[1]); old, loose_ = cava.held(arms[1], P, PS, F[trunk], hem, old, body.slot, (PS[lies], old[lies])); J_, W_ = four(old[loose_]); keptJ, fig.W = keptJ.copy(), fig.W.copy(); keptJ[loose_], fig.W[loose_] = J_, W_; old[loose_] = 0; np.add.at(old, (np.repeat(loose_, 4), J_.reshape(-1)), W_.reshape(-1)); print('  peito com o peito', len(loose_), 'cantos')

    # What of the mantle lies on him and does not hang: under it the tunic does as the mantle does.
    th, h, r = cap(PS); H = manta.Hull.__new__(manta.Hull); least = np.full((H.H, H.W), 9.); G = F[wool]; t = th[G]; t = np.where(t - t[:, :1] > np.pi, t - 2 * np.pi, np.where(t - t[:, :1] < -np.pi, t + 2 * np.pi, t)); x = (t + np.pi) / (2 * np.pi) * H.W; y = (H.hi - h[G]) / (H.hi - H.lo) * H.H
    raster(np.concatenate([x, x + H.W, x - H.W]), np.concatenate([y] * 3), H.W, H.H, lambda i, rr, c, w: np.minimum.at(least, (rr, c % H.W), w @ r[G[i % len(G)]])); cover = least < 9
    for _ in range(2): least = np.min([least] + [np.roll(least, a, b) for a, b in ((1, 0), (-1, 0), (1, 1), (-1, 1))], 0)
    def cell(X): t, y, r = cap(X); return np.clip(((H.hi - y) / (H.hi - H.lo) * H.H).astype(int), 0, H.H - 1), ((t + np.pi) / (2 * np.pi) * H.W).astype(int) % H.W, r
    depth = np.where(cover, 99, 0)
    for k in range(1, 14): edge = np.min([np.roll(depth, *a) for a in ((1, 0), (-1, 0), (1, 1), (-1, 1))], 0); depth = np.where((depth == 99) & (edge < 99), k, depth)
    coarse = dict(perto=.008, medio=.008, longe=.014)[level]                # the longer a face, the farther its middle is from the cloth that its corners follow
    def under(X, W, room, reach=.05):
        """Cloth under the mantle: below it by so much, and moved by what moves the mantle there."""
        i, j, rr = cell(X); c, w = closest(X, PS[lies], 8, .02); gap = np.linalg.norm(X - (PS[lies][c] * w[..., None]).sum(1), axis=1); room = room + coarse; k = ease(depth[i, j], 1, 10) * (1 - ease(gap, reach, 2 * reach)); hit = cover[i, j] & (rr > least[i, j] - room) & (rr < least[i, j] + .06); t, y, _ = cap(X); Y = X.copy(); Y[hit] = place(t[hit], y[hit], (least[i, j] - room)[hit]); return Y, W * (1 - k[:, None]) + (old[lies][c] * w[..., None]).sum(1) @ np.eye(M, W.shape[1]) * k[:, None], k

    pieces = Pieces(); full = figura.grown(body, extra); bonesR = full.bones(full.rest()); bonesS = full.bones({**{i: (q['t'], q['r'], q['s']) for i, q in enumerate(full.nodes)}, **body.standing('walk')}); turn = np.einsum('kij,kjl->kil', bonesS, np.linalg.inv(bonesR))
    def standing(X, W): j, w = four(W); m = np.einsum('vk,vkij->vij', w, turn[j]); return np.einsum('vij,vj->vi', m[:, :3, :3], X) + m[:, :3, 3] + [0, lift, 0], m
    def backed(Y, m): i = np.linalg.inv(m); return np.einsum('vij,vj->vi', i[:, :3, :3], Y - [0, lift, 0]) + i[:, :3, 3]

    s = np.concatenate([np.linspace(-.03, .10, along // 4 + 1)[:-1], np.linspace(.10, END, along - along // 4 + 1)]); aa = np.linspace(-np.pi, np.pi, around + 1); A, Q0 = np.meshgrid(aa, s, indexing='ij')
    for n, (arm, side) in enumerate(zip(arms, ('Left', 'Right'))):
        if n == 0:
            Q = Q0
            def tube(a, q): return arm.at(a, q, folds(a, q)[0])
        else:
            # Sewn to the armhole: it starts at the corners of that line and has become the round sleeve a hand farther down.
            ha, hs, hr = cava.tube(arm, P[hem]); i = np.argsort(ha); hem, ha, hs, hr = hem[i], ha[i], hs[i], hr[i]
            if np.pi - ha[-1] < np.pi + ha[0]: hem, ha, hs, hr = [np.concatenate([v[-1:], v]) for v in (hem, ha, hs, hr)]
            else: hem, ha, hs, hr = [np.concatenate([v, v[:1]]) for v in (hem, ha, hs, hr)]
            ha[0], ha[-1] = -np.pi, np.pi; first_ = lambda a, v: np.interp(a, ha, v); hR = np.interp(hs, WIDE[:, 0], WIDE[:, 1]); Q = first_(A, hs) + .012 + (END - .012 - first_(A, hs)) * (Q0 - Q0.min()) / np.ptp(Q0); print('  cava', len(hem) - 1, 'cantos, da manga', hs.min().round(3), 'a', hs.max().round(3), 'raio', hr.min().round(3), hr.max().round(3))
            def tube(a, q): b = q - first_(a, hs); return arm.at(a, q, folds(a, q)[0] * ease(b, .0, .07) + first_(a, hr - hR) * (1 - ease(b, .0, .09)) + .0022 * ease(b, .0, .012) * (1 - ease(b, .012, .05)))
        X = tube(A, Q); d = .004; T = tube((A + d + np.pi) % (2 * np.pi) - np.pi, Q) - tube((A - d + np.pi) % (2 * np.pi) - np.pi, Q); B = tube(A, Q + d) - tube(A, Q - d); normal = figura.unit(np.cross(T, B)); out = X - arm.axis(Q)[0]; normal = normal * np.sign((normal * out).sum(-1).mean())
        X[-1] = X[0]; normal[-1] = normal[0]                                        # one seam, to the last bit
        first = M + n * COLUMNS * R_
        def hung(a, q):
            col = (a / (2 * np.pi) * COLUMNS).reshape(-1) % COLUMNS; row = np.interp(q.reshape(-1), ROWS, np.arange(R_)); c0 = np.floor(col).astype(int) % COLUMNS; cf = col - np.floor(col); r0 = np.clip(np.floor(row).astype(int), 0, R_ - 2); rf = row - r0; W = np.zeros((a.size, every)); i = np.arange(a.size)
            for dc, dr, w in ((0, 0, (1 - cf) * (1 - rf)), (1, 0, cf * (1 - rf)), (0, 1, (1 - cf) * rf), (1, 1, cf * rf)): np.add.at(W, (i, first + (c0 + dc) % COLUMNS * R_ + r0 + dr), w)
            return W
        W = hung(A, Q)
        X_ = X.reshape(-1, 3)
        if n == 0:
            # Its beginning goes with the mantle that lies there.
            far = Q.reshape(-1) < .10; near, w = closest(X_[far], P[lies], 8, .03); held = (old[lies][near] * w[..., None]).sum(1); held = np.concatenate([held, np.zeros((len(held), len(extra)))], 1); held /= held.sum(1, keepdims=True); k = ease(Q.reshape(-1)[far], .050, .10)[:, None]; W[far] = W[far] * k + held * (1 - k)
            Y, m = standing(X_, W); i, j, rr = cell(Y); room = .014 + coarse + .022 * ease(Q.reshape(-1), .03, .09); deep = far & (least[i, j] < 9) & (rr > least[i, j] - room); t, y, _ = cap(Y); Y[deep] = place(t[deep], y[deep], (least[i, j] - room)[deep]); X_ = backed(Y, m); X = X_.reshape(X.shape); print('  manga sob o manto', int(deep.sum()), 'cantos')
        uv = on(SLEEVE, (A / np.pi + 1) / 2, (Q + .03) / (END + .03), S)
        if n == 1:
            # What holds the cloth at the armhole holds the sleeve there too, to the last bit, and lets go of it over a hand's width. Under the arm it lets go at once, so that
            # a raised arm draws the cloth straight and it does not hang below its own seam.
            held = np.concatenate([old[hem], np.zeros((len(hem), len(extra)))], 1); b = (Q - first_(A, hs)).reshape(-1); low = ease(np.abs(A.reshape(-1)), 1.4, 2.2); k = (ease(b, .004, .085) * (1 - low) + (1 - np.clip(1 - (b - .002) / .10, 0, 1) ** 2) * low)[:, None]; i = np.clip(np.searchsorted(ha, A.reshape(-1), 'right') - 1, 0, len(ha) - 2); t = ((A.reshape(-1) - ha[i]) / np.maximum(ha[i + 1] - ha[i], 1e-9))[:, None]; W = W * k + (held[i] * (1 - t) + held[i + 1] * t) * (1 - k)
            pieces.add(np.concatenate([P[hem], X[:, 0]]), np.concatenate([N[hem], normal[:, 0]]), np.concatenate([on(SLEEVE, (ha / np.pi + 1) / 2, (hs + .03) / (END + .03), S), uv[:, 0]]), np.concatenate([held, W.reshape(*A.shape, -1)[:, 0]]), cava.zipped(ha, aa))
        G = strip(around + 1, len(s)); g = W.reshape(*A.shape, -1); pieces.add(X, normal, uv, W, G)
        # The cuff is turned in, and a hand's breadth of the inner side is lit: one looks into it.
        a, b = X[:, -1], normal[:, -1]; t = figura.unit(X[:, -1] - X[:, -2]); c = arm.axis(np.full(around + 1, END))[0]; rows = [(a, b), (a - b * .0030 + t * .0010, t - b * .2), (a - b * .0052 - t * .004, -b)] + ([(tube(aa, np.full(around + 1, END - .045)) - b * .0075, -b)] if level != 'longe' else [])
        for (p0, n0), (p1, n1) in zip(rows[:-1], rows[1:]): deep = p1 is rows[-1][0] and level != 'longe'; pieces.add(np.stack([p0, p1]), np.stack([n1, n1]), np.stack([uv[:, -1], uv[:, -1] - [0, .035 if deep else .004]]), np.stack([g[:, -1], hung(aa, np.full(around + 1, END - .045)) if deep else g[:, -1]]), strip(2, around + 1))

        # The forearm: from the skin of the wrist up to the elbow.
        k = np.append(np.linspace(.0, .242, dict(perto=7, medio=5, longe=3)[level]), .254); ring = dict(perto=16, medio=10, longe=7)[level]; f0 = far0 = None; own = np.unique(F[skin & ~gone & ~woven & (off < .045) & (C[:, 0] * arm.s > .1) & (reach > arm.L + .225) & (reach < arm.L + .242)]); p, dd = arm.axis(np.full(1, arm.L + .240)); q = P[own] - p[0]; q = q - np.outer(q @ dd[0], dd[0]); e, ff = arm.ring(np.array(arm.L + .240))[2:4]; x, y = q @ e, q @ ff; (x0, x1), (y0, y1) = np.percentile(x, (4, 96)), np.percentile(y, (4, 96)); cx, cy, rx, ry = (x0 + x1) / 2, (y0 + y1) / 2, (x1 - x0) / 2, (y1 - y0) / 2; print('  punho', side, 'meio', round(cx, 3), round(cy, 3), 'raios', round(rx, 3), round(ry, 3)); wrist = p[0], dd[0], e, ff
        a, z = np.meshgrid(np.linspace(0, 2 * np.pi, ring + 1), k, indexing='ij'); p, dd, e, ff, _, _ = arm.ring(arm.L + z); g_ = ease(z, .04, .235); bear = np.arctan2(y - cy, x - cx); rim = np.hypot(x - cx, y - cy)
        # At the wrist the outline of his own skin, so that its edge lies on the forearm and nobody looks into it.
        edge = np.array([np.median(rim[k_]) if (k_ := np.abs((bear - t + np.pi) % (2 * np.pi) - np.pi) < .30).sum() > 2 else np.hypot(rx * np.cos(t), ry * np.sin(t)) for t in a[:, 0]]); edge[-1] = edge[0]
        loose = own[((P[own] - arm.E) @ arm.b) < .246]; o_, d_, e_, f_ = wrist; q = P[loose] - o_; q = q - np.outer(q @ d_, d_); x, y = q @ e_ - cx, q @ f_ - cy; high = np.maximum(np.hypot(x, y), 1e-6); low = np.minimum(high, np.interp(np.arctan2(y, x) % (2 * np.pi), a[:, 0], edge) + .0004); fig.P[loose] -= (np.outer(x, e_) + np.outer(y, f_)) * (1 - low / high)[:, None]
        wx = wy = .037 * (1 - g_) + (edge[:, None] - .0004) * g_ - .0045 * ease(z, .242, .254); Y = p + e * (cx * g_ + wx * np.cos(a))[..., None] + ff * (cy * g_ + wy * np.sin(a))[..., None]; NY = figura.unit(e * (np.cos(a) / wx)[..., None] + ff * (np.sin(a) / wy)[..., None])
        W = np.zeros((a.size, every)); w = .5 * ease(z.reshape(-1), .17, .25); W[:, body.slot(side + 'ForeArm')] = 1 - w; W[:, body.slot(side + 'Hand')] = w; pieces.add(Y, NY, on(SKIN, a / (2 * np.pi), z / .254, S), W, strip(*a.shape))

    # Below, where the sculpted tunic ends torn under the mantle, a piece of the same linen lies behind its border: he who raises an arm shows no hole there.
    ribs = trunk & (C[:, 0] < .02); D = manta.Hull(PS, F[ribs]); D0 = D.soft(D.D, 4, 6); wide, tall = dict(perto=(14, 7), medio=(6, 4), longe=(6, 4))[level]; tp, hp = np.meshgrid(np.radians(np.linspace(26, 160, wide)), np.linspace(1.095, 1.262, tall), indexing='ij'); Y = place(tp, hp, D.at(D0, tp, hp) - .012); i, j, rr = cell(Y); rr = np.where(least[i, j] < 9, np.minimum(rr, least[i, j] - .012), rr); Y = place(tp, hp, rr); NY = figura.unit(Y - place(tp, hp, np.full_like(tp, .02)))
    chest = np.unique(F[ribs & (P[F][:, :, 1].min(1) > 1.09)]); near, w = closest(Y.reshape(-1, 3), PS[chest], 8, .03); W = (old[chest][near] * w[..., None]).sum(1); limbs = [body.slot('Right' + n) for n in ('Shoulder', 'Arm', 'ForeArm', 'Hand')]; W[:, body.slot('Spine2')] += W[:, limbs].sum(1); W[:, limbs] = 0; Y_, W, _ = under(Y.reshape(-1, 3), W, .016); W = np.concatenate([W, np.zeros((len(W), len(extra)))], 1); _, m = standing(Y_, W); Xs = backed(Y_, m); Ns = np.einsum('vij,vj->vi', np.linalg.inv(m)[:, :3, :3], NY.reshape(-1, 3)); pieces.add(Xs, Ns, on(SHIRT, np.linspace(0, 1, wide)[:, None] * np.ones(tall), 1 - .55 * np.linspace(0, 1, tall)[None] * np.ones((wide, 1)), S), W, strip(wide, tall))
    XX, NN, UVN, WW, FN = pieces.all(); JN, WN = four(WW)

    # The old tunic under the mantle does what the mantle does, or it comes through where he raises an arm.
    P1, N1, J1_, W1 = fig.P.copy(), fig.N.copy(), keptJ.copy(), fig.W.copy(); whole = great & (UV[F][:, :, 0].min(1) > manta.SASH[0] / 4096 - 1e-6) & (UV[F][:, :, 0].max(1) < manta.SASH[1] / 4096 + 1e-6) & (C[:, 1] > 1.12); own = np.unique(F[(~woven & ~gone & (hand[F].max(1) < .1) & (C[:, 1] > 1.0) & (C[:, 1] < 1.62)) | whole]); Y, W, k = under(PS[own], old[own], .014); own, Y, W = own[k > 0], Y[k > 0], W[k > 0]; J1_[own], W1[own] = four(W); m = np.linalg.inv(np.einsum('vk,vkij->vij', W1[own], bonesS[J1_[own]]))
    P1[own] = np.einsum('vij,vj->vi', m[:, :3, :3], Y - [0, lift, 0]) + m[:, :3, 3]; N1[own] = np.einsum('vij,vj->vi', m[:, :3, :3], NS[own]); print('  túnica velha sob o manto', len(own), 'cantos')

    # What was sewn under the mantle with it is the same shirt, and gets the same linen.
    shirt = whole.copy(); sash = great & ~wool & (UV[F][:, :, 0].min(1) > manta.SASH[0] / 4096 - 1e-6) & (UV[F][:, :, 0].max(1) < manta.SASH[1] / 4096 + 1e-6)
    while True:
        on_ = np.zeros(len(P), bool); on_[F[shirt]] = True; more = sash & on_[F].any(1)
        if (more == shirt).all(): break
        shirt = more
    own = np.unique(F[shirt]); q = UV[own]; q = (q - q.min(0)) / np.ptp(q, axis=0); print('  camisa sob o manto', int(shirt.sum()), 'faces', C[shirt, 1].min().round(2), C[shirt, 1].max().round(2)); UV = UV.copy(); UV[own] = on(SHIRT, q[:, 1], 1 - q[:, 0], S); ours = np.zeros(len(P), bool); ours[own] = True

    # Into the space of the file.
    m = np.linalg.inv(np.einsum('vk,vkij->vij', WN, bonesR[JN])); PN = np.einsum('vij,vj->vi', m[:, :3, :3], XX) + m[:, :3, 3]; NN = figura.unit(np.einsum('vij,vj->vi', m[:, :3, :3], NN))
    F1 = F[~gone]; used = np.unique(F1); to = np.full(len(P), -1); to[used] = np.arange(len(used)); F1 = to[F1]; J1 = J1_[used]; J1 = np.where(J1 < 0, body.slot('Spine2'), J1); UV1 = UV[used]; below = (UV1[:, 1] > line - 1e-6) | ours[used]
    own = ~below[F1].any(1); room = int(np.floor(512 * (1 - UNDER))) - 1; moved, copies = linho.packed(UV1, F1[own], room=room); UV2 = np.where(below[:, None], UV1, moved); out = []; low = int(round(S * linho.STRIP)) + int(round(S * manta.STRIP))
    for old_, new, fill, quality in zip(maps, painted(linen, flesh, his), ((200, 178, 150), (128, 128, 255), (255, 220, 0)), (95, 97, 92)):
        b = linho.moved(old_, copies, fill); b[S - low:] = old_[S - low:]; k = 4096 // S; tall = int(round(S * STRIP)); q = new if k == 1 else new[:tall * k].reshape(tall, k, S, k, 3).astype(float).mean((1, 3)).round().astype(np.uint8); b[S - low - tall:S - low] = q; out.append(pictures.webp(b, quality) if end == 'webp' else pictures.png(b))
    info = figura.write(target, body, np.concatenate([P1[used], PN]), np.concatenate([N1[used], NN]), np.concatenate([UV2, UVN]), np.concatenate([F1, FN + len(used)]), np.concatenate([J1, JN]), np.concatenate([W1[used], WN]), [(d, 'image/' + end) for d in out], extra=extra, name='heroi'); print(' ', os.path.basename(target), info, 'mangas', len(FN), 'triângulos')


if __name__ == '__main__':
    a = argparse.ArgumentParser(); a.add_argument('entrada'); a.add_argument('saida'); a.add_argument('nivel', choices=list(SIZE)); a.add_argument('--mapas', default='webp', choices=('webp', 'png')); o = a.parse_args(); sew(o.entrada, o.saida, o.nivel, linho.Pictures(), o.mapas)
