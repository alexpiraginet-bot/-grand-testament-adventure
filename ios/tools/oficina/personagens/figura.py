"""A skinned figure outside Blender: reads the GLB, poses the skeleton, skins the vertices and writes a GLB back. The nodes that a file
brought are never touched: a new version adds children, replaces the surface and adds tracks. Only numpy, so every number is ours."""
import json, struct
import numpy as np

KIND = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
WIDE = dict(SCALAR=1, VEC2=2, VEC3=3, VEC4=4, MAT4=16)


# ---- turns as (…, 4) arrays, x y z w

def qmul(a, b):
    ax, ay, az, aw = np.moveaxis(np.asarray(a, float), -1, 0); bx, by, bz, bw = np.moveaxis(np.asarray(b, float), -1, 0)
    return np.stack([aw * bx + ax * bw + ay * bz - az * by, aw * by - ax * bz + ay * bw + az * bx, aw * bz + ax * by - ay * bx + az * bw, aw * bw - ax * bx - ay * by - az * bz], -1)


def qinv(a): return np.asarray(a, float) * [-1, -1, -1, 1]
def unit(v): v = np.asarray(v, float); return v / (np.linalg.norm(v, axis=-1, keepdims=True) + 1e-15)


def qturn(q, v):
    q, v = np.asarray(q, float), np.asarray(v, float); t = 2 * np.cross(q[..., :3], v); return v + q[..., 3:] * t + np.cross(q[..., :3], t)


def around(axis, angle):
    a = unit(axis); return np.concatenate([a * np.sin(angle / 2), [np.cos(angle / 2)]])


def between(a, b):
    """The shortest turn from a to b."""
    a, b = unit(a), unit(b); w = 1 + (a * b).sum(-1, keepdims=True); q = np.concatenate([np.cross(a, b), w], -1); return unit(q)


def slerp(a, b, t):
    a, b = np.asarray(a, float), np.asarray(b, float); d = (a * b).sum(-1, keepdims=True); b = np.where(d < 0, -b, b); d = np.abs(d)
    w = np.arccos(np.clip(d, 0, 1)); s = np.sin(w); near = s < 1e-4; s = np.where(near, 1, s)
    return unit(np.where(near, 1 - t, np.sin((1 - t) * w) / s) * a + np.where(near, t, np.sin(t * w) / s) * b)


def matrix(t, r, s):
    x, y, z, w = r; m = np.eye(4)
    m[:3, :3] = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)], [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]]) * np.asarray(s)
    m[:3, 3] = t; return m


