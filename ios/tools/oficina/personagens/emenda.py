"""emenda.py ENTRADA.glb SAIDA.glb
The light on the shoulder of the finished hero, after `barra.py`. Where the narrow sleeve he was sculpted with was cut away, the shirt that `manga.py`
puts under it shows at his right shoulder, behind and on the breast. Its linen has the colour of the other, but its normals were those of the ribs far
under the arm: the light fell on it from another side, and it looked like a grey patch with torn edges. Here the shirt gets the normals of its own form,
and near the linen it comes out of, those of that linen. The red stripes, which broke off there for a hand's breadth on his breast, are painted on, and
the ribs of the old linen, knitted beside the woven sleeve, are half as deep. The turned-in edge
of the mantle came out through a fold on his breast, a bright orange thread with the sun behind him: it lies deeper. Between his neck and his left
shoulder a triangle of the skin was missing, and one saw into him: it is closed. And the mantle gets the red of old madder. All other places,
triangles, weights and joints are those of the file that comes in."""
import json, os, struct, sys
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import linho, manga, manta

KIND = {5126: np.float32, 5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32}
WIDE = dict(SCALAR=1, VEC2=2, VEC3=3, VEC4=4, MAT4=16)
NEAR = .10      # metres from the other linen at which the shirt is all by itself
SMOOTH = .018   # metres: over how much of it a normal is taken
QUALITY = 98    # of the pictures, which are stored a second time here
RIBS = .45      # of the depth of the old linen is left
LOCKS = .078, .4        # the sculpted locks beside his face: farther out than this, metres from the middle, only so much of the way is left
CALM = .30, .50         # of the relief of his skin is left on the forehead, and around the eyes and on the cheeks: a low sun made a frown and bruises of it
FROWN = (0, 1.682, .100), .020, .008   # the two folds at the root of his nose: place, reach and how wide their form is evened, metres
SINGLE = .5078, .5547   # rows of the picture with single hairs: at the edge of his hair they were loose black scratches
ALONE = .012, 4, .105   # a lock is loose when so great a share of it has fewer than so many pieces of other locks within so many metres
TIPS = 1.545, 9         # below this height, metres above his feet, tips with fewer pieces of others beside them are cut: they hung like drips
IRIS = 2.1, 1.8, 1.45   # his irises, in linear light, times this: they were so dark that they ran together with the pupils
DYE = (.60, .78, 1.35)    # the red of the mantle, in linear light, times this: old madder instead of fresh brick
MANTLE = (.665, .836)   # its rows in the picture, and in them the columns of the linen girdle, which keeps its colour
GIRDLE = (.8995, .9575)
HOLE = (.055, 1.482, -.003), (.061, 1.499, 0)   # the loose corner beside his neck, and the one at the edge of the neck that it belongs to
NOTCH = ((-.114, 1.428, .032), (-.113, 1.441, .028)), ((-.101, 1.425, .045), (-.101, 1.439, .035))     # the upper edge of the shirt on the breast, and where it goes
DEEPER = .005   # metres: how far the turned-in edge of the mantle lies behind its cloth
STRIPES = [(-.142, -.105), (-.105, -.075)]     # on the right breast: between which x each runs at the breastbone's height, metres


def mid_of(uv, F): return uv[F].mean(1)
def unit(v): return v / (np.linalg.norm(v, axis=-1, keepdims=True) + 1e-12)


