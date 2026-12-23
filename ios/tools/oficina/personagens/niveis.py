"""Three meshes of one figure, near, middle and far, each with a picture of its own. More triangles stay on the face, the hands and the hair.
`blender -b --factory-startup -t 10 -P niveis.py -- FOLDER NAME [perto,medio,longe]`"""
import json, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import numpy as np
from mathutils import Vector
import figura, malha
from preparar import BALL
from reduzir import Nearest, charts, fewer, grown, layout, reduce, seen, split

# Triangles, share of face, hair, hands, feet, lids and shins, pieces of the picture, side of the picture, half of the edges of a ball.
LEVELS = dict(perto=(44400, (.15, .27, .115, .055, .05, .012), 70, 4096, 12), medio=(15000, (.13, .27, .10, .055, .0, .012), 46, 2048, 0), longe=(4000, (.09, .20, .09, .055, .0, .02), 26, 1024, 0))
SOURCE = dict(perto='perto', medio='longe', longe='longe')


def ball(center, R, n):
    """The front of an eyeball, denser to the front."""
    rows, cols = n, n * 2; P = [[0, 0, R]]; F = []
    for r in range(1, rows + 1): t = np.radians(104) * (r / rows) ** 1.0; P += [[np.sin(t) * R * np.cos(a), np.sin(t) * R * np.sin(a), np.cos(t) * R] for a in np.arange(cols) * 2 * np.pi / cols]
    for c in range(cols): F.append([0, 1 + c, 1 + (c + 1) % cols])
    for r in range(rows - 1):
        for c in range(cols): a, b = 1 + r * cols + c, 1 + r * cols + (c + 1) % cols; F += [[a, a + cols, b + cols], [a, b + cols, b]]
    return np.array(P) + center, np.array(F)


