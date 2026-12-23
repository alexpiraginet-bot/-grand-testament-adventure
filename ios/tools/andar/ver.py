# ver.py OUT.png [walk[@speed] ...]: twelve moments of a stride of each walk of andares.json as a figure of lines, from the side and from the front, and how much the foot on the ground slides.
import base64, json, sys, numpy as np, OpenImageIO as oiio
from assar import *
A = json.load(open(OUT)); OFF = Motion('Neutral_ID', cut=False).offset; M0 = Motion('Neutral_ID', cut=False); idx = [M0.of(j) for j in JOINTS]
def between(k):  # step from the joint above in the short list, with everything at rest
    j, a, p = idx[k], idx[ABOVE[k]], np.zeros(3)
    while j != a: p += OFF[j]; j = M0.parent[j]
    return p
STEP = [np.zeros(3)] + [between(k) for k in range(1, len(JOINTS))]
def read(w, part): return np.frombuffer(base64.b64decode(A['walks'][w][part]), '<i2').reshape(-1, 2 * H + 1).T / A['scale']
def pose(w, v, bend, p):
    g = A['walks'][w]; c = basis(p) @ (read(w, 'mean') + read(w, 'bend') * bend + read(w, 'bySpeed') * (v - g['speed'])); n = len(JOINTS); q = exp(c[:, :3 * n].reshape(-1, n, 3)); W, P = [None] * n, [None] * n
    for k, a in enumerate(ABOVE):
        W[k] = q[:, k] if a < 0 else quat_mul(W[a], q[:, k]); P[k] = c[:, 3 * n:3 * n + 3] * LEG if a < 0 else P[a] + turn(W[a], np.broadcast_to(STEP[k], (len(p), 3)))
    head = P[4] + turn(W[4], np.broadcast_to([0, .17, 0], (len(p), 3))); toes = [P[k] + turn(W[k], np.broadcast_to([0, -.013, .05], (len(p), 3))) for k in (16, 20)]
    return np.stack(P + [head] + toes, 1), c[:, 3 * n + 3:].reshape(-1, 2, 3) * LEG, g['time'] + g['timeBySpeed'] * (v - g['speed'])
LINES = [(0, 1), (1, 2), (2, 3), (3, 4), (4, 21), (2, 5), (5, 6), (6, 7), (7, 8), (2, 9), (9, 10), (10, 11), (11, 12), (0, 13), (13, 14), (14, 15), (15, 16), (16, 22), (0, 17), (17, 18), (18, 19), (19, 20), (20, 23)]
if __name__ == '__main__':
    names = sys.argv[2:]; S = 105; W, HH = 12 * 125, len(names) * 2 * 205; img = np.full((HH, W, 3), .07, np.float32); yy, xx = np.mgrid[0:HH, 0:W]
    def dash(a, b, c):
        d = b - a; l = max(1e-6, d @ d); lo, hi = np.floor(np.minimum(a, b) - 3).astype(int), np.ceil(np.maximum(a, b) + 3).astype(int); lo = np.maximum(lo, 0); s = (slice(lo[1], hi[1]), slice(lo[0], hi[0])); x, y = xx[s] - a[0], yy[s] - a[1]
        t = np.clip((x * d[0] + y * d[1]) / l, 0, 1); k = np.clip(2.3 - np.hypot(x - t * d[0], y - t * d[1]), 0, 1)[..., None]; img[s] = img[s] * (1 - k) + np.array(c) * k
    for r, n in enumerate(names):
        w, _, v = n.partition('@'); v = float(v or A['walks'][w]['speed']); p = np.arange(12) / 12; P, ank, T = pose(w, v, 0, p)
        for col in range(12):
            for view, ax in ((0, 2), (1, 0)):
                o = np.array([col * 125 + 62, r * 410 + view * 205 + 195])
                dash(o - [55, 0], o + [55, 0], (.25, .22, .2))
                for a, b in LINES:
                    k = (.95, .55, .3) if a in (5, 6, 7, 13, 14, 15, 16) else (.4, .7, .95) if a in (9, 10, 11, 17, 18, 19, 20) else (.9, .88, .8)
                    f = lambda i: o + np.array([P[col, i, ax] * S * (1 if view == 0 else -1), -P[col, i, 1] * S]); dash(f(a), f(b), k)
        q = np.arange(240) / 240; P, ank, T = pose(w, v, 0, q); toe = P[:, 16]; an = P[:, 15]; low = np.minimum(toe[:, 1], an[:, 1] - .097); on = low < low.min() + .012
        z = an[:, 2] + v * T * q; mid = on & (q > .08) & (q < .42); print(f"{n:16} passada {T:.2f} s, {v*T:.2f} m; apoio {on.mean()*100:.0f}%; tornozelo anda {100*np.ptp(z[mid]) if mid.any() else 0:.1f} cm no apoio; sobe {100*np.ptp(P[:,0,1]):.1f} cm; lado {100*np.ptp(P[:,0,0]):.1f} cm; largura {100*(P[q<.3,15,0].mean()-P[(q>.5)&(q<.8),19,0].mean()):.0f} cm")
    o = oiio.ImageOutput.create(sys.argv[1]); o.open(sys.argv[1], oiio.ImageSpec(W, HH, 3, oiio.UINT8)); o.write_image(img); o.close()
