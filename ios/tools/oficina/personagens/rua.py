"""A resident of the street from a finished near level: the 31 joints and the .mesh archives that PersonMesh.swift reads, with the same entry as in portraits.json.
`blender -b --factory-startup -t 10 -P rua.py -- FOLDER NAME OUT_FOLDER ID [mulher|homem]` writes ID/*.mesh, ID/*.webp and the entry in OUT_FOLDER/pessoas.json.
The walk of the game knows one leg, in shares of the height: hip .517, knee .281, ankle .046. So the body is bent to those places, with the feet closer together and the
arms lower than in the sculpture; everything else keeps its own measure."""
import gzip, hashlib, json, os, struct, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import numpy as np
import esqueleto, figura, malha, pano, pesos, ver
from malha import step
from pintar import halve, save, spread
from reduzir import reduce, split

SIDES = (('Left', 1), ('Right', -1)); UNIT = 12000
LIMB = ('UpLeg', 'Leg', 'Foot', 'ToeBase', 'Shoulder', 'Arm', 'ForeArm', 'Hand', 'HandIndex1', 'HandThumb1', 'HemFront', 'HemBack')
ORDER = ['Hips', 'Spine', 'Spine1', 'Spine2', 'Neck', 'Head', 'Jaw'] + [s + n for s, _ in SIDES for n in LIMB]
ABOVE = dict(Spine='Hips', Spine1='Spine', Spine2='Spine1', Neck='Spine2', Head='Neck', Jaw='Head', UpLeg='Hips', Leg='UpLeg', Foot='Leg', ToeBase='Foot', Shoulder='Spine2', Arm='Shoulder', ForeArm='Arm', Hand='ForeArm', HandIndex1='Hand', HandThumb1='Hand', HemFront='UpLeg', HemBack='UpLeg')
AT = {n: i for i, n in enumerate(ORDER)}
STREET = (31000, 8300, 2050)   # triangles of body and face together, near, middle and far
FOLD = dict(zip(STREET, (.055, .085, .14)))   # longest edge in the skirt of each street level, in parts of the height
HANG = dict(homem=.10, mulher=.09); BEND = dict(homem=.126, mulher=.086)   # what the pose of the game leaves between arm and trunk, and turns the forearm in


def parent(n):
    for s, _ in SIDES:
        if n.startswith(s): p = ABOVE[n[len(s):]]; return AT[p] if p in AT else AT[s + p]
    return AT[ABOVE[n]] if n in ABOVE else -1


def home(name):
    """The joint of the street that takes the work of a joint of the full skeleton."""
    if name in AT: return name
    if name == 'face_jaw': return 'Jaw'
    if name.startswith(('face_', 'hair_', 'HeadTop')): return 'Head'
    if name.startswith('cloth_sleeve_'): return ('Left' if name.endswith('L') else 'Right') + 'ForeArm'
    for s, _ in SIDES:
        if name.startswith(s + 'HandThumb'): return s + 'HandThumb1'
        if name.startswith(s + 'Hand'): return s + 'HandIndex1'
        if name.startswith(s + 'Toe'): return s + 'ToeBase'
    return 'Hips'


class Fit:
    """From the sculpture to the measures of the street."""
    def __init__(self, L, J, woman):
        self.H = H = L['height']; self.J = J; self.woman = woman; mean = lambda n, i: (J['Left' + n][i] + J['Right' + n][i]) / 2; self.mx = J['Hips'][0]
        self.y0 = np.array([0, mean('Foot', 1), mean('Leg', 1), max(L['belt'], .56 * H), 2 * H]); self.y1 = np.array([0, .046 * H, .281 * H, max(L['belt'], .56 * H), 2 * H])
        legs = (mean('UpLeg', 2) + J['Hips'][2]) / 2; self.zy = np.array([mean('Foot', 1), mean('Leg', 1), mean('UpLeg', 1), J['Neck'][1]]); self.zz = np.array([mean('Foot', 2), mean('Leg', 2) - .008 * H, legs, J['Neck'][2] - .006 * H])
        self.apart = {s: float(np.clip(abs(J[s + 'Foot'][0] - self.mx) - (.052 if woman else .059) * H, 0, .05 * H)) for s, _ in SIDES}
    def __call__(self, P):
        P = np.array(P, float); H = self.H; x, y, z = P.reshape(-1, 3).T; k = np.clip((x - self.mx) / H * 19, -1, 1); near = step(-y, -.54 * H, -.24 * H); gap = np.where(x > self.mx, self.apart['Left'], self.apart['Right'])
        return np.stack([x - self.mx - gap * k * near, np.interp(y, self.y0, self.y1), z - np.interp(y, self.zy, self.zz)], 1).reshape(P.shape)


