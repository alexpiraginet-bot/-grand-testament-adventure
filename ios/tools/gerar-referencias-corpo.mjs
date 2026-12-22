// Runs the ORIGINAL pose layers of the hero in Node 24 on a made-up skeleton: walk, slopes, stairs, water, jumps, edges, bench,
// ladder, oars, net, vessels, the things of a house, a word in the street. The Swift tests play the same scripts and compare
// every joint.
//   node ios/tools/gerar-referencias-corpo.mjs            writes the fixtures
//   node ios/tools/gerar-referencias-corpo.mjs --conferir fails if a committed fixture no longer matches src/
import {root, THREE} from './cenario/gancho.mjs';
import {keep} from './cenario/conferir.mjs';
import {person} from './corpo/esqueleto.mjs';
import {animatedActor} from '../../src/animated-actor.ts';
import {gripLayer} from '../../src/handwork-pose.ts';
import {createTraversalPose} from '../../src/traversal-pose.ts';
import {DomesticPose} from '../../src/domestic-pose.ts';
import {createPolitePose} from '../../src/polite-pose.ts';
import {fixturePoint} from '../../src/household.ts';
import {createSkipPose} from '../../src/shore-skip-pose.ts';
import {vaultPose} from '../../src/traversal-vault.ts';
import {roofDuration, sampleRoofAscent} from '../../src/roof-ascent.ts';
import {MOTION} from '../../src/traversal.ts';

const {clamp, lerp, smoothstep} = THREE.MathUtils, fixed = (v, n = 4) => +(+v).toFixed(n) + 0;
const grounds = {
  flat: () => 0,
  slope: (x, z) => .21 * x - .13 * z,
  stairs: (x, z) => .15 * Math.floor(clamp(-z / .34, 0, 9)),
  gap: x => x > .3 ? NaN : .02 * Math.floor(x / .11),
  rough: (x, z) => .13 * ((Math.floor(z / .19) + Math.floor(x / .13)) & 1),
};
const kinds = ['jar', 'basket', 'bowl', 'yarn'];

