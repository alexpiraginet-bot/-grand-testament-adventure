# assar.py [--conferir]: the walks of ios/Dados/andares.json, from 29 recordings of the 100STYLE set (CC BY 4.0, Ian Mason, Sebastian Starke, Taku Komura).
# Every joint is described over one stride by harmonics, and how these change with the speed and with the bend of the way. All the strides of a recording
# take part, straight and curved, and for an even walk their mirror images too, so that nothing of the small room of the recordings is left in the result.
# Runs with the Python of Blender (numpy). Recordings: CEM_ESTILOS, see bvh.py.
import base64, json, sys, zlib
import numpy as np
from bvh import *
from passadas import path, strikes

H, OUT = 8, '../../Dados/andares.json'
# name in the game: recording, whether the left and right side walk alike
WALKS = {'passeio': ('Neutral_FW', True), 'firme': ('Proud_FW', True), 'pressa': ('Rushed_FW', True), 'trote': ('Neutral_FR', True),
         'idoso': ('Old_FW', True), 'pesado': ('Heavyset_FW', True), 'recolhido': ('Monk_FW', True), 'maos-atras': ('ArmsBehindBack_FW', True), 'curvado': ('BentForward_FW', True),
         'abatido': ('Depressed_FW', True), 'alegre': ('Elated_FW', True), 'ombros': ('SwingShoulders_FW', True),
         'tateando': ('InTheDark_FW', True), 'manco': ('LimpLeft_FW', False), 'arrasta': ('DragLeftLeg_FW', False), 'cajado': ('WalkingStickRight_FW', False)}
JOINTS = ['Hips', 'Chest2', 'Chest4', 'Neck', 'Head', 'LeftCollar', 'LeftShoulder', 'LeftElbow', 'LeftWrist', 'RightCollar', 'RightShoulder', 'RightElbow', 'RightWrist',
          'LeftHip', 'LeftKnee', 'LeftAnkle', 'LeftToe', 'RightHip', 'RightKnee', 'RightAnkle', 'RightToe']
# How somebody stands who is waiting: name in the game and recording.
STANDS = {'passeio': 'Neutral_ID', 'firme': 'Proud_ID', 'idoso': 'Old_ID', 'pesado': 'Heavyset_ID', 'recolhido': 'Monk_ID', 'abatido': 'Depressed_ID', 'cajado': 'WalkingStickRight_ID'}
STAND_RATE, STAND_SECONDS = 8, 16
# The joint above in this shorter list.
ABOVE = [-1, 0, 1, 2, 3, 2, 5, 6, 7, 2, 9, 10, 11, 0, 13, 14, 15, 0, 17, 18, 19]
LEG, ANKLE = 0.869, 0.1286  # hip to ankle, and the ankle over the ground of somebody who stands


def log(q):
    q = q * np.where(q[..., 3:] < 0, -1, 1); s = np.linalg.norm(q[..., :3], axis=-1, keepdims=True)
    return q[..., :3] * np.where(s > 1e-9, 2 * np.arctan2(s, q[..., 3:]) / np.maximum(s, 1e-9), 2)


def exp(v):
    a = np.linalg.norm(v, axis=-1, keepdims=True); return np.concatenate([v * np.where(a > 1e-9, np.sin(a / 2) / np.maximum(a, 1e-9), 0.5), np.cos(a / 2)], -1)


def basis(p): return np.stack([np.ones_like(p)] + [f(2 * np.pi * k * p) for k in range(1, H + 1) for f in (np.cos, np.sin)], -1)


def channels(m):
    """Per frame: turns of the joints against the one above (the hips against the way), then the place of the hips and of both ankles over the way, in lengths of the leg."""
    s, speed, yaw = path(m); way = about(1, yaw); back = quat_inv(way); idx = [m.of(j) for j in JOINTS]
    w = quat_mul(back[:, None], m.world[:, idx]); local = np.stack([w[:, k] if a < 0 else quat_mul(quat_inv(w[:, a]), w[:, k]) for k, a in enumerate(ABOVE)], 1)
    def over(j): d = m[j].copy(); d[:, [0, 2]] -= s; return turn(back, d) / LEG
    return np.concatenate([log(local).reshape(len(s), -1), over('Hips'), over('LeftAnkle'), over('RightAnkle')], 1), s, speed, yaw


