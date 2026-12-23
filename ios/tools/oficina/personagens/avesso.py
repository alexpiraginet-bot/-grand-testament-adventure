"""Cloth that turns over when the arm comes down. A body sculpted in an A-pose keeps small pieces of cloth between sleeve and side; with the arm down
they lie the other way round, their normals look into the body and they are drawn black. Here such vertices get the normal that they need while he walks.
`blender -b --factory-startup -P avesso.py -- FILE.glb …` changes only the normals of the files, in place; shape, weights, maps and joints stay."""
import os, struct, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
import figura


TURNED = .4   # mean cosine between the normal and the cloth as it lies while he walks


def stances(fig, count=8):
    walk = next(c for c in fig.clips if 'walk' in c); end = fig.length(walk); return [fig.at(walk, end * i / count) for i in range(count)] + [fig.standing(walk)]


def turned(fig, count=8):
    """New normals, which vertices they are for, and the turned surface in cm2 (mean of the stances) before and after."""
    F, V = fig.F, len(fig.P); key = np.concatenate([np.round(fig.P / np.ptp(fig.P[:, 1]) * 4e4), np.round(fig.N * 4)], 1); group = np.unique(key, axis=0, return_inverse=True)[1].reshape(-1)
    seen, wanted, size, before = np.zeros(V), np.zeros((V, 3)), np.zeros(V), 0; views = []
    for pose in stances(fig, count):
        m = np.einsum('vk,vkij->vij', fig.W, fig.bones(pose)[fig.J]); L = m[:, :3, :3]; P = np.einsum('vij,vj->vi', L, fig.P) + m[:, :3, 3]; g = np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]]) / 2; views.append((L, g))
        s = np.zeros((V, 3)); [np.add.at(s, F[:, k], g) for k in range(3)]; t = np.zeros((V, 3)); np.add.at(t, group, s); s = t[group]; N = figura.unit(np.einsum('vij,vj->vi', L, fig.N))
        seen += (s * N).sum(1); size += np.linalg.norm(s, axis=1); wanted += np.linalg.solve(L + np.eye(3) * 1e-9, s[..., None])[..., 0]
    change = (seen < TURNED * size) & (np.linalg.norm(wanted, axis=1) > 1e-12); N = np.where(change[:, None], figura.unit(wanted), fig.N)

    def area(N): return np.mean([(np.linalg.norm(g, axis=1) * (np.einsum('fkij,fkj,fi->fk', L[F], N[F], g) < 0).all(1)).sum() * 1e4 for L, g in views])
    return N, change, area(fig.N), area(N)


def mend(path):
    fig = figura.Figure(path); N, change, before, after = turned(fig)
    if after >= before: print('AVESSO', os.path.basename(path), 'fica como está'); return
    raw = bytearray(open(path, 'rb').read()); start = 28 + struct.unpack_from('<I', raw, 12)[0]
    a = fig.g['accessors'][fig.g['meshes'][0]['primitives'][0]['attributes']['NORMAL']]; v = fig.g['bufferViews'][a['bufferView']]; assert a['componentType'] == 5126 and v.get('byteStride') in (None, 12); o = start + v.get('byteOffset', 0) + a.get('byteOffset', 0)
    n = np.frombuffer(raw, '<f4', count=len(N) * 3, offset=o).reshape(-1, 3).copy(); n[change] = N[change]; raw[o:o + n.nbytes] = n.astype('<f4').tobytes(); open(path, 'wb').write(raw)
    print('AVESSO', os.path.basename(path), 'vertices', int(change.sum()), f'pano virado ao andar {before:.0f} -> {after:.0f} cm2')


if __name__ == '__main__':
    for p in sys.argv[sys.argv.index('--') + 1:]: mend(p)
