"""From a simulated surface to a skeleton: joints that turn and move, and at most four of them for each vertex, chosen so that the skinned
rest shape comes as close as possible to every simulated frame (smooth skinning decomposition: Le and Deng, 2012). Only numpy.

X: frames × vertices × 3. A joint is a rotation and a translation of the rest shape in each frame; `stored` turns them into places of the joints."""
import itertools
import numpy as np


def neighbours(F, n):
    """Edges, and how many each vertex has."""
    e = np.unique(np.sort(np.concatenate([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]]), axis=1), axis=0); return e, np.bincount(e.reshape(-1), minlength=n)


def spread(a, F, n):
    """The mean of the vertices around each one."""
    e, d = neighbours(F, n); s = np.zeros_like(a); np.add.at(s, e[:, 0], a[e[:, 1]]); np.add.at(s, e[:, 1], a[e[:, 0]]); return s / np.maximum(d, 1).reshape(-1, *[1] * (a.ndim - 1))


def first_weights(rest, places, reach=1.0, keep=4):
    d = np.linalg.norm(rest[:, None] - places[None], axis=2); order = np.argsort(d, axis=1); near = np.take_along_axis(d, order[:, keep:keep + 1], 1); w = np.maximum(0, 1 - d / (near * reach + 1e-9)) ** 2
    return w / w.sum(1, keepdims=True)


def skin(rest, W, R, t):
    """frames × vertices × 3."""
    out = np.zeros((len(R), len(rest), 3), np.float32)
    for j in range(W.shape[1]):
        v = np.nonzero(W[:, j] > 0)[0]
        if len(v): out[:, v] += (W[v, j][None, :, None] * (np.einsum('tab,vb->tva', R[:, j], rest[v]) + t[:, j, None])).astype(np.float32)
    return out


def rotations(M):
    """The rotation R with the largest trace of R·M."""
    U, _, V = np.linalg.svd(M); d = np.sign(np.linalg.det(np.swapaxes(V, -1, -2) @ np.swapaxes(U, -1, -2))); D = np.zeros_like(M); D[..., 0, 0] = D[..., 1, 1] = 1; D[..., 2, 2] = d
    return np.swapaxes(V, -1, -2) @ D @ np.swapaxes(U, -1, -2)


def move(X, rest, W, R, t, mass, calm=0.0, still=(), breaks=(), sweeps=1):
    """The best place of each joint in each frame with these weights, one joint after the other. `calm` holds them near the frames beside."""
    Y = skin(rest, W, R, t).astype(float); T = len(X); before = np.maximum(np.arange(T) - 1, 0); after = np.minimum(np.arange(T) + 1, T - 1)
    for b in breaks: before[b] = b; after[b - 1] = b - 1
    for _ in range(sweeps):
        for j in range(W.shape[1]):
            if j in still: continue
            v = np.nonzero(W[:, j] > 1e-6)[0]
            if len(v) < 3: continue
            w, m, p = W[v, j], mass[v], rest[v]; own = w[None, :, None] * (np.einsum('tab,vb->tva', R[:, j], p) + t[:, j, None]); q = X[:, v] - (Y[:, v] - own)
            k = m * w * w; s = k.sum(); c = (k[:, None] * p).sum(0) / s; g = np.einsum('v,tva->ta', m * w, q) / s; P = p - c; Q = q - w[None, :, None] * g[:, None]
            M = np.einsum('v,va,tvb->tab', m * w, P, Q)
            if calm:
                size = calm * (k[:, None] * P * P).sum(); M = M + size * np.swapaxes(R[before, j] + R[after, j], 1, 2) / 2
            R[:, j] = rotations(M); t[:, j] = g - np.einsum('tab,b->ta', R[:, j], c); Y[:, v] = Y[:, v] - own + w[None, :, None] * (np.einsum('tab,vb->tva', R[:, j], p) + t[:, j, None])
    return R, t


def weigh(X, rest, places, W, R, t, F, soft=0.0, wide=8, keep=4, locked=None, floor=.02):
    """The best weights of each vertex for these joints: every choice of up to `keep` among the `wide` nearest is tried. `soft` pulls them to the ones around."""
    V, J = W.shape; T = len(X); d = np.linalg.norm(rest[:, None] - places[None], axis=2) - 10 * (W > 0) * 0; near = np.argsort(d, axis=1)[:, :wide]; A = np.zeros((V, wide, wide)); b = np.zeros((V, wide)); step = 64
    for i in range(0, V, step):
        v = np.arange(i, min(V, i + step)); n = near[v]; B = np.einsum('tvcab,vb->tvca', R[:, n], rest[v]) + t[:, n] - X[:, v, None]; A[v] = np.einsum('tvca,tvda->vcd', B, B) / T
    # B holds the distance of each joint's own answer to the truth, so with weights that add up to one the error is w·A·w.
    pull = np.take_along_axis(spread(W, F, V), near, 1); scale = soft * (np.einsum('vcc->v', A) / wide + 1e-6); A = A + scale[:, None, None] * np.eye(wide) + 1e-9 * np.eye(wide); b = scale[:, None] * pull
    best, found = np.full(V, np.inf), np.zeros((V, wide))
    for k in range(1, keep + 1):
        for c in map(list, itertools.combinations(range(wide), k)):
            K = np.zeros((V, k + 1, k + 1)); K[:, :k, :k] = A[:, c][:, :, c]; K[:, k, :k] = K[:, :k, k] = 1; y = np.zeros((V, k + 1)); y[:, :k] = b[:, c]; y[:, k] = 1
            w = np.linalg.solve(K, y[..., None])[..., 0][:, :k]; e = np.einsum('va,vab,vb->v', w, A[:, c][:, :, c], w) - 2 * (w * b[:, c]).sum(1); good = (w >= floor).all(1) & (e < best); best[good] = e[good]; f = np.zeros((V, wide)); f[:, c] = w; found[good] = f[good]
    N = np.zeros((V, J)); np.put_along_axis(N, near, found, 1)
    if locked is not None: N[locked >= 0] = 0; N[locked >= 0, locked[locked >= 0]] = 1
    return N