def main(source, target):
    b = bytearray(open(source, 'rb').read()); n = struct.unpack_from('<I', b, 12)[0]; g = json.loads(b[20:20 + n]); start = 28 + n

    def lay(i):
        a = g['accessors'][i]; v = g['bufferViews'][a['bufferView']]; kind = np.dtype(KIND[a['componentType']]); wide = WIDE[a['type']]
        return np.ndarray((a['count'], wide), kind, b, start + v.get('byteOffset', 0) + a.get('byteOffset', 0), (v.get('byteStride') or wide * kind.itemsize, kind.itemsize))
    part = g['meshes'][0]['primitives'][0]; at = part['attributes']; P = lay(at['POSITION']).astype(float); store = lay(at['NORMAL']); F = lay(part['indices']).reshape(-1, 3).astype(int)
    scale = 1.785 / np.ptp(P[:, 1]); P = P * scale; most = 1 if store.dtype == np.float32 else np.iinfo(store.dtype).max; N = unit(store.astype(float) / most)
    uv = lay(at['TEXCOORD_0']).astype(float); uv = uv if lay(at['TEXCOORD_0']).dtype == np.float32 else uv / np.iinfo(lay(at['TEXCOORD_0']).dtype).max
    mid = uv[F].mean(1); woven = (mid[:, 1] > 1 - manga.UNDER) & (mid[:, 1] < 1 - manga.UNDER + manga.STRIP); shirt = woven & (mid[:, 0] > manga.SHIRT[0] / 4096) & (mid[:, 0] < manga.SHIRT[1] / 4096)
    height = P[F].mean(1)[:, 1]; first = mid[:, 1] < .3; own = np.unique(F[shirt]); own = own[P[own, 1] > 1.0]
    # The other linen: what he was sculpted with on breast, back and shoulders, without neck and hands.
    names = [g['nodes'][i].get('name', '').split(':')[-1] for i in g['skins'][0]['joints']]; J = lay(at['JOINTS_0']).astype(int); W = lay(at['WEIGHTS_0']).astype(float); W /= W.sum(1, keepdims=True)
    trunk = (W * np.isin(names, ['Spine', 'Spine1', 'Spine2', 'LeftShoulder', 'RightShoulder', 'LeftArm', 'RightArm'])[J]).sum(1)
    other = np.unique(F[first & (height > 1.0) & (height < 1.56)]); other = other[trunk[other] > .8]
    # The form of the shirt itself: the normals of its faces, weighed by their size, over two fingers.
    cross = np.cross(P[F[shirt, 1]] - P[F[shirt, 0]], P[F[shirt, 2]] - P[F[shirt, 0]]); c = P[F[shirt]].mean(1); new = np.empty((len(own), 3)); share = np.empty(len(own))
    for k, i in enumerate(own):
        d = np.linalg.norm(c - P[i], axis=1); same = cross @ cross[d.argmin()] > 0; form = unit((cross * (np.exp(-(d / SMOOTH) ** 2) * same)[:, None]).sum(0))
        e = np.linalg.norm(P[other] - P[i], axis=1); like = N[other] @ form > .3; w = np.exp(-(e / (e.min() + .012)) ** 2) * like; near = unit((N[other] * w[:, None]).sum(0)) if w.sum() > 1e-6 else form
        share[k] = 1 - linho.ease(e.min(), .015, NEAR); new[k] = unit(form * (1 - share[k]) + near * share[k])
    turned = np.degrees(np.arccos(np.clip((new * N[own]).sum(1), -1, 1))); store[own] = new * most if most == 1 else np.round(new * most)
    print(f'{target}: {len(own)} places of the shirt, turned by {turned.mean():.0f} degrees on average, {turned.max():.0f} at most')
    foot = np.array([0, P[:, 1].min(), 0]); raw_place = lay(at['POSITION']); lifted = 0
    # The folds of a frown: the light goes over them more softly, their form stays.
    brow = P - foot; off = np.linalg.norm(brow - FROWN[0], axis=1); skin = np.flatnonzero((uv[:, 1] < .3) & (off < 2 * FROWN[1])); lies = np.flatnonzero((uv[:, 1] < .3) & (off < 3 * FROWN[1])); w = np.exp(-(np.linalg.norm(P[skin, None] - P[lies][None], axis=-1) / FROWN[2]) ** 2) * ((N[skin] @ N[lies].T) > .2)
    much = (1 - linho.ease(off[skin], FROWN[1] * .8, FROWN[1] * 1.8))[:, None]; even = unit(N[skin] * (1 - much) + unit(w @ N[lies]) * much); bent = np.degrees(np.arccos(np.clip((even * N[skin]).sum(1), -1, 1))); store[skin] = even * most if most == 1 else np.round(even * most)
    print(f'  {len(skin)} places at the root of his nose, light turned by up to {bent.max():.0f} degrees')
    # Without the single hairs. They stand behind the first index of the hair, so its beginning stays where it was.
    row = mid_of(uv, F)[:, 1]; lone = (row > SINGLE[0]) & (row < SINGLE[1]); loose = stray(P, F, np.flatnonzero((row > .3672) & (row < SINGLE[0]))); lone[loose] = True; print(f'  {len(loose)} faces of locks that hung alone')
    if lone.any():
        index = lay(part['indices']); index[:3 * (~lone).sum(), 0] = F[~lone].reshape(-1); g['accessors'][part['indices']]['count'] = int(3 * (~lone).sum()); F = F[~lone]; mid = mid[~lone]; first = first[~lone]; shirt = shirt[~lone]
    print(f'  {int(lone.sum())} faces of single hairs taken out')
    # A corner that only one face has, and that hangs loose under the edge of the neck: it goes there. The far body never had the hole.
    # The tips of the sculpted locks stood out of the new strands, black from behind and like little horns at the temples.
    high = P[:, 1] - P[:, 1].min(); tips = np.flatnonzero((uv[:, 1] < .3) & (high > 1.58) & (np.abs(P[:, 0]) > LOCKS[0])); P[tips, 0] = np.sign(P[tips, 0]) * (LOCKS[0] + (np.abs(P[tips, 0]) - LOCKS[0]) * LOCKS[1]); raw_place[tips] = P[tips] / scale
    print(f'  {len(tips)} places of the old locks lie closer')
    # Above the shirt the old linen has a notch, and there one saw into him: the shirt reaches higher behind it.
    for was, now in NOTCH:
        d = np.linalg.norm(P - foot - was, axis=1); here = np.flatnonzero((d < max(.004, d[own].min() + 1e-5)) & np.isin(np.arange(len(P)), own))
        P[here] = np.array(now) + foot; raw_place[here] = P[here] / scale; lifted += len(here)
    print(f'  {lifted} places of the upper edge of the shirt lie higher')
    loose, firm = [np.linalg.norm(P - foot - q, axis=1) for q in HOLE]
    if loose.min() < .003 and firm.min() < .003 and np.isin(F, [loose.argmin()]).sum() == 1:
        for name in ('POSITION', 'NORMAL', 'JOINTS_0', 'WEIGHTS_0'): part_of = lay(at[name]); part_of[loose.argmin()] = part_of[firm.argmin()]
        P[loose.argmin()] = P[firm.argmin()]; print('  the hole beside his neck is closed')
    hem(P, N, F, uv, mid, lay(at['POSITION']), scale)
    balls = np.flatnonzero((W * np.isin(names, ['face_eye_L', 'face_eye_R'])[J]).sum(1)[F].min(1) > .9)
    paint(b, g, start, target, P, uv, F, first, shirt, trunk, balls)