// A script has one track for each value: [frame, value, frame, value…], straight lines between, null for nothing.
const at = (track, f) => {
  if (!track) return undefined;
  let i = 0;
  while (i + 2 < track.length && track[i + 2] <= f) i += 2;
  const a = track[i + 1], b = track[i + 3];
  if (f < track[0] || a === null) return undefined;
  return b === undefined || b === null ? a : a + (b - a) * (f - track[i]) / (track[i + 2] - track[i]);
};
/** Turns a function of the frame that returns values by name into tracks with a key every `step` frames. */
function sampled(from, to, step, fn) {
  const tracks = {};
  for (let f = from; f <= to; f += step) for (const [name, v] of Object.entries(fn(f))) (tracks[name] ??= []).push(f, v === null ? null : fixed(v));
  return tracks;
}
/** The way of a walker with the given speeds and headings, on a ground. */
function trip(frames, dt, speed, heading, ground = 'flat', x = 0, z = 0) {
  const out = {speed, heading, x: [0, x], z: [0, z], y: [0, fixed(grounds[ground](x, z))]};
  for (let f = 1; f <= frames; f++) {
    const v = at(speed, f), h = at(heading, f);
    x += Math.sin(h) * v * dt; z -= Math.cos(h) * v * dt;
    if (f % 4 === 0) { out.x.push(f, fixed(x)); out.z.push(f, fixed(z)); const y = grounds[ground](x, z); out.y.push(f, fixed(Number.isFinite(y) ? y : 0)); }
  }
  return out;
}
const merge = (...parts) => {
  const out = {};
  for (const p of parts) for (const [k, v] of Object.entries(p)) out[k] = out[k] ? [...out[k], ...v] : v;
  return out;
};
const wrists = (f, swing = 9) => {
  const a = f / swing;
  return {oarLx: -.29 + .03 * Math.sin(a), oarLy: 1.08 + .11 * Math.cos(a), oarLz: -.36 - .13 * Math.sin(a), oarRx: .30, oarRy: 1.09 + .11 * Math.cos(a + .4), oarRz: -.35 - .13 * Math.sin(a + .4)};
};
const ladder = {id: 0, home: 0, dx: 0, dz: -1, x: 0, y: .03, z: 0, count: 8, step: .31, rise: 2.7, run: .7, start: {x: 0, y: 0, z: .47}, end: {x: 0, y: 2.7, z: -1.53}};
const climb = (from, to, start, pace) => sampled(from, to, 6, f => {
  const p = sampleRoofAscent(ladder, start + (f - from) * pace), out = {x: p.x, y: p.y, z: p.z, roofY: p.y, roofBlend: p.blend, roofLean: p.lean, roofSway: p.sway};
  for (const [k, c] of [['handL', p.handL], ['handR', p.handR], ['footL', p.footL], ['footR', p.footR]]) Object.assign(out, {[k + 'x']: c.x, [k + 'y']: c.y, [k + 'z']: c.z, [k + 'w']: c.weight, [k + 'h']: c.hold, [k + 'b']: c.bar ?? 0, ...'post' in c ? {[k + 'p']: c.post} : {}});
  return out;
});
const jump = (from, launch, run, frames, dt, surface = 0) => {
  const end = (launch + Math.sqrt(launch * launch - 2 * MOTION.gravity * surface)) / MOTION.gravity;
  return sampled(from, from + frames, 1, f => {
    const t = (f - from) * dt, up = t < end, y = up ? launch * t - .5 * MOTION.gravity * t * t : surface;
    return {air: up ? Math.min(1, t * 14) : Math.max(0, 1 - 9 * (t - end)), vy: up ? launch - MOTION.gravity * t : 0, y, speed: run, clearance: up ? y - surface : null};
  });
};
const stoneJump = (from, side) => {
  const v = {start: {x: 0, y: .4, z: 1}, finish: {x: 0, y: .38, z: -1.4}, entry: .6, exit: 1.5, distance: 2.4, duration: .58, top: 1.05, point: {x: .345 * side, z: -.05, y: 1.04}, side, middle: 1.07, elapsed: 0, speed: 4.1, rules: MOTION};
  return sampled(from, from + 34, 1, f => {
    v.elapsed = Math.min(v.duration, (f - from) / 60);
    const p = vaultPose(v), d = p.phase * v.distance, u = clamp(d / v.entry, 0, 1), w = clamp((v.distance - d) / .9, 0, 1);
    return {air: Math.min(1, (f - from) / 5), vy: 2 - 4 * p.phase, y: .4 + .68 * Math.min(smoothstep(u, 0, 1), smoothstep(w, 0, 1)), z: 1 - d, vaultPhase: p.phase, vaultWeight: p.weight, vaultSide: side,
      vaultX: p.point.x, vaultY: p.point.y, vaultZ: p.point.z, vaultHip: p.hip, vaultOffset: p.offset};
  });
};
const edge = (from, frames, ledge, extra) => sampled(from, from + frames, 2, f => {
  const t = (f - from) / frames, up = smoothstep(t, .13, .97);
  return {climb: t, y: ledge.y0 + ledge.rise * up, ledgeY: ledge.rise * (1 - up), ledgeZ: ledge.z * (1 - smoothstep(t, .55, 1)), z: ledge.z0 - ledge.z * smoothstep(t, .55, 1), ...extra};
});
const none = (f, ...names) => Object.fromEntries(names.map(n => [n, [f, null]]));
const boardingPoints = [[-3.1, .9, 0], [-2.2, .92, .1], [-1.3, .95, .1], [-.4, .97, 0], [.5, .72, 0], [1.05, .42, .05], [1.62, .31, .1], [2.1, .31, -.05]];

