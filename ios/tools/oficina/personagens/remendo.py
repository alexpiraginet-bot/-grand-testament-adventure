"""Closes holes: where two cloths that a sculptor had made one were parted, each is left with one. A patch goes on where the surface around it points, and wears the picture that lies beside it."""
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree
import malha


def lid(P):
    """Triangles between the places of a closed line, with the least area in all (Barequet and Sharir)."""
    n = len(P); A = np.zeros((n, n)); K = np.zeros((n, n), int)
    for w in range(2, n):
        for i in range(n - w):
            j = i + w; k = np.arange(i + 1, j); cost = A[i, k] + A[k, j] + np.linalg.norm(np.cross(P[k] - P[i], P[j] - P[i]), axis=1) / 2; b = int(cost.argmin()); A[i, j], K[i, j] = cost[b], k[b]
    out, todo = [], [(0, n - 1)]
    while todo:
        i, j = todo.pop()
        if j - i > 1: k = K[i, j]; out.append((i, k, j)); todo += [(i, k), (k, j)]
    return np.array(out)


def fair(P, F, free, rounds=1500):
    """Moves the free places so that the bend goes on evenly from what is held (thin plate)."""
    e = malha.edges(F); a, b = e.T; n = len(P); deg = np.bincount(e.ravel(), minlength=n)[:, None].astype(float); lap = lambda x: x - malha.gather(n, np.concatenate([a, b]), np.concatenate([x[b], x[a]])) / deg
    L = lambda x: x * deg - malha.gather(n, np.concatenate([a, b]), np.concatenate([x[b], x[a]])); keep = ~free; X = P.copy()
    def apply(x): y = np.where(free[:, None], x, 0); return np.where(free[:, None], L(L(y) / deg), x)
    fixed = np.where(keep[:, None], P, 0); rhs = np.where(free[:, None], -L(L(fixed) / deg), 0); d = np.where(free[:, None], deg + 1, 1.0); return np.where(free[:, None], malha.solve(apply, rhs, np.where(free[:, None], X, 0), d, rounds, 1e-7), P)


