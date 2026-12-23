"""Firewood, sheaf, dove cage, oars, olive press, goat-hair tent, and the carved posts of the boats."""
import os, sys; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from base import *


def shaded(m, name, material, angle=60, reach=.35, dark=.3, both=False, ground=0.0, rays=56):
    """Normals and shade of a finished piece."""
    m.done(); N = np.where(np.isnan(m.N), normals(m.P, m.F, angle), m.N); s = [(m.P, m.F)]; o = occlusion(m.P, N, s, reach, rays, False, ground)
    if both: o = np.maximum(o, occlusion(m.P, -N, s, reach, rays, False, ground))
    return dressed(name, material, m.P, m.UV, m.F, m.C * (dark + (1 - dark) * o), N)


def sweep(m, path, rx, ry, n, sides=8, grain=.85, turn=None, caps=(True, True), up=(0, 0, 1), box=0.0, shade=None):
    """A bar of changing section: `rx` along `up`, `ry` across. `box` squares the section."""
    k = np.linspace(0, 1, n + 1); Q = np.array([path(t) for t in k], float); T = np.gradient(Q, axis=0); T /= np.linalg.norm(T, axis=1)[:, None] + 1e-12; d, P, UV, C = 0, [], [], []; U0 = np.array(up, float)
    for j in range(n + 1):
        W = np.cross(T[j], U0); W /= np.linalg.norm(W) + 1e-12; U = np.cross(W, T[j]); d += np.linalg.norm(Q[j] - Q[max(0, j - 1)]); w = 0
        for i in range(sides + 1):
            a = (i + .5) * TAU / sides; c, s = math.cos(a), math.sin(a); q = max(abs(c), abs(s)); f = mix(1, 1 / q, box); P.append(Q[j] + rx(k[j]) * c * f * U + ry(k[j]) * s * f * W); UV.append([i * TAU * max(rx(.3), ry(.3)) / sides, d * grain]); C.append([1.0 if shade is None else shade(k[j], a)])
    m.add(P, quads(sides, n), UV, C)
    for j, s in ((0, -1), (n, 1)):
        if caps[0 if s < 0 else 1]: ring = np.array(P[j * (sides + 1):j * (sides + 1) + sides]); m.add(ring, [[0, i, i + 1][::-s] for i in range(1, sides - 1)], np.array(UV[:sides]) * [1, 0] + [0, .02], np.full((sides, 1), 1.1))
    return m


def firewood():
    r, m, y, row = np.random.default_rng(14), Mesh(), 0, 0; logs = []
    # Rounds settle in the hollows of the row below.
    tops = lambda x, q: max([0] + [h + math.sqrt(max(0, (R + q) ** 2 - (x - X) ** 2)) - q for X, h, R in logs if abs(x - X) < R + q])
    for _ in range(900):
        if len(logs) >= 45: break
        q, x = .058 + .022 * r.random(), (r.random() - .5) * 1.3; h, x = min((tops(e, q), e) for e in np.clip(x + np.linspace(-.2, .2, 41), -.62, .62)); bed = sum(1 for X, H, R in logs if abs(H + math.copysign(0, H) - h - q) < .16 and abs(x - X) < R + q + .02 and H < h + q)
        if h > .78 - .7 * max(0, abs(x) - .4) or (h > .02 and bed < 2 and abs(x) < .6): continue
        logs.append((x, h + q, q))
    for x, h, R in logs:
        sides = 6; half = r.random() < .4; spin = r.random() * TAU; a = np.arange(sides) / sides * TAU + spin; q = R * (1 + .16 * (r.random(sides) - .5)); q = np.where(half & (np.cos(a - spin) > .4), q * .45, q)
        z0, z1 = -.24 + .05 * r.random(), .21 + .06 * r.random(); lean = (r.random() - .5) * .03; ring = lambda z, k, dx=0: np.stack([x + dx + q * k * np.cos(a), h + q * k * np.sin(a), np.full(sides, z)], 1)
        f, b = ring(z1, 1), ring(z0, 1, lean); f7, b7 = np.vstack([f, f[:1]]), np.vstack([b, b[:1]]); u = np.arange(7) * R; bark = r.random(); m.tone('wood', (0x6b5640, 0x7d6a55, 0x594636)[int(bark * 3)], .8 + .5 * r.random())
        m.add(np.vstack([b7, f7]), quads(6, 1), np.concatenate([np.stack([u, u * 0 + bark], 1), np.stack([u, u * 0 + bark + .4], 1)]))
        m.tone('wood', 0xc7a06a if half else 0xb48a58, .85 + .4 * r.random()); m.add(f, [[0, i, i + 1] for i in range(1, sides - 1)], np.stack([np.cos(a) * .035 + bark, np.sin(a) * .035 + .3], 1), .8 + .3 * r.random((sides, 1)), np.tile([0, 0, 1.0], (sides, 1)))
    return shaded(m, 'Feira / lenha', 'wood', 50, .25, .22)


