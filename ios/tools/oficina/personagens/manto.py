"""The hanging ends of the mantle become cloth of their own. A sculpture is one skin: where an end lies on the robe the two are one, with nothing behind. Here each end
is cut free along its edge, below the place where the belt or the back holds it, and the robe is closed under it: with the form and the picture of the other side of the
same robe, bent so that it meets what is there."""
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree
import corpo, malha
from malha import step

BACK, FRONT, UNDER = 1, 2, 3
ROWS = 96
BLADE = .15   # so far over the belt the back end hangs free: from the shoulder blade, so that an elbow can push it


def tone(V, L):
    """One number for the hue of each vertex: low on the tunic, high on the mantle. Shade hardly changes it."""
    a, b = np.log((V[:, 9] + .01) / (V[:, 10] + .01)), np.log((V[:, 10] + .01) / (V[:, 11] + .01)); w = L.get('hue'); return a if w is None else w[0] * a + w[1] * b


def axis(P, W, arm, L):
    """Middle of the robe for every height, x and z, from its outline."""
    u = L['height'] / 1.78; hs = np.linspace(L['hem'] + .01 * u, L['belt'] + .06 * u, 24); on = (W[:, 2:5].sum(1) > .5) & (arm.max(1) < 0); out = []
    for h in hs: q = P[on & (np.abs(P[:, 1] - h) < .025 * u)]; out.append([(np.percentile(q[:, k], 1) + np.percentile(q[:, k], 99)) / 2 for k in (0, 2)] if len(q) > 30 else [np.nan, np.nan])
    out = np.array(out); ok = ~np.isnan(out[:, 0]); fit = [np.polyfit(hs[ok], out[ok, k], 2) for k in (0, 1)]; return lambda y: np.stack([np.polyval(f, np.clip(y, hs[0], hs[-1])) for f in fit], -1)


def around(P, mid): d = P[:, [0, 2]] - mid(P[:, 1]); return np.arctan2(d[:, 0], d[:, 1]), np.hypot(*d.T)


def sliced(s, g, only=True):
    """Splits every triangle that g = 0 crosses. Says for each triangle whether g is over 0 in it."""
    g = np.where(np.abs(g) < 1e-6, 1e-6, g); F, C = s.F, s.C; up = g > 0; k = up[F].sum(1); mix = ((k == 1) | (k == 2)) & only; s.origin = np.concatenate([np.flatnonzero(~mix), np.repeat(np.flatnonzero(mix), 3)]); made = {}; P, V = [], []; n = len(s.P); fs, cs, sign = [], [], []
    def mid(a, b):
        key = (min(a, b), max(a, b))
        if key not in made: t = np.clip(g[key[0]] / (g[key[0]] - g[key[1]]), .04, .96); made[key] = (n + len(P), t); P.append(s.P[key[0]] + (s.P[key[1]] - s.P[key[0]]) * t); V.append(s.V[key[0]] + (s.V[key[1]] - s.V[key[0]]) * t)
        i, t = made[key]; return i, (t if a < b else 1 - t)
    for f, c in zip(F[mix].tolist(), C[mix]):
        r = next(i for i in range(3) if up[f[i]] != up[f[(i + 1) % 3]] and up[f[i]] != up[f[(i + 2) % 3]]); a, b, d = f[r], f[(r + 1) % 3], f[(r + 2) % 3]; ca, cb, cd = c[r], c[(r + 1) % 3], c[(r + 2) % 3]; p, t = mid(a, b); q, w = mid(a, d); cp, cq = ca + (cb - ca) * t, ca + (cd - ca) * w; fs += [[a, p, q], [p, b, d], [p, d, q]]; cs += [[ca, cp, cq], [cp, cb, cd], [cp, cd, cq]]; sign += [up[a], up[b], up[b]]
    if P: s.P, s.V = np.concatenate([s.P, P]), np.concatenate([s.V, V]); s.F, s.C = np.concatenate([F[~mix], np.array(fs)]), np.concatenate([C[~mix], np.array(cs)]); return np.concatenate([k[~mix] == 3, np.array(sign, bool)])
    return k == 3


