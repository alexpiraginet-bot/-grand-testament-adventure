"""Reads any clothed figure in an A-pose (one bare GLB, y up) and finds by itself what the rig needs: size, front, arms, hands with their fingers,
feet, hem, belt, face, and which cloth is where. No number here belongs to one mesh; lengths are shares of the height, taken from people.
`blender -b --factory-startup -P corpo.py -- MESH.glb FOLDER NAME [height in metres]` writes NAME-corpo.npz and a picture with everything that was found."""
import heapq, json, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
import figura, malha
from malha import gather, step

HAND, FOREARM, UPPER = .108, .146, .180   # of the height


# ---- surface as points and as graphs

def sprinkle(P, F, step_, seed=5):
    """Places all over the surface, about `step_` apart: triangle and share of its corners."""
    a = malha.area(P, F); rng = np.random.default_rng(seed); n = np.maximum(1, np.ceil(a / step_ ** 2 * 1.6)).astype(int); t = np.repeat(np.arange(len(F)), n); r = rng.random((len(t), 2)); s = np.sqrt(r[:, 0]); return t, np.stack([1 - s, s * (1 - r[:, 1]), s * r[:, 1]], 1)


def picture(P, F, C, window, px, axes=(0, 1, 2), sign=1):
    """What stands in front, seen along an axis: values and depth in a window (x0, x1, y0, y1). `C` holds values at the corners."""
    x0, x1, y0, y1 = window; w, h = int(round((x1 - x0) / px)), int(round((y1 - y0) / px)); Q = P[F]; on = (Q[..., axes[1]].max(1) > y0) & (Q[..., axes[1]].min(1) < y1) & (Q[..., axes[0]].max(1) > x0) & (Q[..., axes[0]].min(1) < x1); f = np.flatnonzero(on)
    t, b = sprinkle(P, F[f], px * .55); q = np.einsum('nk,nkj->nj', b, P[F[f[t]]]); v = np.einsum('nk,nkj->nj', b, C[f[t]]); i, j = np.floor((q[:, axes[0]] - x0) / px).astype(int), np.floor((y1 - q[:, axes[1]]) / px).astype(int); ok = (i >= 0) & (i < w) & (j >= 0) & (j < h); d = q[:, axes[2]] * sign; i, j, d, v = i[ok], j[ok], d[ok], v[ok]
    o = np.argsort(d); D = np.full((h, w), np.nan); V = np.zeros((h, w, C.shape[2])); D[j[o], i[o]] = d[o]; V[j[o], i[o]] = v[o]; return V, D


def fill(a, rounds=6):
    """Small holes take the mean of what is around them."""
    a = a.copy()
    for _ in range(rounds):
        bad = np.isnan(a)
        if not bad.any(): break
        p = np.pad(a, 1, constant_values=np.nan); q = np.stack([p[1 + dy:p.shape[0] - 1 + dy, 1 + dx:p.shape[1] - 1 + dx] for dy in (-1, 0, 1) for dx in (-1, 0, 1)]); ok = ~np.isnan(q); n = ok.sum(0); m = np.where(ok, q, 0).sum(0) / np.maximum(n, 1); a = np.where(bad & (n > 1), m, a)
    return a


def box(a, r):
    """Mean over a square, without the empty places."""
    ok = ~np.isnan(a); s = np.where(ok, a, 0); n = ok.astype(float)
    for ax in (0, 1):
        def run(v): c = np.cumsum(np.pad(v, [(r + 1, r) if k == ax else (0, 0) for k in (0, 1)]), ax); return np.take(c, np.arange(2 * r + 1, c.shape[ax]), ax) - np.take(c, np.arange(0, c.shape[ax] - 2 * r - 1), ax)
        s, n = run(s), run(n)
    return np.where(n > 0, s / np.maximum(n, 1), np.nan)