def sheaf():
    r, m, n = np.random.default_rng(6), Mesh(), Noise(6); h = np.array([0, .12, .3, .46, .5, .56, .68]); R = np.array([.2, .165, .12, .092, .086, .096, .14]); rim = lambda a: 1 + .1 * np.cos(a * 9 + 3) + .08 * np.sin(a * 5 + 1)
    def body(u, v): q, a = np.interp(v * 6, range(7), h), u * TAU; e = np.interp(v * 6, range(7), R) * (1 + .1 * np.cos(a * 9 + 3 * v) + .08 * np.sin(a * 5 + 1)); return e * np.cos(a), q, -e * np.sin(a)
    m.tone('wicker', 0xc99a4e, 1.0); m.patch(16, 6, body, 1.5, 1.2, 0, lambda u, v: .78 + .3 * np.cos(u * TAU * 9 + 3 * v)); a = np.linspace(0, TAU, 13)[:-1]
    m.add(np.vstack([[0, .76, 0], np.stack([.13 * np.cos(a), a * 0 + .67, .13 * np.sin(a)], 1)]), [[0, 1 + (i + 1) % 12, 1 + i] for i in range(12)], np.vstack([[.5, .5], np.stack([.5 + .1 * np.cos(a), .5 + .1 * np.sin(a)], 1)]), np.full((13, 1), .55))
    m.tone('wicker', 0x8a6a3c); m.pipe(lambda t: [.1 * math.cos(t * TAU * 1.5), .485 + .02 * t, .1 * math.sin(t * TAU * 1.5)], 13, .014, .014, 3)
    for i in range(58):
        # Straws leave from all over the top and from outside of its rim, and bow under the ears.
        a, q = i * 2.399963, math.sqrt((i + .5) / 58); out = np.array([math.cos(a), 0, math.sin(a)]); base = out * .155 * q + [0, .7 - .16 * q ** 4, 0]; side = np.array([-math.sin(a), 0, math.cos(a)]) + out * .8 * (r.random() - .5); side /= np.linalg.norm(side)
        neck = base + out * (.02 + .085 * q) + [0, .2 + .09 * r.random() - .03 * q, 0]; tip = neck + out * (.03 + .08 * q * r.random()) + [0, .15 - .11 * q * r.random(), 0]; mid = neck * .55 + tip * .45 + [0, .012, 0]; w = .015 + .006 * r.random()
        m.tone('wicker', 0xc7a35c, .75 + .5 * r.random()); m.add([base - side * .008, base + side * .008, neck], [[0, 1, 2]], [[0, 0], [.03, 0], [.015, .3]])
        m.tone('wicker', 0xdcb566 if r.random() < .7 else 0xc39348, .8 + .45 * r.random()); m.add([neck, mid - side * w, mid + side * w, tip], [[0, 1, 2], [1, 3, 2]], [[.5, 0], [.46, .06], [.54, .06], [.5, .12]], [[.7], [1.05], [1.05], [1.25]])
    return shaded(m, 'Feira / feixe', 'wicker', 80, .2, .35, True)


def cage():
    m, r = Mesh(), np.random.default_rng(3); bar = [(.235, .02), (.25, .16), (.24, .3), (.17, .42), (.03, .475)]; s = np.linspace(0, 1, 5); at = lambda t: (np.interp(t, s, [q for q, _ in bar]), np.interp(t, s, [y for _, y in bar])); m.tone('wicker', 0xb58a52)
    for i in range(16):
        a = i / 16 * TAU + .02 * r.random(); m.tone('wicker', 0xb58a52, .8 + .4 * r.random()); m.pipe(lambda t: [at(t)[0] * math.cos(a), at(t)[1], at(t)[0] * math.sin(a)], 4, .0065, .005, 3)
    for y, R, w in ((.03, .246, .015), (.165, .258, .009), (.3, .247, .009), (.4, .192, .008)): m.tone('wicker', 0x9a7142); m.pipe(lambda t: [R * math.cos(t * TAU), y, R * math.sin(t * TAU)], 18, w, w, 3)
    m.tone('wicker', 0x9a7142); m.pipe(lambda t: [.045 * math.cos(math.pi * t), .468 + .06 * math.sin(math.pi * t), 0], 6, .007, .007, 4)
    a = np.linspace(0, TAU, 17)[:-1]; m.tone('wicker', 0xa67f4c, .8); m.add(np.vstack([[0, .028, 0], np.stack([.24 * np.cos(a), a * 0 + .024, .24 * np.sin(a)], 1)]), [[0, 1 + (i + 1) % 16, 1 + i] for i in range(16)], np.vstack([[0, 0], np.stack([.5 * np.cos(a), .5 * np.sin(a)], 1)]))
    return shaded(m, 'Feira / gaiola', 'wicker', 80, .15, .4)


