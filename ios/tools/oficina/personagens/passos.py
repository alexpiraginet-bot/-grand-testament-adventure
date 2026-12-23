"""The steps of the old walk under a new body: the same turns of the limbs, feet that keep their path in the measure of the new legs, and a trunk that stands as the
new bind pose stands. The other clips come from andar.py."""
import numpy as np
import andar
from andar import Body, looped
from figura import around, between, qinv, qmul, qturn, slerp, unit

SPINE = ('Spine', 'Spine1', 'Spine2', 'Neck', 'Head'); SIDES = (('Left', 1), ('Right', -1)); OUT = dict(Arm=19.0, ForeArm=13.0)   # degrees that the arm stands away from a robe


def roomy(L, J, P, arm):
    """The arms of a stout body hang farther out: as far as belly, hips and skirt ask at the height of elbow and hand, and never closer than on the hero."""
    u = L['height'] / 1.78; need = 0
    for s, k in SIDES:
        S, E, H = J[s + 'Arm'], J[s + 'ForeArm'], J[s + 'Hand']; low = S[1] - np.linalg.norm(E - S) - np.linalg.norm(H - E)
        for y in np.linspace(low, S[1] - .5 * np.linalg.norm(E - S), 8): q = P[(np.abs(P[:, 1] - y) < .015 * u) & (arm.max(1) < 0) & (P[:, 0] * k > 0), 0] * k; need = max(need, np.degrees(np.arctan2(np.percentile(q, 98) + .045 * u - S[0] * k, S[1] - y)) if len(q) > 5 else 0)
    OUT['Arm'] = float(np.clip(need, 19, 42)); OUT['ForeArm'] = OUT['Arm'] - 6; print('BRAÇO afastado', round(OUT['Arm'], 1), 'graus, pedido', round(need, 1))


def length(b, s): return np.linalg.norm(b.at(s + 'UpLeg') - b.at(s + 'Leg')) + np.linalg.norm(b.at(s + 'Leg') - b.at(s + 'Foot'))


def walk(fig, old, clip, keys=70, lift=.9985):
    end = old.length(clip); times = np.linspace(0, end, keys, endpoint=False); src = [Body(old, old.at(clip, t)) for t in times]; flat, rest = Body(old, old.rest()), Body(fig, fig.rest()); out = []; k = np.mean([length(rest, s) / length(flat, s) for s, _ in SIDES]); mean = {}
    for n in ('Hips', 'LeftShoulder', 'RightShoulder') + SPINE: q = np.stack([o.pose[old.find(n)][1] for o in src]); q *= np.sign((q * q[0]).sum(1, keepdims=True)); mean[n] = unit(q.mean(0))
    # Arms: the turns of the old ones, all moved by the same angle so that the sleeve clears the robe.
    fix = {}
    for s, sg in SIDES:
        for n, c in (('Arm', 'ForeArm'), ('ForeArm', 'Hand')): d = unit(np.mean([unit(o.at(s + c) - o.at(s + n)) for o in src], 0)); have = np.degrees(np.arctan2(d[0] * sg, -d[1])); fix[s + n] = around(np.array([0, 0, 1.0]), np.radians(OUT[n] - have) * sg)
        fix[s + 'Hand'] = fix[s + 'ForeArm']
    feet = {s: np.stack([o.at(s + 'Foot') for o in src]) for s, _ in SIDES}; stand = (feet['Left'] + feet['Right']).mean(0) / 2; hips = np.stack([o.at('Hips') for o in src]); side = (hips - hips.mean(0)) * k; hs = (rest.at('LeftUpLeg') + rest.at('RightUpLeg')) / 2; path = {}
    for s, sg in SIDES: a0, a1 = flat.at(s + 'Foot'), rest.at(s + 'Foot'); p = (feet[s] - stand) * k; p[:, 1] = a1[1] + np.maximum(feet[s][:, 1] - a0[1], -.004) * k; path[s] = p
    for o in src:
        b = Body(fig, fig.rest())
        for n in mean: i = fig.find(n); t, r, sz = b.pose[i]; swing = qmul(qinv(mean[n]), o.pose[old.find(n)][1]); b.pose[i] = (t, unit(qmul(r, slerp(np.array([0, 0, 0, 1.0]), swing, dict(Head=.40, Neck=.5, Hips=.9).get(n, .8)))), sz)
        b.refresh()
        for s, _ in SIDES:
            for n in ('Arm', 'ForeArm', 'Hand'): b.set_turn(s + n, qmul(fix[s + n], o.turn(s + n)))
        out.append(b)
    # The hips as high as the leg that carries allows, a little before the heels so that the body leads.
    high = np.full(keys, 9.0); drop = {s: np.stack([b.at(s + 'UpLeg') - b.at('Hips') for b in out]) for s, _ in SIDES}; center = np.array([hs[0], 0, 0.0]); center[2] = rest.at('Hips')[2] - hs[2] + .012
    for s, sg in SIDES: path[s] = path[s] + [hs[0], 0, 0]; hx = center + side * [1, 0, 1] + drop[s]; d = path[s] - hx; high = np.minimum(high, path[s][:, 1] + np.sqrt(np.maximum((length(rest, s) * lift) ** 2 - d[:, 0] ** 2 - d[:, 2] ** 2, .01)) - drop[s][:, 1])
    y = high.copy()
    for w in (5, 4, 3): y = looped(np.minimum(y, high), w)
    y -= max((y - high).max(), 0) * .6
    for i, (b, o) in enumerate(zip(out, src)):
        p = center + side[i] * [1, 0, 1]; p[1] = y[i]; b.move('Hips', p)
        for s, sg in SIDES: pole = np.array([.10 * sg, 0, 1.0]); q = qmul(qmul(o.turn(s + 'Foot'), qinv(flat.turn(s + 'Foot'))), rest.turn(s + 'Foot')); b.limb(s + 'UpLeg', s + 'Leg', s + 'Foot', path[s][i], pole, q); j, m = fig.find(s + 'ToeBase'), old.find(s + 'ToeBase'); t, r, sz = b.pose[j]; bend = qmul(qinv(flat.pose[m][1]), o.pose[m][1]); b.pose[j] = (t, unit(qmul(r, bend)), sz); b.refresh()
    return times, out


def all_clips(fig, old, clip, wanted=('walk', 'idle', 'run', 'talk', 'haul')):
    keep = andar.tall; andar.tall = lambda b, f: None   # the bind pose already is the bearing
    try:
        times, w = walk(fig, old, clip); poses = {'walk': (times, w)}; base = andar.stand(fig, times, w, 1); poses['idle'] = andar.idle(fig, base, 1)
        for k in wanted:
            if k not in poses: poses[k] = getattr(andar, k)(fig, base, 1)
    finally: andar.tall = keep
    return poses, base


def ground(poses, fig, soles, J, W, P):
    """Lowest place of the soles in every pose, metres. `soles` are vertices in the space of the bind pose in metres."""
    rest = fig.world(fig.rest()); inv = [np.linalg.inv(rest[j]) for j in fig.skin]; out = {}
    for name, (_, bs) in poses.items():
        low = []
        for b in bs: M = np.stack([b.w[j] @ i for j, i in zip(fig.skin, inv)]); m = np.einsum('vk,vkij->vij', W[soles], M[J[soles]]); low.append((np.einsum('vij,vj->vi', m[:, :3, :3], P[soles]) + m[:, :3, 3])[:, 1].min())
        out[name] = np.array(low)
    return out
