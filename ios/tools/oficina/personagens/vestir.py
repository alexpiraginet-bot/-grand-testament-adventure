"""What each place of the sculpture is made of, which way its fibres run, and the relief that the picture shows but the delivered mesh never had: locks of hair, beard, brows.
`blender -b --factory-startup -t 10 -P vestir.py -- FIGURE FOLDER`"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
import elenco, figura, malha, rosto
from malha import gather, step

KINDS = ('skin', 'hair', 'tunic', 'mantle', 'rope', 'leather')


def corner_mean(n, F, v):
    """One value for each vertex from the values at the corners."""
    return gather(n, F.reshape(-1), v.reshape(-1, v.shape[-1])) / np.maximum(np.bincount(F.reshape(-1), minlength=n), 1)[:, None]


def materials(e, P, N, colour, net):
    """Share of each material at each vertex. A material looks like the places where its colour was taken."""
    c = np.log(np.maximum(net.smooth(colour, 3), 1e-4)); lum = c @ [.3, .6, .1]; f = np.stack([(c[:, 0] - c[:, 1]) * 2.4, (c[:, 1] - c[:, 2]) * 1.6, lum * .8], 1); far = []
    for k in KINDS:
        best = np.full(len(P), 9.)
        for x, y, side in e.seeds.get(k, []):
            s = (1 if side == 'f' else -1) * e.front; near = np.flatnonzero((np.hypot(P[:, 0] - x, P[:, 1] - y) < .012) & (N[:, 2] * s > .1))
            if not len(near): print('  no place for', k, x, y, side); continue
            top = (P[near, 2] * s).max(); near = near[P[near, 2] * s > top - .02]; best = np.minimum(best, np.linalg.norm(f - np.median(f[near], 0), axis=1))
        allowed = e.where.get(k); far.append(best + (0 if allowed is None else np.where(allowed(*P.T), 0, 9)))
    far = np.stack(far, 1); w = np.exp(-(far - far.min(1, keepdims=True)) * 9); w /= w.sum(1, keepdims=True); w = net.smooth(w, 4)
    w = w ** 3; w /= w.sum(1, keepdims=True); both = w[:, 2] + w[:, 3]; edge = net.smooth(w[:, 3] / np.maximum(both, 1e-3), 14, .5, step(both, .5, .9)); w[:, 2], w[:, 3] = both * (1 - edge), both * edge; return w


def along(P, F, value, net, rounds, prefer):
    """The way in which `value` changes least, on the surface: how hair or thread runs. `prefer` is a field that decides where nothing is seen, and the sign."""
    n = len(P); c = malha.cross(P, F); a2 = (c * c).sum(1) + 1e-20; g = 0
    for k in range(3): g = g + value[F[:, k]][:, None] * np.cross(c, P[F[:, (k + 2) % 3]] - P[F[:, (k + 1) % 3]])
    g = g / a2[:, None]; T = np.stack([g[:, i] * g[:, j] for i in range(3) for j in range(i, 3)], 1) * np.sqrt(a2)[:, None]; t = gather(n, F.reshape(-1), np.repeat(T, 3, 0)); t = net.smooth(t, rounds); N = malha.normals(P, F)
    M = np.zeros((n, 3, 3)); k = 0
    for i in range(3):
        for j in range(i, 3): M[:, i, j] = M[:, j, i] = t[:, k]; k += 1
    size = np.trace(M, axis1=1, axis2=2)[:, None, None] + 1e-20; M = M / size + 4 * N[:, :, None] * N[:, None, :]; p = figura.unit(prefer - N * (prefer * N).sum(1, keepdims=True)); M = M - .22 * p[:, :, None] * p[:, None, :]
    w, v = np.linalg.eigh(M); d = v[:, :, 0]; d = d * np.where((d * p).sum(1, keepdims=True) < 0, -1, 1)
    for _ in range(3): d = net.smooth(d, 2); d = figura.unit(d - N * (d * N).sum(1, keepdims=True))
    return d


def mend(P, F, net, where, rounds=6):
    """Relaxes the places where the surface folds over itself, until none is left."""
    for _ in range(rounds):
        u = figura.unit(malha.cross(P, F)); N = malha.normals(P, F); turn = 1 - (u[:, None] * N[F]).sum(2); worst = np.zeros(len(P)); np.maximum.at(worst, F.reshape(-1), turn.reshape(-1)); bad = step(net.smooth(np.maximum(step(worst, .3, .6), net.mean(step(worst, .3, .6))), 3), .03, .25) * where
        if bad.max() < .05: break
        P = net.smooth(P, 10, .6, bad)
    return P


if __name__ == '__main__':
    who, folder = sys.argv[sys.argv.index('--') + 1:][:2]; e = elenco.CAST[who]; d = np.load(os.path.join(folder, f'{who}-esculpido.npz')); P, F, UV = d['P'], d['F'], d['UV']; origin = d['origin']
    # A finer face: lids and lips are a millimetre thick.
    k = e.traits; fine = (np.abs(P[:, 0] - k['middle']) < .056) & (P[:, 1] > k['chin'] - .004) & (P[:, 1] < k['brow'] + .02) & (P[:, 2] * e.front > e.eyes[2] - .05); P, F, UV, back = malha.refine(P, F, UV, np.where(fine, .00105, 9.)); origin = origin[back]; n = len(P)
    src = figura.Bare(e.source); data, ending = src.picture('colour'); q = os.path.join(folder, f'{who}-colour-source{ending}'); open(q, 'wb').write(data); picture = malha.read(q, True)
    inside = UV * .94 + UV.mean(1, keepdims=True) * .06; colour = corner_mean(n, F, malha.sample(picture, inside)); net = malha.Net(F, n); N = malha.normals(P, F); W = materials(e, P, N, colour, net); hair = W[:, 1]
    # Clean cracks: where neighbours disagree about the front, the surface relaxes.
    u = figura.unit(malha.cross(P, F)); rough = gather(n, F.reshape(-1), np.repeat(1 - (u * figura.unit(N[F].sum(1))).sum(1), 3)) / np.bincount(F.reshape(-1), minlength=n); bad = step(net.smooth(step(rough, .12, .35), 4), .05, .3); P = net.taubin(P, 14, bad); P = net.smooth(P, 6, .5, bad * .6); P = mend(P, F, net, hair, 10)
    # Light hair stands higher than the dark between the locks.
    x, y, z = P.T; face = step(z * e.front, e.eyes[2] - .10, e.eyes[2] - .06) * step(-np.abs(x - e.eyes[0]), -.085, -.065) * step(y, k['chin'] - .035, k['chin'] - .012) * step(-y, -e.eyes[1] - .10, -e.eyes[1] - .085)
    lum = np.log(np.maximum(colour @ [.3, .6, .1], 1e-4)); s1, s2, s3 = net.smooth(lum, 2), net.smooth(lum, 14), net.smooth(lum, 120); down = np.stack([x * .15, -np.ones(n), z * 0], 1); down[:, 2] -= .25 * e.front * step(y, e.eyes[1] + .06, e.eyes[1] + .1)
    flow = along(P, F, s1, net, 10, down); beard = step(net.smooth(-(lum - lum[(W[:, 0] > .8) & (face > .8)].mean()), 2), .35, .9) * face
    lock = hair * (1 - face * .7); h = lock * (np.clip(s2 - s3, -.5, .5) * .0075 + np.clip(s1 - s2, -.4, .4) * .0042) + face * (1 - lock) * np.clip(s1 - s2, -.4, .4) * -.0002
    N = malha.normals(P, F); P = P + N * h[:, None]; P = net.taubin(P, 1, lock); P = mend(P, F, net, np.maximum(hair, face)); P = rosto.shape(P, F, face * (1 - step(hair, .5, .9)), k, e.front); P = mend(P, F, net, np.maximum(hair, step(np.abs(P[:, 0] - k['middle']), .03, .038) * face), 4)
    # The colour of each cloth, without its noise and without what bled over from the next one.
    tones = []
    for i in (2, 3):
        w = step(net.smooth(W[:, i], 16), .90, .995) + 1e-6; v = np.log(np.maximum(colour, 1e-4))
        for q in (6, 40): v = net.smooth(v * w[:, None], q) / np.maximum(net.smooth(w, q), 1e-9)[:, None]; w = np.maximum(w, 1e-5 + step(net.smooth(w, q), 0, .2))
        tones.append(np.exp(v))
    print('PARTES', dict(zip(KINDS, (W * gather(n, F.reshape(-1), np.repeat(malha.area(P, F) / 3, 3))[:, None]).sum(0).round(3))), 'altura mm', (h.min() * 1000).round(2), (h.max() * 1000).round(2))
    np.savez(os.path.join(folder, f'{who}-vestido.npz'), P=P, F=F, UV=UV, origin=origin, W=W, flow=flow, colour=colour, face=face, beard=beard, tunic=tones[0], mantle=tones[1])
