// What the ORIGINAL modules plant around the lake: every root of some squares, and what is shown while a player walks and jumps.
// GalileeGroveTests repeats it.
//   node ios/tools/gerar-referencias-bosques-galileia.mjs            writes galilee-grove.json
//   node ios/tools/gerar-referencias-bosques-galileia.mjs --conferir fails if the committed file no longer matches src/
import {THREE, root} from './cenario/gancho.mjs';
import {keep} from './cenario/conferir.mjs';
import {boxes, coreStations, market, roads, terrain, thresholds, towns} from './gerar-galileia.mjs';
import {accessTrails} from '../../src/galilee-access.ts';
import {groveLayout} from '../../src/galilee-grove-layout.ts';
import {regionalFields} from '../../src/galilee-fields-layout.ts';

// The hooks must be in place first: this module asks for the address of the site.
const {galileeGrove} = await import('../../src/galilee-grove.ts');
const round = (v, d = 5) => Number(v.toFixed(d)) + 0, cell = v => Math.floor(v / 96);
const lanes = [...roads, ...accessTrails(), ...towns.flatMap(t => t.streets)];
// The village is nearer than the groves begin, so only what belongs to the towns decides. One tree stands for those of the village.
const solids = [...towns.flatMap(t => t.boxes), ...towns.flatMap(t => t.thresholds), ...market.slice(coreStations).flatMap(s => s.colliders)];
const occupied = (x, z, r) => (x - 702) ** 2 + (z + 655) ** 2 < (r + .4) ** 2;

const layout = groveLayout(terrain, lanes, solids, occupied), fields = regionalFields(terrain, layout, lanes);
const row = p => [p.kind, ...[p.x, p.y, p.z, p.distantY, p.dx, p.dz, p.yaw, p.wide, p.tall, p.deep].map(v => round(v, 4)), p.hue, round(p.light, 4), round(p.radius, 4), round(p.reach, 4)];
const total = list => [list.length, round(list.reduce((s, p, i) => s + (p.x + 2 * p.y + 3 * p.z + p.wide * 40 + p.tall * 30 + p.yaw * 7 + p.light * 11) * (i % 5 + 1), 0), 2)];
const squares = [], spots = [...towns.map(t => t.center), ...roads.map(r => r.points[r.points.length >> 1]), {x: 702, z: -655}, {x: -3963, z: 1334}, {x: 15290, z: -15150}, {x: 80, z: 6032}];
for (const p of spots) for (const [i, j] of [[0, 0], [1, 1]]) {
  const c = layout.cell(cell(p.x) + i, cell(p.z) + j), low = layout.carpet(c), farm = fields.prepare(c, true);
  squares.push({cell: [c.ix, c.iz], roots: total(c.roots), low: total(low), rows: total(farm.rows), edge: total(farm.edge),
    samples: [c.roots, low, farm.rows, farm.edge].flatMap(l => squares.length % 3 ? [] : l.filter((_, k) => k % 41 === 2)).map(row)});
}
const probes = [];
for (let i = 0; i < 160; i++) {
  const c = layout.cell(cell(-3963) + i % 9, cell(1334) + (i >> 4)), t = c.roots[i % Math.max(1, c.roots.length)] ?? {x: c.ix * 96 + 7, z: c.iz * 96 + 9, radius: 0};
  const x = round(t.x + (i % 5) * .3), z = round(t.z - (i % 3) * .3), r = i % 4 * .2;
  probes.push([x, z, r, Number(layout.blocked(x, z, r))]);
}

function walk(mobile, steps) {
  const scene = new THREE.Scene(), core = new THREE.Group();
  core.userData.treeBlocked = occupied;
  scene.add(core);
  const grove = galileeGrove(scene, terrain, lanes, solids, mobile), looks = [];
  const groups = () => scene.children.filter(g => g !== core).flatMap(g => g.children).filter(m => m.name.endsWith('-0'));
  let last = null;
  for (const [x, z, frames] of steps) {
    // A straight walk from the last place, at the pace of the accelerated journey.
    for (let i = 1; i <= frames; i++) {
      const u = last ? i / frames : 1, p = {x: last ? last.x + (x - last.x) * u : x, z: last ? last.z + (z - last.z) * u : z};
      grove.update(p, 0);
    }
    last = {x, z};
    const all = {};
    for (const m of groups()) {
      const [, kind, tier] = m.name.split('-'), v = m.instanceMatrix.array, c = m.instanceColor?.array, sum = [0, 0, 0, 0, 0];
      for (let i = 0; i < m.count; i++) {
        const e = v.subarray(i * 16, i * 16 + 16);
        sum[0] += e[12]; sum[1] += e[13]; sum[2] += e[14]; sum[3] += Math.hypot(e[0], e[2]) + e[5];
      }
      // Only trees keep the colour on another mesh.
      if (c) for (let i = 0; i < m.count * 3; i++) sum[4] += c[i];
      all[kind + ' ' + tier] = [m.count, ...sum.map(s => round(s, 2)), Number(m.castShadow)];
    }
    looks.push({at: [x, z], frames, pending: grove.diagnostics().pending, all});
  }
  return {mobile, looks};
}
const steps = [[-3963, 1334, 1], [-3963, 1334, 90], [-4010, 1360, 12], [-4400, 1580, 160], [0, 26, 1], [-6120, 5690, 1], [-6120, 5690, 120]];
const data = {plots: fields.plots, squares, probes, walks: [walk(true, steps), walk(false, steps)]};
keep(new URL('ios/GTACore/Tests/GTACoreTests/Fixtures/galilee-grove.json', root), JSON.stringify(data).replaceAll('},{', '},\n{') + '\n', 1e-3);
console.log(fields.plots, 'plots;', squares.map(s => [s.roots[0], s.low[0], s.rows[0], s.edge[0]].join('/')).join(' '));
for (const w of data.walks) for (const l of w.looks) console.log(w.mobile, l.at.join(), l.pending, Object.entries(l.all).filter(e => e[1][0]).map(([k, v]) => k + '=' + v[0]).join(' '));
