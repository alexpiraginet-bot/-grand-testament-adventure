"""Contact sheet of finished pieces, with the scanned pictures of the app. `-- PARTS.npz OUT.png PICTURES [filter] [columns]`. Cycles on the CPU."""
import os, re, sys; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from base import *

DYES = {'Feira / toldo': 0xb5443a, 'Feira / toldo 2': 0xd9a441, 'Feira / toldo 3': 0x3f6f8f}


def load(path):
    z, out = np.load(path), {}
    for k in z.files:
        i, f = k.split('|'); out.setdefault(int(i), {})[f] = z[k]
    for p in out.values(): p['name'], p['material'], p['casts'] = str(p['name']), str(p['material']), bool(p['casts'])
    return [out[i] for i in sorted(out)]


import warnings; warnings.filterwarnings('ignore', category=DeprecationWarning)


def material(kind, pictures, dye=None):
    key = kind + str(dye); m = bpy.data.materials.get(key)
    if m: return m
    m = bpy.data.materials.new(key); m.use_nodes = True; t = m.node_tree; b = t.nodes['Principled BSDF']; b.inputs['Roughness'].default_value = .9
    c = t.nodes.new('ShaderNodeVertexColor'); c.layer_name = 'cor'; mul = t.nodes.new('ShaderNodeMix'); mul.data_type = 'RGBA'; mul.blend_type = 'MULTIPLY'; mul.inputs[0].default_value = 1; mul.clamp_result = False
    file = {'wood': 'rough-wood-map.png', 'wicker': 'reed-map.png', 'basalt': 'paving-map.png', 'rock': 'earth-map.png', 'fabric': 'linho.png', 'jute': 'juta.png', 'twine': 'malha.png'}[kind]
    if os.path.exists(os.path.join(pictures, file)):
        i = t.nodes.new('ShaderNodeTexImage'); i.image = bpy.data.images.load(os.path.join(pictures, file), check_existing=True); t.links.new(i.outputs[0], mul.inputs[6])
        if kind == 'twine':
            cut = t.nodes.new('ShaderNodeMath'); cut.operation = 'GREATER_THAN'; cut.inputs[1].default_value = .5; t.links.new(i.outputs[1], cut.inputs[0]); t.links.new(cut.outputs[0], b.inputs['Alpha'])
    else: mul.inputs[6].default_value = (.7, .7, .7, 1)
    t.links.new(c.outputs[0], mul.inputs[7]); last = mul.outputs[2]
    if dye:
        d = t.nodes.new('ShaderNodeMix'); d.data_type = 'RGBA'; d.blend_type = 'MULTIPLY'; d.inputs[0].default_value = 1; d.inputs[7].default_value = (*lin(dye), 1); t.links.new(last, d.inputs[6]); last = d.outputs[2]
    t.links.new(last, b.inputs['Base Color'])
    n = os.path.join(pictures, 'earth-normalMap.png' if kind == 'rock' else 'paving-normalMap.png')
    if kind in ('basalt', 'rock') and os.path.exists(n):
        i = t.nodes.new('ShaderNodeTexImage'); i.image = bpy.data.images.load(n, check_existing=True); i.image.colorspace_settings.name = 'Non-Color'
        q = t.nodes.new('ShaderNodeNormalMap'); q.inputs[0].default_value = .9; t.links.new(i.outputs[0], q.inputs[1]); t.links.new(q.outputs[0], b.inputs['Normal'])
    return m


def show(p, at, pictures):
    P = p['P'] + at; o = thing(p['name'], P, p['F'], p['UV']); m = o.data
    c = m.attributes.new('cor', 'FLOAT_COLOR', 'POINT'); c.data.foreach_set('color', np.concatenate([p['C'], np.ones((len(P), 1))], 1).astype(np.float32).reshape(-1))
    m.normals_split_custom_set_from_vertices(to_blender(p['N']).tolist()); m.materials.append(material(p['material'], pictures, DYES.get(p['name'].replace(' longe', '')))); return o


