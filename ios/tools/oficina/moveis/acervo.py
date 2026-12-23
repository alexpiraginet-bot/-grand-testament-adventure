"""The static pieces of the workshop (`ios/Dados/oficina/pecas.bin`), read back: what moves here begins as the same thing that stands still there."""
import json, os
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__)); DATA = os.path.join(HERE, '..', '..', '..', 'Dados', 'oficina')


def piece(name):
    """P, N, UV, C (linear), F."""
    book = json.load(open(os.path.join(DATA, 'pecas.json'), encoding='utf-8')); raw = open(os.path.join(DATA, 'pecas.bin'), 'rb').read(); r = next(q for q in book['pecas'] if q['name'] == name); n, at = r['vertices'], r['offset']
    def take(kind, count, wide):
        nonlocal at
        a = np.frombuffer(raw, kind, count * wide, at).reshape(count, wide); at += (a.nbytes + 3) // 4 * 4; return a
    P = take('<u2', n, 3) / 65535 * r['size'] + r['low']; o = take('<i2', n, 2) / 32767; uv = take('<u2', n, 2) / 65535 * r['uv'][2:] + r['uv'][:2]; c = (take('u1', n, 3) / 255) ** 2 * r['bright']; F = take('<u2', r['triangles'], 3).astype(int)
    N = np.stack([o[:, 0], o[:, 1], 1 - np.abs(o).sum(1)], 1); k = np.maximum(-N[:, 2], 0)[:, None]; N[:, :2] += np.where(N[:, :2] >= 0, -k, k); return P, N / np.linalg.norm(N, axis=1, keepdims=True), uv, c, F


def through(UV, uv, F, A, near=24):
    """What `A` (one row for each vertex) is at the places `uv` of the cloth."""
    T = UV[F]; a, b, c = T[:, 0], T[:, 1], T[:, 2]; mid = T.mean(1); out = np.zeros((len(uv), A.shape[1]))
    for i, p in enumerate(uv):
        t = np.argsort(((mid - p) ** 2).sum(1))[:near]; M = np.stack([b[t] - a[t], c[t] - a[t]], -1); d = np.linalg.det(M); d = np.where(np.abs(d) < 1e-9, 1e-9, d); q = p - a[t]
        v = (q[:, 0] * M[:, 1, 1] - q[:, 1] * M[:, 0, 1]) / d; w = (M[:, 0, 0] * q[:, 1] - M[:, 1, 0] * q[:, 0]) / d; k = np.stack([1 - v - w, v, w], 1); j = np.minimum(k, 0).sum(1).argmax(); k = np.clip(k[j], 0, 1); out[i] = (k / k.sum()) @ A[F[t[j]]]
    return out