def groups(F, n, on):
    """Pieces among the triangles that are on: a number for each of them, -1 for the others."""
    out = np.full(len(F), -1)
    if on.any(): out[on] = corpo.pieces(F[on], n)[F[on][:, 0]]
    return out


def shell(tree, F, mark, mid, a, y, far, least=.08):
    """Along a ray from the middle of the robe: the farthest surface that looks out, and the nearest that looks in. Gives distance, triangle, distance in."""
    m = mid(np.array(y)); o = Vector((m[0], y, m[1])); v = Vector((np.sin(a), 0, np.cos(a))); t = 0.0; best, tri, inner = np.nan, -1, np.nan
    for _ in range(12):
        h = tree.ray_cast(o, v, far - t)
        if h[0] is None: break
        t += h[3]
        if h[1].dot(v) > least: best, tri = t, h[2]
        elif np.isnan(inner) and t > .05: inner = t
        o = h[0] + v * 2e-4; t += 2e-4
    return best, tri, inner


def shifted(s, L, mid, robe, own, lo, hi, low):
    """The stripes of the two sides do not stand at quite the same angle. By how much, told from the strip of robe that shows below the end."""
    u = L['height'] / 1.78; A = np.arange(lo - .5, hi + .5, .02); rows = np.arange(max(low - .16 * u, L['hem'] + .05 * u), low - .01 * u, .012 * u); hue = tone(s.V, L); far = .34 * u
    def seen(sign):
        out = np.full((len(rows), len(A)), np.nan)
        for i, y in enumerate(rows):
            for j, a in enumerate(A): k = shell(robe, s.F, None, mid, sign * a, y, far, .3)[1]; out[i, j] = hue[s.F[own[k]]].mean() if k >= 0 else np.nan
        return out
    here, there = seen(1), seen(-1); best = (9.0, 0.0)
    for d in range(-28, 29):   # there[j] is what the other side shows at -A[j]: moved by d steps it must look like here
        a, b = (here[:, d:], there[:, :len(A) - d]) if d >= 0 else (here[:, :d], there[:, -d:]); ok = ~np.isnan(a) & ~np.isnan(b)
        if ok.sum() > 60: best = min(best, (float(np.abs(a[ok] - b[ok]).mean()) + .02 * abs(d * .02), d * .02))
    print('LISTRAS', 'diferença de matiz', round(best[0], 3), 'giro', round(best[1], 2)); turn = best[1]
    # A stripe that comes from the other side must go on in what hangs below. One that would end there in plain cloth is left out.
    def column(X): c = np.array([np.median(q[~np.isnan(q)]) if (~np.isnan(q)).sum() > 2 else np.nan for q in X.T]); k = ~np.isnan(c); return np.interp(np.arange(len(c)), np.flatnonzero(k), c[k]) if k.any() else c
    want, have = column(here), np.interp(A - turn, A, column(there)); plain = float(np.median(hue[s.V[:, 2] > .9])); inside = np.flatnonzero((A > lo + .18) & (A < hi - .18) & (have > plain + .2)); met = [want[max(0, i - 3):i + 4].max() > plain + .2 for i in inside]; clean = len(met) > 0 and np.mean(met) < .5; L['plain'] = bool(clean)
    print('LISTRAS que não continuam' if clean else 'LISTRAS seguem', len(met)); near = lambda a: int(np.clip(round((a - A[0]) / .02), 0, len(A) - 1)); pure = lambda k: s.V[s.F[k], 3].max() < .2 and s.V[s.F[k], -1].max() < .5
    return turn, (lambda k, d: pure(k) and (not (clean or d) or hue[s.F[k]].max() < plain + .15)), (lambda a, k: pure(k) and abs(hue[s.F[k]].mean() - want[near(a)]) < .4)