def oars():
    m, r = Mesh(), np.random.default_rng(8)
    for x0, x1, top, blade, tint in ((-.2, .1, 2.75, True, 0xa98659), (.24, -.12, 2.62, True, 0x93714a), (.02, .22, 3.15, False, 0x7f6446)):
        a, b = np.array([x0, .0, .0 + .05 * r.random()]), np.array([x1, top, -.56 * top / 2.75]); path = lambda t: a + (b - a) * t + np.array([0, 0, .025 * math.sin(math.pi * t)]); m.tone('wood', tint, 1.0)
        # The blade is at the top; the handle stands on the ground.
        if blade: sweep(m, path, lambda t: np.interp(t, [0, .06, .1, .66, .76, .84, .98, 1], [.017, .017, .027, .03, .072, .098, .092, .066]), lambda t: np.interp(t, [0, .1, .66, .78, 1], [.018, .027, .029, .016, .009]), 13, 8, up=(1, 0, 0), shade=lambda t, q: 1.12 if t > .7 else .95)
        else: sweep(m, path, lambda t: .03 - .012 * t, lambda t: .03 - .012 * t, 7, 7, up=(1, 0, 0))
    m.tone('wood', 0xc2a26e); mid = np.array([.03, 2.02, -.4]); m.pipe(lambda t: mid + [.115 * math.cos(t * TAU * 2), .03 * (t - .5), .062 * math.sin(t * TAU * 2)], 18, .008, .008, 3)
    return shaded(m, 'Feira / remos', 'wood', 50, .2, .5)


