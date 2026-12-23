"""The round cast net: gathered in the hands, thrown, on the bed, hauled in, dragged and dropped in a heap. `-- FOLDER`.
The thrower stands at z 0 and throws towards +z. The times are the ones of `CastRound` in Calling/CastNet.swift."""
import os, sys, time; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from tecido import *
from peca import keep_moving, worn
import esqueleto as sk

R, FOLDS = 2.15, 12
DEEP, AIM, FRONT, HANDS = .255, 4.35, 1.0, np.array([0, 1.14, .4])   # depth where it lands, measured from the terrain of the first mission
RINGS = [(.15, 12), (.3, 12), (.45, 24), (.6, 24), (.75, 24), (.9, 48), (1.05, 48), (1.2, 48), (1.35, 48), (1.5, 48), (1.65, 96), (1.78, 96), (1.91, 96), (2.03, 96), (R, 96)]
WET = 12   # drag of the water while it is hauled
DRAWN = .2   # and while it is hauled
GUIDED = .22  # how much the folds of the guide are felt by the free net in the hands
HELD = 1.2   # the ring of the net that lies in the hands together with its middle
SWING, FLIGHT, SINK, HAUL, LIFT = .52, .92, 2.8, 4.4, 1.0


def disc(rings):
    """Radius and angle of each vertex, and faces. Rings with twice as many corners are sewn to the ones inside."""
    r, a, F, first, before = [0.0], [0.0], [], 1, None
    for q, n in rings:
        i = first + np.arange(n); r += [q] * n; a += list(np.arange(n) * TAU / n); j = np.roll(i, -1)
        if before is None: F += [[0, y, x] for x, y in zip(i, j)]
        else:
            b, m = before; c = np.roll(b, -1)
            if m == n: F += [t for x, y, u, v in zip(i, j, b, c) for t in ([u, y, x], [u, v, y])]
            else:
                for k in range(m): x, y, z = i[2 * k], i[2 * k + 1], i[(2 * k + 2) % n]; F += [[b[k], y, x], [b[k], c[k], y], [c[k], z, y]]
        before = (i, n); first += n
    return np.array(r), np.array(a), np.array(F)


r, a, F = disc(RINGS + [(R + .012, 96), (R + .024, 96)])   # two more rings are the weight of the leads
FLAT = np.stack([r * np.cos(a), r * 0, r * np.sin(a)], 1); SHOWN = r < R + .001


# No two folds are alike: they lean to one side or the other and some are deeper.
CREST = np.cos(FOLDS * (a + .1 * np.sin(2 * a + 1) + .045 * np.sin(5 * a + .4))) * (.72 + .34 * np.sin(3 * a + .7) + .2 * np.sin(7 * a + 2)); UNEVEN = .5 * np.sin(2 * a + .3) + .35 * np.sin(3 * a + 2) + .3 * np.sin(5 * a)


def bundle(turn=0.0):
    """In the hands: the inner part hangs as a bag, the outer one as a skirt."""
    s = np.clip(r / HELD, 0, 1); t = np.clip((r - HELD) / (R - HELD), 0, 1.02); fold = CREST * (smooth(r, .2, .5) * (1 - smooth(r, .7, 1.1)) * .5 + smooth(r, HELD, 1.6)); b = a + turn
    y = np.where(r < HELD, -.56 * np.sin(np.pi * s), -(R - HELD) * (.93 + .09 * UNEVEN) * t); q = np.where(r < HELD, .025 + .085 * np.sin(np.pi * s), .035 + .15 * t ** .8) * (1 + .42 * fold)
    return np.stack([(q + .035) * np.cos(b), y, q * np.sin(b)], 1)


def swung(i):
    """Held by somebody who breathes: the skirt swings and turns a little under the hands, and begins again each 120 frames."""
    P = bundle(); k = np.clip(-P[:, 1] / .95, 0, 1) ** 1.5; w = TAU * i / 120; b = .13 * k * np.sin(w)
    return np.stack([P[:, 0] * np.cos(b) - P[:, 2] * np.sin(b) + .05 * k * np.sin(w), P[:, 1], P[:, 0] * np.sin(b) + P[:, 2] * np.cos(b) + .035 * k * np.sin(2 * w)], 1)