def under(s, L, mid, mine, others, pin):
    """The robe behind one end. `mine`: triangles of that end. `others`: triangles of robe and belt that can be seen."""
    u = L['height'] / 1.78; P, F = s.P, s.F; ids = np.unique(F[mine]); q = P[ids]; ang, _ = around(q, mid); turn = np.median(ang); ang = turn + np.angle(np.exp(1j * (ang - turn))); lo, hi = np.percentile(ang, .5) - .18, np.percentile(ang, 99.5) + .18; top, low = q[:, 1].max() + .012 * u, np.percentile(q[:, 1], .5) - .07 * u
    A = np.arange(lo, hi, np.radians(2.6)); Y = np.arange(low, top, .0125 * u); robe, tail = (BVHTree.FromPolygons([tuple(p) for p in P], F[k].tolist()) for k in (others, mine)); far = .34 * u; own = np.flatnonzero(others); turn, good, alike = shifted(s, L, mid, robe, own, lo, hi, low + .07 * u); R, M, T = (np.full((len(Y), len(A)), np.nan) for _ in range(3)); tri = np.full(R.shape, -1)
    for i, y in enumerate(Y):
        for j, a in enumerate(A):
            R[i, j] = shell(robe, F, None, mid, a, y, far, .45)[0]; M[i, j], k, _ = shell(robe, F, None, mid, turn - a, y, far); tri[i, j] = own[k] if k >= 0 else -1; o, _, inner = shell(tail, F, None, mid, a, y, far)
            if not np.isnan(o): T[i, j] = min(o - .012 * u, inner if not np.isnan(inner) else 9) - .004 * u
    def fill(X, rounds=1500):
        """What is not known comes from its neighbours, as a skin of soap would."""
        ok = ~np.isnan(X)
        if ok.all() or not ok.any(): return X
        Z = np.where(ok, X, np.nanmean(X))
        for _ in range(rounds): E = np.pad(Z, 1, mode='edge'); Z = np.where(ok, X, (E[:-2, 1:-1] + E[2:, 1:-1] + E[1:-1, :-2] + E[1:-1, 2:]) / 4)
        return Z
    T0 = T.copy(); cover = ~np.isnan(T0)
    for _ in range(2): E = np.pad(cover, 1); cover = cover | E[:-2, 1:-1] | E[2:, 1:-1] | E[1:-1, :-2] | E[1:-1, 2:]
    known = ~np.isnan(R) & ~cover   # what is seen under an end, or right beside it, may be the wall of a fold
    # A deep hit is the far wall of a fold and no part of the outline.
    M0 = fill(M); low_ = lambda X: np.nanmedian(np.stack([np.roll(np.roll(np.pad(X, 3, constant_values=np.nan), a, 0), b, 1) for a in range(-3, 4) for b in range(-3, 4)]), 0)[3:-3, 3:-3]
    for _ in range(2): known &= ~(np.abs(R - M0 - low_(np.where(known, R - M0, np.nan))) > .014 * u)
    D = fill(np.where(known, R - M0, np.nan)); Z = np.where(known, R, M0 + D); T = np.maximum(T, Z - (.010 + .022 * step(Y, pin - .034 * u, pin - .012 * u))[:, None] * u)   # close to the belt, where the folds cannot be lifted, the robe goes in deeper
    for _ in range(3): Z = np.where(np.isnan(T), Z, np.minimum(Z, T)); E = np.pad(Z, 1, mode='edge'); Z = np.where(known, Z, (E[:-2, 1:-1] + E[2:, 1:-1] + E[1:-1, :-2] + E[1:-1, 2:] + 4 * Z) / 8)
    skin = Z.copy(); deep = np.full(Z.shape, 9.0); need = ~known; deep[need] = 0
    for ring in range(3): E = np.pad(deep < 9, 1); grown = E[:-2, 1:-1] | E[2:, 1:-1] | E[1:-1, :-2] | E[1:-1, 2:]; deep[grown & (deep == 9)] = ring + 1
    for _ in range(3): E = np.pad(need, 1); need = need | E[:-2, 1:-1] | E[2:, 1:-1] | E[1:-1, :-2] | E[1:-1, 2:]
    Z = Z - np.clip(deep, 0, 3) * .0012 * u; grid = (A.copy(), Y.copy(), skin); fine = 3; yy, aa = np.arange((len(Y) - 1) * fine + 1) / fine, np.arange((len(A) - 1) * fine + 1) / fine
    def between(X):
        i, j = np.minimum(yy.astype(int), len(Y) - 2), np.minimum(aa.astype(int), len(A) - 2); p, q = (yy - i)[:, None], (aa - j)[None]; return X[i][:, j] * (1 - p) * (1 - q) + X[i + 1][:, j] * p * (1 - q) + X[i][:, j + 1] * (1 - p) * q + X[i + 1][:, j + 1] * p * q
    need = between(need.astype(float)) > .999; own_ = between((deep > 0).astype(float)) > .999; Z, M0 = between(Z), between(M0); Y, A = np.interp(yy, np.arange(len(Y)), Y), np.interp(aa, np.arange(len(A)), A); tri = np.full(Z.shape, -1); off = np.zeros(Z.shape)
    for i, y in enumerate(Y):
        for j, a in enumerate(A):
            if need[i, j]:
                k = shell(robe, F, None, mid, a, y, far, .45)[1] if own_[i, j] else -1; own_[i, j] &= k >= 0 and alike(a, own[k])   # beside the end it goes on wearing the picture of its own side
                if not own_[i, j]: 
                    for d in sorted(np.arange(-15, 16) * .03, key=abs):
                        k = shell(robe, F, None, mid, turn - a - d, y, far)[1]
                        if k >= 0 and good(own[k], abs(d) > .01): off[i, j] = d; break
                tri[i, j] = own[k] if k >= 0 else -1
    m = mid(Y); X = np.stack([m[:, None, 0] + np.sin(A) * Z, np.repeat(Y[:, None], len(A), 1), m[:, None, 1] + np.cos(A) * Z], -1).reshape(-1, 3); w = len(A); faces = []
    for i in range(len(Y) - 1):
        for j in range(w - 1):
            a, b, c, d = i * w + j, i * w + j + 1, (i + 1) * w + j + 1, (i + 1) * w + j
            if need.reshape(-1)[[a, b, c, d]].all(): faces += [[a, b, c], [a, c, d]]
    faces = np.array(faces)
    if len(faces) == 0: return None
    # Each triangle wears the picture that lies at its mirrored place on the other side.
    uv = np.zeros((len(faces), 3, s.C.shape[2])); flat = np.repeat(np.arange(len(faces)), 3); back = {}
    for f, t in enumerate(faces):
        i, j = np.divmod(t, w); g = (int(round(i.mean())), int(round(j.mean()))); k, same, more = tri[g], own_[g], off[g]
        if k < 0: k = tri[tri >= 0][np.abs(np.flatnonzero(tri.reshape(-1) >= 0) - t[0]).argmin()]
        a, b, c = P[F[k]]; e1, e2 = b - a, c - a; g = np.array([[e1 @ e1, e1 @ e2], [e1 @ e2, e2 @ e2]]); inv = np.linalg.pinv(g)
        for v in range(3): q = X[t[v]]; m1 = mid(np.array(q[1])); h, way = (Z.reshape(-1)[t[v]], A[j[v]]) if same else (M0.reshape(-1)[t[v]], turn - A[j[v]] - more); q = np.array([m1[0] + np.sin(way) * h, q[1], m1[1] + np.cos(way) * h]); x, y = inv @ [e1 @ (q - a), e2 @ (q - a)]; uv[f, v, :2] = s.C[k, 0, :2] * (1 - x - y) + s.C[k, 1, :2] * x + s.C[k, 2, :2] * y
    n = malha.cross(X, faces); c = X[faces].mean(1); out = c - np.insert(mid(c[:, 1]), 1, c[:, 1], 1)
    if ((n * out).sum(1) < 0).mean() > .5: faces, uv = faces[:, ::-1], uv[:, ::-1]
    used = np.unique(faces); new = np.full(len(X), -1); new[used] = np.arange(len(used)); print('ROBE SOB O MANTO', len(faces), 'triângulos, altura', round(low, 2), 'a', round(top, 2), 'novo %', round(100 * float((~known).mean()), 1)); return X[used], new[faces], uv, grid


