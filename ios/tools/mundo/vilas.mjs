// Houses and lanes of the towns beyond the five of the web version: the planner of src/galilee-towns.ts, which only knows those five,
// with the measures of these. The planner of the houses themselves is the original.
import {terrain} from './terreno.mjs';
import {planDwelling, STEP_RUN, STEP_WIDTH} from '../../../src/dwelling-plan.ts';
import {collide} from '../../../src/market-layout.ts';
import {buildingPoint, distanceToSegment, pathIntersects, rng} from '../../../src/world-layout.ts';

/** Each ward: metres east and south of the square, the side of its streets in degrees, streets, lots along each, and their bend. */
const plans = {
  nazareth: {seed: 20311, gap: 2.5, spacing: 10.6, width: 6.2, vacancy: .1, wards: [[0, 0, 96, 4, 13, 2.8], [-66, -72, 62, 3, 9, 3], [72, 60, 112, 3, 8, -3.2]]},
  cana: {seed: 64106, gap: 2.5, spacing: 10.7, width: 6.3, vacancy: .1, wards: [[0, 0, 84, 4, 12, 2.2], [68, -60, 52, 3, 8, 3], [-60, 70, 120, 2, 8, -2.6]]},
  nain: {seed: 71117, gap: 2.55, spacing: 10.8, width: 6.2, vacancy: .11, wards: [[0, 0, 100, 3, 12, 2], [58, 54, 70, 3, 7, -2.4], [-62, -46, 30, 2, 8, 2]]},
  daberath: {seed: 19122, gap: 2.55, spacing: 10.8, width: 6.2, vacancy: .11, wards: [[0, 0, 70, 3, 11, 1.8], [-54, 58, 112, 3, 7, 2.6]]},
  gadara: {seed: 90826, gap: 2.8, spacing: 10.8, width: 7.1, vacancy: .04, wards: [[0, 0, 88, 6, 16, .5], [-40, -130, 88, 4, 9, .5], [100, 78, -2, 4, 8, .6]]},
  gergesa: {seed: 50112, gap: 2.55, spacing: 10.9, width: 6.3, vacancy: .1, wards: [[0, 0, 12, 3, 9, 1.4], [44, -66, 30, 2, 6, 2]]},
};
const n = v => Number(v.toFixed(6)) + 0;

/** The gentlest ground near the place, dry all around, for the middle of a town. */
export function square([x, z], reach = 420) {
  let best, least = Infinity;
  for (let dz = -reach; dz <= reach; dz += 30) for (let dx = -reach; dx <= reach; dx += 30) {
    let s = 0, wet = false;
    for (let v = -120; v <= 120; v += 24) for (let u = -120; u <= 120; u += 24) { const k = Math.hypot(u, v) < 60 ? 2.2 : 1; s += k * terrain.slopeAt(x + dx + u, z + dz + v) ** 2; wet ||= terrain.heightAt(x + dx + u, z + dz + v) < 2; }
    const cost = Math.sqrt(s / 180) + Math.hypot(dx, dz) / reach * .035;
    if (!wet && cost < least) { least = cost; best = {x: Math.round(x + dx), z: Math.round(z + dz)}; }
  }
  return best;
}

