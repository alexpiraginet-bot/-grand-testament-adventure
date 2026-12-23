"""From the bare surface to one that can move: the floor inside the robe goes, the legs go on to the knee, the eyes open around balls of their own.
`blender -b --factory-startup -t 10 -P preparar.py -- MESH.glb FOLDER NAME [height]` writes NAME-preparado.npz, NAME-marcas.json and NAME-marcas.png"""
import json, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
import corpo, figura, malha, manto, remendo
from malha import step

BALL, LID, HALF, UP, LOW = .0145, .0011, .0128, .0049, .0040   # of a man of 1.78 m: ball, thickness of the lid, opening


class Skin:
    """Vertices with their fields, triangles with values at the corners."""
    def __init__(self, P, F, corners, fields): self.P, self.F, self.C, self.V = P, F, corners, fields
    def drop(self, gone): self.F, self.C = self.F[~gone], self.C[~gone]; return self
    def tidy(self): used = np.unique(self.F); new = np.full(len(self.P), -1); new[used] = np.arange(len(used)); self.P, self.F, self.V = self.P[used], new[self.F], self.V[used]; return self
    def add(self, P, V, F, C): self.F = np.concatenate([self.F, np.asarray(F, int)]); self.C = np.concatenate([self.C, C]); self.P = np.concatenate([self.P, P]); self.V = np.concatenate([self.V, V]); return self
    def copy(self): return Skin(self.P.copy(), self.F.copy(), self.C.copy(), self.V.copy())


def loops(F):
    """Closed rows of open edges, in the order of the triangles that own them."""
    e = np.concatenate([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]]); k = np.sort(e, 1); _, back, n = np.unique(k, axis=0, return_inverse=True, return_counts=True); o = e[n[back.reshape(-1)] == 1]; go = {}
    for a, b in o.tolist(): go.setdefault(a, []).append(b)
    out = []
    while go:
        a = next(iter(go)); row = [a]
        while True:
            b = go[row[-1]].pop()
            if not go[row[-1]]: del go[row[-1]]
            if b == a or b not in go: break
            row.append(b)
        out.append(row)
    return out


