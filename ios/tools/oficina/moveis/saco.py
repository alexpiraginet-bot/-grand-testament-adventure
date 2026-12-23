"""The full sack of the market (`Feira / saco`): lies (`parado`), is lifted by its middle (`erguer`), carried (`carregar`) and let fall (`cair`).
The place of the whole sack is taken out: in the clips the origin stays below the arms, or on the ground. `-- PARTS [--fit]`."""
import os, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from tecido import *
from acervo import piece, through
from peca import keep_moving, worn
import esqueleto as sk
import sacos

ARMS = (-.09, .1)   # the two forearms that go under it
NECK, HIGH, STEP = .8, .85, 66   # where the cord is, how high the arms go, frames of two steps
GRAIN = dict(mass=.3, stretch=32, squeeze=18, shear=7, bend=8, damping=14, quality=10, friction=30, damp_bend=1.5, pressure=6.5, fluid=0, self_hit=None, gap=.006, air=2)


def cloth_of_the_shop():
    """The same sack as in sacos.py, sewn: places, faces, uv of the unsewn one with its faces, and which sewn vertex each of those is."""
    P, F, UV, v = sacos.bag(1.0, .64, seed=1); Q, G = sacos.filled(P, F, UV, v, NECK, [0, .64 * .42 + .02, 0], 0, .02, 5.5, .3); low, high = Q.min(0), Q.max(0); Q = Q - [(low[0] + high[0]) / 2 - .03, low[1], (low[2] + high[2]) / 2]
    _, first, back = np.unique(np.round(P * 1e5).astype(np.int64), axis=0, return_index=True, return_inverse=True); back = back.reshape(-1); return Q, G, UV, v, first, back


