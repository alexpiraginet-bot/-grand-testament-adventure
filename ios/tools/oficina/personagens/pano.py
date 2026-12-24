"""The robe as woven cloth. Skirt and hanging ends of the mantle are grids of joints: the skirt closed around the body, the ends open. Row 0 is held by the belt and has no
joint, the others are free. The cloth itself is a net of threads with the weight of wool (position-based dynamics in small steps), here to bake the clips; the engine runs the
same net in `Hero/ClothSheet.swift`. What changes here has to change there. Only the engine has what a clip never asks for: the carriage of a sudden turn or stop, the fine folds of
the picture, and legs that lie beside their bones (`Hero/RobeLining.swift`)."""
from types import SimpleNamespace
import numpy as np
import corpo, malha, manto
from figura import qinv, qmul, unit
from malha import step
from ossos import turn_of

SKIRT = (20, 6); ENDS = {manto.BACK: ('cloth_mantle_back', 5, 6), manto.FRONT: ('cloth_mantle_front', 4, 5)}
LEGS, BACK, FRONT = 3, manto.BACK, manto.FRONT


# ---------------------------------------------------------------- the cut

class Sheet:
    """A grid over one cloth: where its nodes are in the bind pose, and between which nodes any place of the surface lies."""
    def __init__(self, name, cols, rows, closed): self.name, self.C, self.R, self.closed = name, cols, rows, closed
    def coordinate(self, P): raise NotImplementedError
    def loose(self, P): return np.ones(len(P))
    def names(self): return [f'{self.name}_{c:02d}_{r}' for r in range(1, self.R + 1) for c in range(self.C)]
    def spread(self, P):
        """Weights over the nodes, row 0 included: (n, (R + 1) * C)."""
        c, r = self.coordinate(P); n = len(P); r = np.clip(r, 0, self.R); r0 = np.minimum(r.astype(int), self.R - 1); q = r - r0; out = np.zeros((n, (self.R + 1) * self.C)); i = np.arange(n)
        if self.closed: c = c % self.C; c0 = c.astype(int) % self.C; c1 = (c0 + 1) % self.C
        else: c = np.clip(c, 0, self.C - 1); c0 = np.minimum(c.astype(int), self.C - 2); c1 = c0 + 1
        p = c - np.floor(c) if self.closed else c - c0
        for cc, a in ((c0, 1 - p), (c1, p)):
            for rr, b in ((r0, 1 - q), (r0 + 1, q)): np.add.at(out, (i, rr * self.C + cc), a * b)
        return out


def smooth_ring(R, closed, rounds=1):
    for _ in range(rounds):
        E = np.concatenate([R[:, -1:], R, R[:, :1]], 1) if closed else np.pad(R, ((0, 0), (1, 1)), mode='edge'); R = (E[:, :-2] + 2 * E[:, 1:-1] + E[:, 2:]) / 4
    return R


