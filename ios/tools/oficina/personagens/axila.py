"""Cloth behind an armpit that tears when the arm swings. There the share of the arm falls from all to nothing within two or three centimetres, and a run pulls those few triangles to many
times their length. Here the change is spread over as much cloth as it needs: where the clips of the figure stretch or turn over a triangle, the weights flow to their neighbours, again
and again, until the pull is shared. `blender -b --factory-startup -P axila.py -- FILE.glb …` changes only the weights of the files, in place; shape, normals, maps and joints stay."""
import os, struct, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
import figura, malha
from malha import step

REACH = .30   # metres from the shoulder joint, for a person of 1.78 m


def stances(fig):
    out = [fig.standing(next(c for c in fig.clips if 'walk' in c))]
    for key, count in (('run', 8), ('walk', 6), ('haul', 5), ('talk', 3)):
        clip = next((c for c in fig.clips if key in c), None)
        if clip: out += [fig.at(clip, fig.length(clip) * i / count) for i in range(count)]
    return [fig.bones(p) for p in out]


def pull(P, F, e, rest, n0, J, W, poses):
    """For every place the greatest stretch of its edges, and whether a triangle there turns over; then the area that lies turned, mean of the stances."""
    worst, turned, area = np.ones(len(P)), np.zeros(len(P), bool), 0
    for B in poses:
        m = np.einsum('vk,vkij->vij', W, B[J]); Q = np.einsum('vij,vj->vi', m[:, :3, :3], P) + m[:, :3, 3]; s = np.linalg.norm(Q[e[:, 0]] - Q[e[:, 1]], axis=1) / rest; [np.maximum.at(worst, e[:, k], s) for k in (0, 1)]
        g = malha.cross(Q, F); over = (g * np.einsum('fij,fj->fi', m[F].mean(1)[:, :3, :3], n0)).sum(1) < 0; turned[F[over]] = True; area += np.linalg.norm(g[over], axis=1).sum() / 2
    return worst, turned, area / len(poses)


def four(W):
    o = np.argsort(-W, 1, kind='stable')[:, :4]; w = np.take_along_axis(W, o, 1); w[w < .004] = 0; return o, w / w.sum(1, keepdims=True)


def spread(fig, rounds=60, pull_by=(.5, .2)):
    """The new joints and weights of every vertex, with the measures before and after. A light mesh may only bear small steps: both strengths are tried and the better end wins."""
    tries = [walk(fig, rounds, k) for k in pull_by]; return min(tries, key=lambda t: t[3][1] + 60 * t[3][0])


def walk(fig, rounds, k):
    key, first, back = np.unique(np.round(fig.P / np.ptp(fig.P[:, 1]) * 2e5), axis=0, return_index=True, return_inverse=True); back = back.reshape(-1); P, F = fig.P[first], back[fig.F]; F = F[(F[:, 0] != F[:, 1]) & (F[:, 1] != F[:, 2]) & (F[:, 2] != F[:, 0])]; names = [fig.name(j) for j in fig.skin]
    # Figures are stored in their own unit: their height tells it.
    unit = np.ptp(P[:, 1]) / 1.78; full = np.zeros((len(P), len(names))); [np.add.at(full, (np.arange(len(P)), fig.J[first][:, k_]), fig.W[first][:, k_]) for k_ in range(4)]; slot = {n: i for i, n in enumerate(names)}; places = np.linalg.inv(fig.IB)[:, :3, 3]
    far = np.min([np.linalg.norm(P - places[slot[s + 'Arm']], axis=1) for s in ('Left', 'Right')], 0) / unit; loose = full[:, [i for i, n in enumerate(names) if n.startswith(('cloth_', 'hair_', 'face_')) or n in ('Head', 'Neck') or 'Hand' in n]].sum(1); zone = step(-far, -REACH, -.8 * REACH) * step(-loose, -.10, -.02)
    e = malha.edges(F); rest = np.linalg.norm(P[e[:, 0]] - P[e[:, 1]], axis=1) + 1e-6 * unit; n0 = malha.cross(P, F); net = malha.Net(F, len(P)); poses = stances(fig); near = zone > .05; edge = np.median(rest[near[e].all(1)]); turns = int(np.clip(2.5 * (.018 * unit / edge) ** 2, 2, 40)); full0 = full.copy(); best = None
    for i in range(rounds + 1):
        J, W = four(full); worst, turned, area = pull(P, F, e, rest, n0, J, W, poses); mark = float(np.percentile(worst[near], 99)); size = float(area / unit ** 2 * 1e4); score = size + 60 * mark
        if i == 0: before = (mark, size)
        if best is None or score < best[0]: best = (score, J, W, mark, size, i)
        if i == rounds or i - best[5] > 14: break
        need = np.maximum(step(worst, 1.25, 2.0), turned * 1.0) * zone; need = np.maximum(need, net.smooth(need, 3) * zone); full = net.smooth(full, turns, k, need); full /= full.sum(1, keepdims=True)
    _, J, W, mark, size, i = best; moved = np.abs(full0[np.arange(len(P))[:, None], J] - W).max(1) > .01; return J[back], W[back], before, (mark, size), i, int(moved.sum()), moved[back]