const pack = list => list.map(({name, every, frames, ground = 'flat', starts, ...tracks}) => ({name, every, frames, ground, ...starts ? {starts} : {}, tracks: Object.fromEntries(Object.entries(tracks).map(([k, v]) => [k, v.map(n => n === null ? null : fixed(n))]))}));
const scripts = pack([
  {name: 'walk', every: 17, frames: 330, dt: [0, 1 / 60], ...trip(330, 1 / 60, [0, 0, 20, 0, 40, 1.3, 90, 1.3, 120, 2.5, 150, 4.2, 200, 5.2, 235, 5.2, 250, 0, 290, 0, 300, 2, 312, 0], [0, .4, 60, .4, 110, 1.5, 240, 1.9])},
  {name: 'slow frames', every: 4, frames: 60, dt: [0, .1, 20, .05, 40, .12], ...trip(60, .08, [0, 1.8, 15, 3.4, 30, .8, 38, 0, 45, 1.2], [0, -2, 40, -1])},
  {name: 'slope', every: 13, frames: 180, ground: 'slope', dt: [0, 1 / 60], ...trip(180, 1 / 60, [0, 1.4, 80, 3.4, 130, 3.4, 150, 0], [0, 1.2, 90, 1.2, 120, 2.8], 'slope')},
  {name: 'stairs', every: 13, frames: 176, ground: 'stairs', dt: [0, 1 / 60], ...trip(176, 1 / 60, [0, 1.6, 130, 1.6, 150, 0], [0, 0], 'stairs', 0, .4)},
  {name: 'hole', every: 12, frames: 84, ground: 'gap', dt: [0, 1 / 60], ...trip(84, 1 / 60, [0, 1.2], [0, 1.3], 'gap', -.7)},
  {name: 'sudden run', every: 4, frames: 72, dt: [0, 1 / 60], ...trip(72, 1 / 60, [0, 1, 30, 1, 31, 5.2, 60, 5.2, 61, .9], [0, 2])},
  {name: 'rough', every: 9, frames: 105, ground: 'rough', dt: [0, 1 / 60], ...trip(105, 1 / 60, [0, 1.1, 60, 2.4, 80, 0], [0, .6], 'rough')},
  {name: 'vessels', every: 17, frames: 300, dt: [0, 1 / 60], ...merge(trip(300, 1 / 60, [0, 0, 60, 0, 80, 2, 140, 3.4, 180, 0], [0, 0]), {loaded: [0, 0, 9, 0, 10, 1, 119, 1, 120, 0, 199, 0, 200, 1, 260, 1, 261, 0]}),
    held: [0, null, 10, 0, 60, 1, 90, 1, 120, null, 200, 2, 220, 2, 221, 3, 260, null], radius: [0, null, 60, .28, 90, .28, 120, null], release: [0, null, 120, 0, 132, 1, 133, null, 260, 0, 272, 1, 273, null], inviting: [0, 0, 150, 0, 184, 0, 185, 1, 199, 1, 200, 0, 280, 1]},
  {name: 'invitation', every: 13, frames: 80, dt: [0, 1 / 30], speed: [0, 0, 60, 0, 61, .4], inviting: [0, 0, 5, 1, 45, 1, 46, 0]},
  {name: 'net', every: 13, frames: 120, dt: [0, 1 / 60], speed: [0, 0], reach: [0, null, 5, 0, 40, 1, 70, .2, 90, .7, 100, null], lift: [0, null, 5, .1, 40, 1, 60, .1, 100, null]},
  {name: 'oars', every: 13, frames: 176, dt: [0, 1 / 60], ...merge({speed: [0, 0], reach: [0, null, 6, .4, 140, null], lift: [0, null, 6, .3, 140, null]}, sampled(6, 138, 3, f => wrists(f)), {...none(140, 'oarLx'), air: [0, 0, 60, 0, 66, 1, 80, 1, 88, 0], vy: [0, 0, 60, 3, 88, -4, 89, 0]})},
  {name: 'swim', every: 17, frames: 300, dt: [0, 1 / 60], speed: [0, .5, 40, 1.8, 90, 1.8, 110, .2, 150, .2, 190, 1.7], heading: [0, 2.2], swim: [0, 0, 5, 0, 30, 1, 260, 1, 290, 0], stroke: [0, 0, 300, 23], depth: [0, .9, 60, 2.4, 230, 2.4, 260, .9, 300, .5],
    y: [0, -.9, 30, -1.24, 95, -1.24, 120, -2.1, 180, -2.6, 215, -1.24, 260, -1.05, 300, -.5], diveBlend: [0, null, 95, 0, 112, 1, 200, 1, 215, 0, 216, null], divePitch: [0, null, 95, 0, 115, .7, 150, .6, 180, -.1, 200, -.6, 215, 0]},
  {name: 'knot', every: 13, frames: 128, dt: [0, 1 / 60], speed: [0, .1], swim: [0, 1], stroke: [0, 1, 128, 6], depth: [0, 3.1], y: [0, -2.2], diveBlend: [0, 1], divePitch: [0, .1], anchorX: [0, .21], anchorY: [0, -3.31], anchorZ: [0, -.37], anchorW: [0, 0, 60, 1, 90, 1, 128, 0]},
  {name: 'pier', every: 10, frames: 154, dt: [0, 1 / 60], ...merge({speed: [0, 1.5, 30, .2], swim: [0, 1, 34, 1, 60, 1, 74, 0], stroke: [0, 0, 60, 5], depth: [0, 2.3, 110, 2.3, 111, 0], pier: [0, 0, 20, 0, 21, 1, 109, 1, 110, 0], stone: [0, 0], y: [0, -1.24, 39, -1.24]}, edge(40, 70, {y0: -1.24, rise: 1.75, z: .42, z0: 0}, {}), {climb: [111, 0]})},
  {name: 'wading', every: 6, frames: 80, dt: [0, 1 / 60], speed: [0, 1.3, 30, .3], swim: [0, 1, 8, 0], stroke: [0, 1, 8, 2], depth: [0, .9], pier: [0, 1], y: [0, -.9], climb: [0, 0, 44, 0, 80, .3], ledgeY: [0, null, 44, 1.4, 80, 1.1], ledgeZ: [0, null, 44, .5, 80, .5]},
  {name: 'stone', every: 10, frames: 98, dt: [0, 1 / 60], ...merge({speed: [0, 1.5, 12, 0], stone: [0, 1.02, 80, 1.02, 81, 0]}, edge(14, 62, {y0: 0, rise: 1.02, z: .47, z0: 0}, {}), {climb: [77, 0]})},
  {name: 'jumps', every: 9, frames: 200, dt: [0, 1 / 60], ...merge({x: [0, 0]}, {speed: [0, 0]}, jump(6, 4.1, 0, 39, 1 / 60), {impactAge: [44, null, 45, 0, 80, .583, 81, null], impactPower: [44, null, 45, .42, 81, null], land: [0, 0, 44, 0, 45, 1, 60, 0]},
    jump(90, 4.1, 4.6, 39, 1 / 60), {impactAge: [129, 0, 165, .6, 166, null], impactPower: [129, .5, 166, null], speed: [130, 4.6, 160, 1], bump: [0, 0, 165, 0, 170, .8, 190, 0]})},
  {name: 'loaded jump', every: 8, frames: 66, dt: [0, 1 / 60], held: [0, 0], loaded: [0, 1], ...merge(jump(8, 3.4, 2, 33, 1 / 60), {land: [0, 0, 40, 0, 41, 1, 60, 0]})},
  {name: 'drop', every: 4, frames: 60, dt: [0, 1 / 60], ...merge({speed: [0, 1.6]}, jump(6, 0, 1.6, 12, 1 / 60, -.19), {impactAge: [17, null, 18, 0, 50, .55, 51, null], impactPower: [17, null, 18, .14, 51, null]})},
  {name: 'running drop', every: 4, frames: 48, dt: [0, 1 / 60], ...merge({speed: [0, 4.4]}, jump(20, 0, 4.4, 12, 1 / 60, -.19), {impactAge: [31, null, 32, 0, 48, .26], impactPower: [31, null, 32, .2]})},
  {name: 'plunge', every: 5, frames: 72, dt: [0, 1 / 60], ...merge({depth: [0, 2.6], stroke: [0, 0, 40, 0, 72, 2]}, jump(4, 2.6, 3.9, 27, 1 / 60, -2), {y: [31, -1.6, 50, -1.24], vy: [32, -3, 40, 0], speed: [32, 3, 60, 1], swim: [0, 0, 31, 0, 40, 1]})},
  {name: 'trip', every: 5, frames: 75, dt: [0, 1 / 60], ...merge(trip(75, 1 / 60, [0, 3.2, 40, 1.4], [0, 0]), {stumble: [0, 0, 10, 1, 40, 0], bump: [0, 0, 30, -.9, 60, 0]})},
  {name: 'bench', every: 14, frames: 144, dt: [0, 1 / 30], speed: [0, 0], heading: [0, 3], seatWeight: [0, 0, 30, 1, 108, 1, 138, 0], seatSurface: [0, .47, 70, .47, 71, .62], seatInset: [0, .45], seatPadded: [0, 0, 70, 0, 71, 1]},
  {name: 'vault', every: 4, frames: 48, dt: [0, 1 / 60], ...merge({speed: [0, 4.6]}, stoneJump(4, 1), none(39, 'vaultPhase'), {air: [39, 0], impactAge: [38, null, 39, 0, 48, .15], impactPower: [38, null, 39, .3]})},
  {name: 'left vault', every: 5, frames: 40, dt: [0, 1 / 60], ...merge({speed: [0, 4.6]}, stoneJump(4, -1))},
  {name: 'ladder', every: 17, frames: 243, dt: [0, 1 / 40], heading: [0, 0], speed: [0, 0], climbing: [0, 1], ...climb(0, 243, 0, roofDuration(ladder) / 243)},
  {name: 'stone throw', every: 6, frames: 66, dt: [0, 1 / 60], heading: [0, 1], speed: [0, 0], skipping: [0, null, 4, 0, 62, .97]},
  ...[false, true].map(back => ({name: back ? 'leaving' : 'boarding', every: back ? 17 : 13, frames: 180, dt: [0, 1 / 30], heading: [0, Math.PI / 2], backwards: [0, +back], boardPhase: [0, 0, 150, 7, 180, 7], boardSettle: [0, 0, 150, 0, 180, 1], speed: [0, 1.1, 150, 1.1, 151, 0],
    ...sampled(0, 180, 3, f => { const p = clamp(f / 150, 0, 1) * 7, i = Math.min(6, Math.floor(p)), way = back ? boardingPoints.toReversed() : boardingPoints, a = way[i], b = way[i + 1]; return {x: lerp(a[0], b[0], p - i), y: lerp(a[1], b[1], p - i), z: lerp(a[2], b[2], p - i)}; })})),
]);

