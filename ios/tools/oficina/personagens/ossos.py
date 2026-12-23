"""New joints for an old skeleton, and what moves with what. Every old joint keeps its name, its parent and its bind pose: the game drives them by name.
The new ones hang below them: skirt (eight chains of three), the free end of the mantle, sleeves, hair, jaw, lids, brows, corners of the mouth."""
import numpy as np
import figura, malha
from malha import step

CHAINS, LINKS = 8, 3


def turn_of(m):
    """Quaternion of the turning part of a matrix."""
    r = m[:3, :3] / np.cbrt(np.linalg.det(m[:3, :3])); t = np.trace(r); q = np.zeros(4); k = int(np.argmax([r[0, 0], r[1, 1], r[2, 2], t]))
    if k == 3: q[3] = 1 + t; q[:3] = r[2, 1] - r[1, 2], r[0, 2] - r[2, 0], r[1, 0] - r[0, 1]
    else: j, l = (k + 1) % 3, (k + 2) % 3; q[k] = 1 + r[k, k] - r[j, j] - r[l, l]; q[j] = r[j, k] + r[k, j]; q[l] = r[l, k] + r[k, l]; q[3] = r[l, j] - r[j, l]
    return figura.unit(q)


class Tree:
    """Plans joints in metres, in the axes of the bind pose, and gives them in the space of their parents."""
    def __init__(self, fig): self.fig = fig; self.world = {i: m for i, m in enumerate(fig.world(fig.rest()))}; self.extra = []; self.names = {}; self.n = len(fig.nodes)
    def add(self, name, parent, at):
        """All new joints stand with the axes of the figure, so a turn of theirs is a turn in the world of the bind pose."""
        p = self.fig.find(parent) if isinstance(parent, str) and parent not in self.names else self.names.get(parent, parent); m = self.world[p]; back = np.linalg.inv(m); t = (back @ np.append(np.asarray(at, float), 1))[:3]; r = figura.qinv(turn_of(m)); i = self.n + len(self.extra)
        self.extra.append((name, p, t, r)); self.names[name] = i; size = np.cbrt(np.linalg.det(m[:3, :3])); w = np.eye(4) * size; w[3, 3] = 1; w[:3, 3] = at; self.world[i] = w; return i
    def under(self, name, parent, step):
        """A joint with the axes of its parent, one step (in the space of that parent) away from it."""
        p = self.fig.find(parent) if parent not in self.names else self.names[parent]; i = self.n + len(self.extra); self.extra.append((name, p, np.asarray(step, float), np.array([0, 0, 0, 1.]))); self.names[name] = i; m = np.eye(4); m[:3, 3] = step; self.world[i] = self.world[p] @ m; return i
    def slot(self, name): return len(self.fig.skin) + self.names[name] - self.n if name in self.names else self.fig.slot(name)


def skirt(P, cloth, e):
    """Outline of the skirt: middle and radius for every angle and height."""
    y0, y1 = e.belt, e.hem; rows = np.linspace(y0, y1, 9); ring = np.zeros((9, CHAINS * 4)); mid = np.zeros((9, 2))
    for r, y in enumerate(rows):
        k = (np.abs(P[:, 1] - y) < .03) & (cloth > .5) & (np.abs(P[:, 0]) < e.wrist * .86); q = P[k][:, [0, 2]]; mid[r] = (q.min(0) + q.max(0)) / 2; d = q - mid[r]; a = np.arctan2(d[:, 0], d[:, 1] * e.front); L = np.hypot(*d.T)
        for c in range(CHAINS * 4): w = np.cos(a - c * np.pi / (CHAINS * 2)) > np.cos(.16); ring[r, c] = np.percentile(L[w], 80) if w.sum() > 3 else np.nan
        bad = np.isnan(ring[r]); ring[r, bad] = np.interp(np.flatnonzero(bad), np.flatnonzero(~bad), ring[r, ~bad]) if (~bad).any() else .2
    return rows, mid, ring


