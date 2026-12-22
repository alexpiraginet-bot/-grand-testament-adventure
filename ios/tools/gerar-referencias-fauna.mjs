// Lets the ORIGINAL animals of Capernaum live in Node: the herd around the hero, his visit to the two yards with grain, water,
// the rope, the hand on the neck and the whistle, the camera of that visit and what is heard. The Swift tests play the same
// inputs. The skeletons here are invented for the test; nothing is read from the private meshes.
//   node ios/tools/gerar-referencias-fauna.mjs            writes the fixture
//   node ios/tools/gerar-referencias-fauna.mjs --conferir fails if the committed fixture no longer matches src/
import {root, THREE} from './cenario/gancho.mjs';
import {readFileSync} from 'node:fs';
import {keep} from './cenario/conferir.mjs';
import {recordedStreets, terrain} from './gerar-ruas.mjs';
import {animalClear, AnimalSpace} from '../../src/animal-space.ts';
import {AnimalCare, animalYards} from '../../src/animal-care.ts';
import {DonkeyBond} from '../../src/donkey-bond.ts';
import {donkeyGait} from '../../src/donkey-gait.ts';
import {careRig, presentFood} from '../../src/fauna-gestures.ts';
import {createFaunaPopulation} from '../../src/fauna-population.ts';
import {stepFauna} from '../../src/fauna-simulation.ts';
import {faunaObstacles} from '../../src/fauna-steering.ts';
import {Household} from '../../src/household.ts';
import {patCamera} from '../../src/pat-camera.ts';
import {TownAudio} from '../../src/town-audio.ts';
import {Traversal} from '../../src/traversal.ts';
import {VillagePhysics} from '../../src/village-physics.ts';
import {rng} from '../../src/world-layout.ts';
import {yardSamples} from '../../src/yard-sound.ts';

const target = new URL('../GTACore/Tests/GTACoreTests/Fixtures/fauna.json', import.meta.url);
const round = (v, digits = 5) => +(+v).toFixed(digits), list = (values, digits) => values.map(v => round(v, digits));
const town = recordedStreets(JSON.parse(readFileSync(new URL('ios/Dados/ruas.json', root), 'utf8')));
const START = terrain.meta.points.start, start = {x: START[0], z: START[1]}, margin = 60;
/** Two trunks beside the yards, besides those of the recorded street. */
const trees = [[start.x - 9.4, start.z + 6.5, .22], [start.x + 3.6, start.z + 12.5, .3]].map(t => list(t));
const treeBlocked = (x, z, extra) => trees.some(t => Math.hypot(x - t[0], z - t[1]) < t[2] + extra);
const bodies = {chicken: {radius: .28, halfHeight: .23}, donkey: {radius: .91, halfHeight: .70}};
const newPhysics = () => new VillagePhysics(town.terrain, town.homes, town.exterior);

function herd(physics) {
  const blocked = faunaObstacles(town.obstacles, treeBlocked);
  const population = createFaunaPopulation({courtyards: animalYards(START), occupied: () => false,
    terrain: {size: terrain.extent, meta: terrain.meta, inside: terrain.inside.bind(terrain), heightAt: (x, z) => physics.ground(x, z)},
    routes: town.routes, buildings: town.homes.map(h => h.plan), blocked, playableMargin: margin, species: ['chicken', 'donkey'], bodies, maxAgents: 24});
  return {population, blocked};
}

/** Who lives around a few places, in the order in which he comes there. */
function places() {
  const {population} = herd(newPhysics()), out = [];
  const stops = [start, {x: start.x + 60, z: start.z - 90}, {x: start.x - 140, z: start.z - 40}, {x: start.x - 260, z: start.z + 30}, start];
  for (const stop of stops) {
    let view;
    for (let i = 0; i < 6; i++) view = population.update(stop);
    out.push({at: list([stop.x, stop.z]), animals: view.agents.map(a => [a.id, ['chicken', 'donkey'].indexOf(a.kind), ...list([a.x, a.y, a.z, a.heading, a.scale, a.seed, a.time])])});
  }
  return out;
}