class Graph:
    """Ways over the surface."""
    def __init__(self, P, F):
        e = malha.edges(F); L = np.linalg.norm(P[e[:, 0]] - P[e[:, 1]], axis=1); a = np.concatenate([e, e[:, ::-1]]); L = np.concatenate([L, L]); o = np.argsort(a[:, 0], kind='stable'); self.to, self.len = a[o, 1].tolist(), L[o].tolist(); self.at = np.concatenate([[0], np.cumsum(np.bincount(a[:, 0], minlength=len(P)))]).tolist(); self.n = len(P)
    def far(self, seeds, limit=np.inf, inside=None):
        d = [np.inf] * self.n; h = [(0.0, int(s)) for s in seeds]
        for _, s in h: d[s] = 0.0
        heapq.heapify(h); to, ln, at = self.to, self.len, self.at
        while h:
            g, i = heapq.heappop(h)
            if g > d[i] or g > limit: continue
            for k in range(at[i], at[i + 1]):
                j = to[k]; q = g + ln[k]
                if q < d[j] and (inside is None or inside[j]): d[j] = q; heapq.heappush(h, (q, j))
        return np.array(d)


def pieces(F, n, keep=None):
    """Number of the connected piece of every vertex."""
    e = malha.edges(F if keep is None else F[keep]); lab = np.arange(n)
    while True:
        m = np.minimum(lab[e[:, 0]], lab[e[:, 1]]); new = lab.copy(); np.minimum.at(new, e[:, 0], m); np.minimum.at(new, e[:, 1], m); new = new[new]; new = new[new]
        if (new == lab).all(): return lab
        lab = new


# ---- what is where

def arm(P, F, s, H, graph):
    """From the tip of the hand inwards: middle line, wrist, elbow, shoulder. `s` is +1 for his left."""
    out = P[:, 0] * s > .20 * H; tip = int(np.argmax(np.where(out, P @ [.5 * s, -.86, 0], -9))); d = graph.far([tip], .78 * H / 1.78 * 1.0); on = np.isfinite(d); r = np.arange(.01, .74, .01); line = []
    for k in r:
        i = np.flatnonzero(on & (np.abs(d - k) < .008) & (P[:, 0] * s > .10))
        if len(i) < 4: break
        q = P[i]; line.append(np.r_[(q.min(0) + q.max(0)) / 2, np.linalg.norm(np.ptp(q, axis=0))])
    line = np.array(line); size = line[:, 3]; n = len(line)
    # The sleeve ends where the ring suddenly grows to the width of the chest: only what is before counts.
    stop = next((i for i in range(int(.24 * H / .01), n) if size[i] > 1.55 * np.median(size[max(0, i - 14):i - 4])), n - 1); fit = line[int(.10 / .01):max(stop - 3, 20), :3]; fit = fit[np.abs(fit[:, 0]) > .22 * H / 1.78]; mid = fit.mean(0); way = np.linalg.svd(fit - mid)[2][0]; way *= -np.sign(way[1]) or 1   # downwards
    end = P[tip]; along = lambda p: (np.asarray(p) - mid) @ way; reach = along(P[on & (P[:, 0] * s > .15)]).max(); hand = reach - HAND * H
    # The wrist is the narrowest place of the skin near where people have it.
    i = np.arange(max(int((HAND * H - .03) / .01), 0), min(int((HAND * H + .035) / .01), n)); w = line[i[np.argmin(size[i] + .4 * np.abs(r[i] - HAND * H))], :3]
    return dict(tip=end, wrist=w, way=way, mid=mid, line=line, stop=float(r[stop]))


def cap(P, F, H):
    """The flat floor inside the robe: its height and its area."""
    c = P[F].mean(1); n = malha.cross(P, F); a = np.linalg.norm(n, axis=1) / 2; ny = n[:, 1] / (2 * a + 1e-20); low = (ny < -.6) & (c[:, 1] > .05 * H) & (c[:, 1] < .45 * H); q = np.histogram(c[low, 1], bins=np.arange(.05 * H, .45 * H, .01), weights=a[low]); m = q[0]; wide = np.convolve(m, np.ones(3), 'same'); k = int(np.argmax(wide)); y = float(q[1][k] + .005); return y, float(wide[k])


