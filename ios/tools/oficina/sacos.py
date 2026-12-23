"""Sacks of jute: a pillow of cloth filled by pressure, choked by a cord and dropped on the ground, on the others when in a pile."""
import os, sys; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from base import *

HUE, CORD = 0xc9ad82, 0xa67b45


def bag(long, wide, rows=44, around=40, neck=.8, tail=.0, seed=1, lean=0.0):
    """A tube along +x closed at both ends, flat enough to have cloth to spare. Gives the shape, uv, and what is tied."""
    noise = Noise(seed); v, u = np.meshgrid(np.linspace(0, 1, rows + 1), np.linspace(0, 1, around + 1), indexing='ij'); a = u * TAU
    body = np.sin(np.pi * np.clip(v / neck, 0, 1) ** .72) ** .5; r = np.where(v < neck, body * .5, 0)
    tie = smooth(v, neck - .16, neck); r = np.maximum(r * (1 - tie), .085 * tie * (1 + .9 * smooth(v, neck, 1)) + (1 - tie) * .02 * (v > .5))
    r = np.where(v == 0, 0, r); x = (v - .47) * long; sewn = 1 - smooth(v, 0, .3)   # the bottom is a straight seam
    y = r * np.sin(a) * wide * .8; z = mix(r, .43, sewn) * np.cos(a) * wide
    pleat = 1 + .16 * np.cos(a * 9 + 3 * noise(np.stack([v * 2, u * 0, u * 0], -1))) * smooth(v, neck - .3, neck)
    P = np.stack([x, y * pleat, z * pleat], -1).reshape(-1, 3) + .006 * np.stack([noise(np.stack([v * 14, np.cos(a) * 3, np.sin(a) * 3 + k], -1)) for k in (0, 9, 18)], -1).reshape(-1, 3)
    P = P.reshape(rows + 1, around + 1, 3); P[:, -1] = P[:, 0]; P[0] = (P[0] + P[0, ::-1]) / 2; return P.reshape(-1, 3), quads(around, rows)[:, ::-1], np.stack([u * 5, v * 3.4], -1).reshape(-1, 2), v.reshape(-1)


def outward(P, F):
    a, b, c = P[F[:, 0]], P[F[:, 1]], P[F[:, 2]]; assert (np.cross(a, b) * c).sum() > 0, 'inside out'


def filled(P, F, UV, v, neck, at, turn=0.0, tilt=0.0, press=1.2, heavy=.5, frames=70, bodies=(), size=1.0, tight=.34):
    """The tie is a ring that shrinks; the weight of the grain is the pressure plus a heavy cloth."""
    clear(); floor(0); outward(P, F)
    for b in bodies: solid(*b, thick=.012)
    c, s = math.cos(turn), math.sin(turn); ct, st = math.cos(tilt), math.sin(tilt); R = np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]]) @ np.array([[ct, -st, 0], [st, ct, 0], [0, 0, 1]])
    key = np.unique(np.round(P * 1e5).astype(np.int64), axis=0, return_index=True, return_inverse=True); W, back = P[key[1]], key[2].reshape(-1)
    T = back[F]; good = (T[:, 0] != T[:, 1]) & (T[:, 1] != T[:, 2]) & (T[:, 2] != T[:, 0]); G = F[good]
    shrink = np.exp(-((v - neck) / .035) ** 2) * tight / .9
    Q, _, _ = welded_cloth(P @ R.T * size + at, G, UV, back, frames, shrink=shrink, press=press, heavy=heavy)
    return Q, G


def welded_cloth(P, F, UV, back, frames, shrink, press, heavy):
    """`cloth`, with the seam of the uv sewn: the same vertices come back in the same order."""
    n = back.max() + 1; first = np.zeros(n, int); first[back[::-1]] = np.arange(len(P))[::-1]
    o = thing('saco', P[first], back[F]); g = o.vertex_groups.new(name='shrink')
    for i, k in enumerate(shrink[first]):
        if k > .01: g.add([i], float(k), 'REPLACE')
    m = o.modifiers.new('c', 'CLOTH'); s = m.settings; s.quality, s.mass, s.air_damping = 12, heavy, 2; s.tension_stiffness = 28; s.compression_stiffness = 14; s.shear_stiffness = 6; s.bending_stiffness = 1.2
    s.tension_damping = s.compression_damping = s.shear_damping = 8; s.bending_damping = 1; s.vertex_group_shrink = 'shrink'; s.shrink_min = 0; s.shrink_max = .9; s.use_pressure = True; s.uniform_pressure_force = press
    c = m.collision_settings; c.collision_quality = 4; c.distance_min = .008; c.friction = 40; c.use_self_collision = True; c.self_distance_min = .005; m.point_cache.frame_start, m.point_cache.frame_end = 1, frames
    for f in range(1, frames + 1): bpy.context.scene.frame_set(f)
    e = o.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh(); Q = np.zeros(n * 3); e.vertices.foreach_get('co', Q); return to_app(Q.reshape(-1, 3))[back], UV, F


