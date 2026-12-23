"""Carries colour, relief, roughness and materials from the full figure to the picture of one level, and paints what the source did not have: eyeballs and shins.
`blender -b --factory-startup -t 10 -P assar_nivel.py -- FOLDER NAME LEVEL [side]` writes NAME-LEVEL-SIDE-{colour,normal,orm}.webp, also at half the side while it is over 1024."""
import json, os, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
from mathutils.kdtree import KDTree
import numpy as np
import figura, malha, ver
from assar import attribute, glow, named, openness
from malha import step
from niveis import SOURCE
from pintar import LUM, Sheet, fit, halve, lattice, save, spread
from preparar import BALL


def bake(folder, name, kind, size, L):
    d, g = np.load(os.path.join(folder, f'{name}-preparado-{SOURCE[kind]}.npz')), np.load(os.path.join(folder, f'{name}-nivel-{kind}.npz')); s = ver.stage(); s.cycles.use_denoising = False; s.cycles.use_auto_tile = False; u = L['height'] / 1.78
    def thing(tag, P, F, uv, N=None):
        m = bpy.data.meshes.new(tag); m.from_pydata(P.tolist(), [], F.tolist()); m.uv_layers.new(name='uv').data.foreach_set('uv', uv.reshape(-1)); m.polygons.foreach_set('use_smooth', np.ones(len(F), bool)); m.update()
        if N is not None: m.normals_split_custom_set(N.reshape(-1, 3).tolist())
        o = bpy.data.objects.new(tag, m); s.collection.objects.link(o); return o
    # The normals of the file are the ground on which its relief was made; new parts have their own.
    P, F, own = d['P'], d['F'], d['own']; n = malha.normals(P, F); N = d['N'].copy(); fresh = (own[F].max(1) > .3) | (np.linalg.norm(N, axis=2).min(1) < .5); N[fresh] = n[F[fresh]]; eyes = np.array(L['face']['eyes']); near = np.min([np.linalg.norm(P - e, axis=1) for e in eyes], 0) < .026 * u
    if kind == 'perto': k = near[F].any(1); N[k] = n[F[k]]
    uv = d['UV'].copy(); uv[..., 1] = 1 - uv[..., 1]; full = thing('full', P, F, uv, N); body = g['ball'] == 0; BF = g['F'][body]; low = thing('near', g['P'], g['F'], g['UV']); m = full.data; W = d['W']; attribute(m, 'w1', W[:, :3]); attribute(m, 'w2', W[:, 3:]); attribute(m, 'more', np.stack([d['face'], d['beard'], own], 1)); attribute(m, 'tint', d['tint']); attribute(m, 'calm', borrowed(d, L, u)); attribute(m, 'new', np.maximum(np.minimum(own, 1), d['dim'] if 'dim' in d else 0)); m = low.data
    attribute(m, 'which', np.repeat(np.arange(1, len(g['F']) + 1, dtype=np.float32)[:, None], 3, 1).repeat(3, 0), 'CORNER'); NL = malha.normals(g['P'], g['F']); attribute(m, 'mine', NL); attribute(m, 'spot', g['P'])
    thin = np.clip(g['W'][:, 1] * (1 - g['face']), 0, 1); far = dict(perto=.003, medio=.006, longe=.014)[kind]; cage = thing('cage', g['P'] + NL * (far + (far + .004) * thin)[:, None] * u, g['F'], g['UV']); cage.hide_render = True
    pictures = {k: bpy.data.images.load(os.path.join(folder, L['maps'][k])) for k in ('colour', 'normal', 'orm')}
    for k in ('normal', 'orm'): pictures[k].colorspace_settings.name = 'Non-Color'
    def tex(t, k): i = t.nodes.new('ShaderNodeTexImage'); i.image = pictures[k]; i.interpolation = 'Cubic' if k == 'colour' else 'Linear'; q = t.nodes.new('ShaderNodeUVMap'); q.uv_map = 'uv'; t.links.new(q.outputs[0], i.inputs[0]); return i.outputs[0]
    def fresh_(t): a = t.nodes.new('ShaderNodeAttribute'); a.attribute_name = 'new'; return a.outputs['Fac']
    def mixed(t, a, b): x = t.nodes.new('ShaderNodeMix'); x.data_type = 'RGBA'; t.links.new(fresh_(t), x.inputs[0]); t.links.new(a, x.inputs[6]); t.links.new(b, x.inputs[7]); return x.outputs[2]
    def attr(t, k): a = t.nodes.new('ShaderNodeAttribute'); a.attribute_name = k; return a.outputs['Vector']
    def colour(t): return mixed(t, tex(t, 'colour'), attr(t, 'tint'))
    def slope(t):
        q = t.nodes.new('ShaderNodeNormalMap'); q.uv_map = 'uv'; t.links.new(tex(t, 'normal'), q.inputs[1]); e = t.nodes.new('ShaderNodeNewGeometry'); k = t.nodes.new('ShaderNodeVectorMath'); k.operation = 'MULTIPLY_ADD'; k.inputs[1].default_value = k.inputs[2].default_value = (.5, .5, .5); t.links.new(mixed(t, q.outputs[0], e.outputs['Normal']), k.inputs[0]); return k.outputs[0]
    image = bpy.data.images.new('out', size, size, float_buffer=True, alpha=True); image.colorspace_settings.name = 'Non-Color'; target = bpy.data.materials.new('target'); target.use_nodes = True; q = target.node_tree.nodes.new('ShaderNodeTexImage'); q.image = image; target.node_tree.nodes.active = q; out = {}; used = None
    def run(tag, make, own_=False, samples=2):
        nonlocal used
        t0 = time.time(); s.cycles.samples = samples; k = glow(tag, make); bpy.ops.object.select_all(action='DESELECT'); image.pixels.foreach_set(np.zeros(size * size * 4, np.float32)); full.hide_render = own_; low.data.materials.clear()
        if own_: low.data.materials.append(k); q = k.node_tree.nodes.new('ShaderNodeTexImage'); q.image = image; k.node_tree.nodes.active = q; low.select_set(True); bpy.context.view_layer.objects.active = low; bpy.ops.object.bake(type='EMIT', margin=0, use_clear=True)
        else: full.data.materials.clear(); full.data.materials.append(k); low.data.materials.append(target); full.select_set(True); low.select_set(True); bpy.context.view_layer.objects.active = low; bpy.ops.object.bake(type='EMIT', use_selected_to_active=True, use_cage=True, cage_object='cage', max_ray_distance=.03 if kind == 'perto' else .05, margin=0, use_clear=True)
        v = np.zeros(size * size * 4, np.float32); image.pixels.foreach_get(v); v = v.reshape(-1, 4)
        if used is None: used = np.flatnonzero(v[:, 0] > .5); out['used'] = used.astype(np.int32)
        out[tag] = v[used, :3].copy(); print('PASSO', tag, round(time.time() - t0, 1), 's', len(used))
    run('which', named('which'), True, 1); run('base', named('mine', True), True, 1); run('spot', named('spot'), True, 1); run('colour', colour); run('slope', slope); run('orm', lambda t: tex(t, 'orm')); run('w1', named('w1')); run('w2', named('w2')); run('more', named('more')); run('calm', named('calm')); run('open', openness, samples=6)
    r, c = np.divmod(out['used'], size); out['used'] = ((size - 1 - r) * size + c).astype(np.int32); out['which'] = np.round(out['which'][:, 0]).astype(np.int32) - 1; return out, g


