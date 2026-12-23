"""The mesh of the game from the sculpture: triangles where the shape asks for them, more on the face and the hands, and a new layout of the picture with room for what is seen.
`blender -b --factory-startup -t 10 -P reduzir.py -- FIGURE FOLDER`"""
import heapq, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy, bmesh
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
import elenco, figura, malha
from malha import gather, step


def thing(name, P, F, UV=None):
    m = bpy.data.meshes.new(name); m.from_pydata(P.tolist(), [], F.tolist()); m.update()
    if UV is not None: m.uv_layers.new(name='uv').data.foreach_set('uv', UV.reshape(-1))
    o = bpy.data.objects.new(name, m); bpy.context.scene.collection.objects.link(o); return o


def read(o, uv=False):
    m = o.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh(); m.calc_loop_triangles(); P = np.zeros(len(m.vertices) * 3); m.vertices.foreach_get('co', P); T = np.zeros(len(m.loop_triangles) * 3, int); m.loop_triangles.foreach_get('vertices', T); out = [P.reshape(-1, 3), T.reshape(-1, 3)]
    if uv: L = np.zeros(len(T), int); m.loop_triangles.foreach_get('loops', L); U = np.zeros(len(m.loops) * 2); m.uv_layers[0].data.foreach_get('uv', U); out.append(U.reshape(-1, 2)[L].reshape(-1, 3, 2))
    return out


def reduce(P, F, triangles, weight=None, factor=1.0, UV=None, fine=False):
    """Collapses edges until `triangles` are left. Where `weight` is high, more stay."""
    o = thing('r', P, F, UV); m = o.modifiers.new('d', 'DECIMATE'); m.ratio = triangles / len(F)
    if weight is not None:
        g = o.vertex_groups.new(name='w'); n = 20000 if fine else 50; q = np.round(np.clip(1 - weight, 0, 1) * n).astype(int)
        for v in np.unique(q): g.add(np.flatnonzero(q == v).tolist(), v / n, 'REPLACE')
        m.vertex_group = 'w'; m.vertex_group_factor = factor
    out = read(o, UV is not None); bpy.data.objects.remove(o); return out


class Nearest:
    """Values of the sculpture at the places of another mesh."""
    def __init__(self, P, F, share=1): self.P, self.F, self.tree = P, F, BVHTree.FromPolygons([tuple(p) for p in P], F.tolist())
    def __call__(self, Q, *fields, N=None):
        out = [np.zeros((len(Q), f.shape[1])) for f in fields]
        for i, q in enumerate(Q):
            at, n, t, _ = self.tree.find_nearest(Vector(q))
            if N is not None and n.dot(Vector(N[i])) < 0:   # the other side of a thin cloth
                for a2, n2, t2, _ in sorted(self.tree.find_nearest_range(Vector(q), .012), key=lambda h: h[3]):
                    if n2.dot(Vector(N[i])) > .2: at, t = a2, t2; break
            a, b, c = self.P[self.F[t]]; w = np.linalg.lstsq(np.stack([a - c, b - c], 1), np.array(at) - c, rcond=None)[0]; w = np.clip([w[0], w[1], 1 - w[0] - w[1]], 0, 1); w /= w.sum()
            for o, f in zip(out, fields): o[i] = w @ f[self.F[t]]
        return out


def seen(P, F, rays=48, reach=.35):
    """How open to the world each triangle is, 0…1."""
    t = BVHTree.FromPolygons([tuple(p) for p in P], F.tolist()); c = P[F].mean(1); n = figura.unit(malha.cross(P, F)); k = np.arange(rays) + .5; z = 1 - k / rays; a = k * 2.399963; r = np.sqrt(1 - z * z); D = np.stack([r * np.cos(a), r * np.sin(a), z], 1); out = np.zeros(len(F))
    for i in range(len(F)):
        u = np.cross(n[i], [0, 1, 0] if abs(n[i][1]) < .9 else [1, 0, 0]); u /= np.linalg.norm(u) + 1e-12; b = np.cross(n[i], u); o = Vector(c[i] + n[i] * .002)
        out[i] = sum(t.ray_cast(o, Vector(q), reach)[0] is None for q in D @ np.stack([u, b, n[i]]))
    return out / rays