def finish(m, P, F, UV, budget, others=(), tint=HUE, scale=1.12, near=.45, both=False, seed=3):
    HN, k = normals(P, F, 180), cavity(P, F, 10, .008); LP, LUV, LF = reduce(P, UV, F, budget); N, k = carried(LP, P, F, HN, k); N /= np.linalg.norm(N, axis=1)[:, None] + 1e-9 + 1e-9
    noise = Noise(seed); o = occlusion(LP, N, [(P, F), *others], near, 60, False, 0.0) if not both else np.maximum(occlusion(LP, N, [(P, F), *others], near, 60, False, 0.0), occlusion(LP, -N, [(P, F), *others], near, 60, False, 0.0)); dirt = .5 * noise(LP, 5, 3)[:, None]; low = np.exp(-np.maximum(LP[:, 1:2], 0) / .07)
    m.tint(tint, scale); m.add(LP, LF, LUV, (.32 + .68 * o) * (1 + .3 * k) * (1 + .16 * dirt) * (1 - .22 * low), N); return m


def cord(m, P, v, neck, others=(), loose=1):
    """Two turns of rope round the choke of the simulated cloth, and its ends."""
    ring = P[np.abs(v - neck) < .013]; c = ring.mean(0); ax = P[np.abs(v - min(1, neck + .09)) < .013].mean(0) - P[np.abs(v - (neck - .09)) < .013].mean(0); ax /= np.linalg.norm(ax)
    r = np.sort(np.linalg.norm((ring - c) - ((ring - c) @ ax)[:, None] * ax, axis=1))[int(len(ring) * .8)] * 1.02 + .004; a = np.cross(ax, [0, 1, 0]); a /= np.linalg.norm(a); b = np.cross(a, ax)
    m.tint(CORD, 1.25); m.pipe(lambda t: c + ax * (t - .5) * .028 + r * (math.cos(t * TAU * 2) * a + math.sin(t * TAU * 2) * b), 16, .0075, .0075, 4, grain=6)
    for s in (-1, 1)[:loose + 1]:
        m.pipe(lambda t: c + b * (r + .01) * (1 - t) + ax * (.02 + .05 * t) + a * s * (r + .07 * t) + np.array([0, -.11 * t * t, 0]) * min(1, max(0, c[1] - r - .012) / .11), 4, .006, .005, 3, grain=6)


def lying(name, seed, long, wide, press, heavy, budget=760, turn=0.0, tilt=.02):
    P, F, UV, v = bag(long, wide, seed=seed); Q, G = filled(P, F, UV, v, .8, [0, wide * .42 + .02, 0], turn, tilt, press, heavy)
    mid = (Q.min(0) + Q.max(0)) / 2; Q = Q - [mid[0] - .03, Q.min(0)[1], mid[2]]; m = Mesh(); finish(m, Q, G, UV, budget, seed=seed); cord(m, Q, v, .8); m.done(); return dressed('Feira / ' + name, 'jute', m.P, m.UV, m.F, m.C, m.N)


