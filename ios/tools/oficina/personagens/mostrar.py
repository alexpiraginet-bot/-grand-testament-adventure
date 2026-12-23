"""Sheets and films for people: the figure of today and the new one from the same cameras, in the same light, with a word under each row.
`mostrar.py -- antes-depois OUT.jpg OLD.glb OLD_MOTION NEW.glb NEW_MOTION frame`   MOTION: clip@seconds, or a .f32 file of skin matrices that the engine wrote
`mostrar.py -- poses OUT.jpg POSES.glb` · `mostrar.py -- filme OUT_FOLDER OLD.glb OLD_MOTION NEW.glb NEW_MOTION view first last`"""
import os, sys, tempfile
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import blf, bpy, imbuf
import numpy as np
import figura, ver

ver.VIEWS.update(olhos=((.0, 1.675, .55), (0, 1.668, .07), 15, (1200, 700)), retrato=((.22, 1.60, .78), (0, 1.565, .03), 27, (800, 1000)), atras=((-.10, 1.72, -1.15), (0, 1.42, 0), 36, (800, 1000)), mao=((1.0, .95, .75), (.24, .84, .05), 20, (800, 1000)), chao=((1.3, .42, 1.1), (0, .16, .02), 30, (800, 1000)))


def word(a, text, size=34):
    """Writes a word in the upper left corner of a picture (rows from the top)."""
    h, w = a.shape[:2]; b = imbuf.new((int(size * .72 * len(text) + 28), size + 22)); blf.size(0, size); blf.color(0, 1, 1, 1, 1)
    with blf.bind_imbuf(0, b): blf.position(0, 12, 14, 0); blf.draw_buffer(0, text)
    p = os.path.join(tempfile.gettempdir(), 'word.png'); imbuf.write(b, filepath=p); t = ver.load(p); th, tw = min(t.shape[0], h), min(t.shape[1], w); k = np.clip(t[:th, :tw, 3:4] * t[:th, :tw, :1], 0, 1); a = a.copy(); a[:th, :tw, :3] = a[:th, :tw, :3] * .35 * (1 - k) + k; return a


class Actor:
    def __init__(self, path, motion, plain=False): self.f = figura.Figure(path); self.m = motion; self.mat = ver.surface(self.f, plain); self.raw = np.fromfile(motion, '<f4').reshape(-1, len(self.f.skin), 4, 4).transpose(0, 1, 3, 2) if motion.endswith('.f32') else None
    def show(self, frame=None):
        f = self.f
        if self.raw is not None:
            m = np.einsum('vk,vkij->vij', f.W, self.raw[int(frame) % len(self.raw)][f.J]); P = np.einsum('vij,vj->vi', m[:, :3, :3], f.P) + m[:, :3, 3]; N = figura.unit(np.einsum('vij,vj->vi', m[:, :3, :3], f.N)); P, N = P * [-1, 1, -1], N * [-1, 1, -1]
        else: P, N = f.posed(ver.pose_of(f, self.m if frame is None else f'{self.m.split("@")[0]}@{frame}')); P, N = ver.facing(f, P), ver.facing(f, N); P[:, 1] -= P[:, 1].min()
        return ver.body('b', P, N, f.UV, f.F, self.mat)


def shots(scene, actor, views, frame=None, scale=1.0, samples=None):
    o = actor.show(frame); out = []
    for v in views: p = os.path.join(tempfile.gettempdir(), f'm{os.getpid()}.png'); ver.shoot(scene, v, p, scale, samples=samples); out.append(ver.load(p))
    bpy.data.objects.remove(o); return out


if __name__ == '__main__':
    sys.stdout.reconfigure(line_buffering=True); a = sys.argv[sys.argv.index('--') + 1:]; what, out = a[:2]; s = ver.stage()
    if what == 'antes-depois':
        old, om, new, nm, frame = a[2:7]; rows = []
        for path, motion, text in ((old, om, 'antes'), (new, nm, 'depois')):
            who = Actor(path, motion); fr = frame if motion.endswith('.f32') else None; r = shots(s, who, ('lado', 'costas', 'frente', 'atras', 'retrato', 'mao'), fr); rows.append(word(ver.row(r), text))
        w = max(r.shape[1] for r in rows); ver.save(out, np.concatenate([np.pad(r, ((0, 8), (0, w - r.shape[1]), (0, 0))) for r in rows], 0), 90)
    elif what == 'poses':
        f = figura.Figure(a[2]); names = [c for c in f.clips if c not in ('walk', 'idle', 'run', 'talk', 'haul') and 'walk' not in c]; cols = []; mat = ver.surface(f)
        for n in names:
            P, N = f.posed(f.at(n, 0)); P, N = ver.facing(f, P), ver.facing(f, N); P[:, 1] -= P[:, 1].min(); o = ver.body('b', P, N, f.UV, f.F, mat); pair = []
            for v in ('tres', 'costas'): p = os.path.join(tempfile.gettempdir(), f'm{os.getpid()}.png'); ver.shoot(s, v, p, .8); pair.append(ver.load(p))
            bpy.data.objects.remove(o); cols.append(word(np.concatenate(pair, 0), dict(bracos='braços erguidos', aberto='braços abertos').get(n, n), 26))
        ver.save(out, ver.row(cols), 90)
    elif what == 'filme':
        old, om, new, nm, view, first, last = a[2:9]; os.makedirs(out, exist_ok=True); cast = [Actor(old, om), Actor(new, nm)]
        for i in range(int(first), int(last)): pair = [shots(s, c, (view,), i, .72, 20)[0] for c in cast]; ver.save(os.path.join(out, f'{i:04d}.png'), ver.row([word(p, t, 28) for p, t in zip(pair, ('antes', 'depois'))], 4))
    elif what == 'fases':   # OUT.jpg GLB MOTION view first last count [scale]: one stride in equal parts
        actor, view, first, last, n = Actor(a[2], a[3]), a[4], float(a[5]), float(a[6]), int(a[7]); row = []
        for i in range(n): k = first + (last - first) * i / n; row.append(word(shots(s, actor, (view,), k if '@' in a[3] else int(round(k)), float(a[8]) if len(a) > 8 else .5, 16)[0], str(i + 1), 26))
        ver.save(out, np.concatenate([ver.row(row[:n // 2]), ver.row(row[n // 2:])], 0), 90)
    elif what == 'compara':   # OUT.jpg OLD.glb OLD_MOTION NEW.glb NEW_MOTION view first last count: the same stride, before above after
        rows = []; view, first, last, n = a[6], float(a[7]), float(a[8]), int(a[9])
        for path, motion, text in ((a[2], a[3], 'antes'), (a[4], a[5], 'depois')):
            who = Actor(path, motion); rows.append(ver.row([word(shots(s, who, (view,), int(round(first + (last - first) * i / n)), .42, 12)[0], f'{text} {i + 1}', 22) for i in range(n)]))
        w = max(r.shape[1] for r in rows); ver.save(out, np.concatenate([np.pad(r, ((0, 8), (0, w - r.shape[1]), (0, 0))) for r in rows], 0), 88)
    print('FEITO', out)
