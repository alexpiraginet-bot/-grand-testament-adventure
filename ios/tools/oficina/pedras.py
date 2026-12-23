"""Basalt: boulders and outcrops broken along planes and worn round, and runs of dry wall built stone by stone."""
import os, sys; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from base import *

# The picture is the plaster of the houses, the only one of the app without joints: its own colour is taken out and the tone of
# the stone put in, so that its flakes and cracks become those of old basalt.
PLASTER, PAVING = MEAN['rock'], MEAN['basalt']; WARM, COLD, LICHEN = np.array([.118, .1, .082]), np.array([.082, .086, .092]), np.array([.24, .215, .145]); SOIL = np.array([.22, .17, .115])


def worn(P, N, k, o, seed, base):
    """Tone of old basalt: dark in cracks, paler on what the sun and the birds reach, stained by lichen."""
    n = Noise(seed); a, b, c = n(P, 1.7, 3), n(P + 9, 4.5, 3), n(P + 21, 2.6, 2); C = mix(COLD, WARM, smooth(a, -.4, .4)[:, None]); up = np.clip(N[:, 1], 0, 1)
    spots = smooth(b + .45 * c + .35 * up, .42, .68)[:, None] * .55; C = mix(C, LICHEN, spots); dust = smooth(P[:, 1], .22, .0)[:, None] * .5; C = mix(C, SOIL, dust)
    return C / PLASTER * base * (.3 + .7 * o) * (1 + .42 * k) * (1 + .18 * b[:, None]) * (.88 + .22 * up)[:, None]


def spread(P, F, scale, shift):
    """The picture from the side each face looks at. Splits what the sides do not share."""
    side = np.abs(face_normals(P, F)).argmax(1); at, uv, T, seen = [], [], np.zeros_like(F), {}
    for f, t in enumerate(F):
        for j, i in enumerate(t):
            key = (i, side[f])
            if key not in seen: seen[key] = len(at); at.append(i); uv.append(P[i][[(2, 1), (0, 2), (0, 1)][side[f]],] .reshape(-1) * scale + shift * (1 + side[f]))
            T[f, j] = seen[key]
    return np.array(at), np.array(uv), T


def boulder(seed, size, cuts, flat=.0, sub=5, rough=.05, steps=0.0):
    """A ball cut by planes; the edges are worn by a smooth minimum, so flat faces meet in rounded ridges."""
    bm = bmesh.new(); bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1); D = np.array([v.co[:] for v in bm.verts]); F = np.array([[v.index for v in f.verts] for f in bm.faces]); bm.free()
    r, n = np.random.default_rng(seed), Noise(seed); K = r.normal(size=(cuts, 3)); K /= np.linalg.norm(K, axis=1)[:, None]; K[0], K[1] = [.12, .98, .1], [-.3, .9, .3]; h = .5 + .42 * r.random(cuts); h[0] = .66
    d = D @ K.T; reach = np.where(d > .05, h / np.maximum(d, .05), 9.0); sharp = 17.0; R = -np.log(np.exp(-sharp * reach).sum(1) + np.exp(-sharp * 1.12)) / sharp
    P = D * R[:, None]; P = P + D * (rough * n(P, 2.1, 4) + .5 * rough * -np.abs(n(P + 5, 3.4, 2)))[:, None]
    if steps: q = P[:, 1] / steps; P[:, 1] = mix(P[:, 1], (np.floor(q) + smooth(q - np.floor(q), .55, 1)) * steps, .55)
    P = P * size; return P, F


def stone_piece(name, P, F, budget, seed, sink, base=1.0, reach=.8):
    P = P - [(P[:, 0].min() + P[:, 0].max()) / 2, 0, (P[:, 2].min() + P[:, 2].max()) / 2]; HN, k = normals(P, F, 180), cavity(P, F, 10, .02)
    keep_ = P[F][:, :, 1].max(1) > -sink - .04; used = np.unique(F[keep_]); back = np.zeros(len(P), int); back[used] = np.arange(len(used)); HP, HN2, k2, HF = P[used], HN[used], k[used], back[F[keep_]]
    # Splitting by sides costs vertices: look for the count that still fits.
    lo, hi, best = .4, 1.0, None
    for _ in range(5):
        q = (lo + hi) / 2; L, _, LF = reduce(HP, np.zeros((len(HP), 2)), HF, int(budget * q)); at, uv, T = spread(L, LF, .62, np.array([.37, .21]) * seed)
        if len(at) <= budget: lo, best = q, (L[at], uv, T)
        else: hi = q
    L, uv, T = best; N, k3 = carried(L, HP, HF, HN2, k2); N /= np.linalg.norm(N, axis=1)[:, None]; f = face_normals(L, T); own = np.zeros_like(L)
    for j in range(3): np.add.at(own, T[:, j], f)
    own /= np.linalg.norm(own, axis=1)[:, None] + 1e-12; N = N * .72 + own * .28; o = occlusion(L, N, [(HP, HF)], reach, 72, False, 0.0); return dressed('Feira / ' + name, 'rock', L, uv, T, worn(L, N, k3, o, seed, base), N)


