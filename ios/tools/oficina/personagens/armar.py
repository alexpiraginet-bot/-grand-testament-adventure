"""Puts the new surface on the old skeleton with its new joints, makes the clips and writes the GLB.
`blender -b --factory-startup -t 10 -P armar.py -- FIGURE FOLDER OUT.glb [perto|longe] [size of the pictures] [clips]`"""
import json, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
import andar, avesso, elenco, figura, malha, manto, montar, ossos, pano
from reduzir import Nearest, split


class Near(Nearest):
    """Values of one surface at the places of another, with smoothing on the second."""
    def __init__(self, P, F, net=None): super().__init__(P, F); self.net = net


SEWN = .015   # the hem is folded and sewn: the grid ends where that stiff fold begins


def outer(L, Q):
    """Only what is seen of the skirt: the old meshes have a lid that closes it from below, whose places made the ring above the hem 11 cm too narrow, and the hem stood out like a bell."""
    a, r = manto.around(Q, manto.middle(L)); q = np.round((a % (2 * np.pi)) / (2 * np.pi) * 40).astype(int) % 40; keep = np.ones(len(Q), bool)
    for b in range(40):
        i = np.flatnonzero(np.minimum((q - b) % 40, (b - q) % 40) <= 1); mine = i[q[i] == b]
        for k in mine: near = r[i[np.abs(Q[i, 1] - Q[k, 1]) < .03]]; keep[k] = r[k] > .78 * np.percentile(near, 85)
    return Q[keep]


def robe(e, P, W):
    """The skirt of the figure as a grid: around the middle of its own outline, from the rope to the hem."""
    rows, mid, _ = ossos.skirt(P, W[:, 2:5].sum(1), e); L = dict(height=1.78, belt=e.belt - .03, hem=e.hem + SEWN, ends={}, axis=np.column_stack([rows, mid])[::-1].tolist()); on = (W[:, 2:5].sum(1) > .5) & (np.abs(P[:, 0]) < e.wrist * .86) & (P[:, 1] < e.belt + .02) & (P[:, 1] > e.hem - .06); return pano.skirt(L, outer(L, P[on]))


def with_the_leg(full, P, J, W):
    """Skin well below the hip goes with its thigh. The old weights left up to half of it to the pelvis just above the hem: at a stride it stayed behind and looked through the skirt."""
    w = full.world(full.rest()); name = [full.nodes[i]["name"] for i in full.skin]; hips = next(i for i, n in enumerate(name) if n.endswith("Hips")); legs = {s: next(i for i, n in enumerate(name) if n.endswith(s + "UpLeg")) for s in ("Left", "Right")}; top = w[full.find("LeftUpLeg")][1, 3]; side = np.sign(w[full.find("LeftUpLeg")][0, 3]); J, W = J.copy(), W.copy()
    cloth = (W * np.array([n.startswith(("cloth_", "hair_")) for n in name])[J]).sum(1); share = malha.step(-P[:, 1], .10 - top, .22 - top) * malha.step(-cloth, -.5, -.2); n = 0
    for v in np.flatnonzero(share > 0):
        for k in np.flatnonzero((J[v] == hips) & (W[v] > 0)):
            give = W[v, k] * share[v]; n += give > .05; mine = [q for q in range(J.shape[1]) if J[v, q] in legs.values() and W[v, q] > 0]
            if mine: W[v, max(mine, key=lambda q: W[v, q])] += give; W[v, k] -= give
            else:
                leg = legs["Left" if P[v, 0] * side > 0 else "Right"]; free = np.flatnonzero(W[v] <= 0)
                if len(free): J[v, free[0]] = leg; W[v, free[0]] = give; W[v, k] -= give
                elif share[v] > .5: J[v, k] = leg
    print("PERNA", int(n), "pontos soltos da bacia"); return J, W


def drawn_in(full, P, J, W, hem):
    """The skin of the thighs under a short tunic, a finger nearer to the bone: it is not seen, and at a run it does not look through the hem. Nor is it thicker than the leg that the cloth knows."""
    w = full.world(full.rest()); name = [full.nodes[i]["name"] for i in full.skin]; Q = P.copy()
    for s in ("Left", "Right"):
        a, b = (w[full.find(s + n)][:3, 3] for n in ("UpLeg", "Leg")); d = b - a; k = (W * np.array([n.endswith(s + "UpLeg") for n in name])[J]).sum(1); k *= malha.step(P[:, 1], hem - .045, hem + .004); along = np.clip((P - a) @ d / (d @ d), 0, 1); out = P - a - along[:, None] * d; far = np.linalg.norm(out, axis=1); size = np.linalg.norm(d) / .40; leg = (.086 - .018 * along) * size - .002   # the leg on which the cloth lies, in pano.py and in ClothSheet.swift
        Q -= out / (far[:, None] + 1e-9) * np.clip(np.maximum(np.minimum(.016, .2 * far), far - leg), 0, .034)[:, None] * k[:, None]
    print("COXA", int((np.linalg.norm(Q - P, axis=1) > .004).sum()), "pontos para dentro"); return Q


