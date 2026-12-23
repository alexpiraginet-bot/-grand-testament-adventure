"""The features of a face, cut into the surface where the picture of the person shows them: eyeballs behind lids, wings and holes of the nose, lips.
Everything is a height in front of the smooth face, in metres, as a function of the place seen from the front, so the mesh and the picture agree."""
import numpy as np
from malha import step


def bell(d, s): return np.exp(-.5 * (d / s) ** 2)


def almond(u, half, up, down):
    """Upper and lower edge of an open eye at u (towards the temple), from its middle."""
    t = np.clip(np.abs(u / half), 0, 1); skew = u / half * .10
    return up * (1 - t ** 2.1) ** .85 * (1 - skew), -down * (1 - t ** 2.3) ** .9 * (1 + skew)


def eye(x, y, k):
    """For both eyes: place in the opening (u to the temple, v up), how open (1 inside), signed distance to the upper and the lower lid."""
    cx, cy, half, tall = k['eye']; side = np.where(x > k['middle'], 1, -1); u = (x - k['middle']) * side - cx; v = y - cy - u * .055
    up, down = almond(u, half, tall * 1.02, tall * .92); inside = np.minimum(up - v, v - down); return u, v, inside, v - up, down - v, np.abs(u) < half * 1.02


def height(x, y, k, fine=1.0):
    """What the features add to the smooth face. With `fine` 0 only what a mesh of 1 mm can hold."""
    m = k['middle']; a = np.abs(x - m); out = np.zeros_like(x)
    # Eyes: a socket, a ball in it, lids that lie on the ball.
    u, v, inside, above, below, row = eye(x, y, k); half = k['eye'][2]; r = np.hypot(u, v * 1.15)
    out += -.0016 * bell(r, .0125) - .0010 * bell(np.hypot(u + half * 1.12, v), .0035)
    ball = np.sqrt(np.maximum(.0121 ** 2 - u * u - v * v, 0)) - .0105; lid = step(inside, .0004, -.0004); near = step(r, .0175, .0115)
    out += near * (np.maximum(ball, -.0016) * .62 + lid * .0011 * bell(np.maximum(-inside, 0), .0045))
    out += -.0009 * bell(above - .0042, .0009) * step(np.abs(u), half * 1.15, half * .7) * lid - .0004 * bell(below - .0052, .0014) * step(np.abs(u), half * 1.1, half * .5) * lid
    # Brow.
    out += .0009 * bell(y - k['brow'], .0045) * step(a, .006, .014) * step(a, .052, .042)
    out += .0016 * bell(a, .0046) * step(y, k['nostril'] + .002, k['nostril'] + .010) * step(-y, -k['brow'] + .008, -k['brow'] + .024)   # the ridge that the smoothing wore down
    # Nose: round tip, wings with a furrow behind them, holes that are seen from below.
    ny, w = k['nostril'], k['wing']; q = np.hypot((a - w * .80) / 1.0, (y - ny - .0045) / 1.15)
    out += .0017 * bell(q, .0036) - .0013 * bell(np.abs(q - .0064), .0011) * step(a, w * .62, w * .95) * step(y - ny, -.004, .002)
    out += .0030 * bell(np.hypot(a, y - ny - .0050), .0056) - .0034 * bell(np.hypot((a - w * .42) / 1.25, (y - ny + .0002) / .75), .0024) - .0014 * bell(y - ny + .0042, .0016) * bell(a, .0105)
    # Mouth.
    my, mw = k['mouth']; t = np.clip(a / mw, 0, 1); live = (1 - t ** 2.4) * (a < mw); line = my - .0009 * t * t + .0007 * bell(a, .004) - .0005 * bell(a - .006, .003)
    out += live * (.0017 * bell(y - line - .0034, .0021) + .0024 * bell(y - line + .0048, .0031)) - .0016 * bell(y - line, .0008) * step(a / mw, 1.10, .86) - .0010 * bell(np.hypot(a - mw * 1.04, y - my), .0026)
    out += -.0010 * bell(y - line + .0125, .0034) * bell(a, .013) - .0006 * bell(a, .0016) * step(y, line + .0045, line + .007) * step(y, ny - .001, ny - .004)
    return out