# Fingers for a skeleton that ends at the wrists, laid out as the game itself does it (SkinnedModel.swift, addFingers): millimetres from the wrist along the hand, across it towards the thumb and up, then the links.
FINGERS = dict(Index=((88, 31, 0), (40, 25, 21)), Middle=((91, 9, 0), (43, 28, 22)), Ring=((86, -12, 0), (40, 26, 21)), Pinky=((78, -31, 0), (31, 20, 18)), Thumb=((27, 27, -12), (38, 30, 25)))


def fingers(tree, P, f):
    """Adds them, fitted to the length of the hand that is there. Gives for each side the lines of the joints."""
    fig, w, out = tree.fig, tree.world, {}
    for side in ('Left', 'Right'):
        h = fig.find(side + 'Hand'); m = w[h]; hand = m[:3, 3]; along = figura.unit(hand - w[fig.find(side + 'ForeArm')][:3, 3]); up = np.array([0, 1., 0]); ahead = np.array([0, 0, 1. * f]); ahead = figura.unit(ahead - along * (ahead @ along)); back = np.linalg.inv(m); prefix = fig.nodes[h]['name'][:-len(side + 'Hand')]
        near = P[(P - hand) @ along > .02]; near = near[np.linalg.norm(near - hand, axis=1) < .28]; size = np.percentile((near - hand) @ along, 99.7) / .184; mid = near[(near - hand) @ along > .07]; lift = np.median((mid - hand) @ up); wide = np.median((mid - hand) @ ahead)
        for q, (at, links) in FINGERS.items():
            way = figura.unit(along * .8 + ahead * .55 - up * .2) if q == 'Thumb' else along; p = hand + (along * at[0] + ahead * at[1] + up * at[2]) * .001 * size + up * (lift if q != 'Thumb' else lift * .5) + ahead * (wide if q != 'Thumb' else wide * .5); above = side + 'Hand'; line = [p]; step = (back @ np.append(p, 1))[:3]
            for i in range(4):
                name = f'{prefix}{side}Hand{q}{i + 1}'; tree.under(name, above, step); tree.names[f'{side}Hand{q}{i + 1}'] = tree.names[name]; above = name
                if i < 3: p = p + way * links[i] * .001 * size; line.append(p); step = back[:3, :3] @ way * links[i] * .001 * size
            out[side, q] = np.array(line)
        print('DEDOS', side, 'mão', round(size * .184, 3), 'subida mm', round(lift * 1000, 1), 'lado mm', round(wide * 1000, 1))
    return out


def curl(full, S, lines, P):
    """What the hand moved now follows the nearest finger, softly at the knuckles."""
    for side in ('Left', 'Right'):
        h = S(side + 'Hand'); on = np.flatnonzero(full[:, h] > .02); p = P[on]; far, link = [], []
        for q in FINGERS:
            L = lines[side, q]; best = np.full(len(p), 9.); at = np.zeros(len(p))
            for i in range(3):
                d = L[i + 1] - L[i]; t = (p - L[i]) @ d / (d @ d); c = np.clip(t, 0, 1); e = np.linalg.norm(p - L[i] - c[:, None] * d, axis=1); k = e < best; best[k] = e[k]; at[k] = (i + (t if i == 0 else c))[k]
            far.append(best); link.append(at)
        far, link = np.stack(far, 1), np.stack(link, 1); share = np.exp(-((far - far.min(1, keepdims=True)) / .0035) ** 2); share /= share.sum(1, keepdims=True); part = full[on, h].copy(); full[on, h] = 0
        for j, q in enumerate(FINGERS):
            t = link[:, j]; root = step(t, -.42, .12); two, three = step(t, .82, 1.18), step(t, 1.82, 2.18); v = part * share[:, j]
            for name, x in ((f'{side}Hand', 1 - root), (f'{side}Hand{q}1', root * (1 - two)), (f'{side}Hand{q}2', root * two * (1 - three)), (f'{side}Hand{q}3', root * two * three)): full[on, S(name)] += v * x
    return full