def face(P, F, C, top, H):
    """Landmarks of the face from its relief and its colour, seen from the front."""
    u = H / 1.78; px = .0005 * u; win = (-.09 * u, .09 * u, top - .32 * u, top); V, D = picture(P, F, C, win, px); D = box(fill(D), 2); V = np.stack([box(fill(np.where(np.isnan(D), np.nan, V[..., k])), 1) for k in range(3)], 2); h, w = D.shape; X = win[0] + (np.arange(w) + .5) * px; Y = win[3] - (np.arange(h) + .5) * px; L = V @ [.3, .6, .1]; at = lambda x, y: (np.clip(((win[3] - np.asarray(y)) / px).astype(int), 0, h - 1), np.clip(((np.asarray(x) - win[0]) / px).astype(int), 0, w - 1))
    # Tip of the nose: what stands out most against its two sides.
    ys = (Y < top - .10 * u) & (Y > top - .215 * u); out = D - (np.roll(D, int(.022 * u / px), 1) + np.roll(D, -int(.022 * u / px), 1)) / 2; k = int(.026 * u / px); o = np.nan_to_num(out, nan=-.02); c = np.cumsum(np.pad(o, ((k, 0), (0, 0))), 0); ridge = (c[k:] - c[:-k]) / k   # the bridge above the tip stands out too; over a chin there is a mouth
    score = np.where(ys[:, None] & (np.abs(X) < .02 * u), .6 * out + ridge + .10 * D - .22 * np.abs(Y[:, None] - (top - .141 * u)), np.nan); j, i = np.unravel_index(np.nanargmax(score), score.shape); nose = np.array([X[i], Y[j], D[j, i]])
    # Two irises: dark, round, with light on both sides, at one height.
    yy, xx = np.mgrid[-14:15, -26:27] * px; r = np.hypot(xx, yy); core = r < .0042 * u; side = (np.abs(yy) < .0024 * u) & (np.abs(xx) > .0068 * u) & (np.abs(xx) < .0105 * u); ring = (np.abs(r - .0055 * u) < .0008 * u); kern = side / side.sum() - core / core.sum()
    logL = np.log(np.maximum(np.nan_to_num(L, nan=.2), .01)); size = (h, w); fk = np.zeros(size); fk[:kern.shape[0], :kern.shape[1]] = kern; fk = np.roll(fk, (-14, -26), (0, 1)); S = np.real(np.fft.ifft2(np.fft.fft2(logL) * np.conj(np.fft.fft2(fk)))); best = None
    for y in np.arange(nose[1] + .020 * u, nose[1] + .068 * u, px):
        for half in np.arange(.025 * u, .038 * u, px):
            for m in np.arange(-.004, .0041, .001) * u:
                a, b = S[at(nose[0] + m + half, y)], S[at(nose[0] + m - half, y)]; v = min(a, b) + .5 * max(a, b) - abs(half - .0312 * u) * 12 / u - abs(y - nose[1] - .040 * u) * 10 / u
                if best is None or v > best[0]: best = (v, y, half, m)
    _, y, half, m = best; eyes = []
    for s in (1, -1):   # each one for itself, a little
        g = [(S[at(nose[0] + m + s * half + dx, y + dy)] - (dx * dx + dy * dy) * 9e4 / u ** 2, dx, dy) for dx in np.arange(-6, 7) * px for dy in np.arange(-5, 6) * px]; _, dx, dy = max(g); eyes.append([nose[0] + m + s * half + dx, y + dy])
    eyes = np.array(eyes); mid = eyes[:, 0].mean(); ey = eyes[:, 1].mean()
    # Mouth: the reddest band under the nose; its line is the darkest row in it.
    red = np.log(np.maximum(V[..., 0], .01)) - np.log(np.maximum(V[..., 1], .01)); rows = (Y < nose[1] - .012 * u) & (Y > nose[1] - .058 * u); col = np.abs(X - mid) < .012 * u; band = np.nanmean(np.where(col, red, np.nan), 1); band = np.convolve(np.nan_to_num(band, nan=0), np.ones(9) / 9, 'same'); prior = -np.abs(Y - (nose[1] - .034 * u)) * 6 / u; k = int(np.argmax(np.where(rows, band + prior, -9))); dark = np.convolve(np.nan_to_num(np.nanmean(np.where(col, L, np.nan), 1), nan=1), np.ones(3) / 3, 'same'); near = (np.abs(np.arange(h) - k) < .006 * u / px) & (band > band[k] - .35 * np.ptp(band[rows])); line = int(np.argmin(np.where(near, dark + 1.5 * np.abs(np.arange(h) - k) * px / u, 9))); mouth = Y[line]
    skinred = np.nanmedian(red[at(np.r_[eyes[:, 0]], np.full(2, nose[1]))]); r = np.nanmean(red[max(line - 6, 0):line + 7], 0); wide = [x for x in np.arange(.012, .034, .0005) * u if np.mean([r[at(mid + s * x, mouth)[1]] for s in (1, -1)]) > skinred + .35 * (band[k] - skinred)]; mw = float(np.clip(max(wide, default=.024 * u), .020 * u, .030 * u))
    # Chin: below it the surface falls back to the neck.
    c = D[:, at(mid, ey)[1]]; ys = np.flatnonzero((Y < mouth - .02 * u) & (Y > mouth - .09 * u)); fall = np.nan_to_num(c[ys] - c[np.minimum(ys + int(.012 * u / px), h - 1)], nan=0); chin = Y[ys[int(np.argmax(fall > .012 * u))]] if (fall > .012 * u).any() else mouth - .050 * u
    dz = lambda x, y: float(np.nanmedian(D[at(x, y)[0] - 3:at(x, y)[0] + 4, at(x, y)[1] - 3:at(x, y)[1] + 4])); irises = []
    for q in eyes: k = V[np.hypot(X[None] - q[0], Y[:, None] - q[1]) < .0046 * u]; l = k @ [.3, .6, .1]; irises.append(np.nanmedian(k[l < np.nanpercentile(l, 45)], 0).tolist())
    brow = []
    for q in eyes: k = np.flatnonzero((Y > q[1] + .008 * u) & (Y < q[1] + .026 * u)); band = np.nanmean(L[np.ix_(k, np.flatnonzero(np.abs(X - q[0]) < .008 * u))], 1); brow.append(Y[k[int(np.nanargmin(band))]])
    return dict(nose=nose.tolist(), eyes=[[float(q[0]), float(q[1]), dz(q[0], q[1])] for q in eyes], middle=float(mid), brow=float(np.mean(brow)), mouth=[float(mid), float(mouth), dz(mid, mouth)], mouth_half=mw, chin=float(chin), iris=irises), (V, D, win, px)