def charts(P, F, label, count, fixed, seed=3, rounds=9):
    """Pieces of the surface that lie almost flat: they grow from seeds, dear where the surface turns away or the material changes. `fixed` faces are one piece each value > 0."""
    n = len(F); c = P[F].mean(1); u = figura.unit(malha.cross(P, F)); a = malha.area(P, F); E = np.sort(np.concatenate([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]]), 1); f = np.tile(np.arange(n), 3); o = np.lexsort((E[:, 1], E[:, 0])); E, f = E[o], f[o]; same = (E[1:] == E[:-1]).all(1); p, q = f[:-1][same], f[1:][same]; near = [[] for _ in range(n)]
    for x, y in zip(p.tolist(), q.tolist()): near[x].append(y); near[y].append(x)
    rng = np.random.default_rng(seed); free = np.flatnonzero(fixed == 0); special = [s for s in np.unique(fixed) if s > 0]
    # Seeds far from each other, counting a turned face as far away.
    X = np.concatenate([c, u * .12], 1); seeds = [free[rng.integers(len(free))]]; d = np.linalg.norm(X - X[seeds[0]], axis=1); d[fixed > 0] = 0
    for _ in range(count - 1): s = int(np.argmax(d)); seeds.append(s); d = np.minimum(d, np.linalg.norm(X - X[s], axis=1)); d[fixed > 0] = 0
    way = u[seeds].copy()
    for r in range(rounds):
        own = np.where(fixed > 0, count + fixed, -1); cost = np.full(n, np.inf); heap = [(0.0, s, k) for k, s in enumerate(seeds)]
        while heap:
            g, i, k = heapq.heappop(heap)
            if own[i] >= 0: continue
            own[i] = k; cost[i] = g
            for j in near[i]:
                if own[j] >= 0: continue
                turn = 1 - float(u[j] @ way[k])
                if turn > 1.05: continue
                heapq.heappush(heap, (g + float(np.linalg.norm(c[j] - c[i])) * (1 + 9 * turn * turn + (6 if label[i] != label[j] else 0)), j, k))
        left = np.flatnonzero(own < 0)   # what nobody could take starts pieces of its own
        while len(left):
            k = len(seeds); seeds.append(int(left[0])); way = np.concatenate([way, u[left[:1]]]); stack = [int(left[0])]; own[left[0]] = 1000 + k
            while stack:
                i = stack.pop()
                for j in near[i]:
                    if own[j] < 0 and u[j] @ way[k] > -.05: own[j] = 1000 + k; stack.append(j)
            left = np.flatnonzero(own < 0)
        own = np.where(own >= 1000, own - 1000, own)
        if r == rounds - 1: break
        ks = np.unique(own[fixed == 0]); new = []
        for k in ks:
            i = np.flatnonzero((own == k) & (fixed == 0)); w = figura.unit((u[i] * a[i, None]).sum(0)); m = (c[i] * a[i, None]).sum(0) / a[i].sum(); new.append((int(i[np.argmin(np.linalg.norm(c[i] - m, axis=1) + .1 * (1 - u[i] @ w))]), w))
        seeds = [s for s, _ in new]; way = np.array([w for _, w in new]); count = len(seeds)
    return own


