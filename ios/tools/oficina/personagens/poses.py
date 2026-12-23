"""Hard poses, to see where a body or its clothes fail. Turns are in the axes of the figure: x to his left, y up, z to the front."""
import numpy as np
from figura import around, qinv, qmul, qturn, unit


def frames(fig, pose):
    w = fig.world(pose); out = {}
    for i, m in enumerate(w):
        r = m[:3, :3] / np.linalg.norm(m[:3, 0]); t = np.trace(r); q = np.zeros(4)
        k = int(np.argmax([r[0, 0], r[1, 1], r[2, 2], t]))
        if k == 3: q[3] = 1 + t; q[:3] = r[2, 1] - r[1, 2], r[0, 2] - r[2, 0], r[1, 0] - r[0, 1]
        else:
            j, l = (k + 1) % 3, (k + 2) % 3; q[k] = 1 + r[k, k] - r[j, j] - r[l, l]; q[j] = r[j, k] + r[k, j]; q[l] = r[l, k] + r[k, l]; q[3] = r[l, j] - r[j, l]
        out[i] = unit(q)
    return out


class Poser:
    """Turns joints in the axes of the figure, from the top down."""
    def __init__(self, fig, pose):
        self.fig, self.pose = fig, pose; w = fig.world(fig.rest()); self.side = 1 if w[fig.find('RightToeBase')][2, 3] > w[fig.find('RightFoot')][2, 3] else -1
    def turn(self, name, axis, degrees):
        i = self.fig.find(name); above = frames(self.fig, self.pose)[self.fig.parent[i]]; a = np.array(axis, float) * [self.side, 1, self.side]
        q = qmul(qinv(above), qmul(around(a, np.radians(degrees)), above)); t, r, s = self.pose[i]; self.pose[i] = (t, unit(qmul(q, r)), s); return self
    def aim(self, name, child, way):
        """The bone from `name` to `child` looks along `way`."""
        w = self.fig.world(self.pose); i, j = self.fig.find(name), self.fig.find(child); have = unit(w[j][:3, 3] - w[i][:3, 3]); want = unit(np.array(way, float) * [self.side, 1, self.side]); ax = np.cross(have, want); n = np.linalg.norm(ax)
        if n < 1e-6: return self
        return self.turn(name, ax / n * [self.side, 1, self.side], np.degrees(np.arctan2(n, have @ want)))
    def both(self, name, child, way):
        """The same on the two sides; x is to the outside."""
        for s, k in (('Left', 1), ('Right', -1)): self.aim(s + name, s + child, (way[0] * k, way[1], way[2]))
        return self


def make(fig, name, walk):
    p = Poser(fig, fig.standing(walk))
    if name == 'bracos':      # arms up
        for s in ('Left', 'Right'): p.turn(s + 'Shoulder', (0, 0, 1), 18 if s == 'Left' else -18)
        p.both('Arm', 'ForeArm', (.35, 1, .05)).both('ForeArm', 'Hand', (.1, 1, .1))
    elif name == 'sentado':   # on a bench
        p.both('UpLeg', 'Leg', (.16, -.06, 1)).both('Leg', 'Foot', (.02, -1, -.05)).both('Foot', 'ToeBase', (.1, -.35, 1)).both('Arm', 'ForeArm', (.12, -1, .25)).both('ForeArm', 'Hand', (-.1, -.35, 1))
    elif name == 'correndo':
        p.turn('Spine', (1, 0, 0), 10); p.aim('LeftUpLeg', 'LeftLeg', (.05, -.6, .85)).aim('LeftLeg', 'LeftFoot', (0, -1, -.35)).aim('LeftFoot', 'LeftToeBase', (.05, -.3, 1)); p.aim('RightUpLeg', 'RightLeg', (-.05, -1, -.5)).aim('RightLeg', 'RightFoot', (0, -.35, -1)).aim('RightFoot', 'RightToeBase', (0, -1, -.2))
        p.aim('LeftArm', 'LeftForeArm', (.25, -1, -.6)).aim('LeftForeArm', 'LeftHand', (.05, -.4, .9)).aim('RightArm', 'RightForeArm', (-.25, -1, .45)).aim('RightForeArm', 'RightHand', (.1, .35, 1))
    elif name == 'ajoelhado':
        p.aim('LeftUpLeg', 'LeftLeg', (.1, -.05, 1)).aim('LeftLeg', 'LeftFoot', (0, -1, -.05)).aim('LeftFoot', 'LeftToeBase', (.05, -.3, 1)); p.aim('RightUpLeg', 'RightLeg', (-.08, -1, .1)).aim('RightLeg', 'RightFoot', (0, -.12, -1)).aim('RightFoot', 'RightToeBase', (0, -1, -.3)); p.both('Arm', 'ForeArm', (.15, -1, .45)).both('ForeArm', 'Hand', (-.2, -.2, 1))
    elif name == 'carregando':
        p.both('Arm', 'ForeArm', (.22, -1, .35)).both('ForeArm', 'Hand', (-.28, .12, 1))
    elif name == 'aberto':    # arms to the sides
        p.both('Arm', 'ForeArm', (1, -.05, .1)).both('ForeArm', 'Hand', (1, .05, .25))
    else: raise SystemExit('pose? ' + name)
    return p.pose