DRAPE = .7


def skirt(W, P, H, cloth, long):
    """Below the hips the cloth hangs half on each thigh and swings by itself in front and behind."""
    x, y, z = (P / H).T; W = W.copy(); on = cloth * step(y, .561, .455); width = .055 if long else .042; near = [AT[n] for n in ('Hips', 'Spine', 'Spine1', 'Spine2')]; load = W[:, near].sum(1) * on; W[:, near] *= (1 - on)[:, None]; free = step(-y, -.492, -.355); back = step(-z, -.075, .075)
    for s, k in SIDES:
        side = step(x * k, -width, width) * load; W[:, AT[s + 'UpLeg']] += side * (1 - free); W[:, AT[s + 'HemFront']] += side * free * (1 - back); calf = DRAPE * step(-y, -.275, -.12); W[:, AT[s + 'HemBack']] += side * free * back * (1 - calf); W[:, AT[s + 'Leg']] += side * free * back * calf   # a long robe lies on the calf that lifts behind
    return W


def lowered(P, W, J, trunk, H, woman):
    """The arms of the sculpture stand far out. They come down as far as the clothes allow: a little outside of where the game lets them hang."""
    P = P.copy(); J = dict(J); ease = []; kind = 'mulher' if woman else 'homem'
    for s, k in SIDES:
        S, E, B = J[s + 'Arm'], J[s + 'ForeArm'], J[s + 'Hand']; a, b = np.linalg.norm(E - S), np.linalg.norm(B - E); now = np.arctan2((B - S)[0] * k, S[1] - B[1]); need = 0
        for y in np.linspace(S[1] - a - b, S[1] - .55 * a, 9):
            q = P[(np.abs(P[:, 1] - y) < .009 * H) & (trunk > .6) & (P[:, 0] * k > 0), 0] * k
            if len(q) > 3: need = max(need, np.arctan2(np.percentile(q, 97) + .024 * H - S[0] * k, S[1] - y))
        hang = float(np.clip(need, HANG[kind], .42)); bind = min(max(now, hang), hang + .15); ease.append(bind - hang); way = lambda t, f: figura.unit(np.array([np.sin(t) * k, -np.cos(t), f])); t1 = figura.between(E - S, way(bind + .02, 0)); t2 = figura.between(B - E, way(bind - .03, .14)); arm, fore = W[:, AT[s + 'Arm']], W[:, [AT[s + n] for n in ('ForeArm', 'Hand', 'HandIndex1', 'HandThumb1')]].sum(1); E1 = S + figura.qturn(t1, E - S); up, low = S + figura.qturn(t1, P - S), E1 + figura.qturn(t2, P - E); P = P + arm[:, None] * (up - P) + fore[:, None] * (low - P); J[s + 'ForeArm'] = E1
        for n in ('Hand', 'HandIndex1', 'HandThumb1'): J[s + n] = E1 + figura.qturn(t2, J[s + n] - E)
        print('BRAÇO', s, 'na escultura', round(float(now), 3), 'na malha', round(float(bind), 3), 'solto', round(hang, 3), 'pedido', round(float(need), 3), 'rad')
    return P, J, float(np.mean(ease))


