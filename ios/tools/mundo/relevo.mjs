// The relief of the wider Galilee: 61.44 km square, one height each 48 m, in decimetres above the lake of the game.
//   node ios/tools/mundo/relevo.mjs            writes ios/Dados/mundo.bin
//   node ios/tools/mundo/relevo.mjs --conferir fails if the committed file is not what this script makes
// Inside the 30.72 km of public/world/galilee-r17.bin the heights are those of the survey. Around it NO ELEVATION DATA is in the
// repository: there the large forms follow approximate spot heights (lugares.mjs) and the small ones are the hills of the survey
// itself, mirrored outwards at its edge, so that slopes look and walk like the land they continue. It is a modelled landscape,
// not a measured one, and says so in LEIA-ME.md. The same file can be written from real tiles later without a change in the app.
import {readFileSync, writeFileSync} from 'node:fs';
import {fileURLToPath} from 'node:url';
import {at, DOMES, FORD, HALF, JORDAN, LAKE, LAKE_SOUTH, SPOTS, SURVEY, VALLEY, YARMUK} from './lugares.mjs';

const root = new URL('../../../', import.meta.url), STEP = 48, N = 2 * HALF / STEP + 1;
const clamp = (v, a = 0, b = 1) => Math.min(b, Math.max(a, v)), mix = (a, b, t) => a + (b - a) * t;
const smooth = (a, b, v) => { const t = clamp((v - a) / (b - a)); return t * t * (3 - 2 * t); };

// ---- the survey
const SN = 1281, SS = 24, raw = readFileSync(new URL('public/world/galilee-r17.bin', root));
const survey = Float64Array.from({length: SN * SN}, (_, k) => raw.readInt16LE(2 * k) / 10);
function bilinear(grid, n, step, half, x, z) {
  const gx = clamp((x + half) / step, 0, n - 1), gz = clamp((z + half) / step, 0, n - 1), i = Math.min(n - 2, Math.floor(gx)), j = Math.min(n - 2, Math.floor(gz)), k = j * n + i, u = gx - i, v = gz - j;
  return mix(mix(grid[k], grid[k + 1], u), mix(grid[k + n], grid[k + n + 1], u), v);
}

/** Gaussian of a square grid, with its edge repeated. */
function blur(grid, n, sigma) {
  const r = Math.ceil(sigma * 3), w = Array.from({length: 2 * r + 1}, (_, i) => Math.exp(-((i - r) ** 2) / (2 * sigma * sigma))), sum = w.reduce((a, b) => a + b);
  const pass = (from, dx, dz) => {
    const out = new Float64Array(n * n);
    for (let j = 0; j < n; j++) for (let i = 0; i < n; i++) {
      let s = 0;
      for (let k = -r; k <= r; k++) s += w[k + r] * from[clamp(j + dz * k, 0, n - 1) * n + clamp(i + dx * k, 0, n - 1)];
      out[j * n + i] = s / sum;
    }
    return out;
  };
  return pass(pass(grid, 1, 0), 0, 1);
}

// The large forms of the survey on posts 192 m apart, and what is left of it: its hills and gullies.
const LN = 161, LS = 192, coarse = new Float64Array(LN * LN);
for (let j = 0; j < LN; j++) for (let i = 0; i < LN; i++) {
  let s = 0, c = 0;
  for (let v = -4; v <= 4; v++) for (let u = -4; u <= 4; u++) { const a = i * 8 + u, b = j * 8 + v; if (a >= 0 && b >= 0 && a < SN && b < SN) { s += Math.max(-9, survey[b * SN + a]); c++; } }
  coarse[j * LN + i] = s / c;
}
const low = blur(coarse, LN, 1500 / LS), lowAt = (x, z) => bilinear(low, LN, LS, SURVEY, x, z), surveyAt = (x, z) => bilinear(survey, SN, SS, SURVEY, x, z);
/** Hills and gullies: nothing where the survey has water. */
const wet = new Float64Array(LN * LN);
for (let j = 0; j < LN; j++) for (let i = 0; i < LN; i++) wet[j * LN + i] = survey[j * 8 * SN + i * 8] < 0 ? 1 : 0;
const shore = blur(wet, LN, 2), hillsAt = (x, z) => (surveyAt(x, z) - lowAt(x, z)) * (1 - smooth(.02, .4, bilinear(shore, LN, LS, SURVEY, x, z)));

