"""Nets: a heap thrown on the shore (dark mass, mesh over it, floats and their line) and one hung over a gunwale to dry."""
import os, sys; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from base import *

TILE = 2.3   # repeats of the picture of the mesh in a metre of net
KNOT = .012  # a place of that picture without holes, for what is solid in the same material


def crumple(cols, rows, w, d, shrunk, high, seed, waves=5.0):
    """A round net pushed together: the place where it starts to fall and the size it wants to have."""
    noise = Noise(seed); v, u = np.meshgrid(np.linspace(-1, 1, rows + 1), np.linspace(-1, 1, cols + 1), indexing='ij'); u, v = u.reshape(-1), v.reshape(-1)
    x, z = u * np.sqrt(1 - v * v / 2) * w / 2, v * np.sqrt(1 - u * u / 2) * d / 2; r = np.hypot(x / w, z / d) * 2; turn = np.arctan2(z, x)
    a = np.stack([x, z, x * 0], 1); fold = noise(a, waves * .5, 2); drift = np.stack([noise(a + 5, 1.3), noise(a + 9, 1.3)], 1); edge = 1 + .16 * noise(np.stack([np.cos(turn) * 1.6, np.sin(turn) * 1.6, x * 0], 1))
    return np.stack([x * shrunk * edge + .09 * drift[:, 0], .05 + high * np.clip(1 - r * r, 0, 1) ** .7 + .12 * (fold + .8), z * shrunk * edge + .09 * drift[:, 1]], 1), np.stack([x, x * 0, z], 1), np.stack([x + w / 2, z + d / 2], 1)


def shaded(m, P, F, UV, budget, tint, scale, solids, near=.4, dark=.25, ridge=.5, seed=1, grid=None, lift=0.0):
    HN, k = normals(P, F, 180), cavity(P, F, 8, .01)
    LP, LUV, LF = reduce(P, UV, F, budget); N, k = carried(LP, P, F, HN, k); N /= np.linalg.norm(N, axis=1)[:, None] + 1e-9; noise = Noise(seed)
    up = np.sign(N[:, 1:2] + 1e-6); o = occlusion(LP, N * up, solids, near, 60, False, 0.0); m.tint(tint, scale); m.add(LP + N * up * lift, LF, LUV, (dark + (1 - dark) * o) * (1 + ridge * k) * (1 + .25 * noise(LP, 6, 2)[:, None]), N * up)


def turned(F, P):
    """All faces look up as far as they can."""
    return F if face_normals(P, F)[:, 1].sum() > 0 else F[:, ::-1]


