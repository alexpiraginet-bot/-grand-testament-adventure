"""The full sculpture of a figure. The delivered mesh has few triangles, but its normal map was made from a much finer one: here every triangle is split and the
surface moves until its slopes are the ones of that map, while the delivered vertices keep their place (after Nehab et al. 2005).
`blender -b --factory-startup -t 10 -P esculpir.py -- FIGURE FOLDER`"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import numpy as np
import elenco, figura, malha
from malha import gather, step


def tangents(P, N, UV, F):
    """MikkTSpace of Blender at each corner: (triangle, 3, tangent and sign)."""
    m = bpy.data.meshes.new('t'); m.from_pydata(P.tolist(), [], F.tolist()); l = m.uv_layers.new(name='uv'); q = UV[F.reshape(-1)].copy(); q[:, 1] = 1 - q[:, 1]; l.data.foreach_set('uv', q.reshape(-1))
    m.normals_split_custom_set(N[F.reshape(-1)].tolist()); m.calc_tangents(uvmap='uv'); t, s = np.zeros(len(m.loops) * 3), np.zeros(len(m.loops)); m.loops.foreach_get('tangent', t); m.loops.foreach_get('bitangent_sign', s); bpy.data.meshes.remove(m)
    return np.concatenate([t.reshape(-1, 3, 3), s.reshape(-1, 3, 1)], 2)


def seen_normals(corner, picture, strength=1.0):
    """Normal of the fine mesh in the middle of each triangle: the mean of some places inside it, so that no seam is crossed. Corners hold normal, tangent, sign, uv."""
    total = 0
    for a, b in ((1 / 3, 1 / 3), (.6, .2), (.2, .6), (.2, .2), (.45, .45), (.1, .45), (.45, .1)):
        q = corner[:, 0] * a + corner[:, 1] * b + corner[:, 2] * (1 - a - b); n, t, s, uv = q[:, :3], q[:, 3:6], np.sign(q[:, 6:7]), q[:, 7:9]; c = malha.sample(picture, uv) * 2 - 1; b_ = s * np.cross(n, t)
        total = total + figura.unit(c[:, :1] * strength * t + c[:, 1:2] * strength * b_ + np.maximum(c[:, 2:3], .15) * n)
    return figura.unit(total)


def settle(N, F, n, rounds, keep):
    """Slopes of neighbours agree where they were already near each other; creases stay."""
    for _ in range(rounds):
        at = figura.unit(gather(n, F.reshape(-1), np.repeat(N, 3, 0))); m = figura.unit(at[F].sum(1)); k = keep * step((m * N).sum(1), .55, .95)[:, None]; N = figura.unit(N * (1 - k) + m * k)
    return N


def sculpt(P, F, N, first, reach, rounds=260):
    """Turns each triangle towards `N` and finds the surface whose edges are nearest to the turned ones. `first` marks the delivered vertices; `reach` is the length in
    metres over which the slopes are believed."""
    n = len(P); have = figura.unit(malha.cross(P, F)); a = malha.area(P, F); q = figura.between(have, N); turn = (have * N).sum(1)
    q = figura.slerp(np.array([[0, 0, 0, 1.]]), q, step(turn, -.6, .1)[:, None])   # a slope that looks away is not believed
    mass = gather(n, F.reshape(-1), np.repeat(a / 3, 3)); hold = mass / reach ** 2 * (1 + 2 * first); I, J, G, w = [], [], [], []
    for k in range(3):
        i, j, l = F[:, k], F[:, (k + 1) % 3], F[:, (k + 2) % 3]; u, v = P[i] - P[l], P[j] - P[l]; c = np.clip(.5 * (u * v).sum(1) / (2 * a + 1e-12), .08, 2.5); I.append(i); J.append(j); w.append(c); G.append(figura.qturn(q, P[i] - P[j]))
    i, j, w, G = np.concatenate(I), np.concatenate(J), np.concatenate(w)[:, None], np.concatenate(G); D = gather(n, i, w) + gather(n, j, w) + hold[:, None]
    def apply(x): e = w * (x[i] - x[j]); return gather(n, i, e) - gather(n, j, e) + hold[:, None] * x
    return malha.solve(apply, gather(n, i, w * G) - gather(n, j, w * G) + hold[:, None] * P, P, D, rounds)


if __name__ == '__main__':
    who, folder = sys.argv[sys.argv.index('--') + 1:][:2]; e = elenco.CAST[who]; fig, src = figura.Figure(e.game), figura.Bare(e.source)
    M = fig.world(fig.rest())[fig.skin[0]] @ fig.IB[0]; P0, UV0, F0 = (M[:3, :3] @ fig.P.T).T + M[:3, 3], fig.UV, fig.F; N0 = figura.unit(fig.N @ M[:3, :3].T); assert np.abs(np.sort(src.UV, 0) - np.sort(UV0, 0)).max() < 1e-3, 'the source has another layout'   # only its pictures are used
    at, W = malha.weld(P0); C = np.concatenate([N0[F0], tangents(P0, N0, UV0, F0), UV0[F0]], 2)
    head = step(W[:, 1], e.neck - .03, e.neck + .02); face = head * step(W[:, 2] * e.front, e.eyes[2] - .085, e.eyes[2] - .045) * step(-np.abs(W[:, 0] - e.eyes[0]), -.09, -.07)
    size = .0090 + (.0042 - .0090) * head + (.0017 - .0042) * face; P, F, C, origin = malha.refine(W, at[F0], C, size); print('FINO', len(P), 'v', len(F), 't')
    data, ending = src.picture('normal'); p = os.path.join(folder, f'{who}-normal-source{ending}'); open(p, 'wb').write(data); picture = malha.read(p); N = seen_normals(C, picture)
    first = np.zeros(len(P)); first[:len(W)] = 1; reach = np.full(len(P), .02); N = settle(N, F, len(P), 1, .4); Q = P
    for k in range(4):
        # The places of the first mesh keep holding; only the slopes come from where the surface is now.
        Q = sculpt(Q, F, N, first, reach) if k == 0 else Q + (sculpt(Q, F, N, first, reach * 1.5) - Q)
    print('MOVEU mm', np.percentile(np.linalg.norm(Q - P, axis=1) * 1000, [50, 90, 99, 100]).round(2)); np.savez(os.path.join(folder, f'{who}-esculpido.npz'), P=Q, F=F, UV=C[..., 7:9], origin=origin, flat=P)