def trimmed(s, L, mid, seam, grid, robe, gone):
    """The rim of the robe where the end was cut off still climbs towards it. What climbs is to be taken away (below 0 in what this gives back), and the rest of the rim is laid on
    the outline that the new robe has."""
    u = L['height'] / 1.78; A, Y, Z = grid; tree = KDTree(len(seam))
    for i, p in enumerate(seam): tree.insert(p, i)
    tree.balance(); ang, r = around(s.P, mid); a = A[0] + np.angle(np.exp(1j * (ang - A[0] - np.ptp(A) / 2))) + np.ptp(A) / 2; y = s.P[:, 1]; near = np.flatnonzero(robe & (a >= A[0]) & (a <= A[-1]) & (y >= Y[0]) & (y <= Y[-1])); d = np.full(len(s.P), 9.0)
    for i in near: d[i] = tree.find(s.P[i])[2]
    i = np.clip(np.searchsorted(Y, y) - 1, 0, len(Y) - 2); j = np.clip(np.searchsorted(A, a) - 1, 0, len(A) - 2); p, q = np.clip((y - Y[i]) / (Y[i + 1] - Y[i]), 0, 1), np.clip((a - A[j]) / (A[j + 1] - A[j]), 0, 1); want = (Z[i, j] * (1 - q) + Z[i, j + 1] * q) * (1 - p) + (Z[i + 1, j] * (1 - q) + Z[i + 1, j + 1] * q) * p; off = r - want
    n = np.zeros_like(s.P); fn = malha.cross(s.P, s.F)
    for c in range(3): np.add.at(n, s.F[:, c], fn)
    n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-20; m = mid(y); out = s.P - np.stack([m[:, 0], y, m[:, 1]], 1); out /= np.linalg.norm(out, axis=1, keepdims=True) + 1e-20; look = (n * out).sum(1)
    bad = malha.Net(s.F, len(s.P)).smooth(((d < .026 * u) & ((look < .5) | (np.abs(off) > .010 * u))).astype(float), 3); g = np.minimum(d - .008 * u, (.4 - bad) * .03 * u); g[d > .034 * u] = 1; g[gone] = -1
    # The rim dives a little below the new robe, which itself goes down further away: the two cross at a flat angle, and no edge stands free.
    k = np.clip((.040 * u - d) / (.028 * u), 0, 1); k = k * k * (3 - 2 * k); k[np.abs(off) > .03 * u] = 0; move = -(off + .003 * u) * k; s.P[:, [0, 2]] += out[:, [0, 2]] * move[:, None]
    print('BEIRA ASSENTADA', int((k > .01).sum()), 'pontos, mm', round(1000 * float(np.abs(move).max()), 1)); return g


