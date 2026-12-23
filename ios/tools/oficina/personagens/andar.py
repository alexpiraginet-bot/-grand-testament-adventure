"""Clips with the bearing that Alex asked for: a long spine, an open chest, shoulders back and low, a level chin, knees that carry him almost straight.
The swing of the old walk stays; what changes is the pose around which it swings. Skirt, mantle, sleeves and hair are simulated against the moving legs."""
import numpy as np
import figura
from figura import around, between, qinv, qmul, qturn, slerp, unit
from ossos import CHAINS, LINKS, turn_of
from malha import step

SPINE = ('Spine', 'Spine1', 'Spine2', 'Neck', 'Head')


class Body:
    """A pose that is worked on in metres and in the axes of the figure. `fig` already has the new joints."""
    def __init__(self, fig, pose): self.f, self.pose = fig, {k: tuple(np.array(x) for x in v) for k, v in pose.items()}; self.refresh()
    def refresh(self): self.w = self.f.world(self.pose); return self
    def at(self, name): return self.w[self.f.find(name)][:3, 3].copy()
    def turn(self, name): return turn_of(self.w[self.f.find(name)])
    def set_turn(self, name, q):
        """Turn in the world."""
        i = self.f.find(name); t, r, s = self.pose[i]; self.pose[i] = (t, unit(qmul(qinv(turn_of(self.w[self.f.parent[i]])), q)), s); self.refresh()
    def by(self, name, axis, degrees): self.set_turn(name, qmul(around(np.array(axis, float), np.radians(degrees)), self.turn(name)))
    def move(self, name, p): i = self.f.find(name); m = np.linalg.inv(self.w[self.f.parent[i]]); t, r, s = self.pose[i]; self.pose[i] = ((m @ np.append(p, 1))[:3], r, s); self.refresh()
    def limb(self, a, b, c, target, pole, last=None):
        """Two bones reach a place. `last` is the turn of the third in the world."""
        A, B, C = self.at(a), self.at(b), self.at(c); l1, l2 = np.linalg.norm(B - A), np.linalg.norm(C - B); last = self.turn(c) if last is None else last; d = target - A; L = np.clip(np.linalg.norm(d), abs(l1 - l2) + .01, (l1 + l2) * .99995); d = unit(d); target = A + d * L; h = (l1 * l1 - l2 * l2 + L * L) / (2 * L); p = np.asarray(pole, float) - d * (np.asarray(pole, float) @ d); K = A + d * h + unit(p) * np.sqrt(max(l1 * l1 - h * h, 0))
        self.set_turn(a, qmul(between(B - A, K - A), self.turn(a))); B, C = self.at(b), self.at(c); self.set_turn(b, qmul(between(C - B, target - B), self.turn(b))); self.set_turn(c, last)


def tall(b, f):
    """On top of the bind pose, which already stands well: shoulders a little back and down, the neck over them, the chin level."""
    head = b.turn('Head')
    for s, k in (('Left', 1), ('Right', -1)): b.by(s + 'Shoulder', (0, 1, 0), -3.5 * k * f); b.by(s + 'Shoulder', (0, 0, 1), -1.5 * k)
    b.by('Neck', (1, 0, 0), -4.5 * f); b.set_turn('Head', head)


def looped(v, width):
    """Gaussian over a closed row."""
    n = len(v); k = np.minimum(np.arange(n), n - np.arange(n)); g = np.exp(-.5 * (k / width) ** 2); g /= g.sum(); return np.real(np.fft.ifft(np.fft.fft(v) * np.fft.fft(g)))