SWAP = [0, 1, 2, 3, 4, 9, 10, 11, 12, 5, 6, 7, 8, 17, 18, 19, 20, 13, 14, 15, 16]
def mirror(c):
    """The same walk in a mirror: x changes its side, so turns about y and z change theirs, and left becomes right."""
    n = len(JOINTS); r = c[:, :3 * n].reshape(-1, n, 3)[:, SWAP] * [1, -1, -1]; p = c[:, 3 * n:].reshape(-1, 3, 3)[:, [0, 2, 1]] * [-1, 1, 1]
    return np.concatenate([r.reshape(len(c), -1), p.reshape(len(c), -1)], 1)


def strides(m):
    c, s, speed, yaw = channels(m); L, R = strikes(m, 'Left', s, yaw), strikes(m, 'Right', s, yaw); out = []
    for own, other, data in ((L, R, c), (R, L, mirror(c))):
        for a, b in zip(own, own[1:]):
            mid = [x for x in other if a < x < b]; t = (b - a) * m.step
            if len(mid) != 1 or not 0.5 < t < 2.4 or a < 8 or b > len(c) - 8: continue
            sign = 1 if data is c else -1
            out.append(dict(data=data[a:b], bend=sign * (yaw[b] - yaw[a]), speed=speed[a:b].mean(), time=t, other=(mid[0] - a) / (b - a), mirrored=data is not c))
    if len(L) < len(R) / 2:
        # A leg that is dragged has no strike of the heel: the good one tells the time, half a stride later.
        for a, b in zip(R, R[1:]):
            h, t = (b - a) // 2, (b - a) * m.step
            if 0.5 < t < 2.6 and b + h < len(c) - 8: out.append(dict(data=c[a + h:b + h], bend=yaw[b + h] - yaw[a + h], speed=speed[a + h:b + h].mean(), time=t, other=0.5, mirrored=False))
    return out


def stand(name):
    """A loop of somebody who waits: the same numbers as a walk, over the middle between his feet."""
    m = Motion(name); idx = [m.of(j) for j in JOINTS]; mid = (m['LeftAnkle'] + m['RightAnkle']).mean(0) / 2; mid[1] = 0
    x = turn(m.world[:, m.of('Hips')], np.array([0, 0, 1.0])).mean(0); back = quat_inv(about(1, np.arctan2(x[0], x[2])))
    w = quat_mul(np.broadcast_to(back, (len(m.root), 1, 4)), m.world[:, idx]); local = np.stack([w[:, k] if a < 0 else quat_mul(quat_inv(w[:, a]), w[:, k]) for k, a in enumerate(ABOVE)], 1)
    c = np.concatenate([log(local).reshape(len(m.root), -1)] + [turn(back, m[j] - mid) / LEG for j in ('Hips', 'LeftAnkle', 'RightAnkle')], 1)
    n, fade = int(STAND_SECONDS / m.step), int(2.5 / m.step)
    if len(c) < n + fade: n = len(c) - fade
    k = 3 * len(JOINTS); c[:, [k + 1, k + 4, k + 7]] += ANKLE / LEG - c[:, [k + 4, k + 7]].mean()
    # The quietest part, closed by a soft passage from its end to what came before its beginning.
    moves = np.abs(np.diff(c, axis=0)).sum(1); total = np.convolve(moves, np.ones(n + fade - 1), 'valid'); a = int(total.argmin())
    body, tail = c[a + fade:a + fade + n].copy(), c[a:a + fade]; k = 0.5 - 0.5 * np.cos(np.pi * np.arange(fade) / fade); body[-fade:] = body[-fade:] * (1 - k)[:, None] + tail * k[:, None]
    count = round(n * m.step * STAND_RATE); wide = np.concatenate([body] * 3); g = np.hanning(int(0.3 / m.step) | 1); g /= g.sum(); r = len(g) // 2
    return np.stack([(wide[p - r:p + r + 1] * g[:, None]).sum(0) for p in (n + np.arange(count) * n / count).astype(int)]), n * m.step