def press():
    """Basin with a raised heart, the wheel that rolls in it on a beam, and the paste of olives."""
    m, n = Mesh(), Noise(31); prof = [(.68, -.12), (.735, .08), (.76, .3), (.75, .47), (.71, .5), (.655, .5), (.62, .465), (.6, .34), (.5, .3), (.24, .3), (.2, .36), (.17, .47), (.0, .49)]; s = len(prof) - 1; R, H = np.array(prof).T
    def basin(u, v):
        a, i = u * TAU, np.round(v * s).astype(int); q, h = R[i], H[i]; p = np.stack([np.cos(a) * q, h, np.sin(a) * q], -1); e = .018 * n(p, 4, 3) - .03 * np.maximum(0, n(p + 3, 3.1, 2) - .25) * (i > 1) * (i < 7); return (q + e) * np.cos(a), h + .7 * e, -(q + e) * np.sin(a)
    tone = lambda P, k=1.0: (mix(np.array([.15, .145, .135]), np.array([.26, .235, .175]), smooth(n(P, 3.2, 3), -.3, .5)[:, None]) / MEAN['rock'] * k)
    def stone(cols, rows, fn, k=1.0):
        q = Mesh(); q.patch(cols, rows, fn); q.done(); F = q.F if (face_normals(q.P, q.F) * (q.P[q.F].mean(1) - [0, .2, 0])).sum() > 0 else q.F[:, ::-1]; ring = np.repeat(np.arange(rows + 1), cols + 1); d = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(q.P.reshape(rows + 1, cols + 1, 3)[:, 0], axis=0), axis=1))]); m.paint = np.ones(3); m.add(q.P, F, np.stack([q.UV[:, 0] * 3.4, d[ring] * .75], 1), tone(q.P, k))
    stone(34, s, basin); a = np.linspace(0, TAU, 27)[:-1]; Q = np.stack([np.concatenate([.61 * np.cos(a), .22 * np.cos(a)]), .352 + .02 * np.sin(np.arange(52) * 2.7), np.concatenate([.61 * np.sin(a), .22 * np.sin(a)])], 1); f = [t for i in range(26) for t in ([i, 26 + i, (i + 1) % 26], [(i + 1) % 26, 26 + i, 26 + (i + 1) % 26])]; m.paint = np.array([.055, .05, .022]) / MEAN['rock']; m.add(Q, f, Q[:, [0, 2]] * 1.4, .8 + .5 * np.random.default_rng(1).random((52, 1)))
    # The wheel stands in the channel and leans a little inwards.
    wp = [(.0, -.125), (.1, -.13), (.33, -.125), (.4, -.1), (.415, 0), (.4, .1), (.33, .125), (.1, .13), (.0, .125)]; rr, zz = np.array(wp).T; c, st = math.cos(.07), math.sin(.07)
    def wheel(u, v): i = np.round(v * 8).astype(int); a = u * TAU; q = rr[i] * (1 + .03 * np.sin(a * 3 + 1) * (i > 1) * (i < 7)); x, y, z = zz[i], q * np.cos(a), q * np.sin(a); return .42 + x * c + y * st, .345 + .41 + y * c - x * st, z
    stone(26, 8, wheel, 1.12); stone_ = shaded(m, 'Feira / prensa', 'rock', 55, .5, .25)
    b = Mesh(); b.tone('wood', 0x7a5c40); sweep(b, lambda t: [0, .4 + 1.05 * t, 0], lambda t: .062 - .008 * t, lambda t: .062 - .008 * t, 3, 8, box=.6); b.tone('wood', 0x8d6d4c); sweep(b, lambda t: [-.28 + 2.0 * t, .755 + .03 * t + .012 * math.sin(t * 5), .0], lambda t: .046 - .012 * t, lambda t: .046 - .012 * t, 7, 8)
    b.tone('wood', 0xc2a26e); b.pipe(lambda t: [.085 * math.cos(t * TAU * 3), .72 + .07 * t, .085 * math.sin(t * TAU * 3)], 24, .009, .009, 4); b.tone('wood', 0x6b4e38); [b.beam([x, .66, 0], [x, .86, 0], .014, .012, 5) for x in (.245, .62)]
    return [stone_, shaded(b, 'Feira / viga da prensa', 'wood', 50, .3, .45)]