def skirt(L, P):
    """`P`: places of the robe only."""
    u = L['height'] / 1.78; mid = manto.middle(L); C, R = SKIRT; s = Sheet('cloth_tunic', C, R, True); s.top, s.low = L['belt'] - .014 * u, L['hem'] + .002 * u; a, r = manto.around(P, mid); y = P[:, 1]; n = 90; ys = np.linspace(s.top, s.low, R + 1); fine = np.full((R + 1, n), np.nan); bin_ = np.round((a % (2 * np.pi)) / (2 * np.pi) * n).astype(int) % n
    for i, h in enumerate(ys):
        k = np.abs(y - h) < .035 * u
        for b in range(n):
            q = r[k & (np.minimum((bin_ - b) % n, (b - bin_) % n) <= 1)]
            if len(q) > 2: fine[i, b] = q.mean()
        ok = np.flatnonzero(~np.isnan(fine[i])); fine[i] = np.interp(np.arange(n), np.r_[ok - n, ok, ok + n], np.tile(fine[i, ok], 3))
    fine = smooth_ring(fine, True, 2); angle = np.arange(n) * 2 * np.pi / n
    # Columns an equal way apart, the same on his left and on his right.
    m = fine[1:].mean(0); m = (m + np.roll(m[::-1], 1)) / 2; seg = np.hypot(np.diff(np.append(m, m[0])), m * 2 * np.pi / n); way = np.append(0, np.cumsum(seg)); s.angles = np.interp(np.arange(C + 1) / C * way[-1], way, np.append(angle, 2 * np.pi)); s.angles[C // 2] = np.pi
    s.X = np.zeros((R + 1, C, 3))
    for i, h in enumerate(ys): q = np.interp(s.angles[:-1], np.append(angle, 2 * np.pi), np.append(fine[i], fine[i, 0])); c = mid(np.array(h)); s.X[i] = np.stack([c[0] + np.sin(s.angles[:-1]) * q, np.full(C, h), c[1] + np.cos(s.angles[:-1]) * q], 1)
    def coordinate(Q): b, _ = manto.around(Q, mid); return np.interp(b % (2 * np.pi), s.angles, np.arange(C + 1)), (s.top - Q[:, 1]) / (s.top - s.low) * R
    s.coordinate = coordinate; return s


def end(L, P, tag, info):
    """One end of the mantle. `P`: its places."""
    u = L['height'] / 1.78; mid = manto.middle(L); name, C, R = ENDS[tag]; s = Sheet(name, C, R, False); s.top, s.low = info['pin'] - .004 * u, info['low'] + .02 * u; a, r = manto.around(P, mid); base = np.angle(np.exp(1j * a).mean()); a = np.angle(np.exp(1j * (a - base))); y = P[:, 1]; ys = np.linspace(s.top, s.low, R + 1); fine = np.linspace(s.top, s.low, 40); lim = np.full((40, 2), np.nan)
    for i, h in enumerate(fine):
        k = np.abs(y - h) < .02 * u
        if k.sum() > 12: lim[i] = np.percentile(a[k], [1.5, 98.5])
    wide = np.nanmedian(lim[:, 1] - lim[:, 0]); lim[lim[:, 1] - lim[:, 0] < .72 * wide] = np.nan; ok = ~np.isnan(lim[:, 0]); lim = np.stack([np.interp(np.arange(40), np.flatnonzero(ok), lim[ok, k]) for k in (0, 1)], 1); lim = smooth_ring(lim.T, False, 6).T
    bound = lambda h: [np.interp(-h, -fine, lim[:, k]) for k in (0, 1)]; s.X = np.zeros((R + 1, C, 3)); rad = np.full((R + 1, C), np.nan)
    for i, h in enumerate(ys):
        a0, a1 = bound(h)
        for c in range(C):
            g = a0 + (a1 - a0) * c / (C - 1)
            for reach in (1, 2, 4):
                q = r[(np.abs(y - h) < .022 * u * reach) & (np.abs(a - g) < (a1 - a0) / (C - 1) * .5 * reach)]
                if len(q) > 8: rad[i, c] = q.mean(); break
    rad = np.where(np.isnan(rad), np.nanmean(rad), rad); rad = smooth_ring(smooth_ring(rad, False).T, False).T
    for i, h in enumerate(ys): a0, a1 = bound(h); g = base + a0 + (a1 - a0) * np.arange(C) / (C - 1); c = mid(np.array(h)); s.X[i] = np.stack([c[0] + np.sin(g) * rad[i], np.full(C, h), c[1] + np.cos(g) * rad[i]], 1)
    def coordinate(Q): b, _ = manto.around(Q, mid); b = np.angle(np.exp(1j * (b - base))); a0, a1 = bound(Q[:, 1]); return (b - a0) / (a1 - a0) * (C - 1), (s.top - Q[:, 1]) / (s.top - s.low) * R
    s.coordinate = coordinate
    if info.get('slit'):   # beside the part that the belt holds, an end is held as well: the two stay together
        edge, side = info['slit']; belt = L['belt']
        def loose(Q):
            """The line where it is held climbs from the belt, at the slit, to the shoulder side, and the cloth comes free over a hand below it: a shorter way tears it open at a run."""
            b, _ = manto.around(Q, mid); way = np.clip(-side * np.angle(np.exp(1j * (b - edge))) / .9, 0, 1); line = belt - .005 * u + (info['pin'] - belt) * way * way * (3 - 2 * way)
            f = np.clip((line - Q[:, 1]) / (.18 * u), 0, 1); return f * f * (3 - 2 * f)
        s.loose = loose
    return s


def plan(L, P, tag, robe):
    """All sheets of a figure, skirt first. `robe`: places that are skirt, `tag`: which end a place belongs to."""
    out = [skirt(L, P[robe])]
    for t in ENDS:
        info = L['ends'].get(str(t), L['ends'].get(t)); k = tag == t
        if info and k.sum() > 100: s = end(L, P[k], t, info); s.tag = t; out.append(s)
    return out


# ---------------------------------------------------------------- skin

def kinds(P, F, tag, low):
    """The kind of each place of the dense surface: robe and body 0, ends 1 and 2, legs 3."""
    return np.where(low, LEGS, np.where((tag == BACK) | (tag == FRONT), tag, 0))


def kinds_of_level(L, dense, kind, P, F):
    """The same for a level: what the nearest place says, and then every loose piece as a whole."""
    from reduzir import Nearest
    DP, DF = dense; N = malha.normals(P, F); hot = np.eye(4)[kind]; near = Nearest(DP, DF)(P, hot, N=N)[0]; out = near.argmax(1); lab = corpo.pieces(F, len(P)); u = L['height'] / 1.78
    for i in np.unique(lab[P[:, 1] < .03 * u]):
        k = lab == i; out[k] = LEGS if np.ptp(P[k][:, 1]) < .9 * u else np.where(out[k] == LEGS, LEGS, out[k])
    up = P[:, 1] > L['belt']   # a bare arm is a piece of its own as well
    for i in np.unique(lab[up & (out == LEGS)]): k = up & (lab == i); out[k] = LEGS if (out[k] == LEGS).mean() > .5 else np.where(out[k] == LEGS, 0, out[k])
    for t in (BACK, FRONT):
        info = L['ends'].get(str(t), L['ends'].get(t))
        if not info: continue
        # The cut between an end and the robe stops a few millimetres below the line where the end is held. Looking for loose pieces any higher finds the two still joined, and the whole end would go with the robe.
        under = P[:, 1] < info['pin'] - .012 * u; T = F[under[F].all(1)]; lab = corpo.pieces(T, len(P)); used = np.unique(T); count = np.bincount(lab[used], minlength=len(P)); mine = np.bincount(lab[used], weights=(out[used] == t) * 1.0, minlength=len(P)); whole = mine > .5 * np.maximum(count, 1); put = used[whole[lab[used]]]; lost = used[~whole[lab[used]] & (out[used] == t)]; out[lost] = 0; out[put] = t
    return out


def carry(dense, kind, fields, P, F, mine):
    """Fields of the dense surface at the places of a level, each kind from its own kind."""
    from reduzir import Nearest
    DP, DF = dense; N = malha.normals(P, F); out = np.zeros((len(P), fields.shape[1])); tri = kind[DF]
    for k in np.unique(mine):
        at = mine == k; own = (tri == k).any(1) if k in (BACK, FRONT) else (tri == k).all(1); out[at] = Nearest(DP, DF[own])(P[at], fields, N=N[at])[0]
    return out


def held(sheets, slots, full, P, where):
    """Every grid must carry cloth in every row: a sheet that nothing hangs from moves unseen while its cloth goes with the body."""
    for s in sheets:
        rows = [int((full[:, slots[s.name][s.C * r:s.C * (r + 1)]].sum(1) > .3).sum()) for r in range(s.R)]; print("PRESOS", where, s.name, rows)
        if min(rows) == 0: raise RuntimeError(f"{where}: no cloth hangs from a row of {s.name}: {rows}")


def hang(sheets, slots, P, kind, robe, full):
    """Gives the free cloth to the grids. `robe`: how far a place is skirt (0…1); `full`: the weights of the body, changed in place."""
    for s in sheets:
        k = np.flatnonzero(robe > .5) if s.closed else np.flatnonzero(kind == s.tag)
        k = k[P[k, 1] < s.top]; w = s.spread(P[k]) * s.loose(P[k])[:, None]; full[k] *= (1 - w[:, s.C:].sum(1))[:, None]; full[k[:, None], slots[s.name]] = w[:, s.C:]
    return full


# ---------------------------------------------------------------- the net

WOOL = SimpleNamespace(area=.35, air=1.2, front=.40, lee=.14, own=1.1, bow=.76, wake=.36, grip=.20, warp=2e-6, weft=2e-5, squeeze=1e-2, shear=1e-2, drape=2e-1, bend=.3, round=.15, fold=.02, flute=.03, crease=.12, press=.012, loss=4.4, open=(.06, .60), tether=1.03, margin=.012, half=.6, passes=1, feet=True, skip=(), back=.003, brush=.003, calm=.9, deep=.034, proud=.35, crimp=.02)
CRESTS, FOLDED = (0, 4, 9, 13, 16, 20), (1.0, .8, 1.1, .75, .9)   # of twenty pleats those that stand out, and how deep the fold after each is cut
STEP, SUB = 1 / 60, 8


class Net:
    """The threads of all sheets, in groups in which no node appears twice. Every constraint: nodes i and j, length, compliance when longer and when shorter."""
    def __init__(self, sheets, body, wool=WOOL):
        for s in sheets: s.X[0] = 2 * s.X[1] - s.X[2]   # the held row goes on where the first two point: the engine finds it the same way, from the joints
        self.S = sheets; self.w = wool; self.at = np.cumsum([0] + [(s.R + 1) * s.C for s in sheets]); n = self.at[-1]; self.X0 = np.concatenate([s.X.reshape(-1, 3) for s in sheets]); self.XC = np.concatenate([self.laid(s).reshape(-1, 3) for s in sheets]); self.pin = np.zeros(n, bool); self.groups = []; self.first = np.zeros(n, int); self.long = np.zeros(n); self.mass = np.zeros(n); self.sheet = np.zeros(n, int); up, down, left, right = (np.arange(n) for _ in range(4))
        for q, s in enumerate(sheets):
            o, C, R = self.at[q], s.C, s.R; I = o + np.arange((R + 1) * C).reshape(R + 1, C); self.sheet[I] = q; self.pin[I[0]] = True; self.first[I] = I[0]; X = self.XC[I]; d = np.linalg.norm(np.diff(X, axis=0), axis=2); self.long[I[1:]] = np.cumsum(d, 0); up[I[1:]] = I[:-1]; down[I[:-1]] = I[1:]
            if s.closed: left[I], right[I] = np.roll(I, 1, 1), np.roll(I, -1, 1)
            else: left[I[:, 1:]], right[I[:, :-1]] = I[:, :-1], I[:, 1:]
            for p in (0, 1): self.group(I[p:-1:2].ravel(), I[p + 1::2].ravel()[:len(I[p:-1:2].ravel())], wool.warp, wool.squeeze, 0)
            last = C if s.closed else C - 1
            for p in (0, 1): c = np.arange(p, last, 2); self.group(I[1:, c].ravel(), I[1:, (c + 1) % C].ravel(), wool.weft, wool.squeeze, np.repeat(self.pleat(s)[1:], len(c)), wool.fold if s.closed else np.inf)   # a pleat of the skirt that a stride has opened closes again
            for a, b in ((0, 1), (1, 0)):
                for p in (0, 1): c = np.arange(last); self.group(I[p:-1:2][:, (c + a) % C].ravel(), I[p + 1::2][:, (c + b) % C].ravel()[:len(I[p:-1:2][:, c].ravel())], *[wool.shear if s.closed else wool.drape] * 2, 0)
            if s.closed: self.beam = I; self.cut = X[:-2] + X[2:] - 2 * X[1:-1]; self.bow = (np.roll(X, 1, 1) + np.roll(X, -1, 1) - 2 * X)[1:]   # the pleats of the skirt are beams, the ends of the mantle are soft
            else:
                for p in (0, 1): r = np.array([k for k in range(R - 1) if k // 2 % 2 == p]); r.size and self.group(I[r].ravel(), I[r + 2].ravel(), wool.bend, wool.bend, 0)
            for p in (0, 1): c = np.array([k for k in range(0 if s.closed else C - 2) if k // 2 % 2 == p]); c.size and self.group(I[1:, c].ravel(), I[1:, (c + 2) % C].ravel(), wool.round * 4, wool.round, np.repeat(self.pleat(s)[1:], len(c)))
            # Long threads that only pull when all the pleats between their ends are open: they carry a pull around the body at once.
            for far in (5, 2) if s.closed else (2,):
                for p in (0, 1): c = np.array([k for k in range(C if s.closed else C - far) if k // far % 2 == p]); c.size and self.limit(I[1:, c].ravel(), I[1:, (c + far) % C].ravel(), np.stack([np.linalg.norm(X[1:, (c + q) % C] - X[1:, (c + q + 1) % C], axis=2) for q in range(far)]).sum(0).ravel() * (1 + np.repeat(self.pleat(s)[1:], len(c))), wool.weft)
            for p in (0, 1): r = np.array([k for k in range(R - 1) if k // 2 % 2 == p]); r.size and self.limit(I[r].ravel(), I[r + 2].ravel(), (d[r] + d[r + 1]).ravel(), wool.warp)
        self.nb = up, down, left, right; self.free = np.flatnonzero(~self.pin); N, A = self.normals(self.X0); self.mass = np.maximum(A, 1e-4) * wool.area; self.W = np.where(self.pin, 0, 1 / self.mass); self.groups = [(i, j, l, far, cs, cl, cf, self.W[i], self.W[j]) for i, j, l, far, cs, cl, cf in self.groups]
        out = self.X0 - np.repeat([s.X.mean((0, 1)) for s in sheets], np.diff(self.at), 0) * [1, 0, 1]; self.sign = np.sign((N * out * [1, 0, 1]).sum(1)); self.sign[self.sign == 0] = 1
        for q, s in enumerate(sheets): k = self.sheet == q; self.sign[k] = 1 if (self.sign[k] > 0).mean() > .5 else -1
        self.warp = np.array([(i, down[i]) for i in range(n) if down[i] != i]); self.mids = np.concatenate([self.warp, [(i, right[i]) for i in range(n) if right[i] != i and not self.pin[i]]]); self.body = body
    def laid(self, s):
        """The cut of a sheet. A skirt is wider than the way around him, and the belt lays what is over in folds, deepest at the hem: a third of each stands out and the rest lies in."""
        X = s.X.copy()
        if not s.closed: return X
        C, size = s.C, getattr(s, 'size', 1.0)
        for r in range(1, s.R + 1):
            row = s.X[r]; n = np.cross(np.roll(row, -1, 0) - np.roll(row, 1, 0), [0, 1, 0]); n /= np.linalg.norm(n, axis=1, keepdims=True); n *= np.where((n * (row - row.mean(0))).sum(1) < 0, -1, 1)[:, None]
            for k, much in enumerate(FOLDED): a, b = CRESTS[k] * C // 20, CRESTS[k + 1] * C // 20; c = np.arange(a, b); X[r, c] -= n[c] * ((.5 - .5 * np.cos((c - a) / (b - a) * 2 * np.pi) - self.w.proud) * much * self.w.deep * size * r / s.R)[:, None]
        return X
    def pleat(self, s):
        """How far each row can open beyond the way it lies before the thread itself is pulled. A tunic is a straight tube, some 1.9 m around, gathered by the belt: the rest is in its pleats."""
        a, b = self.w.open; return a + (b - a) * step(np.arange(s.R + 1.0), 0, 3) if s.closed else np.full(s.R + 1, a)
    def group(self, i, j, long, short, open_, fold=np.inf): l = np.linalg.norm(self.XC[i] - self.XC[j], axis=1); self.groups.append((i, j, l, l * (1 + open_), short, long, fold))
    def limit(self, i, j, far, long): self.groups.append((i, j, np.zeros(len(i)), far, long, long, np.inf))
    def straighten(self, x, turned, hh):
        """The pleats of the skirt hang as straight as they were cut, each place between the one above and the one below, and give way where they are bent sharply."""
        for q in range(1, len(self.beam) - 1):
            u, m, d = self.beam[q - 1:q + 2]; e = x[u] + x[d] - 2 * x[m] - turned[q - 1]; wu, wm, wd = self.W[u], 2 * self.W[m], self.W[d]
            k = (1 / ((wu + wd + 2 * wm + self.w.flute * hh) * (1 + (e * e).sum(1) / self.w.crease ** 2)))[:, None] * e; x[u] -= k * wu[:, None]; x[m] += k * wm[:, None]; x[d] -= k * wd[:, None]
    def gather(self, x, bow, hh):
        """The folds go back to where the belt laid them, each place between its neighbours around the body."""
        I = self.beam[1:]
        for p in (0, 1):
            m, u, d, b = I[:, p::2].ravel(), np.roll(I, 1, 1)[:, p::2].ravel(), np.roll(I, -1, 1)[:, p::2].ravel(), bow[:, p::2].reshape(-1, 3); e = x[u] + x[d] - 2 * x[m] - b; wu, wm, wd = self.W[u], 2 * self.W[m], self.W[d]
            k = (1 / ((wu + wd + 2 * wm + self.w.crimp * hh) * (1 + (e * e).sum(1) / self.w.crease ** 2)))[:, None] * e; np.add.at(x, u, -k * wu[:, None]); x[m] += k * wm[:, None]; np.add.at(x, d, -k * wd[:, None])
    def normals(self, X):
        """Normal of the cloth at each node and the area that it stands for."""
        u, d, l, r = self.nb; a, b = X[d] - X[u], X[r] - X[l]; n = np.cross(a, b); k = np.linalg.norm(n, axis=1) + 1e-12; rows = np.where((u == np.arange(len(X))) | (d == np.arange(len(X))), .5, .5); return n / k[:, None], k * rows * .5
    def guards(self, caps):
        """How near each node, and the middle of each thread, was cut to each part of the body."""
        Q = self.samples(self.X0); self.room, self.out = [], []
        for cap in caps: c, r, _ = reach(Q, cap); d = Q - c; m = np.linalg.norm(d, axis=1); self.room.append(np.minimum(r + self.w.margin, m - .002)); d = (Q - cap[0] if len(self.out) in (2, 3, 6, 7) else d) * [1, 0, 1]; self.out.append(d / (np.linalg.norm(d, axis=1, keepdims=True) + 1e-9) @ cap[4])   # in the axes of that part, for a foot in those of its shin
    def samples(self, X): return np.concatenate([X, (X[self.mids[:, 0]] + X[self.mids[:, 1]]) / 2])
    def beds(self):
        """How far the ends of the mantle were cut above the skirt."""
        self.tail = np.flatnonzero((self.sheet > 0) & ~self.pin); self.lie = None; near = self.nearest(self.X0); d, _ = self.above(self.X0, near); self.lie = np.clip(d, .006, .03)
    def nearest(self, X): k = self.at[1]; return np.linalg.norm(X[self.tail][:, None] - X[None, :k], axis=2).argmin(1)
    def above(self, X, near):
        u, d, l, r = (q[near] for q in self.nb); p = X[self.tail] - X[near]; a, b = X[d] - X[u], X[r] - X[l]; n = np.cross(a, b) * self.sign[near][:, None]; n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-12; return (p * n).sum(1), n


def reach(Q, cap):
    a, b, ra, rb = cap[:4]; d = b - a; t = np.clip((Q - a) @ d / max(d @ d, 1e-9), 0, 1); return a + t[:, None] * d, ra + (rb - ra) * t, t


def parts(b, f=1.0):
    """The body under the cloth: tapered capsules, legs and hips first, then the trunk, then six for the arms. Trunk and arms are felt by the mantle alone."""
    out = []; still = b.f.__dict__.setdefault('still', b.f.world(b.f.rest())); size = np.linalg.norm(still[b.f.find('LeftUpLeg')][:3, 3] - still[b.f.find('LeftLeg')][:3, 3]) / .40
    def fixed(joint, step_): i = b.f.find(joint); return (b.w[i] @ np.linalg.inv(still[i]) @ np.append(still[i][:3, 3] + step_, 1))[:3]
    def way(joint): i = b.f.find(joint); return (b.w[i] @ np.linalg.inv(still[i]))[:3, :3]
    for s in ('Left', 'Right'):
        H, K, A = b.at(s + 'UpLeg'), b.at(s + 'Leg'), b.at(s + 'Foot'); heel, ball = fixed(s + 'Foot', [0, -.050 * size, -.045 * f * size]), fixed(s + 'Foot', [0, -.060 * size, .105 * f * size]); out += [(H, K, .086 * size, .068 * size, way(s + 'UpLeg')), (K, A, .068 * size, .056 * size, way(s + 'Leg')), (A, heel, .054 * size, .042 * size, way(s + 'Leg')), (heel, ball, .036 * size, .034 * size, way(s + 'Leg'))]
    out.append((b.at('LeftUpLeg'), b.at('RightUpLeg'), .100 * size, .100 * size, way('Hips')))
    out.append((b.at('Spine'), b.at('Spine2'), .105 * size, .115 * size, way('Spine1')))
    for s in ('Left', 'Right'): A, B, C = b.at(s + 'Arm'), b.at(s + 'ForeArm'), b.at(s + 'Hand'); out += [(A, B, .052 * size, .046 * size, way(s + 'Arm')), (B, C, .046 * size, .040 * size, way(s + 'ForeArm')), (C, C + (C - B) * .72, .038 * size, .028 * size, way(s + 'Hand'))]
    return out


def simulate(net, frames, dt, loops=2, wind=(0, 0, 0), floor=0.0, before=60, sub=SUB, watch=None):
    """`frames`: (for each sheet the matrix that carries its bind pose, capsules, velocity of the body) for each key of a closed clip. Gives the places of the nodes for each key of the
    last loop, with the first quarter melted into what follows the end, so that the clip closes."""
    w = net.w; n = len(frames); put = lambda M: np.concatenate([net.X0[a:b] @ m[:3, :3].T + m[:3, 3] for m, a, b in zip(M, net.at[:-1], net.at[1:])]); net.guards(net.body); net.beds(); X = put(frames[0][0]); V = np.zeros_like(X); many = max(1, int(round(dt / STEP))); h = dt / many / sub; wind = np.asarray(wind, float); out = []; seen = dict(warp=0.0, weft=0.0); legs = len(net.body) - 6; skirt_nodes = net.sheet == 0; both = np.concatenate([skirt_nodes, net.sheet[net.mids[:, 0]] == 0]); W2 = net.W[net.mids[:, 1]]; W1 = net.W[net.mids[:, 0]]
    def advance(X, V, M0, M1, c0, c1, air, k0, k1):
        nonlocal seen
        near = net.nearest(X) if len(net.tail) else None; f = M1[0][:3, 2] / np.linalg.norm(M1[0][[0, 2], 2]); level = np.array([[f[2], 0, -f[0]], [0, 1, 0], [f[0], 0, f[2]]]); turned, bow = net.cut @ level, net.bow @ level; x = X; P0, P1 = put(M0), put(M1)
        for s in range(sub):
            t0, t1 = k0 + (k1 - k0) * s / sub, k0 + (k1 - k0) * (s + 1) / sub; caps = [(a0 + (a1 - a0) * t1, b0 + (b1 - b0) * t1, ra, rb, (a1 - a0) * (t1 - t0), (b1 - b0) * (t1 - t0), g0 + (g1 - g0) * t1) for (a0, b0, ra, rb, g0), (a1, b1, _, _, g1) in zip(c0, c1)]
            N, A = net.normals(x); out_ = N * net.sign[:, None]; rel = air - V; flow = (air * out_).sum(1); share = np.where(flow < 0, w.front, w.lee); vn = (out_ * (air * share[:, None])).sum(1) * np.abs(flow); own = -(V * out_).sum(1); vv = own * np.abs(own) * w.own + vn; met = own + flow * np.where(flow < 0, w.bow, w.wake); vv = np.where(skirt_nodes, vv, met * np.abs(met) * w.own); dv = .5 * w.air * A * vv * net.W * h; lim = np.abs((rel * out_).sum(1)) * .5; dv = np.clip(dv, -lim, lim); V = V + out_ * dv[:, None]; V[:, 1] -= 9.81 * h; V *= 1 - w.loss * h
            old = x; x = x + V * h; x[net.pin] = (P0 + (P1 - P0) * t1)[net.pin]
            for i, j, l, far, cs, cl, cf, wi, wj in net.groups * w.passes:
                d = x[i] - x[j]; m = np.linalg.norm(d, axis=1) + 1e-12; over, less = m - far, m - l; soft = np.isfinite(cf); C = np.where(over > 0, over, np.where((less < 0) | soft, less, 0)); a = np.where(over > 0, cl, np.where(less < 0, cs, cf if soft else 0)) / (h * h); q = (C / ((wi + wj + a) * m))[:, None] * d; x[i] -= q * wi[:, None]; x[j] += q * wj[:, None]
            net.straighten(x, turned, 1 / (h * h)); net.gather(x, bow, 1 / (h * h))
            d = x - x[net.first]; m = np.linalg.norm(d, axis=1) + 1e-12; k = (m > net.long * w.tether) & ~net.pin; x[k] = x[net.first[k]] + d[k] * (net.long[k] * w.tether / m[k])[:, None]
            aside = np.zeros_like(x)
            if near is not None:
                g, nn = net.above(x, near); deep = np.clip(net.lie - g, 0, w.press); wt, ws = net.W[net.tail], net.W[near]; k = deep / (wt + ws + 1e-12); x[net.tail] += nn * (k * wt)[:, None]; aside[net.tail] = nn * (k * wt)[:, None] * .9; np.add.at(x, near, -nn * (k * ws)[:, None] * .5)
            Q = net.samples(x); push = np.zeros_like(Q); calm = np.zeros_like(Q); nq = len(x)
            for c, cap in enumerate(caps):
                if c in w.skip: continue
                on = both | True if c < legs else ~both; p, r, t = reach(Q, cap); d = Q - p
                # Between the hips and the belt is his belly. Without it the two upper rings, dragged over the hips by a leg, would lie down on them and stay there.
                if c == legs - 1: k = 3 * net.S[0].C; d[:k, 1] = np.minimum(d[:k, 1], 0)
                m = np.linalg.norm(d, axis=1) + 1e-12; deep = net.room[c] - m; own = net.out[c] @ cap[6].T; ax = (cap[1] - cap[0]) / (np.linalg.norm(cap[1] - cap[0]) + 1e-12); own = own - (own @ ax)[:, None] * ax; clear = np.linalg.norm(own, axis=1); own /= clear[:, None] + 1e-12; side = np.where(clear > .4, (d * own).sum(1), 1)
                # Cloth that a fast leg has passed comes back to the side that it was cut for.
                lost = (side < 0) & (deep > -.05) & both & (w.feet or c not in (2, 3, 6, 7)); deep = np.where(lost, np.minimum(net.room[c] - side, w.back), deep); d = np.where(lost[:, None], own, d); m = np.where(lost, 1, m)
                if c > legs:   # an arm moves the mantle aside and never up, and what a hand has overtaken goes back in, to the side of the body
                    belt = (caps[legs - 1][0] + caps[legs - 1][1]) / 2; to = (belt - p) * [1, 0, 1]; to /= np.linalg.norm(to, axis=1, keepdims=True) + 1e-9; side = (d * to).sum(1); past = side < 0
                    deep = np.minimum(np.where(past, net.room[c] - side, deep), w.brush) * (np.linalg.norm(Q - p, axis=1) < net.room[c]); d = np.where(past[:, None], to, d * [1, 0, 1] / m[:, None]); m = np.ones(len(d))
                k = on & (deep > 0)
                if k.any():
                    v = d[k] / m[k, None] * deep[k, None]; push[k] += v; Q[k] += v; q0 = np.concatenate([old, (old[net.mids[:, 0]] + old[net.mids[:, 1]]) / 2])[k]; go = Q[k] - q0 - (cap[4] + (cap[5] - cap[4]) * t[k, None]); nv = d[k] / m[k, None]; go -= (go * nv).sum(1, keepdims=True) * nv; g = np.linalg.norm(go, axis=1) + 1e-12; b = -go * np.minimum(w.grip * deep[k] / g, 1)[:, None]; push[k] += b; Q[k] += b
                    # An arm moves the cloth aside, it does not throw it; and what comes back to its side comes without a jerk.
                    calm[k] += v * (.9 if c > legs else w.calm * lost[k, None])
            x = x + push[:nq] * (~net.pin)[:, None]; half = push[nq:]; need = half - (push[net.mids[:, 0]] + push[net.mids[:, 1]]) / 2; need = np.where((need * half).sum(1, keepdims=True) > 0, need, 0); ws = W1 + W2; np.add.at(x, net.mids[:, 0], need * (W1 > 0)[:, None] * w.half); np.add.at(x, net.mids[:, 1], need * (W2 > 0)[:, None] * w.half)
            x[:, 1] = np.where(net.pin, x[:, 1], np.maximum(x[:, 1], floor + .012)); V = (x - old - calm[:nq] - aside) / h; V[net.pin] = 0
        return x, V
    M, caps, go = frames[0]
    H = M[0]; first = [(H[:3, :3] @ a + H[:3, 3], H[:3, :3] @ b + H[:3, 3], ra, rb, H[:3, :3] @ g) for a, b, ra, rb, g in net.body]
    for q in range(before): X, V = advance(X, V, M, M, first, caps, np.zeros(3), min(1, 2 * q / before), min(1, 2 * (q + 1) / before))
    more = n // 4 if loops > 1 else 0
    for k in range(n * loops + more):
        i = k % n; M1, c1, go = frames[i]; M0, c0, _ = frames[(k - 1) % n] if k else frames[0]
        for s in range(many): X, V = advance(X, V, M0, M1, c0, c1, wind - go, s / many, (s + 1) / many)
        if watch: watch(k // n, i, X)
        if k >= n * (loops - 1): out.append(X.copy())
    out = np.array(out)
    for i in range(more): t = step(i, 0, more); out[i] = out[n + i] * (1 - t) + out[i] * t
    return out[:n]


def strain(net, X):
    """Largest stretch of the threads: down the cloth, and around it beyond the pleats."""
    out = [0.0, 0.0]; i, j = net.warp.T; out[0] = float((np.linalg.norm(X[i] - X[j], axis=1) / np.linalg.norm(net.X0[i] - net.X0[j], axis=1)).max() - 1); r = net.nb[3]; k = np.flatnonzero((r != np.arange(len(r))) & ~net.pin); more = np.concatenate([np.repeat(net.pleat(s), s.C) for s in net.S])[k]; full = np.linalg.norm(X[k] - X[r[k]], axis=1) / np.linalg.norm(net.X0[k] - net.X0[r[k]], axis=1); out[1] = float((full / (1 + more)).max() - 1); return out + [float(full.max() - 1)]


def turns(net, X):
    """How each node is turned against the bind pose."""
    def frame(Y): u, d, l, r = net.nb; a = Y[u] - Y[d]; b = Y[r] - Y[l]; n = np.cross(a, b) * net.sign[:, None]; n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-12; a /= np.linalg.norm(a, axis=1, keepdims=True) + 1e-12; return np.stack([np.cross(a, n), a, n], 2)
    return np.einsum('nij,nkj->nik', frame(X), frame(net.X0))


# ---------------------------------------------------------------- keys

EVERY = dict(walk=2, run=1, haul=2, talk=5, idle=6)


def keys(net, slots, fig, bodies, X, times, seconds, every=1):
    """Tracks of place and turn for the joints of the net. `slots`: for each sheet its nodes in the file, row by row from the first free one, and the joint that carries it."""
    pick = np.arange(0, len(times), every); T = np.append(np.asarray(times)[pick], seconds); out = []; still = fig.world(fig.rest())
    for q, s in enumerate(net.S):
        a = net.at[q] + s.C; ids, above = slots[s.name]; t, r = np.zeros((len(pick), len(ids), 3)), np.zeros((len(pick), len(ids), 4)); base = qinv(turn_of(still[above]))
        for i, k in enumerate(pick):
            back = np.linalg.inv(bodies[k].w[above]); t[i] = X[k][a:net.at[q + 1]] @ back[:3, :3].T + back[:3, 3]; R = turns(net, X[k])[a:net.at[q + 1]]; up = qinv(turn_of(bodies[k].w[above])); r[i] = np.stack([unit(qmul(up, turn_of(np.block([[m, np.zeros((3, 1))], [np.zeros((1, 3)), np.ones((1, 1))]])))) for m in R])
        for i in range(1, len(pick)): r[i] *= np.where((r[i] * r[i - 1]).sum(1) < 0, -1, 1)[:, None]
        t, r = np.concatenate([t, t[:1]]), np.concatenate([r, r[:1] * np.where((r[0] * r[-1]).sum(1) < 0, -1, 1)[:, None]])
        for n, i in enumerate(ids): out += [(i, 'translation', T, t[:, n], 'LINEAR'), (i, 'rotation', T, r[:, n], 'LINEAR')]
    return out