// ---- the large forms outside: a thin plate through the known heights and through the survey itself
const pins = [];
for (const [name, lat, lon, high] of SPOTS) {
  const p = at(lat, lon);
  if (Math.abs(p.x) > HALF + 2500 || Math.abs(p.z) > HALF + 2500) throw Error('Fora do mapa: ' + name);
  // Inside the survey, and on its edge, the survey is right.
  if (Math.max(Math.abs(p.x), Math.abs(p.z)) > SURVEY + 700) pins.push([p.x, p.z, high - LAKE]);
}
for (let i = 0; i <= 12; i++) for (let j = 0; j <= 12; j++) {
  const x = mix(-SURVEY, SURVEY, i / 12), z = mix(-SURVEY, SURVEY, j / 12), edge = Math.max(Math.abs(x), Math.abs(z));
  if (edge > SURVEY - 3000) pins.push([x, z, lowAt(x, z)]);
}
for (const [x, z, , h] of VALLEY.slice(0, 6)) pins.push([x, z, h]);
const KM = 1000, plate = d2 => d2 < 1e-12 ? 0 : .5 * d2 * Math.log(d2);
function thinPlate(pins, stiffness) {
  const n = pins.length, m = n + 3, a = Array.from({length: m}, () => new Float64Array(m + 1));
  for (let i = 0; i < n; i++) {
    for (let j = 0; j < n; j++) a[i][j] = plate(((pins[i][0] - pins[j][0]) / KM) ** 2 + ((pins[i][1] - pins[j][1]) / KM) ** 2);
    a[i][i] += stiffness;
    [1, pins[i][0] / KM, pins[i][1] / KM].forEach((v, k) => { a[i][n + k] = v; a[n + k][i] = v; });
    a[i][m] = pins[i][2];
  }
  for (let c = 0; c < m; c++) {
    let best = c;
    for (let r = c + 1; r < m; r++) if (Math.abs(a[r][c]) > Math.abs(a[best][c])) best = r;
    [a[c], a[best]] = [a[best], a[c]];
    for (let r = c + 1; r < m; r++) { const f = a[r][c] / a[c][c]; if (f) for (let k = c; k <= m; k++) a[r][k] -= f * a[c][k]; }
  }
  const w = new Float64Array(m);
  for (let r = m - 1; r >= 0; r--) { let s = a[r][m]; for (let k = r + 1; k < m; k++) s -= a[r][k] * w[k]; w[r] = s / a[r][r]; }
  return (x, z) => { let s = w[n] + w[n + 1] * x / KM + w[n + 2] * z / KM; for (let i = 0; i < n; i++) s += w[i] * plate(((x - pins[i][0]) / KM) ** 2 + ((z - pins[i][1]) / KM) ** 2); return s; };
}
const CN = 161, CS = 384, form = new Float64Array(CN * CN), broken = new Float64Array(CN * CN), solve = thinPlate(pins, .35);
const rough = SPOTS.map(([, lat, lon, , r]) => { const p = at(lat, lon); return [p.x, p.z, r]; });
for (let j = 0; j < CN; j++) for (let i = 0; i < CN; i++) {
  const x = i * CS - HALF, z = j * CS - HALF, edge = Math.max(Math.abs(x), Math.abs(z));
  form[j * CN + i] = solve(x, z);
  // How broken the ground is, from the nearest known places; at the survey it is as broken as the survey.
  let s = 1 / (1 + (Math.max(0, edge - SURVEY) / 1200) ** 3), w = s;
  for (const [a, b, r] of rough) { const k = 1 / (.3 + ((x - a) ** 2 + (z - b) ** 2) / 4e6) ** 2; s += r * k; w += k; }
  broken[j * CN + i] = s / w;
}

