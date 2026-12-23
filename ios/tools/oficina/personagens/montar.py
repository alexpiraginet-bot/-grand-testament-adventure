"""Puts everything together: skeleton, weights, clips, cloth, the three levels, and the numbers that say how good it is.
`blender -b --factory-startup -t 10 -P montar.py -- FOLDER NAME OUT_FOLDER FIGURE` writes FIGURE.glb, FIGURE-4096.glb, FIGURE-medio.glb, FIGURE-longe.glb and NAME-medidas.json"""
import json, os, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
import andar, avesso, esqueleto, figura, malha, pano, passos, pesos
from reduzir import Nearest, split


def placed(fig, inv, pose_w, P, J, W):
    """Skinned places in metres for the world matrices of a pose."""
    M = np.stack([pose_w[j] @ i for j, i in zip(fig.skin, inv)]); m = np.einsum('vk,vkij->vij', W, M[J]); return np.einsum('vij,vj->vi', m[:, :3, :3], P) + m[:, :3, 3]


def balls(g):
    """Which eyeball each vertex belongs to."""
    out = np.zeros(len(g['P']), int)
    for i in (1, 2): out[np.unique(g['F'][g['ball'] == i])] = i
    return out


MOVES = dict(walk=10, run=12, haul=5, talk=3)


def parted(full, inv, clips, P, F, I, V, u, tag=''):
    """Which triangles stay. A sculpt is one skin: where fingers touch the skirt, a shin the hem, or a lid closes the skirt from below, tiny triangles join two things that walk
    apart, and he would draw them out like threads. They are cut. Under the arm a cut would be seen: what hangs from arm and trunk stays."""
    names = [full.name(j) for j in full.skin]; sort = lambda n: 1 if 'Hand' in n else 2 if n.endswith(('Leg', 'Foot', 'ToeBase')) else 3 if n.startswith('cloth_') and 'sleeve' not in n else 0
    of = np.array([sort(n) for n in names]); weight = np.zeros((len(P), 4)); [np.add.at(weight, (np.arange(len(P)), of[I[:, k]]), V[:, k]) for k in range(I.shape[1])]; kind = weight.argmax(1); E = [(0, 1), (1, 2), (2, 0)]; long = lambda X: np.stack([np.linalg.norm(X[F[:, a]] - X[F[:, b]], axis=1) for a, b in E]).max(0)
    rest = long(P); most = rest.copy(); had = full.clips; full.clips = clips
    for k, n in MOVES.items():
        for t in np.linspace(0, full.length(k), n, endpoint=False): most = np.maximum(most, long(placed(full, inv, full.world(full.at(k, t)), P, I, V)))
    full.clips = had; free = (kind[F] > 0).any(1); torn = free & (most > .035 * u) & (most > 4 * np.maximum(rest, .004 * u)) & (rest < .07 * u)
    if torn.any(): a = malha.area(P, F); print('SEPARADO', tag, int(torn.sum()), 'de', len(F), 'triângulos, em repouso cm2', round(float(a[torn].sum()) * 1e4, 1), 'maior aresta cm', round(float(rest[torn].max()) * 100, 1), '-> esticava até', round(float(most[torn].max()) * 100, 1), '| ficam esticados', int(((most > .06 * u) & (most > 4 * np.maximum(rest, .004 * u)) & ~torn).sum()))
    return ~torn


HARD = ('bracos', 'aberto', 'carregando', 'correndo', 'sentado', 'ajoelhado')


T0 = time.time()
def tick(word): print('TEMPO', word, round(time.time() - T0))


