// Lets the ORIGINAL ride through Capernaum happen in Node: he walks to the flank of the donkey, mounts, rides around a corner,
// meets walls and somebody in the way, backs out, gets off, and comes back from the other side. Then how his body goes up and
// down. The Swift tests play the same inputs. What he does is chosen here and written down.
//   node ios/tools/gerar-referencias-montaria.mjs            writes the fixture
//   node ios/tools/gerar-referencias-montaria.mjs --conferir fails if the committed fixture no longer matches src/
import {root, THREE} from './cenario/gancho.mjs';
import {readFileSync} from 'node:fs';
import {keep} from './cenario/conferir.mjs';
import {recordedStreets, terrain} from './gerar-ruas.mjs';
import {AnimalCare, animalYards} from '../../src/animal-care.ts';
import {createFaunaPopulation} from '../../src/fauna-population.ts';
import {stepFauna} from '../../src/fauna-simulation.ts';
import {faunaObstacles, supportIncline} from '../../src/fauna-steering.ts';
import {Household} from '../../src/household.ts';
import {riderFrame} from '../../src/rider-pose.ts';
import {riderApproach, riderTransfer} from '../../src/rider-transfer.ts';
import {offerRideFirst, ridingPins} from '../../src/riding-map.ts';
import {RidingTrip} from '../../src/riding-trip.ts';
import {ridingWorld} from '../../src/riding-world.ts';
import {VillagePhysics} from '../../src/village-physics.ts';
import {rng} from '../../src/world-layout.ts';

const target = new URL('../GTACore/Tests/GTACoreTests/Fixtures/riding.json', import.meta.url);
const round = (v, digits = 5) => +(+v).toFixed(digits), list = (values, digits) => values.map(v => round(v, digits));
const town = recordedStreets(JSON.parse(readFileSync(new URL('ios/Dados/ruas.json', root), 'utf8')));
const START = terrain.meta.points.start, start = {x: START[0], z: START[1]}, margin = 60, dt = 1 / 60;
const phases = ['foot', 'approach', 'mount', 'ride', 'brake', 'stopping', 'return', 'dismount', 'leave'];