def stray(P, F, hair):
    """Faces of the locks that hang apart from all others: dark strokes beside his face. Only near bodies have hair dense enough to tell."""
    if len(hair) < 10000: return hair[:0]
    up = np.arange(len(P))
    while True:                                          # every lock is a grid of its own: its lowest index is its name
        low = up[F[hair]].min(1); old = up.copy(); np.minimum.at(up, F[hair].reshape(-1), np.repeat(low, 3))
        if (up == old).all(): break
    lock = up[F[hair, 0]]; c = P[F[hair]].mean(1); beside = np.zeros(len(hair), int)
    for k in range(0, len(hair), 400): beside[k:k + 400] = ((((c[k:k + 400, None] - c[None]) ** 2).sum(-1) < ALONE[0] ** 2) & (lock[k:k + 400, None] != lock[None])).sum(1)
    few = beside < ALONE[1]; drips = (beside < TIPS[1]) & (c[:, 1] - P[:, 1].min() < TIPS[0])
    names, at, many = np.unique(lock, return_inverse=True, return_counts=True); share = np.bincount(at, few) / many; print('  loose locks:', [(int(n), int(m), round(float(s), 2)) for n, m, s in zip(names, many, share) if s > .06])
    print(f'  {int(drips.sum())} faces of tips below, in {len(np.unique(lock[drips]))} locks')
    return hair[(share >= ALONE[2])[at] | drips]