def walk(fig, clip, f, keys=70, lift=.9983):
    """The old steps under a new carriage. Gives a pose for each key; the last is the first again."""
    end = fig.length(clip); times = np.linspace(0, end, keys, endpoint=False); old = [Body(fig, fig.at(clip, t)) for t in times]; rest = fig.rest(); ids = {n: fig.find(n) for n in ('Hips', 'LeftShoulder', 'RightShoulder') + SPINE}
    mean = {n: None for n in ids}
    for n, i in ids.items():
        q = np.stack([o.pose[i][1] for o in old]); q *= np.sign((q * q[0]).sum(1, keepdims=True)); mean[n] = unit(q.mean(0))
    hips = np.stack([o.at('Hips') for o in old]); feet = {s: np.stack([o.at(s + 'Foot') for o in old]) for s in ('Left', 'Right')}; stand = np.stack([(feet['Left'] + feet['Right']) / 2]).mean((0, 1)); out = []
    base = Body(fig, rest); down = -.012
    for o in old:
        b = Body(fig, o.pose)
        for n, i in ids.items():
            t, r, s = rest[i]; swing = qmul(qinv(mean[n]), o.pose[i][1]); swing = slerp(np.array([0, 0, 0, 1.0]), swing, dict(Head=.45, Neck=.6).get(n, .9)); b.pose[i] = (o.pose[i][0] if n == 'Hips' else t, unit(qmul(r, swing)), s)
        b.refresh()
        tall(b, f)
        for s in ('Left', 'Right'):
            for n in ('Arm', 'ForeArm', 'Hand'): b.set_turn(s + n, o.turn(s + n))
        out.append(b)
    # The hips as high as the leg that carries allows.
    legs = {s: np.linalg.norm(old[0].at(s + 'UpLeg') - old[0].at(s + 'Leg')) + np.linalg.norm(old[0].at(s + 'Leg') - old[0].at(s + 'Foot')) for s in ('Left', 'Right')}; high = np.full(keys, 9.0); drop = {s: np.stack([b.at(s + 'UpLeg') - b.at('Hips') for b in out]) for s in legs}; center = np.array([stand[0], 0, stand[2] + .004 * f]); side = hips - hips.mean(0)
    for s, L in legs.items():
        hx = center + side * [1, 0, 1] + drop[s]; d = feet[s] - hx; high = np.minimum(high, feet[s][:, 1] + np.sqrt(np.maximum((L * lift) ** 2 - d[:, 0] ** 2 - d[:, 2] ** 2, .01)) - drop[s][:, 1])
    y = high.copy()
    for w in (5, 4, 3): y = looped(np.minimum(y, high), w)
    y -= max((y - high).max(), 0) * .6
    for i, (b, o) in enumerate(zip(out, old)):
        p = center + side[i] * [1, 0, 1]; p[1] = y[i]; b.move('Hips', p)
        for s in ('Left', 'Right'): H, K, A = o.at(s + 'UpLeg'), o.at(s + 'Leg'), o.at(s + 'Foot'); pole = K - (H + A) / 2; pole = unit(pole) + np.array([0, 0, .8 * f]); toe = o.turn(s + 'Foot'); b.limb(s + 'UpLeg', s + 'Leg', s + 'Foot', A, pole, toe)
    return times, out


def kept(fig, clip, pace=25):
    """A clip of the file as it is, on even keys: friends keep their own walk and their own rest."""
    end = fig.length(clip); times = np.linspace(0, end, max(8, int(round(end * pace))), endpoint=False); return times, [Body(fig, fig.at(clip, t)) for t in times]


def ankles(body, f, spread):
    """Both feet flat, side by side, as the bind pose has them."""
    out = {}
    for s, k in (('Left', 1), ('Right', -1)): a = body.at(s + 'Foot'); a[0] = spread * k + a[0] * 0; out[s] = (a, body.turn(s + 'Foot'))
    return out


def stand(fig, times, walking, f, arms=None):
    """Feet under the hips, knees soft but long, arms at rest where the walk has its middle."""
    b = Body(fig, fig.rest()); x = np.mean([abs(w.at('LeftFoot')[0] - w.at('RightFoot')[0]) for w in walking]) / 2 + .018; feet = ankles(b, f, x); L = np.linalg.norm(b.at('LeftUpLeg') - b.at('LeftLeg')) + np.linalg.norm(b.at('LeftLeg') - b.at('LeftFoot')); m = (b.at('LeftUpLeg') + b.at('RightUpLeg')) / 2; hip = b.at('Hips'); zfoot = (feet['Left'][0][2] + feet['Right'][0][2]) / 2
    y = feet['Left'][0][1] + np.sqrt((L * .9990) ** 2 - (abs(b.at('LeftUpLeg')[0] - m[0]) - x) ** 2) - (m - hip)[1]; b.move('Hips', [hip[0], y, zfoot + .030 * f + (hip - m)[2]])
    tall(b, f)
    for s in ('Left', 'Right'):
        a, t = feet[s]; a = a + [0, 0, (.018 if s == 'Left' else -.018) * f]; b.limb(s + 'UpLeg', s + 'Leg', s + 'Foot', a, (0, 0, f), t)
        for n in ('Arm', 'ForeArm', 'Hand'):
            q = np.stack([w.turn(s + n) for w in walking]); q *= np.sign((q * q[0]).sum(1, keepdims=True)); b.set_turn(s + n, unit(q.mean(0)))
    return b