class Dress:
    """The cloth of a figure for any row of poses: sleeves and hair as pendulums, robe and mantle as a net."""
    def __init__(self, full, tree, sheets, carriers, f=1):
        self.full, self.tree, self.f = full, tree, f; self.rest = andar.Body(full, full.rest()); self.net = pano.Net(sheets, pano.parts(self.rest, f)); self.above = [full.find(carriers[s.name]) for s in sheets]; self.back = [np.linalg.inv(self.rest.w[i]) for i in self.above]; self.slots = {s.name: ([tree.names[n] for n in s.names()], i) for s, i in zip(sheets, self.above)}
    def go(self, name, times, bodies, seconds, speed=0, loops=3, every=1, last=False):
        turns = {}; dt = times[1] - times[0]; hangs = [(n, p) for n, p in self.tree.names.items() if n.startswith(('cloth_sleeve', 'hair_'))]; andar.swing(self.full, self.tree, bodies, dt, hangs, turns, self.f); frames = [([b.w[i] @ m for i, m in zip(self.above, self.back)], pano.parts(b, self.f), np.array([0, 0, speed * self.f])) for b in bodies]; X = pano.simulate(self.net, frames, dt, loops=loops); full = np.array([pano.strain(self.net, x) for x in X]) * 100
        print('PANO', name, 'fio esticado %: ao longo', full[:, 0].max().round(1), 'em volta', full[:, 1].max().round(1), '(meio', full[:, 1].round(1)[len(X) // 2], ') pregas abertas %', full[:, 2].max().round(1))
        if last: times, bodies, X, seconds, turns = np.array([0.0]), bodies[-1:], X[-1:], .1, {n: v[-1:] for n, v in turns.items()}
        return andar.tracks(self.full, self.tree, times, bodies, turns, seconds) + pano.keys(self.net, self.slots, self.full, bodies, X, times, seconds, every)


def settled(full, dress, clips, walk='walk'):
    """Hard poses with the cloth where it comes to rest: he goes there in half a second and stays."""
    import poses as hard
    full.clips = clips; start = full.standing(walk); start = {n: v if n < len(full.nodes) - len(dress.tree.extra) else full.rest()[n] for n, v in start.items()}; out = {}
    for k in HARD:
        end = hard.make(full, k, walk); row = []
        for i in range(60): t = malha.step(i, 0, 22); row.append(andar.Body(full, {n: (start[n][0], figura.slerp(start[n][1], end[n][1], t), start[n][2]) for n in start}))
        out[k] = dress.go(k, np.arange(60) / 40, row, 1.5, loops=1, last=True)
    return out


def stretch(P, F, Q, part):
    """Length of the edges against the bind pose: worst and 99.9th of a hundred, by part."""
    e = malha.edges(F); a, b = np.linalg.norm(P[e[:, 0]] - P[e[:, 1]], axis=1), np.linalg.norm(Q[e[:, 0]] - Q[e[:, 1]], axis=1); ok = a > .002; r = b[ok] / a[ok]; at = part[e[ok, 0]]; return {k: (float(r[at == i].max()), float(np.percentile(r[at == i], 99.9)), float(np.percentile(r[at == i], 50))) for i, k in enumerate(('pele', 'cabelo', 'tunica', 'manto', 'corda', 'couro')) if (at == i).any()}


def pokes(fig, w, Q, F, W, own, L):
    """Shins against the robe: for each place of the shin, is there cloth between the bone and it?"""
    cloth = W[:, 2:5].sum(1) > .5; T = F[cloth[F].all(1)]; tree = BVHTree.FromPolygons([tuple(p) for p in Q], T.tolist()); shin = np.flatnonzero((own > .5) & (own < 1.5)); at = lambda n: w[fig.find(n)][:3, 3]; deep = []; hidden = 0
    for s, k in pesos.SIDES:
        for a, b in (('Leg', 'Foot'), ('UpLeg', 'Leg')):
            A, B = at(s + a), at(s + b); d = B - A; me = shin[(np.linalg.norm(Q[shin] - at(s + 'Leg'), axis=1) < np.linalg.norm(Q[shin] - at(('Right' if s == 'Left' else 'Left') + 'Leg'), axis=1))]; t = (Q[me] - A) @ d / (d @ d); on = (t >= 0) & (t <= 1)
            for i, u in zip(me[on], t[on]):
                c = A + u * d; v = Q[i] - c; l = np.linalg.norm(v)
                if l < 1e-4: continue
                hidden += 1; hit = tree.ray_cast(Vector(c), Vector(v / l), l)[3]
                if hit is not None and l - hit > .002: deep.append(l - hit)
    return dict(lugares=hidden, fora=len(deep), fundo_mm=round(max(deep, default=0) * 1000, 1))


if __name__ == '__main__':
    sys.stdout.reconfigure(line_buffering=True)
    a = sys.argv[sys.argv.index('--') + 1:]; folder, name, target, who = os.path.abspath(a[0]), a[1], os.path.abspath(a[2]), a[3]; at = lambda q: os.path.join(folder, f'{name}-{q}'); L = json.load(open(at('marcas.json'))); u = L['height'] / 1.78; J0 = {k: np.array(v) for k, v in L['joints'].items()}; fig, old = esqueleto.fitted(J0); d = np.load(at('preparado-perto.npz'))
    w0 = fig.world(fig.rest()); print('ESQUELETO juntas', len(fig.skin), 'maior erro de lugar mm', round(max(np.linalg.norm(w0[fig.find(k)][:3, 3] - v) for k, v in J0.items()) * 1000, 4))
    kept = at('pesos.npz')
    if len(a) > 4 and a[4] == 'pesos' and os.path.exists(kept):   # only the clips again
        k = np.load(kept); table, sort, robe, carriers = k['table'].astype(float), k['kind'], k['robe'], json.loads(str(k['carriers'])); sheets = pano.plan(L, d['P'], d['end'], robe > .5); tree, _ = pesos.joints(L, J0, fig, d['P'], d['W'], d['face'], sheets, carriers)
    else: tree, table, sort, robe, sheets, carriers = pesos.weigh(L, J0, fig, d['P'], d['F'], d['W'], d['face'], d['own'], d['arm'], d['end']); np.savez(kept, table=table.astype(np.float32), kind=sort, robe=robe, carriers=json.dumps(carriers))
    level = lambda g: pesos.four(pesos.moved(L, dense, table, sort, robe, sheets, tree, g['P'], g['F']), balls(g), tree)
    full = figura.grown(fig, tree.extra); print('JUNTAS', len(full.skin)); dense = (d['P'], d['F'])
    tick('pesos')
    # Clips.
    passos.roomy(L, J0, d['P'], d['arm']); poses, base = passos.all_clips(full, old, 'walk');
    g = np.load(at('nivel-perto.npz')); I, V = level(g); soles = np.flatnonzero((g['P'][:, 1] < .03 * u)); low = passos.ground(poses, full, soles, I, V, g['P'])
    for k, v in low.items():   # nobody sinks: the hips follow what the soles say, softly
        lift = np.maximum(-v, 0) if k == 'walk' else np.full(len(v), -v.min() if k != 'run' else max(-v.min(), 0)); lift = andar.looped(lift, 2) if k == 'walk' else lift
        for b, h in zip(poses[k][1], lift): b.move('Hips', b.at('Hips') + [0, h, 0])
        print('CHÃO', k, 'sola mais baixa mm', (v * 1000).min().round(1), (v * 1000).max().round(1))
    lengths = {k: float(old.length('walk')) if k == 'walk' else float(t[-1] + t[1]) for k, (t, _) in poses.items()}; dress = Dress(full, tree, sheets, carriers); clips = {k: dress.go(k, t, b, lengths[k], dict(walk=1.35, run=4.2).get(k, 0), 2 if k == 'idle' else 3, pano.EVERY[k]) for k, (t, b) in poses.items()}
    alias = dict(simao={'simao-walk-r11': 'walk', 'simao-idle-r11': 'idle'}).get(who, {})   # the game asks for Simon's clips by the names of his first file
    tick('clipes'); still = settled(full, dress, clips)
    tick('poses'); space = fig.space; inv_space = np.linalg.inv(space); inv = [np.linalg.inv(m) for m in (lambda r: [r[j] for j in full.skin])(full.world(full.rest()))]; os.makedirs(target, exist_ok=True); report = dict(niveis={}, juntas=len(full.skin), influencias=4)
    for kind, tail, size in (('perto', '-4096', 4096), ('perto', '', 2048), ('medio', '-medio', 2048), ('longe', '-longe', 1024)):
        g = np.load(at(f'nivel-{kind}.npz')); P, F = g['P'], g['F']; N = malha.normals(P, F); I, V = level(g); stay = parted(full, inv, clips, P, F, I, V, u, kind + tail); F = F[stay]; PV, UV, FV, where = split(P, F, g['UV'][stay]); UV = UV.copy(); UV[:, 1] = 1 - UV[:, 1]; NV = N[where]; JV, WV = I[where], V[where]
        # The robe has an inner side too: the lowest part once more, turned around and three millimetres inside.
        W6 = g['W'][where]; inner = (W6[:, 2:5].sum(1) > .5) & (PV[:, 1] < L['hem'] + .34 * u); T = FV[inner[FV].all(1)] if kind != 'longe' else FV[:0]; ids = np.unique(T); new = np.full(len(PV), -1); new[ids] = len(PV) + np.arange(len(ids)); PV2, UV2, NV2, JV2, WV2 = np.concatenate([PV, PV[ids] - NV[ids] * .003 * u]), np.concatenate([UV, UV[ids]]), np.concatenate([NV, -NV[ids]]), np.concatenate([JV, JV[ids]]), np.concatenate([WV, WV[ids]]); FV2 = np.concatenate([FV, new[T][:, ::-1]])
        files = [at(f'{kind}-{size}-{k}.webp') for k in ('colour', 'normal', 'orm')]
        if not all(os.path.exists(f) for f in files): print('SEM MAPAS', kind, size); continue
        pictures = [(open(f, 'rb').read(), 'image/webp') for f in files]; path = os.path.join(target, who + tail + '.glb'); r = figura.write(path, fig, (inv_space[:3, :3] @ PV2.T).T + inv_space[:3, 3], figura.unit((inv_space[:3, :3] @ NV2.T).T), UV2, FV2, JV2, WV2, pictures, {**clips, **{k: clips[v] for k, v in alias.items()}}, tree.extra, who); r['mapas'] = size; report['niveis'][who + tail] = r; print('ESCRITO', path, json.dumps(r)); avesso.mend(path)
        if (kind, size) == ('perto', 2048): figura.write(at('poses.glb'), fig, (inv_space[:3, :3] @ PV2.T).T + inv_space[:3, 3], figura.unit((inv_space[:3, :3] @ NV2.T).T), UV2, FV2, JV2, WV2, pictures, {'walk': clips['walk'], **still}, tree.extra, who)
    # Measures on the near level, as the file plays.
    g = np.load(at('nivel-perto.npz')); P, F = g['P'], g['F']; I, V = level(g); part = g['W'].argmax(1); full.clips = clips; worst = {}; poke = {}
    for k in ('walk', 'run', 'idle'):
        end = full.length(k); got = []; out = []
        for t in np.linspace(0, end, 24, endpoint=False): w = full.world(full.at(k, t)); Q = placed(full, inv, w, P, I, V); got.append(stretch(P, F, Q, part)); out.append(pokes(full, w, Q, F, g['W'], g['own'], L))
        worst[k] = {q: [round(max(s[q][i] for s in got), 3) for i in range(3)] for q in got[0]}; poke[k] = dict(fora_de_cada_mil=round(1000 * sum(o['fora'] for o in out) / max(sum(o['lugares'] for o in out), 1), 1), fundo_mm=max(o['fundo_mm'] for o in out))
    full.clips = {'walk': clips['walk'], **still}
    for k in HARD: w = full.world(full.at(k, 0)); Q = placed(full, inv, w, P, I, V); worst[k] = {q: [round(x, 3) for x in v] for q, v in stretch(P, F, Q, part).items()}
    report['estiramento (maior, 99,9%, mediana)'] = worst; report['perna fora da túnica'] = poke; json.dump(report, open(at('medidas.json'), 'w'), indent=1, ensure_ascii=False); print('MEDIDAS', json.dumps(report['perna fora da túnica'], ensure_ascii=False)); [print('ESTICA', k, v) for k, v in worst.items()]
