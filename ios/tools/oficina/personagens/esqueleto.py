"""The skeleton of the game inside a new body. Names, parents and the way each joint is turned against its bone come from the old file; places come from what
corpo.py found. The bind pose of the new figure is his good posture itself: trunk, neck and head lie on the lines that the game holds upright."""
import copy, json, os, re
import numpy as np
import figura
from figura import between, qinv, qmul, qturn, unit
from malha import step

IOS = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '../../..'))
MODEL = next((p for p in (os.path.join(IOS, q, 'heroi.glb') for q in ('oficina-privada/molde', 'PrivateAssets')) if os.path.exists(p)), os.path.join(IOS, 'PrivateAssets', 'heroi.glb'))   # the first hero: his 65 joints and his walk are the mould of every figure
CHILD = dict(Hips='Spine', Spine='Spine1', Spine1='Spine2', Spine2='Neck', Neck='Head', Head='HeadTop_End', **{s + a: s + b for s in ('Left', 'Right') for a, b in (('Shoulder', 'Arm'), ('Arm', 'ForeArm'), ('ForeArm', 'Hand'), ('Hand', 'HandMiddle1'), ('UpLeg', 'Leg'), ('Leg', 'Foot'), ('Foot', 'ToeBase'), ('ToeBase', 'Toe_End'))}, **{f'{s}Hand{q}{i}': f'{s}Hand{q}{i + 1}' for s in ('Left', 'Right') for q in ('Thumb', 'Index', 'Middle', 'Ring', 'Pinky') for i in (1, 2, 3)})
POSTURE = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '../../../GTACore/Sources/GTACore/Hero/HeroPosture.swift'))


def bearing(path=POSTURE):
    """Degrees forward at which the game holds spine, chest, neck and head of someone who stands in command. The bones of the new body are laid on the same lines,
    so that the layer of the game finds him where it wants him and leaves the sculpted bearing as it is."""
    out = dict(spine=4.0, chest=-7.0, neck=4.0, head=-.8)
    try: found = re.findall(r'raise\(\.(\w+), to: [^\n]*?leaning: (-?[\d.]+)', open(path, encoding='utf-8').read())
    except OSError: found = []
    for k, v in found:
        if k in out: out[k] = float(v)
    return out


def walked(line, lengths, last):
    """Places along a row of points, at these distances from its start; beyond its end it goes on towards `last`."""
    q = np.asarray(line, float); d = np.r_[0, np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))]; on = unit(np.asarray(last, float) - q[-1]); return [np.array([np.interp(l, d, q[:, k]) for k in range(3)]) + on * max(l - d[-1], 0) for l in lengths]


def places(L, P):
    """Where every joint goes, metres."""
    H = L['height']; u = H / 1.78; f = L['face']; J = {}; mx = f['middle']; tan = lambda a: np.tan(np.radians(a)); lean = bearing()
    for s, k in (('Left', 1), ('Right', -1)):
        a = np.array(L[s]['ankle']); a[1] = .0567 * H; heel, toe, way = (np.array(L[s][q]) for q in ('heel', 'toe', 'foot_way')); n = np.linalg.norm(toe - heel); at = lambda t: (lambda q: np.array([q[0], .0175 * H, q[1]]))(heel + way * n * t); J[s + 'Foot'] = a; J[s + 'ToeBase'] = at(.68); J[s + 'Toe_End'] = at(.96); hip = np.array([mx + k * min(.094 * u, abs(a[0] - mx)), .530 * H, a[2] + .032 * u]); J[s + 'UpLeg'] = hip; t = .496; J[s + 'Leg'] = a * t + hip * (1 - t) + [0, 0, .006 * u]; L[s]['knee'] = J[s + 'Leg'].tolist(); L[s]['hip'] = hip.tolist()
    hz = (J['LeftUpLeg'][2] + J['RightUpLeg'][2]) / 2; J['Hips'] = np.array([mx, .530 * H, hz]); top = min(L['shoulders']); ay = top - .050 * u
    # Head and neck: from the eyes and the chin. The spine stands under the neck.
    ey = np.mean([e[1] for e in f['eyes']]); hy = ey - .62 * (ey - f['chin']); ny = ay + .046 * u; nz = L['neck'][2] - .008 * u; J['Neck'] = np.array([mx, ny, nz]); J['Head'] = np.array([mx, hy, nz + tan(lean['neck']) * (hy - ny)]); J['HeadTop_End'] = np.array([mx, H, J['Head'][2] + tan(lean['head']) * (H - hy)]); base = .584 * H
    y2 = base + (ny - base) * .58; z0, z2 = nz - tan(lean['spine']) * (ny - base), nz - tan(lean['chest']) * (ny - y2)
    for q, t in (('Spine', 0), ('Spine1', .29), ('Spine2', .58)): k = t / .58; J[q] = np.array([mx, base + (ny - base) * t, z0 + (z2 - z0) * k])
    J['Hips'][2] = J['Spine'][2] * .5 + hz * .5 + .008 * u   # under the neck when he stands
    for s, k in (('Left', 1), ('Right', -1)):
        A = L[s]; way, mid, w = np.array(A['way']), np.array(A['mid']), np.array(A['wrist']); sx = mx + k * .0985 * H; line = lambda x: mid + way * (x - mid[0]) / way[0]; sh = np.array([sx, ay, nz + float(np.clip(line(sx)[2] * .5 + (nz + .004) * .5 - nz, -.030 * u, .020 * u))]); J[s + 'Arm'] = sh; J[s + 'Shoulder'] = np.array([mx + k * .028 * H, ay + .010 * u, sh[2] + .012 * u]); t = .180 / (.180 + .146); e = sh * (1 - t) + w * t; q = mid + way * ((e - mid) @ way); up = unit(np.array([0, 1.0, 0]) - way * way[1]); q = q + up * .010 * u; e = e * .45 + q * .55; e[2] -= .012 * u; J[s + 'ForeArm'] = e; J[s + 'Hand'] = w; hand = fingers(L, s, k, J, u); J.update(hand)
    return J


