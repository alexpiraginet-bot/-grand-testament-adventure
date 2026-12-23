"""Numbers on triangle meshes: weld, refine, normals, smoothing, a small solver and pictures as arrays. Only numpy."""
import numpy as np


def weld(P, step=5e-6):
    """Index of the place of each vertex, and the places."""
    _, first, back = np.unique(np.round(P / step).astype(np.int64), axis=0, return_index=True, return_inverse=True); return back.reshape(-1), P[first]


def edges(F): return np.unique(np.sort(np.concatenate([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]]), 1), axis=0)
def cross(P, F): return np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]])
def area(P, F): return np.linalg.norm(cross(P, F), axis=1) / 2


def gather(n, at, v):
    """Sum of `v` for each index."""
    v = np.asarray(v, float)
    if v.ndim == 1: return np.bincount(at, v, n)
    return np.stack([np.bincount(at, v[:, k], n) for k in range(v.shape[1])], 1)


def normals(P, F):
    """Weighted by the angle of each corner."""
    c = cross(P, F); u = c / (np.linalg.norm(c, axis=1, keepdims=True) + 1e-20); out = np.zeros_like(P)
    for k in range(3):
        a, b = P[F[:, (k + 1) % 3]] - P[F[:, k]], P[F[:, (k + 2) % 3]] - P[F[:, k]]; w = np.arccos(np.clip((a * b).sum(1) / (np.linalg.norm(a, axis=1) * np.linalg.norm(b, axis=1) + 1e-20), -1, 1)); out += gather(len(P), F[:, k], u * w[:, None])
    return out / (np.linalg.norm(out, axis=1, keepdims=True) + 1e-20)


class Net:
    """Neighbours of the vertices, for smoothing any field."""
    def __init__(self, F, n): self.e = edges(F); self.n = n; self.d = np.bincount(self.e.reshape(-1), minlength=n).astype(float) + 1e-12
    def mean(self, v):
        a, b = self.e.T; s = gather(self.n, np.concatenate([a, b]), np.concatenate([v[b], v[a]])); return s / (self.d if v.ndim == 1 else self.d[:, None])
    def smooth(self, v, rounds, k=.5, where=None):
        v = np.asarray(v, float); w = k if where is None else k * (where if v.ndim == 1 else where[:, None])
        for _ in range(rounds): v = v + w * (self.mean(v) - v)
        return v
    def taubin(self, P, rounds, where=None):
        for _ in range(rounds): P = self.smooth(P, 1, .5, where); P = self.smooth(P, 1, -.53, where)
        return P


def refine(P, F, C, size, rounds=12):
    """Splits every edge longer than `size` (one number for each vertex, or for all) until none is left. `C` are values at the corners, (triangle, 3, k): they follow
    their own triangle, so seams stay seams. Gives also the triangle of the first mesh that each new one came from."""
    size = np.full(len(P), size, float) if np.isscalar(size) else np.asarray(size, float); origin = np.arange(len(F))
    for _ in range(rounds):
        E = np.sort(np.stack([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]], 1), 2); n = len(P); key = E[..., 0] * n + E[..., 1]; one, first, back = np.unique(key.reshape(-1), return_index=True, return_inverse=True); back = back.reshape(-1, 3); e = E.reshape(-1, 2)[first]
        long = np.linalg.norm(P[e[:, 0]] - P[e[:, 1]], axis=1) > np.minimum(size[e[:, 0]], size[e[:, 1]]) * 1.05
        if not long.any(): break
        # Only the longest edge of each triangle and those near it: the pieces stay round.
        L = np.linalg.norm(P[e[:, 0]] - P[e[:, 1]], axis=1); best = L[back].max(1); want = np.zeros(len(e), bool); hit = (L[back] > .7 * best[:, None]) & long[back]; want[back[hit]] = True; long &= want
        mid = np.full(len(e), -1); mid[long] = n + np.arange(long.sum()); P = np.concatenate([P, (P[e[long, 0]] + P[e[long, 1]]) / 2]); size = np.concatenate([size, (size[e[long, 0]] + size[e[long, 1]]) / 2]); m = mid[back]; k = (m >= 0).sum(1); NF, NC, NO = [F[k == 0]], [C[k == 0]], [origin[k == 0]]
        for r in range(3):   # turned so that the pattern is always the same
            a, b, c = r, (r + 1) % 3, (r + 2) % 3
            def put(s, *tri):
                f, q, mm = F[s], C[s], m[s]; v = {'a': f[:, a], 'b': f[:, b], 'c': f[:, c], 'ab': mm[:, a], 'bc': mm[:, b], 'ca': mm[:, c]}; w = {'a': q[:, a], 'b': q[:, b], 'c': q[:, c], 'ab': (q[:, a] + q[:, b]) / 2, 'bc': (q[:, b] + q[:, c]) / 2, 'ca': (q[:, c] + q[:, a]) / 2}
                for t in tri: NF.append(np.stack([v[x] for x in t], 1)); NC.append(np.stack([w[x] for x in t], 1)); NO.append(origin[s])
            put((k == 1) & (m[:, a] >= 0), ('a', 'ab', 'c'), ('ab', 'b', 'c')); put((k == 2) & (m[:, c] < 0), ('b', 'bc', 'ab'), ('a', 'ab', 'c'), ('ab', 'bc', 'c'))
            if r == 0: put(k == 3, ('a', 'ab', 'ca'), ('ab', 'b', 'bc'), ('ca', 'bc', 'c'), ('ab', 'bc', 'ca'))
        F, C, origin = np.concatenate(NF), np.concatenate(NC), np.concatenate(NO)
    return P, F, C, origin


