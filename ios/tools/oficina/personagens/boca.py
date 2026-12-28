"""boca.py ENTRADA.glb SAIDA.glb [milimetros]
The mouth of the finished hero, after `cabelo.py`. He was sculpted with both lips in an arch whose ends hang, and whoever sees him from the front
takes him for worried. The joints of the corners cannot mend it: they move the skin beside the lips, the crease stays, and a pull of more than half a
centimetre is a grimace. Here both lips, the moustache and the skin around them go up together, nothing in the middle and `milimetros` (5) at the
corners, and it is gone within three centimetres. At 7 he smiles. Only places and normals of the skin change, in the bytes where they lie: triangles,
pictures, weights and joints are those of the file that comes in."""
import json, struct, sys
import numpy as np

KIND = {5126: np.float32, 5120: np.int8, 5122: np.int16}


def ease(x, a, b): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)


def lift(p, middle, half):
    """0 … 1 of the way up for places in millimetres as he stands: x to his left, y up, z ahead."""
    u, v = np.abs(p[:, 0] - middle[0]) / half, p[:, 1] - middle[1]
    along = np.where(u < 1, u ** 1.7, 1) * (1 - ease(u, 1.05, 2.0))
    return along * (1 - ease(v, 6, 26)) * (1 - ease(-v, 8, 30)) * ease(p[:, 2] - middle[2], -28, -8)


def main(source, target, up=5.0):
    b = bytearray(open(source, 'rb').read()); n = struct.unpack_from('<I', b, 12)[0]; g = json.loads(b[20:20 + n]); start = 28 + n

    def lay(i):
        a = g['accessors'][i]; v = g['bufferViews'][a['bufferView']]; kind = np.dtype(KIND.get(a['componentType'], np.float32)); wide = dict(VEC3=3, MAT4=16)[a['type']]
        assert a['componentType'] == 5126 or a.get('normalized'), 'places in whole numbers are not known here'
        return np.ndarray((a['count'], wide), kind, b, start + v.get('byteOffset', 0) + a.get('byteOffset', 0), (v.get('byteStride') or wide * kind.itemsize, kind.itemsize))
    part = g['meshes'][0]['primitives'][0]['attributes']; skin = g['skins'][0]; names = [g['nodes'][i].get('name', '') for i in skin['joints']]
    places, normals, bind = lay(part['POSITION']), lay(part['NORMAL']), lay(skin['inverseBindMatrices'])
    world = [None] * len(g['nodes'])

    def go(i, m):
        q = g['nodes'][i]; x, y, z, w = q.get('rotation', [0, 0, 0, 1]); t = np.eye(4)
        t[:3, :3] = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                              [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]]) * q.get('scale', [1, 1, 1]); t[:3, 3] = q.get('translation', [0, 0, 0])
        world[i] = m @ t
        for c in q.get('children', []): go(c, world[i])
    for i in g['scenes'][g.get('scene', 0)]['nodes']: go(i, np.eye(4))
    corners = [names.index('face_mouth_L'), names.index('face_mouth_R')]
    # From the mesh to him as he stands in the pose of the file, in millimetres.
    stand = world[skin['joints'][corners[0]]] @ bind[corners[0]].astype(float).reshape(4, 4).T; stand[:3] *= 1000
    ends = [world[skin['joints'][k]][:3, 3] * 1000 for k in corners]; middle = (ends[0] + ends[1]) / 2; half = abs(ends[0][0] - ends[1][0]) / 2
    p = places.astype(float) @ stand[:3, :3].T + stand[:3, 3]; way = up * lift(p, middle, half); moved = way > .01
    # The normals turn with the slope of the way up.
    slope = np.stack([(lift(p + np.eye(3)[k] * .5, middle, half) - lift(p - np.eye(3)[k] * .5, middle, half)) * up for k in range(3)], -1)
    turn = stand[:3, :3] / np.linalg.norm(stand[0, :3]); kind = normals.dtype; scale = 1 if kind == np.float32 else np.iinfo(kind).max
    m = (normals / scale).astype(float) @ turn.T; m -= slope * (m[:, 1:2] / (1 + slope[:, 1:2])); m = m / (np.linalg.norm(m, axis=1, keepdims=True) + 1e-12) @ turn
    p[:, 1] += way; back = np.linalg.inv(stand[:3, :3])
    places[moved] = ((p - stand[:3, 3]) @ back.T)[moved]; normals[moved] = (m * scale if kind == np.float32 else np.round(m * scale))[moved]
    open(target, 'wb').write(b)
    print(f'{target}: {moved.sum()} of {len(p)} places, up to {way.max():.1f} mm, half a mouth is {half:.0f} mm')


if __name__ == '__main__': main(sys.argv[1], sys.argv[2], *map(float, sys.argv[3:]))