def opened(center, radius, drop, fold, spin, lag):
    """`RoundNet.weave`, with the folds that this net has."""
    k = np.minimum(r / R, 1.0); out = radius * mix(k, np.sqrt(k), fold) * (1 + fold * .42 * CREST * k); b = a + spin
    return center + np.stack([out * np.cos(b) + lag[0] * k * k, -drop * k ** (1 + .6 * (1 - fold)), out * np.sin(b) + lag[1] * k * k], 1)


def trailing(center, shut, turn):
    """Drawn by its middle towards −z: the net closes behind like a fan, in the same folds."""
    b = np.mod(a + turn - np.pi / 2 + np.pi, TAU) - np.pi; k = np.minimum(r / R, 1); b = -b * mix(1, .13, shut); up = np.clip(1 - r / 1.1, 0, 1) ** 1.5 * (center[1] - .02)
    return np.stack([center[0] + r * np.sin(b) + .03 * shut * k * CREST, .012 + up + .05 * shut * k * (1.1 + np.roll(CREST, 1)), center[2] + r * np.cos(b) * mix(1, .97, shut)], 1)


def ease(t): t = min(1, max(0, t)); return t * t * (3 - 2 * t)


def cycle():
    """The guide of one round from the moment in which the arms swing: places, and where the root of the net is."""
    G, root = [], []; n = lambda s: int(round(s * FPS)); turn0 = 1.9
    for i in range(n(SWING)):
        u = i / n(SWING); hand = HANDS + [0, .12 * ease(u) + .1 * np.sin(np.pi * u), -.34 * np.sin(np.pi * min(1, u * 1.6)) * (1 - u) + .3 * u * u]
        G.append(mix(hand + bundle(), opened(hand, .37, .62, 1, 0, (0, .3)), smooth(u, .55, 1.0))); root.append(hand)
    start = root[-1]
    for i in range(n(FLIGHT)):
        u = i / n(FLIGHT); o = ease(min(1, u * 1.22)); c = np.array([0, mix(start[1], DEEP + .02, u) + .5 * 9.81 * FLIGHT ** 2 * u * (1 - u), mix(start[2], AIM, u)])
        G.append(opened(c, mix(.37, R * .99, o), .62 * (1 - o) + .34 * np.sin(np.pi * o) * (1 - u), 1 - o, turn0 * u, (0, .3 * (1 - o)))); root.append(c)
    for i in range(n(SINK)):
        t = i / FPS; low = ease(t / 1.15); c = np.array([0, mix(DEEP + .02, .012, low), AIM]); p = opened(c, R * (.99 - .03 * low), 0, 0, turn0, (0, 0))
        # The leads pull the edge down first.
        p[:, 1] = mix(DEEP + .02, .012, ease(t / .8)); G.append(p); root.append(np.array([0, mix(DEEP + .02, .02, low), AIM]))
    for i in range(n(HAUL)):
        # In pulls, not at one speed. The middle comes in first and up to the hands, then the hands take the rest of the net.
        u = i / n(HAUL); w = min(1, u / .66); w = min(1, max(0, w + .017 * np.sin(TAU * w * 2.64))); up = smooth(u, .3, .72)
        c = np.array([0, mix(.02 + .26 * smooth(u, .02, .25), HANDS[1], up), mix(AIM, HANDS[2] + .35, w)]); c += [0, .03 * np.sin(TAU * i / FPS / 1.1) * smooth(u, .6, .7), 0]
        k = smooth(u, .5, .9); G.append(trailing(c, smooth(u, .02, .42), turn0) * (1 - k) + k * (c + bundle(turn0))); root.append(c)
    for i in range(n(LIFT)):
        u = ease(i / n(LIFT)); c = np.array([0, HANDS[1], HANDS[2] + .35 * (1 - u)]); G.append(c + bundle(turn0 * (1 - u))); root.append(c)
    return np.array(G), np.array(root), dict(swing=n(SWING), flight=n(FLIGHT), sink=n(SINK), haul=n(HAUL), lift=n(LIFT))


