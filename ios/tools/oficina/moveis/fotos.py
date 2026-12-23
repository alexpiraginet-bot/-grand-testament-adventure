"""The pictures and the short film, drawn from the matrices that the Swift engine wrote (`motor-*.bin`) and from the clips. `-- PARTS OUT what`: tiras, dupla or filme."""
import os, sys; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ver import *
from peca import moving, posed

parts, out, what = wanted(); os.makedirs(out, exist_ok=True); tmp = lambda n: os.path.join(out, f'_{n}.png')


def engine(name, joints):
    """Frames of the game: place, yaw, and joints as 3x4 matrices."""
    a = np.fromfile(os.path.join(parts, f'motor-{name}.bin'), np.float32).reshape(-1, 4 + 12 * joints).astype(float); return a[:, :4], a[:, 4:].reshape(-1, joints, 4, 3)


def as_drawn(part, place, M):
    """What the vertex function does: four joints, then the instance."""
    P = np.concatenate([part['P'], np.ones((len(part['P']), 1))], 1); w = part['weights'] / 255.0; X = np.einsum('vk,vkab,va->vb', w, M[part['joints']], P); c, s = math.cos(place[3]), math.sin(place[3])
    return np.stack([X[:, 0] * c + X[:, 2] * s, X[:, 1], -X[:, 0] * s + X[:, 2] * c], 1) + place[:3]


BED = .265   # the bed is this far below the water


def posts(s, t):
    """A thin square post under each fixed corner."""
    for i, q in enumerate(t['joints'][:4]):
        P = np.array([[q[0] + a * .025, y, q[2] + b * .025] for y in (0, q[1]) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))]); o = thing(f'poste{i}', P, [[a, b, b + 4] for a, b in ((0, 1), (1, 2), (2, 3), (3, 0))] + [[a, b + 4, a + 4] for a, b in ((0, 1), (1, 2), (2, 3), (3, 0))]); o.data.materials.append(s.plain(f'poste{i}', (.2, .12, .06)))


def show(s, t, P): n = t['near']; s.put(t['name'], P, n['F'], n['UV'], n['C'], t['material'])


if what == 'tiras':
    t = moving(os.path.join(parts, 'rede.pkl')); A, M = engine('rede', 48); s = Stage((3.9, 2.3, .4), (0, .75, 2.5), 25, (640, 480), 40, water=BED); P = []
    for i, f in enumerate((40, 68, 78, 90, 140, 240)): show(s, t, as_drawn(t['near'], A[f], M[f]) + [0, BED, 0]); P.append(s.shot(tmp(f'r{i}')))
    board(P, 3, os.path.join(out, 'tira-rede.jpg'))
    t = moving(os.path.join(parts, 'toldo.pkl')); A, M = engine('toldo', 24); s = Stage((3.2, 1.7, 4.2), (0, 2.35, 0), 30, (640, 480), 40); P = []
    posts(s, t)
    for i, f in enumerate((10, 60, 110, 150, 190, 230)): show(s, t, as_drawn(t['near'], A[f], M[f])); P.append(s.shot(tmp(f't{i}')))
    board(P, 3, os.path.join(out, 'tira-toldo.jpg'))
    t = moving(os.path.join(parts, 'saco.pkl')); s = Stage((1.5, .95, 1.8), (.02, .42, 0), 32, (640, 480), 40); P = []
    for i, (c, f, y) in enumerate((('parado', 0, 0), ('erguer', 14, .2), ('carregar', 8, .85), ('cair', 11, None), ('cair', 17, None), ('cair', 54, None))): X = posed(t, c, f)[0]; show(s, t, X + [0, t['clips'][c]['height'][f] if y is None else y, 0]); P.append(s.shot(tmp(f's{i}')))
    board(P, 3, os.path.join(out, 'tira-saco.jpg'))
    t = moving(os.path.join(parts, 'corda.pkl')); A, M = engine('corda', 16); s = Stage((.3, 1.25, 3.1), (0, .62, 0), 30, (640, 480), 40); P = []
    for i, f in enumerate((0, 14, 30, 38, 46, 89)): show(s, t, as_drawn(t['near'], A[f], M[f])); P.append(s.shot(tmp(f'c{i}')))
    board(P, 3, os.path.join(out, 'tira-corda.jpg'))
elif what == 'dupla':
    t = moving(os.path.join(parts, 'rede.pkl')); z = np.load(os.path.join(parts, 'rede-par.npz')); at, names = z['at'], [str(n) for n in z['names']]; P = []; n = len(z['rest']); s = Stage((2.6, 2.3, 3.2), (0, .1, 0), 32, (640, 480), 40)
    for i, (c, f) in enumerate((('lançar', 30), ('cair', 40), ('puxar', 90), ('monte', 40))):
        k = names.index(c); real = z['T'][at[k] + f]; mine = posed(t, c, f)[0]; low = min(real[:, 1].min(), mine[:, 1].min())
        # Only the sheet, on both sides: the rope and the leads were not simulated, they follow its edge.
        for j, X in enumerate((real, mine[:n])): s.put('pano', X - [0, low - .01, 0], z['F'], t['near']['UV'][:n], t['near']['C'][:n], t['material']); P.append(s.shot(tmp(f'd{i}{j}')))
        print(f'DUPLA {c} {f}: {1000 * np.linalg.norm(real - mine[:n], axis=1).mean():.1f} mm mean in this frame')
    board(P, 2, os.path.join(out, 'rede-simulada-x-esqueleto.jpg'))
else:
    t = moving(os.path.join(parts, 'rede.pkl')); A, M = engine('rede', 48); s = Stage((4.3, 2.3, .2), (0, .75, 2.4), 25, (720, 405), 10, water=BED); os.makedirs(os.path.join(out, 'filme'), exist_ok=True)
    for f in range(48, 318): show(s, t, as_drawn(t['near'], A[f], M[f]) + [0, BED, 0]); s.shot(os.path.join(out, 'filme', f'{f - 48:04d}.png'))
