"""emenda.py ENTRADA.glb SAIDA.glb
The light on the shoulder of the finished hero, after `barra.py`. Where the narrow sleeve he was sculpted with was cut away, the shirt that `manga.py`
puts under it shows at his right shoulder, behind and on the breast. Its linen has the colour of the other, but its normals were those of the ribs far
under the arm: the light fell on it from another side, and it looked like a grey patch with torn edges. Here the shirt gets the normals of its own form,
and near the linen it comes out of, those of that linen. The red stripes, which broke off there for a hand's breadth on his breast, are painted on, and
the ribs of the old linen, knitted beside the woven sleeve, are half as deep. The turned-in edge
of the mantle came out through a fold on his breast, a bright orange thread with the sun behind him: it lies deeper. All other places,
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
DEEPER = .005   # metres: how far the turned-in edge of the mantle lies behind its cloth
STRIPES = [(-.142, -.105), (-.105, -.075)]     # on the right breast: between which x each runs at the breastbone's height, metres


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
    hem(P, N, F, uv, mid, lay(at['POSITION']), scale)
    paint(b, g, start, target, P, uv, F, first, shirt, trunk)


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


def paint(b, g, start, target, P, uv, F, first, shirt, trunk):
    pictures = linho.Pictures(); views = g['bufferViews']; slot = [g['images'][g['textures'][k]['source']]['bufferView'] if 'source' in g['textures'][k] else g['images'][g['textures'][k]['extensions']['EXT_texture_webp']['source']]['bufferView']
                                                             for k in (g['materials'][0]['pbrMetallicRoughness']['baseColorTexture']['index'], g['materials'][0]['normalTexture']['index'])]
    raw = lambda i: bytes(b[start + views[i].get('byteOffset', 0):][:views[i]['byteLength']])
    colour, normal = [pictures.read(raw(i), '.webp').astype(float) for i in slot]; S = colour.shape[0]
    at = lambda f: (uv[F[f], 0] * S, uv[F[f], 1] * S)
    # The old linen in its picture: bright and pale, on breast, back and shoulders. And the stripes in it, as places on him.
    old = np.flatnonzero(first & (trunk[F].min(1) > .8)); linen = np.zeros((S, S), bool); red = []

    def see(k, r, c, w):
        v = colour[r, c]; pale = (v.max(1) > 120) & (v.max(1) - v.min(1) < .42 * v.max(1)); linen[r[pale], c[pale]] = True
        hot = (v[:, 0] > 110) & (v[:, 0] - v[:, 1] > 50) & (v[:, 0] > 1.65 * v[:, 1])
        if hot.any(): red.append(np.concatenate([w[hot] @ P[F[old[k]]], v[hot]], 1))
    linho.raster(*at(old), S, S, see); red = np.concatenate(red); front = red[(red[:, 2] > 0) & (red[:, 1] > 1.30) & (red[:, 1] < 1.48)]
    soft = linen.astype(float)
    for axis in (0, 1): soft = (soft + np.roll(soft, 1, axis) + np.roll(soft, -1, axis)) / 3
    keep = 1 - (1 - RIBS) * soft[..., None]; n = normal / 127.5 - 1; n[..., :2] *= keep; n = unit(np.concatenate([n[..., :2], np.sqrt(np.clip(1 - (n[..., :2] ** 2).sum(-1, keepdims=True), 0, 1))], -1)); touched = linen | (soft > 0)
    normal[touched] = (n[touched] + 1) * 127.5
    # Where each stripe runs, how wide it is and its colour, every centimetre above and below the gap. Between them it runs straight.
    runs = []
    for lo, hi in STRIPES:
        lean = -.12 * (front[:, 1] - 1.40); q = front[(front[:, 0] > lo + lean) & (front[:, 0] < hi + lean)]; seen = []
        for y in np.arange(1.305, 1.475, .01):
            x = q[np.abs(q[:, 1] - y) < .006, 0]
            if len(x) > 60 * (S / 4096) ** 2: left, right = np.percentile(x, (4, 96)); seen.append((y, (left + right) / 2, (right - left) / 2))
        seen = np.array(seen); wide = np.median(seen[:, 2]); seen = seen[np.abs(seen[:, 2] - wide) < .35 * wide]; runs.append((seen, wide, np.median(q[:, 3:], axis=0)))
        print('  stripe', [f'{y:.2f}: {x * 100:.1f}' for y, x, _ in seen], f'half {wide * 1000:.1f} mm')
    over = np.flatnonzero(shirt & (P[F].mean(1)[:, 2] > 0) & (P[F].mean(1)[:, 0] < 0) & (P[F].mean(1)[:, 1] > 1.28)); count = 0

    def dye(k, r, c, w):
        nonlocal count
        p = w @ P[F[over[k]]]
        for seen, half, red in runs:
            much = (1 - linho.ease(np.abs(p[:, 0] - np.interp(p[:, 1], seen[:, 0], seen[:, 1])), half - .0008, half + .0008)) * linho.ease(p[:, 1], 1.29, 1.31) * (1 - linho.ease(p[:, 1], 1.46, 1.48)); v = colour[r, c]
            colour[r, c] = v * (1 - much[:, None]) + much[:, None] * red * (v.mean(1, keepdims=True) / 186); count += int((much > .5).sum())
    linho.raster(*at(over), S, S, dye)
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
