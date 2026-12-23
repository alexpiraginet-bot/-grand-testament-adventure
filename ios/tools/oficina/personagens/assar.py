"""Carries everything that the sculpture knows to the picture of the game mesh: colour, slope, materials, fibres, place, openness. Only texels in use are kept.
`blender -b --factory-startup -t 10 -P assar.py -- FIGURE FOLDER [size]`"""
import os, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import numpy as np
import elenco, malha, ver
from reduzir import split


def attribute(m, name, v, domain='POINT'): a = m.attributes.new(name, 'FLOAT_VECTOR' if v.ndim == 2 else 'FLOAT', domain); a.data.foreach_set('vector' if v.ndim == 2 else 'value', v.astype(np.float32).reshape(-1))


def glow(name, make):
    """A material that only shines, with the colour that `make(tree)` gives."""
    m = bpy.data.materials.new(name); m.use_nodes = True; t = m.node_tree; t.nodes.clear(); o = t.nodes.new('ShaderNodeOutputMaterial'); e = t.nodes.new('ShaderNodeEmission'); t.links.new(e.outputs[0], o.inputs[0]); t.links.new(make(t), e.inputs[0]); return m


def named(name, shift=False):
    def make(t):
        a = t.nodes.new('ShaderNodeAttribute'); a.attribute_name = name
        if not shift: return a.outputs['Vector']
        k = t.nodes.new('ShaderNodeVectorMath'); k.operation = 'MULTIPLY_ADD'; k.inputs[1].default_value = k.inputs[2].default_value = (.5, .5, .5); t.links.new(a.outputs['Vector'], k.inputs[0]); return k.outputs[0]
    return make


def slope(t):
    g = t.nodes.new('ShaderNodeNewGeometry'); k = t.nodes.new('ShaderNodeVectorMath'); k.operation = 'MULTIPLY_ADD'; k.inputs[1].default_value = k.inputs[2].default_value = (.5, .5, .5); t.links.new(g.outputs['Normal'], k.inputs[0]); return k.outputs[0]


def openness(t):
    c = t.nodes.new('ShaderNodeCombineXYZ')
    for k, d in enumerate((.018, .09, .4)): a = t.nodes.new('ShaderNodeAmbientOcclusion'); a.only_local = True; a.samples = 8; a.inputs['Distance'].default_value = d; t.links.new(a.outputs['AO'], c.inputs[k])
    return c.outputs[0]


if __name__ == '__main__':
    a = sys.argv[sys.argv.index('--') + 1:]; who, folder = a[:2]; size = int(a[2]) if len(a) > 2 else 4096; e = elenco.CAST[who]; d, g = np.load(os.path.join(folder, f'{who}-vestido.npz')), np.load(os.path.join(folder, f'{who}-perto.npz')); s = ver.stage(); s.cycles.use_denoising = False
    def thing(name, P, F, uv):
        m = bpy.data.meshes.new(name); m.from_pydata(P.tolist(), [], F.tolist()); m.uv_layers.new(name='uv').data.foreach_set('uv', uv.reshape(-1)); m.polygons.foreach_set('use_smooth', np.ones(len(F), bool)); m.update(); o = bpy.data.objects.new(name, m); s.collection.objects.link(o); return o
    old = d['UV'].copy(); old[..., 1] = 1 - old[..., 1]; full = thing('full', d['P'], d['F'], old); near = thing('near', g['P'], g['F'], g['UV']); W = d['W']
    m = full.data; attribute(m, 'w1', W[:, :3]); attribute(m, 'w2', W[:, 3:]); attribute(m, 'more', np.stack([d['face'], d['beard'], d['beard'] * 0], 1)); attribute(m, 'flow', d['flow']); attribute(m, 'tunic', d['tunic']); attribute(m, 'mantle', d['mantle']); attribute(m, 'place', d['P']); m = near.data; attribute(m, 'which', np.repeat(np.arange(1, len(g['F']) + 1, dtype=np.float32)[:, None], 3, 1).repeat(3, 0), 'CORNER')
    N = malha.normals(g['P'], g['F']); attribute(near.data, 'mine', N); cage = thing('cage', g['P'] + N * (.004 + .007 * np.clip(g['W'][:, 1:2] * (1 - g['face'][:, None]), 0, 1)), g['F'], g['UV']); cage.hide_render = True
    picture = bpy.data.images.load(os.path.join(folder, next(f for f in os.listdir(folder) if f.startswith(who + '-colour-source')))); image = bpy.data.images.new('out', size, size, float_buffer=True, alpha=True); image.colorspace_settings.name = 'Non-Color'
    def old_colour(t): i = t.nodes.new('ShaderNodeTexImage'); i.image = picture; i.interpolation = 'Cubic'; u = t.nodes.new('ShaderNodeUVMap'); u.uv_map = 'uv'; t.links.new(u.outputs[0], i.inputs[0]); return i.outputs[0]
    target = bpy.data.materials.new('target'); target.use_nodes = True; n = target.node_tree.nodes.new('ShaderNodeTexImage'); n.image = image; target.node_tree.nodes.active = n; bake = s.render.bake; bake.margin = 0; bake.use_clear = True; out = {}; used = None
    def run(name, make, own=False, samples=2):
        global used
        t0 = time.time(); s.cycles.samples = samples; k = glow(name, make); bpy.ops.object.select_all(action='DESELECT'); image.pixels.foreach_set(np.zeros(size * size * 4, np.float32))
        if own: near.data.materials.clear(); near.data.materials.append(k); q = k.node_tree.nodes.new('ShaderNodeTexImage'); q.image = image; k.node_tree.nodes.active = q; near.select_set(True); bpy.context.view_layer.objects.active = near; full.hide_render = True; bpy.ops.object.bake(type='EMIT', margin=0, use_clear=True)
        else: full.hide_render = False; full.data.materials.clear(); full.data.materials.append(k); near.data.materials.clear(); near.data.materials.append(target); full.select_set(True); near.select_set(True); bpy.context.view_layer.objects.active = near; bpy.ops.object.bake(type='EMIT', use_selected_to_active=True, use_cage=True, cage_object='cage', max_ray_distance=.05, margin=0, use_clear=True)
        v = np.zeros(size * size * 4, np.float32); image.pixels.foreach_get(v); v = v.reshape(-1, 4)
        if used is None: used = np.flatnonzero(v[:, 0] > .5); out['used'] = used.astype(np.int32)
        out[name] = v[used, :3].copy(); print('PASSO', name, round(time.time() - t0, 1), 's', len(used))
    run('which', named('which'), True, 1); run('base', named('mine', True), True, 1); run('colour', old_colour); run('slope', slope); run('w1', named('w1')); run('w2', named('w2')); run('more', named('more')); run('flow', named('flow', True)); run('tunic', named('tunic')); run('mantle', named('mantle')); run('place', named('place')); run('open', openness, samples=6)
    # Rows go down from the top, as in the file.
    r, c = np.divmod(out['used'], size); out['used'] = ((size - 1 - r) * size + c).astype(np.int32); out['which'] = np.round(out['which'][:, 0]).astype(np.int32) - 1
    for k, v in out.items(): np.save(os.path.join(folder, f'{who}-assado-{k}.npy'), v)
    print('ASSADO', size)