def manifold(P, F):
    """The same surface with every edge between two triangles at most: where three or more meet, the sheets come apart (their places stay the same). Gives also where each vertex came from."""
    n = len(F); e = np.stack([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]], 1).reshape(-1, 2); c = np.stack([np.arange(n * 3).reshape(n, 3)[:, q] for q in ([0, 1], [1, 2], [2, 0])], 1).reshape(-1, 2); turn = e[:, 0] > e[:, 1]; e[turn], c[turn] = e[turn][:, ::-1], c[turn][:, ::-1]; o = np.lexsort((e[:, 1], e[:, 0])); e, c = e[o], c[o]; first = np.append(True, (e[1:] != e[:-1]).any(1)); many = np.bincount(np.cumsum(first) - 1); at = np.flatnonzero(first)[many == 2]
    a, b = c[at].reshape(-1), c[at + 1].reshape(-1); lab = np.arange(n * 3)
    while True:
        m = np.minimum(lab[a], lab[b]); new = lab.copy(); np.minimum.at(new, a, m); np.minimum.at(new, b, m); new = new[new]
        if (new == lab).all(): break
        lab = new
    u, G = np.unique(lab, return_inverse=True); src = F.reshape(-1)[u]; return P[src], G.reshape(n, 3), src


def solve(apply, b, x, diagonal, rounds=400, tol=1e-5):
    """Conjugate gradients with the diagonal in front."""
    r = b - apply(x); z = r / diagonal; p = z.copy(); s = (r * z).sum(); first = np.sqrt((b * b).sum()) + 1e-30
    for i in range(rounds):
        q = apply(p); a = s / (p * q).sum(); x = x + a * p; r = r - a * q
        if np.sqrt((r * r).sum()) < tol * first: break
        z = r / diagonal; t = (r * z).sum(); p = z + t / s * p; s = t
    return x


# ---- pictures as (height, width, channels), v = 0 at the top as in glTF

def read(path, colour=False):
    import OpenImageIO as oiio
    i = oiio.ImageInput.open(path); s = i.spec(); a = i.read_image(oiio.FLOAT); i.close(); a = np.asarray(a, np.float32).reshape(s.height, s.width, s.nchannels)[..., :3]; return to_linear(a) if colour else a


def to_linear(c): return np.where(c <= .04045, c / 12.92, ((np.maximum(c, 0) + .055) / 1.055) ** 2.4)
def to_srgb(c): c = np.clip(c, 0, 1); return np.where(c <= .0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - .055)


def sample(a, uv, smooth=False):
    """Bilinear, or bicubic (Catmull–Rom) with `smooth`. `uv` as in glTF."""
    h, w = a.shape[:2]; x, y = uv[..., 0] * w - .5, uv[..., 1] * h - .5; i, j = np.floor(x).astype(int), np.floor(y).astype(int); f, g = (x - i)[..., None], (y - j)[..., None]
    if not smooth:
        def at(p, q): return a[np.clip(q, 0, h - 1), np.clip(p, 0, w - 1)]
        return (at(i, j) * (1 - f) + at(i + 1, j) * f) * (1 - g) + (at(i, j + 1) * (1 - f) + at(i + 1, j + 1) * f) * g
    def cubic(t): return [((-.5 * t + 1) * t - .5) * t, (1.5 * t - 2.5) * t * t + 1, ((-1.5 * t + 2) * t + .5) * t, (.5 * t - .5) * t * t]
    cx, cy, out = cubic(f), cubic(g), 0
    for q in range(4):
        for p in range(4): out = out + a[np.clip(j + q - 1, 0, h - 1), np.clip(i + p - 1, 0, w - 1)] * cx[p] * cy[q]
    return out


def step(x, a, b): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
