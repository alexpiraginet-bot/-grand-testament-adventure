"""The awning of the stall (`Feira / toldo`) in the wind. Three loops of the same length and phase, `brisa`, `vento` and `rajada`, so that any
two of them can be mixed. The four corners are tied: their joints never move. `-- PARTS [--fit]`."""
import os, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from tecido import *
from acervo import piece, through
from peca import keep_moving, worn
import esqueleto as sk

COLS, ROWS, PERIOD, TIED = 44, 34, 240, .1
CORNERS = np.array([[-1.75, 2.72, -1.375], [1.75, 2.72, -1.375], [-1.75, 2.24, 1.375], [1.75, 2.24, 1.375]])
# How strong the wind is, how uneven, and the eddy that goes round below the cloth once (or twice) in each loop.
WINDS = {'brisa': dict(push=350, eddy=1500, turns=1), 'vento': dict(push=900, eddy=2700, turns=2), 'rajada': dict(push=1900, eddy=5200, turns=2)}


P, N, UV, C, F = piece('Feira / toldo'); FP, FN, FUV, FC, FF = piece('Feira / toldo longe'); PLAIN = len(P) - 90   # the last 30 triangles are loose threads of the hem
v, u = np.meshgrid(np.linspace(0, 1, ROWS + 1), np.linspace(0, 1, COLS + 1), indexing='ij'); u, v = u.reshape(-1), v.reshape(-1); grid = quads(COLS, ROWS)


def tied(Q): return np.linalg.norm(Q[:, None] - CORNERS[None], axis=2)


def blown(G, wind, laps=3):
    """The third time round is the loop: by then the cloth has forgotten how it began."""
    n = PERIOD * laps; k = np.arange(n); a = TAU * k / PERIOD; w = WINDS[wind]; hold = (tied(G).min(1) < TIED) * 1.0
    gust = .55 + .3 * np.sin(a) + .15 * np.sin(2 * a + 1) + .12 * np.sin(3 * a + 2.2); start = smooth(k, 0, 40)
    way = np.stack([1.5 * np.cos(a * w['turns']), 1.7 + .25 * np.sin(a), 1.1 * np.sin(a * w['turns'])], 1); other = np.stack([1.2 * np.cos(-a + 2), 1.9 + 0 * a, .9 * np.sin(-a + 2)], 1)
    fields = [dict(at=(-1.6, .2, 2.4), to=(0, 2.4, 0), strength=w['push'] * gust * start, noise=0, flow=0), dict(kind='TURBULENCE', at=way[0], path=way, strength=w['eddy'] * start * (.7 + .5 * gust), size=.9, seed=3), dict(kind='TURBULENCE', at=other[0], path=other, strength=.6 * w['eddy'] * start, size=.55, seed=8)]
    X = simulate(G, grid, G[None].repeat(n, 0), holds=[(hold, 1.0)], frames=n, wind=fields, air=1.0, mass=.13, stretch=60, squeeze=5, shear=4, bend=.05, damping=6, quality=8, grip=20, ground=False)
    return X, closed(X, PERIOD * (laps - 1), PERIOD, 40)