def bendable(P, F, UV, longest, zone, points=(), faces=()):
    """A straight fold loses all its points when a mesh is reduced, and a triangle from hip to hem cannot follow a knee: it goes through the cloth behind it. Edges in the skirt that are
    longer than `longest` get a point in the middle, until none is left. Shape and picture stay as they are. `points` and `faces` are more fields of them."""
    points, faces = [np.asarray(q, float) for q in points], [np.asarray(q) for q in faces]
    for _ in range(6):
        e = np.sort(np.stack([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]], 1), 2); key = e[..., 0] * len(P) + e[..., 1]; q, back = np.unique(key.reshape(-1), return_inverse=True); a, b = q // len(P), q % len(P); far = (np.linalg.norm(P[a] - P[b], axis=1) > longest) & zone(P[a]) & zone(P[b])
        if not far.any(): break
        name = np.full(len(q), -1); name[far] = len(P) + np.arange(far.sum()); P = np.concatenate([P, (P[a[far]] + P[b[far]]) / 2]); points = [np.concatenate([v, (v[a[far]] + v[b[far]]) / 2]) for v in points]
        mid = name[back.reshape(-1)].reshape(-1, 3); cut = mid >= 0; count = cut.sum(1); turn = np.where(count == 1, cut.argmax(1), np.where(count == 2, ((~cut).argmax(1) + 1) % 3, 0)); i = (np.arange(3) + turn[:, None]) % 3; row = np.arange(len(F))[:, None]
        T, M, C = F[row, i], mid[row, i], UV[row, i]; H = (C + C[:, [1, 2, 0]]) / 2; six, uv = np.concatenate([T, M], 1), np.concatenate([C, H], 1); NF, NU, own = [F[count == 0]], [UV[count == 0]], [np.flatnonzero(count == 0)]
        # Corners 0 1 2, middles 3 (of 0 1), 4 (of 1 2), 5 (of 2 0). One cut lies on 0 1, two cuts on 0 1 and 1 2.
        for n, ways in ((1, ((0, 3, 2), (3, 1, 2))), (2, ((3, 1, 4), (0, 3, 4), (0, 4, 2))), (3, ((0, 3, 5), (3, 1, 4), (5, 4, 2), (3, 4, 5)))):
            k = np.flatnonzero(count == n)
            for w in ways: NF.append(six[k][:, w]); NU.append(uv[k][:, w]); own.append(k)
        F, UV, own = np.concatenate(NF), np.concatenate(NU), np.concatenate(own); faces = [v[own] for v in faces]
    return (P, F, UV, *points, *faces)


def four(W):
    """Four joints and shares of 255 that sum to 255."""
    o = np.argsort(-W, 1, kind='stable')[:, :4]; w = np.take_along_axis(W, o, 1); w[w < .006] = 0; w /= w.sum(1, keepdims=True); q = np.floor(w * 255).astype(int); rest = 255 - q.sum(1); r = np.argsort(-(w * 255 - q), 1, kind='stable')
    for i in range(4): q[np.arange(len(q)), r[:, i]] += rest > i
    o[q == 0] = 0; assert (q.sum(1) == 255).all(); return o.astype(np.uint8), q.astype(np.uint8)


def packed(P, N, UV, F, J, W, part):
    n = len(P); v = np.zeros(n, np.dtype([('p', '<i2', 3), ('uv', '<u2', 2), ('n', 'i1', 3), ('j', 'u1', 4), ('w', 'u1', 4), ('part', 'u1')])); assert v.dtype.itemsize == 22 and np.abs(P).max() * UNIT < 32767 and n <= 120000 and len(F) <= 150000 and UV.min() > -1e-3 and UV.max() < 1.001
    v['p'], v['uv'], v['n'], v['j'], v['w'], v['part'] = np.round(P * UNIT), np.round(np.clip(UV, 0, 1) * 65535), np.round(N * 127), J, W, part; return struct.pack('<II', n, F.size) + v.tobytes() + F.astype('<u4' if n >= 65535 else '<u2').tobytes()


def stored(folder, who, tail, ext, data):
    h = hashlib.sha256(data).hexdigest(); name = f'{who}-{tail}-{h[:12]}.{ext}'; open(os.path.join(folder, name), 'wb').write(data); return dict(url=f'PrivateAssets/pessoas/{who}/{name}', bytes=len(data), sha256=h)