def thighs(s, L):
    """Some sculptures have no floor under the skirt: it is hollow, with a lining and with the thighs in it. There the hem stays as it is. Leg is what looks away from the bone and hangs
    together with the foot; where a thread or a fold touches it the two are parted, and above the height where both thighs still stand free they are cut off, out of sight."""
    u = L['height'] / 1.78; P, F = s.P, s.F; n = len(P); hem = L['hem']; N = malha.normals(P, F); side = (P[:, 0] > L['face']['middle']).astype(int); hs = np.arange(hem - .04 * u, hem + .17 * u, .02 * u); far, out, wide = np.zeros(n), np.zeros(n), np.zeros(n); top = 9.0
    for i, name in enumerate(('Right', 'Left')):
        A, K, H = (np.array(L[name][k]) for k in ('ankle', 'knee', 'hip')); m = side == i; y = P[m, 1]; b = A + (K - A) * np.clip((y - A[1]) / (K[1] - A[1]), 0, 1)[:, None] + (H - K) * (np.maximum(y - K[1], 0) / (H[1] - K[1]))[:, None]; q = (P[m] - b)[:, [0, 2]]; far[m] = np.hypot(*q.T); out[m] = (q * N[m][:, [0, 2]]).sum(1) / (far[m] + 1e-9); turn = np.zeros(n, int); turn[m] = ((np.arctan2(q[:, 0], q[:, 1]) + np.pi) / (2 * np.pi) * 16).astype(int) % 16; high = hem - .04 * u; w = []   # the leg's own radius per height and direction
        for y in hs:
            on = m & (np.abs(P[:, 1] - y) < .01 * u) & (out > .5) & (far < .11 * u); r = np.array([far[on & (turn == t)].min() if (on & (turn == t)).any() else np.nan for t in range(16)]); w.append(np.where(np.isnan(r), np.nanmedian(r) if np.isfinite(r).any() else .06 * u, r))
            if np.isnan(r).sum() > 1: break
            high = y
        w = np.array(w); w = np.maximum(w, np.maximum(np.roll(w, 1, 1), np.roll(w, -1, 1))); w = np.maximum(w, np.maximum(np.r_[w[1:], w[-1:]], np.r_[w[:1], w[:-1]])); j = np.clip(np.round((P[m, 1] - hs[0]) / (.02 * u)).astype(int), 0, len(w) - 1); wide[m] = w[j, turn[m]]; top = min(top, high)
    if top < hem + .055 * u: return False
    y = P[:, 1]; low = y < hem - .045 * u; band = ~low & (y < top + .06 * u); sure = low | (band & (out > .5) & (far < wide + .008 * u)); cloth = ~low & (~band | (out < .1) | (far > wide + .016 * u)); lab = corpo.pieces(F[sure[F].all(1)], n); feet = [np.bincount(lab[(y < .05 * u) & (side == i)]).argmax() for i in (0, 1)]; leg = sure & np.isin(lab, feet)
    for _ in range(12):   # what is neither goes to the leg if it hangs on it
        f = F[leg[F].any(1)]; more = np.unique(f); more = more[~leg[more] & ~cloth[more]]
        if not len(more): break
        leg[more] = True
    over = y > top; part = leg[F].any(1) & ~leg[F].all(1) & (~over[F]).any(1); high = (leg & over)[F].any(1); lab = corpo.pieces(F[over[F].all(1)], n); pocket = np.unique(lab[F[high & over[F].all(1)]]); hidden = np.isin(lab[F[:, 0]], pocket) & over[F].all(1) if lab[y.argmax()] not in pocket else np.zeros(len(F), bool); gone = part | high | hidden
    lab = corpo.pieces(F[~gone], n); robe = np.bincount(lab[(y > hem + .02 * u) & ~leg & (s.V[:, 0] < .5)]).argmax(); own = [np.bincount(lab[(y < .05 * u) & (side == i)]).argmax() for i in (0, 1)]
    if robe in own: print('COXAS presas ao pano'); return False
    s.drop(gone); lab = corpo.pieces(s.F, n); many = np.bincount(lab[s.F[:, 0]], minlength=n); s.drop(many[lab[s.F[:, 0]]] < 60).tidy(); print('COXAS livres até', round(float(top - hem), 3), 'm acima da barra; contatos', int(part.sum()), 'escondidos', int((high | hidden).sum()), 'triângulos')
    # The places where cloth touched the leg are closed again.
    lab = corpo.pieces(s.F, len(s.P)); own = {np.bincount(lab[(s.P[:, 1] < .05 * u) & ((s.P[:, 0] > L['face']['middle']) == bool(i))]).argmax() for i in (0, 1)}
    for row in loops(s.F):
        q = s.P[row]
        if lab[row[0]] not in own or len(row) < 3 or np.ptp(q, axis=0).max() > .06 * u or q[:, 1].max() > top - .012 * u: continue
        k = len(s.P); m = len(row); wanted = set(row); at = {v: x for f, cs in zip(s.F.tolist(), s.C) for v, x in zip(f, cs) if v in wanted}; tri = np.stack([np.roll(row, -1), row, np.full(m, k)], 1); c = np.zeros((m, 3, 5)); c[:, :, :2] = np.mean([at[v][:2] for v in row], 0); v = s.V[row].mean(0, keepdims=True); v[:, 8] = 1; s.add(q.mean(0, keepdims=True), v, tri, c); print('  furo na perna fechado', m, 'pontos', np.ptp(q, axis=0).round(3).tolist())
    return True


def open_robe(s, L):
    """Takes away the floor between hem and legs, and gives back which piece is legs."""
    if L.get('short') and thighs(s, L): return
    if L['floor'] < .008 * (L['height'] / 1.78) ** 2: return
    u = L['height'] / 1.78; P, F = s.P, s.F; n = malha.cross(P, F); ny = n[:, 1] / (np.linalg.norm(n, axis=1) + 1e-20); c = P[F].mean(1); y = L['floor_at']; can = (ny < -.25) & (c[:, 1] < y + .035 * u) & (c[:, 1] > y - .022 * u); seed = can & (ny < -.75) & (np.abs(c[:, 1] - y) < .012 * u); on = np.zeros(len(P), bool); on[F[seed]] = True; gone = seed
    for _ in range(400):
        more = can & on[F].any(1)
        if (more == gone).all(): break
        gone = more; on[F[gone]] = True
    s.drop(gone); lab = corpo.pieces(s.F, len(P)); many = np.bincount(lab[s.F[:, 0]], minlength=len(P)); s.drop(many[lab[s.F[:, 0]]] < 60).tidy(); print('TAMPA fora', int(gone.sum()), 'triângulos')