/** He looks after the animals of the yards. What he does is chosen here and written down as inputs. */
function visit() {
  const physics = newPhysics(), {population, blocked} = herd(physics), dt = 1 / 60;
  const life = new Household(physics), kept = new Map();
  life.bind('teste', {getItem: k => kept.get(k) ?? null, setItem: (k, v) => kept.set(k, v)});
  life.bag.grain = 3; life.bag.water = 3;
  let agents = [], shown = [], visible = [];
  const met = new Set(), care = new AnimalCare(life, () => visible), cues = [];
  const space = new AnimalSpace((x, z, r) => physics.blocked(x, z, r) || treeBlocked(x, z, r));
  const bond = new DonkeyBond({care, ready: a => met.has(a) && visible.includes(a), tell: (text, seconds) => life.say(text, seconds), cue: k => cues.push(k),
    clear(a, p, q) {
      const n = Math.max(1, Math.ceil(Math.hypot(q.x - p.x, q.z - p.z) / .085));
      let last = physics.heightAt(p.x, p.z);
      for (let i = 0; i <= n; i++) {
        const x = p.x + (q.x - p.x) * i / n, z = p.z + (q.z - p.z) * i / n, y = physics.heightAt(x, z);
        if (y < .25 || Math.abs(y - last) > .032 || Math.abs(y - a.y) > .42 || terrain.slopeAt(x, z) > .26 || !terrain.inside(x, z, margin)
          || physics.blocked(x, z) || treeBlocked(x, z, .3) || physics.at(x, z)) return false;
        last = y;
      }
      return agents.every(b => b === a || (b.x - a.x) ** 2 + (b.z - a.z) ** 2 >= 20 || animalClear(b, p, q));
    }});
  const player = {pos: {...start}, heading: 0}, m = new Traversal();
  m.reset(player.pos, physics.heightAt(start.x, start.z));
  const world = {support: (x, z) => physics.heightAt(x, z), ceiling: () => Infinity, move(p, dx, dz, y, standing) {
    const speed = Math.hypot(m.vx, m.vz), slide = bond.active ? undefined : space.pass(p, dx, dz, y, standing, m.vy, speed);
    return physics.moveBody(p, slide?.x ?? dx, slide?.z ?? dz, y, standing, (x, z) => space.blocks(x, z, p, y, standing, m.vy, speed));
  }};
  const v = q => new THREE.Vector3(q.x, q.y, q.z);
  const camera = patCamera((a, b, r) => physics.ray(a, b, r), (x, z) => Math.max(physics.heightAt(x, z), 0) + .4, (x, z) => !!physics.at(x, z), treeBlocked);
  const eye = new THREE.Vector3(), aim = new THREE.Vector3(), random = rng(551);
  // The animals of the soundscape alone, with a tape that only takes notes.
  const noises = [], tape = {time: 0, counters: {surface: 'dirt', animals: 0}, heard: new Map(), random, play(kind, gain, {rate = 1, after = 0, pan = 0, ambient = false}) {
    noises.push([frame, kind, ...list([gain, rate, after, pan]), ambient ? 1 : 0]); return true;
  }};
  const inputs = [], samples = [], notes = [];
  let frame = 0, said = '';

  function step(input) {
    const manual = !!input.go, d = manual ? Math.hypot(input.go[0] - player.pos.x, input.go[1] - player.pos.z) : 1;
    bond.prepare(dt, m.standing, manual);
    const last = player.heading;
    if (bond.active) m.update(dt, player, bond.advance(player, dt), world);
    else {
      const jump = !!input.jump && frame % 90 === 0;
      m.update(dt, player, {x: manual ? (input.go[0] - player.pos.x) / d : 0, z: manual ? (input.go[1] - player.pos.z) / d : 0, run: !!input.run, jump, walkSpeed: care.walkSpeed ?? undefined}, world);
      bond.releaseTurn(player, last, dt);
    }
    if (bond.waiting && Math.hypot(m.vx, m.vz) < .08 && m.standing) bond.look(player, dt);
    life.tick(dt, player.pos);
    const head = v({...player.pos, y: m.y + 1.55}), touch = bond.touch, friend = bond.active ? bond.reserved : bond.waiting;
    eye.set(head.x - Math.sin(.6) * 4.2, head.y + .9, head.z + Math.cos(.6) * 4.2); aim.copy(head);
    const palm = touch && new THREE.Vector3(.11 * touch.side, 1.02, -.42).multiplyScalar(touch.animal.scale).applyAxisAngle(new THREE.Vector3(0, 1, 0), -touch.animal.heading).add(v(touch.animal));
    camera.update(head, eye, aim, dt, 1.6, friend, bond.cameraSide, bond.seconds, 52, palm);
    const view = population.update(player.pos);
    if (view.agents !== agents) {
      agents = view.agents;
      shown = [...shown.filter(a => agents.includes(a)), ...agents.filter(a => !shown.includes(a))];
    }
    care.tick(dt, player.pos);
    stepFauna(agents, population.habitatTerrain, blocked, player.pos, dt, {activeRadius: 45,
      hero: {...player.pos, y: m.y, vx: m.vx, vz: m.vz, id: bond.reserved?.id, clearFor: bond.calling ?? bond.waiting ?? undefined}, occupied: () => false});
    for (const a of shown) if (a.kind === 'donkey' && Math.hypot(a.x - player.pos.x, a.z - player.pos.z) < 23) met.add(a);
    visible = shown.filter(a => Math.hypot(a.x - player.pos.x, a.z - player.pos.z) <= 90);
    space.sync(visible);
    tape.time += dt;
    TownAudio.prototype.animals.call(tape, dt, {...player.pos, yaw: .6, heading: player.heading, speed: Math.hypot(m.vx, m.vz), animals: visible});
    frame++;
    if (life.notice !== said) notes.push([frame, said = life.notice]);
    if (frame % 60 === 0) {
      const near = agents.map((a, i) => [i, Math.hypot(a.x - player.pos.x, a.z - player.pos.z), a]).filter(e => e[1] < 30).sort((a, b) => a[1] - b[1]).slice(0, 5);
      samples.push({hero: list([player.pos.x, m.y, player.pos.z, player.heading, bond.seconds]), camera: list([...eye, ...aim]),
        animals: near.map(([i, , a]) => list([i, a.x, a.y, a.z, a.heading, a.speed, a.moving ? 1 : 0, a.incline?.pitch ?? 0, a.incline?.roll ?? 0]))});
    }
  }
  const offers = () => bond.options(care.targets(player.pos), player.pos, m.y, true);
  function run(input, until, limit = 15) {
    let n = 0;
    while (n < limit * 60 && !until()) { step(input); n++; }
    inputs.push({...input, frames: n});
  }
  const wait = (seconds, until = () => false) => run({}, until, seconds);
  const go = (p, more = {}, near = .25, limit) => {
    const at = list([p.x, p.z]);
    run({go: at, ...more}, () => Math.hypot(at[0] - player.pos.x, at[1] - player.pos.z) < near, limit);
  };
  function use(kind) {
    const all = offers(), chosen = all.find(t => t.id.includes(kind));
    if (!chosen) throw Error(kind + ' is not offered: ' + all.map(t => t.id) + ' at ' + JSON.stringify(player.pos));
    const ok = chosen.id.startsWith('bond:') ? bond.use(chosen.id, player.pos) : care.use(chosen.id, player.pos);
    inputs.push({use: chosen.id, ok, offers: all.map(t => [t.id, t.label, ...list([t.anchor.x, t.anchor.z, t.height])]), bag: [life.bag.grain, life.bag.water]});
  }
  /** Before the animal, or at its side, in its own frame. */
  const beside = (a, x, z) => ({x: a.x + Math.cos(a.heading) * x - Math.sin(a.heading) * z, z: a.z + Math.sin(a.heading) * x + Math.cos(a.heading) * z});
  const nearest = kind => agents.filter(a => a.kind === kind).sort((a, b) => Math.hypot(a.x - player.pos.x, a.z - player.pos.z) - Math.hypot(b.x - player.pos.x, b.z - player.pos.z))[0];

  wait(2);
  // Through the hens at a run, back over them with leaps, and then quietly to one of them.
  const flock = {x: start.x - 3.2, z: start.z + 6.8};
  go({x: flock.x - 2.5, z: flock.z + 1.5}, {run: true}); go({x: flock.x + 2.6, z: flock.z - 1.4}, {jump: true});
  wait(3);
  const hen = nearest('chicken'), toHen = () => go(beside(hen, .2, -1), {}, .3, 4);
  toHen(); toHen(); use('grain'); wait(4); use('lead'); go({x: start.x, z: start.z + 3}); wait(1.5); use('release'); wait(2);
  // Water, a calm word and a walk around the corner with the donkey.
  const donkey = nearest('donkey');
  go(beside(donkey, 1.5, -.9), {}, .3); use('calm'); wait(2.6); use('water'); wait(5); use('lead');
  go({x: start.x, z: start.z + 7}); go({x: start.x - 4.5, z: start.z + 3}); wait(3); use('release'); wait(1.4);
  // Straight against its flank, along it, and the hand on its neck: once broken off and once whole.
  go(donkey, {}, .3, 3); go(beside(donkey, 1.5, -.2), {}, .2);
  use('bond:pat'); wait(9, () => bond.seconds > 1.2); use('bond:stop'); wait(1.5);
  use('bond:pat'); wait(14, () => !bond.active); wait(1.2);
  // From afar he whistles for it.
  go({x: start.x + .5, z: start.z + 2}); go({x: start.x + 1, z: start.z - 5}); wait(.8);
  use('bond:call'); wait(12);
  return {inputs, samples, notes, noises, cues, bag: [life.bag.grain, life.bag.water]};
}