def stone_far(piece, count):
    lo, hi, best = .3, 1.0, None; W = Mesh(); W.add(piece['P'], piece['F']); W.done(); key, back = np.unique(np.round(piece['P'], 5), axis=0, return_inverse=True); F = back.reshape(-1)[piece['F']]
    for _ in range(6):
        q = (lo + hi) / 2; L, _, LF = reduce(key, np.zeros((len(key), 2)), F, int(count * q)); at, uv, T = spread(L, LF, .62, np.array([.3, .7]))
        if len(at) <= count: lo, best = q, (L[at], uv, T, normals(L, LF, 180)[at])
        else: hi = q
    L, uv, T, N = best; return dressed(piece['name'] + ' longe', 'rock', L, uv, T, carried(L, piece['P'], piece['F'], piece['C'])[0], N)


def outcrop(name, seed, long, count):
    """Slabs of one bed of rock that break through the ground, leaning the same way."""
    r = np.random.default_rng(seed); clear(); objects = []
    for i in range(count):
        t = (i + .5) / count - .5; w = 1 - (2 * t) ** 2; P, F = boulder(seed * 10 + i, np.array([long / count * (1.15 + .5 * r.random()), .42 + .8 * w * (.6 + .6 * r.random()), .6 + .7 * w * r.random()]), 13, sub=4, rough=.07, steps=.3)
        a, lean = .45 * (r.random() - .5), .2 + .12 * r.random(); c, s = math.cos(a), math.sin(a); cl, sl = math.cos(lean), math.sin(lean); P = P @ np.array([[cl, sl, 0], [-sl, cl, 0], [0, 0, 1]]); P = P @ np.array([[c, 0, -s], [0, 1, 0], [s, 0, c]])
        objects.append(thing('laje', P + [t * long * .86, .02 + .1 * r.random(), (r.random() - .5) * .75], F))
    a = objects[0]
    for b in objects[1:]:
        m = a.modifiers.new('u', 'BOOLEAN'); m.operation = 'UNION'; m.object = b; m.solver = 'EXACT'
    m = a.modifiers.new('r', 'REMESH'); m.mode = 'VOXEL'; m.voxel_size = .032; P, _, F = read(a); n = Noise(seed); N = normals(P, F, 180); P = P + N * (.022 * n(P, 5, 3) - .02 * np.abs(n(P + 3, 2.2, 2)))[:, None]
    return stone_piece(name, P, F, 1190, seed, .3)