def idle(fig, base, f, seconds=6.0, keys=60):
    """Breath, and the weight that goes from one foot to the other."""
    out = []; feet = {s: (base.at(s + 'Foot'), base.turn(s + 'Foot')) for s in ('Left', 'Right')}; hip = base.at('Hips'); arms = {s + n: base.turn(s + n) for s in ('Left', 'Right') for n in ('Arm', 'ForeArm', 'Hand')}
    for i in range(keys):
        a = 2 * np.pi * i / keys; breath = np.sin(a * 2); b = Body(fig, base.pose); b.move('Hips', hip + [.006 * np.sin(a), -.0006 - .0006 * np.cos(2 * a), 0]); b.by('Spine', (0, 0, 1), -.35 * np.sin(a)); b.by('Spine1', (1, 0, 0), -.35 * breath * f); b.by('Spine2', (1, 0, 0), -.45 * breath * f); b.by('Neck', (1, 0, 0), .5 * breath * f); b.by('Head', (0, 1, 0), 1.3 * np.sin(a + .6)); b.by('Head', (1, 0, 0), .35 * np.sin(a * 2 + .5) * f)
        for s, k in (('Left', 1), ('Right', -1)):
            b.by(s + 'Shoulder', (0, 0, 1), .5 * breath * k)
            for n in ('Arm', 'ForeArm', 'Hand'): b.set_turn(s + n, arms[s + n])
            b.by(s + 'Arm', (0, 0, 1), .5 * breath * k); b.limb(s + 'UpLeg', s + 'Leg', s + 'Foot', feet[s][0], (0, 0, f), feet[s][1])
        out.append(b)
    return np.linspace(0, seconds, keys, endpoint=False), out


def run(fig, base, f, seconds=.74, keys=37):
    """A steady run of a man in a long robe: short flight, hands low, the head still."""
    out = []; hip = base.at('Hips'); feet = {s: (base.at(s + 'Foot'), base.turn(s + 'Foot')) for s in ('Left', 'Right')}; ground = feet['Left'][0][1]; reach = .36
    for i in range(keys):
        p = i / keys; b = Body(fig, base.pose); b.move('Hips', hip + [0, -.030 + .026 * np.cos(4 * np.pi * (p - .34)), .02 * f]); b.by('Hips', (0, 1, 0), 5 * np.cos(2 * np.pi * (p - .02)) * f); b.by('Spine', (1, 0, 0), 4.5 * f); b.by('Spine1', (0, 1, 0), -6 * np.cos(2 * np.pi * (p - .02)) * f); b.by('Spine2', (0, 1, 0), -4 * np.cos(2 * np.pi * (p - .02)) * f); b.by('Spine2', (1, 0, 0), 1.5 * f); b.set_turn('Neck', base.turn('Neck')); b.set_turn('Head', base.turn('Head'))
        for s, k, off in (('Right', -1, 0.0), ('Left', 1, .5)):
            q = (p + off) % 1; carry = .36; x = feet[s][0][0] * .72
            if q < carry: t = q / carry; z = reach * .92 - t * reach * 2.02; y = ground + .105 * max(t - .62, 0) ** 1.3 / .38 ** 1.3; pitch = -12 * (1 - t) ** 3 + 46 * step(t, .55, 1)
            else: t = (q - carry) / (1 - carry); e = t * t * (3 - 2 * t); z = -reach * 1.10 + e * reach * 2.02; y = ground + .105 * (1 - t) + .30 * np.sin(np.pi * t) ** 1.2 * (1 - .35 * t); pitch = 46 + 26 * np.sin(np.pi * min(t * 1.6, 1)) - (46 + 12) * step(t, .15, .95)
            b.limb(s + 'UpLeg', s + 'Leg', s + 'Foot', np.array([x, y, hip[2] + z * f]), (0, .1, f), qmul(around(np.array([1.0, 0, 0]), np.radians(pitch) * f), feet[s][1]))
            swing = np.cos(2 * np.pi * (q - .02)); A = b.at(s + 'Arm'); up = np.linalg.norm(b.at(s + 'Arm') - b.at(s + 'ForeArm')); h = A + [k * (.085 - .05 * max(-swing, 0)), -.30 + .06 * max(-swing, 0), (.13 - .20 * swing) * f]; b.limb(s + 'Arm', s + 'ForeArm', s + 'Hand', h, (k * .5, -.35, -f)); d = unit(b.at(s + 'Hand') - b.at(s + 'ForeArm')); o = base; d0 = unit(o.at(s + 'Hand') - o.at(s + 'ForeArm')); b.set_turn(s + 'Hand', qmul(between(d0, d), o.turn(s + 'Hand')))
        out.append(b)
    return np.linspace(0, seconds, keys, endpoint=False), out


def hold(b, base, s, target, pole, roll=0):
    """The hand goes to a place and lies in line with the forearm."""
    b.limb(s + 'Arm', s + 'ForeArm', s + 'Hand', target, pole); d0, d = unit(base.at(s + 'Hand') - base.at(s + 'ForeArm')), unit(b.at(s + 'Hand') - b.at(s + 'ForeArm')); q = qmul(between(d0, d), base.turn(s + 'Hand')); b.set_turn(s + 'Hand', qmul(around(d, np.radians(roll)), q))


