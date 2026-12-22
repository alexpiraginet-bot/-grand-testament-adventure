// Original tiling limestone and flagstones for the Temple court. No input images.
// Run with Node 24 and the project's pinned sharp. Only these six WebPs per
// device ship; neither synthesis nor a second image decode runs in the game.
import { createHash } from "node:crypto";
import { mkdir, writeFile } from "node:fs/promises";
import { fileURLToPath } from "node:url";
import sharp from "sharp";

const root = new URL("../", import.meta.url), dir = "textures/templo/";
const N = 1024, size = { limestone: 2, paving: 4.8 };
const { sin, cos, floor, ceil, round, abs, min, max, sqrt, PI } = Math;
const byte = n => max(0, min(255, round(n)));
const mix = (a, b, t) => a + (b - a) * t;
const ease = t => t <= 0 ? 0 : t >= 1 ? 1 : t * t * (3 - 2 * t);
function random(seed) {
  let x = seed;
  return () => {
    x ^= x << 13; x ^= x >>> 17; x ^= x << 5;
    return (x >>> 0) / 4294967296;
  };
}

// Periodic value noise. All distances for the grain, tooling and pits are
// in metres; the relief image internally stores millimetres.
function field(rng, w, h = w) {
  const a = Float32Array.from({ length: w * h }, () => rng() * 2 - 1);
  return (u, v) => {
    const x = (u - floor(u)) * w, y = (v - floor(v)) * h, i = floor(x), j = floor(y);
    const l = j * w, m = ((j + 1) % h) * w, b = (i + 1) % w;
    const t = ease(x - i);
    return mix(mix(a[l + i], a[l + b], t), mix(a[m + i], a[m + b], t), ease(y - j));
  };
}

// Staggered beds, uneven slab lengths and non-repeating cross joints within
// the tile. First and last beds both end at a continuous horizontal joint.
const rows = [
  [.71, .13, 1.18, 1.29, .98, 1.35], [.91, .58, 1.34, 1.38, 1.02, 1.06],
  [.82, .27, 1.25, 1.27, 1.16, 1.12], [.66, .82, 1.41, 1.06, 1.25, 1.08],
  [.93, .02, 1.46, 1.38, 1.26, .70], [.77, .63, 1.35, 1.09, 1.33, 1.03],
];
function synthesize(key) {
  const floorTile = key === "paving", tile = size[key], mm = N / (tile * 1000);
  const r = random(floorTile ? 0x42cda502 : 0xa5c47baa);
  const make = (x, y = x) => field(r, round(tile * x), round(tile * y));
  const wash = make(1.5), tint = make(2.5), fold = make(4), bedding = make(3, 19);
  const veins = make(5, 12), broken = make(13), pores = make(32), grain = make(79), fine = make(158);
  const speck = make(39, 21), nick = make(47);
  const blocks = rows.map(row => row.slice(2).map(() => [29 * r() - 14, 13 * r() - 6.5, r()]));
  const height = new Float32Array(N * N), value = new Float32Array(N * N);
  const hue = new Float32Array(N * N), rough = new Float32Array(N * N);
  for (let y = 0; y < N; y++) for (let x = 0; x < N; x++) {
    const i = x + N * y, u = (x + .5) / N, v = (y + .5) / N;
    const a = wash(u, v), b = tint(u, v), c = fold(u, v), d = broken(u, v);
    const p = pores(u, v), g = grain(u, v), f = fine(u, v), j = r() - .5;
    const v1 = v + (.036 * a + .014 * c + .005 * d + .0016 * p) / tile;
    const bed = bedding(u + .008 * c, v1);
    const line = veins(u + .012 * c, v1 + .001 * g);
    const seam = (1 - ease(abs(line + .5 * bed + .66) * 15)) * ease(.13 + b + .34 * p);
    const shell = ease((speck(u, v1) + .24 * f + .16 * g - .6) * 4);
    const fleck = .46 * p + .37 * g + .33 * f + .24 * j;
    let shade = 10 * a + 6 * b + 5 * c + 5 * d + 8 * bed + 10 * fleck - 12 * seam + 8 * shell;
    let iron = 6 * b + 3 * a + 2 * d - 3 * shell + 7 * seam;
    let h = .67 * a + .56 * c + .44 * bed + .39 * d + .41 * p + .32 * g + .20 * f + .22 * j - .22 * seam;
    let k = .78 + .055 * c + .058 * d + .045 * p + .047 * g - .05 * shell;
    if (floorTile) {
      let row = 0, yy = v * tile;
      while (yy > rows[row][0]) yy -= rows[row++][0];
      const [length, offset] = rows[row];
      let column = 0, xx = u * tile - offset;
      if (xx < 0) xx += tile;
      while (xx > rows[row][column + 2]) xx -= rows[row][column++ + 2];
      const [light, oxide, worn] = blocks[row][column], span = rows[row][column + 2];
      const edge = min(yy, length - yy, xx, span - xx);
      const chip = ease((nick(u, v) + .3 * p - .32) * 2.3);
      const dist = edge - .0035 + .0023 * p + .0019 * d - .006 * chip;
      const bevel = 1 - ease(dist / (.013 + .004 * bed + .008 * chip));
      const cut = 1 - ease(dist / .0055), patina = 1 - ease(edge / .063);
      const polish = ease((edge - .02) / .16) * (.38 + .39 * worn + .20 * a);
      shade += light - 40 * cut - 25 * bevel - 5 * patina + 4 * polish;
      iron += oxide + 2 * patina;
      h = h * (.86 - .37 * polish) - 3.8 * bevel - 2.1 * cut + (worn - .5) * 1.7;
      k += .12 * patina - .21 * polish;
    }
    height[i] = h; value[i] = shade; hue[i] = iron; rough[i] = k;
  }

  // Small lenticular fossils, exposed pores and sparse bands of short,
  // shallow tool impressions. Wrap individual marks across the tile seam.
  function mark(px, py, half, width, angle, depth, shade) {
    const a = cos(angle), b = sin(angle), h = half * mm, w = width * mm;
    const dx = ceil(abs(a * h) + abs(b * w)), dy = ceil(abs(a * w) + abs(b * h));
    for (let y = floor(py) - dy; y <= py + dy; y++) for (let x = floor(px) - dx; x <= px + dx; x++) {
      const t = (x - px) * a + (y - py) * b, z = (y - py) * a - (x - px) * b;
      const q = 1 - (t / h) ** 2 - (z / w) ** 2;
      if (q <= 0) continue;
      const i = (x & (N - 1)) + (y & (N - 1)) * N;
      height[i] -= depth * q;
      value[i] += shade * q;
      rough[i] += .063 * q;
    }
  }
  for (let i = 0; i < tile * tile * 535; i++) {
    const width = .67 + 2.3 * r() ** 3, light = r() < .16;
    mark(N * r(), N * r(), width * (1 + 3 * r()), width, 1.2 * r() - .62,
      light ? -.35 : .4 + .74 * r(), light ? 21 : -20 - 38 * r());
  }
  for (let i = 0; i < tile * tile * (floorTile ? 6 : 43); i++) {
    const x = N * r(), y = N * r(), angle = (r() < .42 ? -1 : 1) * (.33 + 1.1 * r());
    const count = 3 + floor(11 * r()), spacing = 4.2 + 3 * r();
    for (let j = 0; j < count; j++) {
      mark(x - mm * j * spacing * sin(angle), y + mm * j * spacing * cos(angle),
        5 + 14 * r(), 1.3 + 1.5 * r(), angle + .12 * r(), .3 + .54 * r(), -6 - 10 * r());
    }
  }
  const map = Buffer.alloc(N * N * 3), roughnessMap = Buffer.alloc(N * N);
  const [R, G, B] = floorTile ? [195, 181, 157] : [212, 199, 175];
  for (let i = 0; i < height.length; i++) {
    map[i * 3] = byte(R + value[i] + .35 * hue[i]);
    map[i * 3 + 1] = byte(G + value[i] - .08 * hue[i]);
    map[i * 3 + 2] = byte(B + value[i] - .66 * hue[i]);
    roughnessMap[i] = byte(min(.96, max(.46, rough[i])) * 255);
  }
  return { map, roughnessMap, height, tile };
}