def standing():
    """An open sack: the bag stands, its lip rolled down over the grain."""
    noise = Noise(5); prof = [(0, 0), (.004, .1), (.012, .19), (.05, .238), (.13, .262), (.24, .268), (.34, .255), (.42, .238), (.475, .226), (.515, .226), (.54, .238), (.545, .256), (.53, .272), (.5, .279), (.465, .279), (.432, .272), (.41, .266)]
    h, r = np.array(prof).T; s = np.concatenate([[0], np.cumsum(np.hypot(np.diff(h), np.diff(r)))]); k = np.linspace(0, s[-1], 46); rows, around = 45, 64; H, R = np.interp(k, s, h), np.interp(k, s, r)
    u = np.linspace(0, 1, around + 1); a = u * TAU; V, A = np.meshgrid(np.linspace(0, 1, rows + 1), a, indexing='ij'); h2, r2 = H[:, None] + A * 0, R[:, None] + A * 0
    d = np.stack([np.cos(A) * 1.6, np.sin(A) * 1.6, h2 * 4], -1); lump = noise(d, 1, 2); crease = -np.abs(noise(d * [1, 1, .7] + 4, 2.3, 2)); body = np.clip(V * 5, 0, 1)
    slump = 1 + .1 * np.exp(-((h2 - .16) / .09) ** 2); r3 = r2 * slump + body * (.022 * lump + .03 * crease) ; r3 = r3 + .012 * np.cos(A * 13 + 4 * lump) * smooth(h2, .3, .5); h3 = h2 + smooth(V, .45, .8) * (.02 * noise(np.stack([np.cos(A) * 1.4, np.sin(A) * 1.4, A * 0], -1), 1) - .012)
    P = np.stack([r3 * np.cos(A), np.maximum(0, h3), -r3 * np.sin(A)], -1); P[:, -1] = P[:, 0]; P = P.reshape(-1, 3); UV = np.stack([np.tile(u * 5, rows + 1), np.repeat(k / s[-1] * 2.7, around + 1)], -1)
    grain_h = lambda x, z: .468 + .062 * (1 - ((x * x + z * z) / .06)) + .006 * noise(np.stack([x * 22, z * 22, x * 0], -1), 1, 2)
    v, w = np.meshgrid(np.linspace(0, 1, 6), np.linspace(0, 1, 23), indexing='ij'); gx, gz = .238 * v * np.cos(w * TAU), -.238 * v * np.sin(w * TAU); G = np.stack([gx, grain_h(gx, gz), gz], -1).reshape(-1, 3); GF = quads(22, 5); GF = GF if face_normals(G, GF)[:, 1].sum() > 0 else GF[:, ::-1]
    m = Mesh(); finish(m, P, quads(around, rows), UV, 540, [(G, GF)], both=True); GN = normals(G, GF, 180); GN = GN * np.sign(GN[:, 1:2] + 1e-9)
    m.tint(0xd9a95a, 1.35); m.add(G, GF, np.stack([gx * 9, gz * 9], -1).reshape(-1, 2), (.4 + .6 * occlusion(G, GN, [(P, quads(around, rows))], .3, 60)) * (1 + .1 * noise(G, 60)[:, None]), GN); m.done()
    return dressed('Feira / saco aberto', 'jute', m.P, m.UV, m.F, m.C, m.N)


def pile():
    """Two side by side, a third across them, the last leaning on the heap."""
    done, m = [], Mesh()
    for i, (long, wide, at, turn, tilt, press) in enumerate(((1.06, .56, [-.02, .27, -.27], .06, .02, 5), (1.0, .6, [.06, .28, .29], -.05, .0, 4), (1.04, .56, [-.12, .8, .0], 1.5, .0, 4.5), (.98, .56, [.8, .4, .1], 1.75, .1, 5.5))):
        P, F, UV, v = bag(long, wide, rows=36, around=34, seed=20 + i); Q, G = filled(P, F, UV, v, .8, at, turn, tilt, press, .3, 80, done); done.append((Q, G)); m.last = (UV, v); done[-1] = (Q, G); bags.append((Q, G, UV, v))
    for i, (Q, G, UV, v) in enumerate(bags): finish(m, Q, G, UV, 520, [b[:2] for j, b in enumerate(bags) if j != i], 0xc9ad82 if i % 2 else 0xb99a6c, 1.12, .5, seed=30 + i); cord(m, Q, v, .8, loose=0)
    m.done(); mid = (m.P.min(0) + m.P.max(0)) / 2; m.P -= [mid[0], 0, mid[2]]; return dressed('Feira / pilha de sacos', 'jute', m.P, m.UV, m.F, m.C, m.N)


bags = []
if __name__ == '__main__':
    out = wanted()[0]; keep(os.path.join(out, 'sacos.npz'), [lying('saco', 1, 1.0, .64, 5.5, .3), lying('saco 2', 8, .92, .68, 3.6, .3, turn=.0, tilt=-.06), standing(), pile()])
