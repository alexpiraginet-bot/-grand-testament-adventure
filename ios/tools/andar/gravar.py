# gravar.py [--conferir]: ios/Dados/movimento.bin, the continuous recordings that the bodies of the game play back (Walk/MotionLibrary.swift).
# Any skeleton in a BVH file comes to the 21 parts of WalkPose, on a path without the sway and without the lean of the bends of a small hall. Runs with the
# Python of Blender (numpy). Recordings: The 100STYLE Dataset (CC BY 4.0, Ian Mason, Sebastian Starke, Taku Komura) and, when they are there, the motion
# capture database of Carnegie Mellon University (mocap.cs.cmu.edu, free for all uses). Folders: CEM_ESTILOS and CMU_BVH.
import glob, json, os, struct, sys
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
from bvh import *
OUT = f'{HERE}/../../Dados/movimento.bin'
CMU = os.environ.get('CMU_BVH', 'D:/BentoLabs/00-Ferramentas/pacotes-ia/cmu/bvh')
RATE = 60
# Name in the game: the recordings, the slowest speed in legs per second that is of use, and how much of the movement of some parts around their mean is
# kept. The person plays a manner now and then: his forearms pump as nobody's do, or his upper arms hang still.
# `trunk` does the same with how pelvis and back nod, turn and tip to the sides, `ribs` with the back alone: people in a laboratory walk with less of it than
# somebody in a film, whom one sees from behind and from afar. `high` lifts the hips of whoever ran with bent knees to that mean height, in lengths of the leg.
def cmu(person, a, b): return [f'cmu/{person}{i:02}' for i in range(a, b)]
CHANGE = dict(Arm=1.25, Fore=1.35, trunk=(1, 1.2, 1), ribs=(1, 1.35, 1.7), made=False, head=0.6, whole=True, wild=4)
TAKES = {'largo': (['Heavyset_FW'], 0.55, dict(Arm=1.2, trunk=(0.6, 1, 1.4))), 'firme': (['Proud_FW'], 0.6, dict(Arm=1.7, Fore=0.45, trunk=(0.6, 1, 1.2))),
         # People who just walk, three seconds at a time, from one end of a hall to the other: nothing of them is `made`.
         'passeio': (cmu('35_', 1, 17) + cmu('35_', 28, 35) + cmu('16_', 11, 17) + ['cmu/16_47', 'cmu/16_58', 'cmu/16_31', 'cmu/16_32'], 0.95, dict(Arm=1.35, Fore=1.5, trunk=(1, 1.3, 1), ribs=(1, 1.45, 2.1), made=False, head=0.6)),
         'ligeiro': (cmu('16_', 21, 27) + ['cmu/16_30'], 1.6, dict(Arm=1.2, Fore=1.35, ribs=(1, 1.3, 2.1), made=False, head=0.6)),
         # People who run, as they were recorded: easily at about 3 m/s, and at 4 and more.
         'trote': (cmu('35_', 17, 27) + ['cmu/16_35', 'cmu/16_36'] + cmu('09_', 1, 10) + ['cmu/09_11'], 2.5, dict(made=False, head=0.6, trunk=(0.7, 1, 1), wild=4)),
         'corrida': (['cmu/16_45', 'cmu/16_46', 'cmu/104_37', 'cmu/104_48', 'cmu/127_06', 'cmu/127_07', 'cmu/127_08'], 4.1, dict(made=False, head=0.6, trunk=(0.7, 1, 1), high=1.09, wild=4)),
         # From standing into a run, and from a run until he stands.
         'partida': (['cmu/104_53', 'cmu/127_03', 'cmu/127_04', 'cmu/16_55', 'cmu/16_56'], 0.35, dict(made=False, head=0.6, trunk=(0.7, 1, 1), high=1.055, changes=True, wild=4)),
         'parada': (['cmu/16_08', 'cmu/16_57', 'cmu/104_56', 'cmu/104_57', 'cmu/104_09', 'cmu/104_10', 'cmu/127_16'], 0.35, dict(made=False, head=0.6, trunk=(0.7, 1, 1), high=1.08, changes=True, wild=4)),
         # How somebody who stands sets off to walk, two of them while they turn, how he stops and how he goes round a corner: with all that his trunk does
         # then (`whole`), and not only what comes back with every stride.
         'saida': (['cmu/16_31', 'cmu/16_32', 'cmu/104_19@0-3.3', 'cmu/104_35@0-4', 'cmu/104_27@0.4-2.6', 'cmu/104_39@0.4-2.6'], 0.1, dict(CHANGE, changes=True, plan=True, bend=6)),
         'chegada': (['cmu/16_33', 'cmu/16_34', 'cmu/104_19@4-7.6', 'cmu/104_35@4.6-8.8'], -1, dict(CHANGE, changes=True, plan=True)),
         'esquina': (cmu('16_', 27, 31) + cmu('16_', 23, 27) + cmu('16_', 17, 21), 0.6, dict(CHANGE, bend=6, plan=True)),
         # The people of the street, slower than the ones above, each manner by somebody who played it. `seconds`: only the longest stretches, that much in all.
         # `swing` is WALKERS for these: who walks slowly swings and turns by less, and nothing swings that holds a basket or lies on the back.
         'calmo': (['Neutral_FW'], 0.6, dict(seconds=40, Arm=1.4, trunk=(0.7, 1, 1.2), swing={('Arm', 0): 18, ('Fore', 0): 26, ('chest', 1): 10})),
         'abatido': (['Depressed_FW'], 0.55, dict(seconds=30, Arm=1.2, trunk=(0.6, 1, 1.2), swing={('Arm', 0): 11, ('Fore', 0): 14, ('chest', 1): 7, ('Collar', 1): 7})),
         'recolhido': (['Monk_FW'], 0.45, dict(seconds=26, trunk=(0.6, 1, 1.2), swing={('Arm', 0): 8, ('Fore', 0): 10, ('chest', 1): 6, ('Collar', 1): 6})),
         'curvado': (['BentForward_FW'], 0.7, dict(seconds=30, trunk=(0.7, 1, 1), swing={('Arm', 0): 17, ('Fore', 0): 22, ('chest', 1): 9})),
         'alegre': (['Elated_FW'], 0.9, dict(seconds=32, trunk=(0.7, 1, 1), swing={('Arm', 0): 26, ('Fore', 0): 40, ('chest', 1): 14})),
         'ombros': (['SwingShoulders_FW'], 0.6, dict(seconds=36, trunk=(0.7, 1, 1), swing={('Arm', 0): 20, ('Fore', 0): 26, ('chest', 1): 14, ('chest', 2): 8})),
         'cesto': (['GracefulArms_FW'], 0.7, dict(seconds=32, Arm=0.3, Fore=0.3, trunk=(0.7, 1, 1.2), swing={('Arm', 0): 0, ('Fore', 0): 0, ('hips', 1): 10, ('chest', 1): 4, ('Collar', 1): 4})),
         # Round on one place, one foot after the other. He did it slowly and strayed by a step meanwhile: only how the body turns over its feet is taken.
         'giro': (['StartStop_FW@253.9-256.5', 'StartStop_FW@29.2-32.75', 'StartStop_FW@189.95-193.5', 'StartStop_FW@13.55-15.75', 'StartStop_FW@290.4-293.35', 'StartStop_FW@287.2-290.3'], -1,
                  dict(made=False, whole=True, trunk=(1, 1, 1), head=0.8, bend=6, plan='spot'))}