class Figure:
    def __init__(self, path):
        b = open(path, 'rb').read(); n = struct.unpack_from('<I', b, 12)[0]; self.g = g = json.loads(b[20:20 + n]); self.bin = b[28 + n:]
        self.nodes = [dict(name=q.get('name', ''), children=list(q.get('children', [])), t=np.array(q.get('translation', [0, 0, 0]), float), r=np.array(q.get('rotation', [0, 0, 0, 1]), float), s=np.array(q.get('scale', [1, 1, 1]), float), mesh='mesh' in q) for q in g['nodes']]
        self.top = g['scenes'][g.get('scene', 0)]['nodes']; self.parent = [-1] * len(self.nodes)
        for i, q in enumerate(self.nodes):
            for c in q['children']: self.parent[c] = i
        part = g['meshes'][0]['primitives'][0]; at = part['attributes']; skin = g['skins'][0]
        self.P, self.N, self.UV = (self.read(at[k]).astype(float) for k in ('POSITION', 'NORMAL', 'TEXCOORD_0')); self.F = self.read(part['indices']).reshape(-1, 3).astype(int)
        self.J = self.read(at['JOINTS_0']).astype(int); self.W = self.read(at['WEIGHTS_0']).astype(float); self.W /= self.W.sum(1, keepdims=True)
        self.skin = list(skin['joints']); self.IB = self.read(skin['inverseBindMatrices']).reshape(-1, 4, 4).transpose(0, 2, 1).astype(float)
        self.clips = {}
        for a in g.get('animations', []):
            tracks = []
            for c in a['channels']:
                s = a['samplers'][c['sampler']]; tracks.append((c['target']['node'], c['target']['path'], self.read(s['input']).reshape(-1).astype(float), self.read(s['output']).astype(float), s.get('interpolation', 'LINEAR')))
            self.clips[a['name']] = tracks

    def read(self, i):
        a = self.g['accessors'][i]; v = self.g['bufferViews'][a['bufferView']]; k, w = np.dtype(KIND[a['componentType']]), WIDE[a['type']]
        o = v.get('byteOffset', 0) + a.get('byteOffset', 0); s = v.get('byteStride') or k.itemsize * w
        raw = np.lib.stride_tricks.as_strided(np.frombuffer(self.bin, np.uint8, offset=o, count=(a['count'] - 1) * s + k.itemsize * w), (a['count'], k.itemsize * w), (s, 1))
        out = np.ascontiguousarray(raw).view(k).reshape(a['count'], w); return out.reshape(-1) if w == 1 else out

    def picture(self, kind):
        """Bytes and ending of a map: colour, normal or orm."""
        m = self.g['materials'][0]; t = dict(colour=lambda: m['pbrMetallicRoughness']['baseColorTexture'], orm=lambda: m['pbrMetallicRoughness']['metallicRoughnessTexture'], normal=lambda: m['normalTexture'])[kind]()['index']
        t = self.g['textures'][t]; s = t.get('extensions', {}).get('EXT_texture_webp', t).get('source'); i = self.g['images'][s]; v = self.g['bufferViews'][i['bufferView']]; o = v.get('byteOffset', 0)
        return self.bin[o:o + v['byteLength']], {'image/webp': '.webp', 'image/jpeg': '.jpg', 'image/png': '.png'}[i['mimeType']]

    def name(self, joint): return self.nodes[joint]['name'].replace('mixamorig:', '')
    def find(self, name): return next(i for i, q in enumerate(self.nodes) if q['name'].replace('mixamorig:', '') == name)
    def slot(self, name): return self.skin.index(self.find(name))

    # -- poses: {node: (t, r, s)}
    def rest(self): return {i: (q['t'].copy(), q['r'].copy(), q['s'].copy()) for i, q in enumerate(self.nodes)}

    def at(self, clip, time):
        pose, end = self.rest(), max(t[2][-1] for t in self.clips[clip]); time = time % end if end > 0 else 0
        for node, path, T, V, how in self.clips[clip]:
            i = np.searchsorted(T, time, side='right')
            if i == 0: v = V[0]
            elif i == len(T): v = V[-1]
            elif how == 'STEP': v = V[i - 1]
            else:
                k = (time - T[i - 1]) / (T[i] - T[i - 1]); v = slerp(V[i - 1], V[i], k) if path == 'rotation' else V[i - 1] + (V[i] - V[i - 1]) * k
            t, r, s = pose[node]; pose[node] = (v, r, s) if path == 'translation' else (t, v, s) if path == 'rotation' else (t, r, v)
        return pose

    def length(self, clip): return max(t[2][-1] for t in self.clips[clip])

    def standing(self, clip='walk'):
        """What the engine derives from the walk: the running mean of 24 samples."""
        end = self.length(clip); mean = self.at(clip, 0)
        for i in range(1, 24):
            p = self.at(clip, end * i / 24); k = 1 / (i + 1)
            for n in mean: a, b = mean[n], p[n]; mean[n] = (a[0] + (b[0] - a[0]) * k, slerp(a[1], b[1], k), a[2] + (b[2] - a[2]) * k)
        return mean

    def world(self, pose=None):
        pose = pose or self.rest(); out = [None] * len(self.nodes); stack = [(i, np.eye(4)) for i in self.top]
        while stack:
            i, m = stack.pop(); out[i] = m @ matrix(*pose[i]); stack += [(c, out[i]) for c in self.nodes[i]['children']]
        return out

    def bones(self, pose): w = self.world(pose); return np.stack([w[j] @ b for j, b in zip(self.skin, self.IB)])

    def posed(self, pose, P=None, N=None, J=None, W=None):
        """Place and normal of each vertex, in metres."""
        P, N, J, W = (self.P if P is None else P), (self.N if N is None else N), (self.J if J is None else J), (self.W if W is None else W)
        M = self.bones(pose); m = np.einsum('vk,vkij->vij', W, M[J]); return np.einsum('vij,vj->vi', m[:, :3, :3], P) + m[:, :3, 3], unit(np.einsum('vij,vj->vi', m[:, :3, :3], N))