def fingers(P, F, A, s, H, graph):
    """Five middle lines from the knuckles to the tips, thumb first, or None where the hand is one piece."""
    u = H / 1.78; w, way = A['wrist'], A['way']; root = np.flatnonzero(np.linalg.norm(P - w, axis=1) < .034 * u); own = ((P - w) @ way > -.01 * u) & (np.linalg.norm(P - w, axis=1) < .24 * u) & (P[:, 0] * s > .2 * u); root = root[np.abs((P[root] - w) @ way) < .010 * u]
    if len(root) < 5: return None
    d = graph.far(root, .3 * u, own); on = np.isfinite(d) & own; tips = []
    # A tip: everything around it lies nearer to the wrist.
    for k in sorted((i for i in np.flatnonzero(on & (d > .06 * u)) if all(d[j] <= d[i] for j in graph.to[graph.at[i]:graph.at[i + 1]])), key=lambda i: -d[i]):
        g = graph.far([k], .030 * u, own); ball = np.isfinite(g); ring = ball & (g > .020 * u)
        if d[np.isfinite(d) & ball].max() <= d[k] + 1e-9 and ring.sum() >= 3 and d[ring].max() < d[k] - .008 * u: tips.append(k)
    tips = [k for i, k in enumerate(tips) if all(np.linalg.norm(P[k] - P[t]) > .007 * u for t in tips[:i])]
    if len(tips) < 5: return None
    if len(tips) > 5: tips = sorted(tips, key=lambda k: -d[k])[:5]
    lines = []
    for k in tips:
        g = graph.far([k], .13 * u, own); pts = [P[k]]; old = None
        for r in np.arange(.006, .100, .004) * u:
            q = np.flatnonzero(np.isfinite(g) & (np.abs(g - r) < .0035 * u) & on)
            if len(q) < 4: break
            m = (P[q].min(0) + P[q].max(0)) / 2; wide = np.linalg.norm(np.ptp(P[q], axis=0))
            if old and wide > 1.45 * old and r > .03 * u: break
            old = wide if old is None or r < .02 * u else min(old * 1.03, max(old, wide)); pts.append(m)
        lines.append(np.array(pts))
    # The thumb is the one whose tip lies farthest from the line of the other four and nearest to the wrist.
    T = np.array([l[0] for l in lines]); L = np.array([d[k] for k in tips]); thumb = int(np.argmin(L - .5 * np.array([np.sort(np.linalg.norm(T - T[i], axis=1))[1] for i in range(5)]))); rest = [i for i in range(5) if i != thumb]; ax = T[rest].mean(0) - T[thumb]; rest.sort(key=lambda i: (T[i] - T[thumb]) @ np.linalg.svd(T[rest] - T[rest].mean(0))[2][0] * np.sign(np.linalg.svd(T[rest] - T[rest].mean(0))[2][0] @ ax)); return [lines[i] for i in [thumb] + rest]


