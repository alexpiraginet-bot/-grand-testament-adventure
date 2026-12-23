"""Common ground of the workshop: meshes in the frame of the app (x right, y up, front towards +z, metres), cloth simulated by
Blender, reduction with the shading of the full mesh, and the shade that goes into the vertex colours. CPU only."""
import math, os, sys
import bpy, bmesh
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

TAU = 2 * math.pi
# Mean linear colour of the picture of each material: a tone divided by it is what the vertex has to say.
MEAN = {k: np.array(v) for k, v in dict(rock=(.322, .212, .103), basalt=(.173, .145, .104), wicker=(.093, .083, .07), wood=(.149, .124, .098), jute=(.506, .476, .426), fabric=(.671, .657, .616)).items()}


def lin(rgb, scale=1.0):
    """A web colour as linear light, like `Surface.tint`."""
    c = np.array([(rgb >> 16) & 255, (rgb >> 8) & 255, rgb & 255]) / 255
    return np.where(c < .04045, c / 12.92, ((c + .055) / 1.055) ** 2.4) * scale


def smooth(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def mix(a, b, k):
    return a + (b - a) * k


class Noise:
    """Periodic value noise in three dimensions."""
    def __init__(self, seed, n=32):
        self.n, self.t = n, np.random.default_rng(seed).random((n, n, n)) * 2 - 1

    def __call__(self, p, scale=1.0, octaves=1, gain=.5):
        p, total, weight = np.asarray(p, float) * scale, 0, 1
        for o in range(octaves):
            i = np.floor(p).astype(int); f = p - i; f = f * f * (3 - 2 * f); i %= self.n; j = (i + 1) % self.n
            t = self.t; a = [(i, j)[k] for k in (0, 1)]
            def g(x, y, z): return t[a[x][..., 0], a[y][..., 1], a[z][..., 2]]
            fx, fy, fz = f[..., 0], f[..., 1], f[..., 2]
            v = mix(mix(mix(g(0,0,0), g(1,0,0), fx), mix(g(0,1,0), g(1,1,0), fx), fy), mix(mix(g(0,0,1), g(1,0,1), fx), mix(g(0,1,1), g(1,1,1), fx), fy), fz)
            total = total + v * weight; weight *= gain; p = p * 2.03 + 7.1
        return total


class Mesh:
    """Triangles with place, colour (linear) and uv. Normals come later, so that parts can be put together first."""
    def __init__(self):
        self.P, self.C, self.UV, self.F, self.N = [], [], [], [], []
        self.paint = np.ones(3); self.count = 0

    def tint(self, rgb, scale=1.0):
        self.paint = lin(rgb, scale); return self

    def tone(self, material, rgb, scale=1.0):
        """The colour that is seen, whatever the picture."""
        self.paint = lin(rgb, scale) / MEAN[material]; return self

    def add(self, P, F, UV=None, C=None, N=None):
        P = np.asarray(P, float).reshape(-1, 3); n = len(P)
        self.P.append(P); self.F.append(np.asarray(F, int).reshape(-1, 3) + self.count)
        self.UV.append(np.zeros((n, 2)) if UV is None else np.asarray(UV, float).reshape(-1, 2))
        C = np.ones((n, 1)) if C is None else np.asarray(C, float)
        self.C.append((C.reshape(n, -1) * self.paint))
        self.N.append(np.full((n, 3), np.nan) if N is None else np.asarray(N, float))
        self.count += n; return self

    def patch(self, cols, rows, fn, uw=1.0, vh=1.0, v0=0.0, shade=None):
        v, u = np.meshgrid(np.linspace(0, 1, rows + 1), np.linspace(0, 1, cols + 1), indexing='ij')
        P = np.stack(fn(u, v), -1).reshape(-1, 3)
        return self.add(P, quads(cols, rows), np.stack([u * uw, v0 + v * vh], -1), None if shade is None else np.broadcast_to(shade(u, v), u.shape).reshape(-1, 1))

    def pipe(self, path, n, r, end=None, sides=6, caps=False, grain=.85, flat=1.0):
        """`path` takes 0…1 and gives a point. The seam doubles the first corner."""
        k = np.linspace(0, 1, n + 1); Q = np.array([path(t) for t in k], float); end = r if end is None else end
        R = np.array([r(t) for t in k]) if callable(r) else r + (end - r) * k
        T = np.gradient(Q, axis=0); T /= np.linalg.norm(T, axis=1)[:, None] + 1e-12
        left = np.array([1., 0, 0]) if abs(T[0][0]) < .9 else np.array([0, 0, 1.]); d, P, UV, C = 0, [], [], []
        for j in range(n + 1):
            other = np.cross(T[j], left); other /= np.linalg.norm(other); left = np.cross(other, T[j])
            if j: d += np.linalg.norm(Q[j] - Q[j - 1])
            for i in range(sides + 1):
                a = i * TAU / sides
                P.append(Q[j] + R[j] * (math.cos(a) * left + flat * math.sin(a) * other)); UV.append([i * TAU * max(R) / sides, d * grain]); C.append([.98 + .12 * math.cos(a)])
        self.add(P, quads(sides, n), UV, C)
        if caps:
            for j, s in ((0, -1), (n, 1)):
                ring = np.array(P[j * (sides + 1):j * (sides + 1) + sides]); uv = np.array(UV[:sides]) * 0 + np.array([[R[j] * math.cos(i * TAU / sides), R[j] * math.sin(i * TAU / sides)] for i in range(sides)])
                f = [[0, i, i + 1][::-s] for i in range(1, sides - 1)]
                self.add(ring, f, uv + .3, np.full((sides, 1), 1.12))
        return self

    def beam(self, a, b, r, end=None, sides=8, caps=True):
        a, b = np.array(a, float), np.array(b, float)
        return self.pipe(lambda t: a + (b - a) * t, 1, r, end, sides, caps)

    def rope(self, a, b, r=.009, sag=.05, n=5):
        a, b = np.array(a, float), np.array(b, float)
        return self.pipe(lambda t: a + (b - a) * t - np.array([0, 4 * t * (1 - t) * sag, 0]), n, r, r, 4)

    def box(self, x, y, z, w, h, d, turn=0.0, v0=0.0):
        c, s = math.cos(turn), math.sin(turn)
        for ax, (i, j) in enumerate(((1, 2), (2, 0), (0, 1))):
            for side in (-1, 1):
                q = []
                for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1)) if side > 0 else ((-1, -1), (-1, 1), (1, 1), (1, -1)):
                    e = [0, 0, 0]; e[ax], e[i], e[j] = side, a, b; e = [e[0] * w / 2, e[1] * h / 2, e[2] * d / 2]
                    q.append([x + e[0] * c + e[2] * s, y + e[1], z - e[0] * s + e[2] * c])
                m = (w, h, d); long = np.array(q); u = [np.linalg.norm(long[k] - long[0]) for k in (1, 3)]
                uv = [[0, 0], [u[0], 0], [u[0], u[1]], [0, u[1]]]
                if u[0] > u[1]: uv = [[b, a] for a, b in uv]
                self.add(q, [[0, 1, 2], [0, 2, 3]], np.array(uv) * .85 + [v0, v0])
        return self

    def done(self):
        self.P, self.C, self.UV, self.F, self.N = [np.concatenate(x) for x in (self.P, self.C, self.UV, self.F, self.N)]
        return self