def eye(X, center, L, k, u):
    """Colour, roughness, relief of an eyeball. `X` places on it, seen in the direction of the gaze (+z)."""
    d = (X - center) / u; r = np.hypot(d[:, 0], d[:, 1]); r = np.where(d[:, 2] > 0, r, .0145 + (.0145 - r)); a = np.arctan2(d[:, 1], d[:, 0]); iris, pupil, soft = .0060, .0022, .00020; base = np.asarray(L['face']['iris'][k]); lum = base @ LUM; base = base * np.clip(.055 / max(lum, 1e-3), .55, 1.3)
    fibre = lattice(a * 14, r * 900, 21) * .5 + lattice(a * 34, r * 500, 22) * .4; q = step(r, iris * .40, iris * .95); col = base[None] * (1 + fibre[:, None] * .45) * (1.5 - .75 * q)[:, None]; col = col * (1 - .75 * np.exp(-((r - iris * .98) / .00055) ** 2))[:, None]; col = col * (1 - step(r, pupil + soft, pupil - soft))[:, None] + .003
    veins = np.maximum(lattice(a * 9 + lattice(r * 700, a * 3, 31) * .8, r * 260, 32) - .45, 0) * step(r, .0085, .0125); white = np.array([.56, .50, .45])[None] * (1 - .26 * step(r, .0075, .0135))[:, None]; white = white * np.exp(-veins[:, None] * [.25, .9, .95]); m = step(r, iris + soft * 1.6, iris - soft * 1.6)[:, None]; col = white * (1 - m) + col * m; h = np.where(r < .0068, .00045 * np.sqrt(np.maximum(1 - (r / .0068) ** 2, 0)), 0) * u; spark = step(-np.hypot(d[:, 0] + .0021, (d[:, 1] - .0024) * 1.15), -.00105, -.00045)   # the sky in a wet eye: the engine has no light that sharp
    return np.clip(col + spark[:, None] * .55, 0, 1), np.full(len(X), .12), h