def errors(X, rest, W, R, t): return np.linalg.norm(skin(rest, W, R, t) - X, axis=2)


def solve(X, rest, F, places, rounds=10, soft=.05, calm=.02, mass=None, still=(), locked=None, breaks=(), wide=8, reach=1.0, say=''):
    """Weights, turns and shifts. `still`: joints that never move. `locked`: the joint that alone holds a vertex, or −1. `breaks`: first frames of parts that do not follow the one before."""
    X = np.asarray(X, float); J, V, T = len(places), len(rest), len(X); mass = np.ones(V) if mass is None else mass; W = first_weights(rest, places, reach); places = places.copy()
    if locked is not None: W[locked >= 0] = 0; W[locked >= 0, locked[locked >= 0]] = 1
    R = np.tile(np.eye(3), (T, J, 1, 1)); t = np.zeros((T, J, 3))
    # Each joint begins with the best rigid motion of its own surroundings.
    for j in range(J):
        if j in still: continue
        w = W[:, j] * mass; c = (w[:, None] * rest).sum(0) / w.sum(); g = np.einsum('v,tva->ta', w, X) / w.sum(); R[:, j] = rotations(np.einsum('v,va,tvb->tab', w, rest - c, X - g[:, None])); t[:, j] = g - np.einsum('tab,b->ta', R[:, j], c)
    for i in range(rounds):
        R, t = move(X, rest, W, R, t, mass, calm, still, breaks, 2); e = errors(X, rest, W, R, t)
        if say and (i % 3 == 0 or i == rounds - 1): print(f'  {say} {i}: mean {1000 * e.mean():.1f} mm, 95% {1000 * np.quantile(e, .95):.1f} mm', flush=True)
        if i < rounds - 1:
            W = weigh(X, rest, places, W, R, t, F, soft, wide, locked=locked)
            for j in range(J):
                if j not in still and W[:, j].sum() > .5: places[j] = (W[:, j:j + 1] ** 2 * rest).sum(0) / (W[:, j] ** 2).sum()
    return W, R, t, places


def stored(R, t, places):
    """Quaternions (x y z w, without jumps) and places of the joints."""
    m = R; w = np.sqrt(np.maximum(0, 1 + m[..., 0, 0] + m[..., 1, 1] + m[..., 2, 2])) / 2; x = np.sqrt(np.maximum(0, 1 + m[..., 0, 0] - m[..., 1, 1] - m[..., 2, 2])) / 2; y = np.sqrt(np.maximum(0, 1 - m[..., 0, 0] + m[..., 1, 1] - m[..., 2, 2])) / 2; z = np.sqrt(np.maximum(0, 1 - m[..., 0, 0] - m[..., 1, 1] + m[..., 2, 2])) / 2
    # The largest part gives the signs of the others.
    q = np.stack([x, y, z, w], -1); k = q.argmax(-1); s = [m[..., 2, 1] - m[..., 1, 2], m[..., 0, 2] - m[..., 2, 0], m[..., 1, 0] - m[..., 0, 1]]; p = [m[..., 1, 0] + m[..., 0, 1], m[..., 0, 2] + m[..., 2, 0], m[..., 2, 1] + m[..., 1, 2]]; sign = np.ones(q.shape)
    for c, v in ((3, (s[0], s[1], s[2], None)), (0, (None, p[0], p[1], s[0])), (1, (p[0], None, p[2], s[1])), (2, (p[1], p[2], None, s[2]))):
        for i, u in enumerate(v):
            if u is not None: sign[..., i] = np.where(k == c, np.where(u < 0, -1, 1), sign[..., i])
    q = q * sign; q /= np.linalg.norm(q, axis=-1, keepdims=True)
    for f in range(1, len(q)): q[f] *= np.where((q[f] * q[f - 1]).sum(-1, keepdims=True) < 0, -1, 1)
    return q, np.einsum('tjab,jb->tja', R, places) + t


def turning(q):
    x, y, z, w = np.moveaxis(q, -1, 0); return np.stack([1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w), 2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w), 2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)], -1).reshape(*x.shape, 3, 3)