def quads(cols, rows):
    i = np.arange(rows)[:, None] * (cols + 1) + np.arange(cols)[None]; i = i.reshape(-1); c = cols + 1
    return np.concatenate([np.stack([i, i + 1, i + c], 1), np.stack([i + 1, i + c + 1, i + c], 1)])


# ---- shading

def face_normals(P, F):
    return np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]])


def normals(P, F, angle=70.0):
    """Smooth across seams and split where the faces turn more than `angle`: gives the normal of each corner, then of each vertex."""
    n = face_normals(P, F); u = n / (np.linalg.norm(n, axis=1)[:, None] + 1e-15)
    key = np.unique(np.round(P * 5e4).astype(np.int64), axis=0, return_inverse=True)[1].reshape(-1)
    around = {}
    for f, t in enumerate(F):
        for i in t: around.setdefault(key[i], []).append(f)
    out, limit = np.zeros_like(P), math.cos(math.radians(angle)); own = np.zeros((len(P), 3))
    for f, t in enumerate(F):
        for i in t: own[i] += n[f]
    own /= np.linalg.norm(own, axis=1)[:, None] + 1e-15
    for i in range(len(P)):
        fs = around.get(key[i], []); s = sum((n[f] for f in fs if u[f] @ own[i] > limit), np.zeros(3)); out[i] = s if np.linalg.norm(s) > 1e-14 else own[i]
    return out / (np.linalg.norm(out, axis=1)[:, None] + 1e-15)


def tree(P, F):
    return BVHTree.FromPolygons([tuple(p) for p in P], [tuple(int(i) for i in f) for f in F])