def fewer(P, F, chart, fixed, least=70):
    """Small pieces join the neighbour with which they share most, as long as nothing folds over."""
    E = np.sort(np.concatenate([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]]), 1); f = np.tile(np.arange(len(F)), 3); o = np.lexsort((E[:, 1], E[:, 0])); E, f = E[o], f[o]; same = (E[1:] == E[:-1]).all(1); p, q = f[:-1][same], f[1:][same]; L = np.linalg.norm(P[E[:-1][same, 0]] - P[E[:-1][same, 1]], axis=1); c = malha.cross(P, F); u = figura.unit(c); held = set(np.unique(chart[fixed > 0]).tolist()); chart = chart.copy(); tried = set()
    while True:
        k, n = np.unique(chart, return_counts=True); small = [(m, x) for x, m in zip(k.tolist(), n.tolist()) if m < least and x not in held and (x, m) not in tried]
        if not small: return np.unique(chart, return_inverse=True)[1]
        m, x = min(small); a, b = chart[p], chart[q]; on = (a == x) != (b == x); other = np.where(a[on] == x, b[on], a[on]); best = sorted(((L[on][other == y].sum(), y) for y in np.unique(other).tolist() if y not in held), reverse=True); mine = u[chart == x]; done = False
        for _, y in best:
            both = figura.unit(c[(chart == x) | (chart == y)].sum(0))
            if np.percentile(mine @ both, 10) > -.25: chart[chart == x] = y; done = True; break
        if not done: tried.add((x, m))


def grown(F, allowed, start):
    """The allowed triangles that hang together with `start`."""
    on = np.zeros(F.max() + 1, bool); on[F[start]] = True
    while True:
        t = allowed & on[F].any(1); more = on.copy(); more[F[t]] = True
        if (more == on).all(): return np.flatnonzero(t)
        on = more


def layout(P, F, chart, density, size=4096, margin=4):
    """Flattens each piece, gives it its share of the picture and packs them all. UV with v upwards, as Blender has it."""
    o = thing('u', P, F); bpy.context.view_layer.objects.active = o; o.select_set(True); m = o.data; m.uv_layers.new(name='uv'); bm = bmesh.new(); bm.from_mesh(m); bm.faces.ensure_lookup_table()
    for e in bm.edges: k = {chart[f.index] for f in e.link_faces}; e.seam = len(k) > 1 or len(e.link_faces) != 2
    for f in bm.faces: f.select = True
    bm.to_mesh(m); bm.free(); bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.uv.unwrap(method='ANGLE_BASED', fill_holes=True, margin=.001); bpy.ops.uv.minimize_stretch(iterations=30); bpy.ops.object.mode_set(mode='OBJECT')
    U = np.zeros(len(m.loops) * 2); m.uv_layers['uv'].data.foreach_get('uv', U); U = U.reshape(-1, 3, 2); a = malha.area(P, F); d1, d2 = U[:, 1] - U[:, 0], U[:, 2] - U[:, 0]; b = np.abs(d1[:, 0] * d2[:, 1] - d1[:, 1] * d2[:, 0]) / 2
    for k in np.unique(chart): i = chart == k; U[i] = (U[i] - U[i].mean((0, 1))) * np.sqrt(a[i].sum() / max(b[i].sum(), 1e-12)) * np.sqrt((density[i] ** 2 * a[i]).sum() / a[i].sum()) + [k * 3.0, 0]
    m.uv_layers['uv'].data.foreach_set('uv', U.reshape(-1)); bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.uv.select_all(action='SELECT'); bpy.ops.uv.pack_islands(rotate=True, rotate_method='ANY', scale=True, merge_overlap=False, margin_method='FRACTION', margin=margin / size, shape_method='CONCAVE'); bpy.ops.object.mode_set(mode='OBJECT')
    m.uv_layers['uv'].data.foreach_get('uv', U.reshape(-1)); V = np.zeros(U.size); m.uv_layers['uv'].data.foreach_get('uv', V); U = V.reshape(-1, 3, 2); bpy.data.objects.remove(o); d1, d2 = U[:, 1] - U[:, 0], U[:, 2] - U[:, 0]; b = np.abs(d1[:, 0] * d2[:, 1] - d1[:, 1] * d2[:, 0]) / 2
    print('PEÇAS', len(np.unique(chart)), 'uso', b.sum().round(3), 'texel mm', {k: float((np.sqrt(a[i].sum() / b[i].sum()) / size * 1000).round(2)) for k, i in dict(tudo=density > 0, rosto=density >= density.max() * .99).items()}); return U