def block(r, x0, x1, y0, y1, z0, z1, gap=.012, bulge=.05):
    """A fitted stone: 3×3 points on each side, sunk at the joints and swollen in the middle. The bed side is left out."""
    c, h = np.array([(x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2]), np.array([x1 - x0, y1 - y0, z1 - z0]) / 2 - gap; skew = r.normal(size=(2, 3)) * (0 if x0 < -.99 or x1 > .99 else .06); faces = []
    for ax in range(3):
        for s in (-1, 1):
            i, j = [(1, 2), (2, 0), (0, 1)][ax]; g = np.array([-1, 0, 1.0]); a, b = np.meshgrid(g, g, indexing='ij'); q = np.zeros((9, 3)); q[:, ax], q[:, i], q[:, j] = s, a.reshape(-1), b.reshape(-1); e = (np.abs(q) > .5).sum(1); k = np.where(e == 3, .93, np.where(e == 2, .98, 1.0))
            p = c + q * h * k[:, None]; mid = e == 1; p[mid, ax] += s * bulge * (.4 + .9 * r.random()) * (abs(p[4, 0]) < .97 or ax != 0); p = p + (q[:, [1]] * skew[0] + q[:, [0]] * skew[1]) * h.min() * 2; f = quads(2, 2); f = f if s > 0 else f[:, ::-1]; f = f[:, ::-1]
            if np.dot(face_normals(p, f).sum(0), q[4]) < 0: f = f[:, ::-1]
            faces.append((ax, s, p, f, np.stack([q[:, j], q[:, i]], 1) if ax != 1 else np.stack([q[:, j], q[:, i]], 1)))
    return faces


def courses(r, noise, fall):
    """Rows of stones on the two faces, closed above by stones as wide as the wall. The joints of the ends are the same in every wall."""
    same, rows, y = np.random.default_rng(99), [], -.3
    for h in same.permutation([.15, .18, .2, .22, .27]): rows.append((y, y + h)); y += h
    out = []; lim = lambda i, side: 9 if not fall else .7 - 1.5 * max(0, (rows[min(i, len(rows) - 1)][0] + .3) / 1.15) ** 1.25 + .14 * noise(np.array([[i * 1.7, side, 0]]))[0]
    for i, (a, b) in enumerate(rows + [(y, .9)]):
        cap = i == len(rows)
        for side in (0,) if cap else (-1, 1):
            xs, x = [-1.0], -1.0 + (.2 + .1 * same.random() if i % 2 else .36)
            while x < .74: xs.append(x); x += .2 + .24 * r.random() ** 1.3
            xs.append(1.0)
            for p, q in zip(xs[:-1], xs[1:]):
                if (p + q) / 2 > lim(i, side): continue
                w = .25 - .034 * i / len(rows); edge = p < -.99 or q > .99; dy = 0 if edge else .035 * (r.random() - .5); top = b + (0 if edge else .1 * (r.random() - .4)) if cap else b
                out.append((p, q, a + dy * .5, top + dy, -w if side <= 0 else 0, w if side >= 0 else 0, side, cap, (p + q) / 2 > lim(i + 1, side) - .1))
    return out


def built(name, seed, fall=False):
    r, noise = np.random.default_rng(seed), Noise(seed); cells, solids, loose = [], [], []
    for x0, x1, y0, y1, z0, z1, side, cap, bare in courses(r, noise, fall):
        tone, warm, shift = .72 + .62 * r.random(), r.random(), r.random(2) * 7
        for ax, s, p, f, uv in block(r, x0, x1, y0, y1, z0, z1, .004, .018 + .024 * r.random()):
            if (ax == 2 and side and s != side) or (ax == 1 and (s < 0 or not (cap or bare))) or (ax == 0 and not (cap or (fall and s > 0 and bare) or (x0 if s < 0 else x1) * s > .99)): continue
            if ax == 0: p, f = p[[0, 2, 6, 8]], np.array([[0, 1, 2], [2, 1, 3]]) if np.dot(face_normals(p[[0, 2, 6]], np.array([[0, 1, 2]]))[0], [s, 0, 0]) > 0 else np.array([[0, 2, 1], [2, 3, 1]])
            cells.append((p, f, p[:, [(2, 1), (0, 2), (0, 1)][ax]] * .7 + shift, tone, warm))
    H, edge = .74, -.72 if fall else .97; core = Mesh(); q = np.array([[-.97, -.3, .225], [.97 if not fall else .26, -.3, .225], [edge, H, .19], [-.97, H, .19]])   # closes the joints
    for s in (1, -1): core.add(q * [1, 1, s], [[0, 1, 2], [0, 2, 3]] if s > 0 else [[0, 2, 1], [0, 3, 2]], q[:, :2] * .7)
    if fall: core.add([q[1], q[1] * [1, 1, -1], q[2] * [1, 1, -1], q[2]], [[0, 1, 2], [0, 2, 3]], np.zeros((4, 2)))
    core.done()
    for i in range(8 if fall else 0):                                            # what fell lies at the foot of the broken end
        s, x, z = .105 + .055 * r.random(), .25 + .8 * r.random() ** .8, (r.random() - .5) * 1.05; P, F = boulder(700 + seed + i, np.array([s * 1.5, s * 1.15, s * 1.25]), 8, sub=1, rough=.02); loose.append((P + [x, s * .55, z], F, .75 + .6 * r.random(), r.random()))
    parts = [(c[0], c[1]) for c in cells] + [(core.P, core.F)] + [(l[0], l[1]) for l in loose]; P = np.concatenate([p for p, _ in parts]); F = np.concatenate([np.asarray(f) + o for (_, f), o in zip(parts, np.cumsum([0] + [len(p) for p, _ in parts]))]); m = Mesh()
    def put(p, f, uv, tone, warm, shut, N):
        o = occlusion(p, N, [(P, F)], .45, 56, False, 0.0); C = np.broadcast_to(mix(COLD, WARM, warm), p.shape); b = noise(p, 5, 3)[:, None]; C = mix(C, LICHEN, smooth(noise(p + 7, 3.3, 3) + .3 * N[:, 1], .28, .55)[:, None] * .5); C = mix(C, SOIL, smooth(p[:, 1], .2, .0)[:, None] * .5)
        m.add(p, f, uv, C / PLASTER * tone * shut * (.3 + .7 * o) * (1 + .3 * b), N)
    for p, f, uv, tone, warm in cells:
        shut = np.array([.55, .78, .55, .78, 1.15, .78, .55, .78, .55] if len(p) == 9 else [.7] * 4); put(p, f, uv, tone, warm, shut[:, None], normals(p, f, 180))
    m.add(core.P, core.F, core.UV, np.broadcast_to(COLD / PLASTER * .22, core.P.shape))
    for p, f, tone, warm in loose: n = normals(p, f, 180); at, uv, t = spread(p, f, .7, r.random(2)); put(p[at], t, uv, tone, warm, 1.0, n[at])
    m.done(); return dressed('Feira / ' + name, 'rock', m.P, m.UV, m.F, m.C, m.N)


def wall_far(piece, fall=False):
    """Two faces and a top with the tones of the stones, a quad for some of them."""
    cols, rows = (6, 3); P, F, C, UV, n = [], [], [], [], 0; H = tree(piece['P'], piece['F']); edge = 1.0
    prof = [(-.3, .235), (.3, .222), (.88, .2), (.88, -.2), (.3, -.222), (-.3, -.235)]; xs = np.linspace(-1, 1, 9 if not fall else 9); Q = []
    for x in xs:
        cut = .9 if not fall else np.clip(1.05 - .95 * (x + .75), .1, .9)
        for y, z in prof: Q.append([x, min(y, cut) if y > 0 else y, z])
    Q = np.array(Q); f = []
    for i in range(len(xs) - 1):
        for j in range(5): a = i * 6 + j; f += [[a, a + 6, a + 1], [a + 1, a + 6, a + 7]]
    f = np.array(f); f = f if np.dot(face_normals(Q, f)[0], [0, 0, 1]) > 0 else f[:, ::-1]; C = np.stack([piece['C'][np.argsort(np.linalg.norm(piece['P'] - q, axis=1))[:16]].mean(0) for q in Q]) * .95
    # Split the faces, the top keeps its own light.
    P2, C2, UV2, F2 = [], [], [], []
    for j in range(5):
        for i in range(len(xs)):
            for e in (0, 1): q = Q[i * 6 + j + e]; P2.append(q); C2.append(C[i * 6 + j + e]); UV2.append([q[0] * .5 + .1, (q[2] if j == 2 else q[1]) * .72])
        o = j * len(xs) * 2; F2 += [t for i in range(len(xs) - 1) for t in ([o + i * 2, o + i * 2 + 2, o + i * 2 + 1], [o + i * 2 + 1, o + i * 2 + 2, o + i * 2 + 3])]
    F2 = np.array(F2); P2 = np.array(P2); F2 = F2 if np.dot(face_normals(P2, F2)[0], [0, 0, 1]) > 0 else F2[:, ::-1]; ends = []
    for i, s in ((0, -1), (len(xs) - 1, 1)):                                                                                                # the ends are closed too
        o, c = len(P2) + len(ends), [i * 6, i * 6 + 2, i * 6 + 3, i * 6 + 5]; ends += [Q[k] for k in c]; C2 += [C[k] for k in c]; UV2 += [[Q[k][2] * .5, Q[k][1] * .72] for k in c]; t = np.array([[o, o + 1, o + 2], [o, o + 2, o + 3]]); d = np.cross(Q[c[1]] - Q[c[0]], Q[c[2]] - Q[c[0]])[0] * s; F2 = np.concatenate([F2, t if d > 0 else t[:, ::-1]])
    P2 = np.concatenate([P2, ends]); return dressed(piece['name'] + ' longe', 'basalt', P2, np.array(UV2), F2, np.array(C2) * PLASTER / PAVING * 1.3)


if __name__ == '__main__':
    clear(); pieces = []
    for i, (size, cuts) in enumerate((((.98, .82, .8), 12), ((.86, 1.05, .76), 10), ((1.05, .7, .82), 14), ((.84, .9, .92), 9))):
        P, F = boulder(41 + i, np.array(size), cuts); P[:, 1] += size[1] * .3; pieces.append(stone_piece(f'rocha {i + 1}', P, F, 495, 41 + i, .14))
    pieces += [outcrop('afloramento 1', 3, 5.0, 6), outcrop('afloramento 2', 8, 4.6, 5)]
    away = [stone_far(p, int(len(p['P']) * .15)) for p in pieces]; walls = [built(f'muro {i}', 60 + i) for i in (1, 2, 3)] + [built('muro ponta', 70, True)]
    keep(os.path.join(wanted()[0], 'pedras.npz'), pieces + walls + away + [wall_far(p, 'ponta' in p['name']) for p in walls])