def rounds(settle, hold):
    """Stillness, a round, a hold and a second round: the second one starts from what the first left."""
    G, root, n = cycle(); sway = lambda i: HANDS + [.024 * np.sin(TAU * i / 120), .014 * np.sin(TAU * i / 60), .03 * (np.cos(TAU * i / 120) - 1)]
    still = lambda k: (np.array([sway(i) + swung(i) for i in range(k)]), np.array([sway(i) for i in range(k)])); a0, b0 = still(settle), still(hold)
    guide = np.concatenate([a0[0], G, b0[0], G]); path = np.concatenate([a0[1], root, b0[1], root]); T = len(guide); zero = settle, settle + len(G) + hold
    hand, ring, rim, inner, air, grav = [np.zeros(T) for _ in range(6)]; sector = np.zeros((4, T)); hand[:] = 1; sector[:] = 1; air[:] = 1.2; grav[:] = 1; inner[:] = GUIDED
    for z in zero:
        t1 = z + n['swing']; t2 = t1 + n['flight']; t3 = t2 + n['sink']; t4 = t3 + n['haul']; k = np.arange(T)
        fly = (k >= t1 - 4) & (k < t3); hand[fly] = 0; sector[:, (k >= t1 - 4) & (k < t4)] = 0
        rim += np.where((k >= t1 - 16) & (k < t2 + 72), smooth(k, t1 - 16, t1 + 6) * .92, 0) * (1 - smooth(k, t2 + 48, t2 + 72)); inner = np.where((k >= z) & (k < t2), GUIDED * mix(1, .3, smooth(k, t1, t1 + 20)) * (1 - smooth(k, t2 - 25, t2)), np.where((k >= t2) & (k < t4), DRAWN * smooth(k, t3, mix(t3, t4, .12)) + (GUIDED - DRAWN) * smooth(k, mix(t3, t4, .6), mix(t3, t4, .95)), np.where(k >= t4, GUIDED, inner)))
        # The middle is taken again before the haul, and the edge of the bag hand over hand.
        hand += np.where((k >= t3 - 1) & (k < t3), 1, 0); hand = np.minimum(hand, 1)
        for q in range(4): s = t3 + int((.56 + .07 * q) * n['haul']); sector[q] = np.where((k >= s) & (k < t4), smooth(k, s, s + 56) ** 2, sector[q])
        wet = (k >= t2) & (k < t4); air = np.where(wet, mix(16, WET, smooth(k, t3, t3 + 40)) * (1 - smooth(k, mix(t3, t4, .55), t4)) + 1.2, air); grav = np.where(wet, .8, grav)
    middle = (r < .16) * 1.0; belt = np.abs(r - HELD) < .01; quarter = (np.floor(a / TAU * 8) % 4).astype(int)
    holds = [(middle, hand), *[((belt & (quarter == q)) * 1.0, sector[q]) for q in range(4)], ((r > R - .001) * 1.0, rim), ((r > .16) * (r < R - .001) * ~belt * 1.0, inner), ((r > R - .001) * .6, np.where(rim > .05, 0, inner))]
    return guide, path, holds, air, grav, n, zero


CLOTH = dict(rest=FLAT, mass=.25, stretch=45, squeeze=0, shear=0, bend=.5, damping=5, quality=9, grip=12, friction=10, gap=.01)

def dragged():
    """Behind somebody who walks with the middle of the net in the hand: one loop is two strides."""
    settle, period = 300, 144; n = settle + period; k = np.arange(n); z = -.85 * k / FPS - .05 * np.sin(TAU * k / 72); c = np.stack([.07 * np.sin(TAU * k / period), .74 + .04 * np.cos(TAU * k / 72), z], 1)
    G = np.array([trailing(q, 1.0, 1.9) for q in c]); held = np.where(r < .16, 1.0, .05)
    X = simulate(G[0], F, G, holds=[(held, 1.0)], frames=n, air=2.5, **CLOTH); return closed(X - np.stack([c[:, 0] * 0, c[:, 1] * 0, z], 1)[:, None], settle, period, 30)


def dropped(X):
    """The hands let go. What lies below keeps the upper layers off the ground: a mound that grows while they fall."""
    n = 96; m = Mesh(); m.patch(20, 7, lambda u, v: (.42 * v * np.cos(u * TAU), .2 * np.sqrt(np.clip(1 - v * v, 0, 1)), -.36 * v * np.sin(u * TAU))); m.done(); up = smooth(np.arange(n), 8, 34)
    B = np.array([m.P * [1, k, 1] + [HANDS[0], -.03 * (1 - k), HANDS[2]] for k in up]); held = np.where(r < .16, 1.0, 0) + (np.abs(r - HELD) < .01)
    return simulate(X, F, np.repeat(X[None], n, 0), holds=[(held, (np.arange(n) < 4) * 1.0)], frames=n, air=1.6, moving=[(m.P, m.F, B)], **CLOTH) - HANDS


