"""What moves with what, for a body that never had a skeleton. Each place takes the bone that it sees through the inside of the body, and warmth spreads that choice
over the surface. Skirt, both ends of the mantle, sleeves, hair, lids, eyes, jaw, brows and mouth hang from joints of their own."""
from types import SimpleNamespace
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree
import malha, ossos, pano
from corpo import pieces
from malha import gather, step
from ossos import Tree
from preparar import HALF, LOW, UP, almond

SIDES = (('Left', 1), ('Right', -1)); NAMES = ('Thumb', 'Index', 'Middle', 'Ring', 'Pinky')


def outline(L): u = L['height'] / 1.78; return SimpleNamespace(belt=L['belt'], hem=L['hem'], wrist=.27 * u / .86, front=1)


def segments(J):
    from esqueleto import CHILD
    return {a: (J[a], J[b]) for a, b in CHILD.items() if a in J and b in J}


def heat(P, F, N, allowed, segs, net):
    """`allowed`: for each bone, which vertices may take it. Gives a weight for each bone, summing to one."""
    names = list(segs); A = np.array([segs[n][0] for n in names]); B = np.array([segs[n][1] for n in names]); D = np.full((len(P), len(names)), np.inf); Q = np.zeros((len(P), len(names), 3))
    for i, n in enumerate(names): d = B[i] - A[i]; t = np.clip((P - A[i]) @ d / (d @ d), 0, 1); q = A[i] + t[:, None] * d; Q[:, i] = q; D[:, i] = np.where(allowed[n], np.linalg.norm(P - q, axis=1), np.inf)
    tree = BVHTree.FromPolygons([tuple(p) for p in P], F.tolist()); order = np.argsort(D, 1)[:, :4]; pick = order[:, 0].copy(); dist = D[np.arange(len(P)), pick]; sure = np.full(len(P), .15)
    for i in range(len(P)):
        o = Vector(P[i] - N[i] * .0015)
        for k in order[i]:
            if not np.isfinite(D[i, k]) or D[i, k] > dist[i] * 1.8 + .02: break
            v = Vector(Q[i, k]) - o; l = v.length
            if l < 1e-6 or tree.ray_cast(o, v / l, max(l - .002, 1e-5))[0] is None: pick[i] = k; dist[i] = D[i, k]; sure[i] = 1; break
    area = gather(len(P), F.reshape(-1), np.repeat(malha.area(P, F) / 3, 3)); H = sure * area / np.maximum(dist, .006) ** 2 + 1e-12; a, b = net.e.T; deg = net.d; goal = np.zeros((len(P), len(names))); goal[np.arange(len(P)), pick] = 1
    def apply(x): return x * (deg + H)[:, None] - gather(len(P), np.concatenate([a, b]), np.concatenate([x[b], x[a]]))
    w = malha.solve(apply, goal * H[:, None], goal * 1.0, (deg + H)[:, None], 900, 3e-5); w = np.clip(w, 0, 1); w *= np.clip(net.smooth(np.stack([allowed[n] for n in names], 1) * 1.0, 12), 0, 1); return names, w / np.maximum(w.sum(1, keepdims=True), 1e-9), float((sure < 1).mean())


def joints(L, J, fig, P, W, face, sheets, carriers):
    """New joints below the old ones. The nodes of the cloth hang side by side from the joint that carries the held row."""
    u = L['height'] / 1.78; f = L['face']; tree = Tree(fig)
    for s in sheets:
        for n, p in zip(s.names(), s.X[1:].reshape(-1, 3)): tree.add(n, carriers[s.name], p)
    for s, k in SIDES: A, B = J[s + 'ForeArm'], J[s + 'Hand']; tree.add(f'cloth_sleeve_{s[0]}', s + 'ForeArm', A * .45 + B * .55)
    ey = np.mean([q[1] for q in f['eyes']]); ez = np.mean([q[2] for q in f['eyes']]); mx = f['middle']; hair = (W[:, 1] > .6) & (face < .4); H = P[hair & (np.abs(P[:, 1] - (ey - .03 * u)) < .03 * u)]; locks = {}
    if len(H) > 60: x0, x1, z0 = np.percentile(H[:, 0], 4), np.percentile(H[:, 0], 96), np.percentile(H[:, 2], 4); zm = np.median(H[:, 2]); locks = dict(back=[mx, ey - .015 * u, z0 + .025 * u], L=[x1 - .012 * u, ey - .015 * u, zm], R=[x0 + .012 * u, ey - .015 * u, zm])
    for n, p in locks.items(): tree.add('hair_' + n, 'Head', p)
    tree.add('face_jaw', 'Head', [mx, ey - .042 * u, ez - .072 * u])
    for i, q in enumerate('LR'):
        k = 1 - 2 * i; b = L['balls'][i]; x = f['eyes'][i][0]; tree.add(f'face_lid_{q}', 'Head', b); tree.add(f'face_eye_{q}', 'Head', b); tree.add(f'face_brow_{q}', 'Head', [mx + (x - mx) * .95, f['brow'] + .004 * u, ez + .002 * u]); tree.add(f'face_mouth_{q}', 'Head', [mx + k * f['mouth_half'], f['mouth'][1], f['mouth'][2] - .012 * u])
    return tree, locks