def borrowed(d, L, u):
    """The robe under an end of the mantle wears a picture from elsewhere, and the rim beside it was painted with the shadow of the edge. Says where dark lines (first) and red threads (second)
    are scraps: red only where no stripe goes on under that end."""
    P, end = d['P'], d['end'].astype(int); out = np.zeros((len(P), 3), np.float32); new = np.flatnonzero(end == 3)
    if len(new) == 0: return out
    tree = KDTree(len(new)); [tree.insert(P[i], k) for k, i in enumerate(new)]; tree.balance(); robe = (d['W'][:, 2] > .5) & ((end == 0) | (end == 3)); low, high = P[new, 1].min() - .04 * u, P[new, 1].max() + .04 * u; ends = {int(k): q for k, q in L['ends'].items()}
    for i in np.flatnonzero(robe & (P[:, 1] > low) & (P[:, 1] < high)):
        near = 1.0 if end[i] == 3 else float(np.clip(1.5 - tree.find(P[i])[2] / (.028 * u), 0, 1)); out[i] = [near, near * ends.get(1 if P[i, 2] < 0 else 2, {}).get('plain', False), 0]
    return out


def paint(A, g, L, kind, size):
    u = L['height'] / 1.78; s = Sheet(A['used'], A['which'], size); t = s.t; charts = g['chart'][t].astype(np.int32); P, F, UV = g['P'], g['F'], g['UV']; ball = g['ball'][t]; base = figura.unit(A['base'] * 2 - 1).astype(np.float32); slope = A['slope'].copy(); lost = (np.abs(A['w1']).sum(1) + np.abs(A['w2']).sum(1) < .05) & (ball == 0); rng = np.random.default_rng(7)
    print('PERDIDOS %', round(float(lost.mean() * 100), 3))
    # Where two cloths lie millimetres apart a ray may meet the other one: a tunic with the shade of the mantle, a mantle with a cream edge. What the triangle is made of decides, and a wrong
    # hit is filled from the same cloth beside it.
    own_ = g['W'][F]; seen = np.maximum(np.concatenate([A['w1'], A['w2']], 1), 0); seen = seen / np.maximum(seen.sum(1, keepdims=True), 1e-6)
    for name_, at, wrong in (('túnica', own_[:, :, 2].min(1) > .6, seen[:, 3] > .3), ('manto', own_[:, :, 3].min(1) > .6, seen[:, 3] < .7)):
        at = at[t] & (ball == 0); wrong = at & wrong & ~lost; print('CORES TROCADAS', name_, '%', round(float(100 * wrong.sum() / max(at.sum(), 1)), 2))
        if not wrong.any(): continue
        A['slope'][wrong] = A['base'][wrong]; ok = (at & ~wrong & ~lost).astype(np.float32); left = wrong.copy(); scale = size / 4096
        for r in (3, 9, 27, 81, 200):
            r = max(1, int(r * scale)); m = s.blur(ok, r); fill = left & (m > .03)
            for k in ('colour', 'orm', 'w1', 'w2', 'more', 'open'): v = s.blur(A[k] * ok[:, None], r) / np.maximum(m, 1e-6)[:, None]; A[k][fill] = v[fill]
            left &= ~fill
            if not left.any(): break
    slope = A['slope'].copy()
    if lost.any():   # texels whose ray met nothing
        for k in ('colour', 'orm', 'w1', 'w2', 'more', 'open', 'slope'):
            ok = (~lost).astype(np.float32); v = A[k]
            for r in (2, 6, 18): m = s.blur(ok, r); q = s.blur(v * ok[:, None], r) / np.maximum(m, 1e-6)[:, None]; fill = (ok < .5) & (m > .02); v = np.where(fill[:, None], q, v); ok = np.where(fill, 1, ok).astype(np.float32)
            A[k] = v
        slope = A['slope']
    slope = figura.unit(slope * 2 - 1).astype(np.float32); W = np.maximum(np.concatenate([A['w1'], A['w2']], 1), 0); W[W.sum(1) < .05] = [0, 0, 1, 0, 0, 0]; W /= W.sum(1, keepdims=True); own = A['more'][:, 2]; bad = (slope * base).sum(1) < .12; slope[bad] = figura.unit(slope[bad] + base[bad] * (.35 - (slope[bad] * base[bad]).sum(1, keepdims=True)))
    q = P[F]; du = UV[:, 1] - UV[:, 0], UV[:, 2] - UV[:, 0]; det = du[0][:, 0] * du[1][:, 1] - du[0][:, 1] * du[1][:, 0]; det = np.where(np.abs(det) < 1e-14, 1e-14, det); e1, e2 = q[:, 1] - q[:, 0], q[:, 2] - q[:, 0]; T = (e1 * du[1][:, 1:] - e2 * du[0][:, 1:]) / det[:, None]; B = (e2 * du[0][:, :1] - e1 * du[1][:, :1]) / det[:, None]; mm = np.clip((np.linalg.norm(T, axis=1) + np.linalg.norm(B, axis=1)) / 2 / size, 1e-5, .02)[t].astype(np.float32)
    n = base; Tt = figura.unit(T[t] - n * (T[t] * n).sum(1, keepdims=True)).astype(np.float32); Bt = B[t] - n * (B[t] * n).sum(1, keepdims=True); Bt = figura.unit(Bt - Tt * (Bt * Tt).sum(1, keepdims=True)).astype(np.float32)
    # The relief of the skin has grains of millimetres that look like peel close by: the shape stays, the grain is halved.
    skin = np.clip(W[:, 0] * 1.4 - .3, 0, 1) * (own < .5) * (ball == 0)
    if (skin > .5).any(): wide = figura.unit(s.blur(slope, int(np.clip(.0028 * u / np.median(mm[skin > .5]), 2, 16)))).astype(np.float32); slope = figura.unit(slope * (1 - .5 * skin)[:, None] + wide * (.5 * skin)[:, None]).astype(np.float32)
    # Shade that was left in the colour: what follows the openness of the folds goes out, by half, and only from cloth.
    a1, a2, a3 = np.clip(s.blur(A['open'], 2), .05, 1).T; colour = np.clip(A['colour'], 1e-4, 1).astype(np.float32); keep = rng.random(len(t)) < .05; cloth = W[:, 2:5].sum(1); logs = np.stack([np.log(a1), np.log(a2)], 1); found = {}
    for k in (2, 3):
        w = W[keep, k] ** 2 + 1e-7
        if w.sum() < 400: continue
        c = np.clip(fit(np.log(colour[keep] @ LUM + 1e-5), logs[keep], w), 0, .8); found[k] = c.round(2).tolist(); colour = colour * np.exp(-np.clip(logs @ c, -.5, 0) * .55 * W[:, k])[:, None]
    print('LUZ PINTADA', found); orm = A['orm']; rough = orm[:, 1].copy(); h = np.zeros(len(t), np.float32); X = A['spot']
    # Where the sculpture is hidden its picture is black: the inside of the cloth gets the colour of that cloth, in shade.
    for k in (2, 3):
        w = W[:, k] * (W[:, k] > .8); near = colour[keep][w[keep] > 0]; bright = near[near.max(1) > .10]
        if len(bright) > 50: black = step(-s.blur(colour.max(1), 2), -.11, -.045) * step(W[:, k], .4, .8); colour = colour * (1 - black[:, None]) + (np.median(bright, 0) * .55).astype(np.float32) * black[:, None]
    # Scraps in the borrowed picture: thinner than a triangle, so they are told and replaced pixel by pixel, from the clean cloth around them.
    calm = A['calm'] * ((W[:, 2] > .5) & (ball == 0))[:, None]; at = calm[:, 0] > .1
    if at.sum() > 400:
        hue = np.log((colour[:, 0] + .01) / (colour[:, 1] + .01)); lum = colour @ LUM; tone, light = np.median(hue[at]), np.median(lum[at]); bad = np.maximum(calm[:, 0] * step(-lum, -light * .74, -light * .52), calm[:, 1] * step(hue, tone + .10, tone + .24)); r = max(2, int(.0016 * u / np.median(mm[at]))); bad = np.clip(s.blur(bad, r) * 3, 0, 1) * np.clip(calm[:, 0] * 3, 0, 1); ok = (1 - bad) * at; fill = np.repeat((np.median(colour[at & (bad < .05)], 0))[None], len(t), 0); print('RETALHOS LIMPOS %', round(float(bad[at].mean() * 100), 1))
        for q in (32, 12, 5): m = s.blur(ok, r * q // 2 + 1); v = s.blur(colour * ok[:, None], r * q // 2 + 1) / np.maximum(m, 1e-6)[:, None]; k = np.clip(m * 8 - .4, 0, 1)[:, None]; fill = fill * (1 - k) + v * k
        colour = (colour * (1 - bad[:, None]) + fill * (1 + .05 * lattice(X[:, 0] * 900, X[:, 1] * 260, 43))[:, None] * bad[:, None]).astype(np.float32)
    shin = step(own, .3, .8) * (own < 1.5) * (ball == 0); colour = colour * (1 + shin * (.05 * lattice(X[:, 0] * 160, X[:, 1] * 90 + X[:, 2] * 120, 41) + .04 * lattice(X[:, 0] * 500, X[:, 1] * 420, 42)))[:, None].astype(np.float32); rough = rough * (1 - shin) + .62 * shin
    wet = step(own, 1.5, 1.95) * (ball == 0); rough = rough * (1 - wet) + .30 * wet; ao = np.clip(a1 ** .6 * a2 ** .5 * a3 ** .28, .15, 1)
    for i in (1, 2):
        k = ball == i
        if not k.any(): continue
        c = np.array(L['balls'][i - 1]); col, r, hh = eye(X[k], c, L, i - 1, u); d = (X[k] - c) / u; shade = 1 - .55 * step(d[:, 1], .0012, .0056) - .18 * step(-d[:, 1], .0022, .0050) - .22 * step(np.abs(d[:, 0]), .0070, .0125); colour[k] = col * np.clip(shade, .3, 1)[:, None]; rough[k] = r; h[k] = hh; ao[k] = np.clip(shade, .4, 1); slope[k] = n[k]
    for k, lo, hi in ((0, .46, .74), (1, .50, .86), (2, .80, .98), (3, .80, .98), (4, .78, .97), (5, .55, .90)): rough = np.where((W[:, k] > .5) & (ball == 0) & (wet < .5), np.clip(rough, lo, hi), rough)
    dx = (h[s.near(1, 0, charts)] - h[s.near(-1, 0, charts)]) / 2 / mm; dy = (h[s.near(0, -1, charts)] - h[s.near(0, 1, charts)]) / 2 / mm; big = np.stack([(slope * Tt).sum(1), (slope * Bt).sum(1), (slope * n).sum(1)], 1); big[:, 2] = np.maximum(big[:, 2], .16); flat = figura.unit(big); normal = figura.unit(np.stack([flat[:, 0] / flat[:, 2] - np.clip(dx, -1.2, 1.2), flat[:, 1] / flat[:, 2] - np.clip(dy, -1.2, 1.2), np.ones(len(t))], 1)); mask = np.zeros(size * size, bool); mask[s.u] = True; mask = mask.reshape(size, size)
    print('CORES', {q: (malha.to_srgb((colour[keep] * v[keep, None]).sum(0) / max(v[keep].sum(), 1e-6)) * 255).astype(int).tolist() for q, v in dict(pele=W[:, 0], cabelo=W[:, 1], tunica=W[:, 2], manto=W[:, 3], corda=W[:, 4], couro=W[:, 5]).items()}, 'rugosidade', {q: round(float((rough[keep] * W[keep, k]).sum() / max(W[keep, k].sum(), 1e-6)), 2) for k, q in enumerate(('pele', 'cabelo', 'tunica', 'manto', 'corda', 'couro'))})
    return [spread(s.full(v.astype(np.float32)), mask) for v in (np.clip(colour, 0, 1), normal, np.stack([ao, np.clip(rough, .06, 1), np.zeros(len(t))], 1))]


if __name__ == '__main__':
    sys.stdout.reconfigure(line_buffering=True)
    a = sys.argv[sys.argv.index('--') + 1:]; folder, name, kind = os.path.abspath(a[0]), a[1], a[2]; L = json.load(open(os.path.join(folder, f'{name}-marcas.json'))); size = int(a[3]) if len(a) > 3 else int(np.load(os.path.join(folder, f'{name}-nivel-{kind}.npz'))['size']); A, g = bake(folder, name, kind, size, L); colour, normal, orm = paint(A, g, L, kind, size); n = size
    while n >= 1024:
        for k, v, q in (('colour', malha.to_srgb(colour), 92), ('normal', figura.unit(normal) * .5 + .5, 93), ('orm', orm, 88)): save(os.path.join(folder, f'{name}-{kind}-{n}-{k}.webp'), v.astype(np.float32), q)
        l = np.linalg.norm(halve(figura.unit(normal)), axis=2); colour, normal, orm = halve(colour), halve(figura.unit(normal)), halve(orm); orm[..., 1] = np.clip(np.sqrt(orm[..., 1] ** 2 + np.clip(1 - l, 0, .2) * .8), 0, 1); n //= 2
    print('MAPAS', kind, [(f, os.path.getsize(os.path.join(folder, f)) // 1024) for f in sorted(os.listdir(folder)) if f.startswith(f'{name}-{kind}-') and f.endswith('.webp')])