def talk(fig, base, f, seconds=5.0, keys=75):
    """He speaks standing: the right hand opens twice, the head goes with the words."""
    t0, still = idle(fig, base, f, seconds, keys); out = []
    for i, b in enumerate(still):
        p = i / keys; g = step(p, .04, .22) * step(-p, -.96, -.74); beat = np.sin(2 * np.pi * p * 3) * g; A = b.at('RightArm'); rest = b.at('RightHand'); aim = A + [-.05 - .05 * beat, -.27 + .035 * beat, (.34 + .03 * np.sin(2 * np.pi * p * 2)) * f]; hold(b, base, 'Right', rest * (1 - g) + aim * g, (-.45, -.6, -.5 * f), -62 * g); L = b.at('LeftHand'); hold(b, base, 'Left', L + np.array([-.01, .035, .06 * f]) * g, (.4, -.5, -.6 * f), 12 * g); b.by('Head', (1, 0, 0), (1.6 * np.sin(2 * np.pi * p * 4) * g) * f); b.by('Head', (0, 1, 0), 2.4 * np.sin(2 * np.pi * p * 2) * g); b.by('Spine2', (0, 1, 0), -1.6 * g); out.append(b)
    return t0, out


def haul(fig, base, f, seconds=2.4, keys=60):
    """Hand over hand on a net: one pulls to the hip while the other takes hold in front. Back long, the legs do the work."""
    out = []; hip = base.at('Hips'); feet = {s: (base.at(s + 'Foot') + [(.05 if s == 'Left' else -.05), 0, (.16 if s == 'Left' else -.14) * f], base.turn(s + 'Foot')) for s in ('Left', 'Right')}
    for i in range(keys):
        p = i / keys; w = np.sin(2 * np.pi * p); b = Body(fig, base.pose); b.move('Hips', hip + [0, -.085 - .012 * np.cos(4 * np.pi * p), (-.03 - .03 * np.cos(4 * np.pi * p)) * f]); b.by('Hips', (0, 1, 0), 5 * w * f); b.by('Spine', (1, 0, 0), (9 + 3 * np.cos(4 * np.pi * p)) * f); b.by('Spine1', (0, 1, 0), 7 * w * f); b.by('Spine2', (0, 1, 0), 5 * w * f); b.set_turn('Neck', base.turn('Neck')); b.set_turn('Head', base.turn('Head')); b.by('Head', (1, 0, 0), 9 * f)
        for s, k, off in (('Left', 1, 0.0), ('Right', -1, .5)):
            b.limb(s + 'UpLeg', s + 'Leg', s + 'Foot', feet[s][0], (k * .25, 0, f), feet[s][1]); q = (p + off) % 1; t = q / .58 if q < .58 else (q - .58) / .42; e = t * t * (3 - 2 * t); far, close = np.array([k * .055, .93, .50 * f]), np.array([k * .15, .98, .16 * f]); arc = 0 if q < .58 else .09 * np.sin(np.pi * t); a, c = (far, close) if q < .58 else (close, far); h = a + (c - a) * e + [k * arc * .5, arc, 0]; h[2] += hip[2]; hold(b, base, s, h, (k * .7, -.5, -.6 * f), -25 * k)
        out.append(b)
    return np.linspace(0, seconds, keys, endpoint=False), out


# ---- cloth

def lap(X, rest, body, M):
    """Where the skirt lies when a thigh is raised, and how much it is (0…1). On a seat it does not hang from the belt any more: it goes along the thighs and falls from the knees."""
    side = np.clip((X[..., 0] - X[..., 0].mean(1, keepdims=True)) / (np.ptp(X[..., 0], axis=1)[:, None] / 2 + 1e-9), -1, 1); out = np.zeros_like(X); high = 0.0; hips = turn_of(M)
    for s, o in (('Left', 'Right'), ('Right', 'Left')):
        k = 1 if rest.at(s + 'UpLeg')[0] > rest.at(o + 'UpLeg')[0] else -1; h0, k0, a0 = (rest.at(s + n) for n in ('UpLeg', 'Leg', 'Foot')); h, n, a = (body.at(s + n) for n in ('UpLeg', 'Leg', 'Foot')); down = qturn(hips, unit(k0 - h0)); thigh, shin = unit(n - h), unit(a - n); high = max(high, float(step(np.degrees(np.arccos(np.clip(down @ thigh, -1, 1))), 42, 72)))
        A, B = (figura.matrix(np.zeros(3), qmul(between(qturn(hips, unit(v)), w), hips), np.ones(3))[:3, :3] for v, w in ((k0 - h0, thigh), (a0 - k0, shin))); u = step(-X[..., 1], -(k0[1] + .07), -(k0[1] - .07))[..., None]
        out += ((h + (X - h0) @ A.T) * (1 - u) + (n + (X - k0) @ B.T) * u) * step(side * k, -.55, .55)[..., None]
    lead = np.clip((X[0, 0, 1] - X[..., 1]) / .10, 0, 1)[..., None]; return (X @ M[:3, :3].T + M[:3, 3]) * (1 - lead) + out * lead, high