def legs(s, L):
    """The shins go on inside the robe as far as a long step can show them. Nobody ever sees more, and what is not there cannot come through the cloth: they
    end above the knee and grow thin on the way. Under a short tunic they begin at the knee, or higher, and go on along the thigh."""
    u = L['height'] / 1.78; P = s.P; lab = corpo.pieces(s.F, len(P))
    for side, k in (('Left', 1), ('Right', -1)):
        a = np.array(L[side]['ankle']); foot = np.flatnonzero((P[:, 1] < .05 * u) & (P[:, 0] * k > 0)); own = np.bincount(lab[foot]).argmax(); knee = np.array(L[side]['knee']); hip = np.array(L[side]['hip']); best = None
        def bone(h): return a + (knee - a) * np.clip((h - a[1]) / (knee[1] - a[1]), 0, 1) + (hip - knee) * max(h - knee[1], 0) / (hip[1] - knee[1])
        for row in loops(s.F):
            if lab[row[0]] != own or len(row) < 8: continue
            q = P[row]; m = (q.min(0) + q.max(0)) / 2
            if m[0] * k > 0 and np.hypot(*(m - bone(m[1]))[[0, 2]]) < .09 * u and m[1] < L['hem'] + .25 * u and np.ptp(q[:, 0]) < .20 * u and (best is None or len(row) > len(best)): best = row
        loose = best is None   # the leg is one piece with the robe there: the shin starts inside the skin, just below the hem
        if loose: c = bone(L['hem']); near = np.hypot(P[:, 0] - c[0], P[:, 2] - c[2]) < (.105 if L.get('short') else .075) * u; best = np.flatnonzero(near & (np.abs(P[:, 1] - (L['hem'] - .016 * u)) < .006 * u)).tolist()
        if len(best) < 6: print('PERNA', side, 'não encontrada'); continue
        q = P[best]; m = (q.min(0) + q.max(0)) / 2; g = np.arctan2(q[:, 0] - m[0], q[:, 2] - m[2]); r0 = np.hypot(q[:, 0] - m[0], q[:, 2] - m[2]) * (.94 if loose else 1); y0 = m[1]; n = 20; ang = np.arange(n) * 2 * np.pi / n; o = np.argsort(g); r1 = np.interp(ang, np.r_[g[o] - 2 * np.pi, g[o], g[o] + 2 * np.pi], np.r_[r0[o], r0[o], r0[o]]); top = max(knee[1] + .11 * u, y0 + .13 * u); hs = np.linspace(y0 + .006 * u, top, 18); rings = []
        for h in hs:
            t = (h - a[1]) / (knee[1] - a[1]); c = bone(h); w = step(h, y0, y0 + .09 * u); c = np.r_[m[0], h, m[2]] * (1 - w) + np.r_[c[0], h, c[2] + 0] * w; calf = (.043 + .017 * np.exp(-((t - .68) / .24) ** 2) + .012 * step(t, .85, 1.02)) * u; calf = calf if not L.get('short') else min(r0.mean(), .085 * u); back = 1 + .22 * np.exp(-((t - .68) / .22) ** 2) * np.maximum(-np.cos(ang), 0); rr = (r1 * (1 - w) + calf * back * w) * (1 - .30 * step(h, max(knee[1], y0) + .03 * u, top)); rings.append(np.stack([c[0] + np.sin(ang) * rr, np.full(n, h), c[2] + np.cos(ang) * rr], 1))
        # From the open edge to the first even ring, then ring to ring, then a lid out of sight.
        base = len(s.P); new = np.concatenate(rings + [np.array([[rings[-1][:, 0].mean(), top, rings[-1][:, 2].mean()]])]); F = []; row = best[::-1]; ga = np.arctan2(P[row][:, 0] - m[0], P[row][:, 2] - m[2]); i0 = int(np.argmin(np.abs(np.angle(np.exp(1j * (ga - ang[0])))))); row = row[i0:] + row[:i0]; ga = np.unwrap(np.arctan2(P[row][:, 0] - m[0], P[row][:, 2] - m[2])); turn = np.sign(ga[-1] - ga[0]) or 1
        ga = (ga - ga[0]) * turn; i = j = 0; N = len(row); idx = lambda j: base + int(turn * j) % n
        while not loose and (i < N or j < n):
            nexta = ga[i + 1] if i + 1 < N else 2 * np.pi; nextb = (j + 1) * 2 * np.pi / n
            if j >= n or (i < N and nexta <= nextb): F.append([row[i % N], row[(i + 1) % N], idx(j)]); i += 1
            else: F.append([row[i % N], idx(j + 1), idx(j)]); j += 1
        for r in range(len(rings) - 1):
            for q in range(n): a0, a1, b0, b1 = base + r * n + q, base + r * n + (q + 1) % n, base + (r + 1) * n + q, base + (r + 1) * n + (q + 1) % n; F += [[a0, a1, b1], [a0, b1, b0]]
        e = base + (len(rings) - 1) * n; F += [[e + q, e + (q + 1) % n, base + len(rings) * n] for q in range(n)]; F = np.array(F); X = np.concatenate([s.P, new]); c = X[F].mean(1); out = c - np.stack([np.interp(c[:, 1], hs, [r[:, 0].mean() for r in rings]), c[:, 1], np.interp(c[:, 1], hs, [r[:, 2].mean() for r in rings])], 1); last = c[:, 1] > top - 1e-6; out[last] = [0, 1, 0]; flip = (malha.cross(X, F) * out).sum(1) < 0; F[flip] = F[flip][:, ::-1]
        # They take the colour of the skin next to them.
        field = s.V[best].mean(0); field[:6] = [1, 0, 0, 0, 0, 0]; field[8] = 1; field[9:12] = np.median(s.V[best][:, 9:12], 0); corner = np.zeros((len(F), 3, 5)); wanted = set(best); near = {v: c for f, cs in zip(s.F.tolist(), s.C) for v, c in zip(f, cs) if v in wanted}; corner[:, :, :2] = np.mean([near[v][:2] for v in best], 0); s.add(new, np.repeat(field[None], len(new), 0), F, corner); print('PERNA', side, 'até', round(float(top), 3), len(F), 'triângulos'); P = s.P; lab = corpo.pieces(s.F, len(P))