def scale_of(fig): w = fig.world(fig.rest()); return w[fig.skin[0]] @ fig.IB[0]


if __name__ == '__main__':
    a = sys.argv[sys.argv.index('--') + 1:]; who, folder, out = a[:3]; kind = a[3] if len(a) > 3 else 'perto'; size = a[4] if len(a) > 4 else '2048'; wanted = a[5].split(',') if len(a) > 5 else None; e = elenco.CAST[who]; fig = figura.Figure(e.game); g = np.load(os.path.join(folder, f'{who}-{kind}.npz')); f = e.front
    space = scale_of(fig); P, F = g['P'], g['F']; N = malha.normals(P, F); old = (space[:3, :3] @ fig.P.T).T + space[:3, 3]; back, places = malha.weld(old, 1e-5); OF = back[fig.F]; first = np.zeros(len(places), int); first[back] = np.arange(len(back)); net = malha.Net(F, len(P))
    near = Near(places, OF, net); print('TAMANHO', np.cbrt(np.linalg.det(space[:3, :3])).round(5), 'diferença mm', (np.abs(places.min(0) - P.min(0)).max() * 1000).round(1))
    near.own = Nearest(P, F)
    d = np.load(os.path.join(folder, f'{who}-perto.npz')); sheets = [robe(e, d['P'], d['W'])]
    tree, J, W = ossos.build(e, fig, P, N, g['W'], g['face'], places, OF, fig.J[first], fig.W[first], near, sheets); full = figura.grown(fig, tree.extra); print('OSSOS', len(full.skin), 'influências', (W > 0).sum(1).mean().round(2)); cache = os.path.join(folder, f'{who}-clipes.npz'); J, W = with_the_leg(full, P, J, W) if e.hem > .4 else (J, W); P = drawn_in(full, P, J, W, e.hem)
    import pickle
    if kind == 'longe' and os.path.exists(cache + '.pkl'): clips, lengths = pickle.load(open(cache + '.pkl', 'rb'))
    else:
        times, w = andar.walk(full, e.walk, f) if e.command else andar.kept(full, e.walk); poses = {'walk': (times, w)}; base = andar.stand(full, times, w, f); poses['idle'] = andar.idle(full, base, f) if e.command or not e.idle else andar.kept(full, e.idle, 8); more = dict(run=andar.run, talk=andar.talk, haul=andar.haul)
        for k, m in more.items():
            if wanted is None or k in wanted: poses[k] = m(full, base, f)
        lengths = {k: float(full.length(e.walk)) if k == 'walk' else float(full.length(e.idle)) if k == 'idle' and e.idle and not e.command else float(t[-1] + t[1]) for k, (t, _) in poses.items()}; dress = montar.Dress(full, tree, sheets, {q.name: 'Hips' for q in sheets}, f)
        clips = {k: dress.go(k, t, b, lengths[k], dict(walk=1.25, run=4.2).get(k, 0), 2 if k == 'idle' else 3, dict(pano.EVERY, walk=1, idle=2 if len(t) < 60 else 6)[k]) for k, (t, b) in poses.items()}; hard = montar.settled(full, dress, {e.walk: clips['walk']}, e.walk); pickle.dump(hard, open(cache + '-poses.pkl', 'wb'))
        pickle.dump((clips, lengths), open(cache + '.pkl', 'wb'))
    PV, UV, FV, at = split(P, F, g['UV']); UV = UV.copy(); UV[:, 1] = 1 - UV[:, 1]; inv = np.linalg.inv(space); PF = (inv[:3, :3] @ PV.T).T + inv[:3, 3]; NF = figura.unit((inv[:3, :3] @ N[at].T).T)
    pictures = [(open(os.path.join(folder, f'{who}-{kind + "-" if kind != "perto" else ""}{size}-{k}.webp'), 'rb').read(), 'image/webp') for k in ('colour', 'normal', 'orm')]; os.makedirs(os.path.dirname(out), exist_ok=True)
    if not all(k in clips for k in (e.walk,)): clips = {(e.walk if k == 'walk' else e.idle if k == 'idle' and e.idle else k): v for k, v in clips.items()}
    r = figura.write(out, fig, PF, NF, UV, FV, J[at], W[at], pictures, clips, tree.extra, who); print('ESCRITO', out, json.dumps(r)); avesso.mend(out)
    if kind == 'perto' and os.path.exists(cache + '-poses.pkl'): figura.write(os.path.join(folder, f'{who}-poses.glb'), fig, PF, NF, UV, FV, J[at], W[at], pictures, {'walk': clips[e.walk], **pickle.load(open(cache + '-poses.pkl', 'rb'))}, tree.extra, who)
