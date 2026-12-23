"""Turns flat photographs of materials into the pictures of the app: colour, relief and (shade, roughness, height), all repeating
without a seam. The photographs are generated references (ios/REFERENCIAS.md) and stay out of the repository; their hashes are in
fontes.json. Needs numpy and OpenImageIO, which the Python of Blender has:
    <python of Blender> ios/tools/materiais/materiais.py <folder of the photographs> [name ...]
"""
import hashlib, json, pathlib, sys
import numpy as np
import OpenImageIO as oiio

HERE = pathlib.Path(__file__).resolve().parent
OUT = HERE.parents[1] / 'Materiais'
# photograph, metres it covers, side of the pictures, how the height is read, strength of the relief in metres, roughness (dark, light)
SHEETS = {
    'basalto':  dict(photo='pedra-gpt',   metres=2.4, side=2048, stones=1.0,  depth=.050, rough=(.95, .80)),
    'reboco':   dict(photo='barro-nano',  metres=2.4, side=1024, stones=0,    depth=.016, rough=(.98, .90)),
    'terra':    dict(photo='rua-gpt',     metres=3.0, side=1024, stones=.25,  depth=.020, rough=(.98, .90)),
    'telhado':  dict(photo='telhado-nano', metres=3.0, side=1024, stones=0,   depth=.014, rough=(.98, .92)),
    'patio':    dict(photo='patio-gpt',   metres=2.4, side=1024, stones=1.0,  depth=.040, rough=(.93, .62)),
    'junco':    dict(photo='junco-gpt',   metres=1.2, side=1024, stones=0,    depth=.016, rough=(.92, .70)),
    'praia':    dict(photo='praia-gpt',   metres=2.4, side=1024, stones=.35,  depth=.045, rough=(.95, .70)),
    'casco':    dict(photo='casco-gpt',   metres=2.0, side=1024, stones=0,    depth=.012, rough=(.86, .66)),
    'calcada':  dict(photo='calcada-gpt', metres=3.0, side=1024, stones=.2,   depth=.040, rough=(.90, .58)),
    'cantaria': dict(photo='cantaria-gpt', metres=1.2, side=1024, stones=0,  depth=.012, rough=(.92, .70)),
    'madeira':  dict(photo='madeira-gpt', metres=1.2, side=1024, stones=0,    depth=.014, rough=(.90, .72)),
    'la':       dict(photo='la-gpt',      metres=.6,  side=1024, stones=0,    depth=.002, rough=(.98, .90)),
}


def read(path):
    return np.asarray(oiio.ImageBuf(str(path)).get_pixels(oiio.FLOAT), np.float32)[..., :3]


def write(path, image, quality):
    h, w, _ = image.shape
    b = oiio.ImageBuf(oiio.ImageSpec(w, h, 3, oiio.UINT8))
    b.set_pixels(oiio.ROI(0, w, 0, h, 0, 1, 0, 3), np.ascontiguousarray(np.clip(image, 0, 1), np.float32))
    b.specmod().attribute('compression', f'webp:{quality}')
    if not b.write(str(path)): raise OSError(b.geterror())


def blur(a, sigma):
    """A soft mean that goes around the edges, by the Fourier transform. Works on any number of channels."""
    if a.ndim == 3: return np.stack([blur(a[..., k], sigma) for k in range(a.shape[2])], -1)
    y, x = np.fft.fftfreq(a.shape[0])[:, None], np.fft.rfftfreq(a.shape[1])[None]
    return np.fft.irfft2(np.fft.rfft2(a) * np.exp(-2 * (np.pi * sigma) ** 2 * (x * x + y * y)), a.shape).astype(np.float32)


def resize(a, side):
    h, w, _ = a.shape
    b = oiio.ImageBuf(oiio.ImageSpec(w, h, 3, oiio.FLOAT))
    b.set_pixels(oiio.ROI(0, w, 0, h, 0, 1, 0, 3), np.ascontiguousarray(a, np.float32))
    return np.asarray(oiio.ImageBufAlgo.resize(b, filtername='lanczos3', roi=oiio.ROI(0, side, 0, side, 0, 1, 0, 3)).get_pixels(oiio.FLOAT), np.float32)