export function town(id, center, roads, firstId) {
  const {seed, gap, spacing, width, vacancy, wards} = plans[id], random = rng(seed), homes = [], boxes = [], thresholds = [], lanes = [], grid = new Map(), cell = (x, z) => Math.floor(x / 18) + Math.floor(z / 18) * 65536;
  const lines = [{ax: center.x, az: center.z, bx: center.x, bz: center.z, r: 10}];
  for (const road of roads) for (let i = 1; i < road.points.length; i++) {
    const [a, b] = [road.points[i - 1], road.points[i]];
    if (Math.min(Math.hypot(a[0] - center.x, a[1] - center.z), Math.hypot(b[0] - center.x, b[1] - center.z)) < 560) lines.push({ax: a[0], az: a[1], bx: b[0], bz: b[1], r: road.width / 2});
  }
  const near = p => grid.get(cell(p.x, p.z)) ?? [], reserved = b => lines.some(s => pathIntersects(s, b));
  function add(lot) {
    const {x, z, w, d, rot} = lot, box = {x, z, hx: w / 2 + .04, hz: d / 2 + .04, rot};
    if (terrain.slopeAt(x, z) > .17 || terrain.heightAt(x, z) < 1.5 || reserved(box)) return;
    for (const i of near(box)) if (collide(box, boxes[i], 1.42) || collide(box, thresholds[i], .51)) return;
    // The lot is rounded as it is written, so that the game plans the same house from it.
    const short = {x: n(x), z: n(z), w: n(w), d: n(d), h: n(lot.h), rot: n(rot), variant: lot.variant}, home = planDwelling(terrain, {...short, y: 0, foundation: 0}, firstId + homes.length), b = home.plan;
    if (b.foundation > 1.34 || home.steps.length > 5) return;
    const reach = STEP_RUN * home.steps.length + .62, entry = {...buildingPoint(b, home.gate.x, d / 2 + reach / 2), rot: b.rot, hx: STEP_WIDTH / 2, hz: reach / 2};
    if (reserved(entry)) return;
    for (const i of near(box)) if (collide(entry, boxes[i], .51) || collide(entry, thresholds[i], .28)) return;
    box.rot = b.rot;
    for (let u = -1; u <= 1; u++) for (let v = -1; v <= 1; v++) { const k = cell(x, z) + u + v * 65536; grid.set(k, [...grid.get(k) ?? [], boxes.length]); }
    boxes.push(box); thresholds.push(entry); homes.push(short);
    return true;
  }
  for (const [east, south, normal, streets, count, bend] of wards) {
    const frame = {x: center.x + east, z: center.z + south, rot: normal * Math.PI / 180}, length = count * spacing / 2;
    for (let j = 0; j < streets; j++) {
      const axis = (j - (streets - 1) / 2) * 22.3, fronts = [], curve = x => axis + bend * (1 - (x / length) ** 2), shift = (random() - .5) * 7.3;
      for (const side of [-1, 1]) {
        const stagger = (random() - .5) * 3.5;
        for (let k = 0; k < count; k++) {
          const i = k - (count - 1) / 2;
          if (random() < vacancy + (k === 0 || k === count - 1 ? .21 : 0)) continue;
          const x = spacing * i + Math.sign(i) * Math.floor((Math.abs(i) + 1) / 4) * 3.7 + shift + stagger + (random() - .5) * .94, d = 5.78 + random() * 1.64, w = width + random() * 2.08;
          const z = curve(x) + side * (gap + d / 2 + random() * .66), rot = frame.rot + Math.atan(2 * bend * x / (length * length)) + (side === 1 ? Math.PI : 0) + (random() - .5) * .065;
          if (add({...buildingPoint(frame, x, z), w, d, h: 2.73 + random() * .88, rot, variant: Math.floor(random() * 3)})) fronts.push(x);
        }
      }
      fronts.sort((a, b) => a - b);
      for (let i = 0; i < fronts.length; i++) {
        const start = fronts[i] - 4.5;
        while (i + 1 < fronts.length && fronts[i + 1] - fronts[i] < spacing * 2.26) i++;
        const end = fronts[i] + 4.5, parts = Math.ceil((end - start) / 13);
        if (end - start >= spacing) lanes.push(Array.from({length: parts + 1}, (_, k) => { const x = start + (end - start) * k / parts; return buildingPoint(frame, x, curve(x)); }));
      }
    }
  }
  // Houses also line the roads that enter the town.
  const fronts = [];
  for (const {ax, az, bx, bz, r} of lines.slice(1)) {
    const l = Math.hypot(bx - ax, bz - az), count = Math.max(1, Math.floor(l / 10));
    for (let i = 0; i < count; i++) { const u = (i + .5) / count, x = ax + (bx - ax) * u, z = az + (bz - az) * u, away = Math.hypot(x - center.x, z - center.z); if (away > 11 && away < 125) fronts.push({x, z, rot: Math.atan2(-(bz - az), bx - ax), away, r}); }
  }
  for (const a of fronts.sort((a, b) => a.away - b.away || a.x - b.x || a.z - b.z)) for (const side of [-1, 1]) {
    const d = 5.65 + random() * 1.15, w = 6.3 + random() * 1.8, p = buildingPoint(a, 0, side * (a.r + 2.24 + d / 2 + random() * .4)), rot = a.rot + (side === 1 ? Math.PI : 0) + (random() - .5) * .065;
    const h = 2.7 + random() * .92, variant = Math.floor(random() * 3);
    if (a.away <= 55 || near(p).length) add({...p, w, d, h, rot, variant});
  }
  // The worn middle of the lanes, where no house stands in it.
  const streets = [];
  for (const points of lanes) {
    let strip = [];
    const finish = () => { if (strip.length > 1) streets.push(strip); strip = []; };
    for (let j = 1; j < points.length; j++) {
      const [a, b] = [points[j - 1], points[j]], s = {ax: a.x, az: a.z, bx: b.x, bz: b.z, r: .99};
      if (distanceToSegment(center.x, center.z, s) < 12.9 || near({x: (a.x + b.x) / 2, z: (a.z + b.z) / 2}).some(i => pathIntersects(s, boxes[i]) || pathIntersects(s, thresholds[i]))) { finish(); continue; }
      if (!strip.length) strip.push(a);
      strip.push(b);
    }
    finish();
  }
  return {lots: homes.map(h => [h.x, h.z, h.w, h.d, h.h, h.rot, h.variant]), streets: streets.map(points => ({width: 1.98, points: points.map(p => [n(p.x), n(p.z)])}))};
}