def heap():
    clear(); floor(0); dome = lambda u, v: (.92 * v * np.cos(u * TAU), .3 * np.sqrt(np.clip(1 - v * v, 0, 1)) * (1 + .18 * np.sin(u * TAU * 2 + 1)), -.54 * v * np.sin(u * TAU)); g = Mesh(); g.patch(24, 8, dome); g.done(); solid(g.P, turned(g.F, g.P), .02)
    P, rest, UV = crumple(92, 66, 3.2, 2.2, .7, .3, 4, 7); F = quads(92, 66); P[:, 1] += .1 + .31 * np.sqrt(np.clip(1.15 - (P[:, 0] / .92) ** 2 - (P[:, 2] / .54) ** 2, 0, 1))
    P, UV, F = cloth(P, F, UV, 70, rest=rest, mass=.4, stretch=25, squeeze=5, bend=.05, shear=4, air=3, quality=9, self_hit=.006); F = turned(F, P)
    mid = (P.min(0) + P.max(0)) / 2; P[:, [0, 2]] -= mid[[0, 2]]; body = Mesh(); shaded(body, P, F, UV * 6, 1350, 0x6b5236, 1.6, [(P, F)], .35, .3, .8); body.done()
    # The loose layer falls on what the first one left.
    clear(); floor(0); solid(P, F, .012); Q, rest, UV2 = crumple(84, 60, 3.5, 2.4, .74, .4, 9, 6); over = tree(P, F); Q[:, 1] = .3 * Q[:, 1] + [.05 + max((h[0][1] if (h := over.ray_cast(Vector((x + a, 3, z + b)), Vector((0, -1, 0))))[0] else 0) for a, b in ((0, 0), (.04, 0), (-.04, 0), (0, .04), (0, -.04))) for x, _, z in Q]
    F2 = quads(84, 60); Q, UV2, F2 = cloth(Q, F2, UV2, 60, rest=rest, mass=.3, stretch=22, squeeze=4, bend=.04, shear=4, air=3, quality=8, self_hit=.006); F2 = turned(F2, Q)
    veil = Mesh(); shaded(veil, Q, F2, UV2 * TILE, 1300, 0xb39a72, 1.5, [(P, F)], .3, .35, .5, lift=.006)
    # The edge of the net is a rope.
    edge = np.concatenate([np.arange(85), 85 * np.arange(1, 61) + 84, 85 * 60 + np.arange(83, -1, -1), 85 * np.arange(59, -1, -1)]); E = Q[edge]; n = len(E) - 1
    veil.tint(0xb99a6a, 1.5); t = np.linspace(0, 1, n + 1); before = veil.count; veil.pipe(lambda k: np.array([np.interp(k, t, E[:, c]) for c in range(3)]) + [0, .006, 0], 110, .009, .009, 3); veil.UV[-1][:] = np.abs(veil.UV[-1]) % KNOT; veil.done()
    # Floats of cork strung on their line, which wanders over the heap.
    over, floats, r = tree(np.concatenate([P, Q]), np.concatenate([F, F2 + len(P)])), Mesh(), np.random.default_rng(2)
    def on(k):
        a, q = k * TAU * 1.75 + .4, .32 + .5 * (.5 + .5 * math.sin(k * TAU * 2.3)); x, z = 1.0 * q * math.cos(a), .66 * q * math.sin(a); h = over.ray_cast(Vector((x, 2, z)), Vector((0, -1, 0))); return np.array([x, (h[0][1] if h[0] else 0) + .012, z])
    way = np.array([on(k) for k in np.linspace(0, 1, 71)]); s = way.copy()
    for _ in range(2): s[1:-1] = np.maximum(s[1:-1], (s[:-2] + s[2:]) / 2); s[1:-1, 1] = s[1:-1, 1]
    floats.tint(0xcfae78, 2).pipe(lambda k: np.array([np.interp(k, np.linspace(0, 1, 71), s[:, c]) for c in range(3)]), 70, .008, .008, 3)
    for i in range(17):
        k = (i + .5 + .3 * r.random()) / 17; a, b = (np.array([np.interp(k + e, np.linspace(0, 1, 71), s[:, c]) for c in range(3)]) for e in (-.012, .012)); d = b - a; d /= np.linalg.norm(d) + 1e-9; c = (a + b) / 2 + [0, .02, 0]; w = .034 + .012 * r.random()
        floats.tint(0xd8b27a if i % 4 else 0xb77f43, 1.8 + .8 * r.random()).pipe(lambda t: c + d * (t - .5) * .085, 3, lambda t: w * (.72 + .28 * math.sin(math.pi * min(1, max(0, .12 + t * .76)))), None, 7, True)
    floats.done(); N = normals(floats.P, floats.F, 50); floats.C *= .45 + .55 * occlusion(floats.P, N, [(P, F), (floats.P, floats.F)], .2, 40)
    b = dressed('Feira / monte de rede', 'jute', body.P, body.UV, body.F, body.C, body.N); v = dressed('Feira / malha do monte', 'twine', veil.P, veil.UV, veil.F, veil.C, veil.N)
    return [b, v, dressed('Feira / boias do monte', 'wood', floats.P, floats.UV, floats.F, floats.C, N)], far(dict(b, C=.35 * b['C'] + .65 * (lin(0xb39a72, 1.0) * .45 + b['C'] * .4)))