def weigh(L, J, fig, P, F, W, face, own, arm, tag):
    """Joints and a full table of weights for the dense surface, as if the free cloth went with the body; what kind each place is; how far it is skirt; the sheets and what carries them."""
    u = L['height'] / 1.78; f = L['face']; N = malha.normals(P, F); net = malha.Net(F, len(P)); x, y, z = P.T; n = len(P); cloth = W[:, 2:5].sum(1); dress = cloth > .5; belly, hem = L['belt'], L['hem']; chin = f['chin']
    # Legs: the pieces that hold the feet; where they are one with the robe, what lies close to the shin. The torn edge of the hem is robe, whatever its colour.
    lab = pieces(F, n); robe = np.bincount(lab[dress & (y > hem + .1 * u) & (y < belly)]).argmax(); low = (own > .3) & (own < 1.5) & (y < belly)
    for s, k in SIDES:
        A, B = J[s + 'Foot'], J[s + 'Leg']; own_piece = np.bincount(lab[(y < .05 * u) & (x * k > 0)]).argmax(); t = np.clip((y - A[1]) / (B[1] - A[1]), 0, 1); near = np.hypot(x - A[0] - (B[0] - A[0]) * t, z - A[2] - (B[2] - A[2]) * t) < .070 * u
        low |= (lab == own_piece) if own_piece != robe else (x * k > 0) & (((y < hem + .004 * u) & near & ~dress) | (y < hem - .035 * u))
    dress = (dress | (y < hem + .02 * u)) & ~low; cloth = np.maximum(cloth, dress * (y < hem + .02 * u))
    segs = segments(J); allowed = {}; hand = {}
    for s, k in SIDES: w = np.array(L[s]['wrist']); hand[s] = ((P - w) @ np.array(L[s]['way']) > -.05 * u) & (np.linalg.norm(P - w, axis=1) < .25 * u) & (x * k > .2 * u) & ~dress
    anyhand = hand['Left'] | hand['Right']; bare = np.zeros(n, bool)
    if 'braco-nu' in L.get('hints', ()):   # each arm is a piece of its own
        for s in hand: own_piece = np.bincount(lab[hand[s]]).argmax(); bare |= (lab == own_piece) & (own_piece != robe)
    high = min(J['LeftArm'][1], J['RightArm'][1]) - .03 * u; mantle = W[:, 3] > .5; free = (y > high) & (np.abs(x) > .10 * u)
    for b in segs:
        s = 1 if b.startswith('Left') else -1 if b.startswith('Right') else 0; side = x * s > -.004 * u if s else np.ones(n, bool)
        if 'Hand' in b: ok = hand['Left' if s > 0 else 'Right']
        elif 'ForeArm' in b: ok = side & ~low & (arm[:, 0 if s > 0 else 1] > 0) & ~mantle & (y < high)
        elif b.endswith('Arm'): ok = side & ~low & ~anyhand & (y < chin) & ((arm[:, 0 if s > 0 else 1] > 0) | free)
        elif 'Shoulder' in b: ok = side & ~low & ~anyhand & (y < chin) & (y > high - .10 * u)
        elif b.endswith(('Foot', 'ToeBase')): ok = side & low & (y < .25 * u)
        elif b.endswith('Leg'): ok = side & low
        elif b == 'Head': ok = ~low & ~anyhand & ((y > L['neck'][1] - .06 * u) | (W[:, 1] > .5))
        elif b == 'Neck': ok = ~low & ~anyhand & (y > J['Spine2'][1])
        else: ok = ~low & ~anyhand & (y < chin) & ((arm.max(1) < 0) | free)
        if bare.any() and s and not b.endswith(('Leg', 'Foot', 'ToeBase')) and 'Shoulder' not in b and 'Hand' not in b: ok = side & bare & ~anyhand
        elif 'Hand' not in b: ok = ok & ~bare
        allowed[b] = ok
    names, base, blind = heat(P, F, N, allowed, segs, net); print('CALOR ossos', len(names), 'sem osso à vista %', round(blind * 100, 1)); robe = dress & ~low & (arm.max(1) < 0) & (tag != pano.BACK) & (tag != pano.FRONT) & (y < belly + .03 * u); kind = pano.kinds(P, F, tag, low | bare); sheets = pano.plan(L, P, tag, robe); carriers = {}
    for s in sheets: on = (robe if s.closed else tag == s.tag) & (np.abs(y - s.top) < .03 * u); carriers[s.name] = 'Hips' if s.closed else names[int(base[on].sum(0).argmax())]
    print('PANOS', [(s.name, s.C, s.R, carriers[s.name]) for s in sheets]); tree, locks = joints(L, J, fig, P, W, face, sheets, carriers); total = len(fig.skin) + len(tree.extra); S = tree.slot; full = np.zeros((n, total))
    for i, b in enumerate(names): full[:, S(b)] = base[:, i]
    # The web under the arm that the hanging end covers goes more with the trunk: an arm that swings far back would push it through the mantle.
    back = np.flatnonzero(tag == pano.BACK)
    if len(back):
        behind = KDTree(len(back)); [behind.insert(P[i], k) for k, i in enumerate(back)]; behind.balance(); cover = np.zeros(n); top_ = P[back, 1].max()
        for i in np.flatnonzero(dress & (tag == 0) & (y > belly) & (y < top_ + .05 * u) & (arm.max(1) < .03 * u)): cover[i] = np.clip(1.6 - behind.find(P[i])[2] / (.035 * u), 0, 1)
        cover = net.smooth(cover, 6) * .75
        for s in ('Left', 'Right'):
            for b in (s + 'Arm', s + 'ForeArm'): part = full[:, S(b)] * cover; full[:, S(b)] -= part; full[:, S('Spine1')] += part * .6; full[:, S('Spine')] += part * .4
    if bare.any():   # the edge of the armhole gives way a little to the arm
        skin = np.flatnonzero(bare); tree_ = KDTree(len(skin)); [tree_.insert(P[i], k) for k, i in enumerate(skin)]; tree_.balance(); give = np.zeros(n)
        for i in np.flatnonzero(~bare & (y > belly)): give[i] = .50 * step(-tree_.find(P[i])[2], -.075 * u, -.004 * u)
        for s, k in SIDES: part = full * (give * (x * k > 0))[:, None]; full = full - part; full[:, S(s + 'Arm')] += part.sum(1)
    # The hollow of the sleeve hangs from the forearm.
    for s, k in SIDES:
        A, B = J[s + 'ForeArm'], J[s + 'Hand']; d = B - A; t = (P - A) @ d / (d @ d); q = A + np.clip(t, 0, 1.2)[:, None] * d; under = (q[:, 1] - y) / u; on = dress & (full[:, S(s + 'ForeArm')] > .2) & (x * k > .2 * u); g = on * step(t, .15, .8) * step(under, .012, .060) * .6; fa = S(s + 'ForeArm'); part = full[:, fa] * net.smooth(g * 1.0, 3) * on; full[:, fa] -= part; full[:, S(f'cloth_sleeve_{s[0]}')] += part
    soft = net.smooth(full, 3, .5); still = anyhand | low; full = np.where(still[:, None], full, soft)
    # Hair goes with the skull; what hangs below the ears a little by itself.
    hair = W[:, 1] * (1 - step(face, .3, .8)); H = S('Head'); up = np.clip(hair * 1.3, 0, 1)
    for b in ('Neck', 'Spine2', 'Spine1', 'LeftShoulder', 'RightShoulder', 'LeftArm', 'RightArm'): part = full[:, S(b)] * up; full[:, S(b)] -= part; full[:, H] += part
    if L.get('veil'):   # a veil turns with the head at the neck and lies on the back lower down
        turn = net.smooth(W[:, 3] * step(y, L['neckline'] - .17 * u, L['neckline'] + .02 * u) * (arm.max(1) < 0), 4)[:, None]; part = full * turn; full = full - part; full[:, H] += part.sum(1)
    ey = np.mean([q[1] for q in f['eyes']]); ez = np.mean([q[2] for q in f['eyes']]); mx = f['middle']
    if locks:
        l = step(-y, -(ey - .005 * u), -(ey - .090 * u)) * hair * .7; pts = np.array(list(locks.values())); d = np.stack([np.hypot(x - p[0], z - p[2]) for p in pts], 1); q = np.exp(-(d / (.055 * u)) ** 2) + 1e-9; q /= q.sum(1, keepdims=True); part = full[:, H] * l; full[:, H] -= part
        for i, b in enumerate(locks): full[:, S('hair_' + b)] += part * q[:, i]
    # Face.
    front = step(z, ez - .070 * u, ez - .040 * u) * step(face, .15, .6); da = np.abs(x - mx); my, mw = f['mouth'][1], f['mouth_half']
    def take(name, w): w = np.clip(w, 0, 1); part = full[:, H] * w; full[:, H] -= part; full[:, S(name)] += part
    jaw = step(-y, -(my + .0035 * u), -(my - .0065 * u)) * step(da, mw * 2.2, mw * .9) + step(-y, -(my + .012 * u), -(my - .014 * u)) * step(da, mw * .9, mw * 2.2); take('face_jaw', np.clip(jaw, 0, 1) * step(z, ez - .085 * u, ez - .020 * u) * step(y, chin - .045 * u, chin - .010 * u) * step(face, .15, .6) * step(W[:, 1] * (1 - face), .9, .5))
    for i, s in enumerate('LR'):
        k = 1 - 2 * i; e = f['eyes'][i]; a, v, top, bottom = almond(x, y, e, k, u); on = (np.hypot(x - e[0], y - e[1]) < .024 * u) & (z > e[2] - .022 * u); edge = (top + bottom) / ((UP + LOW) * u); upper = step(v - (top - bottom) / 2, -.0004 * u, .0006 * u); wide = step(np.abs(a), HALF * u * 1.35, HALF * u * .80); reach = np.where(edge > .02, edge, 0); near = net.smooth(np.maximum(reach, wide * .25 * (v > 0)), 1); take(f'face_lid_{s}', on * upper * near * step(v - top, .0085 * u, .0008 * u))
        side = ((x - mx) * k > .003 * u) * front; take(f'face_brow_{s}', side * np.exp(-((y - f['brow'] - .003 * u) / (.0085 * u)) ** 2) * step(da, .048 * u, .034 * u) * .9); take(f'face_mouth_{s}', side * np.exp(-(np.hypot(da - mw, (y - my) * .9) / (.0105 * u)) ** 2) * .8)
    return tree, full / np.maximum(full.sum(1, keepdims=True), 1e-9), kind, robe * 1.0, sheets, carriers


def moved(L, dense, table, kind, robe, sheets, tree, P, F):
    """The table for the vertices of a level. Legs look only at legs, the ends of the mantle only at themselves and the robe only at the robe, however close they lie; the cloth is measured again."""
    mine = pano.kinds_of_level(L, dense, kind, P, F); got = pano.carry(dense, kind, np.concatenate([table, robe[:, None]], 1), P, F, mine); at = slots(sheets, tree); full = pano.hang(sheets, at, P, mine, np.where(mine == 0, got[:, -1], 0), got[:, :-1]); pano.held(sheets, at, full, P, f'{len(P)} pontos'); return full


def slots(sheets, tree): return {s.name: np.array([tree.slot(n) for n in s.names()]) for s in sheets}


def four(full, ball, tree):
    """The four strongest for each vertex. An eyeball has one."""
    for i, s in enumerate('LR'):
        k = ball == i + 1
        if k.any(): full[k] = 0; full[k, tree.slot(f'face_eye_{s}')] = 1
    order = np.argsort(-full, 1)[:, :4]; w = np.take_along_axis(full, order, 1); w[w < .006] = 0; w /= w.sum(1, keepdims=True); order[w == 0] = 0; return order, w