def level(folder, name, kind, L):
    many, share, count, size, bn = LEVELS[kind]; d = np.load(os.path.join(folder, f'{name}-preparado-{SOURCE[kind]}.npz')); H, HF, W, face, beard, own = (d[k] for k in ('P', 'F', 'W', 'face', 'beard', 'own')); u = L['height'] / 1.78; x, y, z = H.T; eyes = np.array(L['face']['eyes'])
    hand = np.zeros(len(H), bool)
    for s, k in (('Left', 1), ('Right', -1)): w = np.array(L[s]['wrist']); hand |= ((H - w) @ np.array(L[s]['way']) > -.03 * u) & (np.linalg.norm(H - w, axis=1) < .24 * u) & (x * k > .2 * u) & (W[:, 0] > .4)
    near_eye = np.min([np.hypot(x - e[0], y - e[1]) for e in eyes], 0); lids = (near_eye < .0175 * u) & (z > eyes[:, 2].min() - .03 * u)
    part = np.zeros(len(H), int); part[y < L['hem'] + .004 * u] = 4; part[W[:, 1] > .5] = 2; part[(face > .5) & (W[:, 1] < .8)] = 1; part[hand] = 3; part[(own > .5) & (own < 1.5) & (y > .1 * u)] = 6
    if share[4]: part[lids] = 5
    soft = H; t = Nearest(H, HF)
    if kind != 'perto': net = malha.Net(HF, len(H)); soft = net.smooth(H, 4 if kind == 'medio' else 12, .5, np.clip(W[:, 1] - face, 0, 1))
    there = np.bincount(part[HF[:, 0]], minlength=7) / many; aim = np.array([0, *share]); bare = L.get('short') and share[5]
    if bare: aim[4], aim[6] = aim[4] * .8, max(aim[6], .035)   # knees and shins that everybody sees
    aim = np.minimum(aim, there * .97); aim[0] = 1 - aim.sum(); P, F, _ = malha.manifold(soft, HF)   # no part can have more than the source gives it
    # One part after the other gives up its triangles, while a large weight holds the others: every part ends with its share, whatever the sculpture looks like.
    for q in [*np.argsort(-(there - aim))] * 2:
        mine = np.array([part[HF[t.tree.find_nearest(Vector(p))[2]][0]] for p in P[F].mean(1)]); extra = int((mine == q).sum() - aim[q] * many)
        if extra < 20: continue
        held = np.ones(len(P)); free = np.unique(F[mine == q]); held[free] = 0; P, F = reduce(P, F, len(F) - extra, held, 100.0)
    mine = np.array([part[HF[t.tree.find_nearest(Vector(p))[2]][0]] for p in P[F].mean(1)]); have = np.bincount(mine, minlength=7) / len(F); print('NÍVEL', kind, len(P), 'v', len(F), 't', dict(zip(('corpo', 'rosto', 'cabelo', 'mãos', 'pés', 'pálpebras', 'canelas'), (have * len(F)).astype(int).tolist())), 'pedido', (aim * many).astype(int).tolist())
    a = malha.area(P, F); F = F[a > 1e-10]; n0 = malha.normals(P, F); QW, Qf, Qb, Qo = t(P, W, face[:, None], beard[:, None], own[:, None], N=n0); label = QW[F].mean(1).argmax(1); one = (Qf[F, 0].mean(1) > .5) & (label != 1); label[one] = 0; u3 = figura.unit(malha.cross(P, F)); c = P[F].mean(1); open_ = seen(P, F); fixed = np.zeros(len(F), int)
    front = one & (u3[:, 2] > -.10) & (Qo[F, 0].mean(1) < .6); fixed[grown(F, front, np.flatnonzero(front)[np.argmax(c[front, 2])])] = 1; chart = fewer(P, F, charts(P, F, label, count, fixed), fixed, 70 if kind == 'perto' else 30 if kind == 'medio' else 12)
    wrist = np.zeros(len(F), bool)
    for s in ('Left', 'Right'): w = np.array(L[s]['wrist']); wrist |= (label == 0) & (np.linalg.norm(c - w, axis=1) < .24 * u) & (c[:, 1] < w[1] + .04 * u)
    density = np.where(fixed > 0, 3.0, np.where(label == 1, 1.45, np.where(wrist, 1.5, 1.0))); density = density * (.35 + .65 * malha.step(open_, .04, .3)) * np.where((c[:, 1] < .02 * u) & (u3[:, 1] < -.7), .4, 1) * np.where(Qo[F, 0].mean(1) > .5, .35, 1); which = np.zeros(len(F), int)
    if bn:
        for i, b in enumerate(L['balls']):
            BP, BF = ball(np.array(b), BALL * u, bn); chart = np.append(chart, np.full(len(BF), chart.max() + 1)); which = np.append(which, np.full(len(BF), i + 1)); density = np.append(density, np.full(len(BF), 3.6)); F = np.concatenate([F, BF + len(P)]); m = len(BP); P = np.concatenate([P, BP]); QW = np.concatenate([QW, np.tile([1.0, 0, 0, 0, 0, 0], (m, 1))]); Qf, Qb, Qo = np.concatenate([Qf, np.ones((m, 1))]), np.concatenate([Qb, np.zeros((m, 1))]), np.concatenate([Qo, np.full((m, 1), 3.0)])
    U = layout(P, F, chart, density, size); V = split(P, F, U)[0]; print('  vértices', len(V)); np.savez(os.path.join(folder, f'{name}-nivel-{kind}.npz'), P=P, F=F, UV=U, chart=chart, W=QW, face=Qf[:, 0], beard=Qb[:, 0], own=Qo[:, 0], ball=which, size=size); print('NÍVEL', kind, 'pronto', len(V), 'v', len(F), 't')


if __name__ == '__main__':
    sys.stdout.reconfigure(line_buffering=True)
    a = sys.argv[sys.argv.index('--') + 1:]; folder, name = a[:2]; L = json.load(open(os.path.join(folder, f'{name}-marcas.json'))); bpy.ops.wm.read_factory_settings(use_empty=True)
    for k in (a[2].split(',') if len(a) > 2 else LEVELS): level(folder, name, k, L)
