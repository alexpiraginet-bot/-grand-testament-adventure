"""How a figure carries himself, seen from the side: lean of the trunk, how far the head hangs in front, knees while the foot carries.
`blender -b --factory-startup -P medir.py -- FILE.glb CLIP[,CLIP]`"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
import figura


def carriage(fig, clip, ear=(.07, 1.605, -.012), front=1, samples=48):
    """Mean and range over the clip. `ear` is the place of the ear in the bind pose, metres."""
    n = lambda k: fig.find(k); names = {k: n(k) for k in ('Hips', 'Neck', 'Head', 'LeftArm', 'RightArm', 'LeftUpLeg', 'RightUpLeg', 'LeftLeg', 'RightLeg', 'LeftFoot', 'RightFoot', 'LeftToeBase', 'RightToeBase')}
    rest = fig.world(fig.rest()); inverse = np.linalg.inv(rest[names['Head']]); ears = [inverse @ np.array([s * ear[0], ear[1], ear[2], 1.0]) for s in (1, -1)]; out = []
    for t in np.linspace(0, fig.length(clip), samples, endpoint=False):
        w = fig.world(fig.at(clip, t)); p = {k: w[i][:3, 3] for k, i in names.items()}; hips = (p['LeftUpLeg'] + p['RightUpLeg']) / 2; shoulder = (p['LeftArm'] + p['RightArm']) / 2; e = np.mean([(w[names['Head']] @ q)[:3] for q in ears], 0); up = p['Neck'] - hips; knees = []
        for s in ('Left', 'Right'): a, b = p[s + 'UpLeg'] - p[s + 'Leg'], p[s + 'Foot'] - p[s + 'Leg']; knees.append((min(p[s + 'Foot'][1], p[s + 'ToeBase'][1] + .06), 180 - np.degrees(np.arccos(np.clip(a @ b / np.linalg.norm(a) / np.linalg.norm(b), -1, 1)))))
        low = min(knees); out.append([np.degrees(np.arctan2(up[2] * front, up[1])), (e[2] - shoulder[2]) * front * 100, low[1]])
    out = np.array(out); return {k: (out[:, i].mean().round(1), out[:, i].min().round(1), out[:, i].max().round(1)) for i, k in enumerate(('tronco graus', 'cabeça à frente cm', 'joelho no apoio graus'))}


if __name__ == '__main__':
    path, clips = sys.argv[sys.argv.index('--') + 1:][:2]; f = figura.Figure(path)
    for c in clips.split(','): print('PORTE', os.path.basename(path), c, {k: tuple(map(float, v)) for k, v in carriage(f, c).items()})