def cloths(P, F, C, N, net, L, H):
    """Share of skin, hair, tunic, mantle, belt, leather for each vertex, and the hair of the face."""
    u = H / 1.78; x, y, z = P.T; c = np.maximum(net.smooth(C, 2), .004); lum = c @ [.3, .6, .1]; lg = np.log(c); red = lg[:, 0] - lg[:, 1]; warm = lg[:, 0] - lg[:, 2]; f = L['face']; hem, belt = L['hem'], L['belt']; n = len(P); ex = np.abs(x - f['middle']); W = np.zeros((n, 6)); head = y > f['chin'] - .02 * u
    q = np.median(lg[(np.hypot(ex - .030 * u, y - f['nose'][1] - .004 * u) < .009 * u) & (z > f['nose'][2] - .06 * u)], 0); cheek = q; bright = np.exp(q) @ [.3, .6, .1]
    armlike = np.zeros(n, bool)
    for A, s in ((L['Left'], 1), (L['Right'], -1)): armlike |= ((P - np.array(A['wrist'])) @ np.array(A['way']) > -.05 * u) & (x * s > .2 * u) & (np.linalg.norm(P - np.array(A['wrist']), axis=1) < .24 * u)
    # Head: dark is hair. Its beard is hair on skin.
    dark = step(-np.log(lum / bright), .85, 1.45); neckline = L['neckline']; W[:, 1] = np.where(y > neckline - .01 * u, dark, 0); frontal = (z > f['nose'][2] - .085 * u) & (ex < .068 * u) & (y < f['brow'] + .045 * u) & (y > f['chin'] - .03 * u) & (N[:, 2] > -.35)
    # Cloth against skin below the head: what is lighter and paler than the skin, or far redder.
    near = np.linalg.norm((lg - cheek) * [.6, .6, .6], axis=1); paler = (red < cheek[0] - cheek[1] - .10) & (lum > bright * .9); mantle = step(red, .80, 1.10)
    ref = np.median(lg[(np.abs(y - (belt + .18 * u)) < .08 * u) & (x < -.02 * u) & (x > -.12 * u) & (z > 0) & (red < .7)], 0) if ((np.abs(y - (belt + .18 * u)) < .08 * u) & (x < -.02 * u) & (x > -.12 * u) & (z > 0) & (red < .7)).any() else np.log([.6, .5, .4])
    wool = np.linalg.norm(lg - ref, axis=1) < np.linalg.norm(lg - cheek, axis=1); body = (y < neckline + .035 * u) & (y > hem) & ~armlike; bare = (y > f['chin'] - .16 * u) & (~wool) & (mantle < .5) & (np.hypot(x - f['middle'], z - L['neck'][2]) < .115 * u); flesh = np.zeros(n); flesh[head & ~body] = 1; flesh[armlike & ~wool] = 1; flesh[body & bare] = 1; flesh[(y > neckline + .035 * u)] = 1; flesh = net.smooth(flesh, 6)
    # Narrow stripes belong to the tunic, wide red cloth is a mantle.
    m = net.smooth(np.where(y > hem, mantle, 0) * (1 - flesh), 4); core = m.copy(); g = Graph(P, F); edge = np.flatnonzero((m < .5) & (y > hem)); deep = g.far(edge, .06 * u); seeds = np.flatnonzero((deep > .030 * u) & (m > .5)); keep = np.zeros(n)
    if len(seeds): keep[(g.far(seeds, .5, m > .45) < .5)] = 1
    W[:, 3] = np.clip(net.smooth(keep, 2), 0, 1) * (1 - W[:, 1]); W[:, 0] = flesh * (1 - W[:, 1]) * (1 - W[:, 3]); low = y < hem + .004 * u; leather = low * step(-np.log(lum / bright), .30, .75); leather = np.where(y < .022 * u, np.maximum(leather, step(-y, -.022 * u, -.012 * u)), leather); W[low] = 0; W[low, 5] = leather[low]; W[low, 0] = 1 - leather[low]
    rest = np.clip(1 - W.sum(1), 0, 1); girdle = rest * (y > belt - .004 * u) * (y < belt + 2 * L['belt_half']) * (np.hypot(x, z) < .22 * u); W[:, 4] = girdle; W[:, 2] = rest - girdle; W = np.maximum(net.smooth(W, 2), 0); W /= W.sum(1, keepdims=True); on_face = net.smooth(frontal.astype(float), 3); return W, on_face, np.clip(dark, 0, 1) * on_face