function ride() {
  const physics = new VillagePhysics(town.terrain, town.homes, town.exterior), blocked = faunaObstacles(town.obstacles, () => false);
  let people = [];
  const isPerson = (x, z, r) => people.some(p => (x - p[0]) ** 2 + (z - p[1]) ** 2 < (r + p[2]) ** 2);
  const population = createFaunaPopulation({courtyards: animalYards(START), occupied: isPerson,
    terrain: {size: terrain.extent, meta: terrain.meta, inside: terrain.inside.bind(terrain), heightAt: (x, z) => physics.ground(x, z)},
    routes: town.routes, buildings: town.homes.map(h => h.plan), blocked, playableMargin: margin, species: ['chicken', 'donkey'],
    bodies: {chicken: {radius: .28, halfHeight: .23}, donkey: {radius: .91, halfHeight: .70}}, maxAgents: 24});
  const life = new Household(physics), kept = new Map();
  life.bind('teste', {getItem: k => kept.get(k) ?? null, setItem: (k, v) => kept.set(k, v)});
  life.bag.grain = life.bag.water = 2;
  let agents = [], shown = [], visible = [], frame = 0, said = '', velocity = {x: 0, z: 0};
  const met = new Set(), care = new AnimalCare(life, () => visible), player = {pos: {...start}, heading: 0};
  const trip = new RidingTrip({world: ridingWorld({physics, margin, obstacles: town.obstacles, blocked: () => false, shore: () => false, occupied: isPerson, animals: () => agents}),
    nearby: p => care.riders(p), ready: a => met.has(a) && visible.includes(a), hold: (a, on) => care.riding(a, on), tell: (text, time) => life.say(text, time),
    incline: a => supportIncline(a, population.habitatTerrain)});
  const inputs = [], samples = [], notes = [];

  function step(input) {
    let x = 0, z = 0;
    if (input.go) {
      const d = Math.hypot(input.go[0] - player.pos.x, input.go[1] - player.pos.z);
      x = (input.go[0] - player.pos.x) / d; z = (input.go[1] - player.pos.z) / d;
    } else if (input.push) [x, z] = input.push;
    const before = {...player.pos};
    if (trip.active) trip.advance(dt, player, {x, z, run: !!input.run, brake: !!input.brake, allowReverse: !input.ahead});
    else if (x || z) {
      player.pos = physics.moveBody(player.pos, x * 2.5 * dt, z * 2.5 * dt, physics.heightAt(player.pos.x, player.pos.z), true);
      player.heading = Math.atan2(x, -z);
    }
    velocity = {x: (player.pos.x - before.x) / dt, z: (player.pos.z - before.z) / dt};
    const y = trip.active ? trip.y : physics.heightAt(player.pos.x, player.pos.z);
    life.tick(dt, player.pos);
    const view = population.update(player.pos);
    if (view.agents !== agents) {
      agents = view.agents;
      shown = [...shown.filter(a => agents.includes(a)), ...agents.filter(a => !shown.includes(a))];
    }
    care.tick(dt, player.pos);
    const discs = trip.bodies();
    stepFauna(agents, population.habitatTerrain, blocked, player.pos, dt, {activeRadius: 45, ridden: trip.animal?.id,
      hero: trip.active ? undefined : {...player.pos, y, vx: velocity.x, vz: velocity.z},
      occupied: (x, z, r) => isPerson(x, z, r) || discs.some(p => (x - p.x) ** 2 + (z - p.z) ** 2 < (r + p.radius) ** 2)});
    for (const a of shown) if (a.kind === 'donkey' && Math.hypot(a.x - player.pos.x, a.z - player.pos.z) < 23) met.add(a);
    visible = shown.filter(a => Math.hypot(a.x - player.pos.x, a.z - player.pos.z) <= 90);
    const tilt = trip.frameCamera(dt), a = trip.animal, drive = trip.diagnostics();
    frame++;
    if (life.notice !== said) notes.push([frame, said = life.notice]);
    if (frame % (a && !trip.seated ? 6 : 20) === 0) samples.push([phases.indexOf(drive.phase), ...list([trip.mount, player.pos.x, y, player.pos.z, player.heading, tilt, trip.cameraLift]),
      ...a ? [...list([a.x, a.y, a.z, a.heading, a.speed, a.incline?.pitch ?? 0, a.incline?.roll ?? 0]), (drive.blocked ? 1 : 0) + (drive.canStop ? 2 : 0) + (drive.reverse ? 4 : 0),
        discs.length, ...list(discs.flatMap(d => [d.x, d.z, d.radius]).slice(-6))] : []]);
  }
  function run(input, until, limit) {
    if (input.people) people = input.people;
    let n = 0;
    while (n < limit * 60 && !until()) { step(input); n++; }
    inputs.push({...input, frames: n});
    return n;
  }
  const wait = (seconds, until = () => false, more = {}) => run(more, until, seconds);
  const go = (x, z, more = {}, near = .5, limit = 14) => run({go: list([x, z]), ...more}, () => Math.hypot(round(x) - player.pos.x, round(z) - player.pos.z) < near, limit);
  const push = (angle, power, seconds, more = {}, until = () => false) => run({push: list([Math.sin(angle) * power, -Math.cos(angle) * power]), ...more}, until, seconds);
  function use(kind) {
    const y = trip.active ? trip.y : physics.heightAt(player.pos.x, player.pos.z), all = trip.active ? trip.controls(player.pos, y) : [...care.targets(player.pos), ...trip.offers(player.pos, y)];
    offerRideFirst(all);
    const chosen = all.find(t => t.id.includes(kind));
    if (!chosen) throw Error(kind + ' is not offered: ' + all.map(t => t.id) + ' at ' + JSON.stringify(player.pos) + ' ' + trip.phase);
    inputs.push({use: chosen.id, ok: trip.use(chosen.id, player, y), offers: all.map(t => [t.id, t.label, ...list([t.anchor.x, t.anchor.z, t.height])])});
    if (life.notice !== said) notes.push([frame, said = life.notice]);
  }
  const pins = () => inputs.push({pins: ridingPins(trip, visible, player.pos, false).map(p => [...list([p.x, p.z]), p.label, p.note])});
  /** At the side of an animal, or before it, in its own frame. */
  const beside = (a, x, z) => [a.x + Math.cos(a.heading) * x - Math.sin(a.heading) * z, a.z + Math.sin(a.heading) * x + Math.cos(a.heading) * z];
  const seated = () => trip.seated, onFoot = () => !trip.active, stopped = () => trip.diagnostics().canStop;

  pins(); wait(1); pins();
  const donkey = agents.filter(a => a.kind === 'donkey').sort((a, b) => Math.hypot(a.x - start.x, a.z - start.z) - Math.hypot(b.x - start.x, b.z - start.z))[0];
  // To its flank. Once he thinks better of it on the way up, then he mounts.
  go(-10.6, 41); go(...beside(donkey, 1.45, .1), {}, .25);
  use('mount:ride'); wait(1.1); use('mount:cancel'); wait(4, onFoot); wait(.8);
  use('mount:ride'); wait(6, seated); wait(.5); pins();
  // West through the yard, around the corner and up the street at a trot, past what stands in the middle of it.
  go(-17.5, 46.2); go(-21, 43.5, {run: true}); push(0, 1, 5, {run: true}); go(-24.1, 38.4, {run: true}, .5, 7); go(-24.1, 33.4, {run: true}); go(-22.2, 30.5, {run: true}); go(-21.6, 27, {run: true}, .8);
  run({go: list([-21.6, 18]), run: true, brake: true}, stopped, 4); wait(.4);
  // Somebody stands in the middle of the street. He pulls back and waits until the way is free.
  const nose = donkey.heading;
  push(nose, 1, 4, {people: [list([...beside(donkey, 0, -3.4), .35])]}); wait(.4); push(nose + Math.PI, .9, 2.2); wait(.6, stopped); go(-21.6, 19, {people: [], run: true}, .7);
  // Along a wall, straight into it, and a turn on the spot.
  go(-13.5, 17.6, {run: true}); push(0, 1, 3.5, {run: true}); push(-.6, .8, 2.5); push(2.4, 1, 3, {ahead: true}); push(1.5, .7, 3); go(-20.5, 17, {run: true}, .7, 12);
  // No side to get off while people stand on both, then one of them comes too near to where he would land.
  wait(1.5, stopped); const crowd = [1, -1].flatMap(s => [-.5, .1, .7].map(z => list([...beside(donkey, s * 1.35, z), .4])));
  wait(.1, undefined, {people: crowd}); use('mount:down'); wait(.6); wait(2.4, undefined, {people: []});
  use('mount:down'); wait(.7); run({people: [list([trip.spot.position.x, trip.spot.position.z, .3])]}, seated, 5); wait(3, undefined, {people: []});
  use('mount:down'); wait(6, onFoot); wait(1.5); pins();
  // Around it to the other side. By the wall there he is refused, so he goes back.
  const flank = () => Math.sign((player.pos.x - donkey.x) * Math.cos(donkey.heading) + (player.pos.z - donkey.z) * Math.sin(donkey.heading));
  function around() {
    const side = flank();
    go(...beside(donkey, side * 1.7, 2.1), {}, .3, 5); go(...beside(donkey, 0, 2.5), {}, .3, 5); go(...beside(donkey, -side * 1.5, 1), {}, .2, 5); go(...beside(donkey, -side * 1.4, .5), {}, .2, 3);
  }
  around(); pins(); use('mount:ride'); wait(.5); around(); use('mount:ride'); wait(7, seated);
  // Whatever a nervous thumb does.
  const random = rng(4107);
  for (let i = 0, a = donkey.heading; i < 44; i++) {
    a += (random() - .5) * (i % 5 === 4 ? 6 : 2.2);
    push(a, i % 7 === 6 ? 0 : .3 + .7 * random(), .3 + .9 * random(), {...i % 3 ? {run: true} : {}, ...i % 4 === 1 ? {ahead: true} : {}, ...i % 11 === 10 ? {brake: true} : {}});
  }
  // Once he changes his mind, then down, and up again from the other side for a last short ride.
  wait(.3); push(donkey.heading, 1, 1.2); use('mount:down'); wait(.05); use('mount:stay'); for (const [x, z] of [[-9.4, 12.9], [-11.7, 10.7], [-13.4, 12.6], [-14, 17], [-18, 17.4]]) go(x, z, {run: true}, .7, 7); wait(3, stopped); use('mount:down'); wait(6, onFoot); wait(1); pins();
  around(); use('mount:ride'); wait(7, seated); push(donkey.heading, 1, 2); wait(2, stopped); use('mount:down'); wait(6, onFoot); wait(.5);
  return {inputs, samples, notes};
}