# Whoever goes somewhere keeps his head calm; this actor swings his.
HEAD = 0.5
# How much of the difference between the places where his feet come down is kept.
EVEN = 0.35

PARTS = ['hips', 'waist', 'chest', 'neck', 'head', 'leftCollar', 'leftArm', 'leftFore', 'leftHand', 'rightCollar', 'rightArm', 'rightFore', 'rightHand',
         'leftThigh', 'leftShin', 'leftFoot', 'leftToes', 'rightThigh', 'rightShin', 'rightFoot', 'rightToes']
ABOVE = [-1, 0, 1, 2, 3, 2, 5, 6, 7, 2, 9, 10, 11, 0, 13, 14, 15, 0, 17, 18, 19]
# The mean stride of somebody who walks at about 1.4 m/s: part, axis (0 swings back, 1 turns to the left, 2 lifts the left side), degrees from one end to the other,
# and where in the stride, 0 being the moment at which the left foot is farthest ahead. TAKES may ask for other sizes.
WALKERS = [('hips', 1, 12, 180), ('waist', 1, 1, 0), ('chest', 1, 12, 0), ('hips', 2, 5, -100), ('chest', 2, 6, 100),
           ('leftCollar', 1, 12, 0), ('rightCollar', 1, 12, 0), ('leftCollar', 2, 7, 100), ('rightCollar', 2, 7, 100),
           ('leftArm', 0, 21, 0), ('rightArm', 0, 21, 180), ('leftFore', 0, 38, -8), ('rightFore', 0, 38, 172)]
# The hands are never driven: the file leaves them out.
KEPT = [i for i, p in enumerate(PARTS) if 'Hand' not in p]
def sides(trunk, arm, leg): return trunk + ['Left' + a for a in arm] + ['Right' + a for a in arm] + ['Left' + a for a in leg] + ['Right' + a for a in leg]
SKELETONS = {
    '100style': sides(['Hips', 'Chest2', 'Chest4', 'Neck', 'Head'], ['Collar', 'Shoulder', 'Elbow', 'Wrist'], ['Hip', 'Knee', 'Ankle', 'Toe']),
    # As converted by Bruce Hahne; the first frame stands in a T.
    'cmu': sides(['Hips', 'Spine', 'Spine1', 'Neck1', 'Head'], ['Shoulder', 'Arm', 'ForeArm', 'Hand'], ['UpLeg', 'Leg', 'Foot', 'ToeBase'])}