// Derive tangent-space normals at each device's actual texel scale. Image
// rows run down, whereas positive V runs up with Three's TextureLoader.
function normals({ height, tile }, n) {
  const h = new Float32Array(n * n), rgb = Buffer.alloc(n * n * 3), k = N / n;
  const scale = n / (2000 * tile);
  for (let y = 0; y < N; y++) for (let x = 0; x < N; x++)
    h[floor(y / k) * n + floor(x / k)] += height[N * y + x] / (k * k);
  for (let y = 0; y < n; y++) for (let x = 0; x < n; x++) {
    const i = y * n + x, dx = h[y * n + (x + n - 1) % n] - h[y * n + (x + 1) % n];
    const dy = h[(i + n) % h.length] - h[(i + h.length - n) % h.length];
    const s = 127.5 / sqrt(1 + scale ** 2 * (dx * dx + dy * dy));
    rgb[3 * i] = byte(127.5 + scale * dx * s); rgb[3 * i + 1] = byte(127.5 + scale * dy * s);
    rgb[3 * i + 2] = byte(127.5 + s);
  }
  return rgb;
}

async function build() {
  sharp.concurrency(1);
  await mkdir(new URL("public/" + dir, root), { recursive: true });
  const profiles = { mobile: {}, desktop: {} };
  for (const key of Object.keys(size)) {
    const data = synthesize(key);
    for (const [name, width] of [["mobile", 512], ["desktop", 1024]]) {
      const maps = profiles[name][key] = {};
      for (const role of ["map", "normalMap", "roughnessMap"]) {
        const normal = role === "normalMap", rough = role === "roughnessMap";
        const input = normal ? normals(data, width) : data[role];
        const source = normal ? width : N, pixels = rough ? width / 2 : width;
        const bytes = await sharp(input, { raw: { width: source, height: source, channels: rough ? 1 : 3 } })
          .resize(pixels, pixels).webp({ quality: normal ? 93 : rough ? 82 : 91, effort: 5, smartSubsample: true }).toBuffer();
        const sha256 = createHash("sha256").update(bytes).digest("hex");
        const url = dir + key + "-" + role + "-" + pixels + "-" + sha256.slice(0, 12) + ".webp";
        await writeFile(new URL("public/" + url, root), bytes);
        maps[role] = { url, width: pixels, bytes: bytes.length, sha256 };
      }
    }
  }
  const out = new URL("src/data/templo-stone.json", root);
  await writeFile(out, JSON.stringify({ metres: size, profiles }, null, 2) + "\n");
  console.log(fileURLToPath(out));
}
await build();