# ---- what is drawn

TILE, CORD, ROPE, LEAD, KNOT = 1.6, 0xbda67c, 0xb99a6a, 0x5f5a50, .012   # KNOT: a place of the picture of the net without holes


def dressed_net(W):
    """The sheet, the rope of its edge with the leads on it and a loop at the middle. What hangs on the edge moves with the edge."""
    n = int(SHOWN.sum()); noise = Noise(3); m = Mesh(); q = r[:n]; m.tint(CORD, 1.55); m.add(FLAT[:n], turned(F[SHOWN[F].all(1)], FLAT), FLAT[:n][:, [0, 2]] * TILE, (1 + .16 * noise(FLAT[:n], 2.2, 2) - .18 * np.exp(-q / .12) - .1 * smooth(q, 1.9, R))[:, None], np.tile([0., 1, 0], (n, 1)))
    own = [np.arange(n)]; edge = np.nonzero(np.abs(r - R) < 1e-4)[0]
    def band(path, out, up, sides, rad, tint, scale, owner, shade=None):
        c = np.arange(sides) * TAU / sides; P = (path[:, None] + rad[:, None, None] * (np.cos(c)[None, :, None] * out[:, None] + np.sin(c)[None, :, None] * up)).reshape(-1, 3); N = (np.cos(c)[None, :, None] * out[:, None] + np.sin(c)[None, :, None] * up).reshape(-1, 3); k = len(path)
        i = (np.arange(k)[:, None] * sides + np.arange(sides)[None]); return P, N, i
    def tube(k_of, rad, sides, tint, scale, closed_, owner, center=R):
        t = np.asarray(k_of, float); out = np.stack([np.cos(t), t * 0, np.sin(t)], 1); P, N, i = band(out * center, out, np.array([0, 1., 0]), sides, np.asarray(rad, float), 0, 0, 0); k = len(t); nxt = (np.arange(k) + 1) % k if closed_ else np.arange(1, k); a0 = i[:len(nxt)]; b0 = i[nxt]; j = np.roll(np.arange(sides), -1)
        f = np.concatenate([np.stack([a0, a0[:, j], b0], -1).reshape(-1, 3), np.stack([a0[:, j], b0[:, j], b0], -1).reshape(-1, 3)]); flip = (face_normals(P, f) * N[f].sum(1)).sum() < 0
        m.tint(tint, scale); m.add(P, f[:, ::-1] if flip else f, np.abs(P[:, [0, 2]] * 3) % KNOT, (.86 + .2 * N[:, 1:2] + .1 * np.sin(np.arange(len(P)) * 2.4)[:, None]), N); own.append(np.repeat(owner, sides))
    tube(a[edge], np.full(96, .0125), 4, ROPE, 1.5, True, edge)
    for i in range(1, 96, 3): t = a[edge[i]]; tube([t - .0135, t - .0095, t + .0095, t + .0135], [.013, .02, .02, .013], 5, LEAD, 1.6 + .5 * (i % 2), False, np.full(4, edge[i]))
    tube(np.arange(8) * TAU / 8, np.full(8, .012), 4, ROPE, 1.4, True, np.zeros(8, int), .045); m.done(); return m, W[np.concatenate(own)]


def far_net(W):
    rings = [(.5, 8), (1.0, 16), (1.6, 32), (R, 32)]; q, b, f = disc(rings); P = np.stack([q * np.cos(b), q * 0, q * np.sin(b)], 1); near = np.linalg.norm(P[:, None] - FLAT[SHOWN][None], axis=2).argmin(1); m = Mesh(); m.tint(CORD, 1.5); m.add(P, turned(f, P), P[:, [0, 2]] * TILE, None, np.tile([0., 1, 0], (len(P), 1)))
    # The rope as a flat band, wide enough to be seen.
    e = np.arange(32) * TAU / 32; o = np.stack([np.cos(e), e * 0, np.sin(e)], 1); B = np.concatenate([o * (R - .02), o * (R + .02)]) + [0, .004, 0]; i = np.arange(32); j = (i + 1) % 32; g = np.concatenate([np.stack([i, j, i + 32], 1), np.stack([j, j + 32, i + 32], 1)]); m.tint(ROPE, 1.2); m.add(B, turned(g, B), np.abs(B[:, [0, 2]]) % KNOT, None, np.tile([0., 1, 0], (64, 1))); m.done()
    edge = np.nonzero(np.abs(r - R) < 1e-4)[0][::3]; return m, W[np.concatenate([near, edge, edge])]