def fit(name, even):
    m = Motion(name); st = [s for s in strides(m) if even or not s['mirrored']]
    # Strides in which something else happened are not taken: their time is far from that of the others.
    t = np.median([s['time'] for s in st]); st = [s for s in st if abs(s['time'] / t - 1) < 0.16]; v0 = np.median([s['speed'] for s in st if abs(s['bend']) < 0.5] or [s['speed'] for s in st])
    coef = []
    for s in st:
        n = len(s['data']); B = basis(np.arange(n) / n); coef.append(np.linalg.lstsq(B, s['data'], rcond=None)[0].ravel())
    Y = np.array(coef); bend = np.array([s['bend'] for s in st]); dv = np.array([s['speed'] for s in st]) - v0
    def solve(w):
        X = np.stack([np.ones(len(st)), bend, bend ** 2, dv], 1); W = w[:, None]; A = (X * W).T @ X + np.diag([0, 0.4, 0.4, 0.25]); return np.linalg.solve(A, (X * W).T @ Y), X
    w = np.exp(-(bend / 1.1) ** 2) + 0.05
    for _ in range(5):
        beta, X = solve(w); e = np.sqrt(((Y - X @ beta) ** 2).sum(1)); w = (np.exp(-(bend / 1.1) ** 2) + 0.05) * np.minimum(1, 1.3 * np.median(e) / np.maximum(e, 1e-9))
    def line(y): X = np.stack([np.ones(len(st)), np.abs(bend), dv], 1); return np.linalg.lstsq(X * np.sqrt(w)[:, None], y * np.sqrt(w), rcond=None)[0]
    time = line(np.array([s['time'] for s in st])); spread = np.std([s['time'] for s in st]) / t
    n = Y.shape[1] // (2 * H + 1); shape = (2 * H + 1, n)
    # The ground of the recordings is a little uneven: the ankle over a flat foot tells where it was.
    p, k, other = np.linspace(0.14, 0.34, 21), 3 * len(JOINTS), np.median([s['other'] for s in st]); mean = beta[0].reshape(shape)
    low = ((basis(p) @ mean)[:, k + 4].mean() + (basis(p + other) @ mean)[:, k + 7].mean()) / 2; mean[0, [k + 1, k + 4, k + 7]] += ANKLE / LEG - low
    return dict(speed=float(v0), time=float(time[0]), timeBySpeed=float(time[2]), other=float(np.median([s['other'] for s in st])), strides=len(st), unevenness=float(spread),
                mean=beta[0].reshape(shape), bend=beta[1].reshape(shape), bySpeed=beta[3].reshape(shape), rest=float(np.degrees(np.sqrt((((Y - X @ beta) ** 2).reshape(len(st), *shape)[:, :, :3 * len(JOINTS)]).sum(1).mean()) / np.sqrt(2))))


def pack(a, scale): return base64.b64encode(np.clip(np.round(a.T.ravel() * scale), -32767, 32767).astype('<i2').tobytes()).decode()


if __name__ == '__main__':
    from concurrent.futures import ProcessPoolExecutor
    walks = {}
    for name, (file, even) in WALKS.items():
        g = fit(file, even); walks[name] = g
        print(f"{name:11} {file:22} {g['strides']:4} passadas  {g['speed']:.2f} m/s  {g['time']:.2f} s ({g['timeBySpeed']:+.2f} s por m/s)  passo {g['speed']*g['time']/2:.2f} m  outro pé {g['other']:.2f}  desvio {g['rest']:.1f}°")
    stands = {}
    for name, file in STANDS.items():
        c, seconds = stand(file); stands[name] = (c, seconds); a = c[:, :3 * len(JOINTS)]; print(f"parado {name:11} {len(c)} instantes, {seconds:.1f} s, move em média {np.degrees(np.ptp(a, 0).mean()):.1f}°")
    scale = 1e4
    def walk(g): return {k: round(g[k], 4) for k in ('speed', 'time', 'timeBySpeed', 'other', 'unevenness')} | {'strides': g['strides']} | {k: pack(g[k], scale) for k in ('mean', 'bend', 'bySpeed')}
    out = {'version': 1, 'source': 'The 100STYLE Dataset - Ian Mason, Sebastian Starke, Taku Komura. CC BY 4.0. https://zenodo.org/records/8127870', 'harmonics': H, 'scale': scale,
           'joints': JOINTS, 'above': ABOVE, 'leg': LEG, 'ankle': ANKLE, 'walks': {k: walk(g) for k, g in walks.items()},
           'stands': {k: {'seconds': round(t, 3), 'count': len(c), 'frames': base64.b64encode(np.clip(np.round(c * scale), -32767, 32767).astype('<i2').tobytes()).decode()} for k, (c, t) in stands.items()}}
    text = json.dumps(out, separators=(',', ':'))
    if '--conferir' in sys.argv:
        old = json.load(open(OUT)); same = old['joints'] == JOINTS and old['walks'].keys() == out['walks'].keys()
        for k in walks if same else ():
            a, b = [np.frombuffer(base64.b64decode(x['walks'][k]['mean']), '<i2').astype(int) for x in (old, out)]; same &= np.abs(a - b).max() < 20
        print('andares.json', 'confere.' if same else 'NÃO CONFERE'); sys.exit(not same)
    open(OUT, 'w', newline='\n').write(text + '\n'); print(OUT, len(text) // 1024, 'KB')
