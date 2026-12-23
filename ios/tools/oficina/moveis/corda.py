"""A rope of three strands, 3 m along +x, with a bound knot at each end. Sixteen joints, 20 cm apart, and no clips: `RopeChain` moves them. `-- PARTS`."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from tecido import *
from peca import keep_moving, worn

LONG, JOINTS, SIDES, RINGS, THICK, LAY = 3.0, 16, 6, 181, .013, .105   # LAY: length of one turn of the strands

if __name__ == '__main__':
    out = wanted()[0]; noise = Noise(4); x = np.linspace(0, LONG, RINGS); c = np.arange(SIDES + 1) * TAU / SIDES; X, A = np.meshgrid(x, c, indexing='ij'); turn = A + TAU * X / LAY
    # Three strands: high and low go round the rope as it was laid.
    strand = np.where(np.arange(SIDES + 1) % 2 == 0, 1.0, .74); end = np.minimum(X, LONG - X); knot = np.exp(-((end - .03) / .014) ** 4); fray = np.exp(-(end / .008) ** 2); rad = THICK * strand * (1 + .06 * noise(np.stack([X * 30, A * 0, A * 0], -1), 1)) * (1 + .75 * knot + .15 * fray)
    out3 = np.stack([A * 0, np.sin(turn), np.cos(turn)], -1); P = (np.stack([X, A * 0, A * 0], -1) + out3 * rad[..., None]).reshape(-1, 3); UV = np.stack([X * 14, A / TAU * .6 + X * 3], -1).reshape(-1, 2); F = quads(SIDES, RINGS - 1); F = F if (face_normals(P, F) * out3.reshape(-1, 3)[F].sum(1)).sum() > 0 else F[:, ::-1]
    shade = (.62 + .5 * (strand - .74) / .26) * (1 + .12 * noise(np.stack([X * 7, A * 0 + 5, A * 0], -1), 1, 2)) * (1 - .22 * knot); m = Mesh(); m.tint(0xb58e58, 1.35); m.add(P, F, UV, shade.reshape(-1, 1), out3.reshape(-1, 3))
    for q, s in ((0, -1), (LONG, 1)):   # the cut ends
        i = np.arange(SIDES) + (0 if s < 0 else (RINGS - 1) * (SIDES + 1)); t = np.stack([i, np.full(SIDES, -1), i + 1], 1) if s < 0 else np.stack([i, i + 1, np.full(SIDES, -1)], 1); R = P[np.append(i, i[-1] + 1)]; f = np.where(t < 0, SIDES + 1, t - i[0]); C = np.concatenate([R, [[q + s * .004, 0, 0]]]); f = f if face_normals(C, f)[:, 0].sum() * s > 0 else f[:, ::-1]
        m.add(C, f, C[:, [1, 2]] * 14, np.full((len(C), 1), .8), np.tile([s * 1.0, 0, 0], (len(C), 1)))
    m.done(); step = LONG / (JOINTS - 1); g = np.clip(m.P[:, 0] / step, 0, JOINTS - 1 - 1e-6); i = g.astype(int); k = smooth(g - i, 0, 1); W = np.zeros((len(m.P), JOINTS)); W[np.arange(len(W)), i] = 1 - k; W[np.arange(len(W)), i + 1] += k
    keep_moving(os.path.join(out, 'corda.pkl'), dict(name='corda', material='jute', like='Feira / saco', joints=np.stack([np.arange(JOINTS) * step, np.zeros(JOINTS), np.zeros(JOINTS)], 1), near=worn(m, W), far=None, clips={})); print('CORDA', len(m.P), 'vertices', len(m.F), 'triangles')
