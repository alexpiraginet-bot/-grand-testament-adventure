"""The far version of a figure made from an old mesh: the finished near mesh with fewer triangles and the same layout of the picture, so that its 1024 pictures serve as they are.
`blender -b --factory-startup -t 10 -P longe.py -- FIGURE FOLDER [triangles]`"""
import os, shutil, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import numpy as np
from mathutils.kdtree import KDTree


def fewer(P, F, UV, W, wanted):
    """Collapses edges. Hands, face and hair keep a larger share: `W` is what each place is made of (skin, hair, tunic, mantle, rope, leather)."""
    m = bpy.data.meshes.new('n'); m.from_pydata(P.tolist(), [], F.tolist()); l = m.uv_layers.new(name='uv'); l.data.foreach_set('uv', UV.reshape(-1).astype(np.float32)); o = bpy.data.objects.new('n', m); bpy.context.scene.collection.objects.link(o)
    g = o.vertex_groups.new(name='keep'); share = np.clip(.35 * W[:, 0] + .45 * W[:, 1] + .15 * W[:, 5], 0, 1)
    for i, v in enumerate(share): g.add([i], float(v), 'REPLACE')
    d = o.modifiers.new('d', 'DECIMATE'); d.decimate_type = 'COLLAPSE'; d.ratio = wanted / len(F); d.use_collapse_triangulate = True; d.vertex_group = 'keep'; d.invert_vertex_group = True; d.vertex_group_factor = .6
    e = o.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh(); Q = np.zeros(len(e.vertices) * 3); e.vertices.foreach_get('co', Q); assert all(len(p.vertices) == 3 for p in e.polygons); T = np.zeros(len(e.polygons) * 3, int); e.loops.foreach_get('vertex_index', T); U = np.zeros(len(e.loops) * 2); e.uv_layers[0].data.foreach_get('uv', U); return Q.reshape(-1, 3), T.reshape(-1, 3), U.reshape(-1, 3, 2)


if __name__ == '__main__':
    a = sys.argv[sys.argv.index('--') + 1:]; who, folder = a[:2]; wanted = int(a[2]) if len(a) > 2 else 6000; bpy.ops.wm.read_factory_settings(use_empty=True); d = np.load(os.path.join(folder, f'{who}-perto.npz')); P, F, UV = d['P'], d['F'], d['UV']
    Q, T, U = fewer(P, F, UV, d['W'], wanted); tree = KDTree(len(P)); [tree.insert(p, i) for i, p in enumerate(P)]; tree.balance(); near = np.array([tree.find(q)[1] for q in Q]); off = np.array([tree.find(q)[2] for q in Q])
    values = {k: d[k][near] for k in d.files if k not in ('P', 'F', 'UV', 'chart') and len(d[k].shape) and len(d[k]) == len(P)}; np.savez(os.path.join(folder, f'{who}-longe.npz'), P=Q, F=T, UV=U, **values)
    for k in ('colour', 'normal', 'orm'): shutil.copyfile(os.path.join(folder, f'{who}-1024-{k}.webp'), os.path.join(folder, f'{who}-longe-1024-{k}.webp'))
    print('LONGE', who, len(Q), 'v', len(T), 't, afastamento mm', (np.percentile(off, [50, 99, 100]) * 1000).round(1), sorted(values))