def sides(P, F, V, L, J):
    """For each arm how much closer a place is to the sleeve than to the trunk, on the way over the cloth and not through the air: metres, over 0 on the arm."""
    u = L['height'] / 1.78; g = corpo.Graph(P, F); N = malha.normals(P, F); mantle = V[:, 3] > .5; mid = L['face']['middle']; out = []; top = min(J['LeftArm'][1], J['RightArm'][1]); trunk = (np.abs(P[:, 0] - mid) < .13 * u) | (P[:, 1] < L['belt'] - .36 * u) | (mantle & (P[:, 1] < top - .10 * u)) | (P[:, 1] > top + .12 * u)
    for side, k in (('Left', 1), ('Right', -1)):
        A, E, H = J[side + 'Arm'], J[side + 'ForeArm'], J[side + 'Hand']; seed = (P[:, 0] * k > .24 * u) & (np.linalg.norm(P - H, axis=1) < .07 * u)
        for a, b, t0, r in ((A, E, .30, .11), (E, H, 0, .10)): d = b - a; t = (P - a) @ d / (d @ d); q = P - a - np.clip(t, 0, 1)[:, None] * d; l = np.linalg.norm(q, axis=1); seed |= (t > t0) & (t < 1) & (l < r * u) & (q[:, 0] * k > .012 * u) & ((q * N).sum(1) > .35 * l) & ~mantle
        seed &= ~trunk; far = [g.far(np.flatnonzero(x), .9 * u) for x in (seed, trunk)]; far = [np.minimum(x, 1.0) for x in far]; out.append(far[1] - far[0])
    return np.stack(out, 1)


def apart(s, L, J):
    """A sculpted body is one skin: where a sleeve touches skirt or mantle the two are one. They are cut there, far below the armpit. The line between arm and trunk that runs
    around the shoulder is no bridge, however low the web under the arm hangs: only pieces of line that do not reach the shoulder are. The last two fields say who belongs to which arm."""
    u = L['height'] / 1.78; top = min(J['LeftArm'][1], J['RightArm'][1])
    for turn in range(6):
        d = sides(s.P, s.F, s.V, L, J); y = s.P[:, 1]; bridge = np.zeros(len(s.F), bool); y = np.where((s.V[:, 3] > .5) & (y > top - .17 * u), 9, y)   # a seam that goes in under the mantle reaches the shoulder too
        for i in (0, 1):
            q = d[s.F, i]; line = (q.min(1) < 0) & (q.max(1) >= 0); lab = corpo.pieces(s.F[line], len(s.P)); high = np.full(len(s.P), -9.0); on = np.unique(s.F[line]); np.maximum.at(high, lab[on], y[on]); bridge[np.flatnonzero(line)[high[lab[s.F[line][:, 0]]] < top - .06 * u]] = True
        if not bridge.any(): break
        c = s.P[s.F[bridge]].mean(1); print('PONTE manga/corpo', int(bridge.sum()), 'triângulos em x', c[:, 0].min().round(2), c[:, 0].max().round(2), 'y', c[:, 1].min().round(2), c[:, 1].max().round(2)); keep = np.flatnonzero(~bridge); s.F, s.C = s.F[keep], s.C[keep]; lab = corpo.pieces(s.F, len(s.P)); size = np.bincount(lab[s.F[:, 0]], minlength=len(s.P)); crumb = size[lab[s.F[:, 0]]] < 60; s.drop(crumb).tidy()
    d = sides(s.P, s.F, s.V, L, J); s.V = np.concatenate([s.V, d], 1); return s


