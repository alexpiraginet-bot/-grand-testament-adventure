"""Awnings: white cloth gathered into the ropes at the four corners of the stall, higher at the back (−z). Each hangs by its own weight."""
import os, sys; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from base import *

W, D, BACK, FRONT = 3.5, 2.75, 2.72, 2.24   # the corners of `estacas`, in feira.mjs


def awning(name, seed, loose, bow, ties=(), slack=(1, 1), heavy=.13, gather=1.15, folds=6):
    clear(); noise, cols, rows = Noise(seed), 104, 82
    v, u = np.meshgrid(np.linspace(0, 1, rows + 1), np.linspace(0, 1, cols + 1), indexing='ij'); u, v = u.reshape(-1), v.reshape(-1)
    a, b = np.sin(np.pi * u), np.sin(np.pi * v)
    # Cut with hollow edges, so that the corners end in points. A back tied along a beam stays straight.
    x, z = (u - .5) * W * (1 - bow * b), (v - .5) * D * (1 - bow * .9 * a * np.where((v < .5) & bool(ties), 0, 1))
    P = np.stack([x, mix(BACK, FRONT, z / D + .5) - .22 * (a * b) ** .8 + .014 * noise(np.stack([u * 9, v * 9, u * 0], 1)), z], 1)
    rest = np.stack([x * (1 + loose * slack[0]), z * 0, z * (1 + loose * slack[1]) * 1.02], 1); pins = np.zeros(len(u))
    # The cloth is bunched in the rope: the quarter turn of each corner closes like a fan and the folds run out from it.
    for i, (cx, cz) in enumerate(((-1, -1), (1, -1), (-1, 1), (1, 1))):
        c = np.array([cx * W / 2, cz * D / 2]); q = np.stack([x, z], 1) - c; d = np.hypot(*q.T); near = d < gather; t = d[near] / gather
        angle = np.arctan2(q[near, 1] * -cz, q[near, 0] * -cx); shut = mix(.55, 1, smooth(t, 0, 1) ** .7); turn = np.pi / 4 + (angle - np.pi / 4) * shut
        P[near, 0], P[near, 2] = c[0] - cx * d[near] * np.cos(turn), c[1] - cz * d[near] * np.sin(turn)
        P[near, 1] += .2 * d[near] * (1 - t) * np.cos(angle * 4 * folds + i + 1.5 * noise(np.stack([d[near] * 2, d[near] * 0 + i, angle], 1))); pins[d < .085] = 1
    for t in ties:
        k = int(round(t * cols)); pins[k] = 1; P[k] = [(t - .5) * W, BACK - .02, -D / 2]
    HP, HUV, HF = cloth(P, quads(cols, rows), np.stack([u * 3.1, v * 2.4], 1), 80, rest=rest, pins=pins, mass=heavy, stretch=90, squeeze=6, bend=.02, shear=5, quality=12, self_hit=.006)
    HN, dirt = normals(HP, HF, 180), cavity(HP, HF, 24, .012)
    P, UV, F = reduce(HP, HUV, HF, 800); N, k = carried(P, HP, HF, HN, dirt)
    open_ = occlusion(P, N, [(HP, HF)], .9, 48, True); hem = np.exp(-np.minimum.reduce([UV[:, 0] / 3.1, 1 - UV[:, 0] / 3.1, UV[:, 1] / 2.4, 1 - UV[:, 1] / 2.4]) * 60)[:, None]
    stain = noise(np.stack([UV[:, 0] * 1.3, UV[:, 1] * 1.3, UV[:, 0] * 0 + seed], 1), 1, 3)[:, None]
    m = Mesh().tint(0xffffff, 1.08); m.add(P, F, UV, (.5 + .5 * open_) * (1 + .3 * k) * (1 - .2 * hem) * (1 + .07 * stain), N); plain = m.count
    # The front hem lost threads: thin, of uneven length.
    r = np.random.default_rng(seed); edge = np.array(sorted((q for q in range(len(HP)) if HUV[q, 1] > 2.4 - 1e-4), key=lambda q: HUV[q, 0]))
    for t in np.sort(r.random(30)) * (len(edge) - 3) + 1:
        i = edge[int(t)]; p, n = HP[i], HN[i]; long = .025 + .1 * r.random() ** 2.4; w = .004 + .006 * r.random()
        m.add([p + [-w, .002, 0], p + [w, .002, 0], p + [(r.random() - .5) * .03, -long * .92, long * .3]], [[0, 1, 2]], [HUV[i], HUV[i] + [.01, 0], HUV[i] + [0, long]], [[.85], [.85], [.7]], [n] * 3)
    m.done(); full = dressed('Feira / ' + name, 'fabric', m.P, m.UV, m.F, m.C, m.N); 
    # From afar: a coarse net over the same cloth.
    order = np.lexsort((np.round(HUV[:, 0], 4), np.round(HUV[:, 1], 4))); pick = np.array([order[int(round(j * rows / 8)) * (cols + 1) + int(round(i * cols / 12))] for j in range(9) for i in range(13)])
    C = m.C[:plain]; soft = .7 * np.median(C, 0) + .3 * carried(HP[pick], m.P[:plain], m.F[(m.F < plain).all(1)], C)[0]
    return full, dressed(full['name'] + ' longe', 'fabric', HP[pick], HUV[pick], quads(12, 8), soft)


out = wanted()[0]
pieces = [awning('toldo', 11, .0, .085), awning('toldo 2', 23, .012, .06, ties=(.2, .4, .6, .8), slack=(1.2, .8), gather=1), awning('toldo 3', 37, .02, .1, slack=(.4, 1.2), heavy=.17, gather=1.3, folds=5)]
keep(os.path.join(out, 'toldos.npz'), [p for p, _ in pieces] + [p for _, p in pieces])