class Skirt:
    """`open`: how much wider than its outline the folds let the cloth become. The skirt as a net of 32 × 14 places, held at the belt, against the legs (Müller's position-based cloth; the same numbers on every machine)."""
    def __init__(self, tops, rest, inside, open=1.0): self.open = open; self.X0 = rest; self.R, self.C = rest.shape[:2]; self.inside = inside
    def go(self, frames, dt, warm=2, sub=10, damp=.985, wind=None):
        """`frames`: for each moment the matrix of the hips against the bind pose and the capsules (a, b, ra, rb). Closed: runs `warm` rounds before the one it keeps."""
        X = self.X0; R, C = self.R, self.C; put = lambda M: X @ M[:3, :3].T + M[:3, 3]; x = put(frames[0][0]).copy(); v = np.zeros_like(x); up = np.linalg.norm(X[1:] - X[:-1], axis=2); side = np.linalg.norm(np.roll(X, -1, 1) - X, axis=2); dia = np.linalg.norm(np.roll(X, -1, 1)[1:] - X[:-1], axis=2); far = np.linalg.norm(X[2:] - X[:-2], axis=2); keep = np.linspace(1, 0, R)[:, None] ** 2.2; n = len(frames); h = dt / sub; out = []; free = np.ones((R, 1, 1)); free[0] = 0
        def pull(i, j, L, wi, wj, k, only=0):
            d = x[j] - x[i]; l = np.linalg.norm(d, axis=-1, keepdims=True) + 1e-9; e = l - L[..., None]
            if only: e = np.maximum(e, 0)
            q = d / l * e * k / (wi + wj + 1e-9); x[i] += q * wi; x[j] -= q * wj
        cols = np.arange(C); nxt = (cols + 1) % C
        for f in range(n * (warm + 1)):
            (M0, c0, g0, l0), (M1, c1, g1, l1) = frames[(f - 1) % n] if f else frames[0], frames[f % n]
            for s in range(1, sub + 1):
                t = s / sub; M = M0 * (1 - t) + M1 * t; caps = [(a0 * (1 - t) + a1 * t, b0 * (1 - t) + b1 * t, ra, rb, R0 * (1 - t) + R1 * t) for (a0, b0, ra, rb, R0), (a1, b1, _, _, R1) in zip(c0, c1)]; goal = put(M); on = l0 * (1 - t) + l1 * t; aim = goal * (1 - on) + (g0 * (1 - t) + g1 * t) * on; old = x.copy(); v[..., 1] -= 9.81 * h; v *= damp ** (h * 600 / sub * .6); x = x + v * h * free; x[0] = goal[0]
                x += (aim - x) * (keep[..., None] * .05 * (1 - on) + .35 * on) * free
                for _ in range(3):
                    for o in (0, 1): i = np.arange(o, R - 1, 2); pull((i[:, None], cols), (i[:, None] + 1, cols), up[i], free[i], free[i + 1], .95)
                    for o in (0, 1): c = cols[o::2]; r = np.arange(1, R)[:, None]; pull((r, c), (r, nxt[c]), side[1:, c] * self.open, .5, .5, .5, self.open > 1)
                    for o in (0, 1): i = np.arange(o, R - 1, 2); pull((i[:, None], cols), (i[:, None] + 1, nxt), dia[i], free[i], free[i + 1], .15 if self.open == 1 else .04)
                    for o in (0, 1, 2): i = np.arange(o, R - 2, 3); pull((i[:, None], cols), (i[:, None] + 2, cols), far[i], free[i], free[i + 2], .12)
                    for cap, own in zip(caps, self.inside): x += off(x, cap, own) * free
                v = (x - old) / h; v *= np.minimum(1, 6 / (np.linalg.norm(v, axis=2, keepdims=True) + 1e-9))
            if f >= n * warm: out.append(x.copy())
        return out