def bowl(s, row, k, deep, rings, colour, uv):
    """Closes a round rim with skin that goes `deep` to the inside: the end of an arm, or the side of the trunk that an armhole shows. Gives the middle, the way in and the new vertices."""
    q = s.P[row]; nxt = np.roll(q, -1, 0); w = np.linalg.norm(nxt - q, axis=1) + np.linalg.norm(q - np.roll(q, 1, 0), axis=1); c = (q * w[:, None]).sum(0) / w.sum(); n = np.cross(q - c, nxt - c).sum(0); n /= np.linalg.norm(n); n = n if n[0] * k < 0 else -n; m = len(row); base = len(s.P); lines = [c + (q - c) * np.cos(t) + n * deep * np.sin(t) for t in rings]; F = []
    for r in range(len(lines)):
        a0 = np.array(row) if r == 0 else base + (r - 1) * m + np.arange(m); a1, b0 = np.roll(a0, -1), base + r * m + np.arange(m); b1 = np.roll(b0, -1); F += [np.stack([a1, a0, b0], 1), np.stack([a1, b0, b1], 1)]
    top = base + len(lines) * m; e = top - m + np.arange(m); F = np.concatenate([*F, np.stack([np.roll(e, -1), e, np.full(m, top)], 1)]); field = np.repeat(s.V[row[:1]], len(lines) * m + 1, 0); field[:, :6] = [1, 0, 0, 0, 0, 0]; field[:, 8] = 1; field[:, 9:12] = colour; field[:, -2:] = -1
    corner = np.zeros((len(F), 3, s.C.shape[2])); corner[:, :, :2] = uv; s.add(np.concatenate([*lines, [c + n * deep]]), field, F, corner); return c, n, np.arange(base, len(s.P))


def arms(s, L, J):
    """Without sleeves the sculpture still makes one skin of tunic and arm. It is cut along the armhole: the tunic stays on the trunk, and the shoulder goes on inside it as a dome, so that
    an arm that swings shows skin and not a hole."""
    if 'braco-nu' not in L.get('hints', ()): return
    u = L['height'] / 1.78; mid = L['face']['middle']; s.V[:, -2:] = -1
    for i, (side, k) in enumerate((('Left', 1), ('Right', -1))):
        A, E, H = (J[side + n] for n in ('Arm', 'ForeArm', 'Hand')); P = s.P; far = np.full(len(P), 9.0)
        for a, b in ((A, E), (E, H), (H, H + (H - E) * .8)): d = b - a; t = np.clip((P - a) @ d / (d @ d), 0, 1); far = np.minimum(far, np.linalg.norm(P - a - t[:, None] * d, axis=1))
        skin = (s.V[:, 0] > .5) & (far < .14 * u) & ((P[:, 0] - mid) * k > .09 * u) & (P[:, 1] < L['neckline'] + .02 * u); lab = corpo.pieces(s.F[skin[s.F].all(1)], len(P)); near = np.flatnonzero(skin & (np.linalg.norm(P - H, axis=1) < .06 * u)); on = skin & (lab == np.bincount(lab[near]).argmax())
        rest = corpo.pieces(s.F[~on[s.F].any(1)], len(P)); many = np.bincount(rest[~on], minlength=len(P)); on |= ~on & (many[rest] < 400) & (far < .14 * u) & ((P[:, 0] - mid) * k > .12 * u)   # crumbs of cloth on the arm
        g = malha.Net(s.F, len(P)).smooth(on * 1.0, 10) - .5; g[np.abs(g) < 1e-6] = 1e-6; arm = s.copy(); cut(arm, g); arm.tidy(); cut(s, -g); s.tidy(); lab = corpo.pieces(arm.F, len(arm.P)); arm.drop(lab[arm.F[:, 0]] != np.bincount(lab).argmax()).tidy()
        t = (arm.P - A) @ (E - A) / ((E - A) @ (E - A)); near = (t > .4) & (t < .9); lum = arm.V[:, 9:12] @ [.2126, .7152, .0722]; lo, hi = np.percentile(lum[near], [62, 88]); near &= (lum >= lo) & (lum <= hi); tone = np.median(arm.V[near, 9:12], 0); best = int(np.where(near, np.linalg.norm(arm.V[:, 9:12] - tone, axis=1), 9).argmin()); f, v = np.argwhere(arm.F == best)[0]; uv = arm.C[f, v, :2].copy(); turns = np.array([.12, .35, .65, .95, 1.25])   # one true place of its skin lends the colour, of the side in the light: the inner side and the rim are grey with shade
        row = max(loops(arm.F), key=len); size = np.ptp(arm.P[row], axis=0); c, n, _ = bowl(arm, row, k, .055 * u, turns, tone, uv); arm.V[:, -2:] = -1; arm.V[:, -2 + i] = 1
        # The trunk goes on behind the armhole: without it one looks between arm and tunic into an empty robe.
        hole = min((r for r in loops(s.F) if len(r) > 40), key=lambda r: np.linalg.norm(s.P[r].mean(0) - c)); bowl(s, hole, k, .055 * u, turns, tone, uv)
        print('BRAÇO NU', side, 'cava de', len(row), 'e', len(hole), 'pontos, tamanho', size.round(3).tolist(), 'centro', c.round(3).tolist(), 'para dentro', n.round(2).tolist(), len(arm.F), 'triângulos'); start = len(s.P); s.add(arm.P, arm.V, arm.F + start, arm.C)