def sheet(pieces, out, pictures, columns, samples=48, high=.42, turn=-.5):
    clear(); s = bpy.context.scene; groups = {}
    for p in pieces: groups.setdefault(p.get('with', p['name']), []).append(p)
    # Every piece has a cell of the same width; the rows are as far apart as their height asks for.
    n, span = min(columns, len(groups)), {k: np.ptp(np.concatenate([p['P'] for p in g]), axis=0) for k, g in groups.items()}; cell, z, at, tops = 1.0, 0.0, {}, []
    keys = list(groups)
    for r in range(0, len(keys), n):
        row = keys[r:r + n]; f = {k: .86 / max(math.hypot(span[k][0], span[k][2]), span[k][1]) for k in row}; high_ = max(span[k][1] * f[k] for k in row); deep = max(math.hypot(span[k][0], span[k][2]) * f[k] for k in row)
        z += (high_ * math.cos(high)) / math.sin(high) + deep / 2; at.update({k: (i - (n - 1) / 2, z, f[k]) for i, k in enumerate(row)}); tops.append((z, high_, deep)); z += deep / 2 + .16
    for k, g in groups.items():
        all_ = np.concatenate([p['P'] for p in g]); mid = (all_.min(0) + all_.max(0)) / 2; low = all_.min(0)[1]; x, d, f = at[k]
        for p in g:
            q = dict(p); c, m = math.cos(turn), math.sin(turn); R = np.array([[c, 0, m], [0, 1, 0], [-m, 0, c]]); q['P'] = ((p['P'] - [mid[0], low, mid[2]]) * f) @ R.T; q['N'] = p['N'] @ R.T
            show(q, np.array([x, 0, d]), pictures)
    e = cell * 40; g = thing('chao', [[-e, 0, -e], [e, 0, -e], [e, 0, e], [-e, 0, e]], [[0, 3, 2], [0, 2, 1]]); m = bpy.data.materials.new('chao'); m.use_nodes = True
    m.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (.36, .29, .2, 1); m.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value = 1; g.data.materials.append(m)
    w = bpy.data.worlds.new('ceu'); s.world = w; w.use_nodes = True; w.node_tree.nodes['Background'].inputs[0].default_value = (.5, .66, .95, 1); w.node_tree.nodes['Background'].inputs[1].default_value = .75
    l = bpy.data.lights.new('sol', 'SUN'); l.energy = 4.2; l.angle = .01; l.color = (1, .88, .7); o = bpy.data.objects.new('sol', l); s.collection.objects.link(o); o.rotation_euler = (.85, .12, .75)
    W = n * 1.0; c = bpy.data.cameras.new('c'); c.type = 'ORTHO'; o = bpy.data.objects.new('c', c); s.collection.objects.link(o); s.camera = o
    up = tops[0][1] * math.cos(high) - (tops[0][0] - tops[0][2] / 2) * math.sin(high) + .06; down = -(tops[-1][0] + tops[-1][2] / 2) * math.sin(high) - .05; mid = np.array([0, (up + down) / 2 * math.cos(high), -(up + down) / 2 * math.sin(high)]); d = np.array([0, math.sin(high), math.cos(high)]) * cell * 30; o.location = to_blender((mid + d)[None])[0]; o.rotation_euler = (math.pi / 2 - high, 0, 0); c.clip_end = cell * 100
    tall = up - down; r = s.render; r.engine = 'CYCLES'; s.cycles.device = 'CPU'; s.cycles.samples = samples; s.cycles.use_denoising = True; s.cycles.max_bounces = 4; s.cycles.transparent_max_bounces = 16; s.cycles.seed = 1
    r.resolution_x = 1600; r.resolution_y = int(1600 * tall / W); c.ortho_scale = max(W, tall); s.view_settings.view_transform = 'AgX'; r.filepath = out; bpy.ops.render.render(write_still=True)
    print('FOLHA', out, [k for k in groups])


if __name__ == '__main__':
    a = wanted(); pieces = [p for f in a[0].split(',') for p in load(f)]
    if len(a) > 3 and a[3]: pieces = [p for p in pieces if re.search(a[3], p['name'])]
    for p in pieces:
        n = p['name'].replace(' longe', '')
        if 'prensa' in n: p['with'] = 'prensa'
        if n in ('Feira / malha do monte', 'Feira / boias do monte', 'Feira / monte de rede'): p['with'] = 'monte' + (' longe' if 'longe' in p['name'] else '')
    sheet(pieces, a[1], a[2], int(a[4]) if len(a) > 4 else 4)