/** An invented skeleton with the names and the measures that the solvers ask for. Rows: name, parent, place, axis, angle. */
const skeletons = {
  donkey: [['Armature', '', [0, 0, 0], [1, 0, 0], .2], ['tripoRoot', 'Armature', [0, .0837, 0], [1, .2, 0], .4], ['spine', 'tripoRoot', [.09, .9, -.1], [0, 1, .3], .3],
    ['tripoHead_0', 'spine', [.09, .95, -.42], [1, 0, .1], -.6], ['tripoHead_1', 'tripoHead_0', [.09, 1.2, -.66], [1, .1, 0], .7], ['tripoHead_2', 'tripoHead_1', [.09, 1.05, -.88], [0, .3, 1], .2],
    ['tripoSpine_2', 'spine', [-.05, .73, -.24], [1, 0, 0], .1], ['bone_8', 'tripoSpine_2', [-.05, .385, -.3], [1, 0, 0], -.2], ['bone_9', 'bone_8', [-.0467, .1344, -.2649], [0, 1, 0], .3],
    ['tripo0_Right_Limb_0', 'spine', [.2, .72, -.25], [1, .1, 0], .2], ['tripo0_Right_Limb_1', 'tripo0_Right_Limb_0', [.2, .375, -.31], [1, 0, .2], .1], ['tripo0_Right_Limb_2', 'tripo0_Right_Limb_1', [.1994, .127, -.2896], [1, 0, 0], 0],
    ['tripo0_Left_Limb_0', 'tripoRoot', [0, .85, .38], [1, 1, 0], .2], ['tripo0_Left_Limb_1', 'tripo0_Left_Limb_0', [-.03, .74, .44], [1, 0, 0], .4], ['tripo0_Left_Limb_2', 'tripo0_Left_Limb_1', [-.03, .395, .5], [0, 0, 1], .1], ['tripo0_Left_Limb_3', 'tripo0_Left_Limb_2', [-.0221, .1469, .4779], [1, 0, 1], .3],
    ['tripo1_Right_Limb_0', 'tripoRoot', [.2, .85, .36], [0, 1, 0], .5], ['tripo1_Right_Limb_1', 'tripo1_Right_Limb_0', [.22, .73, .42], [1, 0, 0], .2], ['tripo1_Right_Limb_2', 'tripo1_Right_Limb_1', [.23, .38, .48], [1, .5, 0], -.3], ['tripo1_Right_Limb_3', 'tripo1_Right_Limb_2', [.2302, .1313, .4533], [0, 1, 0], .1]],
  chicken: [['Armature', '', [0, 0, 0], [0, 1, 0], .1], ['tripoRoot', 'Armature', [0, .11, .01], [1, 0, 0], .3], ['bone_1', 'tripoRoot', [-.05, .16, 0], [1, 0, .1], .2], ['bone_6', 'tripoRoot', [.05, .16, 0], [1, 0, -.1], .2],
    ['bone_3', 'tripoRoot', [0, .25, -.06], [1, 0, 0], -.3], ['bone_4', 'bone_3', [0, .31, -.1], [1, .1, 0], -.2], ['tripoHead_0', 'bone_4', [0, .37, -.13], [1, 0, .1], .4],
    ['bone_13', 'tripoRoot', [-.08, .24, .02], [0, 0, 1], .4], ['bone_14', 'tripoRoot', [.08, .24, .02], [0, 0, 1], -.4], ['bone_19', 'tripoRoot', [0, .27, .13], [1, 0, 0], .5]]};