def capsules(b, f, grow=.018):
    """Thigh, calf and heel of each leg under the cloth: the heel of the foot that leaves the ground is what a long robe touches first."""
    out = []; still = b.f.__dict__.setdefault('still', b.f.world(b.f.rest()))
    for s in ('Left', 'Right'):
        i = b.f.find(s + 'Foot'); H, K, A = b.at(s + 'UpLeg'), b.at(s + 'Leg'), b.at(s + 'Foot'); heel = (b.w[i] @ np.linalg.inv(still[i]) @ np.append(still[i][:3, 3] + [0, -.050, -.045 * f], 1))[:3]
        R = [m / np.cbrt(np.linalg.det(m)) for q in ('UpLeg', 'Leg', 'Foot') for m in [(b.w[b.f.find(s + q)] @ np.linalg.inv(still[b.f.find(s + q)]))[:3, :3]]]
        out += [(H, K, .088 + grow, .062 + grow, R[0]), (K, A, .062 + grow, .048 + grow, R[1]), (A, heel, .048 + grow, .038 + grow, R[2])]
    return out


def sides(X, caps):
    """On which side of each part of the legs each place of the cloth was made to lie, how near, and whether along it at all."""
    out = []
    for a, b, _, _, _ in caps: d = b - a; L = np.linalg.norm(d); d = d / L; t = (X - a) @ d; q = X - a - np.clip(t, 0, L)[..., None] * d; flat = X - a - t[..., None] * d; out.append((flat / (np.linalg.norm(flat, axis=-1, keepdims=True) + 1e-9), np.linalg.norm(q, axis=-1), np.abs(t - L / 2) < L / 2 + .07))
    return out


def off(x, cap, side, clear=0.0, most=.06):
    """What each place needs to leave a part of the leg: straight out on its own side, from however deep. A calf that kicks up lifts the cloth behind it."""
    a, b, ra, rb, R = cap; o, room, along = side; d = b - a; t = np.clip(((x - a) @ d) / (d @ d), 0, 1); q = x - (a + t[..., None] * d); r = np.minimum(ra + (rb - ra) * t, room) + clear; l = np.linalg.norm(q, axis=-1); o = o @ R.T; o = o / (np.linalg.norm(o, axis=-1, keepdims=True) + 1e-9); up = (q * o).sum(-1); high = r * r - (l * l - up * up)
    need = np.where((high > 0) & (l < .6), np.clip(np.sqrt(np.maximum(high, 0)) - up, 0, most), 0); return np.where(along[..., None], o * need[..., None], q / (l[..., None] + 1e-9) * np.maximum(r - l, 0)[..., None])


def dress(e, fig, tree, clips, P, W, f):
    """Turns of all hanging joints for every pose of every clip: {clip: {joint: (n, 4)}}, as they stand in the world."""
    import ossos
    cloth = W[:, 2:5].sum(1); rows, mid, ring = ossos.skirt(P, cloth, e); R, C = 14, 32; ys = np.linspace(e.belt - .035, e.hem, R); X = np.zeros((R, C, 3))
    for r, y in enumerate(ys):
        m = [np.interp(-y, -rows, mid[:, i]) for i in (0, 1)]; q = np.array([np.interp(-y, -rows, ring[:, i]) for i in range(C)])
        for c in range(C): a = c * 2 * np.pi / C; X[r, c] = [m[0] + np.sin(a) * q[c], y, m[1] + np.cos(a) * q[c] * f]
    rest = Body(fig, fig.rest()); H0 = np.linalg.inv(rest.w[fig.find('Hips')]); net = Skirt(None, X, sides(X, capsules(rest, f)), getattr(e, 'open', 1.0)); long = (e.belt - e.hem) / .915; drops = getattr(e, 'drops', [e.belt - .035, e.belt - .30 * long, e.belt - .60 * long, e.hem]); pick = [int(np.argmin(np.abs(ys - d))) for d in drops]; out = {}
    for name, (times, poses) in clips.items():
        dt = (times[1] - times[0]); n = len(times); many = max(1, int(round(dt * 60))); frames = [(m, capsules(b, f), *lap(X, rest, b, m)) for b in poses for m in [b.w[fig.find('Hips')] @ H0]]; sim = net.go(frames, dt, warm=2 if times[-1] < 4 else 1, sub=max(4, int(round(dt * 240)))); turns = {}
        fitted = hasattr(e, 'pivots') and fit(e, X, frames, sim, turns, net.inside)
        for c in range(0 if fitted else CHAINS):
            k = c * 4 + 2; ks = [(k + d) % C for d in (-1, 0, 1)]; r0 = X[:, ks].mean(1)
            for l in range(LINKS):
                q = []
                for i, x in enumerate(sim): hips = turn_of(frames[i][0]); p = x[:, ks].mean(1); d0, d1 = qturn(hips, r0[pick[l + 1]] - r0[pick[l]]), p[pick[l + 1]] - p[pick[l]]; q.append(qmul(between(d0, d1), hips))
                turns[f'cloth_tunic_{c:02d}_{l}'] = np.stack(q)
        panel = getattr(e, 'panels', {})   # ends of the mantle that lie on the skirt go with the net under them
        for tag, (a, places) in panel.items():
            ks = [int(round(a / (2 * np.pi) * C)) % C]; ks = [(ks[0] + d) % C for d in (-3, -2, -1, 0, 1, 2, 3)]; r0 = X[:, ks].mean(1); rowsat = [int(np.argmin(np.abs(ys - h))) for h in places]; rowsat = [max(i, k) for k, i in enumerate(rowsat)]
            for l in range(LINKS):
                lo, hi = rowsat[l], max(rowsat[l + 1], rowsat[l] + 1); q = []
                for i, x in enumerate(sim): hips = turn_of(frames[i][0]); p = x[:, ks].mean(1); q.append(qmul(between(qturn(hips, r0[hi] - r0[lo]), p[hi] - p[lo]), hips))
                turns[f'cloth_mantle_{tag}_{l}'] = np.stack(q)
        hangs = [(n, p) for n, p in tree.names.items() if n.startswith(('cloth_mantle', 'cloth_sleeve', 'hair_')) and n not in turns]; swing(fig, tree, poses, dt, hangs, turns, f); out[name] = turns
    return out


