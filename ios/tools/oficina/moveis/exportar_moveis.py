"""Puts what moves in `ios/Dados/oficina`: moveis.bin and its list. `-- PARTS OUT`.

Of each mesh, in this order: places at rest (3 × uint16 in their box), normals (octahedral, 2 × int16), uv (2 × uint16 in their box), colour
(3 × uint8, square root over the brightest), joints (4 × uint8), weights (4 × uint8, together 255) and triangles (uint16). Of each clip, at
30 frames a second and joint after joint: turns (x y z w, 4 × int16), then places of the joints (3 × uint16 in the box of the clip).
Every block is padded to 4 bytes. Skinning: joint place + turn · (vertex − joint at rest)."""
import hashlib, json, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import numpy as np
from peca import moving

parts, out = sys.argv[sys.argv.index('--') + 1:][:2]; body, rows = bytearray(), []
r5 = lambda a: np.round(np.asarray(a, float), 5).tolist()


def pack(a, kind):
    b = np.ascontiguousarray(a).astype(kind).tobytes(); body.extend(b + bytes(-len(b) % 4))


def box(a): low = a.reshape(-1, a.shape[-1]).min(0); return low, np.maximum(np.ptp(a.reshape(-1, a.shape[-1]), axis=0), 1e-6)


def mesh(m):
    P, UV, C, N, F = m['P'], m['UV'], m['C'], m['N'], m['F']; F = F[np.linalg.norm(np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]]), axis=1) > 1e-11]
    used, back = np.unique(F, return_inverse=True); F = back.reshape(-1, 3); P, UV, C, N = P[used], UV[used] - np.floor(UV[used].min(0) + 1e-6), C[used], N[used]; J, W = m['joints'][used], m['weights'][used]
    (low, size), (ul, us), bright, at = box(P), box(UV), C.max(), len(body); n = N / np.abs(N).sum(1)[:, None]; o = np.where(n[:, 2:] < 0, (1 - np.abs(n[:, [1, 0]])) * np.where(n[:, :2] < 0, -1, 1), n[:, :2]); assert len(P) < 65536 and (W.astype(int).sum(1) == 255).all()
    pack(np.round((P - low) / size * 65535), '<u2'); pack(np.round(o * 32767), '<i2'); pack(np.round((UV - ul) / us * 65535), '<u2'); pack(np.round(np.sqrt(C / bright) * 255), 'u1'); pack(J, 'u1'); pack(W, 'u1'); pack(F, '<u2')
    return dict(vertices=len(P), triangles=len(F), offset=at, low=r5(low), size=r5(size), uv=r5([*ul, *us]), bright=round(float(bright), 5))


def reach(t, clip):
    """The box of everything the clip does, for the camera: from the drawn vertices themselves."""
    from peca import posed
    k = range(0, len(clip['q']), 3); name = next(n for n, c in t['clips'].items() if c is clip); a = np.array([(q.min(0), q.max(0)) for q in (posed(t, name, i)[0] for i in k)]); return a[:, 0].min(0), a[:, 1].max(0)


for part in ('rede', 'toldo', 'saco', 'saco-aberto', 'corda', 'cesto', 'vela'):
    path = os.path.join(parts, part + '.pkl')
    if not os.path.exists(path): continue
    t = moving(path); start = len(body); row = dict(name=t['name'], material=t['material'], like=t['like'], joints=r5(t['joints'])); row['near'] = mesh(t['near'])
    if t.get('far'): row['far'] = mesh(t['far'])
    row['clips'] = []; lows, highs = [t['near']['P'].min(0)], [t['near']['P'].max(0)]
    for name, c in t['clips'].items():
        low, size = box(c['p']); at = len(body); pack(np.round(c['q'] * 32767), '<i2'); pack(np.round((c['p'] - low) / size * 65535), '<u2'); a, b = reach(t, c); lows.append(a); highs.append(b)
        line = dict(name=name, frames=len(c['q']), loop=c['loop'], offset=at, low=r5(low), size=r5(size), error=round(c['error'], 2), worst=round(c['worst'], 2)); line.update({k: np.round(c[k], 4).tolist() for k in ('height', 'way') if k in c}); row['clips'].append(line)
    low, high = np.min(lows, 0), np.max(highs, 0); row['reach'] = r5([*low, *high]); rows.append(row)
    print(f"{t['name']:12} {t['material']:7} {row['near']['vertices']:5} v {row['near']['triangles']:5} t, {row.get('far', dict(vertices=0))['vertices']:4} far, {len(t['joints']):3} joints, {len(row['clips'])} clips, {(len(body) - start) / 1000:.0f} kB, reach {np.round(low, 2).tolist()} … {np.round(high, 2).tolist()}")
assert len(body) < 2_500_000; os.makedirs(out, exist_ok=True); open(os.path.join(out, 'moveis.bin'), 'wb').write(body)
open(os.path.join(out, 'moveis.json'), 'w', encoding='utf-8', newline='').write('{"origem": "ios/tools/oficina/moveis, Blender ' + bpy.app.version_string + '", "licenca": "MIT, obra própria do projeto", "bytes": %d, "sha256": "%s", "fps": 30, "pecas": [\n' % (len(body), hashlib.sha256(body).hexdigest()) + ',\n'.join(json.dumps(r, ensure_ascii=False) for r in rows) + '\n]}\n'); print('TOTAL', len(rows), 'pieces', round(len(body) / 1e6, 3), 'MB')