const swift = name => name.replace(/^tripo/, 'tripo::');

function skeleton(kind) {
  const scene = new THREE.Group(), nodes = {}, random = rng(kind.length * 31);
  for (const [name, parent, at, axis, angle] of skeletons[kind]) {
    const node = nodes[name] = parent ? new THREE.Bone() : new THREE.Group();
    node.name = name;
    if (parent) nodes[parent].add(node); else { scene.add(node); node.scale.setScalar(.5); }
    node.parent.updateWorldMatrix(true, false);
    node.position.copy(node.parent.worldToLocal(new THREE.Vector3(...at)));
    node.quaternion.setFromAxisAngle(new THREE.Vector3(...axis).normalize(), angle);
    for (const key of ['position', 'quaternion']) node[key].fromArray(list(node[key].toArray(), 6));
    node.quaternion.normalize();
  }
  const bones = Object.values(nodes);
  const clip = (name, duration, sway, chosen) => new THREE.AnimationClip(name, duration, chosen.flatMap((node, i) => {
    const times = [0, .25, .6, 1].map(u => u * duration), turns = times.flatMap((_, k) => {
      const q = node.quaternion.clone().multiply(new THREE.Quaternion().setFromAxisAngle(new THREE.Vector3(random() - .5, random() - .5, random() - .5).normalize(), k % 3 * sway * random()));
      return list(q.toArray(), 6);
    });
    const tracks = [new THREE.QuaternionKeyframeTrack(node.name + '.quaternion', times, turns)];
    if (i === 0) tracks.push(new THREE.VectorKeyframeTrack(node.name + '.position', times, times.flatMap((_, k) => list(node.position.toArray().map(p => p + (k % 3) * .004), 6))));
    return tracks;
  }));
  const walk = clip('walk', 1.2, .5, bones.slice(1)), idle = clip('idle', 2.4, .05, bones.slice(1)), place = new THREE.Group();
  place.add(scene);
  const data = {names: bones.map(b => swift(b.name)), parents: bones.map(b => bones.indexOf(b.parent)),
    rest: bones.map(b => [...b.position.toArray(), ...b.quaternion.toArray(), b.scale.x]),
    clips: [walk, idle].map(c => ({duration: c.duration, tracks: c.tracks.map(t => {
      const [name, what] = t.name.split('.'), n = t.getValueSize();
      return {bone: bones.findIndex(b => b.name === name), turns: what === 'quaternion', times: list([...t.times], 6), values: Array.from(t.times, (_, k) => list([...t.values.slice(k * n, k * n + n)], 6))};
    })}))};
  return {place, scene, bones, walk, idle, data};
}