/** The body of the rider from the street to the saddle: both sides, three sizes, level ground and a bank. */
function transfer() {
  const v = (x, y, z) => new THREE.Vector3(x, y, z), pad = {seat: v(.089, 1.012, .083), leftHand: v(-.016, 1.121, -.362), rightHand: v(.194, 1.121, -.362),
    leftKnee: v(-.219, .938, -.062), rightKnee: v(.397, .938, -.062)};
  const row = (f, digits = 5) => list([...['pelvis', 'leftHand', 'rightHand', 'leftKnee', 'rightKnee', 'leftFoot', 'rightFoot'].flatMap(k => f[k].toArray()),
    f.lean, f.roll, f.yaw, f.gripL, f.gripR, f.heelL, f.heelR, f.palmL ?? 0, f.palmR ?? 0, f.blend ?? 1], digits);
  const out = [];
  for (const [scale, side, bank] of [[1, 1, 0], [.87, -1, 0], [1.15, 1, -.14], [1.02, -1, .16]]) {
    const anchor = new THREE.Group();
    anchor.position.set(3, 1.2, -4); anchor.rotation.set(.05, -.7, side * bank, 'YXZ'); anchor.scale.setScalar(scale); anchor.updateMatrixWorld(true);
    const at = anchor.localToWorld(v(side * 1.11 / scale + .02, 0, .1)); at.y += bank;
    const place = [at.x, at.y, at.z], {origin, side: s, scale: size} = riderApproach(anchor, at), frames = [];
    for (let i = 1; i < 32; i++) frames.push([round(i / 32), ...row(riderTransfer(i / 32, s, origin, pad, size))]);
    out.push({scale, side, bank, at: list(place), origin: list(origin.toArray()), seated: row(riderFrame(pad, scale)), frames});
  }
  return {pad: Object.fromEntries(Object.entries(pad).map(([k, p]) => [k, p.toArray()])), rides: out};
}

keep(target, JSON.stringify({ride: ride(), transfer: transfer()}) + '\n');
