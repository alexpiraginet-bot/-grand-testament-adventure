# The takes of the workshop: Earshot computes them, this script gives each the level of the sound it stands for and packs all of them.
#   python sons.py PATH/earshot FOLDER      writes ios/Dados/oficina/sons.wav and sons.json
# Runs with the Python of Earshot, which has NumPy and SciPy. Nothing is recorded: every take is computed from its name and its seed.
import hashlib, json, re, subprocess, sys
from pathlib import Path
import numpy as np
from scipy.io import wavfile
from scipy.signal import resample_poly

earshot, folder = sys.argv[1], Path(sys.argv[2])
here = Path(__file__).resolve().parent
ios = here.parents[2]
RATE = 24000
plan = json.loads((here / 'sons.json').read_text('utf8'))['materiais']


def sound(path):
    rate, x = wavfile.read(path)
    x = x.astype(float) / (np.iinfo(x.dtype).max if x.dtype.kind == 'i' else 1)
    x = x.mean(1) if x.ndim == 2 else x
    return resample_poly(x, RATE, rate) if rate != RATE else x


def level(x):
    """The loudest 60 ms."""
    n = int(0.06 * RATE)
    x = np.pad(x, (0, max(0, n - len(x))))
    return float(np.sqrt(np.convolve(x * x, np.ones(n) / n, 'valid').max()))


def trimmed(x, longest):
    """Without the silence around it, with short ramps, so that it starts when it is asked to."""
    loud = np.flatnonzero(np.abs(x) > np.abs(x).max() * 0.012)
    x = x[max(0, loud[0] - int(0.004 * RATE)):loud[-1] + 1][:int(longest * RATE)].copy()
    a, b = int(0.002 * RATE), min(len(x) // 3, int(0.06 * RATE))
    x[:a] *= np.linspace(0, 1, a)
    x[-b:] *= np.linspace(1, 0, b) ** 1.5
    return x


# The level of the original: its table of samples is already in Swift.
table = (ios / 'GTACore/Sources/GTACore/Sound/SoundTables.swift').read_text('utf8')
tape = sound(ios.parent / 'public/audio/vila' / re.search(r'tapeFile = "([^"]+)"', table)[1])
bank = sound(ios / 'Dados/efeitos.wav')
part = lambda name: table.split(f'static let {name}:')[1].split('\n    ]')[0]
takes = {k: json.loads(v) for k, v in re.findall(r'\.(\w+): (\[\[.*?\]\]),', part('tape'))}
made = {k: [json.loads(v)] for k, v in re.findall(r'\.(\w+): (\[\d.*?\]),', part('effects'))}
original = lambda k: [(tape if k in takes else bank)[a:a + n] for a, n in (takes.get(k) or made[k])]

spec = [{'name': k, 'seed': 30 + i, **{f: m[f] for f in ('sound', 'want', 'n', 'dur') if f in m}} for i, (k, m) in enumerate(plan.items())]
folder.mkdir(parents=True, exist_ok=True)
(folder / 'pedido.json').write_text(json.dumps({'sounds': spec}, indent=1), 'utf8')
subprocess.run([earshot, 'make', '--spec', str(folder / 'pedido.json'), '-o', str(folder)], check=True)

parts, index, at = [], {}, 0
for k, m in plan.items():
    old = original(m['como'])
    want, longest = float(np.mean([level(x) for x in old])), max(0.35, 1.5 * max(len(x) for x in old) / RATE)
    index[k] = {'takes': [], 'recorded': m['junto']}
    for path in sorted(folder.glob(f'{k}_*.wav')) or [folder / f'{k}.wav']:
        x = sound(path)
        step = 2 ** (m.get('tom', 0) / 12)
        x = trimmed(np.interp(np.arange(0, len(x) - 1, step), np.arange(len(x)), x), longest)
        x *= min(want / level(x), 0.97 / np.abs(x).max())
        index[k]['takes'].append([at, len(x)])
        parts.append(x); at += len(x)
    print(f"{k:8} {len(index[k]['takes'])} tomadas, nível {want:.3f}, até {longest:.2f} s")
wave = np.round(np.concatenate(parts) * 32767).astype('<i2')
target = ios / 'Dados/oficina'
wavfile.write(target / 'sons.wav', RATE, wave)
(target / 'sons.json').write_text(json.dumps({'sha256': hashlib.sha256((target / 'sons.wav').read_bytes()).hexdigest(), 'rate': RATE, 'materiais': index}, indent=1) + '\n', 'utf8')
print(f'{at / RATE:.1f} s, {(target / "sons.wav").stat().st_size // 1024} KB')