/** The origin and one more point of every bone, in the metres of the animal. */
function stand({place, bones}) {
  place.updateMatrixWorld(true);
  const inverse = place.matrixWorld.clone().invert();
  return bones.flatMap(b => [[0, 0, 0], [.1, .2, .05]].flatMap(p => list(new THREE.Vector3(...p).applyMatrix4(b.matrixWorld).applyMatrix4(inverse).toArray())));
}

function gestures(kind) {
  const rig = skeleton(kind), {place, scene, walk, idle} = rig, mixer = new THREE.AnimationMixer(scene), frames = [], dt = 1 / 30;
  const move = mixer.clipAction(walk), rest = mixer.clipAction(idle);
  move.play(); rest.play(); move.setEffectiveWeight(0); rest.setEffectiveWeight(1); mixer.update(0);
  const a = {id: 'teste:' + kind, kind, x: 3, y: 1, z: -2, heading: .7, scale: 1.1, seed: 9133, time: 4, moving: false, speed: 0, ...bodies[kind]};
  place.position.set(a.x, a.y, a.z); place.scale.setScalar(a.scale);
  place.rotation.set(.05, -a.heading, -.04, 'YXZ'); a.incline = {pitch: .05, roll: -.04};
  const gesture = careRig(place, scene, a), food = presentFood(place, a), shown = place.children.at(-1), response = kind === 'donkey' ? 'water' : 'grain';
  for (let i = 0; i < 210; i++) {
    const t = i * dt, weight = i < 40 ? THREE.MathUtils.smoothstep(t, .2, .9) : 0;
    a.time += dt;
    a.care = i < 60 ? undefined : {response: i < 170 ? response : 'calm', duration: 3.55, elapsed: i < 170 ? (i - 60) * dt : (i - 170) * dt, attentive: true, offeredFrom: i < 170 ? {x: 2.2, z: -3.4} : null};
    a.moving = i < 40;
    gesture.restore();
    move.setEffectiveWeight(weight); rest.setEffectiveWeight(1 - weight); mixer.update(dt);
    gesture.apply(a, {x: 4.5, z: -3.1}, dt); food.update(a);
    if (i % 14 === 13) {
      const things = [];
      place.updateMatrixWorld(true);
      if (shown.visible) shown.traverse(o => {
        const base = o.matrixWorld;
        if (o.isInstancedMesh) for (let k = 0; k < o.count; k += 5) { const g = new THREE.Matrix4(); o.getMatrixAt(k, g); things.push(...list(new THREE.Vector3(0, 0, 1).applyMatrix4(g).applyMatrix4(base).toArray())); }
        else if (o.isMesh && o.geometry.type === 'CircleGeometry') things.push(...list(new THREE.Vector3(.1, 0, 0).applyMatrix4(base).toArray()));
      });
      frames.push({i, weight: round(weight), bones: stand(rig), food: things});
    }
  }
  return {rig: rig.data, frames};
}

