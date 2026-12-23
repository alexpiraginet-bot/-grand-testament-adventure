"""Puts the parts together in `ios/Dados/oficina`: pecas.bin and its list. `-- PARTS OUT`.

Of each piece, in this order: places (3 × uint16 in its box), normals (octahedral, 2 × int16), uv (2 × uint16 in their box),
colour (3 × uint8, square root over the brightest) and triangles (uint16), each block padded to 4 bytes."""
import hashlib, json, os, sys; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from base import *
from folha import load

LIMIT = {'toldo': 900, 'saco': 900, 'saco aberto': 700, 'pilha de sacos': 2500, 'rocha': 500, 'afloramento': 1200, 'muro': 900, 'lenha': 900, 'feixe': 600, 'tenda': 1600, 'prensa': 1500, 'gaiola': 700, 'remos': 500, 'proa': 700, 'popa': 700}
parts, out = wanted(); body, rows = bytearray(), []


def pack(a, kind):
    b = np.ascontiguousarray(a).astype(kind).tobytes(); body.extend(b + bytes(-len(b) % 4))


for part in ('toldos', 'sacos', 'redes', 'pedras', 'madeiras'):
    for p in load(os.path.join(parts, part + '.npz')):
        P, UV, C, N, F = p['P'], p['UV'], p['C'], p['N'], p['F']; area = np.linalg.norm(face_normals(P, F), axis=1); F = F[area > 1e-10]
        # Only what is used, and the same corner once.
        used, back = np.unique(F, return_inverse=True); F = back.reshape(-1, 3); P, UV, C, N = P[used], UV[used] - np.floor(UV[used].min(0)), C[used], N[used]
        agree = ((face_normals(P, F) * N[F].mean(1)).sum(1) > 0).mean(); low, size = P.min(0), np.maximum(np.ptp(P, axis=0), 1e-6); ul, us = UV.min(0), np.maximum(np.ptp(UV, axis=0), 1e-6); bright = C.max()
        n = N / np.abs(N).sum(1)[:, None]; o = np.where(n[:, 2:] < 0, (1 - np.abs(n[:, [1, 0]])) * np.where(n[:, :2] < 0, -1, 1), n[:, :2]); at = len(body)
        pack(np.round((P - low) / size * 65535), '<u2'); pack(np.round(o * 32767), '<i2'); pack(np.round((UV - ul) / us * 65535), '<u2'); pack(np.round(np.sqrt(C / bright) * 255), 'u1'); pack(F, '<u2')
        name = p['name'].split(' / ')[1]; key = name if name in LIMIT else name.rsplit(' ', 1)[0]; assert name.endswith('longe') or len(P) <= LIMIT.get(key, 99999), (name, len(P)); assert len(P) < 65536
        rows.append(dict(name=p['name'], material=p['material'], vertices=len(P), triangles=len(F), offset=at, low=np.round(low, 5).tolist(), size=np.round(size, 5).tolist(), uv=np.round([*ul, *us], 5).tolist(), bright=round(float(bright), 5)))
        print(f"{p['name']:28} {p['material']:7} {len(P):5} v {len(F):5} t  {np.round(low, 2).tolist()} … {np.round(low + size, 2).tolist()}  faces with their normal {agree:.0%}")
os.makedirs(out, exist_ok=True); open(os.path.join(out, 'pecas.bin'), 'wb').write(body)
open(os.path.join(out, 'pecas.json'), 'w', encoding='utf-8', newline='').write('{"origem": "ios/tools/oficina, Blender ' + bpy.app.version_string + '", "licenca": "MIT, obra própria do projeto", "bytes": %d, "sha256": "%s", "pecas": [\n' % (len(body), hashlib.sha256(body).hexdigest()) + ',\n'.join(json.dumps(r, ensure_ascii=False) for r in rows) + '\n]}\n'); print('TOTAL', len(rows), 'pieces', round(len(body) / 1e6, 2), 'MB', sum(r['vertices'] for r in rows), 'vertices')
