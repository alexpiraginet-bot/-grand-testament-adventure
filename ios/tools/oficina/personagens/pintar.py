"""The three maps of the new figure from what was baked: colour without painted light, relief of thread, strand and skin, and how open and how rough each place is.
`blender -b --factory-startup -t 10 -P pintar.py -- FIGURE FOLDER [size of the bake]`"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
import elenco, figura, malha, rosto
from malha import step

LUM = np.array([.3, .6, .1], np.float32)


class Sheet:
    """Fields that live only on the used texels, and their neighbours in the picture."""
    def __init__(self, used, which, size):
        self.u, self.t, self.n = used.astype(np.int64), which, size; self.at = np.full(size * size + 1, -1, np.int32); self.at[self.u] = np.arange(len(used), dtype=np.int32); self.row, self.col = self.u // size, self.u % size
    def near(self, dx, dy, charts):
        """The texel that far away, or itself where the piece ends."""
        c, r = self.col + dx, self.row + dy; ok = (c >= 0) & (c < self.n) & (r >= 0) & (r < self.n); j = np.where(ok, self.at[np.where(ok, r * self.n + c, -1)], -1); me = np.arange(len(self.u)); j = np.where(j < 0, me, j); return np.where(charts[j] == charts, j, me)
    def full(self, v): v = v if v.ndim == 2 else v[:, None]; a = np.zeros((self.n * self.n, v.shape[1]), np.float32); a[self.u] = v; return a.reshape(self.n, self.n, -1)
    def blur(self, v, r):
        """Mean over a square of radius r, over the used texels."""
        a = np.concatenate([self.full(v), self.full(np.ones(len(self.u), np.float32))], 2)
        for ax in (0, 1): p = np.concatenate([np.zeros_like(np.take(a, [0], ax)), np.cumsum(np.pad(a, [(r, r) if k == ax else (0, 0) for k in range(3)]), ax, dtype=np.float64).astype(np.float64)], ax); n = a.shape[ax]; a = ((np.take(p, np.arange(2 * r + 1, n + 2 * r + 1), ax) - np.take(p, np.arange(n), ax))).astype(np.float32)
        a = a.reshape(-1, a.shape[2])[self.u]; out = a[:, :-1] / np.maximum(a[:, -1:], 1e-6); return out if v.ndim == 2 else out[:, 0]


def lattice(x, y, seed):
    """Smooth random numbers, -1…1, one on each whole place."""
    def h(i, j): q = np.sin(i * 127.1 + j * 311.7 + seed * 74.7) * 43758.5453; return (q - np.floor(q)) * 2 - 1
    i, j = np.floor(x), np.floor(y); f, g = x - i, y - j; f, g = f * f * (3 - 2 * f), g * g * (3 - 2 * g); return (h(i, j) * (1 - f) + h(i + 1, j) * f) * (1 - g) + (h(i, j + 1) * (1 - f) + h(i + 1, j + 1) * f) * g


def strands(s, dirs, charts, where, noise, reach):
    """Each strand has one value along its way: the noise is averaged forwards and backwards along `dirs` (texels right, down)."""
    pick = np.flatnonzero(where); out = noise[pick].copy(); n = np.ones(len(pick), np.float32)
    for sign in (1, -1):
        x, y = s.col[pick] + .5, s.row[pick] + .5; d = dirs[pick] * sign; me = pick.copy(); live = np.ones(len(pick), bool)
        for k in range(reach):
            x, y = x + d[:, 0], y + d[:, 1]; c, r = np.floor(x).astype(np.int64), np.floor(y).astype(np.int64); ok = live & (c >= 0) & (c < s.n) & (r >= 0) & (r < s.n); j = np.where(ok, s.at[np.where(ok, r * s.n + c, -1)], -1); live = (j >= 0) & (charts[np.maximum(j, 0)] == charts[pick]); j = np.where(live, j, me); w = live * (1 - k / reach); out += noise[j] * w; n += w; q = dirs[j]; q = q * np.where((q * d).sum(1, keepdims=True) < 0, -1, 1); d = np.where(live[:, None], q, d); me = j
    v = np.zeros(len(noise), np.float32); v[pick] = out / n; k = v[pick]; v[pick] = (k - k.mean()) / (k.std() + 1e-9); return v


def spread(a, mask):
    """Fills what is empty from what lies next to it, so that the small versions of the picture stay clean."""
    levels = [(a * mask[..., None], mask.astype(np.float32))]
    while levels[-1][0].shape[0] > 1: c, w = levels[-1]; h = c.shape[0] // 2; c, w = c.reshape(h, 2, h, 2, -1).sum((1, 3)), w.reshape(h, 2, h, 2).sum((1, 3)); q = np.maximum(w, 1e-9)[..., None]; levels.append((c / q * np.minimum(w, 1)[..., None], np.minimum(w, 1)))
    c = levels[-1][0]
    for a2, w in levels[-2::-1]: big = c.repeat(2, 0).repeat(2, 1); c = a2 + big * (1 - w[..., None])
    return c


def fit(L, X, w):
    """How much of the logarithm of the colour follows each column of X."""
    X1 = np.concatenate([X, np.ones((len(X), 1))], 1) * np.sqrt(w)[:, None]; return np.linalg.lstsq(X1.T @ X1 + np.eye(X1.shape[1]) * 1e-6 * w.sum(), X1.T @ (L * np.sqrt(w)), rcond=None)[0][:-1]


def paint(e, folder, who, size):
    g = np.load(os.path.join(folder, f'{who}-perto.npz')); A = {k: np.load(os.path.join(folder, f'{who}-assado-{k}.npy')) for k in ('used', 'which', 'base', 'colour', 'slope', 'w1', 'w2', 'more', 'flow', 'tunic', 'mantle', 'place', 'open')}
    s = Sheet(A['used'], A['which'], size); t = s.t; charts = g['chart'][t].astype(np.int32); P, F, UV = g['P'], g['F'], g['UV']; rng = np.random.default_rng(7)
    base, slope = figura.unit(A['base'] * 2 - 1).astype(np.float32), figura.unit(A['slope'] * 2 - 1).astype(np.float32); blank = np.abs(A['slope']).sum(1) < 1e-5; slope[blank] = base[blank]; W = np.concatenate([A['w1'], A['w2']], 1); W = np.maximum(W, 0); W[W.sum(1) < .05] = [0, 0, 1, 0, 0, 0]; place, face, beard = A['place'], A['more'][:, 0], A['more'][:, 1]; X, Y, Z = place.T
    # Texels lost in a fold take what their neighbours have.
    lost = np.abs(A['colour']).sum(1) < 1e-5
    if lost.any():
        for k in ('colour', 'tunic', 'mantle', 'open'): A[k][lost] = s.blur(np.where(lost[:, None], 0, A[k]), 4)[lost]
    W = W ** 2.2; W /= W.sum(1, keepdims=True); cloth = W[:, 2:4].sum(1); sharp = step(W[:, 3] / np.maximum(cloth, 1e-4), .42, .58)   # a clean edge between the two cloths
    skin, hair, rope, leather = W[:, 0], W[:, 1], W[:, 4], W[:, 5]; tunic, mantle = cloth * (1 - sharp), cloth * sharp
    # The frame of each triangle in the picture: how far and which way one texel goes.
    q = P[F]; du = UV[:, 1] - UV[:, 0], UV[:, 2] - UV[:, 0]; det = du[0][:, 0] * du[1][:, 1] - du[0][:, 1] * du[1][:, 0]; det = np.where(np.abs(det) < 1e-14, 1e-14, det); e1, e2 = q[:, 1] - q[:, 0], q[:, 2] - q[:, 0]; T = (e1 * du[1][:, 1:] - e2 * du[0][:, 1:]) / det[:, None]; B = (e2 * du[0][:, :1] - e1 * du[1][:, :1]) / det[:, None]; mm = (np.linalg.norm(T, axis=1) + np.linalg.norm(B, axis=1)) / 2 / size; mm = np.clip(mm, 1e-5, .01)[t].astype(np.float32)
    n = base; Tt = figura.unit(T[t] - n * (T[t] * n).sum(1, keepdims=True)).astype(np.float32); Bt = B[t] - n * (B[t] * n).sum(1, keepdims=True); Bt = figura.unit(Bt - Tt * (Bt * Tt).sum(1, keepdims=True)).astype(np.float32)
    # -- light that was painted into the old picture
    opened = s.blur(A['open'], 3); a1, a2, a3 = np.clip(opened, .03, 1).T; X5 = np.stack([np.log(a1), np.log(a2), np.log(a3), slope[:, 1], np.maximum(-slope[:, 1], 0)], 1).astype(np.float32); colour = np.clip(A['colour'], 1e-4, 1).astype(np.float32); keep = rng.random(len(t)) < .06
    def lit(c, w, most=.55, share=.85):
        L = np.log(c @ LUM + 1e-5); k = fit(L[keep], X5[keep], w[keep] + 1e-6); k[:3] = np.clip(k[:3], 0, 1.2); d = X5 @ k; free = w[keep] * (a2[keep] > .8) * (a3[keep] > .55) + 1e-6; d -= (d[keep] * free).sum() / free.sum(); return c * np.exp(-np.clip(d, -most, most) * share)[:, None]
    tone = {2: lit(np.clip(A['tunic'], 1e-4, 1), W[:, 2] ** 2, share=.45), 3: lit(np.clip(A['mantle'], 1e-4, 1), W[:, 3] ** 2, share=.45)}
    for k, soft in ((2, .92), (3, .85)):   # the wool keeps its own spots and most of its folds: without them it looks like plastic
        w = W[:, k] ** 2 + 1e-9; mean = np.exp((np.log(tone[k][keep]) * w[keep, None]).sum(0) / w[keep].sum()); tone[k] = np.exp(np.log(tone[k]) * soft + np.log(mean) * (1 - soft)).astype(np.float32)
    # That tone has one value on each point of the sculpture. Seams, spots and stitches are finer: they come from the old picture itself, where it is cloth without doubt.
    fine = np.log(np.maximum(colour @ LUM, .004)); sure = step(W[:, 2] + W[:, 3], .90, .995) * (hair < .02); body = s.blur(np.stack([fine * sure, sure], 1), max(2, 36 * size // 4096)); fine = np.clip(fine - body[:, 0] / np.maximum(body[:, 1], .05), -.42, .42) * sure
    for k in (2, 3): tone[k] = tone[k] * np.exp(fine * .80)[:, None]
    # A beard goes on under the chin, where the sculpture has no face any more: there it is told by how dark the old picture is.
    if e.traits: bright = colour @ LUM; bare0 = (skin > .8) & (beard < .05); dusk = step(-np.log(np.maximum(bright, 1e-4) / np.median(bright[bare0])), .75, 1.35) * (skin > .3) * step(Y, e.traits['chin'] - .085, e.traits['chin'] - .06) * step(-Y, -e.traits['nostril'], -e.traits['mouth'][0]) * step(-np.abs(X - e.traits['middle']), -.095, -.080); beard = np.maximum(beard, s.blur(dusk, max(2, 10 * size // 4096)))
    tone[2] = np.clip(tone[2] * np.asarray(e.cloth, np.float32), 0, 1); flesh = lit(np.clip(colour * np.asarray(e.skin, np.float32), 1e-4, 1), skin * (1 - beard)); locks = colour.copy(); w = hair * (hair > .8); mean = np.exp((np.log(locks[keep]) * w[keep, None]).sum(0) / w[keep].sum()); locks = np.exp(np.log(locks) * .55 + np.log(mean) * .45); rest = lit(colour, rope + leather + 1e-4, .3)
    h = np.zeros(len(t), np.float32)   # relief in metres
    # -- woven wool: threads down and across, thick and thin as they were spun. The threads follow each piece of the picture, turned so that the warp hangs.
    down = np.stack([-T[t][:, 1], -B[t][:, 1]], 1); count = np.bincount(charts); d = np.stack([np.bincount(charts, down[:, k]) for k in (0, 1)], 1) / np.maximum(count, 1)[:, None]; d = figura.unit(d)[charts]; x = s.col * mm; y = -s.row * mm; a, b = (x * d[:, 1] - y * d[:, 0]) * 1000, (x * d[:, 0] + y * d[:, 1]) * 1000   # mm across, mm along
    fine = min(1.0, 4096 / size); ta, tb = 1.9 * fine, 2.1 * fine
    warp = lattice(a / ta * 1.0 + lattice(b / 40, a / 90, 3) * .5, b / 34, 1); weft = lattice(b / tb + lattice(a / 38, b / 80, 4) * .5, a / 30, 2); over = np.sin(np.pi * a / ta) * np.sin(np.pi * b / tb); slub = np.maximum(lattice(b / tb / 1.3, a / 55, 5) - .45, 0) + np.maximum(lattice(a / ta / 1.3, b / 60, 6) - .55, 0)
    weave = warp * .45 + weft * .45 + over * .30 + slub * .8; h += (tunic * .000170 + mantle * .000190) * weave.astype(np.float32); wool = 1 + (tunic * .075 + mantle * .095) * (warp * .5 + weft * .5 + slub * .5) + (tunic + mantle) * .035 * lattice(a / 14, b / 60, 8)
    # -- strands
    D = A['flow'] * 2 - 1; D = figura.unit(D - n * (D * n).sum(1, keepdims=True)); G11, G12, G22 = (T * T).sum(1)[t], (T * B).sum(1)[t], (B * B).sum(1)[t]; p1, p2 = (D * T[t]).sum(1), (D * B[t]).sum(1); dd = G11 * G22 - G12 * G12 + 1e-20; way = np.stack([(p1 * G22 - p2 * G12) / dd, -(p2 * G11 - p1 * G12) / dd], 1); way = figura.unit(way).astype(np.float32)
    furry = (hair > .12) | (beard > .06); noise = rng.standard_normal(len(t)).astype(np.float32); fine1 = strands(s, way, charts, furry, noise, 26); n2 = s.blur(rng.standard_normal(len(t)).astype(np.float32), 1); fine2 = strands(s, way, charts, furry, n2, 60); fine2 = np.clip(fine2, -2.5, 2.5); fine1 = np.clip(fine1, -2.5, 2.5)
    fur = np.clip(hair + 0, 0, 1); h += fur * (fine1 * .000035 + fine2 * .000085); tint = np.exp(fur * (fine1 * .10 + fine2 * .17)); locks = locks * tint[:, None] * np.exp(np.outer(np.maximum(fine2 - .6, 0) * fur, [.16, .12, .08]))
    # -- beard and brows: single hairs over the skin
    edge = s.blur(beard, max(2, 14 * size // 4096)); bush = step(edge, .18, .92) * (1 - fur) * (1 - .30 * step(Y, e.eyes[1] - .006, e.eyes[1] + .004)); hairs = fine1 * .6 + fine2 * .5; over_skin = np.clip(bush * 1.15 + (hairs - .35) * bush * (1 - bush) * 3.2, 0, 1); dark = np.exp((np.log(locks[keep]) * w[keep, None]).sum(0) / w[keep].sum()) * .95; black = dark[None] * np.exp(hairs * .24)[:, None]; grown = flesh * (1 - over_skin[:, None] * .76) + black * over_skin[:, None] * .76; h += bush * (hairs * .00006) * (1 - fur)
    # -- skin: pores, faint veins of colour
    s1 = np.stack([lattice(X * 2600, Y * 2600 + Z * 1700, 11), lattice(X * 900 + Z * 700, Y * 900, 12), lattice(X * 90, Y * 90 + Z * 90, 13)], 1).astype(np.float32); bare = skin * (1 - over_skin * .8); h += bare * (-np.maximum(s1[:, 0] - .25, 0) * .000040 + s1[:, 1] * .000012); grown = grown * np.exp(bare * (s1[:, 1] * .018 + s1[:, 2] * .035))[:, None]
    rough_skin = .62 + .05 * s1[:, 1]; k = e.traits
    if k: grown, h, rough_skin = features(e, k, X, Y, Z, n, face, grown, h, rough_skin, dark)
    # -- together
    out = grown * skin[:, None] + locks * hair[:, None] + tone[2] * tunic[:, None] * wool[:, None] + tone[3] * mantle[:, None] * wool[:, None] + rest * (rope + leather)[:, None]
    border = s.blur(sharp, 3) * (1 - sharp) * 4 * cloth; border = np.clip(border, 0, 1); h += cloth * s.blur(sharp, 2) * .0011   # the mantle lies on the tunic
    if rope.max() > .5: L = np.log(rest @ LUM + 1e-4); L = L - s.blur(L, 9); h += (rope * .0005 + leather * .00018) * np.clip(L, -.6, .6)
    ao = np.clip(a1 ** .7 * a2 ** .55 * a3 ** .30, .12, 1) * (1 - border * .35) * np.exp(np.minimum(fine2, 0) * .10 * fur); out *= (1 - border * .22)[:, None]
    rough = np.clip(skin * rough_skin + skin * over_skin * .14 + hair * (.70 - .05 * fine2) + tunic * (.88 + .03 * warp) + mantle * (.90 + .03 * weft) + rope * .86 + leather * .62, .06, 1)
    # Slope in the frame of the picture: the sculpture under the relief.
    dx = (h[s.near(1, 0, charts)] - h[s.near(-1, 0, charts)]) / 2 / mm; dy = (h[s.near(0, -1, charts)] - h[s.near(0, 1, charts)]) / 2 / mm; big = np.stack([(slope * Tt).sum(1), (slope * Bt).sum(1), (slope * n).sum(1)], 1); big[:, 2] = np.maximum(big[:, 2], .18); flat = figura.unit(big); normal = figura.unit(np.stack([flat[:, 0] / flat[:, 2] - np.clip(dx, -1.4, 1.4), flat[:, 1] / flat[:, 2] - np.clip(dy, -1.4, 1.4), np.ones(len(t))], 1))
    orm = np.stack([ao, rough, np.zeros(len(t))], 1); mask = np.zeros(size * size, bool); mask[s.u] = True; mask = mask.reshape(size, size)
    print('CORES', {q: (malha.to_srgb((out[keep] * v[keep, None]).sum(0) / max(v[keep].sum(), 1e-6)) * 255).astype(int).tolist() for q, v in dict(pele=skin * (1 - over_skin), cabelo=hair, tunica=tunic, manto=mantle, corda=rope, couro=leather).items()}); return [spread(s.full(v.astype(np.float32)), mask) for v in (np.clip(out, 0, 1), normal, orm)]


def features(e, k, X, Y, Z, n, face, c, h, rough, dark):
    """Eyes, lids, lips and the holes of the nose, painted where rosto.py cut them."""
    on = (face > .3) & (n[:, 2] * e.front > .05) & (Z * e.front > e.eyes[2] - .06); i = np.flatnonzero(on & (np.abs(Y - k['nostril']) < .08) & (np.abs(X - k['middle']) < .06)); x, y = X[i].astype(float), Y[i].astype(float); a = np.abs(x - k['middle']); col = c[i].astype(float); u, v, inside, above, below, row = rosto.eye(x, y, k); half, tall = k['eye'][2:]
    skin = np.median(col[(np.hypot(a - .025, y - k['nostril'] - .012) < .008)], 0); mix = lambda col, new, w: col * (1 - w[:, None]) + np.asarray(new) * w[:, None]
    # The old eye goes away first: skin of the cheek, a little darker, under the new one.
    r = np.hypot(u / (half * 1.28), (v + .0004) / (tall * 1.75)); col = mix(col, skin * [.80, .72, .68], step(r, 1.12, .82) * .92)
    col = mix(col, skin * [.62, .50, .45], rosto.bell(above - .0041, .0010) * step(np.abs(u), half * 1.15, half * .7) * .5); col = mix(col, skin * [.84, .70, .64], rosto.bell(below - .0045, .0016) * step(np.abs(u), half * 1.1, half * .4) * .35)
    # Ball, iris, pupil. The upper lid covers a part of the iris; he looks straight ahead.
    gaze = np.hypot(u + .0004, v - .0008); iris, pupil, edge = .0057, .0021, .00022; open_ = step(inside, -.00012, .00022); white = np.array([.50, .45, .40]) * (1 - .30 * np.clip(np.abs(u) / half, 0, 1)[:, None] ** 2); ang = np.arctan2(v, u); fibre = lattice(ang * 14, gaze * 900, 21) * .5 + lattice(ang * 34, gaze * 500, 22) * .4; br = np.asarray(k['iris'])[None] * (1 + fibre[:, None] * .55) * (1.35 - .55 * step(gaze, iris * .45, iris))[:, None] * .9
    ball = white * (1 - step(gaze, iris + edge * 1.6, iris - edge)[:, None]) + br * step(gaze, iris + edge * 1.6, iris - edge)[:, None]; ball = ball * (1 - .72 * rosto.bell(gaze - iris * .97, .00045))[:, None]; ball = mix(ball, [.004, .003, .003], step(gaze, pupil + edge, pupil - edge)); ball = ball * (1 - .62 * step(-above, .0026, 0))[:, None] * (1 - .22 * step(-below, .0012, 0))[:, None]; pink = step(np.hypot(u + half * .97, v + .0002), .0024, .0010); ball = mix(ball, [.34, .12, .09], pink * .8); col = mix(col, ball, open_)
    # Lashes and the wet edge of the lid.
    comb = .75 + .35 * np.sin(u * 7200 + lattice(u * 1500, v * 0, 23) * 2); reach = step(np.abs(u), half * 1.10, half * .9); col = mix(col, dark * .30, rosto.bell(above - .00035, .00062) * reach * np.clip(comb, 0, 1) * .95); col = mix(col, dark * .55, rosto.bell(below - .0004, .0005) * reach * np.clip(comb, 0, 1) * .45)
    # Holes of the nose, line of the mouth, lips.
    ny, w = k['nostril'], k['wing']; col = mix(col, [.018, .007, .005], rosto.bell(np.hypot((a - w * .42) / 1.35, (y - ny + .0002) / .62), .0019) * .92); col = mix(col, skin * [.70, .56, .50], rosto.bell(np.hypot((a - w * .8), (y - ny - .0045) / 1.15) - .0064, .0009) * step(a, w * .8, w * 1.05) * step(y - ny, -.004, .003) * .55)
    my, mw = k['mouth']; t = np.clip(a / mw, 0, 1); live = (1 - t ** 2.4) * (a < mw); line = my - .0009 * t * t + .0007 * rosto.bell(a, .004) - .0005 * rosto.bell(a - .006, .003); d = y - line; up = step(d, .0066 - .0040 * t ** 2 - .0012 * rosto.bell(a, .0016), .0040 - .0030 * t ** 2) * (d > 0); low = step(-d, .0098 - .0062 * t ** 2, .0068 - .0052 * t ** 2) * (d <= 0); lip = np.clip(up + low, 0, 1) * step(a / mw, 1.0, .82); red = skin * [.90, .55, .50]
    col = mix(col, red * (1 + .10 * lattice(x * 1500, y * 160, 24))[:, None] * np.where(d > 0, .80, 1.0)[:, None], lip * .72); col = mix(col, [.030, .011, .009], rosto.bell(d, .00055) * step(a / mw, 1.02, .8) * .88)
    c = c.copy(); c[i] = col; h = h.copy(); rough = rough.copy(); hh = h[i]; hh = hh * (1 - open_) + open_ * (.00022 * np.sqrt(np.maximum(1 - (gaze / .0066) ** 2, 0))); hh = hh + lip * .00005 * lattice(x * 1500, y * 160, 25) - .0003 * rosto.bell(d, .0005) * step(a / mw, 1.02, .8); h[i] = hh; rg = rough[i]; rg = rg * (1 - lip * .22); rg = rg * (1 - open_) + .10 * open_; rg = rg - .06 * rosto.bell(a, .012) * step(y, k['nostril'], k['nostril'] + .01) * (1 - open_); rough[i] = rg; return c, h.astype(np.float32), rough.astype(np.float32)


def halve(a): n = a.shape[0] // 2; return a.reshape(n, 2, n, 2, -1).mean((1, 3))


def save(path, a, quality=92):
    import bpy
    i = bpy.data.images.new('map', a.shape[1], a.shape[0]); i.colorspace_settings.name = 'Non-Color'; b = np.ones((a.shape[0], a.shape[1], 4), np.float32); b[..., :3] = np.clip(a[::-1], 0, 1); i.pixels.foreach_set(b.reshape(-1)); i.filepath_raw = path; i.file_format = 'WEBP'; i.save(quality=quality); bpy.data.images.remove(i)


if __name__ == '__main__':
    a = sys.argv[sys.argv.index('--') + 1:]; who, folder = a[:2]; size = int(a[2]) if len(a) > 2 else 4096; e = elenco.CAST[who]; colour, normal, orm = paint(e, folder, who, size); n = size
    while n >= 1024:
        for k, v, q in (('colour', malha.to_srgb(colour), 93), ('normal', figura.unit(normal) * .5 + .5, 95), ('orm', orm, 90)): save(os.path.join(folder, f'{who}-{n}-{k}.webp'), v.astype(np.float32), q)
        # A smaller picture keeps the roughness that the lost relief had.
        l = np.linalg.norm(halve(figura.unit(normal)), axis=2); colour, normal, orm = halve(colour), halve(figura.unit(normal)), halve(orm); orm[..., 1] = np.clip(np.sqrt(orm[..., 1] ** 2 + np.clip(1 - l, 0, .2) * .8), 0, 1); n //= 2
    print('MAPAS', [(f, os.path.getsize(os.path.join(folder, f)) // 1024) for f in sorted(os.listdir(folder)) if f.startswith(who + '-') and f.endswith('.webp')])