def hung():
    """x along the boat, the hull towards −z with its rail at 1,02, down to the ground and spread there."""
    clear(); floor(0); rail = [(-.34, .55), (-.2, .9), (-.17, 1.0), (-.1, 1.02), (-.02, 1.0), (.0, .95), (-.03, .6), (-.1, .3), (-.24, -.05)]; n = len(rail)
    solid([[x, y, z] for x in (-3, 3) for z, y in rail], [t for i in range(n - 1) for t in ([i, i + n, i + 1], [i + 1, i + n, i + n + 1])], .012, 40)
    noise, cols, rows, W, L = Noise(6), 110, 74, 4.3, 2.55; v, u = np.meshgrid(np.linspace(0, 1, rows + 1), np.linspace(0, 1, cols + 1), indexing='ij'); u, v = u.reshape(-1), v.reshape(-1); d = v * L
    way = np.array([(-.24, .82), (-.17, 1.045), (-.08, 1.06), (.02, 1.04), (.07, .9), (.3, .12), (.42, .05), (1.4, .05)]); s = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(way, axis=0).T))]); z, y = np.interp(d, s, way[:, 0]), np.interp(d, s, way[:, 1])
    fold = np.sin(u * 62 + 5 * noise(np.stack([u * 5, u * 0, u * 0], 1)) + .8 * noise(np.stack([v * 2, u * 6, u * 0], 1))); wide = 2.75 + .4 * smooth(v, .3, 1); ripple = smooth(d, .05, .5)
    P = np.stack([(u - .5) * wide + .05 * noise(np.stack([u * 8, v * 3, u * 0], 1)), y + .03 * (fold + 1) * smooth(d, 1.2, 1.5), z + .07 * (fold + 1) * ripple], 1); pins = (v < 1e-6) * 1.0
    P, UV, F = cloth(P, quads(cols, rows), np.stack([u * W, v * L], 1), 75, rest=np.stack([(u - .5) * wide * mix(1.12, 1.5, ripple), v * L, u * 0], 1), pins=pins, mass=.4, stretch=35, squeeze=3, bend=.04, shear=4, air=5, quality=10, self_hit=.012)
    HN = normals(P, F, 180); m = Mesh(); front = 1 if HN[(P[:, 1] > .3) & (P[:, 1] < .8), 2].mean() > 0 else -1; F = F[:, ::front]
    def layer(P, F, budget, tint, scale, uv, seed):
        HN, k = normals(P, F, 180), cavity(P, F, 8, .012); LP, LUV, LF = reduce(P, UV, F, budget); N, k = carried(LP, P, F, HN, k); N /= np.linalg.norm(N, axis=1)[:, None] + 1e-9; o = occlusion(LP, N, [(P, F)], .35, 50, False, 0.0); m.tint(tint, scale); m.add(LP, LF, LUV * TILE + uv, (.3 + .7 * o) * (1 + .55 * k) * (1 + .2 * Noise(seed)(LP, 5, 2)[:, None]), N)
    layer(P, F, 1500, 0xa58a62, 1.5, 0, 1); M = P * [-.86, 1, 1] + [.03, .004, .0]; M = M + normals(P, F, 180) * [-1, 1, 1] * .016; layer(M, F[:, ::-1], 640, 0xcab48b, 1.35, .37, 2)
    hem = P[-(cols + 1):]; m.tint(0xc2a06c, 1.5); t = np.linspace(0, 1, cols + 1); m.pipe(lambda k: np.array([np.interp(k, t, hem[:, c]) for c in range(3)]) + [0, .008, 0], 60, .01, .01, 3); m.UV[-1][:] = np.abs(m.UV[-1]) % KNOT
    m.done(); return dressed('Feira / rede no barco', 'twine', m.P, m.UV, m.F, m.C, m.N)


if __name__ == '__main__':
    near, away = heap(); keep(os.path.join(wanted()[0], 'redes.npz'), [*near, hung(), away])
