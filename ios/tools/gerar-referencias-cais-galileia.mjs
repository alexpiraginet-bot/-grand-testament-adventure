// What the ORIGINAL modules answer at the four piers around the lake: what stands there, what stops a walker, the windlass, the
// people at work and the cargo boats. GalileeQuayTests repeats it.
//   node ios/tools/gerar-referencias-cais-galileia.mjs            writes galilee-quays.json
//   node ios/tools/gerar-referencias-cais-galileia.mjs --conferir fails if the committed file no longer matches src/
import {THREE, root} from './cenario/gancho.mjs';
import {readFileSync} from 'node:fs';
import {keep} from './cenario/conferir.mjs';
import {coreStations, homes, market, roads, terrain, towns} from './gerar-galileia.mjs';
import {recordedStreets} from './gerar-ruas.mjs';
import {accessTrails} from '../../src/galilee-access.ts';
import {VillagePhysics} from '../../src/village-physics.ts';
import {rng} from '../../src/world-layout.ts';
import {pierPlans} from '../../src/lake-voyage-ports.ts';
import {quayLayout, pointAt} from '../../src/lake-quay-layout.ts';

const {quayYards} = await import('../../src/lake-quay-yard.ts');
const boats = await import('../../src/regional-boat.ts'), access = await import('../../src/regional-pier-access.ts');
const {boatPose} = await import('../../src/harbor-fleet.ts');
const round = (v, d = 5) => Number(v.toFixed(d)) + 0, xz = p => [round(p.x), round(p.z)], xyz = p => [round(p.x), round(p.y), round(p.z)];
const json = path => JSON.parse(readFileSync(new URL(path, root), 'utf8'));
const lanes = [...roads, ...accessTrails(), ...towns.flatMap(t => t.streets)];
const village = recordedStreets(json('ios/Dados/ruas.json')), exterior = [...village.exterior, ...market.slice(coreStations).flatMap(s => s.colliders)];
const physics = new VillagePhysics(terrain, [...homes, ...towns.flatMap(t => t.homes)], exterior), blocked = (x, z) => physics.blocked(x, z);
const ports = pierPlans(terrain, blocked, .475 * .93), random = rng(4141), span = v => (random() - .5) * v;
const wave = (x, z, t) => .041 * Math.sin(x * .31 + t) + .029 * Math.cos(z * .23 - 1.3 * t);

const quays = ports.map(port => {
  const q = quayLayout(terrain, port, lanes, blocked);
  return {id: port.site.id, index: q.index, rot: round(q.rot), anchor: xz(q.anchor),
    pieces: q.pieces.map(p => [p.kind, ...[p.x, p.y, p.z, p.rot, p.w, p.d, p.h].map(v => round(v)), p.seed]),
    boxes: q.boxes.map(b => [...[b.x, b.z, b.hx, b.hz, b.rot, b.bottom, b.top].map(v => round(v, 4)), Number(b.walk)]),
    crew: q.crew.map(k => { const p = pointAt(q, k.x, k.z); return [k.role, round(p.x), round(k.y), round(p.z), round(k.height), k.palette, Number(k.activity === 'serve')]; })};
});