def fit(e, X, frames, sim, turns, inside, rounds=30, clear=.006):
    """The chains against the simulated net. First each link looks where its part of the net goes, seen from where its joint really is. Then, as long as cloth lies
    inside a leg, the links that carry that place turn until it is out. Changes `sim` into what the chains can show."""
    R, C = X.shape[:2]; flat = X.reshape(-1, 3); w = e.share(flat); piv = e.pivots; lead = np.clip((X[0, 0, 1] - flat[:, 1]) / .14, 0, 1)[:, None]; own = lead[:, None] * w; below = own[:, :, ::-1].cumsum(2)[:, :, ::-1]; zone = w * np.array([.6, .8, 1.0]); got = []; left = 0.0; inside = [(o.reshape(-1, 3), room.ravel(), along.ravel()) for o, room, along in inside]
    for l in range(LINKS): zone[:, :, l] *= np.maximum(piv[0, l, 1] - flat[:, 1], 0)[:, None]
    rel = flat[:, None, None] - piv[None]
    def show(Q, M):
        A = np.stack([[figura.matrix(np.zeros(3), Q[c, l], np.ones(3))[:3, :3] for l in range(LINKS)] for c in range(CHAINS)]); at = np.zeros((CHAINS, LINKS, 3)); at[:, 0] = piv[:, 0] @ M[:3, :3].T + M[:3, 3]
        for l in range(1, LINKS): at[:, l] = at[:, l - 1] + np.einsum('cij,cj->ci', A[:, l - 1], piv[:, l] - piv[:, l - 1])
        return (flat @ M[:3, :3].T + M[:3, 3]) * (1 - lead) + (own[..., None] * (np.einsum('clij,vclj->vcli', A, rel) + at)).sum((1, 2)), at
    for i, x in enumerate(sim):
        M, caps, _, on = frames[i]; hips = turn_of(M); goal = x.reshape(-1, 3); best = None; Q = np.zeros((CHAINS, LINKS, 4)); at = piv[:, 0] @ M[:3, :3].T + M[:3, 3]
        for c in range(CHAINS):
            a = at[c]
            for l in range(LINKS):
                k = zone[:, c, l]; q = qmul(between(qturn(hips, (k @ rel[:, c, l]) / k.sum()), (k @ (goal - a)) / k.sum()), hips); Q[c, l] = q
                if l + 1 < LINKS: a = a + figura.matrix(np.zeros(3), q, np.ones(3))[:3, :3] @ (piv[c, l + 1] - piv[c, l])
        for turn in range(rounds):
            out, at = show(Q, M); push = np.zeros_like(out)
            shins = np.zeros(len(out), bool)
            for j, cap in enumerate(caps): v = off(out, cap, inside[j], clear, .25) * (1 if j % 3 else .5); more = np.linalg.norm(v, axis=1) > np.linalg.norm(push, axis=1); push = np.where(more[:, None], v, push); shins = np.where(more, j % 3 > 0, shins)
            push *= lead > .5; deep = np.linalg.norm(push, axis=1); seen = (deep * shins).max()   # the shins are there to be seen, the thighs only give the shape
            off = (goal - out) * (deep < 1e-9)[:, None]; cost = 3 * seen + deep.max() + .5 * on * np.linalg.norm(goal - out, axis=1).mean()
            if best is None or cost < best[0]: best = (cost, Q.copy(), seen)
            if deep.max() < .002: break
            need = push + off * .3 * on; much = np.where(deep > 0, .02 * on + deep, .004 * on) * np.where(shins, 3, 1)   # hanging cloth only leaves the legs; on a seat it also keeps to the net
            for c in range(CHAINS):
                for l in range(LINKS):
                    k = below[:, c, l] * much; r = out - at[c, l]; turnby = 1.3 * (k[:, None] * np.cross(r, need)).sum(0) / ((k * (r * r).sum(1)).sum() + 1e-9) / (1 + l * .3); n = np.linalg.norm(turnby)
                    if n < 1e-6: continue
                    q = around(turnby / n, min(n, .2))
                    for m in range(l, LINKS): Q[c, m] = unit(qmul(q, Q[c, m]))
        Q = best[1]; left = max(left, best[2]); got.append(Q); sim[i] = show(Q, M)[0].reshape(R, C, 3)
    got = np.stack(got)
    # One frame does not jump against the next.
    for k in range(1, len(got)): got[k] *= np.where((got[k] * got[k - 1]).sum(-1, keepdims=True) < 0, -1, 1)
    print('PANO fundo que sobra na canela mm', round(left * 1000, 1))
    for c in range(CHAINS):
        for l in range(LINKS): turns[f'cloth_tunic_{c:02d}_{l}'] = got[:, c, l]
    return True