def closed(s, L):
    """Freeing an end leaves holes in the tunic that the robe under it does not reach: beside the belt and in the web under the arm. They lie in one cloth, far from hem and rims."""
    u = L["height"] / 1.78
    for row in loops(s.F):
        q = np.array(row); size = np.ptp(s.P[q], axis=0)
        if 'braco-nu' in L.get('hints', ()) and s.P[q, 1].mean() > L['neckline'] - .30 * u and abs(s.P[q, 0].mean()) > .10 * u: continue   # an armhole
        if len(q) < 8 or size.max() > .16 * u or s.P[q, 1].min() < L["hem"] + .1 * u or s.P[q, 1].max() > L["neckline"] - .05 * u or (s.V[q, -2] > .5).any(): continue
        remendo.mend(s, row, (s.V[:, 2] + s.V[:, 4] > .5) & (s.V[:, -2] < .5), "túnica")


def almond(x, y, e, k, u):
    """Place inside the opening: along the eye (to the temple is +), up; edge of the two lids there."""
    a = (x - e[0]) * k - .0006 * u; v = y - e[1] - a * .035; t = np.clip(np.abs(a) / (HALF * u), 0, 1); up = UP * u * (1 - t ** 2.3) ** .9; low = LOW * u * (1 - t ** 2.0) ** .95; return a, v, up, low


def outside(x, y, e, k, u):
    """Over 0 outside the opening, about in metres."""
    a, v, up, low = almond(x, y, e, k, u); h = np.where(v > 0, v - up, -v - low); far = np.abs(a) - HALF * u; return np.where(far > 0, np.hypot(np.maximum(far, 0), np.maximum(np.abs(v) - .0002 * u, 0)), h)


def cut(s, g):
    """Cuts the surface along g = 0 and keeps where g is over 0. New vertices lie on the line."""
    F, C = s.F, s.C; neg = g < 0; k = neg[F].sum(1); mix = (k == 1) | (k == 2); made = {}; P, V = [], []; n = len(s.P); NF, NC = [F[k == 0]], [C[k == 0]]
    def mid(a, b):
        key = (min(a, b), max(a, b))
        if key not in made: t = g[a] / (g[a] - g[b]); made[key] = (n + len(P), t if a < b else 1 - t); P.append(s.P[a] + (s.P[b] - s.P[a]) * t); V.append(s.V[a] + (s.V[b] - s.V[a]) * t)
        i, t = made[key]; return i, (t if a < b else 1 - t)
    fs, cs = [], []
    for f, c in zip(F[mix].tolist(), C[mix]):
        r = next(i for i in range(3) if neg[f[i]] != neg[f[(i + 1) % 3]] and neg[f[i]] != neg[f[(i + 2) % 3]]); a, b, d = f[r], f[(r + 1) % 3], f[(r + 2) % 3]; ca, cb, cd = c[r], c[(r + 1) % 3], c[(r + 2) % 3]; p, t = mid(a, b); q, w = mid(a, d); cp, cq = ca + (cb - ca) * t, ca + (cd - ca) * w
        if neg[a]: fs += [[p, b, d], [p, d, q]]; cs += [[cp, cb, cd], [cp, cd, cq]]
        else: fs.append([a, p, q]); cs.append([ca, cp, cq])
    if P: s.P, s.V = np.concatenate([s.P, P]), np.concatenate([s.V, V]); NF.append(np.array(fs)); NC.append(np.array(cs))
    s.F, s.C = np.concatenate(NF), np.concatenate(NC); return np.array([i for i, _ in made.values()])