def find(path, height=1.78):
    g = figura.Bare(path); w = figura.Loose(g.g['nodes'], g.g['scenes'][g.g.get('scene', 0)]['nodes']).world()[next(i for i, q in enumerate(g.g['nodes']) if 'mesh' in q)]; P = (w[:3, :3] @ g.P.T).T + w[:3, 3]; k = height / np.ptp(P[:, 1]); P = P * k; P[:, 1] -= P[:, 1].min(); P[:, [0, 2]] -= (P[:, [0, 2]].min(0) + P[:, [0, 2]].max(0)) / 2
    back, Q = malha.weld(P, 1e-5); F = back[g.F]; ok = (F[:, 0] != F[:, 1]) & (F[:, 1] != F[:, 2]) & (F[:, 0] != F[:, 2]); F = F[ok]; UV = g.UV[g.F[ok]]; N0 = figura.unit((w[:3, :3] @ g.N.T).T)[g.F[ok]]
    # Crumbs away.
    lab = pieces(F, len(Q)); name, n = np.unique(lab[F[:, 0]], return_counts=True); big = name[n > .002 * len(F)]; keep = np.isin(lab[F[:, 0]], big); F, UV, N0 = F[keep], UV[keep], N0[keep]; used = np.unique(F); new = np.full(len(Q), -1); new[used] = np.arange(len(used)); Q, F = Q[used], new[F]
    # He looks to where his toes point.
    foot = Q[Q[:, 1] < .035 * height]; heel = Q[(Q[:, 1] > .055 * height) & (Q[:, 1] < .075 * height)]; front = 1 if (foot[:, 2].min() + foot[:, 2].max()) / 2 > np.median(heel[:, 2]) else -1
    if front < 0: Q = Q * [-1, 1, -1]; N0 = N0 * [-1, 1, -1]
    return g, Q, F, UV, N0, dict(height=height, scale=float(k), turned=front < 0)