def fingers(L, s, k, J, u):
    """Joints along the lines that were found, or the old hand brought over the new one."""
    names = ('Thumb', 'Index', 'Middle', 'Ring', 'Pinky'); w = J[s + 'Hand']; lines = L[s]['fingers']; out = {}
    if lines:
        for q, l in zip(names, lines):
            l = np.asarray(l, float); n = np.linalg.norm(np.diff(l, axis=0), axis=1).sum()
            if q == 'Thumb': cuts = np.array([.002, .029, .061, .099]) * u
            else: full = max(n + .010 * u, dict(Index=.080, Middle=.088, Ring=.082, Pinky=.066)[q] * u); cuts = np.array([.002 * u, full * .27, full * .55, full])
            for i, p in zip((4, 3, 2, 1), walked(l, cuts, w * .6 + l[-1] * .4 if q == 'Thumb' else w)): out[f'{s}Hand{q}{i}'] = p
        return out
    old = figura.Figure(MODEL); O = old.world(old.rest()); at = lambda n: O[old.find(n)][:3, 3]; a = at(s + 'Hand'); ax = unit(at(s + 'HandMiddle4') - a); side = at(s + 'HandIndex1') - at(s + 'HandPinky1'); side = unit(side - ax * (side @ ax)); A = np.stack([ax, side, np.cross(ax, side)], 1); tip = np.array(L[s]['tip']); bx = unit(tip - w); size = np.linalg.norm(tip - w) / np.linalg.norm(at(s + 'HandMiddle4') - a); bs = np.array([0, 0, 1.0]); bs = unit(bs - bx * (bs @ bx)); B = np.stack([bx, bs, np.cross(bx, bs)], 1)
    for q in names:
        for i in range(1, 5): out[f'{s}Hand{q}{i}'] = w + B @ A.T @ (at(f'{s}Hand{q}{i}') - a) * size
    print('MÃO', s, 'dedos juntos na malha: esqueleto da mão antiga'); return out


def bones(J): return [(J[a], J[b]) for a, b in CHILD.items() if a in J and b in J]


def fitted(J, model=MODEL):
    """The old file with its joints at the new places. Each joint turns by what its bone turned, and no more: the axes stay those that the game knows."""
    from ossos import turn_of
    old = figura.Figure(model); w0 = old.world(old.rest()); fig = copy.copy(old); fig.g = json.loads(json.dumps(old.g)); fig.nodes = [dict(q, children=list(q['children'])) for q in old.nodes]; space = w0[old.skin[0]] @ old.IB[0]; world = list(w0); turn = {}
    stack = list(old.top)
    while stack:
        i = stack.pop(0); n = old.name(i); stack += old.nodes[i]['children']; p = old.parent[i]; q0 = turn_of(w0[i]) if i in old.skin else None
        if q0 is None: world[i] = (world[p] if p >= 0 else np.eye(4)) @ figura.matrix(old.nodes[i]['t'], old.nodes[i]['r'], old.nodes[i]['s']); continue
        c = CHILD.get(n)
        if c: a = w0[old.find(c)][:3, 3] - w0[i][:3, 3]; delta = between(a, J[c] - J[n])
        else: delta = turn[p]
        if n == 'Hips': delta = np.array([0, 0, 0, 1.0])
        turn[i] = delta; q = unit(qmul(delta, q0)); size = np.cbrt(np.linalg.det(w0[i][:3, :3])); m = np.eye(4); m[:3, :3] = figura.matrix([0, 0, 0], q, [size] * 3)[:3, :3]; m[:3, 3] = J[n]; world[i] = m; up = world[p]; t = (np.linalg.inv(up) @ np.append(J[n], 1))[:3]; r = unit(qmul(qinv(turn_of(up)), q)); fig.nodes[i].update(t=t, r=r); fig.g['nodes'][i].update(translation=t.tolist(), rotation=r.tolist())
    fig.IB = np.stack([np.linalg.inv(world[j]) @ space for j in old.skin]); fig.space = space; return fig, old