// A house with one of everything. A task starts at a frame of its script.
const home = {id: 7, plan: {x: .6, y: .05, z: -1.2, rot: .4}, fixtures: [['mill', .5, .9], ['oven', -1.2, .4], ['grain', .9, -.7], ['lamp', -.4, -1.3], ['water', 1.3, .2], ['mat', -.9, -.6]].map(([kind, x, z]) => ({kind, x, z}))};
const tasks = Object.fromEntries(home.fixtures.map(f => { const p = fixturePoint(home, f); return [f.kind, [p.x, home.plan.y, p.z, home.plan.rot + Math.atan2(-f.x, -f.z)].map(v => fixed(v, 6))]; }));
/** He stands `distance` from a thing in direction `from` and looks `aside` of it. */
const before = (kind, distance, from, aside = 0) => ({x: [0, tasks[kind][0] - Math.sin(from) * distance], y: [0, .05], z: [0, tasks[kind][2] + Math.cos(from) * distance], heading: [0, from + aside], speed: [0, 0]});
const milling = (start, frames, pace = 1.9 / 114) => ({mill: [0, null, start, 1.9, start + frames, 1.9 - frames * pace, start + frames + 1, null]});
const at60 = {dt: [0, 1 / 60]};
const swing = (from, a, b, frames) => sampled(from, from + frames, 4, f => { const r = lerp(a, b, smoothstep((f - from) / frames, 0, 1)); return {leafX: .2 + .47 * Math.cos(r), leafZ: -.4 - .47 * Math.sin(r), leafRot: r}; });
const word = (kind, seconds, turn, strength, start = 6) => ({courtesy: [0, null, start, kind], courtesyT: [0, 0, start, 0, start + seconds * 60 + 6, seconds + .1], courtesyTurn: turn, courtesyStrength: [0, strength]});
const deeds = pack([
  {name: 'mill', every: 9, frames: 126, ...at60, ...before('mill', .9, .3), ...milling(4, 114), starts: [[4, 'mill']]},
  {name: 'mill on the left', every: 13, frames: 124, ...at60, ...before('mill', .68, -1.2, .35), ...milling(4, 114), starts: [[4, 'mill']]},
  {name: 'mill from afar', every: 17, frames: 104, ...at60, ...before('mill', 1.4, 2), ...milling(4, 114), starts: [[4, 'mill']]},
  {name: 'mill let go', every: 5, frames: 80, ...at60, ...merge(before('mill', 1, .3), {speed: [58, 0, 59, 1.4]}), ...milling(4, 114), starts: [[4, 'mill']]},
  {name: 'mill spoiled', every: 6, frames: 66, ...at60, ...before('mill', 1.1, .1), ...milling(4, 42), starts: [[4, 'mill']]},
  {name: 'oven', every: 11, frames: 99, ...at60, ...before('oven', .8, -.4, -.3), starts: [[4, 'oven']]},
  {name: 'grain', every: 9, frames: 99, ...at60, ...before('grain', .62, 1.1, .5), starts: [[4, 'grain'], [40, 'grain']]},
  {name: 'lamp', every: 11, frames: 77, ...at60, ...before('lamp', .7, 3, .1), starts: [[4, 'lamp']]},
  {name: 'water', every: 11, frames: 77, ...at60, ...before('water', .75, .8, -1.2), starts: [[4, 'water']]},
  {name: 'water in reach', every: 11, frames: 77, ...at60, ...before('water', .75, .8, -.1), starts: [[4, 'water']]},
  {name: 'mat', every: 11, frames: 66, ...at60, ...before('mat', .9, .8, .2), starts: [[4, 'mat']]},
  {name: 'called away', every: 5, frames: 40, ...at60, ...before('water', .75, .8, .1), busy: [0, 0, 28, 0, 29, 1], starts: [[4, 'water']]},
  {name: 'door', every: 5, frames: 50, ...at60, x: [0, .75], y: [0, .05], z: [0, .35], heading: [0, -.3], speed: [0, 0], ...swing(4, 0, 1.5, 44), starts: [[4, 'door']]},
  {name: 'door from inside', every: 7, frames: 49, ...at60, x: [0, -.3], y: [0, .05], z: [0, -1], heading: [0, 1.8], speed: [0, 0], ...swing(4, 1.5, 0, 44), starts: [[4, 'door']]},
  {name: 'excuse', every: 7, frames: 63, ...at60, ...trip(63, 1 / 60, [0, 1.6], [0, .4]), ...word(0, .9, [0, -1.1], 1)},
  {name: 'sorry', every: 9, frames: 81, ...at60, ...trip(81, 1 / 60, [0, 4.4, 40, 2], [0, .4]), ...word(1, 1.1, [0, .7, 81, 2.9], .9), bump: [0, 0, 6, .9, 40, 0]},
  {name: 'ask', every: 11, frames: 110, ...at60, speed: [0, 0], heading: [0, 2.3], ...word(2, 1.65, [0, .5], 1)},
  {name: 'thanks', every: 13, frames: 126, ...at60, speed: [0, 0], heading: [0, -2.3], ...word(3, 1.9, [0, -.4], 1)},
  {name: 'thanks with full hands', every: 15, frames: 90, ...at60, speed: [0, 0], loaded: [0, 1], held: [0, 0], ...word(3, 1.9, [0, 1.4], .8)},
]);