// ---- somebody walks into the yards, turns a windlass and looks at the people
const scene = new THREE.Group(), plain = new THREE.MeshStandardMaterial(), geometry = new THREE.BufferGeometry();
geometry.setAttribute('position', new THREE.Float32BufferAttribute([0, 0, 0], 3));
const mats = {wood: plain, wicker: plain, fabric: plain, rock: plain};
const models = new Map(json('src/data/portraits.json').map(spec => [spec.id, {spec, surfaces: [plain, plain], levels: Array(4).fill([geometry, geometry]), dressed: () => geometry}]));
const yards = quayYards(scene, mats, true, wave, terrain, ports, blocked, {lanes, residents: {portraits: {models}}});
const at = new THREE.Vector3();
const people = () => {
  scene.updateMatrixWorld(true);
  const list = [];
  scene.traverse(o => {
    if (!o.name.startsWith('Pátio')) return;
    for (const p of o.children) if (models.has(p.name) && p.visible && o.parent.visible) {
      const {bones} = p.children.find(o => o.isSkinnedMesh).skeleton;
      // The neck and one hand tell whether the whole body stands as the original does.
      const spots = [5, 14].flatMap(i => bones[i].getWorldPosition(at).toArray().map(v => round(v, 4)));
      list.push([p.name, ...p.getWorldPosition(at).toArray().map(v => round(v, 4)), ...spots]);
    }
  });
  return list;
};
let time = 3;
const scenes = ports.map((port, n) => {
  const q = quays[n], start = pointAt({x: port.site.x, z: port.site.z, rot: Math.atan2(port.forward.x, port.forward.z)}, 4.4 + n * .2, -1.62 + n * .07), id = 'ride:hoist-' + port.site.id;
  const player = {pos: {x: round(start.x), z: round(start.z)}, heading: round(Math.atan2(port.forward.x, -port.forward.z) + Math.PI + n * .17)};
  const steps = [], said = [];
  const look = () => {
    const g = yards.gesture(), s = yards.snapshot()[n], t = yards.targets(player.pos)[0];
    steps.push({time: round(time), lift: round(s.lift, 6), tilt: round(s.tilt, 6), target: t ? [t.id, t.label, ...[t.anchor.x, t.height, t.anchor.z].map(v => round(v))] : [], hands: g ? [...g.oars.left, ...g.oars.right].map(v => round(v)) : [], people: people()});
  };
  const run = (seconds, dt, every) => { for (let i = 1; i <= Math.round(seconds / dt); i++) { time += dt; yards.update(time, player.pos); if (i % every === 0) look(); } };
  const use = (busy = false) => said.push(yards.use(id, player, busy, false));
  run(.3, 1 / 30, 3);
  use(true); use(); run(.5, 1 / 30, 5); use(); run(3.5, 1 / 30, 21); use(); run(4, .05, 16);
  // He walks away while the load still goes up.
  use();
  const gate = {...player.pos};
  for (let i = 1; i <= 40; i++) { time += .05; player.pos.x = gate.x - port.forward.x * i * .35; player.pos.z = gate.z - port.forward.z * i * .35; yards.update(time, player.pos); if (i % 8 === 0) look(); }
  use();
  return {port: q.id, player: [...xz(start), player.heading], away: xz(player.pos), said, steps};
});
const probes = quays.flatMap((q, n) => {
  const {x, z} = ports[n].site;
  // Only the solid parts: the people have moved in the meantime.
  return Array.from({length: 110}, (_, i) => {
    const b = q.boxes[i % q.boxes.length], a = {x: round(b[0] + span(3)), y: round(terrain.heightAt(x, z) + random() * 4.4), z: round(b[1] + span(3))}, c = {x: round(x + span(50)), y: round(1.2 + random() * 3), z: round(z + span(50))};
    return [a.x, a.y, a.z, c.x, c.y, c.z, Number(yards.solid(a.x, a.y, a.z)), Number(yards.solid(a.x, a.y, a.z, .4)), round(yards.ray(a, c), 4)];
  });
});
const walls = quays.flatMap(q => Array.from({length: 110}, (_, i) => { const b = q.boxes[i * 5 % q.boxes.length], x = round(b[0] + span(4)), z = round(b[1] + span(4)); return [x, z, Number(yards.blocked(x, z))]; }));

// ---- the cargo boats
const cargo = ports.map(port => {
  const id = boats.regionalBoatId(port), plan = boats.regionalBoatPlan(port), pose = boatPose(plan, 7.3, id, wave), gate = boats.regionalGate(port), brace = boats.regionalBrace(port), opening = access.regionalPierOpening(port);
  yards.update(7.3, {x: port.berth.x, z: port.berth.z});
  let ropes = [];
  scene.traverse(o => {
    if (o.name !== 'Amarras da barca auxiliar' || o.parent.name !== 'Barca de carga · ' + port.site.label) return;
    const p = o.geometry.attributes.position.array, n = o.geometry.drawRange.count / 18;
    for (let i = 0; i < n; i++) ropes.push([0, 1].flatMap(end => [0, 1, 2].map(k => round([0, 1, 2].reduce((s, j) => s + p[(i * 6 + end * 3 + j) * 3 + k], 0) / 3, 4))));
  });
  return {id, plan: [plan.x, plan.z, plan.rot, plan.scale].map(v => round(v)), pose: [pose.x, pose.y, pose.z, pose.yaw, pose.pitch, pose.roll].map(v => round(v, 6)),
    gate: [...xz(gate), round(gate.heading)], brace: [...xyz(brace), round(brace.nx), round(brace.nz)], spot: xyz(access.regionalPierSpot(port)),
    opening: [...opening.a, ...opening.b].map(v => round(v)), steps: access.regionalPierSteps(port, pose).map(xyz), ropes,
    way: [0, .7, 1.9, 3.1, 5, 7.7, 10, 12.3, 14].map(t => { const p = boats.regionalPassage(port, t, .013); return [t, ...xz(p), round(p.heading), round(boats.regionalPush(t))]; }),
    near: Array.from({length: 24}, () => { const p = access.regionalPierSpot(port), x = round(p.x + span(2.4)), z = round(p.z + span(2.4)); return [x, z, Number(access.nearRegionalPier(port, {x, z}))]; })};
});
const data = {quays, scenes, probes, walls, cargo};
keep(new URL('ios/GTACore/Tests/GTACoreTests/Fixtures/galilee-quays.json', root), JSON.stringify(data).replaceAll('},{', '},\n{').replaceAll('],[', '],\n[') + '\n', 1e-3);
for (const [i, q] of quays.entries()) console.log(q.id, q.pieces.length, 'pieces', q.boxes.length, 'boxes', q.crew.map(k => k[0]).join(), scenes[i].said.join(' | '), 'most people', Math.max(...scenes[i].steps.map(s => s.people.length)));
console.log(probes.filter(p => p[6]).length, probes.filter(p => p[8] < 1).length, walls.filter(p => p[2]).length, 'touched;', cargo.map(c => c.ropes.length).join(), 'ropes');