def tent():
    """Strips of black goat hair over three poles, the back pegged to the ground, the front held up."""
    clear(); floor(0); noise, cols, rows = Noise(12), 92, 72; v, u = np.meshgrid(np.linspace(0, 1, rows + 1), np.linspace(0, 1, cols + 1), indexing='ij'); u, v = u.reshape(-1), v.reshape(-1)
    ridge, front = lambda x: 1.98 - .1 * abs(x) , 1.42; way_z, way_y = [-1.62, -1.42, 0, 1.5], [.02, .62, 1.9, 1.42]; s = np.concatenate([[0], np.cumsum(np.hypot(np.diff(way_z), np.diff(way_y)))]); d = v * s[-1]; z, y = np.interp(d, s, way_z), np.interp(d, s, way_y); W = 4.25
    x = (u - .5) * W * (1 - .05 * np.sin(np.pi * v)); edge = 1 - np.sin(np.pi * u) ** .5; P = np.stack([x, y - .12 * np.sin(np.pi * np.clip(u * 2 % 1, 0, 1)) * smooth(v, .15, .4) - .35 * edge * smooth(v, .2, .5) + .015 * noise(np.stack([u * 12, v * 10, u * 0], 1)), z], 1); P[:, 1] = np.maximum(P[:, 1], .02); rest = np.stack([(u - .5) * W * 1.045, d * 1.02, u * 0], 1); pins = np.zeros(len(u)); idx = lambda a, b: int(round(b * rows)) * (cols + 1) + int(round(a * cols)); top = s[2] / s[-1]; posts = []
    def hold(a, b, p, size=1):
        i, j = int(round(a * cols)), int(round(b * rows))
        for di in range(-size, size + 1):
            for dj in range(-size, size + 1):
                if 0 <= i + di <= cols and 0 <= j + dj <= rows: k = (j + dj) * (cols + 1) + i + di; pins[k] = 1; P[k] = np.array(p) + [di * W / cols * .8, -.012 * (abs(di) + abs(dj)), dj * s[-1] / rows * .8]
    for a in (.1, .5, .9): q = [(a - .5) * W, 2.0 if a == .5 else 1.82, 0]; hold(a, top, q); posts.append((q, [q[0] * 1.02, -.25, .04]))
    for a in (0, .34, .66, 1): q = [(a - .5) * W, 1.36 if a in (0, 1) else 1.5, 1.5]; hold(a, 1, q, 0); posts.append((q, [q[0] * 1.03, -.25, 1.53]))
    for a in (0, .16, .33, .5, .67, .84, 1): hold(a, 0, [(a - .5) * W, .015, -1.62], 0)
    for a in (0, 1): hold(a, top * .98, [(a - .5) * (W + .1), 1.02, .0], 0)
    HP, UV, F = cloth(P, quads(cols, rows), np.stack([u * W * .9, d * .9], 1), 75, rest=rest, pins=pins, mass=.35, stretch=70, squeeze=8, bend=.12, shear=8, quality=12, self_hit=.01); F = F if face_normals(HP, F)[:, 1].sum() > 0 else F[:, ::-1]
    HN, k = normals(HP, F, 180), cavity(HP, F, 14, .012); L, LUV, LF = reduce(HP, UV, F, 960); N, k = carried(L, HP, F, HN, k); N /= np.linalg.norm(N, axis=1)[:, None] + 1e-9; o = np.maximum(occlusion(L, N, [(HP, F)], .8, 48, False, 0.0), .75 * occlusion(L, -N, [(HP, F)], .8, 48, False, 0.0))
    strip = np.floor(LUV[:, 1] / .9 / .56).astype(int); hue = np.array([[.05, .04, .034], [.075, .055, .042], [.043, .036, .033], [.1, .072, .048], [.052, .042, .037], [.07, .052, .04], [.046, .038, .034], [.06, .046, .037]])[strip % 8] * 1.25; seam = np.exp(-(np.abs(LUV[:, 1] / .9 / .56 - np.round(LUV[:, 1] / .9 / .56)) / .06) ** 2)
    m = Mesh(); m.paint = np.ones(3); m.add(L, LF, LUV, hue / MEAN['fabric'] * (.4 + .6 * o) * (1 + .4 * k) * (1 - .3 * seam[:, None]) * (1 + .2 * noise(L, 4, 3)[:, None]), N); n0 = m.count
    for q, foot in posts: m.tone('fabric', 0x7d6147); m.pipe(lambda t: np.array(foot) + (np.array(q) + [0, .07 if q[2] else -.02, 0] - np.array(foot)) * t + np.array([.02 * math.sin(t * 5 + q[0]), 0, 0]), 3, .034, .026, 5, True)
    for q, peg in [((a, y, z), (a2, z2)) for a, y, z, a2, z2 in ((-2.125, 1.36, 1.5, -2.75, 2.35), (2.125, 1.36, 1.5, 2.75, 2.35), (-.68, 1.5, 1.5, -.75, 2.65), (.68, 1.5, 1.5, .75, 2.65), (-2.17, 1.02, 0, -3.1, .0), (2.17, 1.02, 0, 3.1, .0))]:
        m.tone('fabric', 0xa98f66); m.rope(q, [peg[0], .1, peg[1]], .009, .04, 3); m.tone('fabric', 0x6b523c); d2 = np.array([peg[0] - q[0], 0, peg[1] - q[2]]); d2 = d2 / np.linalg.norm(d2); m.beam(np.array([peg[0], -.15, peg[1]]) - d2 * .06, np.array([peg[0], .15, peg[1]]) + d2 * .05, .022, .018, 5)
    m.done(); full = dressed('Feira / tenda', 'fabric', m.P, m.UV, m.F, m.C, m.N)
    pick = np.array([int(round(j * rows / 9)) * (cols + 1) + int(round(i * cols / 12)) for j in range(10) for i in range(13)]); C = carried(HP[pick], L, LF, m.C[:n0])[0]; f = quads(12, 9); f = f if face_normals(HP[pick], f)[:, 1].sum() > 0 else f[:, ::-1]; a = Mesh(); a.paint = np.ones(3); a.add(HP[pick], f, UV[pick], .5 * C + .5 * C.mean(0)); a.tone('fabric', 0x7d6147)
    for q, foot in posts[3:]: a.beam(foot, q, .035, .03, 3, False)
    a.done(); return full, dressed('Feira / tenda longe', 'fabric', a.P, a.UV, a.F, a.C)


if __name__ == '__main__':
    clear(); near, away = tent(); clear()
    keep(os.path.join(wanted()[0], 'madeiras.npz'), [firewood(), sheaf(), cage(), oars(), *press(), near, away])