def swing(fig, tree, poses, dt, hangs, turns, f):
    """Single weights on a string for mantle, sleeves and hair: they lag behind and come back."""
    kids = {}; rest = Body(fig, fig.rest())
    for n, i in hangs: p = fig.nodes[fig.parent[i]]['name']; kids[n] = p
    for n, i in hangs:
        length, stiff, damp, heavy = (.16, 60, 7, 1.0) if 'mantle' in n else (.14, 90, 8, 1.0) if 'sleeve' in n else (.08, 160, 12, .35); parent = kids[n].replace('mixamorig:', ''); own = rest.w[i][:3, 3]; child = [m for m, p in kids.items() if p == n]
        d0 = unit(rest.w[tree.names[child[0]]][:3, 3] - own) if child else (np.array([0, -1.0, 0]) if 'sleeve' not in n or 'ForeArm' in parent else unit(rest.at(parent.replace('Arm', 'ForeArm') if 'ForeArm' not in parent else parent) - own)); lead = turns[parent] if parent in turns else np.stack([b.turn(parent) for b in poses]); r0 = rest.turn(parent) if parent not in turns else np.array([0, 0, 0, 1.0]); rel = qmul(lead, qinv(r0)); at = np.stack([(b.w[i] if parent not in turns else b.w[i])[:3, 3] for b in poses]); goal = np.stack([qturn(q, d0) for q in rel]); N = len(poses); sub = 6; h = dt / sub; p = at[0] + goal[0] * length; v = np.zeros(3); got = []
        for k in range(N * 4):
            a0, a1, g0, g1 = at[(k - 1) % N], at[k % N], goal[(k - 1) % N], goal[k % N]
            for s in range(1, sub + 1): t = s / sub; a, g = a0 * (1 - t) + a1 * t, unit(g0 * (1 - t) + g1 * t); acc = (a + g * length - p) * stiff * 1.0 - v * damp + np.array([0, -9.81 * heavy * .35, 0]); v = v + acc * h; q = p + v * h; q = a + unit(q - a) * length; v = (q - p) / h; p = q
            if k >= N * 3: got.append(unit(p - a1))
        turns[n] = np.stack([qmul(between(g, w), q) for g, w, q in zip(goal, got, rel)])


def tracks(fig, tree, times, poses, turns, seconds):
    """Keys for the file: every joint that moves, the first pose again at the end."""
    out = []; T = np.append(times, seconds); worlds = [b.w for b in poses]; new = {i: n for n, i in tree.names.items()}
    local = {}
    for n, i in tree.names.items():
        if n not in turns: continue
        p = fig.parent[i]; q = []
        for k, b in enumerate(poses): above = turns[new[p]][k] if p in new and new[p] in turns else qmul(turn_of(b.w[p]), np.array([0, 0, 0, 1.0])); q.append(unit(qmul(qinv(above), turns[n][k])))
        local[i] = np.stack(q)
    for i in range(len(fig.nodes)):
        if fig.nodes[i]['mesh']: continue
        q = local.get(i, np.stack([b.pose[i][1] for b in poses])); q = q.copy()
        for k in range(1, len(q)):
            if q[k] @ q[k - 1] < 0: q[k] *= -1
        q = np.concatenate([q, q[:1] * (1 if q[0] @ q[-1] > 0 else -1)]); r = fig.nodes[i]['r']
        if (1 - np.abs(q @ r) > 1e-7).any(): out.append((i, 'rotation', T, q, 'LINEAR'))
        t = np.stack([b.pose[i][0] for b in poses]); t = np.concatenate([t, t[:1]])
        if np.abs(t - fig.nodes[i]['t']).max() > 1e-6: out.append((i, 'translation', T, t, 'LINEAR'))
    return out