def carried(P, HP, HF, *fields):
    """Values of the full mesh at the nearest places of the reduced one."""
    t, out = tree(HP, HF), [np.zeros((len(P), f.shape[1])) for f in fields]
    for i, p in enumerate(P):
        q, _, f, _ = t.find_nearest(Vector(p)); a, b, c = HP[HF[f]]; q = np.array(q); A = np.stack([a - c, b - c], 1)
        w = np.linalg.lstsq(A, q - c, rcond=None)[0]; w = np.clip([w[0], w[1], 1 - w[0] - w[1]], 0, 1); w /= w.sum()
        for o, h in zip(out, fields): o[i] = w @ h[HF[f]]
    return out


def cavity(P, F, rounds=12, size=.02):
    """−1 in folds, 1 on ridges."""
    n = len(P); edges = np.unique(np.sort(np.concatenate([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]]), axis=1), axis=0)
    degree = np.bincount(edges.reshape(-1), minlength=n)[:, None] + 1e-9; Q = P.copy()
    for _ in range(rounds):
        s = np.zeros_like(Q); np.add.at(s, edges[:, 0], Q[edges[:, 1]]); np.add.at(s, edges[:, 1], Q[edges[:, 0]]); Q = Q * .4 + .6 * s / degree
    return np.clip(((P - Q) * normals(P, F, 180)).sum(1) / size, -1, 1)[:, None]


_rays = None
def occlusion(P, N, solids, reach=.7, rays=72, both=False, ground=None):
    """Open part of the hemisphere above each vertex. `solids` are (P, F); `ground` is a height that hides what is under it."""
    global _rays
    if _rays is None or len(_rays) != rays:
        k = np.arange(rays) + .5; r = np.sqrt(k / rays); a = k * 2.399963; _rays = np.stack([r * np.cos(a), r * np.sin(a), np.sqrt(1 - r * r)], 1)
    trees = [tree(*s) for s in solids]; out = np.zeros(len(P))
    def side(p, n):
        t = np.cross(n, [0, 1, 0] if abs(n[1]) < .9 else [1, 0, 0]); t /= np.linalg.norm(t) + 1e-12; b = np.cross(n, t); s = 0
        o = Vector(p + n * .006)
        for d in _rays @ np.stack([t, b, n]):
            hit = 1.0
            for q in trees:
                h = q.ray_cast(o, Vector(d), reach)
                if h[0] is not None: hit = min(hit, .15 + .85 * (h[3] / reach) ** 1.5)
            if ground is not None and d[1] < 0 and p[1] - ground < -d[1] * reach: hit = min(hit, .25 + .75 * max(0, (p[1] - ground)) / (-d[1] * reach))
            s += hit
        return s / rays
    for i in range(len(P)):
        out[i] = side(P[i], N[i]) if not both else .5 * (side(P[i], N[i]) + side(P[i], -N[i]))
    return out[:, None]


# ---- Blender

def to_blender(P): return np.stack([P[:, 0], -P[:, 2], P[:, 1]], 1)
def to_app(P): return np.stack([P[:, 0], P[:, 2], -P[:, 1]], 1)


def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = 24


def thing(name, P, F, UV=None):
    m = bpy.data.meshes.new(name); m.from_pydata(to_blender(np.asarray(P, float)).tolist(), [], np.asarray(F, int).tolist()); m.update()
    if UV is not None:
        layer = m.uv_layers.new(name='uv'); at = np.zeros(len(m.loops), int); m.loops.foreach_get('vertex_index', at); layer.data.foreach_set('uv', np.asarray(UV, float)[at].reshape(-1))
    o = bpy.data.objects.new(name, m); bpy.context.scene.collection.objects.link(o); return o


def read(o):
    """Place, uv and triangles of what the modifiers leave, with a vertex for each uv."""
    g = bpy.context.evaluated_depsgraph_get(); e = o.evaluated_get(g); m = e.to_mesh(); m.calc_loop_triangles()
    P = np.zeros(len(m.vertices) * 3); m.vertices.foreach_get('co', P); P = to_app(P.reshape(-1, 3))
    at = np.zeros(len(m.loops), int); m.loops.foreach_get('vertex_index', at)
    T = np.zeros(len(m.loop_triangles) * 3, int); m.loop_triangles.foreach_get('loops', T)
    if m.uv_layers: uv = np.zeros(len(m.loops) * 2); m.uv_layers[0].data.foreach_get('uv', uv); uv = uv.reshape(-1, 2)
    else: uv = np.zeros((len(m.loops), 2))
    key = np.concatenate([at[:, None].astype(float), np.round(uv, 5)], 1); one, first, back = np.unique(key, axis=0, return_index=True, return_inverse=True)
    e.to_mesh_clear(); return P[at[first]], uv[first], back.reshape(-1)[T].reshape(-1, 3)


def solid(P, F, thick=.012, friction=70):
    o = thing('corpo', P, F); o.modifiers.new('c', 'COLLISION'); o.collision.thickness_outer = thick; o.collision.cloth_friction = friction; o.collision.use_culling = False; return o


