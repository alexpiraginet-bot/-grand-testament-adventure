"""barra.py ENTRADA.glb SAIDA.glb [centimetros]
The hem of the finished hero, after `boca.py`. His tunic was cut to eight centimetres above the ground, and in a walk it hid half of the foot that he
lifts behind him: whoever follows him saw a bell that glides. Here the skirt is `centimetros` (4) shorter, taken from the length between the thigh and
the hem, so that nothing at the belt and the hips changes. The joints of the cloth and the skin on them go up together, in the bytes where they lie;
triangles, pictures, weights and the mantle are those of the file that comes in."""
import json, struct, sys
import numpy as np

KIND = {5126: np.float32, 5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16}
WIDE = dict(VEC2=2, VEC3=3, VEC4=4, MAT4=16)
TOP = 0.602     # metres: the row of the cloth at the middle of the thigh, and all above it, stays


def turn(q):
    x, y, z, w = q
    return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                     [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


def main(source, target, up=4.0, top=TOP):
    b = bytearray(open(source, 'rb').read()); n = struct.unpack_from('<I', b, 12)[0]; g = json.loads(b[20:20 + n]); start = 28 + n; nodes = g['nodes']

    def lay(i):
        a = g['accessors'][i]; v = g['bufferViews'][a['bufferView']]; kind = np.dtype(KIND[a['componentType']]); wide = WIDE[a['type']]
        return np.ndarray((a['count'], wide), kind, b, start + v.get('byteOffset', 0) + a.get('byteOffset', 0), (v.get('byteStride') or wide * kind.itemsize, kind.itemsize))
    above = {c: i for i, q in enumerate(nodes) for c in q.get('children', [])}

    def stand(i):
        q = nodes[i]; t = np.eye(4); t[:3, :3] = turn(q.get('rotation', [0, 0, 0, 1])) * q.get('scale', [1, 1, 1]); t[:3, 3] = q.get('translation', [0, 0, 0])
        return stand(above[i]) @ t if i in above else t
    skin = g['skins'][0]; joints = skin['joints']; names = [nodes[i].get('name', '') for i in joints]; bind = lay(skin['inverseBindMatrices']); old = [stand(i) for i in joints]
    tunic = np.array([s.startswith('cloth_tunic') for s in names]); hips = names.index('mixamorig:Hips')
    out = old[hips] @ bind[hips].astype(float).reshape(4, 4).T      # from the mesh to him as he stands, in metres
    part = g['meshes'][0]['primitives'][0]['attributes']; places = lay(part['POSITION']); assert places.dtype == np.float32
    own = lay(part['JOINTS_0']); weight = lay(part['WEIGHTS_0']).astype(float); weight /= weight.sum(1, keepdims=True); share = (weight * tunic[own]).sum(1)
    p = places.astype(float) @ out[:3, :3].T + out[:3, 3]; hem = p[share > .5][:, 1].min(); k = up / 100 / (top - hem)
    # Each joint goes to where its own column of the cloth is at the new height, as if the skirt had been cut there: only pushed up it would keep the
    # wide mouth of the longer one, and be blown open by a sudden stop.
    here = np.array([m[:3, 3] for m in old]); step = np.zeros_like(here); columns = {}
    for at in np.flatnonzero(tunic): columns.setdefault(names[at].rsplit('_', 1)[0], []).append(at)
    for column in columns.values():
        column = sorted(column, key=lambda at: here[at, 1]); y = here[column, 1]; to = y + np.maximum(0, top - y) * k
        step[column] = np.stack([np.interp(to, y, here[column, 0]), to, np.interp(to, y, here[column, 2])], -1) - here[column]
    way = (step[own] * weight[..., None]).sum(1); way[:, 1] = np.maximum(0, top - p[:, 1]) * k * share
    moved = np.abs(way).max(1) > 1e-5; p += way; places[moved] = ((p - out[:3, 3]) @ np.linalg.inv(out[:3, :3]).T)[moved]
    # First those nearer to the belt: a joint is told by the one above it.
    new = {i: m.copy() for i, m in zip(joints, old)}
    for at in np.flatnonzero(tunic): new[joints[at]][:3, 3] += step[at]
    for at in np.flatnonzero(tunic):
        i = joints[at]; nodes[i]['translation'] = (np.linalg.inv(new.get(above[i], stand(above[i]))) @ new[i])[:3, 3].tolist()
        bind[at] = (np.linalg.inv(new[i]) @ out).T.reshape(16)
    text = json.dumps(g, ensure_ascii=False, separators=(',', ':')).encode(); text += b' ' * (-len(text) % 4); rest = bytes(b[20 + n:])
    open(target, 'wb').write(struct.pack('<4sII', b'glTF', 2, 20 + len(text) + len(rest)) + struct.pack('<I4s', len(text), b'JSON') + text + rest)
    print(f'{target}: hem from {hem * 100:.1f} to {p[share > .5][:, 1].min() * 100:.1f} cm, {moved.sum()} of {len(p)} places, {tunic.sum()} joints')


if __name__ == '__main__': main(sys.argv[1], sys.argv[2], *map(float, sys.argv[3:]))