if __name__ == '__main__':
    out = wanted()[0]; t0 = time.time(); sim = os.path.join(out, 'toldo-sim.npz'); names = list(WINDS)
    G = through(UV[:PLAIN], np.stack([u * 3.1, v * 2.4], 1), F[(F < PLAIN).all(1)], P[:PLAIN])
    if '--fit' not in sys.argv:
        # Still air first: the cloth of the shop already hangs by its weight, so what counts is how far the wind takes it from there.
        calm = simulate(G, grid, G[None].repeat(150, 0), holds=[((tied(G).min(1) < TIED) * 1.0, 1.0)], frames=150, air=3, mass=.13, stretch=60, squeeze=5, shear=4, bend=.05, damping=6, quality=8, grip=20, ground=False)[-1]; loops = {}
        print('TOLDO in still air', np.round(1000 * np.linalg.norm(calm - G, axis=1).mean(), 1), 'mm from the shape of the shop', flush=True)
        for w in names:
            X, L = blown(G, w); loops[w] = L - calm; d = np.linalg.norm(L - calm, axis=2); print(f'TOLDO {w}: {1000 * d.mean():.0f} mm mean, {1000 * d.max():.0f} mm at most; one round to the next {1000 * np.linalg.norm(X[-1] - X[-1 - PERIOD], axis=1).mean():.1f} mm; {time.time() - t0:.0f} s', flush=True)
        np.savez(sim, G=G, calm=calm, **{w: x.astype(np.float32) for w, x in loops.items()})
    S = np.load(sim); fade = smooth(tied(P).min(1), TIED, TIED + .12)
    # The drawn cloth moves as the simulated one at the same place of the weave.
    i = np.clip(UV[:, 0] / 3.1, 0, 1) * COLS; j = np.clip(UV[:, 1] / 2.4, 0, 1) * ROWS; i0, j0 = np.minimum(i.astype(int), COLS - 1), np.minimum(j.astype(int), ROWS - 1); fi, fj = (i - i0)[:, None], (j - j0)[:, None]; at = lambda D, a, b: D[:, b * (COLS + 1) + a]
    def drawn(D): return P + fade[:, None] * (at(D, i0, j0) * (1 - fi) * (1 - fj) + at(D, i0 + 1, j0) * fi * (1 - fj) + at(D, i0, j0 + 1) * (1 - fi) * fj + at(D, i0 + 1, j0 + 1) * fi * fj)
    T = np.concatenate([drawn(S[w][::2]) for w in names]); n = PERIOD // 2; near = tied(P); locked = np.where(near.min(1) < TIED, near.argmin(1), -1)
    # Four that never move, ten along the edges and ten inside.
    a, b = np.array([(.2, .0), (.5, .0), (.8, .0), (.18, 1), (.4, 1), (.6, 1), (.82, 1), (.0, .4), (1, .4), (.0, .7), (1, .7), (.18, .28), (.4, .25), (.6, .25), (.82, .28), (.3, .52), (.7, .52), (.2, .76), (.5, .75), (.8, .76)]).T
    places = np.concatenate([CORNERS, through(UV[:PLAIN], np.stack([a * 3.1, b * 2.4], 1), F[(F < PLAIN).all(1)], P[:PLAIN])])
    W, R, t, places = sk.solve(T, P, F, places, rounds=18, soft=.008, calm=.003, still=(0, 1, 2, 3), locked=locked, breaks=[n, 2 * n], say='toldo'); e = sk.errors(T, P, W, R, t) * 1000; q, p = sk.stored(R, t, places); moves = {}
    for k, w in enumerate(names):
        s = slice(k * n, k * n + n); moves[w] = dict(q=q[s], p=p[s], loop=True, error=float(e[s].mean()), worst=float(np.quantile(e[s], .95))); print(f'AJUSTE toldo/{w}: {n} frames, mean {e[s].mean():.1f} mm, 95% {np.quantile(e[s], .95):.1f} mm')
    print(f'AJUSTE toldo: mean {e.mean():.1f} mm, {len(P)} vertices, {len(FP)} far, {len(places)} joints')
    full, far = Mesh(), Mesh()
    for m, (mp, mn, mu, mc, mf) in ((full, (P, N, UV, C, F)), (far, (FP, FN, FUV, FC, FF))): m.P, m.N, m.UV, m.C, m.F = mp, mn, mu, mc, mf
    fn = tied(FP); WF = W[np.linalg.norm(FP[:, None] - P[None, :PLAIN], axis=2).argmin(1)]; WF[fn.min(1) < TIED] = np.eye(len(places))[fn.argmin(1)][fn.min(1) < TIED]
    keep_moving(os.path.join(out, 'toldo.pkl'), dict(name='toldo', material='fabric', like='Feira / toldo', joints=places, near=worn(full, W), far=worn(far, WF), clips=moves))
    np.savez(os.path.join(out, 'toldo-par.npz'), T=T.astype(np.float32), e=e, rest=P, F=F)