def archive(folder, who, tail, surfaces):
    raw = b''.join(packed(*s) for s in surfaces); assert len(raw) <= 4_000_000; return dict(stored(folder, who, tail, 'mesh', gzip.compress(raw, 9, mtime=0)), decodedBytes=len(raw), surfaces=[dict(vertices=len(s[0]), faces=len(s[3])) for s in surfaces])


def portrait(g, colour, size=1024):
    """The face gets a picture of its own: its piece of the large picture, and the eyeballs below it. Gives which triangles, their places in the new picture and the picture itself."""
    F, UV, chart, ball = g['F'], g['UV'], g['chart'], g['ball']; f = g['face'][F].mean(1) * (ball == 0); score = np.bincount(chart, f * malha.area(g['P'], F)); main = int(score.argmax()); on = (chart == main) | (ball > 0); out = np.zeros((size, size, 3), np.float32); full = np.zeros((size, size), bool); U = UV.copy(); n = colour.shape[0]; strip = .13
    def put(which, x0, y0, w, h):
        q = UV[which].reshape(-1, 2); a, b = q.min(0) - 3 / n, q.max(0) + 3 / n; k = min(w / (b - a)[0], h / (b - a)[1]); o = np.array([x0, y0]) + (np.array([w, h]) - (b - a) * k) / 2; U[which] = (UV[which] - a) * k + o; r0, r1 = int(np.floor(o[1] * size)), int(np.ceil((o[1] + (b - a)[1] * k) * size)); c0, c1 = int(np.floor(o[0] * size)), int(np.ceil((o[0] + (b - a)[0] * k) * size)); r, c = np.mgrid[max(r0, 0):min(r1, size), max(c0, 0):min(c1, size)]; at = (np.stack([(c + .5) / size, (r + .5) / size], -1) - o) / k + a; out[size - 1 - r, c] = malha.sample(colour, np.stack([at[..., 0], 1 - at[..., 1]], -1).reshape(-1, 2), True).reshape(*r.shape, -1)[..., :3]; full[size - 1 - r, c] = True; return n * (b - a) * k
    put(chart == main, .004, strip + .004, .992, 1 - strip - .008)
    for i in (1, 2):
        if (ball == i).any(): put(ball == i, .03 + (i - 1) * .5, .004, .44, strip - .008)
    print('ROSTO triângulos', int(on.sum()), 'pixels do quadro grande por lado', (np.ptp(UV[chart == main].reshape(-1, 2), axis=0) * n).astype(int).tolist()); return on, U, out


def blank(colour, normal, orm, g, on):
    """The body's pictures do not need the face: one flat colour there leaves the bytes to the clothes."""
    n = colour.shape[0]; F, UV = g['F'], g['UV']
    for c in np.unique(g['chart'][on]):
        q = UV[g['chart'] == c].reshape(-1, 2); lo, hi = (q.min(0) * n).astype(int), (q.max(0) * n).astype(int); others = UV[~on].mean(1); hit = ((others * n > lo) & (others * n < hi)).all(1).any()
        if hit: continue   # another piece shares the rectangle
        r = slice(max(n - hi[1], 0), n - lo[1]); s = slice(max(lo[0], 0), hi[0]); colour[r, s] = colour[r, s].reshape(-1, colour.shape[2]).mean(0); normal[r, s] = [0, 0, 1]; orm[r, s] = orm[r, s].reshape(-1, orm.shape[2]).mean(0)