def mend(s, loop, cloth, name=''):
    """Closes one line of a skin (preparar.Skin). `cloth`: vertices whose triangles may lend their picture."""
    P = s.P; loop = np.array(loop); X = P[loop]; T = lid(X); step_ = np.linalg.norm(X - np.roll(X, -1, 0), axis=1).mean() * 1.3
    # A ring of the old surface comes along, held, so that the patch leaves the rim in its direction.
    rim = np.isin(np.arange(len(P)), loop); near = rim[s.F].any(1); around = np.isin(np.arange(len(P)), s.F[near]); near = around[s.F].any(1) & cloth[s.F].all(1); ring = s.F[near]; ids = np.unique(np.concatenate([ring.ravel(), loop])); new = np.full(len(P), -1); new[ids] = np.arange(len(ids)); Q = P[ids]
    # The lid turns the same way as its neighbours: an edge of the rim runs the other way round in it.
    e = {(a, b) for f in ring.tolist() for a, b in ((f[0], f[1]), (f[1], f[2]), (f[2], f[0]))}; F = loop[T]; same = sum((a, b) in e for f in F.tolist() for a, b in ((f[0], f[1]), (f[1], f[2]), (f[2], f[0])))
    if same > len(loop) / 2: F = F[:, ::-1]
    F = new[F]; size = np.full(len(Q), step_); size[new[loop]] = 1.0; size[:] = np.where(np.isin(np.arange(len(Q)), new[loop]), 1.0, step_); G, H, _, _ = malha.refine(Q, F, np.zeros((len(F), 3, 2)), size)
    # Edges between two places of the rim are too long for the sizes of their ends: split them by hand first.
    for _ in range(12):
        ee = np.sort(np.concatenate([H[:, [0, 1]], H[:, [1, 2]], H[:, [2, 0]]]), 1); u, c = np.unique(ee, axis=0, return_counts=True); inner = u[c == 2]; long = np.linalg.norm(G[inner[:, 0]] - G[inner[:, 1]], axis=1); go = inner[long > step_ * 1.5]
        if len(go) == 0: break
        go = go[np.argsort(-np.linalg.norm(G[go[:, 0]] - G[go[:, 1]], axis=1))]; mid = {}; busy = np.zeros(len(H), bool); of = {}
        for t, f in enumerate(H.tolist()):
            for a, b in ((f[0], f[1]), (f[1], f[2]), (f[2], f[0])): of.setdefault((min(a, b), max(a, b)), []).append(t)
        add, faces = [], []
        for a, b in go.tolist():
            ts = of[a, b]
            if busy[ts].any(): continue
            busy[ts] = True; m = len(G) + len(add); add.append((G[a] + G[b]) / 2)
            for t in ts: f = H[t].tolist(); r = next(i for i in range(3) if {f[i], f[(i + 1) % 3]} == {a, b}); p, q, o = f[r], f[(r + 1) % 3], f[(r + 2) % 3]; faces += [[p, m, o], [m, q, o]]
        G = np.concatenate([G, add]); H = np.concatenate([H[~busy], np.array(faces)])
        # Turn edges whose two triangles are slimmer than the two they would make.
        for _ in range(3):
            of = {}
            for t, f in enumerate(H.tolist()):
                for a, b in ((f[0], f[1]), (f[1], f[2]), (f[2], f[0])): of.setdefault((min(a, b), max(a, b)), []).append(t)
            have = set(of); done = np.zeros(len(H), bool); turned = 0
            for (a, b), ts in list(of.items()):
                if len(ts) != 2 or done[ts].any(): continue
                f, g = H[ts[0]].tolist(), H[ts[1]].tolist(); c, d = next(i for i in f if i not in (a, b)), next(i for i in g if i not in (a, b))
                if (min(c, d), max(c, d)) in have or np.linalg.norm(G[c] - G[d]) > .98 * np.linalg.norm(G[a] - G[b]): continue
                r = f.index(a); a, b = (a, b) if f[(r + 1) % 3] == b else (b, a); H[ts[0]] = [a, d, c]; H[ts[1]] = [d, b, c]; done[ts] = True; have.add((min(c, d), max(c, d))); turned += 1
            if not turned: break
    free = np.arange(len(G)) >= len(Q); G = fair(G, np.concatenate([H, new[ring]]), free)
    # Picture: what lies as far on the other side of the rim.
    lend = np.flatnonzero(cloth[s.F].all(1)); tree = BVHTree.FromPolygons([tuple(p) for p in P], s.F[lend].tolist()); kd = KDTree(len(X)); [kd.insert(p, i) for i, p in enumerate(X)]; kd.balance(); C = np.zeros((len(H), 3, s.C.shape[2])); c = G[H].mean(1)
    for t in range(len(H)):
        r = np.array(kd.find(c[t])[0]); q = tree.find_nearest(Vector(2 * r - c[t])); k = lend[q[2]]; a, b, d = P[s.F[k]]; e1, e2 = b - a, d - a; g = np.linalg.pinv(np.array([[e1 @ e1, e1 @ e2], [e1 @ e2, e2 @ e2]])); at = np.array(q[0])
        for v in range(3): w = at - (G[H[t, v]] - c[t]); x, y = g @ [e1 @ (w - a), e2 @ (w - a)]; C[t, v, :2] = s.C[k, 0, :2] * (1 - x - y) + s.C[k, 1, :2] * x + s.C[k, 2, :2] * y
    fresh = np.flatnonzero(free); field = np.repeat(np.median(s.V[loop], 0)[None], len(fresh), 0); whole = np.full(len(G), -1); whole[:len(Q)] = ids; whole[fresh] = len(P) + np.arange(len(fresh)); s.add(G[fresh], field, whole[H], C); print('REMENDO', name, len(loop), 'pontos na beira,', len(H), 'triângulos, em', X.mean(0).round(2).tolist(), 'tamanho', np.ptp(X, axis=0).round(3).tolist())