const floor = (x, z) => 2 + .05 * Math.sin(.9 * x) + .04 * Math.cos(1.1 * z);
function gait() {
  const rig = skeleton('donkey'), {place, scene, idle} = rig, mixer = new THREE.AnimationMixer(scene), dt = 1 / 30, frames = [];
  mixer.clipAction(idle).play(); mixer.update(0);
  place.scale.setScalar(1.1); place.position.set(12, floor(12, -7), -7); place.updateMatrixWorld(true);
  const solver = donkeyGait(place, scene);
  if (!solver) throw Error('The invented skeleton does not fit');
  let heading = .4, speed = 0, strikes = 0;
  for (let i = 0; i < 480; i++) {
    const t = i * dt, goal = t < 1 ? 0 : t < 5 ? 1.2 : t < 9 ? 3.1 : t < 11 ? 0 : t < 13 ? 0 : -.5, turn = t > 3 && t < 7 ? .6 : t > 11.5 && t < 13 ? -.9 : 0;
    speed += Math.max(-.08, Math.min(.06, goal - speed)); heading += turn * dt;
    const s = Math.sin(heading), c = Math.cos(heading), x = place.position.x + s * speed * dt, z = place.position.z - c * speed * dt;
    const grade = (dx, dz) => Math.atan2(floor(x + .43 * dx, z + .43 * dz) - floor(x - .43 * dx, z - .43 * dz), .86);
    place.position.set(x, floor(x, z), z); place.rotation.set(grade(s, -c), -heading, grade(c, s), 'YXZ');
    solver.restore(); mixer.update(dt);
    const g = solver.apply(dt, floor);
    for (let k = 0; k < 4; k++) if (g.strikes & 1 << k) strikes++;
    if (i % 24 === 23) frames.push({i, turn, goal, stride: list([g.phase % 1, g.cadence, g.speed, g.turn, g.trot, g.contacts, strikes, g.bob, g.sway, g.pitch, g.roll]),
      hooves: g.hooves.flatMap(h => list(h.toArray())), seat: list(new THREE.Vector3(.09, 1, .1).applyMatrix4(g.body).toArray()), bones: stand(rig)});
  }
  return {frames};
}

const yard = Object.fromEntries(['rub', 'whistle'].map(kind => {
  const s = yardSamples(kind);
  return [kind, {count: s.length, energy: round(s.reduce((n, v) => n + v * v, 0), 4), some: Array.from({length: 24}, (_, i) => round(s[Math.floor((i + .5) * s.length / 24)], 6))}];
}));
const seen = visit();
const text = JSON.stringify({fonte: 'ios/tools/gerar-referencias-fauna.mjs', trees, places: places(), visit: seen, gestures: {donkey: gestures('donkey'), chicken: gestures('chicken')}, gait: gait(), yard})
  .replaceAll('},{', '},\n{').replaceAll('],[', '],\n[') + '\n';
keep(target, text);
if (!process.argv.includes('--conferir')) {
  console.log(seen.inputs.map(i => i.use ? i.use.split(':').slice(0, 2).join(':') : `${i.go ? 'go' : 'wait'} ${(i.frames / 60).toFixed(1)}`).join(', '));
  console.log(seen.notes.map(n => n.join(' ')).join('\n'), seen.noises.length, seen.cues);
}