def tones(P, F, U, colour, W, H, face):
    """Mean linear colour of the great cloth, and how bright the skin of face, arms, hands and shins is (10, 50 and 90 % of its area, and the mean), as roupas.py and pele.py measure the older residents."""
    size = malha.area(P, F); c = malha.sample(colour, U.mean(1) * [1, -1] + [0, 1])[:, :3]; w = W[F].mean(1); q = P[F].mean(1) / H; x, y = np.abs(q[:, 0]), q[:, 1]; weigh = np.array([.2126, .7152, .0722]); out = {}
    def says(c, k): l = c @ weigh; o = np.argsort(l); s = np.cumsum(k[o]) / k.sum(); return [round(float(l[o][min(np.searchsorted(s, t), len(o) - 1)]), 4) for t in (.1, .5, .9)] + [round(float((l * k).sum() / k.sum()), 4)]
    for name, i in (('tunic', 2), ('mantle', 3)):
        k = size * (w[:, i] > .8)
        if k.sum() > .02: out[name] = np.round((c * k[:, None]).sum(0) / k.sum(), 4).tolist()
    skin = {}; bare = w[:, 0] > .8; f = face[F].mean(1) > .8
    for name, on in (('face', f), ('hands', (x > .2) & (y < .7)), ('arms', (x > .13) & (y > .45) & (y < .75)), ('shins', (y > .06) & (y < .24) & (x < .13))):
        if (on & bare).sum() > 30: skin[name] = says(c[on & bare], size[on & bare])
    return dict(out, skin=skin)


def shrink(a, size):
    while a.shape[0] > size: a = halve(a)
    return a


