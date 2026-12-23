"""A sculpture whose long skirt came torn at the bottom. All cloth of the skirt below `cut` goes and one closed cone takes its place: it starts at the very edge that is left, carries the
folds of that edge down and ends at the hem. Its picture is the cloth above the cut, mirrored, with dust towards the ground. Legs, feet and a scarf that hangs in front stay.
`blender -b --factory-startup -t 2 -P saia.py -- MESH.glb OUT.glb HEIGHT CUT HEM` (metres above the ground)"""
import json, os, struct, sys, tempfile
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
import corpo, malha, preparar as pr
from malha import step

LUM = np.array([.2126, .7152, .0722])


def soft(v, r):
    """Mean over a closed row."""
    n = len(v); r = min(r, n // 2 - 1); w = np.concatenate([v[-r:], v, v[:r]]); c = np.cumsum(np.concatenate([np.zeros((1,) + v.shape[1:]), w])  , 0); return (c[2 * r + 1:] - c[:-2 * r - 1]) / (2 * r + 1)


def picture(a, path):
    import OpenImageIO as oiio
    a = (np.clip(a, 0, 1) * 255 + .5).astype(np.uint8); o = oiio.ImageOutput.create(path); o.open(path, oiio.ImageSpec(a.shape[1], a.shape[0], 3, oiio.UINT8)); o.write_image(np.ascontiguousarray(a)); o.close(); return open(path, 'rb').read()


def write(path, P, N, UV, F, pictures):
    blobs, views, accs = [], [], []
    def put(b): o = sum(map(len, blobs)); blobs.append(b + b'\0' * (-len(b) % 4)); views.append(dict(buffer=0, byteOffset=o, byteLength=len(b))); return len(views) - 1
    for a, k, t in ((P, '<f4', 'VEC3'), (N, '<f4', 'VEC3'), (UV, '<f4', 'VEC2'), (F.reshape(-1), '<u4', 'SCALAR')): a = np.asarray(a).astype(k); accs.append(dict(bufferView=put(a.tobytes()), componentType=5126 if k == '<f4' else 5125, count=len(a), type=t, **(dict(min=a.min(0).tolist(), max=a.max(0).tolist()) if a is P or len(accs) == 0 else {})))
    images = [dict(bufferView=put(b), mimeType='image/png') for b in pictures]; body = b''.join(blobs)
    g = dict(asset=dict(version='2.0'), scene=0, scenes=[dict(nodes=[0])], nodes=[dict(mesh=0)], materials=[dict(doubleSided=True, normalTexture=dict(index=1), pbrMetallicRoughness=dict(baseColorTexture=dict(index=0), metallicRoughnessTexture=dict(index=2)))], meshes=[dict(primitives=[dict(attributes=dict(POSITION=0, NORMAL=1, TEXCOORD_0=2), indices=3, material=0)])], textures=[dict(source=i) for i in range(3)], images=images, accessors=accs, bufferViews=views, buffers=[dict(byteLength=len(body))])
    j = json.dumps(g).encode(); j += b' ' * (-len(j) % 4); open(path, 'wb').write(struct.pack('<4sII', b'glTF', 2, 28 + len(j) + len(body)) + struct.pack('<I4s', len(j), b'JSON') + j + struct.pack('<I4s', len(body), b'BIN\0') + body)


def main(path, out, height, top, hem):
    g, P, F, UV, N0, L = corpo.find(path, height); u = height / 1.78; tmp = tempfile.mkdtemp(); maps = {}
    for k in ('colour', 'normal', 'orm'): b, e = g.picture(k); p = os.path.join(tmp, k + e); open(p, 'wb').write(b); maps[k] = malha.read(p, k == 'colour')
    A = maps['colour']; corner = np.concatenate([UV, N0], 2); tone = malha.sample(A, UV.mean(1))[:, :3].astype(float); at = np.zeros((len(P), 3)); np.add.at(at, F.reshape(-1), np.repeat(tone, 3, 0)); at /= np.bincount(F.reshape(-1), minlength=len(P))[:, None]
    whole = pr.Skin(P, F, corner, at); up = whole.copy(); g1 = P[:, 1] - top; g1[np.abs(g1) < 1e-7] = 1e-7; pr.cut(up, g1); up.tidy(); low = whole.copy(); pr.cut(low, -g1); low.tidy()
    # The skirt above the cut: the greatest open row there. What hangs inside it is lining or leg, out of sight.
    rows = [np.array(r) for r in pr.loops(up.F)]; rows = [r for r in rows if np.abs(up.P[r, 1] - top).max() < 1e-4 and len(r) > 20]; size = [np.ptp(up.P[r][:, [0, 2]], axis=0).prod() for r in rows]; print('ANÉIS', [(len(r), round(float(s), 3)) for r, s in zip(rows, size)]); ring = rows[int(np.argmax(size))]
    lab = corpo.pieces(up.F, len(up.P)); main_ = lab[ring[0]]; count = np.bincount(lab[up.F[:, 0]]); print('PEÇAS acima', [(int(p), int(count[p]), round(float(up.P[lab == p][:, 1].min()), 2), round(float(up.P[lab == p][:, 1].max()), 2)) for p in np.flatnonzero(count > 200)])
    q = up.P[ring]; c = (q.min(0) + q.max(0)) / 2; c[1] = 0; cold = lambda t: t[:, 2] > .80 * t[:, 0]   # her cloth is blue: scarf and skin are not
    ang = np.unwrap(np.arctan2(q[:, 0] - c[0], q[:, 2] - c[2])); turn = np.sign(ang[-1] - ang[0]); print('ANEL', len(ring), 'volta', round(float(ang[-1] - ang[0]), 2)); scarf = ~cold(up.V[ring]); scarf = soft(scarf * 1.0, 3) > .3; r = np.hypot(q[:, 0] - c[0], q[:, 2] - c[2])
    # Even angles, then the broad shape and the folds on it. Under the scarf the skirt is what lies on both sides of it.
    n = 720; even = np.arange(n) * 2 * np.pi / n; o = np.argsort(ang % (2 * np.pi)); a0 = (ang % (2 * np.pi))[o]; free = ~scarf[o]; wrap = lambda a, v: np.interp(even, np.concatenate([a - 2 * np.pi, a, a + 2 * np.pi]), np.tile(v, 3)); r0 = wrap(a0[free], r[o][free]); hidden = wrap(a0, scarf[o] * 1.0) > .5; broad = soft(soft(r0, 40), 40); folds = soft(r0, 2) - broad; print('CACHECOL', round(float(hidden.mean()), 2), 'dobras', np.round(np.percentile(folds, [2, 50, 98]), 4).tolist())
    # The hem of the sculpture, where a band of it is left.
    y = P[:, 1]; band = P[(y > hem + .015) & (y < hem + .055)]; ab = np.arctan2(band[:, 0] - c[0], band[:, 2] - c[2]) % (2 * np.pi); rb = np.hypot(band[:, 0] - c[0], band[:, 2] - c[2]); cell = (ab / (2 * np.pi) * 36).astype(int) % 36; edge = np.array([np.percentile(rb[cell == k], 96) if (cell == k).sum() > 5 else np.nan for k in range(36)]); ok = np.isfinite(edge); mid = (np.flatnonzero(ok) + .5) * 2 * np.pi / 36; edge = soft(soft(wrap(mid, edge[ok]), 45), 45); print('BARRA raio', edge.min().round(3), edge.max().round(3), 'corte raio', broad.min().round(3), broad.max().round(3))
    # Columns go down from the vertices of the edge itself.
    m = len(ring); hs = np.linspace(top, hem, int((top - hem) / (.011 * u)) + 1); pick = lambda v, a: np.interp(a % (2 * np.pi), np.append(even, 2 * np.pi), np.append(v, v[0])); even_ang = ang[0] + turn * 2 * np.pi * np.arange(m) / m; new = []; rng = np.random.default_rng(4); worn = soft(rng.normal(size=m), 3); worn /= np.abs(worn).max()
    for h in hs[1:]:
        t = (top - h) / (top - hem); w = step(t, 0, .25); a = ang * (1 - w) + even_ang * w; want = pick(broad, a) * (1 - t) + pick(edge, a) * t + pick(folds, a) * (1 + .35 * t); want -= .020 * u * pick(soft(hidden * 1.0, 6), a) * step(t, 0, .06); k = step(t, 0, .06); rr = r * (1 - k) + want * k; new.append(np.stack([c[0] + rr * np.sin(a), np.full(m, h) + worn * .005 * u * step(t, .93, 1), c[2] + rr * np.cos(a)], 1))
    X = np.concatenate(new); Fn = []; rows_ = len(hs) - 1; first = len(up.P); idx = lambda i, j: ring[j % m] if i == 0 else first + (i - 1) * m + j % m
    J = np.arange(m)
    for i in range(rows_): a_, b_, c_, d_ = idx(i, J), idx(i, J + 1), idx(i + 1, J), idx(i + 1, J + 1); Fn += [np.stack([b_, a_, c_], 1), np.stack([b_, c_, d_], 1)]
    Fn = np.concatenate(Fn); Q = np.concatenate([up.P, X]); nrm = malha.cross(Q, Fn); cen = Q[Fn].mean(1); outw = ((cen - c) * [1, 0, 1] * nrm).sum(1).sum() > 0; Fn = Fn if outw else Fn[:, ::-1]
    # Its picture: the cloth above the cut, seen from outside, mirrored down.
    wide, tall = 2048, int(.27 * u / (2 * np.pi * float(broad.mean()) / 2048)); solid = pr.Skin(up.P, up.F, up.C, up.V); tree = BVHTree.FromPolygons(up.P.tolist(), up.F.tolist()); see = np.zeros((tall, wide, 3), np.float32); have = np.zeros((tall, wide), bool); uv = np.zeros((tall, wide, 2)); face = np.full((tall, wide), -1); fc = cold(malha.sample(A, up.C[:, :, :2].mean(1))[:, :3].astype(float))
    for j in range(wide):
        a = 2 * np.pi * (j + .5) / wide; reach = float(pick(broad, a)) + .034 * u; d = Vector((-np.sin(a), 0, -np.cos(a)))
        for i in range(tall):
            h = top + .004 + .27 * u * (i + .5) / tall; e = Vector((c[0] + np.sin(a) * reach, h, c[2] + np.cos(a) * reach)); p, _, f, _ = tree.ray_cast(e, d, .10 * u)   # from close by: her hands hang there
            if f is not None and fc[f]: face[i, j] = f; uv[i, j] = p[0], p[1]; see[i, j] = p
    have = face >= 0; f = face[have]; T = up.P[up.F[f]]; p = see[have].astype(float); e1, e2, e3 = T[:, 1] - T[:, 0], T[:, 2] - T[:, 0], p - T[:, 0]; d11, d12, d22, d1, d2 = (e1 * e1).sum(1), (e1 * e2).sum(1), (e2 * e2).sum(1), (e3 * e1).sum(1), (e3 * e2).sum(1); det = d11 * d22 - d12 ** 2 + 1e-20; v = (d22 * d1 - d12 * d2) / det; w = (d11 * d2 - d12 * d1) / det; b = np.stack([1 - v - w, v, w], 1); at_ = (up.C[f][:, :, :2] * b[:, :, None]).sum(1); col = np.zeros((tall, wide, 3)); col[have] = malha.sample(A, at_)[:, :3]; good = have.copy(); good[have] = cold(col[have]) & (col[have] @ LUM < .20); print('PANO visto', round(float(good.mean()), 2))
    ripe = good.copy()
    for k in (0, 311, 677, 1021, 1433, 1789, 97, 1601, 503):
        src = col[:, ::-1] if k == 0 else np.roll(col, k, 1); has = good[:, ::-1] if k == 0 else np.roll(good, k, 1); take = ~ripe & has; col[take] = src[take] if k else src[take]; ripe |= take
    print('PANO cheio', round(float(ripe.mean()), 3)); col[~ripe] = np.median(col[ripe], 0)
    pix = .27 * u / tall; rows_px = int((top - hem) / pix) + 24; wave = np.arange(rows_px) % (2 * tall); wave = np.where(wave < tall, wave, 2 * tall - 1 - wave); tile = col[wave]   # row 0 lies at the cut
    down = np.arange(rows_px)[:, None] * pix / (top - hem); lum = tile @ LUM; rough_ = np.repeat(np.repeat(np.random.default_rng(9).random((rows_px // 24 + 2, wide // 24 + 2)), 24, 0), 24, 1)[:rows_px, :wide]; rough_ = corpo.box(rough_, 14) if rough_.ndim == 2 else rough_; dust = np.clip(step(down, .62, 1.02) * .62 + (rough_ - .5) * .5 * step(down, .6, .95) + (np.random.default_rng(3).random(rough_.shape) - .5) * .10 * step(down, .7, 1), 0, .7)[..., None]; sand = np.array([.235, .185, .130]); tile = tile * (1 - dust) + sand * dust * (.75 + .5 * (lum / (np.median(lum) + 1e-6)).clip(.4, 1.6)[..., None] * .5)
    H0, W0 = A.shape[:2]; W1 = W0 + wide + 16; shape = (H0, W1, 3); colour, normal, orm = (np.zeros(shape, np.float32) for _ in range(3)); colour[:, :W0] = malha.to_srgb(A); normal[:, :W0] = maps['normal']; orm[:, :W0] = maps['orm']; assert rows_px + 8 < H0, rows_px; x0 = W0 + 8; colour[:, W0:] = malha.to_srgb(np.median(tile, (0, 1))); normal[:, W0:] = [.5, .5, 1]; orm[:, W0:] = np.median(malha.sample(maps['orm'], up.C[fc][:, :, :2].mean(1))[:, :3], 0)
    fine = np.log(lum + .01); fine = fine - corpo.box(fine, 6); gx, gy = np.gradient(fine, axis=1), np.gradient(fine, axis=0); nn = np.stack([-gx * .8, gy * .8, np.ones_like(gx)], 2); nn /= np.linalg.norm(nn, axis=2, keepdims=True); full = np.take(tile, np.arange(-8, wide + 8) % wide, 1); nn = np.take(nn, np.arange(-8, wide + 8) % wide, 1); colour[:rows_px, W0:] = malha.to_srgb(full); normal[:rows_px, W0:] = nn * .5 + .5
    # Corners of the new cloth; the old ones only move with the wider picture.
    allang = np.concatenate([ang[None], *[(ang * (1 - step((top - h) / (top - hem), 0, .25)) + even_ang * step((top - h) / (top - hem), 0, .25))[None] for h in hs[1:]]]); depth = (top - hs) / pix; jj = np.zeros((rows_ * 2, m, 3), int); ii = np.zeros_like(jj); 
    for i in range(rows_): jj[2 * i], ii[2 * i] = np.stack([J + 1, J, J], 1), np.stack([J * 0 + i, J * 0 + i, J * 0 + i + 1], 1); jj[2 * i + 1], ii[2 * i + 1] = np.stack([J + 1, J, J + 1], 1), np.stack([J * 0 + i, J * 0 + i + 1, J * 0 + i + 1], 1)
    jj, ii = jj.reshape(-1, 3), ii.reshape(-1, 3); aa = allang[ii, jj % m] + np.where(jj == m, turn * 2 * np.pi, 0); aa -= 2 * np.pi * np.floor(aa.min(1, keepdims=True) / (2 * np.pi)); x = aa / (2 * np.pi) * wide; over = x.max(1) > wide + 7; x[over] = np.minimum(x[over], wide + 7); cu = np.stack([(x0 + x) / W1, (depth[ii] + .5) / H0], 2); cu = cu if outw else cu[:, ::-1]
    N1 = malha.normals(Q, np.concatenate([up.F[lab[up.F[:, 0]] == main_], Fn])); C1 = np.concatenate([cu, N1[Fn]], 2)
    # Below the cut: the legs up to the shins, and the scarf.
    y = low.P[:, 1]; legs = np.zeros(len(low.P), bool)
    for s in (1, -1):
        k = (low.P[:, 0] * s > 0); an = np.median(low.P[k & (np.abs(y - .055 * height) < .01 * height)], 0); hip = np.array([an[0] * .9, .5 * height, c[2]]); tt = np.clip((y - an[1]) / (hip[1] - an[1]), 0, 1)[:, None]; b = an + (hip - an) * tt; legs |= k & ((np.hypot(low.P[:, 0] - b[:, 0], low.P[:, 2] - b[:, 2]) < .066 * u) | (y < hem - .03 * u))
    warm = low.V[:, 0] > 1.15 * low.V[:, 2]; keepf = (legs & (warm | (y < hem - .03 * u)))[low.F].all(1) & (low.P[low.F][:, :, 1].max(1) < hem + .20 * u); lb = corpo.pieces(low.F[keepf], len(low.P)); feet = np.unique(lb[(y < .05 * u) & legs]); big = np.bincount(lb[low.F[keepf][:, 0]], minlength=len(low.P)); feet = feet[big[feet] > 400]; leg = keepf & np.isin(lb[low.F[:, 0]], feet)
    shawl = (malha.Net(low.F, len(low.P)).smooth(((low.V @ LUM > .07) & (low.V[:, 0] > 1.3 * low.V[:, 2])) * 1.0, 12) > .4) & (y > hem + .24 * u) & (np.hypot(low.P[:, 0] - c[0], low.P[:, 2] - c[2]) > pick(broad, np.arctan2(low.P[:, 0] - c[0], low.P[:, 2] - c[2])) - .022 * u); sf = shawl[low.F].sum(1) >= 2; ls = corpo.pieces(low.F[sf], len(low.P)); many = np.bincount(ls[low.F[sf][:, 0]], minlength=len(low.P)); sf &= many[ls[low.F[:, 0]]] > 300; print('PERNAS', int(leg.sum()), 'até', low.P[low.F[leg]][:, :, 1].max().round(3), 'CACHECOL', int(sf.sum()), 'triângulos')
    keep = leg | sf; old = lab[up.F[:, 0]] == main_; Pn = np.concatenate([Q, low.P]); FF = np.concatenate([up.F[old], Fn, low.F[keep] + len(Q)]); squeeze = np.array([W0 / W1, 1, 1, 1, 1]); CC = np.concatenate([up.C[old] * squeeze, C1, low.C[keep] * squeeze]); flat = np.concatenate([Pn[FF].reshape(-1, 3), CC.reshape(-1, 5)], 1); keys, back = np.unique(np.round(flat * 1e6).astype(np.int64), axis=0, return_inverse=True); back = back.reshape(-1); some = np.zeros((len(keys), 8)); some[back] = flat
    write(out, some[:, :3], some[:, 5:8], some[:, 3:5], back.reshape(-1, 3), [picture(colour, os.path.join(tmp, 'c.png')), picture(normal, os.path.join(tmp, 'n.png')), picture(orm, os.path.join(tmp, 'o.png'))]); print('SAIA', out, len(some), 'pontos', len(FF), 'triângulos, dos quais novos', len(Fn))


if __name__ == '__main__':
    a = sys.argv[sys.argv.index('--') + 1:]; main(a[0], a[1], *map(float, a[2:5]))