// ---- water and valleys
const pointToSegment = (x, z, a, b) => { const dx = b[0] - a[0], dz = b[1] - a[1], t = clamp(((x - a[0]) * dx + (z - a[1]) * dz) / (dx * dx + dz * dz)); return [Math.hypot(x - a[0] - dx * t, z - a[1] - dz * t), t]; };
/** The distance to a line and the values of its corners there. */
function along(line, x, z) {
  let best = Infinity, value = [];
  for (let i = 1; i < line.length; i++) { const [d, t] = pointToSegment(x, z, line[i - 1], line[i]); if (d < best) { best = d; value = line[i].slice(2).map((v, k) => mix(line[i - 1][k + 2], v, t)); } }
  return [best, ...value];
}
/** The values of a line that runs from north to south, at one z. */
function across(line, z) {
  let i = 1;
  while (i < line.length - 1 && line[i][1] < z) i++;
  const a = line[i - 1], b = line[i], t = clamp((z - a[1]) / (b[1] - a[1]));
  return [0, 2, 3].map(k => mix(a[k], b[k], t));
}
/** Cuts the corners of a line, twice. */
const rounded = line => { for (let n = 0; n < 2; n++) line = [line[0], ...line.slice(1).flatMap((b, i) => [line[i].map((v, k) => mix(v, b[k], .25)), line[i].map((v, k) => mix(v, b[k], .75))]), line.at(-1)]; return line; };
const lakeSouth = rounded(LAKE_SOUTH);
export const jordan = rounded(JORDAN), yarmuk = rounded(YARMUK);
const inLake = (x, z) => { let odd = false; for (let i = 0, j = lakeSouth.length - 1; i < lakeSouth.length; j = i++) { const [a, b] = lakeSouth[i], [c, d] = lakeSouth[j]; if (b > z !== d > z && x < (c - a) * (z - b) / (d - b) + a) odd = !odd; } return odd; };
const domes = DOMES.map(d => ({...at(d.lat, d.lon), ...d, top: d.top - LAKE}));

/** Beyond this map the land goes on as its mirror, so its slope ends at the edge. */
function calm(v) { const t = (HALF - Math.abs(v)) / 1500; return t >= 1 ? v : Math.sign(v) * (HALF - 1500 * t * t * (2 - t)); }
/** Folds a place outside of the survey back into it. */
const fold = v => Math.abs(v) <= SURVEY ? v : Math.sign(v) * (2 * SURVEY - Math.abs(v));

/** Hills of the survey taken from other places of it: each square of 6.4 km brings a piece of its own, and neighbours melt into
 * each other. The pieces are turned by quarters, so that no valley is met twice in the same way. */
const PIECE = 6400, clear = [];
for (let z = -11200; z <= 11200; z += 1600) for (let x = -11200; x <= 11200; x += 1600) {
  let w = 0;
  for (let v = -3200; v <= 3200; v += 800) for (let u = -3200; u <= 3200; u += 800) w = Math.max(w, bilinear(shore, LN, LS, SURVEY, x + u, z + v));
  if (w < .02) clear.push([x, z]);
}
const dice = (i, j, k) => { let h = Math.imul(i + 91, 374761393) ^ Math.imul(j + 57, 668265263) ^ Math.imul(k + 13, 1274126177); h = Math.imul(h ^ h >>> 13, 1274126177); return ((h ^ h >>> 16) >>> 0) / 4294967296; };
function piecesAt(x, z) {
  const gx = x / PIECE, gz = z / PIECE, i = Math.floor(gx), j = Math.floor(gz);
  let s = 0, w = 0;
  for (let b = 0; b < 2; b++) for (let a = 0; a < 2; a++) {
    const u = gx - i - a, v = gz - j - b, k = smooth(1, 0, Math.abs(u)) * smooth(1, 0, Math.abs(v));
    if (k <= 0) continue;
    const [cx, cz] = clear[Math.floor(dice(i + a, j + b, 1) * clear.length)], turn = Math.floor(dice(i + a, j + b, 2) * 4), du = u * PIECE, dv = v * PIECE;
    const [p, q] = [[du, dv], [-dv, du], [-du, -dv], [dv, -du]][turn];
    s += k * hillsAt(clamp(cx + p, -SURVEY, SURVEY), clamp(cz + q, -SURVEY, SURVEY)); w += k * k;
  }
  return s / Math.sqrt(w);
}