def eyes(s, L):
    """Lids that lie on a ball, an opening between them, and a wet edge that goes in to the ball."""
    u = L['height'] / 1.78; f = L['face']; L['balls'] = []
    for e, k in zip(f['eyes'], (1, -1)):
        def patch(P, r): return (np.hypot(P[:, 0] - e[0], (P[:, 1] - e[1]) * 1.1) < r) & (P[:, 2] > e[2] - .030 * u)
        # Small triangles around the eye first.
        P = s.P; near = patch(P, .020 * u); size = np.where(near, .0010 * u, 1.0); tri = near[s.F].any(1); other = s.F[~tri], s.C[~tri]; border = np.zeros(len(P), bool); border[other[0]] = True; size[border] = 1.0; n0 = len(P); Q, F, C, _ = malha.refine(P, s.F[tri], s.C[tri], size); new = np.arange(n0, len(Q)); grown = corpo_nearest(P, s.F[tri], Q[new], s.V); s.P, s.F, s.C, s.V = Q, np.concatenate([other[0], F]), np.concatenate([other[1], C]), np.concatenate([s.V, grown])
        # The refining stops at the border of the patch: edges that were split there and not on the other side are closed by moving nothing, so no crack opens.
        fix = tjoints(s); P = s.P; front = patch(P, .024 * u); w = step(-np.hypot(P[:, 0] - e[0], (P[:, 1] - e[1]) * 1.25), -.0215 * u, -.0135 * u) * front; zs = np.median(P[patch(P, .003 * u)][:, 2]); ball = np.array([e[0], e[1] - .0003 * u, zs - (BALL + LID) * u + .0004 * u]); d = P - ball; r = np.linalg.norm(d, axis=1); R = (BALL + LID) * u; side = np.hypot(d[:, 0], d[:, 1]); on = np.sqrt(np.maximum(R * R - np.minimum(side, R * .93) ** 2, 0)); goal = np.maximum(d[:, 2], on) * .35 + on * .65; keep = np.maximum(d[:, 2], np.where(side < R * .93, on, d[:, 2])); z = np.where(side < R * .93, goal, d[:, 2]); g = outside(P[:, 0], P[:, 1], e, k, u); tight = step(-g, -.0060 * u, -.0008 * u); z = z * tight + keep * (1 - tight); s.P = P.copy(); s.P[:, 2] = ball[2] + d[:, 2] * (1 - w) + z * w
        g = np.where(front, outside(s.P[:, 0], s.P[:, 1], e, k, u), 1.0); g[np.abs(g) < 2e-5 * u] = 2e-5 * u; cut(s, g); row = max((q for q in loops(s.F) if np.linalg.norm(s.P[q].mean(0) - [e[0], e[1], zs]) < .012 * u), key=len)
        # Wet edge.
        q = s.P[row]; d = q - ball; rim = np.stack([d[:, 0] * .955, d[:, 1] * .90, np.zeros(len(q))], 1); side = np.hypot(rim[:, 0], rim[:, 1]); rim[:, 2] = np.sqrt(np.maximum((BALL * u) ** 2 - np.minimum(side, BALL * u * .97) ** 2, 0)) - .0004 * u; m = q * .45 + (rim + ball) * .55; m[:, 2] = np.maximum(m[:, 2], (rim + ball)[:, 2] + .0002 * u); n = len(row); b = len(s.P); field = s.V[row].copy(); field[:, 8] = 2; field[:, 9:12] = field[:, 9:12] * [.95, .62, .55]; F = []
        for i in range(n): j = (i + 1) % n; a0, a1, b0, b1, c0, c1 = row[i], row[j], b + i, b + j, b + n + i, b + n + j; F += [[a1, a0, b0], [a1, b0, b1], [b1, b0, c0], [b1, c0, c1]]
        wanted = set(row); at = {v: c for f3, cs in zip(s.F.tolist(), s.C) for v, c in zip(f3, cs) if v in wanted}; cor = np.array([at[v] for v in row]); ids = np.array(F); CC = np.zeros((len(F), 3, 5)); names = np.r_[np.array(row), np.arange(b, b + 2 * n)]; look = {v: cor[i % n] for i, v in enumerate(names.tolist())}; CC = np.array([[look[v] for v in t] for t in F]); s.add(np.concatenate([m, rim + ball]), np.concatenate([field, field]), ids, CC); L['balls'].append(ball.tolist())
    s.tidy(); print('OLHOS', np.round(L['balls'], 4).tolist(), 'v', len(s.P), 't', len(s.F), 'bordas', [len(q) for q in loops(s.F)][:8])