def cut(a, closed):
    """Joins the right edge to the left one along the path where both look most alike. `closed`: the path ends in the row where it began."""
    h, w, _ = a.shape
    m = w // 6
    left, right = a[:, :m], a[:, w - m:]
    error = ((blur(left, 1.5) - blur(right, 1.5)) ** 2).sum(-1) + 1e-5
    def path(start=None):
        cost, back = error[0].copy(), np.zeros((h, m), np.int32)
        if start is not None: cost = np.full(m, 1e9, np.float32); cost[start] = error[0, start]
        for y in range(1, h):
            three = np.stack([np.r_[1e9, cost[:-1]], cost, np.r_[cost[1:], 1e9]])
            k = three.argmin(0); back[y] = np.arange(m) + k - 1; cost = three[k, np.arange(m)] + error[y]
        end = int(cost.argmin()) if start is None else start
        line = np.empty(h, np.int32); line[-1] = end
        for y in range(h - 1, 0, -1): line[y - 1] = back[y, line[y]]
        return cost[end], line
    line = min((path(s) for s in range(m // 8, m, m // 8)), key=lambda p: p[0])[1] if closed else path()[1]
    # The first columns come from the right edge up to the path, and from the left one after it.
    t = np.clip((np.arange(m)[None] - line[:, None]) / 5 + .5, 0, 1)[..., None].astype(np.float32)
    return np.concatenate([right * (1 - t) + left * t, a[:, m:w - m]], 1)


def seam(a):
    """How much harder the jump across the edges is than between any two neighbouring columns."""
    inside = np.abs(np.diff(a, axis=1)).mean()
    return float(np.abs(a[:, 0] - a[:, -1]).mean() / inside), float(np.abs(a[0] - a[-1]).mean() / np.abs(np.diff(a, axis=0)).mean())


def stretch(a, low=2, high=98):
    p, q = np.percentile(a, [low, high])
    return np.clip((a - p) / max(1e-6, q - p), 0, 1)


def make(name, sheet, folder):
    source = folder / (sheet['photo'] + '.png')
    photo = read(source)
    before = seam(photo)
    if max(before) > 1.35:
        photo = cut(photo, False)
        photo = cut(photo.transpose(1, 0, 2), True).transpose(1, 0, 2)
    side = sheet['side']
    c = np.clip(resize(photo, side), 0, 1) ** 2.2
    # The light of the photograph goes away: what is brighter over a third of a metre and more is lamp or haze, not matter.
    far = side / sheet['metres'] * .55
    grey = c @ np.float32([.2126, .7152, .0722])
    c *= ((grey.mean() / blur(grey, far)) ** .8)[..., None]
    grey = c @ np.float32([.2126, .7152, .0722])
    px = side / 1024
    tone = np.sqrt(grey)
    detail = sum(k * (blur(tone, s * px) - blur(tone, s * 4 * px)) for s, k in ((.8, .5), (3, 1.0), (9, 1.3), (22, 1.2)))
    height = stretch(detail)
    if sheet['stones']:
        # Mud is warm and basalt is not, whatever their brightness.
        warm = stretch(blur((c[..., 0] - c[..., 2]) / (grey + .02), 2.2 * px), 6, 94)
        stone = 1 / (1 + np.exp((warm - .5) * 9))
        dome = .55 * blur(stone, 3 * px) + .45 * blur(stone, 15 * px)
        k = abs(sheet['stones'])
        height = stretch(height * .55 * (1 if sheet['stones'] > 0 else .7) + k * (dome if sheet['stones'] > 0 else 1 - dome), 1, 99)
    metres = height * sheet['depth'] * side / sheet['metres']      # in pixels, so that slopes are true
    x, y = (np.roll(metres, -1, 1) - np.roll(metres, 1, 1)) / 2, (np.roll(metres, -1, 0) - np.roll(metres, 1, 0)) / 2
    n = np.stack([-x, y, np.ones_like(x)], -1); n /= np.linalg.norm(n, axis=-1, keepdims=True)
    # Hollows get less of the sky.
    shade = np.clip(1 - sum(k * np.clip(blur(height, s * px) - height, 0, 1) for s, k in ((4, .8), (14, 1.0), (40, .7))), .25, 1)
    dark, light = sheet['rough']
    rough = dark + (light - dark) * stretch(blur(grey, 2 * px)) * (.4 + .6 * height)
    # What the photograph already darkens in the hollows is not darkened twice.
    c = c / (.55 + .45 * shade[..., None])
    c *= grey.mean() / (c @ np.float32([.2126, .7152, .0722])).mean()
    OUT.mkdir(exist_ok=True)
    write(OUT / f'{name}-cor.webp', np.clip(c, 0, 1) ** (1 / 2.2), 88)
    half = 1024 if side == 2048 else side
    small = lambda a: a if half == side else a.reshape(half, 2, half, 2, -1).mean((1, 3))
    n = small(n); n /= np.linalg.norm(n, axis=-1, keepdims=True)
    write(OUT / f'{name}-relevo.webp', n * .5 + .5, 90)
    write(OUT / f'{name}-massa.webp', small(np.stack([shade, rough, height], -1)), 88)
    after = seam(np.clip(c, 0, 1) ** (1 / 2.2))
    mean = [round(float(v), 4) for v in c.reshape(-1, 3).mean(0)]
    print(f'{name:9} emenda {before[0]:.2f}/{before[1]:.2f} -> {after[0]:.2f}/{after[1]:.2f}  cor média {mean}  '
          + ' '.join(f'{(OUT / f"{name}-{k}.webp").stat().st_size // 1024} kB' for k in ('cor', 'relevo', 'massa')))
    return {'foto': sheet['photo'], 'sha256': hashlib.sha256(source.read_bytes()).hexdigest(), 'metros': sheet['metres'], 'lado': side, 'relevo': sheet['depth'], 'media': mean,
            'arquivos': {k: hashlib.sha256((OUT / f'{name}-{k}.webp').read_bytes()).hexdigest() for k in ('cor', 'relevo', 'massa')}}


if __name__ == '__main__':
    folder, names = pathlib.Path(sys.argv[1]), sys.argv[2:] or list(SHEETS)
    record = HERE / 'fontes.json'
    known = json.loads(record.read_text('utf8')) if record.exists() else {}
    for name in names: known[name] = make(name, SHEETS[name], folder)
    record.write_text(json.dumps({k: known[k] for k in SHEETS if k in known}, indent=1, ensure_ascii=False) + '\n', 'utf8', newline='\n')
