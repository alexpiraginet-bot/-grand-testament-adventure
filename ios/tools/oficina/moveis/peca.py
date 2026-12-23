"""A thing with joints between the scripts: the drawn mesh, its weights, and the clips at 30 frames a second."""
import pickle
import numpy as np


def bytes_of(W, keep=4):
    """At most four joints for each vertex, as bytes that add up to 255."""
    i = np.argsort(-W, axis=1)[:, :keep]; w = np.take_along_axis(W, i, 1); w = w / w.sum(1, keepdims=True) * 255; b = np.floor(w).astype(int); left = 255 - b.sum(1); order = np.argsort(b - w, axis=1)
    for k in range(keep): b[np.arange(len(b)), order[:, k]] += left > k
    assert (b.sum(1) == 255).all() and b.min() >= 0; i[b == 0] = 0; return i.astype(np.uint8), b.astype(np.uint8)


def worn(m, W):
    """A finished `Mesh` of base.py and who moves each vertex."""
    assert len(m.P) == len(W) and np.isfinite(m.N).all(); N = m.N / np.linalg.norm(m.N, axis=1, keepdims=True); i, w = bytes_of(W); return dict(P=m.P, N=N, UV=m.UV, C=np.maximum(m.C, 0), F=m.F, joints=i, weights=w)


def keep_moving(path, thing):
    with open(path, 'wb') as f: pickle.dump(thing, f)


def moving(path):
    with open(path, 'rb') as f: return pickle.load(f)


def posed(thing, clip, frame, part='near'):
    """Places of the vertices as the engine makes them: from bytes, turns and places of the joints. `frame` may lie between two."""
    from esqueleto import turning
    c, m, J = thing['clips'][clip], thing[part], thing['joints']; n = len(c['q']); i = int(np.floor(frame)); k = frame - i
    a, b = (i % n, (i + 1) % n) if c['loop'] else (min(i, n - 1), min(i + 1, n - 1)); qa, qb = c['q'][a], c['q'][b]; qb = qb * np.where((qa * qb).sum(-1, keepdims=True) < 0, -1, 1); q = qa * (1 - k) + qb * k; q = q / np.linalg.norm(q, axis=-1, keepdims=True); R = turning(q); p = c['p'][a] * (1 - k) + c['p'][b] * k
    w = m['weights'] / 255.0; A = np.einsum('vk,vkab->vab', w, R[m['joints']]); t = np.einsum('vk,vka->va', w, (p - np.einsum('jab,jb->ja', R, J))[m['joints']])
    N = np.einsum('vab,vb->va', A, m['N']); return np.einsum('vab,vb->va', A, m['P']) + t, N / (np.linalg.norm(N, axis=1, keepdims=True) + 1e-9)