def main(folder, name, target, who, sex):
    at = lambda q: os.path.join(folder, f'{name}-{q}'); L = json.load(open(at('marcas.json'))); J0 = {k: np.array(v) for k, v in L['joints'].items()}; H = L['height']; d, g = np.load(at('preparado-perto.npz')), np.load(at('nivel-perto.npz')); woman = sex == 'mulher' if sex else bool(L.get('veil')); print('PESSOA', who, 'altura', H, 'mulher' if woman else 'homem')
    fig, _ = esqueleto.fitted(J0); kept = at('pesos-rua.npz'); fresh = os.path.exists(kept) and os.path.getmtime(kept) > os.path.getmtime(at('preparado-perto.npz'))
    if fresh: k = np.load(kept); T, kind = k['T'].astype(float), k['kind']
    else:
        tree, table, kind, *_ = pesos.weigh(L, J0, fig, d['P'], d['F'], d['W'], d['face'], d['own'], d['arm'], d['end']); names = [fig.name(j) for j in fig.skin] + [e[0] for e in tree.extra]; T = np.zeros((len(table), len(ORDER)))
        for i, n in enumerate(names): T[:, AT[home(n)]] += table[:, i]
        np.savez(kept, T=T.astype(np.float32), kind=kind)
    g = {k: g[k] for k in g.files}; n = len(g['F']); many = {k: len(v) if v.ndim else 0 for k, v in g.items()}; vert, side = [k for k in g if k != 'P' and many[k] == len(g['P'])], [k for k in g if k not in ('F', 'UV') and many[k] == n]
    got = bendable(g['P'], g['F'], g['UV'], .06 * H, lambda q: (q[:, 1] > .05 * H) & (q[:, 1] < L['belt']), [g[k] for k in vert], [g[k] for k in side]); g.update(zip(['P', 'F', 'UV', *vert, *side], got)); print('DOBRA cheio', n, 'para', len(g['F']), 'triângulos')
    P, F = g['P'], g['F']; dense = (d['P'], d['F']); mine = pano.kinds_of_level(L, dense, kind, P, F); W = pano.carry(dense, kind, T, P, F, mine); ball = np.zeros(len(P), bool); ball[np.unique(F[g['ball'] > 0])] = True; W[ball] = 0; W[ball, AT['Head']] = 1; W /= W.sum(1, keepdims=True)
    # The measures of the street, then the arms, then the skirt.
    fit = Fit(L, J0, woman); P = fit(P); J = {n: fit(J0[n]) for n in J0 if n in AT}; hands = W[:, [AT[s + n] for s, _ in SIDES for n in ('Arm', 'ForeArm', 'Hand', 'HandIndex1', 'HandThumb1')]].sum(1); cloth = (mine != pano.LEGS) & ~ball
    for s, k in SIDES:
        m = np.mean([fit(J0[f'{s}Hand{q}1']) for q in ('Index', 'Middle')], 0); J[s + 'HandIndex1'] = m; J[s + 'HandThumb1'] = fit(J0[s + 'HandThumb1']); J[s + 'UpLeg'] = np.array([k * .052, .517, .002]) * H; J[s + 'Leg'] = np.array([J[s + 'Leg'][0], .281 * H, .008 * H]); J[s + 'Foot'] = np.array([J[s + 'Foot'][0], .046 * H, 0]); J[s + 'ToeBase'][1] = .018 * H; J[s + 'HemFront'], J[s + 'HemBack'] = (np.array([k * .040, .498, q]) * H for q in (.012, -.012))
    J['Hips'] = np.array([0, .525, 0]) * H; J['Spine'] = np.array([0, .596, .003]) * H; f = L['face']; ey, ez = np.mean(f['eyes'], 0)[1:]; u = H / 1.78; J['Jaw'] = fit(np.array([f['middle'], ey - .042 * u, ez - .072 * u]))
    P, J, ease = lowered(P, W, J, (1 - hands) * cloth, H, woman); hem = float(np.interp(L['hem'], fit.y0, fit.y1)); W = skirt(W, P, H, cloth * (1 - hands), hem < .2 * H); net = malha.Net(F, len(P)); W = np.where((ball | (hands > .9))[:, None], W, net.smooth(W, 3, .5)); W = np.maximum(W, 0); W /= W.sum(1, keepdims=True)
    # Nobody sees the legs under the clothes, and without cloth physics a knee would come through them: they end a hand and a half above the hem.
    gone = ((mine == pano.LEGS) & (hands < .5) & (P[:, 1] > hem + .085 * H) & (P[:, 1] < L['belt']))[F].all(1)
    gone |= ((mine == pano.LEGS) & (hands < .5) & (g['W'][:, 2:5].sum(1) > .5) & (P[:, 1] > hem + (.04 if hem > .2 * H else -.012) * H) & (P[:, 1] < L['belt']))[F].all(1)   # an undertunic that was taken for a part of the legs
    for k in ('F', 'UV', 'chart', 'ball'): g[k] = g[k][~gone]
    F = g['F']; print('PERNAS escondidas fora', int(gone.sum()), 'triângulos, barra', round(hem / H, 3))
    low = P[:, 1].min(); P[:, 1] -= low; print('CHÃO', round(low * 1000, 1), 'mm; altura da malha', round(P[:, 1].max(), 3))
    # Pictures.
    load = lambda k: ver.load(at(f'perto-4096-{k}.webp'))[..., :3]; colour, normal, orm = malha.to_linear(load('colour')), load('normal') * 2 - 1, load('orm'); on, FU, face = portrait(g, colour); measured = tones(P, F[g['ball'] == 0], g['UV'][g['ball'] == 0], colour, g['W'], H, g['face']); blank(colour, normal, orm, g, on); out = os.path.join(target, who); os.makedirs(out, exist_ok=True); [os.remove(os.path.join(out, q)) for q in os.listdir(out) if q.startswith(who + '-') and q.endswith(('.mesh', '.webp'))]; temp = at('rua-temp.webp'); maps = {}
    def keep(key, tail, a, quality): save(temp, a.astype(np.float32), quality); maps[key] = dict(stored(out, who, f'{tail}-{a.shape[0]}', 'webp', open(temp, 'rb').read()), size=a.shape[0])
    keep('face', 'face', malha.to_srgb(face), 92); keep('smallFace', 'face', malha.to_srgb(halve(face)), 90)
    for key, size, q in (('light', 1024, 88), ('high', 2048, 90)): keep(key, 'body', malha.to_srgb(shrink(colour, size)), q)
    maps['ultra'] = maps['high']   # the phone never asks for more
    keep('normal', 'normal', figura.unit(shrink(normal, 2048)) * .5 + .5, 90); keep('orm', 'orm', shrink(orm, 1024), 86); os.remove(temp)
    # Meshes. The face lies one picture to the right while edges collapse, so that the line between both stays one line.
    U = np.where(on[:, None, None], FU + [2, 0], g['UV']); jaw = AT['Jaw']; near = {}
    def surfaces(P, F, U, W):
        N = malha.normals(P, F); out = []; head = U[..., 0].mean(1) > 1.5
        for part, k in enumerate((~head, head)): q = U[k] - [2 * part, 0]; over = np.maximum(-q, q - 1).max((1, 2)); print('FORA DO QUADRO', part, int((over > 0).sum()), 'triângulos, até', round(float(over.max()), 4)) if (over > 1e-3).any() else None; p, uv, f, src = split(P, F[k], np.clip(q, 0, 1)); j, w = four(W[src]); out.append((p, N[src], uv, f, j, w, part))
        return out
    full = surfaces(P, F, U, W); street = []; want = np.zeros(len(P)); want[np.unique(F[on])] = 1; skin = np.clip(want * .55 + (hands > .5) * .25, 0, 1)
    from reduzir import Nearest
    source = Nearest(P, F)
    lower = lambda q: (q[:, 1] > .05 * H) & (q[:, 1] < L['belt'])
    for n in STREET:
        extra = 0
        for _ in range(3):   # the points for the folds count too: fewer elsewhere, so that a level costs what it should
            p, f, uv = reduce(P, F, min(n - extra, len(F) - 2), .06 + .94 * skin, .06, U); a = malha.area(p, f) > 1e-10; f, uv = f[a], uv[a]; m = len(f); p, f, uv = bendable(p, f, uv, FOLD[n] * H, lower)
            if len(f) <= n * 1.03: break
            extra += len(f) - n
        print('DOBRA rua', m, 'para', len(f)); w = source(p, W, N=malha.normals(p, f))[0]; street += surfaces(p, f, uv, w / w.sum(1, keepdims=True)); print('RUA', [(len(s[0]), len(s[3])) for s in street[-2:]])
    arm = lambda n: [round(float(v), 7) for v in J[n]]; rig = dict(height=H, joints=[dict(name=n, parent=parent(n), pivot=arm(n)) for n in ORDER], male=not woman, lean=0, armEase=round(ease, 3)); source_ = L.get('source') or at('fonte-colour.jpg')
    entry = dict(id=who, rig=rig, full=archive(out, who, 'portrait', full), street=archive(out, who, 'street', street), maps=maps, tones=measured, sourceSha256=L.get('sha256') or hashlib.sha256(open(source_, 'rb').read()).hexdigest(), clothes=dict(hem=round(hem / H, 4), belt=round(L['belt'] / H, 4), neckline=round(L['neckline'] / H, 4), sleeve=[round(float(L['sleeve'][s]) if isinstance(L.get('sleeve'), dict) else float(L['sleeve'][i]), 3) for i, (s, _) in enumerate(SIDES)] if L.get('sleeve') else None, veil=bool(L.get('veil')), mantle=bool(L.get('mantle')), bald=bool(L.get('bald'))))
    path = os.path.join(target, 'pessoas.json'); all_ = json.load(open(path, encoding='utf8')) if os.path.exists(path) else []; all_ = sorted([e for e in all_ if e['id'] != who] + [entry], key=lambda e: e['id']); open(path, 'w', encoding='utf8', newline='\n').write(json.dumps(all_, ensure_ascii=False, separators=(',', ':')) + '\n'); print('CORES', who, json.dumps(measured)); print('PRONTO', who, 'cheio', entry['full']['surfaces'], entry['full']['bytes'], 'rua', entry['street']['surfaces'], entry['street']['bytes'], 'folga do braço', rig['armEase'], 'mapas kB', {k: v['bytes'] // 1024 for k, v in maps.items() if k != 'ultra'})


if __name__ == '__main__':
    sys.stdout.reconfigure(line_buffering=True); a = sys.argv[sys.argv.index('--') + 1:]; bpy.ops.wm.read_factory_settings(use_empty=True); main(os.path.abspath(a[0]), a[1], os.path.abspath(a[2]), a[3], a[4] if len(a) > 4 else None)
