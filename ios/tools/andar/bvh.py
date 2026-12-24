# Reads BVH files, those of the 100STYLE set (CC BY 4.0, Ian Mason, Sebastian Starke, Taku Komura) by their name and others by their path: joints, world places and turns.
import csv, os
import numpy as np

HOME = os.environ.get('CEM_ESTILOS', 'D:/BentoLabs/00-Ferramentas/pacotes-ia/100style')


def quat_mul(a, b):
    ax, ay, az, aw = np.moveaxis(a, -1, 0); bx, by, bz, bw = np.moveaxis(b, -1, 0)
    return np.stack([aw*bx + ax*bw + ay*bz - az*by, aw*by - ax*bz + ay*bw + az*bx, aw*bz + ax*by - ay*bx + az*bw, aw*bw - ax*bx - ay*by - az*bz], -1)


def quat_inv(q): return q * np.array([-1, -1, -1, 1.0])


def turn(q, v):
    t = 2 * np.cross(q[..., :3], v)
    return v + q[..., 3:] * t + np.cross(q[..., :3], t)


def about(axis, angle):
    q = np.zeros(np.shape(angle) + (4,)); q[..., axis] = np.sin(angle / 2); q[..., 3] = np.cos(angle / 2)
    return q


class Motion:
    """`local` are the turns of the joints against their parents, `place` and `world` in metres and in the axes of the file (y up, z forward)."""

    def __init__(self, name, cut=True):
        self.name = name; own = '/' not in name
        with open(f'{HOME}/bvh/{name}.bvh' if own else name) as f: lines = f.read().split('\n')
        self.joints, self.parent, self.offset, order, stack, ends = [], [], [], [], [], {}
        i, at_end = 0, False
        while not lines[i].startswith('MOTION'):
            w = lines[i].split(); i += 1
            if not w: continue
            if w[0] in ('ROOT', 'JOINT'):
                self.parent.append(stack[-1] if stack else -1); self.joints.append(w[1]); stack_next = len(self.joints) - 1
            elif w[0] == 'End': at_end = True
            elif w[0] == '{': stack.append(-2 if at_end else stack_next)
            elif w[0] == '}':
                if stack.pop() == -2: at_end = False
            elif w[0] == 'OFFSET':
                v = [float(x) / 100 for x in w[1:4]]
                if at_end: ends[stack[-2]] = v
                else: self.offset.append(v)
            elif w[0] == 'CHANNELS': order.append([c[0] for c in w[2:] if c.endswith('rotation')])
        n = int(lines[i + 1].split()[1]); self.step = float(lines[i + 2].split()[2]); i += 3
        data = np.array([np.fromstring(l, sep=' ') for l in lines[i:i + n]])
        if cut and own:
            style, kind = name.rsplit('_', 1)
            with open(f'{HOME}/Frame_Cuts.csv') as f: row = next(r for r in csv.DictReader(f) if r['STYLE_NAME'] == style)
            data = data[int(row[kind + '_START']):int(row[kind + '_STOP'])]
        self.offset, self.ends = np.array(self.offset), ends
        self.root = data[:, :3] / 100
        turns = np.radians(data[:, 3:]).reshape(len(data), -1, 3)
        self.local = np.empty((len(data), len(self.joints), 4))
        for j, o in enumerate(order):
            q = about('XYZ'.index(o[0]), turns[:, j, 0])
            for k in (1, 2): q = quat_mul(q, about('XYZ'.index(o[k]), turns[:, j, k]))
            self.local[:, j] = q
        self.world, self.place = np.empty_like(self.local), np.empty((len(data), len(self.joints), 3))
        for j, p in enumerate(self.parent):
            if p < 0: self.world[:, j], self.place[:, j] = self.local[:, j], self.root
            else:
                self.world[:, j] = quat_mul(self.world[:, p], self.local[:, j])
                self.place[:, j] = self.place[:, p] + turn(self.world[:, p], np.broadcast_to(self.offset[j], (len(data), 3)))

    def __getitem__(self, joint): return self.place[:, self.joints.index(joint)]
    def of(self, joint): return self.joints.index(joint)
