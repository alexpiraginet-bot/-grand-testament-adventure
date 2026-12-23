"""Puts the new surface on the old skeleton with its new joints, makes the clips and writes the GLB.
`blender -b --factory-startup -t 10 -P armar.py -- FIGURE FOLDER OUT.glb [perto|longe] [size of the pictures] [clips]`"""
import json, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
import andar, elenco, figura, malha, ossos
from reduzir import Nearest, split


class Near(Nearest):
    """Values of one surface at the places of another, with smoothing on the second."""
    def __init__(self, P, F, net=None): super().__init__(P, F); self.net = net


def scale_of(fig): w = fig.world(fig.rest()); return w[fig.skin[0]] @ fig.IB[0]


if __name__ == '__main__':
    a = sys.argv[sys.argv.index('--') + 1:]; who, folder, out = a[:3]; kind = a[3] if len(a) > 3 else 'perto'; size = a[4] if len(a) > 4 else '2048'; wanted = a[5].split(',') if len(a) > 5 else None; e = elenco.CAST[who]; fig = figura.Figure(e.game); g = np.load(os.path.join(folder, f'{who}-{kind}.npz')); f = e.front
    space = scale_of(fig); P, F = g['P'], g['F']; N = malha.normals(P, F); old = (space[:3, :3] @ fig.P.T).T + space[:3, 3]; back, places = malha.weld(old, 1e-5); OF = back[fig.F]; first = np.zeros(len(places), int); first[back] = np.arange(len(back)); net = malha.Net(F, len(P))
    near = Near(places, OF, net); print('TAMANHO', np.cbrt(np.linalg.det(space[:3, :3])).round(5), 'diferença mm', (np.abs(places.min(0) - P.min(0)).max() * 1000).round(1))
    near.own = Nearest(P, F)
    tree, J, W = ossos.build(e, fig, P, N, g['W'], g['face'], places, OF, fig.J[first], fig.W[first], near); full = figura.grown(fig, tree.extra); print('OSSOS', len(full.skin), 'influências', (W > 0).sum(1).mean().round(2)); cache = os.path.join(folder, f'{who}-clipes.npz')
    import pickle
    if kind == 'longe' and os.path.exists(cache + '.pkl'): clips, lengths = pickle.load(open(cache + '.pkl', 'rb'))
    else:
        times, w = andar.walk(full, e.walk, f) if e.command else andar.kept(full, e.walk); poses = {'walk': (times, w)}; base = andar.stand(full, times, w, f); poses['idle'] = andar.idle(full, base, f) if e.command or not e.idle else andar.kept(full, e.idle, 8); more = dict(run=andar.run, talk=andar.talk, haul=andar.haul)
        for k, m in more.items():
            if wanted is None or k in wanted: poses[k] = m(full, base, f)
        lengths = {k: float(full.length(e.walk)) if k == 'walk' else float(full.length(e.idle)) if k == 'idle' and e.idle and not e.command else float(t[-1] + t[1]) for k, (t, _) in poses.items()}; d = np.load(os.path.join(folder, f'{who}-perto.npz')); turns = andar.dress(e, full, tree, poses, d['P'], d['W'], f); clips = {k: andar.tracks(full, tree, t, b, turns[k], lengths[k]) for k, (t, b) in poses.items()}; pickle.dump((clips, lengths), open(cache + '.pkl', 'wb'))
    PV, UV, FV, at = split(P, F, g['UV']); UV = UV.copy(); UV[:, 1] = 1 - UV[:, 1]; inv = np.linalg.inv(space); PF = (inv[:3, :3] @ PV.T).T + inv[:3, 3]; NF = figura.unit((inv[:3, :3] @ N[at].T).T)
    pictures = [(open(os.path.join(folder, f'{who}-{kind + "-" if kind != "perto" else ""}{size}-{k}.webp'), 'rb').read(), 'image/webp') for k in ('colour', 'normal', 'orm')]; os.makedirs(os.path.dirname(out), exist_ok=True)
    if not all(k in clips for k in (e.walk,)): clips = {(e.walk if k == 'walk' else e.idle if k == 'idle' and e.idle else k): v for k, v in clips.items()}
    r = figura.write(out, fig, PF, NF, UV, FV, J[at], W[at], pictures, clips, tree.extra, who); print('ESCRITO', out, json.dumps(r))