def corpo_nearest(P, F, Q, V):
    from reduzir import Nearest
    return Nearest(P, F)(Q, V)[0] if len(Q) else np.zeros((0, V.shape[1]))


def tjoints(s):
    """Where one side of an edge was split and the other not, the other is split too."""
    for _ in range(6):
        e = np.concatenate([s.F[:, [0, 1]], s.F[:, [1, 2]], s.F[:, [2, 0]]]); k = np.sort(e, 1); one, first, back, n = np.unique(k, axis=0, return_index=True, return_inverse=True, return_counts=True); lone = np.flatnonzero(n[back.reshape(-1)] == 1)
        if len(lone) == 0: return 0
        V = np.unique(k[lone]); X = s.P[V]; todo = {}
        for i in lone:
            a, b = s.P[e[i, 0]], s.P[e[i, 1]]; d = b - a; L2 = d @ d; t = (X - a) @ d / max(L2, 1e-20); off = np.linalg.norm(X - a - t[:, None] * d, axis=1); hit = (t > .02) & (t < .98) & (off < 1e-7)
            if hit.any(): j = np.flatnonzero(hit)[np.argmin(np.abs(t[hit] - .5))]; todo.setdefault(i % len(s.F), []).append((i // len(s.F), V[j], t[j]))
        if not todo: return len(lone)
        F, C, gone = [], [], []
        for f, c in todo.items():
            r, v, t = c[0]; a, b, d = s.F[f][[r, (r + 1) % 3, (r + 2) % 3]]; ca, cb, cd = s.C[f][[r, (r + 1) % 3, (r + 2) % 3]]; cm = ca + (cb - ca) * t; F += [[a, v, d], [v, b, d]]; C += [[ca, cm, cd], [cm, cb, cd]]; gone.append(f)
        keep = np.ones(len(s.F), bool); keep[gone] = False; s.F, s.C = np.concatenate([s.F[keep], np.array(F)]), np.concatenate([s.C[keep], np.array(C)])
    return -1


if __name__ == '__main__':
    sys.stdout.reconfigure(line_buffering=True)
    import esqueleto
    a = sys.argv[sys.argv.index('--') + 1:]; path, folder, name = a[:3]; P, F, UV, N0, N, V, C, W, on_face, beard, L, maps, view = corpo.study(path, folder, name, float(a[3]) if len(a) > 3 else 1.78, [q for q in a[4].split(',') if q] if len(a) > 4 else ()); L['source'] = os.path.abspath(path); L['maps'] = {k: os.path.basename(v) for k, v in maps.items()}
    J = esqueleto.places(L, P); fields = np.concatenate([W, on_face[:, None], beard[:, None], np.zeros((len(P), 1)), V], 1)   # 0-5 materials, 6 face, 7 beard, 8 own colour, 9-11 colour
    corpo.draw(os.path.join(folder, f'{name}-marcas.png'), P, F, W, L, view, esqueleto.bones(J)); s = Skin(P, F, np.concatenate([UV, N0], 2), fields); open_robe(s, L); legs(s, L); apart(s, L, J); arms(s, L, J); manto.free_ends(s, L); closed(s, L); far = s.copy(); eyes(s, L)
    for kind, q in (('perto', s), ('longe', far)): np.savez(os.path.join(folder, f'{name}-preparado-{kind}.npz'), P=q.P, F=q.F, UV=q.C[:, :, :2], N=q.C[:, :, 2:], W=np.maximum(q.V[:, :6], 0), face=q.V[:, 6], beard=q.V[:, 7], own=q.V[:, 8], tint=q.V[:, 9:12], arm=q.V[:, 12:14], end=np.round(q.V[:, 14]).astype(int), dim=q.V[:, 15])
    L['joints'] = {k: v.tolist() for k, v in J.items()}; json.dump(corpo.plain(L), open(os.path.join(folder, f'{name}-marcas.json'), 'w'), indent=0); print('PREPARADO', name, len(s.P), 'v', len(s.F), 't')