def grown(fig, extra):
    """The same figure with new joints, to pose it before it is written."""
    import copy
    g = copy.copy(fig); g.nodes = [dict(q, children=list(q['children'])) for q in fig.nodes]; g.parent = list(fig.parent); g.skin = list(fig.skin); w0 = fig.world(fig.rest()); space = w0[fig.skin[0]] @ fig.IB[0]
    for n, p, t, r in extra: i = len(g.nodes); g.nodes.append(dict(name=n, children=[], t=np.array(t, float), r=np.array(r, float), s=np.ones(3), mesh=False)); g.nodes[p]['children'].append(i); g.parent.append(p); g.skin.append(i)
    w = g.world(g.rest()); g.IB = np.concatenate([fig.IB, np.stack([np.linalg.inv(w[i]) @ space for i in g.skin[len(fig.skin):]])]) if extra else fig.IB; return g


def write(path, figure, P, N, UV, F, J, W, pictures, clips=None, extra=(), name='figura', hair=None):
    """`extra` are new joints: (name, parent node, t, r). `pictures` are (bytes, mime) for colour, normal, orm. `hair` is the first index of what is drawn as hair. Gives what the list needs."""
    g0 = figure.g; nodes = json.loads(json.dumps(g0['nodes'])); joints = list(figure.skin); IB = list(figure.IB); chunks, views, accs = [], [], []; size = 0
    base = len(nodes)
    for n, parent, t, r in extra:
        i = len(nodes); nodes.append(dict(name=n, translation=[float(x) for x in t], rotation=[float(x) for x in r])); nodes[parent].setdefault('children', []).append(i); joints.append(i)
    probe = Loose(nodes, figure.top); w = probe.world()
    # The inverse binds of the new joints are measured in the space of the surface: the same one for which the old ones were written.
    skinning = np.linalg.inv(figure.IB[0]); space = w[figure.skin[0]] @ figure.IB[0]
    for i in range(base, len(nodes)): IB.append(np.linalg.inv(w[i]) @ space)

    def view(data, target=None):
        nonlocal size
        pad = -size % 4
        if pad: chunks.append(b'\0' * pad); size += pad
        v = dict(buffer=0, byteOffset=size, byteLength=len(data)); views.append(v | (dict(target=target) if target else {})); chunks.append(data); size += len(data); return len(views) - 1
    def acc(a, kind, typ, target=None, ends=False):
        a = np.ascontiguousarray(a); e = dict(bufferView=view(a.tobytes(), target), componentType=kind, count=len(a), type=typ)
        if ends: e['min'], e['max'] = [np.atleast_1d(f(axis=0)).astype(float).tolist() for f in (a.min, a.max)]
        accs.append(e); return len(accs) - 1

    short = len(P) < 65536
    at = dict(POSITION=acc(P.astype(np.float32), 5126, 'VEC3', 34962, True), NORMAL=acc(unit(N).astype(np.float32), 5126, 'VEC3', 34962), TEXCOORD_0=acc(UV.astype(np.float32), 5126, 'VEC2', 34962), JOINTS_0=acc(J.astype(np.uint8 if len(joints) <= 256 else np.uint16), 5121 if len(joints) <= 256 else 5123, 'VEC4', 34962), WEIGHTS_0=acc(W.astype(np.float32), 5126, 'VEC4', 34962))
    index = acc(F.reshape(-1).astype(np.uint16 if short else np.uint32), 5123 if short else 5125, 'SCALAR', 34963)
    binds = acc(np.stack(IB).transpose(0, 2, 1).reshape(-1, 16).astype(np.float32), 5126, 'MAT4')
    images = [dict(bufferView=view(d), mimeType=m, name=f'{name}_{k}') for (d, m), k in zip(pictures, ('colour', 'normal', 'orm'))]; webp = any(m == 'image/webp' for _, m in pictures)
    textures = [(dict(sampler=0, extensions=dict(EXT_texture_webp=dict(source=i))) if m == 'image/webp' else dict(sampler=0, source=i)) for i, (_, m) in enumerate(pictures)]
    anims = []
    for cname, tracks in (clips if clips is not None else figure.clips).items():
        samplers, channels, times = [], [], {}
        for node, what, T, V, how in tracks:
            key = np.asarray(T, np.float32).tobytes()
            if key not in times: times[key] = acc(np.asarray(T, np.float32), 5126, 'SCALAR', None, True)
            samplers.append(dict(input=times[key], output=acc(np.asarray(V, np.float32), 5126, 'VEC4' if what == 'rotation' else 'VEC3'), interpolation=how)); channels.append(dict(sampler=len(samplers) - 1, target=dict(node=int(node), path=what)))
        anims.append(dict(name=cname, samplers=samplers, channels=channels))
    g = dict(asset=dict(version='2.0', generator='Grand Testament character workshop'), scene=0, scenes=[dict(nodes=figure.top)], nodes=nodes, meshes=[dict(name=name, primitives=[dict(attributes=at, indices=index, material=0) | (dict(extras=dict(hair=int(hair))) if hair is not None else {})])], skins=[dict(joints=joints, inverseBindMatrices=binds)],
             materials=[dict(name=name, pbrMetallicRoughness=dict(baseColorTexture=dict(index=0), metallicRoughnessTexture=dict(index=2), metallicFactor=0.0), normalTexture=dict(index=1), occlusionTexture=dict(index=2))], textures=textures, samplers=[dict(magFilter=9729, minFilter=9987, wrapS=10497, wrapT=10497)], images=images, animations=anims, accessors=accs, bufferViews=views, buffers=[dict(byteLength=size + (-size % 4))])
    if webp: g['extensionsUsed'] = g['extensionsRequired'] = ['EXT_texture_webp']
    for q in nodes: q.pop('extras', None)
    j = json.dumps(g, separators=(',', ':')).encode(); j += b' ' * (-len(j) % 4); body = b''.join(chunks); body += b'\0' * (-len(body) % 4)
    out = struct.pack('<III', 0x46546C67, 2, 28 + len(j) + len(body)) + struct.pack('<II', len(j), 0x4E4F534A) + j + struct.pack('<II', len(body), 0x004E4942) + body
    open(path, 'wb').write(out); return dict(vertices=len(P), triangles=len(F), joints=len(joints), clips=list((clips if clips is not None else figure.clips).keys()), bytes=len(out))


class Loose:
    """Only the tree of nodes."""
    def __init__(self, nodes, top): self.q, self.top = nodes, top
    def world(self):
        out = [np.eye(4)] * len(self.q); stack = [(i, np.eye(4)) for i in self.top]
        while stack:
            i, m = stack.pop(); q = self.q[i]; out[i] = m @ matrix(q.get('translation', [0, 0, 0]), q.get('rotation', [0, 0, 0, 1]), q.get('scale', [1, 1, 1])); stack += [(c, out[i]) for c in q.get('children', [])]
        return out


class Bare(Figure):
    """A file without a skeleton: only the surface and the pictures."""
    def __init__(self, path):
        b = open(path, 'rb').read(); n = struct.unpack_from('<I', b, 12)[0]; self.g = json.loads(b[20:20 + n]); self.bin = b[28 + n:]; p = self.g['meshes'][0]['primitives'][0]; a = p['attributes']
        self.P, self.N, self.UV = (self.read(a[k]).astype(float) for k in ('POSITION', 'NORMAL', 'TEXCOORD_0')); self.F = self.read(p['indices']).reshape(-1, 3).astype(int)