function outside(x, z) {
  const reach = Math.max(Math.abs(x), Math.abs(z)) - SURVEY;
  let h = bilinear(form, CN, CS, HALF, x, z);
  const b = bilinear(broken, CN, CS, HALF, x, z);
  h += mix(hillsAt(fold(x), fold(z)), piecesAt(x, z), smooth(300, 2600, reach)) * b;
  for (const d of domes) {
    const r = Math.hypot(x - d.x, (z - d.z) * 1.12) * (1 + .07 * Math.sin(3 * Math.atan2(z - d.z, x - d.x) + 1)), k = 1 - smooth(d.flat, d.foot, r);
    // A steep side that eases at the foot, with shallow ribs.
    if (k > 0) h = Math.max(h, mix(h, d.top - 26 * (r / d.foot) - 9 * Math.abs(Math.sin(5 * Math.atan2(z - d.z, x - d.x))) * smooth(200, 900, r), k ** 1.15));
  }
  return h;
}
/** The survey rules at its edge and lets go over some kilometres. */
function land(x, z) {
  const a = clamp(x, -SURVEY, SURVEY), b = clamp(z, -SURVEY, SURVEY), d = Math.hypot(x - a, z - b);
  if (d === 0) return surveyAt(x, z);
  let h = outside(x, z);
  if (d < 5200) {
    // Farther out the difference is asked over a wider piece of the edge.
    let s = 0, w = 0;
    for (let k = -3; k <= 3; k++) {
      const o = k * d * .22, p = Math.abs(x) > SURVEY ? a : clamp(a + o, -SURVEY, SURVEY), q = Math.abs(z) > SURVEY ? b : clamp(b + o, -SURVEY, SURVEY), g = Math.exp(-k * k / 3);
      s += g * (Math.max(0, surveyAt(p, q)) - outside(p, q)); w += g;
    }
    h += s / w * (1 - smooth(0, 5200, d));
  }
  return h;
}
function water(x, z, h) {
  // ---- the floor of the Jordan valley
  if (z > 17000 && Math.abs(x) < 9000) {
    const [middle, half, floor] = across(VALLEY, z), d = Math.abs(x - middle), k = (1 - smooth(half, half + 1700, d)) * smooth(16800, 20200, z);
    h = mix(h, floor + 2.2 * Math.sin(x / 390 + z / 610) + 1.6 * Math.sin(x / 830 - z / 470) + Math.max(0, d - half * .55) * .009, k);
  }
  // ---- the gorge of the Yarmuk
  if (x > -400 && z > 14000) {
    // The hills lean into the gorge as spurs and side valleys, so that its walls are not a trough.
    const u = x + 260 * Math.sin(z / 830 + 1) + 120 * Math.sin(z / 310), v = z + 300 * Math.sin(x / 1270) + 130 * Math.sin(x / 470 + 2), [d, bed] = along(yarmuk, u, v), wide = 34 + bed * .28;
    const spurs = piecesAt(x * 1.7 + 900, z * 1.7), off = Math.max(0, d - wide - 90 * smooth(.2, .9, Math.sin(x / 690 + z / 910)));
    h = Math.min(h, bed + 2.5 + off * (.1 + .27 * smooth(0, 900, off)) + (spurs * .8 + 14) * smooth(40, 800, off));
  }
  h = Math.max(h, 2.6);
  // ---- the lake, with the beaches and the bed of the survey
  if (z >= SURVEY) {
    const [d] = along(lakeSouth, x, z);
    h = inLake(x, z) ? -Math.min(9, .25 + d / 14) : Math.min(h, .15 + d * .03 + Math.max(0, d - 110) * .3);
    const [j] = along(jordan, x, z);
    // Straight banks keep their line between posts 48 m apart.
    if (j < 260) h = Math.min(h, Math.max(-2.6, (j - 46) * .055));
    // Knee-deep where the road crosses it.
    h = Math.max(h, mix(-.42, -9, smooth(75, 170, Math.hypot(x - FORD[0], z - FORD[1]))));
  }
  return h;
}

export const heights = new Float64Array(N * N);
for (let j = 0; j < N; j++) for (let i = 0; i < N; i++) {
  const x = i * STEP - HALF, z = j * STEP - HALF;
  if (Math.max(Math.abs(x), Math.abs(z)) <= SURVEY) { heights[j * N + i] = survey[(2 * j - 640) * SN + 2 * i - 640]; continue; }
  const u = calm(x), v = calm(z);
  heights[j * N + i] = water(u, v, land(u, v));
}
const out = Buffer.alloc(N * N * 2);
heights.forEach((h, k) => out.writeInt16LE(Math.round(h * 10), 2 * k));
if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const target = new URL('ios/Dados/mundo.bin', root);
  if (!process.argv.includes('--conferir')) { writeFileSync(target, out); console.log(`mundo.bin: ${out.length} bytes, ${pins.length} alturas conhecidas`); }
  else {
    // Another processor may round a sine differently: one decimetre is allowed.
    const old = readFileSync(target);
    let worst = old.length === out.length ? 0 : Infinity;
    for (let k = 0; k < out.length && worst < Infinity; k += 2) worst = Math.max(worst, Math.abs(old.readInt16LE(k) - out.readInt16LE(k)));
    if (worst > (process.arch === 'x64' ? 0 : 1)) { console.error('DIFERENTE mundo.bin'); process.exit(1); }
    console.log('mundo.bin confere');
  }
}