def hem(P, N, F, uv, mid, store, scale, size=700):
    """The edge of the mantle is turned in behind itself by a finger's breadth. Beside a fold that end came out through the cloth, its back to whoever looks: it is laid deeper."""
    mantle = (mid[:, 1] > .66) & (mid[:, 1] < .836); c = P[F].mean(1); some = np.flatnonzero((c[:, 1] > 1.0) & (c[:, 1] < 1.60) & ~((mid[:, 1] > .3) & (mid[:, 1] <= .555)))
    way = unit(np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]]))

    def backs():
        count = np.zeros(len(F), int)
        for turn in range(-90, 91, 20):   # before him: behind, the mantle hangs free and its inside may be seen
            a = np.radians(turn); side, ahead = np.array([np.cos(a), 0, -np.sin(a)]), np.array([np.sin(a), 0, np.cos(a)]); G = P[F[some]]; X = (G @ side / .42 + .5) * size; Y = (1.62 - G[:, :, 1]) / .66 * size; Z = G @ ahead
            deep = np.full((size, size), -9.); who = np.full((size, size), -1)

            def see(k, r, q, w):
                z = w @ Z[k]; near = z > deep[r, q]; r, q = r[near], q[near]; deep[r, q] = z[near]; who[r, q] = k
            linho.raster(X, Y, size, size, see); k = some[who[who >= 0]]; np.add.at(count, k[way[k] @ ahead < -.05], 1)
        return np.where(mantle & (c[:, 1] > 1.12) & (c[:, 2] > 0), count, 0)
    before = backs(); bad = before > 2; places = np.unique(F[bad]); near = {}
    for i, q in enumerate(np.round(P / 2e-4).astype(int)): near.setdefault(tuple(q), []).append(i)
    # Those of the same strip beside them too, and nothing else: only what is turned in has no width in the picture. Its other side stays: there it is sewn to the edge.
    a, e = uv[F[:, 1]] - uv[F[:, 0]], uv[F[:, 2]] - uv[F[:, 0]]; turned = mantle & (np.abs(a[:, 0] * e[:, 1] - a[:, 1] * e[:, 0]) < 1e-9)
    strip = bad & turned
    for _ in range(3): strip |= turned & np.isin(F, np.unique(F[strip])).any(1) & ((N[F] * way[:, None]).sum(2).min(1) > .5)
    inner = [i for i in np.unique(F[strip]) if P[i, 2] > 0 and P[i, 1] > 1.12 and all(j in set(F[strip].ravel()) for j in near[tuple(np.round(P[i] / 2e-4).astype(int))])]
    outer = np.setdiff1d(np.unique(F[mantle & (c[:, 2] > -.02) & ((way * np.stack([c[:, 0], 0 * c[:, 0], c[:, 2]], -1)).sum(1) > 0)]), np.unique(F[strip])); was = P[inner].copy()
    for i in inner:
        for _ in range(12):   # behind each piece of cloth around it
            q = outer[np.argsort(np.linalg.norm(P[outer] - P[i], axis=1))[:8]]; out = ((P[i] - P[q]) * N[q]).sum(1) + DEEPER; k = out.argmax()
            if out[k] < 1e-4: break
            P[i] -= N[q[k]] * out[k]
    # The turned-in end is a finger's breadth wide and is not pulled farther than that. Where that is not enough, it stays as it was sewn.
    far = np.linalg.norm(P[inner] - was, axis=1) > .015; P[np.array(inner)[far]] = was[far]
    store[inner] = P[inner] / scale; after = backs(); moved = np.linalg.norm(P[inner] - was, axis=1) * 1000
    print(f'  edge of the mantle: {int(bad.sum())} triangles showed their backs ({int(before.sum())} dots); {int((moved > .1).sum())} places laid deeper, by {moved.max():.0f} mm at most; now {int(after.sum())} dots')