def turned_edge(s, L, mid, red):
    """The edge of an end that turns inwards lies in its own shadow, and there the red was taken for robe. Told by the hue, which a shadow mostly keeps, and by standing across
    the outline of the robe, which the red stripes of the robe never do. What looks inwards is no robe at all: of the robe there is only the outside."""
    u = L['height'] / 1.78; h = tone(s.V, L); robe = s.V[:, 2] > .5; a, b = np.median(h[red > .8]), np.median(h[robe])
    n = np.zeros_like(s.P); fn = malha.cross(s.P, s.F)
    for k in range(3): np.add.at(n, s.F[:, k], fn)
    n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-20; m = mid(s.P[:, 1]); d = s.P - np.stack([m[:, 0], s.P[:, 1], m[:, 1]], 1); d /= np.linalg.norm(d, axis=1, keepdims=True) + 1e-20
    out = (n * d).sum(1); can = robe & (((h > b + .22 * (a - b)) & (out < .62)) | (out < -.12)) & (s.P[:, 1] < L['belt'] + .03 * u) & (s.P[:, 1] > L['hem'] + .15 * u); on = red > .5; e = np.concatenate([s.F[:, [0, 1]], s.F[:, [1, 2]], s.F[:, [2, 0]]])
    for _ in range(30): more = on.copy(); more[e[:, 0]] |= on[e[:, 1]]; more[e[:, 1]] |= on[e[:, 0]]; more &= can | on; on = more
    print('DOBRA DO MANTO', int((on & (red <= .5)).sum()), 'pontos; matiz', round(float(a), 2), round(float(b), 2)); return on.astype(float)