def smooth(x, seconds, rate=RATE):
    """A soft mean over about that time; the ends go on as they came."""
    n = max(3, int(seconds * rate) | 1); k = np.hanning(n + 2)[1:-1]; k /= k.sum(); y = np.asarray(x, float).reshape(len(x), -1)
    p = np.pad(y, ((n // 2, n // 2), (0, 0)), 'reflect', reflect_type='odd'); return np.stack([np.convolve(p[:, i], k, 'valid') for i in range(y.shape[1])], 1).reshape(np.shape(x))


def roll(pitch):
    """Metres that the ankle goes back when the foot rolls: heelRoll in Hero/FootPlacement.swift."""
    return 0.102 * np.sin(pitch) + np.where(pitch > 0, 0.052, -0.137) * (1 - np.cos(pitch))


class Take:
    """A recording on the 21 parts: `w` their turns against how the person stands in a T, in the world; places in lengths of the leg."""

    def __init__(self, name, wild=2.5):
        # NAME@from-to: only those seconds of it.
        name, _, part = name.partition('@')
        m = Motion(f'{CMU}/{name[4:]}.bvh' if name.startswith('cmu/') else name, cut=not part); kind = '100style' if 'Chest2' in m.joints else 'cmu'; names = SKELETONS[kind]; idx = [m.of(j) for j in names]
        rest = np.array([0, 0, 0, 1.0]) if kind == '100style' else self.standing(m, idx)
        # The units of that database: an inch by 0.45.
        if kind == 'cmu': m.place = m.place * 5.6444
        skip = 0 if kind == '100style' else 1; hop = max(1, round(1 / m.step / RATE)); at = slice(skip, None, hop)
        if part: a, b = (int(float(x) / m.step) for x in part.split('-')); at = slice(skip + a, skip + b, hop)
        self.short = kind == 'cmu'; self.name = name.split('/')[-1]; self.w = quat_mul(m.world[at][:, idx], quat_inv(rest)); p = {q: m.place[at][:, i] for q, i in zip(PARTS, idx)}
        def bone(a, b): return np.median(np.linalg.norm(p[a] - p[b], axis=1))
        self.leg = np.mean([bone(s + 'Thigh', s + 'Shin') + bone(s + 'Shin', s + 'Foot') for s in ('left', 'right')])
        self.p = {k: v / self.leg for k, v in p.items()}
        # The game has its pelvis between the hip joints. The root of the short recordings lies a hand higher, in the loins.
        if kind == 'cmu': self.p['hips'] = (self.p['leftThigh'] + self.p['rightThigh']) / 2
        # Heel, ball and tip of each foot, seen from the ankle of somebody who stands.
        # Those of the short recordings have an ankle and a ball that lie lower than the joints of the bodies of the game: the sole is put as far below them that
        # the ankle stands as high as in the others.
        self.sole = (0.128, 0.012)
        if self.short: self.sole = (0.146, 0.146 - np.mean([(m.place[0, m.of(a + 'Foot')] - m.place[0, m.of(a + 'ToeBase')])[1] for a in ('Left', 'Right')]) / self.leg)
        self.n = len(self.w); self.jumps = np.zeros(self.n, bool); self.bends = 4; self.mended = {}
        if self.short: self.clean(wild)
        self.level()

    def standing(self, m, idx):
        """The turns of the joints in the T of the first frame, whose arms hang by some degrees: here they lie level, and the legs straight down."""
        rest = m.world[0, idx].copy()
        for i, p in enumerate(PARTS):
            line = (np.array([1.0 if 'left' in p else -1, 0, 0]) if any(k in p for k in ('Arm', 'Fore')) else np.array([0, -1.0, 0]) if 'Thigh' in p or 'Shin' in p else None)
            if line is None: continue
            d = m.place[0, idx[i + 1]] - m.place[0, idx[i]]; d /= np.linalg.norm(d); q = np.append(np.cross(d, line), 1 + d @ line); rest[i] = quat_mul(q / np.linalg.norm(q), rest[i])
        return rest

    def ankles(self):
        """In some files a heel hides behind the runner, and his foot turns right over for some pictures. No ankle points the toes down by more than 55 degrees
        or up by more than 40: where the file says so the foot goes on from the last good picture to the next one."""
        for s in ('left', 'right'):
            shin, foot, toes = (PARTS.index(s + k) for k in ('Shin', 'Foot', 'Toes')); q = quat_mul(quat_inv(self.w[:, shin]), self.w[:, foot]); q *= np.where(q[:, 3:] < 0, -1, 1)
            bent = np.degrees(2 * np.arctan2(q[:, 0], q[:, 3])); bad = np.flatnonzero((bent > 55) | (bent < -40)); tip = quat_mul(quat_inv(self.w[:, foot]), self.w[:, toes]); self.mended[s] = len(bad)
            if not len(bad): continue
            out = np.zeros(self.n, bool)
            for i in bad: out[max(0, i - 4):i + 5] = True
            good = np.flatnonzero(~out); t = np.arange(self.n)
            for k in (q, tip):
                for i in range(1, len(good)): k[good[i]] *= 1 if k[good[i]] @ k[good[i - 1]] > 0 else -1
                new = np.stack([np.interp(t, good, k[good, c]) for c in range(4)], 1); k[:] = new / np.linalg.norm(new, axis=1)[:, None]
            ball = np.median(turn(quat_inv(self.w[good, foot]), self.p[s + 'Toes'][good] - self.p[s + 'Foot'][good]), 0)
            self.w[:, foot] = quat_mul(self.w[:, shin], q); self.w[:, toes] = quat_mul(self.w[:, foot], tip); self.p[s + 'Toes'] = np.where(out[:, None], self.p[s + 'Foot'] + turn(self.w[:, foot], ball), self.p[s + 'Toes'])

    def clean(self, wild):
        """Those files are as the markers were seen: they tremble, and where one was lost a part jumps for some pictures. A median takes the jumps, a short mean
        the trembling, and `jumps` marks what is left of them: a part that changes its turn by more than `wild` radians a second from one picture to the next.
        The forearms of a runner do that by up to 3.6."""
        def calm(x, seconds):
            y = np.pad(x, ((3, 3),) + ((0, 0),) * (x.ndim - 1), 'edge'); return smooth(np.median(np.stack([y[i:i + self.n] for i in range(7)]), 0), seconds)
        self.ankles(); q = self.w.copy()
        for i in range(1, self.n): q[i] *= np.where((q[i] * q[i - 1]).sum(-1, keepdims=True) < 0, -1, 1)
        legs = [i for i, p in enumerate(PARTS) if any(k in p for k in ('Thigh', 'Shin', 'Foot', 'Toes'))]; soft = calm(q, 0.13); soft[:, legs] = calm(q[:, legs], 0.08)
        self.w = soft / np.linalg.norm(soft, axis=-1, keepdims=True); self.p = {k: calm(v, 0.13 if k == 'hips' else 0.08) for k, v in self.p.items()}
        d = quat_mul(self.w[1:], quat_inv(self.w[:-1])); d = d[..., :3] * np.where(d[..., 3:] < 0, -2, 2) * RATE; jerk = np.linalg.norm(np.diff(d, axis=0), axis=-1); up = [i for i in range(len(PARTS)) if i not in legs and 'Hand' not in PARTS[i]]
        for i in np.flatnonzero((jerk[:, up] > wild).any(1)): self.jumps[max(0, i - 3):i + 6] = True

    def points(self, s):
        q, a, b = self.w[:, PARTS.index(s + 'Foot')], self.p[s + 'Foot'], self.p[s + 'Toes']; t = self.w[:, PARTS.index(s + 'Toes')]
        heel, ball = self.sole; under = turn(q, np.array([0, -ball, 0])) if not self.short else np.array([0, -ball, 0])
        return np.stack([a + turn(q, np.array([0, -heel, -0.063])), b + under, b + (turn(t, np.array([0, -ball, 0.075])) if not self.short else under + turn(t, np.array([0, 0, 0.075])))], 1)

    def level(self):
        """The floor of the hall is not even: the lowest point of the feet tells where it was."""
        y = np.minimum(self.points('left')[:, :, 1].min(1), self.points('right')[:, :, 1].min(1)); n = int(0.9 * RATE)
        if self.short:
            # That hall leans by up to two centimetres a metre.
            way = self.p['hips'][:, [0, 2]]; far = np.linalg.norm(way - way[0], axis=1); m = RATE // 2; at = range(0, self.n - m + 1, 10)
            lows = np.array([(far[a:a + m][k], y[a:a + m][k]) for a in at for k in [np.argsort(y[a:a + m])[m // 8]]]); slope = np.polyfit(lows[:, 0], lows[:, 1], 1)[0] if np.ptp(far) > 1.5 else 0
            floor = slope * far
            # A foot that bears has its ankle as high as in the long recordings.
            floor = floor + np.percentile(np.minimum(self.p['leftFoot'][:, 1], self.p['rightFoot'][:, 1]) - floor, 12) - 0.148
            for v in self.p.values(): v[:, 1] -= floor
            return
        low = np.array([np.percentile(y[max(0, i - n):i + n + 1], 12) for i in range(0, len(y), 6)]); floor = smooth(np.interp(np.arange(len(y)), np.arange(0, len(y), 6), low), 1.5)
        for v in self.p.values(): v[:, 1] -= floor

    def contacts(self):
        """1 while a foot bears on the ground: from the strike of the heel until the ball leaves. The tip rolls on for a moment longer."""
        # Whoever runs comes down on a foot that is still quick, and leaves from its tip.
        pace = np.linalg.norm(np.gradient(smooth(self.p['hips'][:, [0, 2]], 0.4), axis=0), axis=1) * RATE * self.leg; k = np.clip((pace - 2.1) / 0.6, 0, 1); k = k * k * (3 - 2 * k)
        out = []
        for s in ('left', 'right'):
            q = self.points(s); v = np.linalg.norm(np.gradient(smooth(q, 0.05), axis=0), axis=2) * RATE * self.leg; h = q[:, :, 1] * self.leg
            tilt = turn(self.w[:, PARTS.index(s + 'Foot')], np.array([0, 0, 1.0]))[:, 1]
            still = (((v < (0.6 + 1.5 * k)[:, None]) & (h < 0.035)).any(1) & ~((tilt < -0.45 - 0.33 * k) & (h[:, 1] > 0.014)) & (tilt > -0.80)).astype(int)
            for value, least in ((0, 0.10), (1, 0.12)):
                # Neither a moment in the air nor one on the ground that is too short to be one.
                e = np.flatnonzero(np.diff(np.concatenate([[1 - value], still, [1 - value]]) == value)); e = e.reshape(-1, 2)
                for a, b in e:
                    if b - a < least * RATE and a > 0 and b < len(still): still[a:b] = 1 - value
            out.append(still)
        out = np.stack(out, 1)
        # The first pictures of a short file tremble: nobody who walks hangs in the air there and lands right after.
        if self.short and not out[0].any():
            i = int(np.argmax(out.any(1)))
            if i < 5: out[:i, out[i] == 1] = 1
        return out

    def shuffles(self):
        """1 while a foot bears, of somebody who turns on one place: he hardly lifts them, but the one that goes round has no point that rests."""
        out = np.ones((self.n, 2), int)
        for i, s in enumerate(('left', 'right')):
            p = self.points(s); v = np.linalg.norm(np.gradient(smooth(p, 0.05), axis=0), axis=2).min(1) * RATE * self.leg; side = turn(self.w[:, PARTS.index(s + 'Foot')], np.array([-1.0, 0, 0]))
            round = np.abs(np.gradient(smooth(np.unwrap(np.arctan2(side[:, 2], -side[:, 0])), 0.1))) * RATE; up = np.convolve((v > 0.11) | (round > 0.66), np.ones(5), 'same') > 2.5
            for a, b in np.flatnonzero(np.diff(np.concatenate([[0], up.astype(int), [0]]))).reshape(-1, 2):
                if b - a > 0.3 * RATE: out[a:b, i] = 0
        # One foot after the other, and both bear at the beginning and at the end.
        for a, b in np.flatnonzero(np.diff(np.concatenate([[0], (out.sum(1) == 0).astype(int), [0]]))).reshape(-1, 2): out[a:b, int(out[a - 1, 0] == 1)] = 1
        out[:4] = 1; out[-4:] = 1; return out

    def plant(self, down):
        """Markers and floor give, and a foot that bears seems to creep by some centimetres. It stands where it was for most of that time; only the
        ankle moves as the foot rolls over heel and ball. What is taken away here comes back while the foot is in the air."""
        for i, s in enumerate(('left', 'right')):
            ahead = turn(self.w[:, PARTS.index(s + 'Foot')], np.array([0, 0, 1.0])); pitch = np.arcsin(np.clip(ahead[:, 1], -1, 1)); flat = ahead[:, [0, 2]] / np.linalg.norm(ahead[:, [0, 2]], axis=1)[:, None]
            place = self.p[s + 'Foot'][:, [0, 2]] + flat * roll(pitch)[:, None] / self.leg; off = np.full((self.n, 2), np.nan)
            for a, b in np.flatnonzero(np.diff(np.concatenate([[0], down[:, i], [0]]))).reshape(-1, 2):
                k = np.abs(pitch[a:b]) < 0.2; still = np.median(place[a:b][k] if k.sum() > 3 else place[a:b], 0); off[a:b] = still - place[a:b]
            known = np.flatnonzero(~np.isnan(off[:, 0]))
            for a, b in zip(known, known[1:]):
                if b - a > 1: u = np.linspace(0, 1, b - a + 1)[1:-1, None]; u = u * u * (3 - 2 * u); off[a + 1:b] = off[a] * (1 - u) + off[b] * u
            off = np.nan_to_num(off)
            for q in ('Foot', 'Toes'): self.p[s + q][:, [0, 2]] += off

    def settle(self, down):
        """Somebody who springs goes up on the toes of the foot that carries him while the other one passes. The heel stays down here until the foot begins to
        push off, and hips, trunk and head come down by as much as that ankle does: the leg keeps the bend that was recorded."""
        fall = np.zeros((self.n, 2))
        for i, s in enumerate(('left', 'right')):
            foot = PARTS.index(s + 'Foot'); ahead = turn(self.w[:, foot], np.array([0, 0, 1.0])); pitch = np.arcsin(np.clip(ahead[:, 1], -1, 1)); share = np.ones(self.n)
            for a, b in np.flatnonzero(np.diff(np.concatenate([[0], down[:, i], [0]]))).reshape(-1, 2):
                u = np.clip((np.linspace(0, 1, b - a) - 0.5) / 0.35, 0, 1); share[a:b] = 0.12 + 0.88 * u * u * (3 - 2 * u)
            less = np.where(pitch < 0, -pitch * (1 - share), 0); flat = np.stack([ahead[:, 2], 0 * pitch, -ahead[:, 0]], 1); flat /= np.linalg.norm(flat, axis=1)[:, None]
            # Around the ball, which stays. A turn around the line to his left brings the tip of the foot down, so this one goes the other way.
            q = np.concatenate([-flat * np.sin(less / 2)[:, None], np.cos(less / 2)[:, None]], 1); ball = self.p[s + 'Toes']; old = self.p[s + 'Foot']; new = ball + turn(q, old - ball)
            fall[:, i] = np.where(down[:, i] == 1, new[:, 1] - old[:, 1], 0); self.p[s + 'Foot'] = new; self.w[:, foot] = quat_mul(q, self.w[:, foot])
        drop = smooth(fall.min(1), 0.1)
        for k, v in self.p.items():
            if k not in ('leftFoot', 'rightFoot', 'leftToes', 'rightToes'): v[:, 1] += drop

    def path(self, down):
        """The way without the sway: the mean over exactly the stride of that moment, moved back out of the bends where a mean cuts them short."""
        if self.plan == 'spot':
            h = self.p['hips'][:, [0, 2]]; face = turn(self.w[:, 0], np.array([0, 0, 1.0])) + turn(self.w[:, 2], np.array([0, 0, 1.0])); self.span = np.ones(self.n)
            self.yaw = smooth(np.unwrap(np.arctan2(face[:, 0], face[:, 2])), 0.3); return smooth(h, 0.9)
        strikes = [np.flatnonzero(np.diff(down[:, i]) == 1) + 1 for i in (0, 1)]; t = np.arange(self.n); spans = []
        for e in strikes:
            if len(e) > 1: d = np.diff(e); ok = (d > 0.45 * RATE) & (d < 2.2 * RATE); spans.append(np.interp(t, ((e[1:] + e[:-1]) / 2)[ok], d[ok]))

        # Who takes two steps has no stride that could be counted.
        if self.plan: self.span = np.ones(self.n); return self.planned()
        if self.short: return self.way_of_short(strikes)
        span = smooth(np.median(spans, 0) if len(spans) == 1 else np.mean(spans, 0), 0.8); self.span = span / RATE; mean = self.slow(self.p['hips'][:, [0, 2]])
        bent = smooth(np.gradient(np.gradient(mean, axis=0), axis=0), 0.5); return mean - bent * (span ** 2 / 24)[:, None]

    def way_of_short(self, strikes):
        """Three seconds have no room for a mean over a stride. The way is a soft curve in time, and what comes back with every stride is taken off it. The
        stride is counted from foot to foot, so that it may grow quicker."""
        at = sorted([(e, 0.5 * i) for i in (0, 1) for e in strikes[i]]); t = np.arange(self.n); count = []
        for e, half in at:
            n = np.round((count[-1][1] + 0.5 - half) if count else 0) + half
            if not count or e > count[-1][0]: count.append((e, n))
        x, y = np.array([c[0] for c in count], float), np.array([c[1] for c in count], float)
        first, last = (y[1] - y[0]) / (x[1] - x[0]), (y[-1] - y[-2]) / (x[-1] - x[-2])
        self.phase = np.where(t < x[0], y[0] + (t - x[0]) * first, np.where(t > x[-1], y[-1] + (t - x[-1]) * last, np.interp(t, x, y)))
        self.phase = smooth(self.phase, 0.35); self.span = 1 / np.maximum(0.2, smooth(np.gradient(self.phase), 0.4) * RATE)
        return self.slow(self.p['hips'][:, [0, 2]])

    def planned(self):
        """Who sets off, stops or goes round one corner: a straight line, or two with one soft bend between them. His speed is a soft mean of what the hips did
        along it, so that it is nothing while he stands, and what they do beside the line stays his. `yaw` is where he faces: in a corner before he goes there."""
        h = self.p['hips'][:, [0, 2]]; t = np.arange(self.n) / RATE; face = turn(self.w[:, 0], np.array([0, 0, 1.0])) + turn(self.w[:, 2], np.array([0, 0, 1.0])); face = smooth(np.unwrap(np.arctan2(face[:, 0], face[:, 2])), 0.4)
        def way(yaw):
            d = np.stack([np.sin(yaw), np.cos(yaw)], 1); u = np.linspace(-1, 1, self.n); steps = np.stack([np.concatenate([[[0, 0]], np.cumsum((d * u[:, None] ** k)[1:], 0) / RATE]) for k in range(4)], 2)
            a = np.concatenate([steps, np.repeat(np.eye(2)[None], self.n, 0)], 2).reshape(-1, 6); x, _, _, _ = np.linalg.lstsq(a, h.reshape(-1), rcond=None); s = (a @ x).reshape(-1, 2); return s, ((s - h) ** 2).sum()
        if np.ptp(face) < 0.5:
            a, b = h[0], h[-1]; d = (b - a) / np.linalg.norm(b - a); far = smooth(h @ d, 0.6); side = np.array([d[1], -d[0]]); u = np.linspace(-1, 1, self.n)[:, None] ** np.arange(3)
            use = np.linalg.norm(np.gradient(smooth(h, 0.4), axis=0), axis=1) * RATE > 0.35; beside = h @ side; beside = u @ np.linalg.lstsq(u[use], beside[use], rcond=None)[0]
            self.yaw = np.full(self.n, np.arctan2(d[0], d[1])); return far[:, None] * d + np.clip(beside, beside[use].min(), beside[use].max())[:, None] * side
        def yaw(x): return x[0] + x[1] * ease((t - x[2]) / max(0.25, x[3]))
        n = RATE // 2; a, b = h[n] - h[0], h[-1] - h[-1 - n]; first = np.arctan2(a[0], a[1]); all = (np.arctan2(b[0], b[1]) - first + np.pi) % (2 * np.pi) - np.pi
        x = min(([first, all, m, w] for m in np.arange(0, t[-1] - 0.3, 0.1) for w in (0.4, 0.7, 1.0)), key=lambda x: way(yaw(x))[1]); step = [0.1, 0.15, 0.1, 0.15]; least = way(yaw(x))[1]
        for _ in range(60):
            better = False
            for i in range(4):
                for sign in (1, -1):
                    y = list(x); y[i] += sign * step[i]; q = way(yaw(y))[1]
                    if q < least: x, least, better = y, q, True
            if not better: step = [s / 2 for s in step]
        s = way(yaw(x))[0]; d = np.stack([np.sin(yaw(x)), np.cos(yaw(x))], 1); self.yaw = face; self.corner = np.round(np.degrees(x[1]))
        return s + d * smooth(((h - s) * d).sum(1), 0.6)[:, None]

    def along(self, p, s, v):
        """A place as somebody on the way counts it: metres ahead of him along the bend, and beside it. The outer foot of a bend goes farther than the inner
        one; counted like this both go as far, and a foot that bears goes back exactly as fast as he goes ahead."""
        far = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(s, axis=0), axis=1) + 1e-7)]); flat = p[:, [0, 2]]; own = far; at = far.copy(); yaw = smooth(np.unwrap(np.arctan2(v[:, 0], v[:, 1])), 0.1)
        # Before the first picture and after the last one he went on as he went: a foot reaches farther than the way that was recorded.
        def on(i): return 2 * np.array([np.sin(yaw[i]), np.cos(yaw[i])])
        s = np.concatenate([[s[0] - on(0)], s, [s[-1] + on(-1)]]); far = np.concatenate([[-2], far, [far[-1] + 2]]); yaw = np.concatenate([yaw[:1], yaw, yaw[-1:]])
        for _ in range(12):
            q = np.stack([np.interp(at, far, s[:, i]) for i in (0, 1)], 1); y = np.interp(at, far, yaw); d = flat - q; at = at + 0.7 * (d[:, 0] * np.sin(y) + d[:, 1] * np.cos(y))
        return np.stack([d[:, 0] * np.cos(y) - d[:, 1] * np.sin(y), p[:, 1], at - own], 1)

    def cut(self, slowest):
        """Of who sets off or stops only the part in which he moves: his way is no soft curve while he just stands there."""
        pace = np.linalg.norm(np.gradient(smooth(self.p['hips'][:, [0, 2]], 0.3), axis=0), axis=1) * RATE; use = np.flatnonzero(pace > max(0.1, slowest)); a, b = max(0, use[0] - 9), min(self.n, use[-1] + (10 if slowest > 0 else 24))
        self.w = self.w[a:b]; self.p = {k: v[a:b] for k, v in self.p.items()}; self.jumps = self.jumps[a:b]; self.n = b - a; self.bends = 6

    def bake(self, tone, slowest):
        if tone.get('changes'): self.cut(slowest)
        whole = tone.get('whole', False); self.most, self.plan = tone.get('bend', 1.35), tone.get('plan'); spot = self.plan == 'spot'; down = self.shuffles() if spot else self.contacts()
        if tone.get('springs'): self.settle(down)
        self.plant(down); s = self.path(down); v = smooth(np.gradient(s, axis=0) * RATE, 0.3); speed = np.linalg.norm(v, axis=1)
        face = turn(self.w[:, 0], np.array([0, 0, 1.0])) + turn(self.w[:, 2], np.array([0, 0, 1.0])); face = smooth(np.unwrap(np.arctan2(face[:, 0], face[:, 2])), 0.9)
        # Who hardly moves goes where he looks.
        k = np.clip((speed - 0.25) / 0.35, 0, 1); off = np.arctan2(v[:, 0], v[:, 1]) - face; off = (off + np.pi) % (2 * np.pi) - np.pi; yaw = smooth(face + off * k * (np.abs(off) < 1.2), 0.25)
        if self.plan: yaw = self.yaw

        bend = np.gradient(yaw) * RATE
        v = smooth(np.gradient(s, axis=0) * RATE, 0.2); back = quat_inv(about(1, yaw)); w = quat_mul(back[:, None], self.w)
        def over(p): d = p.copy(); d[:, [0, 2]] -= s; return turn(back, d)
        # Who turns on one place goes nowhere.
        if spot: v = v * 0
        hips, feet = over(self.p['hips']), np.stack([over(self.p[k]) if spot else self.along(self.p[k], s, v) for k in ('leftFoot', 'rightFoot')], 1)
        if 'springs' in tone: rise = self.slow(hips[:, 1]); hips[:, 1] = rise + tone['springs'] * (hips[:, 1] - rise)
        # In a bend a body leans inwards, its feet go outside of it and it looks ahead round the corner. On the straight ways of the game all this would be
        # a man who hangs to one side: what lasts longer than a stride goes back to the middle, what happens within one stays.
        if not whole: aside = self.slow(feet[:, :, 0].mean(1)); feet[:, :, 0] -= aside[:, None]; hips[:, 0] -= self.slow(hips[:, 0])
        speed = np.linalg.norm(v, axis=1); self.short or self.even(feet, down, speed, slowest)
        trunk = [i for i, p in enumerate(PARTS) if not any(k in p for k in ('Thigh', 'Shin', 'Foot', 'Toes'))]; use = speed > (-1 if spot else 0.5); mean = middle(w[use])
        for i in trunk[:5]:
            q = w[:, i] * np.where((w[:, i] * mean[i]).sum(-1, keepdims=True) < 0, -1, 1); q = np.repeat(mean[i:i + 1], self.n, 0) if whole else self.slow(q); q /= np.linalg.norm(q, axis=1)[:, None]; to = quat_mul(mean[i], quat_inv(q)); w[:, i] = quat_mul(to, w[:, i])
            calm = quat_mul(quat_mul(scaled(quat_mul(w[:, i], quat_inv(mean[i])), tone.get('ribs' if i else 'trunk', tone.get('trunk', (1, 1, 1))) if i < 3 else (tone.get('head', HEAD),) * 3), mean[i]), quat_inv(w[:, i]))
            to = quat_mul(calm, to); w[:, i] = quat_mul(calm, w[:, i])
            if i == 2: arms = to
        w[:, trunk[5:]] = quat_mul(arms[:, None], w[:, trunk[5:]])
        local = np.stack([w[:, i] if a < 0 else quat_mul(quat_inv(w[:, a]), w[:, i]) for i, a in enumerate(ABOVE)], 1); local *= np.where(local[..., 3:] < 0, -1, 1)
        for i, p in enumerate(PARTS):
            for name in ('Arm', 'Fore'):
                if name in p and name in tone:
                    share = tone[name]; m = middle(local[use])[i]; local[:, i] = quat_mul(m, power(quat_mul(quat_inv(m), local[:, i]), share))
        for i, a in enumerate(ABOVE): w[:, i] = local[:, i] if a < 0 else quat_mul(w[:, a], local[:, i])
        if tone.get('made', True): self.time_as_walkers_do(w, feet, down, (speed > slowest) & (np.abs(bend) < 1.35) & (self.span < 2), tone.get('swing', {}))
        local = np.stack([w[:, i] if a < 0 else quat_mul(quat_inv(w[:, a]), w[:, i]) for i, a in enumerate(ABOVE)], 1)
        local *= np.where(local[..., 3:] < 0, -1, 1); self.world = w
        return dict(turns=local, hips=hips, feet=feet, speed=speed, bend=bend, down=down)

    def even(self, feet, down, speed, slowest):
        """Between two walls of a small hall somebody speeds up and brakes with every step, and sets one foot down far ahead and the next one under him. A
        foot comes down nearer to where it does on the mean of both sides, and EVEN of what makes it differ is left."""
        strikes = [np.flatnonzero(np.diff(down[:, i]) == 1) + 1 for i in (0, 1)]; good = [e[speed[e] > slowest] for e in strikes]; size = np.sqrt(speed)
        ahead = np.median(np.concatenate([feet[e, i, 2] / size[e] for i, e in enumerate(good)])); aside = np.median(np.concatenate([feet[e, i, 0] * (1 - 2 * i) for i, e in enumerate(good)]))
        for i, e in enumerate(strikes):
            for axis, usual in ((2, ahead * size[e]), (0, aside * (1 - 2 * i))):
                shift = np.clip((1 - EVEN) * (usual - feet[e, i, axis]), -0.2, 0.2); off = np.zeros(self.n); off[:e[0]] = shift[0]
                for n, a in enumerate(e):
                    b = e[n + 1] if n + 1 < len(e) else self.n; up = np.flatnonzero(down[a:b, i] == 0); c = a + up[0] if len(up) else b; off[a:c] = shift[n]
                    if c < b: u = np.linspace(0, 1, b - c); u = u * u * (3 - 2 * u); off[c:b] = shift[n] * (1 - u) + shift[min(n + 1, len(e) - 1)] * u
                feet[:, i, axis] += off

    def time_as_walkers_do(self, w, feet, down, use, wanted):
        """These people walked slowly, round a small hall and in a part that they played: their shoulders go with their hips, or an arm comes half a step
        late. Whoever walks at 1.4 m/s turns the ribs against the hips, and each arm goes with the other leg. Only the first wave of the mean stride gets
        that time and size. It is tied to where his feet are, and all that makes one step differ from the next stays as it was recorded."""
        f = feet[:, 0, 2] - feet[:, 1, 2]; f = smooth(f - self.slow(f), 0.12); strikes = np.flatnonzero(np.diff(down[:, 0]) == 1) + 1
        strides = [(a, b) for a, b in zip(strikes, strikes[1:]) if 0.5 * RATE < b - a < 1.8 * RATE and use[a:b].all()]
        def wave(x): return np.mean([2 * (x[a:b] * (e := np.exp(-2j * np.pi * np.arange(b - a) / (b - a)))).mean() * np.exp(-1j * np.angle((f[a:b] * e).sum())) for a, b in strides])
        size = abs(wave(f)); cos = f / size; sin = -np.gradient(cos) * RATE * self.span / (2 * np.pi); mean = middle(w[use])
        for name, axis, degrees, phase in WALKERS:
            i = PARTS.index(name); d = quat_mul(w[:, i], quat_inv(mean[i])); d *= np.where(d[:, 3:] < 0, -1, 1); x = 2 * np.arcsin(np.clip(d[:, axis], -1, 1))
            c = np.radians(wanted.get((name.replace('left', '').replace('right', ''), axis), degrees)) / 2 * np.exp(1j * np.radians(phase)) - wave(x)
            for j in [i] + [i + k for k in (1,) if 'Fore' in name]: w[:, j] = quat_mul(about(axis, c.real * cos - c.imag * sin), w[:, j])

    def slow(self, x):
        """What lasts longer than a stride."""
        y = np.asarray(x, float).reshape(self.n, -1)
        if self.short:
            u = np.linspace(-1, 1, self.n); bend = np.stack([u ** k for k in range(self.bends)], 1); f = 2 * np.pi * self.phase
            waves = np.stack([g(k * f) for k in (1, 2, 3) for g in (np.cos, np.sin)], 1); a = np.linalg.lstsq(np.concatenate([bend, waves], 1), y, rcond=None)[0]
            return (bend @ a[:self.bends]).reshape(np.shape(x))
        n = self.span * RATE; r = int(n.max()) + 2; big = np.pad(y, ((r, r), (0, 0)), 'reflect', reflect_type='odd'); total = np.concatenate([np.zeros((1, y.shape[1])), np.cumsum((big[1:] + big[:-1]) / 2, 0)]); t = np.arange(self.n) + r
        def upto(a): i = np.floor(a).astype(int); f = (a - i)[:, None]; return total[i] * (1 - f) + total[np.minimum(i + 1, len(total) - 1)] * f
        return smooth(((upto(t + n / 2) - upto(t - n / 2)) / n[:, None]), 0.25).reshape(np.shape(x))

    def events(self, down):
        """Seconds until each foot comes down and until it leaves: left, then right."""
        out = []
        for i in (0, 1):
            for change in (1, -1):
                at = np.flatnonzero(np.diff(down[:, i]) == change) + 1; k = np.searchsorted(at, np.arange(self.n), 'right')
                # Behind the end he goes on as he went.
                t = np.append(at, max(self.n, at[-1] + self.span[at[-1]] * RATE) if self.short and len(at) else self.n + RATE)[k] - np.arange(self.n)
                out.append(np.minimum(t / RATE, 3))
            # Whoever stands at the end stays on that foot.
            if self.plan:
                never = np.arange(self.n) > np.flatnonzero(np.diff(down[:, i]))[-1]; k = -1 if down[-1, i] else -2
                out[k][never], out[-3 - k][never] = 2, 3
        return np.stack(out, 1)

    def pieces(self, slowest, seconds=None):
        """What is of use: he goes ahead, and not round a corner. The rest of the hall is left out, and all but the longest stretches with `seconds`."""
        b = self.data; near = 0 if self.short or self.plan else 0.12 * RATE; use = (np.abs(b['bend']) < self.most) & (b['speed'] > slowest) & (self.span < 2) & ~self.jumps
        # Right before and after a corner a foot beside the way has two places along it, and leaps from one to the other.
        if not self.short and not self.plan: leap = np.linalg.norm(np.diff(b['feet'], 2, axis=0), axis=2).max(1) > 0.04; use[1:-1] &= ~(np.convolve(leap, np.ones(9), 'same') > 0)
        e = np.flatnonzero(np.diff(np.concatenate([[0], use.astype(int), [0]]))).reshape(-1, 2); out = [(int(a), int(c)) for a, c in e if c - a > 0.9 * RATE and a > near - 1]
        if seconds:
            best, left = [], seconds * RATE
            for a, c in sorted(out, key=lambda p: (p[0] - p[1], p[0])):
                if left > 1.5 * RATE: best.append((a, min(c, a + int(left)))); left -= best[-1][1] - a
            out = sorted(best)
        return out


def ease(u): u = np.clip(u, 0, 1); return u * u * (3 - 2 * u)


def scaled(q, k):
    """The turn `k` times as far, for each axis its own."""
    q = q * np.where(q[..., 3:] < 0, -1, 1); v = np.linalg.norm(q[..., :3], axis=-1, keepdims=True); r = q[..., :3] * np.where(v > 1e-9, np.arctan2(v, q[..., 3:]) / np.maximum(v, 1e-9), 1) * np.array(k); a = np.linalg.norm(r, axis=-1, keepdims=True)
    return np.concatenate([r * np.where(a > 1e-9, np.sin(a) / np.maximum(a, 1e-9), 1), np.cos(a)], -1)


def power(q, k):
    """The turn `k` times as far."""
    q = q * np.where(q[..., 3:] < 0, -1, 1); v = np.linalg.norm(q[..., :3], axis=-1, keepdims=True); half = np.arctan2(v, q[..., 3:]) * k
    return np.concatenate([q[..., :3] / np.maximum(v, 1e-9) * np.sin(half), np.cos(half)], -1)


MIRRORED = [0, 1, 2, 3, 4, 9, 10, 11, 12, 5, 6, 7, 8, 17, 18, 19, 20, 13, 14, 15, 16]
def middle(q):
    """The mean turn of each part, the same on both sides."""
    q = q * np.where((q * q[:1]).sum(-1, keepdims=True) < 0, -1, 1); m = q.mean(0); m /= np.linalg.norm(m, axis=-1, keepdims=True)
    o = m[MIRRORED] * [1, -1, -1, 1]; o = o * np.where((o * m).sum(-1, keepdims=True) < 0, -1, 1); m = m + o; return m / np.linalg.norm(m, axis=-1, keepdims=True)


def alike(takes, slowest, high=None):
    """Trunk and arms of everybody in one take are held as they all are on the mean: only that is changed, and all that moves around it stays his.
    With `high` the same goes for the pelvis, and nobody runs lower than that."""
    people = {}
    for t in takes: people.setdefault(t.name.split('_')[0], []).append(t)
    own = {k: middle(np.concatenate([t.world[a:c] for t in v for a, c in t.pieces(slowest)])) for k, v in people.items() if any(t.pieces(slowest) for t in v)}
    mean = middle(np.stack(list(own.values()))); up = [i for i, p in enumerate(PARTS) if not any(k in p for k in ('Thigh', 'Shin', 'Foot', 'Toes'))]
    for k, v in people.items():
        if k not in own: continue
        rise = max(0, high - np.mean(np.concatenate([t.data['hips'][a:c, 1] for t in v for a, c in t.pieces(slowest)]))) if high else 0
        for t in v:
            t.data['hips'][:, 1] += rise
            w = t.world.copy(); w[:, up] = quat_mul(quat_mul(w[:, up], quat_inv(own[k][up])), mean[up])
            if not high: w[:, 0] = t.world[:, 0]
            local = np.stack([w[:, i] if a < 0 else quat_mul(quat_inv(w[:, a]), w[:, i]) for i, a in enumerate(ABOVE)], 1); t.world = w; t.data['turns'] = local * np.where(local[..., 3:] < 0, -1, 1)


def make():
    """The file: 'PMOV', the length of a text in JSON, that text, and the frames as numbers of 16 bits in the order that it tells."""
    head, blocks, start = [], [], 0
    for name, (files, slowest, tone) in TAKES.items():
        worlds, all_pieces, takes = [], [], []
        for f in files: t = Take(f, tone.get('wild', 2.5)); t.data = t.bake(tone, slowest); takes.append(t)
        if len(files) > 1: alike(takes, slowest, tone.get('high'))
        for t in takes:
            b = t.data
            for a, c in t.pieces(slowest, tone.get('seconds')):
                q = b['turns'][a:c][:, KEPT]
                rows = [q[..., :3].reshape(c - a, -1) * 32767, b['hips'][a:c] * 10000, b['feet'][a:c].reshape(c - a, -1) * 10000, b['speed'][a:c, None] * 4096, b['bend'][a:c, None] * 4096, t.span[a:c, None] * 4096,
                        t.events(b['down'])[a:c] * 1000]
                blocks.append(np.clip(np.round(np.concatenate(rows, 1)), -32767, 32767).astype('<i2')); worlds.append(t.world[a:c]); all_pieces.append([start, c - a]); start += c - a
        w = np.concatenate(worlds); head.append(dict(name=name, source=files, pieces=all_pieces, mean=np.round(middle(w), 5).tolist())); n = sum(p[1] for p in all_pieces)
        if '--trechos' in sys.argv: print(' '.join(f'{t.name}:{a}-{c}/{t.n}' for t in takes for a, c in t.pieces(slowest)))
        print(f"{name:8} {files[0] + (f' +{len(files) - 1}' if len(files) > 1 else ''):24} {len(all_pieces):3} trechos {n / RATE:6.1f} s")
    text = json.dumps(dict(version=1, rate=RATE, parts=KEPT, columns=blocks[0].shape[1], frames=start, takes=head,
                           source='The 100STYLE Dataset - Ian Mason, Sebastian Starke, Taku Komura. CC BY 4.0. https://zenodo.org/records/8127870 | Carnegie Mellon University, mocap.cs.cmu.edu, created with funding from NSF EIA-0196217'), separators=(',', ':')).encode()
    text += b' ' * (-len(text) % 4); return b'PMOV' + struct.pack('<I', len(text)) + text + np.concatenate(blocks).tobytes()


if __name__ == '__main__':
    data = make()
    if '--conferir' in sys.argv:
        with open(OUT, 'rb') as f: old = f.read()
        n = 8 + struct.unpack('<I', old[4:8])[0]; same = len(old) == len(data) and old[:n] == data[:n]
        # Another numpy may round the last digit the other way.
        if same: same = np.abs(np.frombuffer(old[n:], '<i2').astype(int) - np.frombuffer(data[n:], '<i2')).max() <= 2
        print('movimento.bin', 'confere.' if same else 'NÃO CONFERE'); sys.exit(not same)
    with open(OUT, 'wb') as f: f.write(data)
    print(os.path.normpath(OUT), len(data) // 1024, 'KB')