def study(path, folder, name, height=1.78):
    import tempfile
    g, P, F, UV, N0, L = find(path, height); H = height; u = H / 1.78; maps = {}
    for k in ('colour', 'normal', 'orm'): b, e = g.picture(k); p = os.path.join(folder, f'{name}-fonte-{k}{e}'); open(p, 'wb').write(b); maps[k] = p
    A = malha.read(maps['colour'], True); C = np.stack([malha.sample(A, UV * (1 - 1e-6) * .94 + UV.mean(1, keepdims=True) * .06)[:, k] for k in range(3)], 1).astype(float); N = malha.normals(P, F); net = malha.Net(F, len(P)); V = gather(len(P), F.reshape(-1), C.reshape(-1, 3)) / np.bincount(F.reshape(-1), minlength=len(P))[:, None]; graph = Graph(P, F)
    hem, floor = cap(P, F, H); hem = hem if floor > .015 else .1 * H; feet = P[(P[:, 1] < .05 * H)]; legs = [np.median(P[(np.abs(P[:, 1] - .055 * H) < .01 * H) & (P[:, 0] * s > 0)][:, [0, 2]], 0) for s in (1, -1)]; wide = np.min([np.hypot(P[:, 0] - q[0], P[:, 2] - q[1]) for q in legs], 0) > .075 * u; edge = P[wide & (P[:, 1] < hem + .03 * u) & (P[:, 1] > .062 * H), 1]; L.update(hem=float(np.percentile(edge, 4)) if len(edge) > 20 else hem, floor_at=hem, floor=floor); L['face'], view = face(P, F, C, H, H); f = L['face']
    for side, s in (('Left', 1), ('Right', -1)): L[side] = arm(P, F, s, H, graph)
    # Belt: the narrowest place of the trunk where people wear it.
    ys = np.arange(.50, .68, .004) * H; trunk = lambda y: P[(np.abs(P[:, 1] - y) < .004 * u) & (np.abs(P[:, 0]) < .20 * u)]; wide = np.array([np.ptp(q[:, 0]) if len(q := trunk(y)) > 5 else 9 for y in ys]); wide = np.convolve(np.pad(wide, 2, 'edge'), np.ones(5) / 5, 'valid'); L['belt'] = float(ys[int(np.argmin(wide + .25 * np.abs(ys - .60 * H)))]); L['belt_half'] = .030 * u
    # Neck: the narrowest ring under the chin. Neckline: where the cloth begins in front.
    ys = np.arange(f['chin'] - .10 * u, f['chin'] + .005 * u, .004 * u); skin = np.linalg.norm(np.log(V + .004) - np.log(np.median(V[(np.hypot(np.abs(P[:, 0] - f['middle']) - .03 * u, P[:, 1] - f['nose'][1]) < .009 * u) & (P[:, 2] > 0)], 0) + .004), axis=1) < .75; q = [P[(np.abs(P[:, 1] - y) < .004 * u) & skin & (np.abs(P[:, 0]) < .10 * u)] for y in ys]; q = [k if len(k) > 6 else np.zeros((1, 3)) for k in q]; width = np.array([np.ptp(k[:, 0]) if len(k) > 6 else 9 for k in q]); i = int(np.argmin(width)); L['neck'] = [float((q[i][:, 0].min() + q[i][:, 0].max()) / 2), float(ys[i]), float((q[i][:, 2].min() + q[i][:, 2].max()) / 2)]
    ring = P[(np.abs(P[:, 0]) < .16 * u) & (P[:, 1] < f['chin'] - .02 * u) & (P[:, 1] > f['chin'] - .16 * u)]; shoulders = [ring[np.abs(ring[:, 0] - s * .12 * u) < .012 * u][:, 1].max() for s in (1, -1)]; L['shoulders'] = [float(v) for v in shoulders]; L['neckline'] = float(min(shoulders) + .012 * u)
    # Feet: heel, toes, ankle.
    for side, s in (('Left', 1), ('Right', -1)):
        q = P[(P[:, 1] < .10 * u) & (P[:, 0] * s > .0)]; q0 = q[q[:, 1] < .05 * u]; m = q0[:, [0, 2]].mean(0); way = np.linalg.svd(q0[:, [0, 2]] - m)[2][0]; way *= np.sign(way[1]); t = (q0[:, [0, 2]] - m) @ way; an = P[(np.abs(P[:, 1] - .098 * u) < .010 * u) & (P[:, 0] * s > 0)]; an = an if len(an) > 5 else q; L[side].update(heel=(m + way * t.min()).tolist(), toe=(m + way * t.max()).tolist(), foot_way=way.tolist(), ankle=((an.min(0) + an.max(0)) / 2).tolist())
        L[side]['fingers'] = fingers(P, F, L[side], s, H, graph)
    W, on_face, beard = cloths(P, F, V, N, net, L, H); print('MARCAS', json.dumps(dict(altura=H, frente=-1 if L['turned'] else 1, barra=round(L['hem'], 3), tampa_cm2=round(floor * 1e4), cinto=round(L['belt'], 3), pescoco=np.round(L['neck'], 3).tolist(), gola=round(L['neckline'], 3), rosto={k: np.round(v, 4).tolist() for k, v in f.items()}, punhos=[np.round(L[s]['wrist'], 3).tolist() for s in ('Left', 'Right')], braco=[np.round(L[s]['way'], 2).tolist() for s in ('Left', 'Right')], dedos=[L[s]['fingers'] and [len(l) for l in L[s]['fingers']] for s in ('Left', 'Right')], tornozelo=[np.round(L[s]['ankle'], 3).tolist() for s in ('Left', 'Right')]), ensure_ascii=False)); return P, F, UV, N0, N, V, C, W, on_face, beard, L, maps, view


