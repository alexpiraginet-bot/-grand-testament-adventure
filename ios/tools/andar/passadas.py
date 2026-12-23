# Strides in the frame of the smoothed path: which are straight, how fast, how even.
import sys, numpy as np
from bvh import *
def path(m, window=1.15):
    n = int(window / m.step) | 1; h = m['Hips'][:, [0, 2]]; k = np.hanning(n + 2)[1:-1]; k /= k.sum()
    p = np.pad(h, ((n // 2, n // 2), (0, 0)), 'reflect', reflect_type='odd'); s = np.stack([np.convolve(p[:, i], k, 'valid') for i in (0, 1)], 1)
    v = np.gradient(s, axis=0) / m.step; speed = np.linalg.norm(v, axis=1); yaw = np.unwrap(np.arctan2(v[:, 0], v[:, 1])); return s, speed, yaw
def strikes(m, side, s, yaw):
    d = np.stack([np.sin(yaw), np.cos(yaw)], 1); a = ((m[side + 'Ankle'][:, [0, 2]] - s) * d).sum(1); a = np.convolve(a, np.ones(5) / 5, 'same'); r = int(0.24 / m.step)
    out = [i for i in range(r, len(a) - r) if a[i] == a[i - r:i + r + 1].max() and a[i] > 0.05]; return [x for k, x in enumerate(out) if k == 0 or x - out[k - 1] > r]
if __name__ == '__main__':
    for name in sys.argv[1:]:
        m = Motion(name); s, speed, yaw = path(m); L = strikes(m, 'Left', s, yaw); R = strikes(m, 'Right', s, yaw); rows = []
        for a, b in zip(L, L[1:]):
            r = [x for x in R if a < x < b]
            if len(r) != 1 or not 0.5 < (b - a) * m.step < 2.4: continue
            rows.append((np.degrees(yaw[b] - yaw[a]), speed[a:b].mean(), (b - a) * m.step, (r[0] - a) / (b - a), a))
        r = np.array(rows); bend = np.abs(r[:, 0]); q = lambda x: np.percentile(x, [10, 50, 90]).round(2)
        best = (None, 1e9)
        for k in range(len(r) - 3):
            if all(abs(r[k + i, 4] + r[k + i, 2] / m.step - r[k + i + 1, 4]) < 2 for i in range(3)):
                c = bend[k:k + 4].max()
                if c < best[1]: best = (k, c)
        print(f"{name:22} passadas {len(r):3} curva {q(bend)} vel {q(r[:,1])} dur {q(r[:,2])} direita em {q(r[:,3])} | retas<12°: {(bend<12).sum():3} vel {np.median(r[bend<12,1]) if (bend<12).any() else 0:.2f} | melhor quarteto {best[1]:.0f}°")