def build(e, fig, P, N, W, face, old_P, old_F, old_J, old_W, near, sheets=()):
    """`P` in metres in the bind pose. Gives the new joints, and four joints and weights for each vertex. With `sheets` the skirt is a grid (pano.py), without them it is chains."""
    k = e.traits; f = e.front; tree = Tree(fig); w = tree.world; at = lambda name: w[fig.find(name)][:3, 3].copy(); x, y, z = P.T; n = len(P); a = np.abs(x)
    belly, hem = e.belt, e.hem; cloth = W[:, 2:5].sum(1); rows, mid, ring = skirt(P, cloth, e); k_len = (belly - hem) / .915; drops = [belly - .035, belly - .30 * k_len, belly - .60 * k_len]   # a short tunic has short links
    for q in sheets:
        for name, p in zip(q.names(), q.X[1:].reshape(-1, 3)): tree.add(name, 'Hips', p)
    for c in range(0 if sheets else CHAINS):
        ang = (c + .5) * 2 * np.pi / CHAINS; parent = 'Hips'
        for l in range(LINKS):
            Y = drops[l]; m = np.array([np.interp(-Y, -rows, mid[:, i]) for i in (0, 1)]); R = np.array([np.interp(-Y, -rows, ring[:, i]) for i in range(CHAINS * 4)]); r = np.interp(ang, np.arange(CHAINS * 4 + 1) * np.pi / (CHAINS * 2), np.append(R, R[0])) * (.8 if l == 0 else .92); tree.add(f'cloth_tunic_{c:02d}_{l}', parent, [m[0] + np.sin(ang) * r, Y, m[1] + np.cos(ang) * r * f]); parent = f'cloth_tunic_{c:02d}_{l}'
    ends = e.mantle_end
    if ends:
        parent = 'Hips'
        for l, p in enumerate(ends): tree.add(f'cloth_mantle_{l}', parent, p); parent = f'cloth_mantle_{l}'
    lines = fingers(tree, P, f) if e.fingers else None
    arms = {}
    for s in ('Left', 'Right'): A, B, C = at(s + 'Arm'), at(s + 'ForeArm'), at(s + 'Hand'); arms[s] = (A, B, C); tree.add(f'cloth_sleeve_{s[0]}', s + 'Arm', A * .35 + B * .65)
    head = 'Head'; mx, ey = k['middle'], k['eye'][1]; back = -f
    for name, p in e.hair.items(): tree.add('hair_' + name, head, p)
    tree.add('face_jaw', head, [mx, ey - .045, f * (e.eyes[2] - .075)])
    surf = near.own(np.array([[mx + s * f * k['eye'][0], ey, f * e.eyes[2]] for s in (1, -1)]), P)[0]
    for s, q in zip((1, -1), 'LR'): tree.add(f'face_lid_{q}', head, [mx + s * f * k['eye'][0], ey, surf[0 if s > 0 else 1][2] - f * .0125])
    for s, q in zip((1, -1), 'LR'): tree.add(f'face_brow_{q}', head, [mx + s * f * k['eye'][0] * .95, k['brow'], surf[0 if s > 0 else 1][2]])
    for s, q in zip((1, -1), 'LR'): tree.add(f'face_mouth_{q}', head, [mx + s * f * k['mouth'][1], k['mouth'][0], f * (e.eyes[2] - .01)])
    total = len(fig.skin) + len(tree.extra); full = np.zeros((n, total)); S = tree.slot
    # The old weights, carried over from the surface that had them and calmed.
    O = np.zeros((len(old_P), len(fig.skin))); np.add.at(O, (np.repeat(np.arange(len(old_P)), 4), old_J.reshape(-1)), old_W.reshape(-1)); base = near(P, O, N=N)[0]; base /= base.sum(1, keepdims=True)
    idx = {fig.name(j): i for i, j in enumerate(fig.skin)}; legs = [idx[s + q] for s in ('Left', 'Right') for q in ('UpLeg', 'Leg')]; feet = [idx[s + q] for s in ('Left', 'Right') for q in ('Foot', 'ToeBase') if s + q in idx]; feet += [i for q, i in idx.items() if 'Toe_End' in q]; hands = [i for q, i in idx.items() if 'Hand' in q]; fores = [idx['LeftForeArm'], idx['RightForeArm']]; uppers = [idx['LeftArm'], idx['RightArm']]
    trunk = np.isin(np.arange(len(fig.skin)), [idx[q] for q in ('Hips', 'Spine', 'Spine1', 'Spine2', 'Neck', 'LeftShoulder', 'RightShoulder')]); below = (cloth > .5) & (y < belly + .10) & (a < e.wrist * .86)
    # Cloth of the body follows neither fingers nor feet, and below the belt not the legs either.
    dress = cloth > .5; base[np.ix_(dress, hands)] *= 0; base[np.ix_(dress, feet)] *= 0; gone = step(-y, -(belly + .06), -(belly - .06)); base[:, legs] *= np.where(dress, 1 - gone, 1)[:, None]; empty = base.sum(1) < .05; base[empty, idx['Hips']] = 1; base /= base.sum(1, keepdims=True); full[:, :len(fig.skin)] = base
    full = near.net.smooth(full, 3, .5); full = np.where((hands_mask := (a > e.wrist - .01) & ~dress)[:, None] | (y < .12)[:, None], np.pad(base, ((0, 0), (0, total - base.shape[1]))), full)
    if lines: full = curl(full, S, lines, P)
    # Sleeve: the wide part hangs from the upper arm; the bend of the elbow may not fold it like a pipe.
    for s, sign in (('Left', 1), ('Right', -1)):
        A, B, C = arms[s]; u = (B - A) / np.linalg.norm(B - A); t = ((P - A) @ u) / np.linalg.norm(B - A); on = dress & (x * sign * f > .19) & (y > belly - .15) & (base[:, [idx[s + 'Arm'], idx[s + 'ForeArm']]].sum(1) > .15); g = on * step(t, .30, .85); fa, ua, sl = idx[s + 'ForeArm'], idx[s + 'Arm'], S(f'cloth_sleeve_{s[0]}'); move = full[:, fa] * step(t, .1, .5) * on; full[:, fa] -= move; full[:, ua] += move; part = full[:, ua] * g * .85; full[:, ua] -= part; full[:, sl] += part
    # Skirt.
    lean = step(-y, -(belly + .02), -(belly - .16 * k_len)) * dress * (a < e.wrist * .86); lean *= 1 - full[:, uppers + fores + [S('cloth_sleeve_L'), S('cloth_sleeve_R')]].sum(1); m = np.stack([np.interp(-y, -rows, mid[:, i]) for i in (0, 1)], 1); ang = np.arctan2(x - m[:, 0], (z - m[:, 1]) * f) % (2 * np.pi); c = ang / (2 * np.pi / CHAINS) - .5; c0 = np.floor(c).astype(int); fr = c - c0; fr = fr * fr * (3 - 2 * fr); T = np.zeros((n, total))
    knots = [drops[0] + .02, drops[0] - .13 * k_len, drops[1] - .14 * k_len, drops[2] - .13 * k_len]; soft = .10 * k_len   # where each link has the vertex for itself
    lv = [step(-y, -knots[0], -knots[1]), step(-y, -(drops[1] + soft), -(drops[1] - soft)), step(-y, -(drops[2] + soft), -(drops[2] - soft))]
    share = [lv[0] * (1 - lv[1]), lv[1] * (1 - lv[2]), lv[2]]
    for side, q in ((c0 % CHAINS, 1 - fr), ((c0 + 1) % CHAINS, fr)):
        for l in range(0 if sheets else LINKS): np.add.at(T, (np.arange(n), np.array([S(f'cloth_tunic_{i:02d}_{l}') for i in range(CHAINS)])[side]), q * share[l])
    if ends:   # the free end of the mantle
        free = e.mantle_free(x, y, z * f) * step(W[:, 3], .4, .7); M = np.zeros((n, total)); ys = [p[1] for p in ends]; q = [step(-y, -(ys[1] + .08), -(ys[1] - .08)), step(-y, -(ys[2] + .08), -(ys[2] - .08))]
        for l, v in enumerate((1 - q[0], q[0] * (1 - q[1]), q[1])): M[:, S(f'cloth_mantle_{l}')] = v
        T = T * (1 - free[:, None]) + M * free[:, None] * T.sum(1, keepdims=True)
    lean = lean * T.sum(1); full = full * (1 - lean[:, None]) + T / np.maximum(T.sum(1, keepdims=True), 1e-9) * lean[:, None]
    if sheets:
        import pano
        arms_ = full[:, uppers + fores + [S('cloth_sleeve_L'), S('cloth_sleeve_R')]].sum(1); full = pano.hang(sheets, {q.name: np.array([S(m) for m in q.names()]) for q in sheets}, P, np.zeros(n, int), dress & (a < e.wrist * .86) & (arms_ < .3), full)
    # Hair hangs from the skull.
    hair = W[:, 1] * (1 - face); H = S(head)
    if e.hair:
        L = step(-y, -(ey - .01), -(ey - .085)) * hair * .75; names = list(e.hair); pts = np.array([e.hair[q] for q in names]); d = np.stack([np.hypot(x - p[0], (z - p[2])) for p in pts], 1); q = np.exp(-(d / .055) ** 2) + 1e-9; q /= q.sum(1, keepdims=True); part = full[:, H] * L; full[:, H] -= part
        for i, name in enumerate(names): full[:, S('hair_' + name)] += part * q[:, i]
    up = hair * step(y, e.neck + .01, e.neck + .05)   # hair never sticks to the shoulders
    for i in np.flatnonzero(trunk): move = full[:, i] * up; full[:, i] -= move; full[:, H] += move
    # Face. Each one takes its part from the head.
    fr = z * f; front = step(fr, e.eyes[2] - .075, e.eyes[2] - .045) * face; da = np.abs(x - mx); my, mw = k['mouth']
    line = my - .0009; jaw = step(-y, -(line + .0008), -(line - .0008)) * step(da, mw * 2.1, mw * .9) + step(-y, -(my + .012), -(my - .012)) * step(da, mw * .9, mw * 2.1); jaw = np.clip(jaw, 0, 1) * step(fr, e.eyes[2] - .085, e.eyes[2] - .02) * step(y, k['chin'] - .040, k['chin'] - .008) * face
    def take(name, share):
        share = np.clip(share, 0, 1); part = full[:, H] * share; full[:, H] -= part; full[:, S(name)] += part
    take('face_jaw', jaw)
    import rosto
    u, v, inside, above, below, row = rosto.eye(x, y, k); half, tall = k['eye'][2:]
    for s, q in ((1, 'L'), (-1, 'R')):
        on = ((x - mx) * s * f > 0) * front * step(np.abs(u), half * 1.35, half * .85); take(f'face_lid_{q}', on * np.where(above > 0, step(above, .0075, .0012), step(v, -tall * .95, tall * .9)))
        side = ((x - mx) * s * f > .003) * front; take(f'face_brow_{q}', side * np.exp(-((y - k['brow']) / .0085) ** 2) * step(da, .046, .034) * .9); take(f'face_mouth_{q}', side * np.exp(-(np.hypot(da - mw, (y - my) * .9) / .0105) ** 2) * .8)
    # Soles stay soles.
    order = np.argsort(-full, 1)[:, :4]; w4 = np.take_along_axis(full, order, 1); w4[w4 < .004] = 0; w4 /= w4.sum(1, keepdims=True); order[w4 == 0] = 0; return tree, order, w4