def plain(v): return {k: plain(x) for k, x in v.items()} if isinstance(v, dict) else [plain(x) for x in v] if isinstance(v, (list, tuple)) else v.tolist() if isinstance(v, np.ndarray) else v.item() if isinstance(v, np.generic) else v


def draw(path, P, F, W, L, view, joints=None):
    """Everything that was found, over the figure from the front and from the side."""
    import ver
    tone = np.array([[.80, .55, .42], [.20, .13, .10], [.85, .80, .68], [.72, .20, .14], [.80, .65, .30], [.35, .22, .12]]); c = (W @ tone)[F]; H = L['height']; px = H / 1100; n = figura.unit(malha.cross(P, F)); out = []
    for ax, sg in (((0, 1, 2), 1), ((2, 1, 0), 1), ((0, 1, 2), -1)):
        lit = .45 + .55 * np.abs(n[:, ax[2]]); V, D = picture(P, F, c * lit[:, None, None], (-.56, .56, -.02, H + .02) if ax[0] == 0 else (-.3, .3, -.02, H + .02), px, ax, sg); x0 = -.56 if ax[0] == 0 else -.3; V[np.isnan(D)] = .95
        def dot(p, col, r=3): i, j = int((p[ax[0]] - x0) / px), int((H + .02 - p[1]) / px); V[max(j - r, 0):j + r + 1, max(i - r, 0):i + r + 1] = col
        if sg > 0:
            for s in ('Left', 'Right'):
                dot(L[s]['wrist'], [0, 0, 1]); dot(L[s]['ankle'], [0, 0, 1])
                for l in L[s]['fingers'] or []: [dot(p, [0, .6, 1], 1) for p in l]
            for a, b in joints or []: [dot(np.asarray(a) * (1 - t) + np.asarray(b) * t, [0, .9, .2], 1) for t in np.linspace(0, 1, 40)]
            for a, b in joints or []: dot(a, [1, 0, 1], 2)
            for y in (L['hem'], L['belt'], L['neckline']): V[int((H + .02 - y) / px)] = [0, .5, 1]
        out.append(V)
    C, D, win, fp = view; z = malha.to_srgb(np.nan_to_num(C)); f = L['face']
    def dot(p, col, r=2): i, j = int((p[0] - win[0]) / fp), int((win[3] - p[1]) / fp); z[j - r:j + r + 1, i - r:i + r + 1] = col
    [dot(q, [0, 1, 0]) for q in f['eyes']]; dot(f['nose'], [1, 0, 1]); dot(f['mouth'], [1, 1, 0]); [dot([f['middle'] + s * f['mouth_half'], f['mouth'][1]], [1, 1, 0]) for s in (1, -1)]; dot([f['middle'], f['chin']], [0, 1, 1]); dot([f['middle'], f['brow']], [1, .5, 0]); h = max(q.shape[0] for q in out + [z]); ver.save(path, np.concatenate([np.pad(q, ((0, h - q.shape[0]), (0, 8), (0, 0))) for q in out + [z]], 1).astype(np.float32))


if __name__ == '__main__':
    a = sys.argv[sys.argv.index('--') + 1:]; path, folder, name = a[:3]; P, F, UV, N0, N, V, C, W, on_face, beard, L, maps, view = study(path, folder, name, float(a[3]) if len(a) > 3 else 1.78); draw(os.path.join(folder, f'{name}-marcas.png'), P, F, W, L, view)