def lifted(s, L, mid, ids, faces, grid, pin):
    """The bottom of a deep fold may lie behind the new robe, which would show there in stripes: it comes out until it lies just over the robe."""
    u = L['height'] / 1.78; A, Y, Z = grid; q = s.P[ids]; a, r = around(q, mid); a = A.mean() + np.angle(np.exp(1j * (a - A.mean()))); x, y = np.clip((a - A[0]) / (A[1] - A[0]), 0, len(A) - 1.001), np.clip((q[:, 1] - Y[0]) / (Y[1] - Y[0]), 0, len(Y) - 1.001); j, i = x.astype(int), y.astype(int); x, y = x - j, y - i
    z = Z[i, j] * (1 - y) * (1 - x) + Z[i, j + 1] * (1 - y) * x + Z[i + 1, j] * y * (1 - x) + Z[i + 1, j + 1] * y * x; up = np.zeros(len(s.P)); up[ids] = np.clip(z + .005 * u - r, 0, .05 * u) * step(pin - q[:, 1], 0, .012 * u); soft = malha.Net(faces, len(s.P)).smooth(up, 6, .5); up = np.maximum(up, soft)[ids]; m = mid(q[:, 1]); way = (q[:, [0, 2]] - m) / (r[:, None] + 1e-9)
    s.P[ids, 0] += way[:, 0] * up; s.P[ids, 2] += way[:, 1] * up; print('PREGAS ERGUIDAS sobre a túnica', int((up > .001).sum()), 'pontos, até mm', round(float(up.max()) * 1000, 1))


def tucked(s, L, mid):
    """Whether the cloth on the back goes in under the belt instead of hanging over it: then the belt is seen all along its width."""
    u = L['height'] / 1.78; y = s.P[:, 1] - L['belt']; a = around(s.P, mid)[0]; back = (np.abs(a) > np.pi / 2) & (s.V[:, 12:14].max(1) < 0); part = (np.mod(a, 2 * np.pi) / (2 * np.pi) * 48).astype(int) % 48; got = []
    for k in np.unique(part[back]):
        on = back & (part == k); over, at = on & (y > .05 * u) & (y < .10 * u), on & (np.abs(y) < .016 * u)
        if over.sum() > 5 and at.sum() > 5 and (s.V[over, 3] > .5).mean() > .6: got.append((s.V[at, 4] > .5).mean())
    print('MANTO NO CINTO das costas', len(got), 'partes, cinto à vista', np.round(got, 2).tolist()); return len(got) > 2 and np.median(got) > .2