def front(P, F, face, k, sign, cell=.0006, near=None):
    """The face as a picture of heights seen from the front."""
    lo, hi = np.array([k['middle'] - .075, k['chin'] - .012]), np.array([k['middle'] + .075, k['brow'] + .055]); n = np.ceil((hi - lo) / cell).astype(int) + 1; n[0] |= 1; hi = lo + (n - 1) * cell; lo[0] = k['middle'] - (n[0] - 1) / 2 * cell; Z = np.full(n[::-1], -9.0)
    T = F[(face[F].mean(1) > .02)]; c = np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]]); T = T[c[:, 2] * sign > 0]
    for s in np.stack(np.meshgrid(np.linspace(0, 1, 7), np.linspace(0, 1, 7)), -1).reshape(-1, 2):   # points over every triangle
        if s.sum() > 1: continue
        q = P[T] * np.array([1 - s.sum(), s[0], s[1]])[None, :, None]; q = q.sum(1); i = np.round((q[:, :2] - lo) / cell).astype(int); ok = ((i >= 0) & (i < n)).all(1); np.maximum.at(Z, (i[ok, 1], i[ok, 0]), q[ok, 2] * sign)
    return Z, lo, cell


def blur(Z, cells, W=None):
    """Gaussian that leaves out the empty cells."""
    W = np.ones_like(Z) if W is None else W; r = int(cells * 3) + 1; g = np.exp(-.5 * (np.arange(-r, r + 1) / cells) ** 2); g /= g.sum()
    def one(A): A = np.apply_along_axis(lambda v: np.convolve(np.pad(v, r, 'edge'), g, 'valid'), 1, A); return np.apply_along_axis(lambda v: np.convolve(np.pad(v, r, 'edge'), g, 'valid'), 0, A)
    return one(Z * W) / np.maximum(one(W), 1e-6)


def shape(P, F, face, k, sign, soft=.0017):
    """Makes both halves alike, takes the steps of the old mesh out and cuts the features in."""
    Z, lo, cell = front(P, F, face, k, sign); full = Z > -1; both = full & full[:, ::-1]; M = np.where(both, (Z + Z[:, ::-1]) / 2, np.where(full, Z, 0)); B = blur(M, soft / cell, full.astype(float)); old = blur(np.where(full, Z, 0), .0005 / cell, full.astype(float))
    h, w = Z.shape; X, Y = lo[0] + np.arange(w) * cell, lo[1] + np.arange(h) * cell; X, Y = np.meshgrid(X, Y); new = B + height(X, Y, k); D = np.where(full, new - old, 0)
    gy, gx = np.gradient(B, cell); D *= step(np.hypot(gx, gy), 2.6, 1.5)   # not over the edge of the jaw
    # Full in the middle of the face, nothing where it turns away.
    a = np.abs(X - k['middle']); D *= step(a, .058, .042) * step(Y, k['chin'] - .002, k['chin'] + .014) * step(Y, k['brow'] + .042, k['brow'] + .018)
    i = (P[:, :2] - lo) / cell; ok = ((i >= 1) & (i < [w - 2, h - 2])).all(1) & (face > .02); j = np.floor(i[ok]).astype(int); f = i[ok] - j; g = lambda A: (A[j[:, 1], j[:, 0]] * (1 - f[:, 0]) + A[j[:, 1], j[:, 0] + 1] * f[:, 0]) * (1 - f[:, 1]) + (A[j[:, 1] + 1, j[:, 0]] * (1 - f[:, 0]) + A[j[:, 1] + 1, j[:, 0] + 1] * f[:, 0]) * f[:, 1]
    behind = step(np.abs(P[ok, 2] * sign - g(np.where(full, Z, 0))), .006, .002); out = P.copy(); out[ok, 2] += sign * g(D) * face[ok] * behind; return out