def paint(b, g, start, target, P, uv, F, first, shirt, trunk, balls):
    pictures = linho.Pictures(); views = g['bufferViews']; slot = [g['images'][g['textures'][k]['source']]['bufferView'] if 'source' in g['textures'][k] else g['images'][g['textures'][k]['extensions']['EXT_texture_webp']['source']]['bufferView']
                                                             for k in (g['materials'][0]['pbrMetallicRoughness']['baseColorTexture']['index'], g['materials'][0]['normalTexture']['index'])]
    raw = lambda i: bytes(b[start + views[i].get('byteOffset', 0):][:views[i]['byteLength']])
    colour, normal = [pictures.read(raw(i), '.webp').astype(float) for i in slot]; S = colour.shape[0]
    at = lambda f: (uv[F[f], 0] * S, uv[F[f], 1] * S)
    # The old linen in its picture: bright and pale, on breast, back and shoulders. And the stripes in it, as places on him.
    old = np.flatnonzero(first & (trunk[F].min(1) > .8)); linen = np.zeros((S, S), bool); red = []

    def see(k, r, c, w):
        v = colour[r, c]; pale = (v.max(1) > 120) & (v.max(1) - v.min(1) < .42 * v.max(1)); linen[r[pale], c[pale]] = True
        red.append(np.concatenate([w @ P[F[old[k]]], v], 1))
    linho.raster(*at(old), S, S, see); red = np.concatenate(red); front = red[(red[:, 2] > 0) & (red[:, 1] > 1.30) & (red[:, 1] < 1.48) & (red[:, 0] < -.05) & (red[:, 0] > -.16)]; warm = (front[:, 3] > 1.42 * front[:, 4]) & (front[:, 3] > 70)
    soft = linen.astype(float)
    for axis in (0, 1): soft = (soft + np.roll(soft, 1, axis) + np.roll(soft, -1, axis)) / 3
    keep = 1 - (1 - RIBS) * soft[..., None]; n = normal / 127.5 - 1; n[..., :2] *= keep; n = unit(np.concatenate([n[..., :2], np.sqrt(np.clip(1 - (n[..., :2] ** 2).sum(-1, keepdims=True), 0, 1))], -1)); touched = linen | (soft > 0)
    normal[touched] = (n[touched] + 1) * 127.5
    # The face without its beard, by where each dot of the picture lies on him: from the hair down to the upper lip, in front.
    foot = P[:, 1].min(); c = P[F].mean(1); way = np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]]); face = np.flatnonzero((mid_of(uv, F)[:, 1] < .3) & (c[:, 1] > 1.62 + foot) & (c[:, 1] < 1.75 + foot) & (c[:, 2] > .03) & (np.abs(c[:, 0]) < .075) & (way[:, 2] > 0)); left = np.ones((S, S)); skins = 0

    def smooth(k, r, c, w):
        nonlocal skins
        q = w @ P[F[face[k]]]; y = q[:, 1] - foot; v = colour[r, c]; bare = linho.ease(v.max(1), 85, 120); high = linho.ease(y, 1.682, 1.692); side = 1 - linho.ease(np.abs(q[:, 0]), .055, .070)
        less = (CALM[1] + (CALM[0] - CALM[1]) * high); left[r, c] = np.minimum(left[r, c], 1 - (1 - less) * bare * side * linho.ease(y, 1.632, 1.645)); skins += len(r)
    linho.raster(*at(face), S, S, smooth); n = normal / 127.5 - 1; n[..., :2] *= left[..., None]; n = unit(np.concatenate([n[..., :2], np.sqrt(np.clip(1 - (n[..., :2] ** 2).sum(-1, keepdims=True), 0, 1))], -1)); some = left < 1; normal[some] = (n[some] + 1) * 127.5; print(f'  skin of the face: {int(some.sum())} dots smoother')
    # Where each stripe runs, how wide it is and its colour, every centimetre above and below the gap. Between them it runs straight.
    runs = []; bins = np.linspace(-2, 2, 33)
    for lo, hi in STRIPES:
        lean = -.12 * (front[:, 1] - 1.40); all_ = front[(front[:, 0] > lo + lean - .01) & (front[:, 0] < hi + lean + .01)]; inside = (all_[:, 0] > lo - .12 * (all_[:, 1] - 1.40)) & (all_[:, 0] < hi - .12 * (all_[:, 1] - 1.40)); q = all_[inside & (all_[:, 3] > 1.42 * all_[:, 4]) & (all_[:, 3] > 70)]; seen = []
        for y in np.arange(1.305, 1.475, .01):
            x = q[np.abs(q[:, 1] - y) < .006, 0]
            if len(x) > 60 * (S / 4096) ** 2: left, right = np.percentile(x, (4, 96)); seen.append((y, (left + right) / 2, (right - left) / 2))
        seen = np.array(seen); wide = np.median(seen[:, 2]); seen = seen[np.abs(seen[:, 2] - wide) < .45 * wide]
        # Beside the gap the torn edge of the linen cuts it off: there it is as wide as a little farther away.
        whole = np.abs(seen[:, 0] - 1.405) > .032; seen[:, 2] = 1.12 * np.interp(seen[:, 0], seen[whole, 0], seen[whole, 2])
        # Its colours from one side to the other, twice as wide as it is, against the linen beside it.
        u = (all_[:, 0] - np.interp(all_[:, 1], seen[:, 0], seen[:, 1])) / np.interp(all_[:, 1], seen[:, 0], seen[:, 2]); near = np.abs(all_[:, 1] - 1.40) < .055; k = np.digitize(u, bins) - 1
        cut = np.array([all_[near & (k == b), 3:].mean(0) if (near & (k == b)).sum() > 20 else [np.nan] * 3 for b in range(32)]); beside = np.nanmean(np.concatenate([cut[2:7], cut[25:30]]), 0); cut = np.where(np.isnan(cut), beside, cut) / beside
        runs.append((seen, np.clip(cut, .1, 1.02))); print('  stripe', [f'{y:.2f}: {x * 100:.1f} ± {h * 1000:.1f}' for y, x, h in seen], 'middle', np.round(cut[15], 2))
    over = np.flatnonzero(shirt & (P[F].mean(1)[:, 2] > 0) & (P[F].mean(1)[:, 0] < 0) & (P[F].mean(1)[:, 1] > 1.28)); count = 0
    # The shirt on the breast gets the tone of the linen around it.
    pale = front[~warm & (front[:, 3] > 150) & (front[:, 0] < -.09), 3:].mean(0); mine = []
    linho.raster(*at(over), S, S, lambda k, r, c, w: mine.append(colour[r, c])); tone = pale / np.concatenate(mine).mean(0); print('  tone of the shirt', np.round(tone, 3))

    def dye(k, r, c, w):
        nonlocal count
        p = w @ P[F[over[k]]]; colour[r, c] *= 1 + (tone - 1) * linho.ease(-p[:, 0], .19, .15)[:, None]
        for seen, cut in runs:
            v = (p[:, 0] - np.interp(p[:, 1], seen[:, 0], seen[:, 1])) / np.interp(p[:, 1], seen[:, 0], seen[:, 2]); much = (linho.ease(p[:, 1], 1.29, 1.31) * (1 - linho.ease(p[:, 1], 1.46, 1.48)) * (np.abs(v) < 1.6))[:, None]
            of = np.stack([np.interp(v, (bins[1:] + bins[:-1]) / 2, cut[:, b]) for b in range(3)], 1); colour[r, c] *= 1 + (of - 1) * much; count += int((np.abs(v) < 1).sum())
    linho.raster(*at(over), S, S, dye)
    # The mantle: against the linen in the same sun it was a quarter brighter than in the film that Alex gave as the measure, and had half its blue.
    rows = slice(int(np.ceil(MANTLE[0] * S)), int(MANTLE[1] * S)); lit = lambda c: np.where(c <= .04045, c / 12.92, ((c + .055) / 1.055) ** 2.4); eye = lambda c: np.where(c <= .0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - .055)
    for some in (slice(0, int(GIRDLE[0] * S)), slice(int(np.ceil(GIRDLE[1] * S)), S)): colour[rows, some] = 255 * eye(np.clip(lit(np.clip(colour[rows, some], 0, 255) / 255) * DYE, 0, 1))
    seen = np.zeros((S, S), bool); irises = 0

    def eyes(k, r, c, w):
        nonlocal irises
        new = ~seen[r, c]; r, c = r[new], c[new]; seen[r, c] = True; v = colour[r, c]; m = v.max(1); much = (linho.ease(m, 34, 60) * (1 - linho.ease(m, 135, 165)))[:, None]
        colour[r, c] = v * (1 - much) + much * 255 * eye(np.clip(lit(v / 255) * IRIS, 0, .30)); irises += int((much > .5).sum())
    if len(balls): linho.raster(*at(balls), S, S, eyes)
    print(f'  irises: {irises} dots lighter on {len(balls)} faces')
    before = [len(raw(i)) // 1024 for i in slot]
    new = {slot[0]: pictures.webp(np.clip(np.round(colour), 0, 255).astype(np.uint8), QUALITY), slot[1]: pictures.webp(np.clip(np.round(normal), 0, 255).astype(np.uint8), QUALITY)}
    # The pictures have another length now: the rest of the file is laid out again behind them, in the same order.
    out = bytearray()
    for i, v in enumerate(views):
        data = new.get(i) or raw(i); out += b'\0' * (-len(out) % 16); v['byteOffset'] = len(out); v['byteLength'] = len(data); out += data
    out += b'\0' * (-len(out) % 4); g['buffers'][0]['byteLength'] = len(out); text = json.dumps(g, ensure_ascii=False, separators=(',', ':')).encode(); text += b' ' * (-len(text) % 4)
    open(target, 'wb').write(struct.pack('<4sII', b'glTF', 2, 28 + len(text) + len(out)) + struct.pack('<I4s', len(text), b'JSON') + text + struct.pack('<I4s', len(out), b'BIN\0') + out)
    print(f'  {len(runs)} stripes, {count} dots painted on; ribs on {int(linen.sum())} dots; pictures {[len(d) // 1024 for d in new.values()]} KB, before {before}')


if __name__ == '__main__': main(sys.argv[1], sys.argv[2])