if __name__ == '__main__':
    out = wanted()[0]; t0 = time.time(); sim = os.path.join(out, 'saco-sim.npz'); P, N, UV, C, F = piece('Feira / saco'); CLOTH = 760   # the vertices after these are the cord
    if '--fit' not in sys.argv:
        Q, G, QUV, v, first, back = cloth_of_the_shop(); S = Q[first]; SF = back[G]
        lift, walk, laps, drop = 78, STEP, 3, 130; settle = 60; n = settle + lift + 40 + walk * laps + drop; k = np.arange(n); up = smooth(k, settle, settle + lift); a = TAU * (k - settle - lift - 40) / walk; going = smooth(k, settle + lift, settle + lift + 40)
        # The arms: the cloth above them is held. Then two steps in each round, with a little roll.
        end = settle + lift + 40 + walk * laps; path = np.stack([going * .012 * np.sin(a), .012 + HIGH * up + going * .032 * (np.cos(2 * a) - 1), going * .02 * np.sin(a + .6)], 1); roll = going * .05 * np.sin(a)
        held = np.maximum(np.exp(-((S[:, 0] - ARMS[0]) / .06) ** 4), np.exp(-((S[:, 0] - ARMS[1]) / .06) ** 4)) * (1 - smooth(S[:, 1], .05, .16)); G2 = np.array([np.stack([S[:, 0] * math.cos(q) - S[:, 1] * math.sin(q), S[:, 0] * math.sin(q) + S[:, 1] * math.cos(q), S[:, 2]], 1) + p - [0, .012, 0] for p, q in zip(path, roll)])
        X = simulate(S, SF, G2, holds=[(held, (k >= settle - 1) * (k < end) * 1.0)], frames=n, grip=6, **GRAIN); print('SACO', time.time() - t0, flush=True); calm = X[settle - 2]
        d = lambda Y: Y - calm; ends = [np.argsort(S[:, 0])[:30], np.abs(v[first] - NECK + .03) < .02]; mid = held > .5; c = settle + lift + 40 + walk * (laps - 1)
        print('SACO still', np.round(1000 * np.linalg.norm(calm - S, axis=1).mean()), 'mm from the shop; sag of the ends', [round(1000 * float((d(X[c])[e, 1].mean() - d(X[c])[mid, 1].mean()))) for e in ends], 'mm; lap to lap', round(1000 * float(np.linalg.norm(X[c + walk - 1] - path[c + walk - 1] - X[c - 1] + path[c - 1], axis=1).mean()), 1), 'mm')
        root = path.copy(); root[:, 1] = np.where(k < end, HIGH * up + going * .032 * (np.cos(2 * a) - 1), 0); root[end:] = 0
        # Let go: it falls as a whole, from the height of the arms to the ground, and the slump begins where the hanging end touches first.
        low, middle = X[:, :, 1].min(1), X[:, :, 1].mean(1); hit = end + int(np.argmax(low[end:] < .02)); fall = HIGH + middle[end:] - middle[end - 1]; speed = fall[hit - end - 1] - fall[hit - end - 2]
        for i in range(hit - end, len(fall)): speed = speed - 9.81 / FPS ** 2; fall[i] = max(0, fall[i - 1] + speed)
        print(f'SACO its end touches {(hit - end) / FPS:.2f} s after it is let go, with the whole still {fall[hit - end]:.2f} m high; on the ground at {np.argmax(fall <= 0) / FPS:.2f} s')
        E = d(X - root[:, None])   # around the arms
        falls = X[end:] - np.stack([fall * 0, fall, fall * 0], 1)[:, None] - calm; down = int(np.argmax(fall <= 0)); falls, fall = falls[:down + 78], fall[:down + 78]; falls = falls * (1 - smooth(np.arange(len(falls)), down + 1, down + 62)[:, None, None])   # the neck comes out from under it
        base = through(QUV, UV[:CLOTH], G, Q); print('SACO the drawn cloth lies', np.round(1000 * np.linalg.norm(base - P[:CLOTH], axis=1).mean(), 1), 'mm from the simulated one')
        first_lift = E[settle:settle + lift + 40 + 1]; turn = smooth(np.arange(len(first_lift)), 0, 12)[:, None, None]; loop = closed(E, c, walk, 20); tail = len(first_lift) - 1; first_lift = first_lift * turn; first_lift[-24:] = mix(first_lift[-24:], np.repeat(loop[:1], 24, 0), smooth(np.arange(24), 0, 23)[:, None, None])
        falls[:4] = mix(np.repeat(loop[:1], 4, 0), falls[:4], np.arange(4)[:, None, None] / 4)
        def drawn(D): return np.array([P[:CLOTH] + through(QUV, UV[:CLOTH], G, x[back]) for x in D])
        near = through(QUV, UV[:CLOTH], G, np.stack([v, v], 1))[:, 0]; np.savez(sim, v=near, parado=np.repeat(P[None, :CLOTH], 2, 0), erguer=drawn(first_lift[::2]), carregar=drawn(loop[::2]), cair=drawn(falls[::2]), fall=fall[::2]); print('SACO', round(time.time() - t0), 's', flush=True)
    S = np.load(sim); names = ['parado', 'erguer', 'carregar', 'cair']; ring = np.abs(S['v'] - NECK) < .06; parts = []
    for w in names:
        # The cord is tied around the neck and turns with it.
        X = S[w]; q = X[:, ring]; m, r = q.mean(1), P[:CLOTH][ring]; R = sk.rotations(np.einsum('va,tvb->tab', r - r.mean(0), q - m[:, None])); parts.append(np.concatenate([X, np.einsum('tab,vb->tva', R, P[CLOTH:] - r.mean(0)) + m[:, None]], 1))
    T = np.concatenate(parts); at = np.cumsum([0] + [len(x) for x in parts]); places = np.array([(-.38, .17, 0), (-.2, .18, .14), (-.2, .18, -.14), (0, .19, .15), (0, .19, -.15), (.17, .18, .12), (.17, .18, -.12), (.29, .16, 0), (.38, .13, 0), (.46, .1, .05), (.46, .1, -.05), (-.1, .32, 0)])
    neck = np.where(np.arange(len(P)) >= CLOTH, 8, -1); W, R, t, places = sk.solve(T, P, F, places, rounds=16, soft=.01, calm=.004, locked=neck, breaks=[int(b) for b in at[1:-1]], say='saco'); e = sk.errors(T, P, W, R, t) * 1000; q, p = sk.stored(R, t, places); moves = {}
    for i, w in enumerate(names):
        s = slice(at[i], at[i + 1]); moves[w] = dict(q=q[s], p=p[s], loop=w in ('parado', 'carregar'), error=float(e[s].mean()), worst=float(np.quantile(e[s], .95))); print(f'AJUSTE saco/{w}: {at[i + 1] - at[i]} frames, mean {e[s].mean():.1f} mm, 95% {np.quantile(e[s], .95):.1f} mm')
    moves['cair']['height'] = S['fall']   # metres of the origin above the ground
    print(f'AJUSTE saco: mean {e.mean():.1f} mm, {len(P)} vertices, {len(places)} joints'); m = Mesh(); m.P, m.N, m.UV, m.C, m.F = P, N, UV, C, F
    keep_moving(os.path.join(out, 'saco.pkl'), dict(name='saco', material='jute', like='Feira / saco', joints=places, near=worn(m, W), far=None, clips=moves)); np.savez(os.path.join(out, 'saco-par.npz'), T=T.astype(np.float32), at=at, e=e, rest=P, F=F)