def turned(F, P): return F if face_normals(P, F)[:, 1].sum() > 0 else F[:, ::-1]


def around(q, n, o=0): b = (np.arange(n) + o) * TAU / n; return np.stack([q * np.cos(b), b * 0, q * np.sin(b)], 1)


if __name__ == '__main__':
    out = wanted()[0]; t0 = time.time(); guide, path, holds, air, grav, n, zero = rounds(150, 240); sim = os.path.join(out, 'rede-sim.npz')
    if '--fit' not in sys.argv:
        X = simulate(guide[0], F, guide, holds=holds, frames=len(guide), air=air, gravity=grav, **CLOTH); z = zero[1]; print('REDE rounds', round(time.time() - t0), 's', flush=True); D = dragged(); M = dropped(X[z]); print('REDE dragged and dropped', round(time.time() - t0), 's', flush=True)
        np.savez(sim, X=X[z - 200:].astype(np.float32), path=path[z - 200:], D=D.astype(np.float32), M=M.astype(np.float32))
    S = np.load(sim); X, path, D, M = (S[k] for k in ('X', 'path', 'D', 'M')); Y = X - path[:, None]; z = 200; t1 = z + n['swing'] + n['flight']; t3 = t1 + n['sink']; end = len(Y)
    clips = {'reunida': closed(Y, z - 120, 120, 24)[::2], 'lançar': Y[z:t1 + 1:2], 'cair': Y[t1:t3 + 1:2], 'puxar': Y[t3:end:2], 'arrastar': D[::2], 'monte': M[::2]}; loops = ('reunida', 'arrastar')
    T = np.concatenate(list(clips.values()))[:, SHOWN]; at = np.cumsum([0] + [len(c) for c in clips.values()]); rest = FLAT[SHOWN]; f = F[SHOWN[F].all(1)]
    # The edge and its rope are what one sees first.
    W, R3, t, places = sk.solve(T, rest, f, np.concatenate([around(1.97, 24), around(1.38, 12, .25), around(.8, 8), around(.3, 4)]), rounds=14, soft=.006, calm=.003, mass=np.where(r[SHOWN] > R - .01, 1.6, 1.0), breaks=[int(b) for b in at[1:-1]], say='rede')
    e = sk.errors(T, rest, W, R3, t) * 1000; q, p = sk.stored(R3, t, places); m, WN = dressed_net(W); g, WF = far_net(W); travel = {'lançar': (n['swing'] // 2,), 'cair': None, 'puxar': None}
    moves = {}
    for i, (name, c) in enumerate(clips.items()):
        s = slice(at[i], at[i + 1]); moves[name] = dict(q=q[s], p=p[s], loop=name in loops, error=float(e[s].mean()), worst=float(np.quantile(e[s], .95))); print(f"AJUSTE rede/{name}: {at[i + 1] - at[i]} frames, mean {e[s].mean():.1f} mm, 95% {np.quantile(e[s], .95):.1f} mm")
    print(f'AJUSTE rede: mean {e.mean():.1f} mm, {len(m.P)} vertices, {len(g.P)} far, {len(places)} joints')
    y = path[t1:t3 + 1:2, 1]; moves['cair']['height'] = (y - .02) / DEEP; h = path[t3:end:2]; moves['puxar']['way'] = (AIM - h[:, 2]) / (AIM - HANDS[2]); moves['puxar']['height'] = (h[:, 1] - .02) / (HANDS[1] - .02)
    keep_moving(os.path.join(out, 'rede.pkl'), dict(name='rede', material='twine', like='Feira / rede no barco', joints=places, near=worn(m, WN), far=worn(g, WF), clips=moves))
    np.savez(os.path.join(out, 'rede-par.npz'), T=T.astype(np.float32), at=at, names=list(clips), rest=rest, F=f, e=e)