def split(P, F, UV, *more):
    """A vertex for each place of the picture."""
    key = np.concatenate([F.reshape(-1, 1).astype(float), np.round(UV.reshape(-1, 2), 6)], 1); _, first, back = np.unique(key, axis=0, return_index=True, return_inverse=True); at = F.reshape(-1)[first]; return P[at], UV.reshape(-1, 2)[first], back.reshape(-1, 3), at


if __name__ == '__main__':
    who, folder = sys.argv[sys.argv.index('--') + 1:][:2]; e = elenco.CAST[who]; d = np.load(os.path.join(folder, f'{who}-vestido.npz')); bpy.ops.wm.read_factory_settings(use_empty=True)
    H, HF, W, face, beard = d['P'], d['F'], d['W'], d['face'], d['beard']; x, y, z = H.T
    # Fine strands stay in the picture: the triangles follow the locks. Then each part gets the share of the triangles that the list asks for.
    net = malha.Net(HF, len(H)); soft = net.smooth(H, 10, .5, np.clip(W[:, 1] - face, 0, 1)); part = np.zeros(len(H), int); part[(W[:, 0] > .5) & (np.abs(x) > e.wrist - .02)] = 3; part[y < .13] = 4; part[W[:, 1] > .5] = 2; part[face > .5] = 1; keep = np.array([.1, .16, .13, .13, .1]); near = Nearest(H, HF)
    aim = np.array([1 - sum(e.share), *e.share])
    for r in range(14):
        P, F = reduce(soft, HF, e.triangles, keep[part], 1.0); t = near.tree; own = np.array([part[HF[t.find_nearest(Vector(p))[2]][0]] for p in P[F].mean(1)]); have = np.bincount(own, minlength=5) / len(F)
        print("  ", (have * len(F)).astype(int).tolist(), keep.round(3).tolist())
        if np.abs(have / aim - 1).max() < .12: break
        keep = np.clip(1 - (1 - keep) * (np.maximum(have, 1e-3) / aim) ** .06, 0, .97)
    print('PERTO', len(P), 'v', len(F), 't', 'corpo, rosto, cabelo, mãos, pés', (have * len(F)).astype(int).tolist(), keep.round(2).tolist()); n0 = malha.normals(P, F); QW, Qf, Qb = near(P, W, face[:, None], beard[:, None], N=n0)
    a = malha.area(P, F)
    label = QW[F].mean(1).argmax(1); one = Qf[F, 0].mean(1) > .5; label[one] = 0; open_ = seen(P, F); fixed = np.zeros(len(F), int); u = figura.unit(malha.cross(P, F)); c = P[F].mean(1)
    # The face is one piece, without a seam: what looks to the front there and hangs together.
    front = one & (u[:, 2] * e.front > -.15); fixed[grown(F, front, np.flatnonzero(front)[np.argmax(c[front, 2] * e.front)])] = 1
    chart = fewer(P, F, charts(P, F, label, e.pieces, fixed), fixed)
    density = np.where(fixed > 0, 3.3, np.where(label == 1, 1.75, np.where((label == 0) & (np.abs(c[:, 0]) > e.wrist - .02), 1.5, 1.0))); density = density * (.35 + .65 * step(open_, .04, .3)) * np.where((c[:, 1] < .02) & (u[:, 1] < -.7), .4, 1)
    U = layout(P, F, chart, density); print('VÉRTICES', len(split(P, F, U)[0])); np.savez(os.path.join(folder, f'{who}-perto.npz'), P=P, F=F, UV=U, chart=chart, W=QW, face=Qf[:, 0], beard=Qb[:, 0], open=open_)