function play(script) {
  const {scene, clip, bones, made, fixture} = person(), actor = animatedActor(scene, [clip]), visual = actor.root.children[0];
  const offset = visual.position.y, traversal = createTraversalPose(actor.root);
  let boarding;
  actor.setGround(grounds[script.ground], () => boarding);
  const door = {home, leaf: {hx: .45}}, life = {physics: {doors: new Map([[7, door]]), at: () => home, clearLine: () => true}, job: null};
  const polite = createPolitePose(actor.root), domestic = new DomesticPose(actor.root, life);
  if (!polite.available || !domestic.diagnostics().available) throw new Error('The made-up person does not fit');
  const grip = gripLayer(actor.root), skip = createSkipPose(actor.root), last = made.map(() => ''), rows = [];
  for (let f = 0; f <= script.frames; f++) {
    const v = name => at(script.tracks[name], f), n = name => v(name) ?? 0, yes = name => n(name) > .5, dt = v('dt');
    const point = name => ({x: n(name + 'x'), y: n(name + 'y'), z: n(name + 'z'), weight: n(name + 'w'), hold: n(name + 'h'), bar: n(name + 'b'), post: n(name + 'p')});
    actor.root.position.set(n('x'), n('y'), n('z'));
    actor.root.rotation.y = -n('heading');
    skip.restore();
    polite.restore();
    traversal.restore();
    domestic.restore();
    life.job = v('mill') === undefined ? null : {kind: 'mill', house: 7, remaining: v('mill')};
    if (v('leafRot') !== undefined) Object.assign(door.leaf, {x: v('leafX'), z: v('leafZ'), rot: v('leafRot')});
    for (const [frame, kind] of script.starts ?? []) if (frame === f) { actor.root.updateMatrixWorld(true); domestic.start(kind + ':7'); }
    boarding = v('boardPhase') === undefined ? undefined : {phase: n('boardPhase'), settle: n('boardSettle'), backwards: yes('backwards'), steps: (yes('backwards') ? boardingPoints.toReversed() : boardingPoints).map(p => new THREE.Vector3(...p)), pose: {yaw: .12, roll: .03, pitch: -.02}};
    actor.update(yes('climbing') ? 0 : n('speed') * (1 - n('swim')) * (1 - n('air')), dt, yes('inviting'), yes('loaded'));
    const oars = v('oarLx') === undefined || v('reach') === undefined ? undefined : {left: [n('oarLx'), n('oarLy'), n('oarLz')], right: [n('oarRx'), n('oarRy'), n('oarRz')]};
    const fishing = v('reach') === undefined ? undefined : {reach: n('reach'), lift: n('lift'), ...oars ? {oars} : {}};
    const held = v('held') === undefined ? null : kinds[Math.floor(v('held'))];
    grip.update(held, dt, fishing, v('release'), v('radius'));
    const middle = grip.center().toArray();
    domestic.update(dt, n('speed'), yes('busy'));
    const lever = domestic.lever?.axis.toArray();
    traversal.apply(dt, {speed: n('speed'), loaded: yes('loaded'), oars, swim: n('swim'), stroke: n('stroke'), depth: n('depth'), air: n('air'), vy: n('vy'), land: n('land'), stumble: n('stumble'), bump: n('bump'),
      ...v('diveBlend') === undefined ? {} : {dive: {blend: n('diveBlend'), pitch: n('divePitch')}}, ...v('anchorW') === undefined ? {} : {anchor: {x: n('anchorX'), y: n('anchorY'), z: n('anchorZ'), weight: n('anchorW')}},
      clearance: v('clearance'), impactAge: v('impactAge'), impactPower: v('impactPower'),
      vault: v('vaultPhase') === undefined ? undefined : {phase: n('vaultPhase'), weight: n('vaultWeight'), side: n('vaultSide'), point: {x: n('vaultX'), y: n('vaultY'), z: n('vaultZ')}, hip: n('vaultHip'), offset: n('vaultOffset')},
      roof: v('roofBlend') === undefined ? undefined : {x: n('x'), y: n('roofY'), z: n('z'), heading: 0, dx: 0, dz: -1, rung: 0, blend: n('roofBlend'), lean: n('roofLean'), sway: n('roofSway'), handL: point('handL'), handR: point('handR'), footL: point('footL'), footR: point('footR')},
      seat: v('seatWeight') === undefined ? undefined : {weight: n('seatWeight'), surface: n('seatSurface'), inset: n('seatInset'), padded: yes('seatPadded')},
      pier: yes('pier'), climb: n('climb'), ledgeY: v('ledgeY'), ledgeZ: v('ledgeZ'), stone: n('stone')});
    const said = v('courtesy') === undefined ? null : {kind: ['excuse', 'sorry', 'ask', 'thanks'][v('courtesy')], t: n('courtesyT'), turn: n('courtesyTurn'), strength: n('courtesyStrength')};
    polite.apply(dt, said, yes('loaded'));
    const thrown = v('skipping') === undefined ? null : skip.apply(v('skipping'));
    if (f % script.every) continue;
    actor.root.updateMatrixWorld(true);
    const turns = [];
    made.forEach((o, i) => {
      if (!o.isBone) return;
      const q = o.quaternion.toArray(), big = q.reduce((a, b) => Math.abs(b) > Math.abs(a) + 1e-4 ? b : a), text = q.map(c => Math.round(c * Math.sign(big) * 1e4) + 0);
      if (text.join() !== last[i]) { last[i] = text.join(); turns.push(i, ...text); }
    });
    const place = name => made.find(o => o.name === 'mixamorig' + name).getWorldPosition(new THREE.Vector3()).toArray();
    const row = {f, turns, visual: visual.position.toArray().map(c => fixed(c, 5)), walk: [actor.walkTime, actor.diagnostics().walkWeight].map(c => fixed(c, 5)), grip: middle.map(c => fixed(c, 5))};
    if (lever) row.lever = lever.map(c => fixed(c, 5));
    if (thrown) row.stone = thrown.toArray().map(c => fixed(c, 5));
    if (rows.length % 6 === 0) row.places = ['LeftFoot', 'RightToeBase', 'RightHand', 'LeftHandMiddle1', 'Head'].flatMap(place).map(c => fixed(c, 5));
    rows.push(row);
  }
  return {offset, fixture, rows, bones};
}

const fixtures = new URL('ios/GTACore/Tests/GTACoreTests/Fixtures/', root);
const lines = o => JSON.stringify(o).replaceAll('{"name"', '\n{"name"').replaceAll('{"f"', '\n{"f"') + '\n';
let figure;
const played = list => list.map(script => {
  const {offset, fixture, rows} = play(script);
  figure ??= {...fixture, standingOffset: fixed(offset, 7)};
  return {...script, rows};
});
const moves = played(scripts);
keep(new URL('body.json', fixtures), lines({figure, scripts: moves}));
keep(new URL('body-deeds.json', fixtures), lines({tasks, scripts: played(deeds)}));