def free_ends(s, L):
    """Changes the skin and adds a last field: which end a vertex belongs to, or that it is new robe under one."""
    u = L['height'] / 1.78; W, arm = s.V[:, :6], s.V[:, 12:14]; mid = axis(s.P, W, arm, L); high = np.linspace(L['hem'], L['belt'] + .06 * u, 24)
    if not L.get('mantle', True) or 'manto-preso' in L.get('hints', ()): s.V = np.concatenate([s.V, np.zeros((len(s.P), 2))], 1); L['ends'] = {}; L['axis'] = [[float(h), *map(float, mid(np.array(h)))] for h in high]; print('SEM MANTO'); return s   # a veil stays on the head and is no end; in the street nothing moves cloth by itself, and a mantle that stays on the robe cannot tear
    net = malha.Net(s.F, len(s.P)); red = s.V[:, 3] * (arm.max(1) < .02); red = np.maximum(red, turned_edge(s, L, mid, red)); g = net.smooth(red, 6) - .5; on = sliced(s, g); s.V = np.concatenate([s.V, np.zeros((len(s.P), 2))], 1); L['ends'] = {}; belt = L['belt']; pins = {BACK: belt + (-.022 if tucked(s, L, mid) else BLADE) * u, FRONT: belt - .022 * u}; c = s.P[s.F].mean(1); a = around(c, mid)[0]; behind = np.abs(a) > np.pi / 2; pin = np.where(behind, pins[BACK], pins[FRONT]); low = c[:, 1] < pin; size = malha.area(s.P, s.F); lab = groups(s.F, len(s.P), on & low); chosen = {}
    for k in np.unique(lab[lab >= 0]):
        t = lab == k; ys = s.P[s.F[t]][:, :, 1]; tag = BACK if (size[t] * behind[t]).sum() > size[t].sum() / 2 else FRONT
        if size[t].sum() > .012 * u * u and ys.max() > pins[tag] - .03 * u and np.ptp(ys) > .15 * u: chosen.setdefault(tag, np.zeros(len(s.F), bool)); chosen[tag] |= t
    # What is shut in by an end belongs to it: a tassel, a shadow that was taken for another cloth.
    rest = low & ~np.any([*chosen.values(), np.zeros(len(s.F), bool)], 0); lab = groups(s.F, len(s.P), rest); full = np.bincount(lab[lab >= 0], weights=size[lab >= 0], minlength=len(s.P)); edge = {t: np.isin(np.arange(len(s.P)), s.F[k]) for t, k in chosen.items()}
    for k in np.unique(lab[lab >= 0]):
        if full[k] > .006 * u * u: continue
        t = lab == k; touch = {q: e[s.F[t]].any() for q, e in edge.items()}
        for q in chosen:
            if touch[q] and s.P[s.F[t]][:, :, 1].min() > L['hem'] + .12 * u: chosen[q] |= t; break
    # What hangs from the shoulder is free. What goes from the shoulder to the belt and is held there stays with the body: the line between the two.
    c = s.P[s.F].mean(1); a = around(c, mid)[0]; slits = {}
    for q, k in chosen.items():
        if pins[q] < belt + .06 * u: continue
        base = np.angle(np.exp(1j * a[k]).mean()); w = np.angle(np.exp(1j * (a - base))); hang, over = (k & (c[:, 1] > belt + p * u) & (c[:, 1] < belt + g * u) for p, g in ((-.09, -.03), (.035, .09)))
        if hang.sum() < 30 or over.sum() < 30: continue
        h, o = np.percentile(w[hang], [2, 98]), np.percentile(w[over], [2, 98]); side = 1 if o[1] - h[1] > h[0] - o[0] else -1; extra = (o[1] - h[1]) if side > 0 else (h[0] - o[0])
        if extra < .12: continue
        edge = h[1] if side > 0 else h[0]; slits[q] = [float(base + edge), side]; chosen[q] = k & ~((side * (w - edge) > 0) & (c[:, 1] > belt + .004 * u)); print('PRESO NO CINTO', int((k & ~chosen[q]).sum()), 'triângulos do manto além de', round(float(edge), 2))
    # And so does what has its hue and lies hidden under it: the groove between the two cloths.
    hue = tone(s.V, L); pale, red = np.median(hue[s.V[:, 2] > .5]), np.median(hue[s.V[:, 3] > .8]); warm, shade = (hue[s.F].mean(1) > pale + k * (red - pale) for k in (.22, .06)); dull = np.median(s.V[s.V[:, 2] > .9, 9:12], 0); taken = np.any([*chosen.values(), np.zeros(len(s.F), bool)], 0); c = s.P[s.F].mean(1); m = mid(c[:, 1]); way = c - np.stack([m[:, 0], c[:, 1], m[:, 1]], 1); way /= np.linalg.norm(way, axis=1, keepdims=True) + 1e-20
    for q in chosen:
        tree = BVHTree.FromPolygons([tuple(p) for p in s.P], s.F[chosen[q]].tolist()); more = np.zeros(len(s.F), bool)
        for i in np.flatnonzero(low & warm & ~taken): more[i] = tree.ray_cast(Vector(c[i] + way[i] * .0005), Vector(way[i]), .05 * u)[0] is not None
        chosen[q] |= more; taken |= more; dim = [i for i in np.flatnonzero(low & shade & ~taken) if tree.ray_cast(Vector(c[i] + way[i] * .0005), Vector(way[i]), .05 * u)[0] is not None]; ids = np.setdiff1d(np.unique(s.F[dim]), np.unique(s.F[taken])); s.V[ids, -1] = 1; s.V[ids, 9:12] = dull   # shade of the end that was painted on the robe
        print('SULCO DO MANTO', int(more.sum()), 'triângulos')
    robe = np.where(s.V[:, 2] + s.V[:, 4] > .5, True, False); seen = ~np.any([*chosen.values(), np.zeros(len(s.F), bool)], 0) & robe[s.F].any(1) & ~on & (s.V[:, 12:14].max(1)[s.F].max(1) < 0); fresh, bare = [], {}
    for tag, k in chosen.items():
        got = under(s, L, mid, k, seen, pins[tag]); bare[tag] = L.pop('plain', False); fresh.append((tag, got)) if got else None
    gone, seams = np.any([*chosen.values(), np.zeros(len(s.F), bool)], 0), {}; cloth = (s.V[:, 2] + s.V[:, 4] > .5) & (s.V[:, 12:14].max(1) < 0)
    for tag, got in fresh: k = chosen[tag]; both = np.intersect1d(np.unique(s.F[k]), np.unique(s.F[~gone])); both = both[s.P[both, 1] < pins[tag] - .004 * u]; seams[tag] = s.P[both].copy()
    for tag, got in fresh:
        rim = np.isin(np.arange(len(s.P)), s.F[gone]); own = rim & ~np.isin(np.arange(len(s.P)), s.F[~gone]); held = np.isin(np.arange(len(s.P)), s.F[~gone & ~cloth[s.F].any(1)]); soft = (cloth | rim) & ~own & ~held; whole = soft[s.F].all(1) & cloth[s.F].any(1); keep = sliced(s, trimmed(s, L, mid, seams[tag], got[3], soft, own), soft[s.F].all(1) & ~gone); o = s.origin
        chosen = {q: k[o] for q, k in chosen.items()}; gone = gone[o]; cut = np.zeros(len(o), bool) if tag == fresh[0][0] else cut[o]; cut |= ~keep & ~gone & whole[o]; cloth = (s.V[:, 2] + s.V[:, 4] > .5) & (s.V[:, 12:14].max(1) < 0)
        print('BEIRA APARADA', int(cut.sum()), 'triângulos')
    for tag, k in chosen.items():
        both = np.intersect1d(np.unique(s.F[k]), np.unique(s.F[~k])); both = both[s.P[both, 1] < pins[tag] - .004 * u]; new = np.arange(len(s.P)); new[both] = len(s.P) + np.arange(len(both)); s.P = np.concatenate([s.P, s.P[both]]); s.V = np.concatenate([s.V, s.V[both]]); s.F[k] = new[s.F[k]]; ids = np.unique(s.F[k]); ids = ids[s.P[ids, 1] < pins[tag]]; s.V[ids, -2] = tag; s.V[ids, :6] = [0, 0, 0, 1, 0, 0]
        for q, got in fresh:
            if q == tag: lifted(s, L, mid, ids, s.F[k], got[3], pins[tag])
        L['ends'][tag] = dict(pin=pins[tag], low=float(np.percentile(s.P[ids, 1], 1.5)), slit=slits.get(tag), plain=bare.get(tag, False)); print('PONTA DO MANTO', {1: 'costas', 2: 'frente'}[tag], int(k.sum()), 'triângulos, solta em', len(both), 'pontos, y', round(L['ends'][tag]['low'], 3), 'a', round(pins[tag], 3))
    if fresh: s.F, s.C = s.F[~cut], s.C[~cut]
    for tag, (X, faces, uv, _) in fresh:
        field = np.zeros((len(X), s.V.shape[1])); field[:, 2] = 1; field[:, 9:12] = np.median(s.V[(s.V[:, 2] > .9), 9:12], 0); field[:, 12:14] = -1; field[:, -2] = UNDER; s.add(X, field, faces + len(s.P), uv)
    L['axis'] = [[float(h), *map(float, mid(np.array(h)))] for h in np.linspace(L['hem'], belt + .06 * u, 24)]; return s


def middle(L):
    """The same axis again, from the marks."""
    a = np.array(L['axis']); return lambda y: np.stack([np.interp(y, a[:, 0], a[:, k]) for k in (1, 2)], -1)