def lend(near, fig):
    """A lighter level takes the weights around the shoulders from the mended near one: of the nearest skin or cloth that faces the same way."""
    faces = figura.unit(malha.cross(near.P, near.F)); trees = {}; unit = np.ptp(near.P[:, 1]) / 1.78; names = [near.name(j) for j in near.skin]; assert names == [fig.name(j) for j in fig.skin]; places = np.linalg.inv(near.IB)[:, :3, 3]; full = np.zeros((len(fig.P), len(names))); [np.add.at(full, (np.arange(len(fig.P)), fig.J[:, k]), fig.W[:, k]) for k in range(4)]
    dist = np.min([np.linalg.norm(fig.P - places[names.index(s + 'Arm')], axis=1) for s in ('Left', 'Right')], 0) / unit; blend = step(-dist, -REACH, -.8 * REACH); loose = [i for i, n in enumerate(names) if n.startswith(('cloth_', 'hair_', 'face_')) or n in ('Head', 'Neck') or 'Hand' in n]; blend *= step(-full[:, loose].sum(1), -.10, -.02)
    tree = BVHTree.FromPolygons(near.P.tolist(), near.F.tolist()); source = np.zeros((len(near.P), len(names))); [np.add.at(source, (np.arange(len(near.P)), near.J[:, k]), near.W[:, k]) for k in range(4)]
    for i in np.flatnonzero(blend > .01):
        hits = [h for h in tree.find_nearest_range(Vector(fig.P[i]), .012 * unit) if faces[h[2]] @ fig.N[i] > .3]
        if not hits: continue
        q, _, f, _ = min(hits, key=lambda h: h[3]); a, b, c = near.P[near.F[f]]; v = np.linalg.lstsq(np.stack([b - a, c - a], 1), np.array(q) - a, rcond=None)[0]; w = np.clip([1 - v.sum(), v[0], v[1]], 0, 1); w /= w.sum(); part = w @ source[near.F[f]]
        if part[loose].sum() < .1: full[i] = (1 - blend[i]) * full[i] + blend[i] * part
    fig.J, fig.W = four(full); return fig


def mend(path):
    fig = figura.Figure(path); own = spread(fig); near = path.replace('-medio', '').replace('-longe', ''); J, W, before, after, i, count, moved = own
    if near != path and os.path.exists(near):
        full = figura.Figure(path); old = np.zeros((len(fig.P), len(fig.skin))); [np.add.at(old, (np.arange(len(fig.P)), fig.J[:, k]), fig.W[:, k]) for k in range(4)]; b = spread(lend(figura.Figure(near), full)); print('EMPRESTADO', f'estica {b[2][0]:.2f} -> {b[3][0]:.2f}; pano virado {b[2][1]:.0f} -> {b[3][1]:.0f} cm2')
        if b[3][1] + 60 * b[3][0] < after[1] + 60 * after[0]: J, W, _, after, i, count, _ = b; i += 1; moved = np.abs(old[np.arange(len(J))[:, None], J] - W).max(1) > .01; count = int(moved.sum())
    print('AXILA', os.path.basename(path), 'voltas', i, 'pontos', count, f'estica {before[0]:.2f} -> {after[0]:.2f}; pano virado {before[1]:.0f} -> {after[1]:.0f} cm2')
    if i == 0: return
    raw = bytearray(open(path, 'rb').read()); start = 28 + struct.unpack_from('<I', raw, 12)[0]; at = fig.g['meshes'][0]['primitives'][0]['attributes']
    for name, kind, value in (('JOINTS_0', 5121, J), ('WEIGHTS_0', 5126, W)):
        a = fig.g['accessors'][at[name]]; v = fig.g['bufferViews'][a['bufferView']]; assert a['componentType'] == kind; form, width = ('<u1', 4) if kind == 5121 else ('<f4', 16); assert v.get('byteStride') in (None, width); o = start + v.get('byteOffset', 0) + a.get('byteOffset', 0)
        n = np.frombuffer(raw, form, count=len(J) * 4, offset=o).reshape(-1, 4).copy(); n[moved] = value[moved]; raw[o:o + n.nbytes] = n.astype(form).tobytes()
    open(path, 'wb').write(raw)


if __name__ == '__main__':
    for p in sys.argv[sys.argv.index('--') + 1:]: mend(p)
