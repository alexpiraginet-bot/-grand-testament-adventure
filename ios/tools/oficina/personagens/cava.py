"""The armhole of the right sleeve of the hero, for `manga.py`.
The tunic he was sculpted with is good cloth all over chest, shoulder and back, with neckline and stripes; only its narrow sleeve is torn from the body
in the armpit. So it is kept up to one smooth line around the arm, and faces that the line crosses are cut on it and not left out whole. The woven
sleeve begins at the very corners of that line, with their places, normals and weights: a seam, not an edge that lies on another."""
import numpy as np
import figura
from linho import raster

# The armhole as he was cut, by the angle around the arm (0 on top, plus in front): metres from the shoulder along the arm and from its middle, and which
# way the cloth of the body goes on from there (along the arm, away from it). On top it is the seam that was sculpted, below the crease of the armpit.
HOLE = np.array([[-180, .170, .085, -.30, .95], [-160, .158, .086, -.35, .94], [-140, .138, .091, -.55, .83], [-120, .118, .090, -.80, .60], [-100, .105, .080, -.95, .30], [-80, .098, .063, -1, 0], [-60, .094, .052, -1, 0], [-40, .090, .044, -1, 0],
                 [-20, .087, .036, -1, 0], [0, .085, .037, -1, 0], [20, .086, .036, -1, 0], [40, .089, .035, -1, 0], [60, .093, .033, -1, 0], [80, .100, .037, -1, 0], [100, .110, .045, -.95, .30], [120, .121, .057, -.80, .60], [140, .134, .070, -.55, .83], [160, .152, .078, -.35, .94]])
_WAY = np.arange(-180, 180)
def _even(v): k = np.exp(-.5 * (np.arange(-40, 41) / 9.) ** 2); v = np.interp(_WAY, HOLE[:, 0], v, period=360); return np.convolve(np.concatenate([v[-40:], v, v[:40]]), k / k.sum(), 'valid')
_LINE = np.stack([_even(v) for v in HOLE[:, 1:].T])


def around(arm, X):
    """Angle around the arm in degrees, metres along it and away from it."""
    _, d, e, f, _, _ = arm.ring(np.array(0.)); q = X - arm.S; s = q @ d; return np.degrees(np.arctan2(q @ f, q @ e)), s, np.linalg.norm(q - s[..., None] * d, axis=-1)


def line(a): return np.stack([np.interp(a, _WAY, v, period=360) for v in _LINE], -1)


def beyond(arm, X):
    """Metres from the armhole: minus where the sleeve is, plus on chest, back and flank."""
    a, s, r = around(arm, X); w = line(a); return (s - w[..., 0]) * w[..., 2] + (r - w[..., 1]) * w[..., 3]


def cut(fig, f, cross):
    """Cuts the marked faces along f = 0 and keeps the part above. `f` has one number for each corner and grows with the new corners, which it is 0 for."""
    f = np.where(np.abs(f) < .0008, 0., f); keep = [fig.F[~cross]]; new = {}; more = {k: [] for k in 'PNUJWf'}; many = len(fig.P)
    def corner(a, b):
        a, b = min(a, b), max(a, b)
        if (a, b) not in new:
            t = f[a] / (f[a] - f[b]); both = {}
            for v, w in ((a, 1 - t), (b, t)):
                for j, x in zip(fig.J[v], fig.W[v]): both[int(j)] = both.get(int(j), 0) + x * w
            four = sorted(both.items(), key=lambda e: -e[1])[:4]; four += [(0, 0.)] * (4 - len(four)); w = np.array([e[1] for e in four])
            for k, x in zip('PNUJWf', (fig.P[a] * (1 - t) + fig.P[b] * t, figura.unit(fig.N[a] * (1 - t) + fig.N[b] * t), fig.UV[a] * (1 - t) + fig.UV[b] * t, [e[0] for e in four], w / w.sum(), 0.)): more[k].append(x)
            new[a, b] = many + len(new)
        return new[a, b]
    def at(v): return fig.P[v] if v < many else more['P'][v - many]
    for t in fig.F[cross]:
        ring = []
        for a, b in zip(t, np.roll(t, -1)):
            if f[a] >= 0: ring.append(int(a))
            if f[a] * f[b] < 0: ring.append(corner(int(a), int(b)))
        if len(ring) < 3 or all(v >= many or f[v] == 0 for v in ring): continue
        if len(ring) == 4 and np.linalg.norm(at(ring[0]) - at(ring[2])) > np.linalg.norm(at(ring[1]) - at(ring[3])): ring = ring[1:] + ring[:1]
        keep += [np.array([[ring[0], ring[i], ring[i + 1]]]) for i in range(1, len(ring) - 1)]
    if new: fig.P, fig.N, fig.UV, fig.J, fig.W, f = [np.concatenate([old, np.array(more[k], old.dtype)]) for old, k in ((fig.P, 'P'), (fig.N, 'N'), (fig.UV, 'U'), (fig.J, 'J'), (fig.W, 'W'), (f, 'f'))]
    fig.F = np.concatenate(keep); return f


