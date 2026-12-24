// The map of the walked rays: node ios/tools/mundo/raios.mjs FOLDER OUT.png [x0 z0 side pixels]
// FOLDER holds the raios-N.json that `RAIOS=FOLDER` makes OpenWorldTests.testSurvey write. Cream: his way on foot. Blue: under
// sail. Small dark dots: a tree, a wall, a table or a person held him. Red: the end of the map, or nothing that can be seen.
import {readdirSync, readFileSync, writeFileSync} from 'node:fs';
import {join} from 'node:path';
import {png} from './png.mjs';
import {shade} from './carta.mjs';
const [folder, target, x0 = -32000, z0 = -32000, side = 64000, size = 1600] = process.argv.slice(2).map((v, i) => i > 1 ? +v : v);
const rays = readdirSync(folder).filter(f => /^raios-\d+\.json$/.test(f)).flatMap(f => JSON.parse(readFileSync(join(folder, f), 'utf8')));
const rgb = shade(readFileSync(new URL('../../Dados/mundo.bin', import.meta.url)), x0, z0, side, size), old = 15360;
// A survey of the world before the wider land never leaves the first square: what lies outside did not exist.
const reach = rays.reduce((m, r) => r.way.reduce((n, p) => Math.max(n, Math.abs(p[0]), Math.abs(p[1])), m), 0), isOld = reach <= old;
const dot = (x, z, r, color, k = 1) => {
  const i = (x - x0) / side * size, j = (z - z0) / side * size;
  for (let b = Math.floor(j - r); b <= j + r; b++) for (let a = Math.floor(i - r); a <= i + r; a++) {
    if (a < 0 || b < 0 || a >= size || b >= size || (a + .5 - i) ** 2 + (b + .5 - j) ** 2 > r * r) continue;
    for (let c = 0; c < 3; c++) { const o = (b * size + a) * 3 + c; rgb[o] = rgb[o] * (1 - k) + color[c] * k; }
  }
};
const line = (p, q, r, color, k) => {
  const n = Math.max(1, Math.ceil(Math.hypot(q[0] - p[0], q[1] - p[1]) / side * size));
  for (let i = 0; i <= n; i++) dot(p[0] + (q[0] - p[0]) * i / n, p[1] + (q[1] - p[1]) * i / n, r, color, k);
};
if (isOld) for (let j = 0; j < size; j++) for (let i = 0; i < size; i++) {
  if (Math.max(Math.abs(x0 + (i + .5) / size * side), Math.abs(z0 + (j + .5) / size * side)) > old) rgb.fill(34, (j * size + i) * 3, (j * size + i) * 3 + 3);
}
const corners = [[-old, -old], [old, -old], [old, old], [-old, old], [-old, -old]];
for (let i = 0; i < 4; i++) for (let d = 0; d < 1; d += .02) line([0, 1].map(k => corners[i][k] + (corners[i + 1][k] - corners[i][k]) * d), [0, 1].map(k => corners[i][k] + (corners[i + 1][k] - corners[i][k]) * (d + .01)), size / 1100, [122, 28, 44], .9);
const seen = c => !/^(borda|nada)/.test(c), causes = {};
let walked = 0, sailed = 0, trapped = 0;
for (const r of rays) {
  const length = r.way.slice(1).reduce((s, p, i) => s + Math.hypot(p[0] - r.way[i][0], p[1] - r.way[i][1]), 0), bySail = length > 1500;
  if (bySail) sailed += length; else walked += length;
  if (r.isTrapped) trapped++;
  for (let i = 1; i < r.way.length; i++) line(r.way[i - 1], r.way[i], bySail ? size / 900 : size / 1000, bySail ? [24, 62, 128] : [255, 248, 224], .85);
}
for (const pass of [true, false]) for (const r of rays) for (const s of r.stops) if (seen(s.cause) === pass) {
  causes[s.cause] = (causes[s.cause] ?? 0) + 1;
  dot(s.x, s.z, pass ? size / 900 : size / 170, pass ? [60, 40, 24] : [214, 30, 30], pass ? .7 : 1);
}
writeFileSync(target, png(size, size, rgb));
console.log(`${rays.length} caminhos, ${(walked / 1000).toFixed(0)} km a pé, ${(sailed / 1000).toFixed(0)} km de barco, ${trapped} sem saída, mais longe ${(reach / 1000).toFixed(1)} km`);
console.log(Object.entries(causes).sort((a, b) => b[1] - a[1]).map(([k, v]) => `${k}: ${v}`).join('; '));