def floor(y=0.0, size=6):
    s = size; return solid([[-s, y, -s], [s, y, -s], [s, y, s], [-s, y, s]], [[0, 3, 2], [0, 2, 1]], .01, 75)


def cloth(P, F, UV, frames, rest=None, pins=None, mass=.3, stretch=30, bend=.4, shear=12, damping=6, pressure=0, shrink=None, self_hit=None, quality=10, squeeze=None, air=1.5):
    o = thing('pano', P, F, UV); groups = {}
    for name, w in (('pins', pins), ('shrink', shrink)):
        if w is None: continue
        g = groups[name] = o.vertex_groups.new(name=name)
        for i, k in enumerate(w):
            if k > 0: g.add([i], float(k), 'REPLACE')
    if rest is not None:
        o.shape_key_add(name='Basis'); k = o.shape_key_add(name='rest'); k.data.foreach_set('co', to_blender(rest).reshape(-1)); k.value = 0
    m = o.modifiers.new('cloth', 'CLOTH'); s = m.settings
    s.quality, s.mass, s.air_damping = quality, mass, air
    s.tension_stiffness = stretch; s.compression_stiffness = stretch if squeeze is None else squeeze; s.shear_stiffness = shear; s.bending_stiffness = bend
    s.tension_damping = s.compression_damping = damping; s.shear_damping = damping; s.bending_damping = .5
    if rest is not None: s.rest_shape_key = o.data.shape_keys.key_blocks['rest']
    if 'pins' in groups: s.vertex_group_mass = 'pins'; s.pin_stiffness = 1
    if 'shrink' in groups: s.vertex_group_shrink = 'shrink'; s.shrink_min = 0; s.shrink_max = .9
    if pressure: s.use_pressure = True; s.uniform_pressure_force = pressure
    c = m.collision_settings; c.collision_quality = 4; c.distance_min = .008; c.friction = 12
    if self_hit: c.use_self_collision = True; c.self_distance_min = self_hit; c.self_friction = 8
    m.point_cache.frame_start, m.point_cache.frame_end = 1, frames
    for f in range(1, frames + 1): bpy.context.scene.frame_set(f)
    return read(o)


def reduce(P, UV, F, target, planar=False):
    """Fewer triangles where the shape is quiet, at most `target` vertices."""
    if len(P) <= target: return P, UV, F
    o = thing('menos', P, F, UV); bm = bmesh.new(); bm.from_mesh(o.data); bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6); bm.to_mesh(o.data); bm.free()
    m = o.modifiers.new('d', 'DECIMATE'); lo, hi, best = 0.0, 1.0, None
    for _ in range(11):
        m.ratio = (lo + hi) / 2; bpy.context.view_layer.update(); r = read(o)
        if len(r[0]) <= target: lo, best = m.ratio, r
        else: hi = m.ratio
    bpy.data.objects.remove(o); return best


def dressed(name, material, P, UV, F, C, N=None, casts=True):
    # Parts that brought no normals get the ones of their own faces.
    own = normals(P, F) if N is None or np.isnan(N).any() else N; N = own if N is None else np.where(np.isnan(N), own, N); N = N / (np.linalg.norm(N, axis=1)[:, None] + 1e-12)
    for a in (P, UV, C, N): assert np.isfinite(a).all(), name
    return dict(name=name, material=material, P=P, UV=UV, F=F, C=np.maximum(C, 0), N=N, casts=casts)


def far(piece, share=.15, angle=70):
    """The same thing seen from a distance."""
    P, UV, F = reduce(piece['P'], piece['UV'], piece['F'], int(len(piece['P']) * share)); C, N = carried(P, piece['P'], piece['F'], piece['C'], piece['N'])
    f = face_normals(P, F); own = np.zeros_like(P)
    for k in range(3): np.add.at(own, F[:, k], f)
    flip = (own * N).sum(1) < 0; N[flip] = own[flip]
    return dressed(piece['name'] + ' longe', piece['material'], P, UV, F, C, N, piece['casts'])


def keep(path, pieces):
    np.savez_compressed(path, **{f"{i}|{k}": np.array(v) for i, p in enumerate(pieces) for k, v in p.items()})
    for p in pieces:
        a, b = p['P'].min(0), p['P'].max(0); print(f"PECA {p['name']} | {len(p['P'])} v {len(p['F'])} t | {np.round(a, 2).tolist()} … {np.round(b, 2).tolist()}")


def wanted():
    """`blender … -P script.py -- FOLDER [name …]`"""
    return sys.argv[sys.argv.index('--') + 1:]