def rim(F, f, X, arm):
    """The corners on the armhole, once each and in order around it."""
    v = np.unique(F); v = v[f[v] == 0]; _, first = np.unique(np.round(X[v] * 2e4).astype(np.int64), axis=0, return_index=True); v = v[first]; return v[np.argsort(around(arm, X[v])[0])]


def opened(fig, arm, P, use):
    """Takes the old sleeve off along the armhole. `use` marks the faces of cloth near it. Gives the number of each corner for `rim`."""
    F = fig.F; f = beyond(arm, P); _, s, r = around(arm, P); near = use & (r[F].max(1) < .16) & (s[F].min(1) > 0) & (s[F].mean(1) <= arm.L); sides = f[F]; cross = near & (sides.min(1) < -.0008) & (sides.max(1) > .0008); inside = near & ~cross & (sides.mean(1) < 0)
    own = np.zeros(len(P), bool); own[F[cross | inside]] = True; fig.F = F[~inside]; return cut(fig, np.where(own, f, 1.), cross[~inside])


def held(arm, P, PS, F, hem, W, slot, cloak):
    """Who moves the cloth around the armhole. On top of the shoulder it stays as it was, but a bent elbow no longer pulls
    at it (it had a tenth of the forearm, which crumpled the seam). Under and beside the arm the sculpture was one piece with the arm
    and went up with it; here the chest goes with the chest, and only a hand's width around the seam gives. Beside the mantle that lies on him (`cloak`: its corners as
    he stands, and what moves each) it goes with the mantle, or it would slip out from under it and show its torn end. Corners at one place get the same."""
    a, _, r = around(arm, P); far = np.full(len(P), 9.); own = np.unique(F); own = own[(r[own] < .32) & (P[own, 0] < .02) & (P[own, 0] > arm.E[0])]
    for part in np.array_split(own, max(1, len(own) // 500)): far[part] = np.sqrt(((P[part][:, None] - P[hem][None]) ** 2).sum(-1).min(1))
    _, same = np.unique(np.round(P * 2e4).astype(np.int64), axis=0, return_inverse=True); same = same.reshape(-1); many = same.max() + 1; first = np.zeros(many, int); first[same[own][::-1]] = own[::-1]; use = np.zeros(many, bool); use[same[own]] = True
    X, V, D, A = P[first], W[first].copy(), far[first], np.abs(a[first]); low = _ease(A, 85, 140) * use; high = PS[first][:, 1]
    limbs = [slot(n) for n in ('RightArm', 'RightForeArm', 'RightHand')]; bent = V[:, limbs[1:]].sum(1) * use; V[bent > 0, limbs[0]] += bent[bent > 0]; V[np.ix_(bent > 0, limbs[1:])] = 0; u = V[:, limbs].sum(1); rest = V.copy(); rest[:, limbs] = 0
    spine = slot('Spine2')
    for n, keep in (('RightShoulder', _ease(high, 1.28, 1.43)), ('LeftArm', 0 * high), ('Neck', _ease(high, 1.40, 1.48)), ('Head', 0 * high)): j = slot(n); keep = 1 - low * (1 - keep); rest[:, spine] += rest[:, j] * (1 - keep); rest[:, j] *= keep
    none = rest.sum(1) < .05; rest[none, spine] += .05; rest /= np.maximum(rest.sum(1, keepdims=True), 1e-9); u = u * (1 - low) + low * .34 * (1 - _ease(D, .0, .10))
    G = same[F]; G = G[use[G].all(1)]; e = np.unique(np.sort(np.concatenate([G[:, [0, 1]], G[:, [1, 2]], G[:, [2, 0]]]), 1), axis=0); e = e[e[:, 0] != e[:, 1]]; n = np.zeros(many); np.add.at(n, e, 1); near = (low * (1 - _ease(D, .10, .16)))[:, None]; both = np.concatenate([rest, u[:, None]], 1)
    for _ in range(24): t = np.zeros_like(both); np.add.at(t, e[:, 0], both[e[:, 1]]); np.add.at(t, e[:, 1], both[e[:, 0]]); both = both * (1 - .6 * near) + .6 * near * t / np.maximum(n, 1)[:, None]
    rest, u = both[:, :-1], both[:, -1:]; new = rest / np.maximum(rest.sum(1, keepdims=True), 1e-9) * (1 - u); new[:, limbs[0]] += u[:, 0]
    X = PS[first]; near, gap = np.zeros(many, int), np.full(many, 9.); i = np.nonzero(use)[0]
    for part in np.array_split(i, max(1, len(i) // 500)): d = ((X[part][:, None] - cloak[0][None]) ** 2).sum(-1); near[part] = d.argmin(1); gap[part] = np.sqrt(d.min(1))
    fast = (use * (1 - _ease(gap, .012, .075)))[:, None]; new = new * (1 - fast) + cloak[1][near] * fast; out = W.copy(); touched = own[(low + fast[:, 0] + bent)[same[own]] > 0]; out[touched] = new[same[touched]]; return out, touched


def lit(maps, fig, arm, P, use):
    """The crease of the armpit has its shade painted in the old maps, down to black. A raised arm turns it to the light and it would look like a hole: there
    the shade is no deeper than that of a fold. Changes colour and the first number of the roughness map, under and beside the arm, a hand's width from the armhole."""
    F, UV, S = fig.F, fig.UV, maps[0].shape[0]; a, s, r = around(arm, P); far = np.abs(beyond(arm, P)); k = (1 - _ease(far, .07, .13)) * _ease(np.abs(a), 40, 75) * (r < .22); near = use & (r[F].max(1) < .24) & (s[F].min(1) > -.03) & (s[F].max(1) < arm.L); mid = (UV[F].mean(1) % 1 * S).astype(int) % S
    look = maps[0][mid[:, 1], mid[:, 0]].astype(float); linen = np.median(look[near & (np.abs(a[F]).max(1) < 60) & (look[:, 0] < 1.3 * look[:, 1])], 0); K = np.zeros((S, S), np.float32); other = np.zeros((S, S), bool); G = F[near & (k[F].max(1) > 0)]; rest = F[~(near & (k[F].max(1) > 0))]
    def at(G): q = UV[G] % 1 * S; q = q - S * np.round((q - q[:, :1]) / S); return q[..., 0], q[..., 1]
    raster(*at(G), S, S, lambda i, y, x, w: np.maximum.at(K, (y, x), (w @ k[G[i]]).astype(np.float32))); raster(*at(rest), S, S, lambda i, y, x, w: other.__setitem__((y, x), True))
    for _ in range(3): K = np.where(other | (K > 0), K, np.max([np.roll(K, d, b) for d in (1, -1) for b in (0, 1)], 0))                   # and over the borders of its islands
    y, x = np.nonzero(K > 0); K = K[y, x]; out = [m.copy() for m in maps]
    def up(v, least): return K * (.5 * (v + least + np.sqrt((v - least) ** 2 + .012)) - v)
    c = maps[0][y, x].astype(float); rise = up(c.mean(1) / linen.mean(), .70); out[0][y, x] = np.clip(c + linen * rise[:, None], 0, 255).round(); o = maps[2][y, x, 0].astype(float) / 255; out[2][y, x, 0] = np.clip(255 * (o + up(o, .62)), 0, 255).round()
    print('  sombra da axila', len(y), 'pontos, o mais escuro', (c.mean(1) / linen.mean())[K > .9].min().round(2), '->', (out[0][y, x].mean(1) / linen.mean())[K > .9].min().round(2)); return out


def zipped(a, b):
    """Faces between two lines of corners that run the same way, by how far around each corner is: `a` has the first numbers, `b` those after it."""
    i = j = 0; out = []
    while i < len(a) - 1 or j < len(b) - 1:
        if j == len(b) - 1 or (i < len(a) - 1 and a[i + 1] + a[i] < b[j + 1] + b[j]): out.append((i, i + 1, len(a) + j)); i += 1
        else: out.append((i, len(a) + j + 1, len(a) + j)); j += 1
    return np.array(out)


# ---- the linen of the sculpture on the woven sleeve

class Linen:
    """The cloth of the sculpture around his right arm, unrolled: a pixel is half a millimetre, 0.512 m around and `long` metres along from `start`."""
    W, MM = 1024, .5
    def __init__(self, fig, arm, P, N, use, maps, start, long):
        F, UV = fig.F, fig.UV; self.H = H = int(round(long * 1000 / self.MM)); W = self.W; S = maps[0].shape[0]; a, s, r = tube(arm, P); G = F[use & (s[F].min(1) > start - .02) & (s[F].max(1) < arm.L + .02) & (r[F].max(1) < .17)]
        T = a[G]; T = np.where(T - T[:, :1] > np.pi, T - 2 * np.pi, np.where(T - T[:, :1] < -np.pi, T + 2 * np.pi, T)); x, y = (T + np.pi) / (2 * np.pi) * W, (s[G] - start) / long * H
        # The slopes of the old map in metres a metre, turned from the way its own maps lie to around the arm and along it.
        e1, e2 = P[G[:, 1]] - P[G[:, 0]], P[G[:, 2]] - P[G[:, 0]]; u1, u2 = UV[G[:, 1]] - UV[G[:, 0]], UV[G[:, 2]] - UV[G[:, 0]]; det = u1[:, 0] * u2[:, 1] - u2[:, 0] * u1[:, 1]; det = np.where(np.abs(det) < 1e-14, 1e-14, det)
        tu, tv = figura.unit((e1 * u2[:, 1:] - e2 * u1[:, 1:]) / det[:, None]), figura.unit((e2 * u1[:, :1] - e1 * u2[:, :1]) / det[:, None]); mid = P[G].mean(1); _, d, e, f, _, _ = arm.ring(s[G].mean(1)); m = a[G[:, 0]]; way = -e * np.sin(m)[:, None] + f * np.cos(m)[:, None]
        turn = np.stack([np.stack([(tu * way).sum(1), -(tv * way).sum(1)], -1), np.stack([-(tu * d).sum(1), (tv * d).sum(1)], -1)], 1)            # the map's green points up, against the way along the arm
        out = np.zeros((H, W, 6)); off = np.full((H, W), 9.); a_ = np.degrees(a[G].mean(1)); want = np.interp(a_, _WAY, _LINE[1], period=360)
        def put(i, rr, c, w):
            k = i % len(G); c = c % W; miss = np.abs(w @ r[G[k]] - want[k]); ok = miss < off[rr, c]
            if not ok.any(): return
            rr, c, w = rr[ok], c[ok], w[ok]; off[rr, c] = miss[ok]; uv = (w @ UV[G[k]]) % 1; i_, j_ = np.minimum((uv[:, 1] * S).astype(int), S - 1), np.minimum((uv[:, 0] * S).astype(int), S - 1); n = maps[1][i_, j_] / 127.5 - 1
            out[rr, c, :3] = maps[0][i_, j_]; out[rr, c, 3:5] = np.clip(n[:, :2] / np.maximum(n[:, 2:], .3), -2, 2) @ turn[k].T; out[rr, c, 5] = maps[2][i_, j_][:, 1]
        raster(np.concatenate([x, x + W, x - W]), np.concatenate([y] * 3), W, H, put); self.seen = off < .05; self.all = out; self.y = start + (np.arange(H) + .5) / H * long; self.a = (np.arange(W) + .5) / W * 360 - 180
        self.low = blurred(out, self.seen, 18); self.fine = np.where(self.seen[..., None], out - self.low, 0); x = line(_WAY); _, d, e, f, _, _ = arm.ring(np.array(0.)); b = np.radians(_WAY)[:, None]; at, far, _ = tube(arm, arm.S + d * x[:, :1] + (e * np.cos(b) + f * np.sin(b)) * x[:, 1:2]); i = np.argsort(at); self.begin = lambda a: np.interp(a, at[i], far[i], period=2 * np.pi); self.from_ = self.y[:, None] - self.begin(np.radians(self.a))[None]
        # What the rest is woven from: the crinkled cloth on the shoulder, before and behind it, not its seam and not the stripes. Where the old cloth is
        # smooth it says nothing, and a sleeve of it would be another stuff.
        c = out[..., :3]; plain = self.seen & (c[..., 0] < 1.45 * c[..., 1]) & (np.abs(self.from_ + .003) > .007) & (np.abs(self.a)[None] < 140) & (self.from_ < .05); fine = np.where(self.seen[..., None], out - blurred(out, self.seen, 8), 0); rough = blurred((fine[..., 3:5] ** 2).sum(-1)[..., None], plain, 14)[..., 0]; lo, hi = np.percentile(rough[plain & (self.from_ < 0)], (25, 75)); self.sheet = woven(fine, plain & (rough > lo) & (rough < hi), H, W)

    def on(self, wide, tall, near=(.012, .085)):
        """Colour minus that of the cloth, slopes and roughness of a strip, and how far it is the very cloth of the sculpture."""
        k = blurred(self.seen[..., None].astype(float), np.ones_like(self.seen), 5)[..., 0]; k = np.clip(2 * k - 1, 0, 1) * (1 - _ease(self.from_, *near)); return [sized(v, wide, tall) for v in (self.fine * k[..., None] + self.sheet * (1 - k[..., None]), self.low, k[..., None])]


def tube(arm, X):
    """Angle on the woven sleeve, metres along the arm and away from the middle of the sleeve."""
    s = (X - arm.S) @ arm.a; p, d, e, f, R, r = arm.ring(s); q = X - p + e * (R - r)[..., None]; return np.arctan2((q * f).sum(-1), (q * e).sum(-1)), s, np.linalg.norm(q, axis=-1)


def _ease(x, a, b): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)


def blurred(v, seen, wide):
    """Mean of the seen pixels around each, `wide` pixels to a sigma; it goes round sideways."""
    r = int(3 * wide); g = np.exp(-.5 * (np.arange(-r, r + 1) / wide) ** 2); H, W = seen.shape; n = H + 2 * r; fy = np.fft.rfft(g, n)[:, None]; k = np.zeros(W); np.add.at(k, np.arange(-r, r + 1) % W, g); fx = np.fft.fft(k)[None]
    def soft(a): a = np.fft.irfft(np.fft.rfft(a, n, axis=0) * fy, n, axis=0)[r:r + H]; return np.fft.ifft(np.fft.fft(a, axis=1) * fx, axis=1).real
    w = np.maximum(soft(seen.astype(float)), 1e-6); return np.stack([soft(np.where(seen, v[..., i], 0)) / w for i in range(v.shape[-1])], -1)


def woven(fine, plain, H, W, side=48, lap=16, seed=19):
    """A sheet of the same cloth, laid from pieces of it that fit one another at their borders, and round sideways."""
    rng = np.random.default_rng(seed); step = side - lap; sums = np.pad((~plain).astype(np.int64), ((1, 0), (1, 0))).cumsum(0).cumsum(1); free = sums[side:, side:] - sums[:-side, side:] - sums[side:, :-side] + sums[:-side, :-side] == 0; yy, xx = np.nonzero(free)
    if len(yy) < 50: raise SystemExit('no plain cloth to weave the sleeve from')
    scale = 1 / np.maximum(fine[plain].std(0), 1e-6); src = fine * scale; out = np.zeros((H + side, W + side, fine.shape[-1])); print('  linho dele', int(plain.sum()), 'pontos, lugares', len(yy))
    def path(e):
        """The way of least difference down a border."""
        c = e.copy()
        for i in range(1, len(c)): b = np.pad(c[i - 1], 1, constant_values=1e18); c[i] += np.minimum(np.minimum(b[:-2], b[1:-1]), b[2:])
        j = int(np.argmin(c[-1])); m = np.zeros_like(e)
        for i in range(len(c) - 1, -1, -1):
            m[i, j + 1:] = 1; m[i, j] = .5
            if i: lo = max(0, j - 1); j = lo + int(np.argmin(c[i - 1, lo:j + 2]))
        return m
    for y in range(0, H, step):
        for x in range(0, W, step):
            old = out[y:y + side, x:x + side]; pick = rng.integers(0, len(yy), 160); last = x + step >= W; best = None
            if last: old[:, step:] = out[y:y + side, :lap]                      # and on to its own beginning
            for i in pick:
                b = src[yy[i]:yy[i] + side, xx[i]:xx[i] + side]; e = 0
                if y: e += ((b[:lap] - old[:lap]) ** 2).sum()
                if x: e += ((b[:, :lap] - old[:, :lap]) ** 2).sum()
                if last: e += ((b[:, step:] - old[:, step:]) ** 2).sum()
                if best is None or e < best[0]: best = e, b
            b = best[1]; m = np.ones((side, side))
            if x: m[:, :lap] = np.minimum(m[:, :lap], path(((b[:, :lap] - old[:, :lap]) ** 2).sum(-1)))
            if y: m[:lap] = np.minimum(m[:lap], path(((b[:lap] - old[:lap]) ** 2).sum(-1).T).T)
            if last: m[:, step:] = np.minimum(m[:, step:], path(((b[:, step:] - old[:, step:]) ** 2).sum(-1)[:, ::-1])[:, ::-1])
            out[y:y + side, x:x + side] = old * (1 - m[..., None]) + b * m[..., None]
            if last: out[y:y + side, :lap] = out[y:y + side, W:W + lap]
    return out[:H, :W] / scale


def sized(v, wide, tall):
    """A picture in another size, each pixel the mean of what it covers."""
    for axis, n in ((0, tall), (1, wide)):
        c = np.concatenate([np.zeros_like(np.take(v, [0], axis)), np.cumsum(v, axis)], axis); x = np.linspace(0, v.shape[axis], n + 1); i = np.minimum(x.astype(int), v.shape[axis] - 1); t = (x - i).reshape([-1 if k == axis else 1 for k in range(v.ndim)]); c = np.take(c, i, axis) * (1 - t) + np.take(c, i + 1, axis) * t; v = np.diff(c, axis=axis) * (n / v.shape[axis])
    return v
