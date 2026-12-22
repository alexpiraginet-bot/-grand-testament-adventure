// Runs the ORIGINAL well in Node 24: the winch frame by frame, whole visits with every way to let go, ropes and water, the
// sounds, the hands, the camera, and two walks with a neighbour. The Swift tests compare the port with these files.
//   node ios/tools/gerar-referencias-poco.mjs            writes the two fixtures
//   node ios/tools/gerar-referencias-poco.mjs --conferir fails if the committed fixtures no longer match src/
import {root, THREE} from './cenario/gancho.mjs';
import {readFileSync} from 'node:fs';
import {keep} from './cenario/conferir.mjs';
import {recordedStreets} from './gerar-ruas.mjs';
import {buildingPoint} from '../../src/world-layout.ts';
import {headingTo} from '../../src/interactions.ts';
import {VillagePhysics} from '../../src/village-physics.ts';
import {Traversal} from '../../src/traversal.ts';
import {WellDraw} from '../../src/well-draw.ts';
import {wellFrame, releaseWell} from '../../src/well-winch.ts';
import {wellLift} from '../../src/well-lift.ts';
import {WellSound, wellSamples} from '../../src/well-sound.ts';
import {wellCamera} from '../../src/well-camera.ts';
import {createWellPose} from '../../src/well-pose.ts';
import {StreetCrowd} from '../../src/residents.ts';
import {WellVisit} from '../../src/well-visit.ts';

const json = path => JSON.parse(readFileSync(new URL(path, root), 'utf8')), round = v => +(+v).toFixed(5) + 0;
const xyz = p => [p.x, p.y, p.z], v = (x = 0, y = 0, z = 0) => new THREE.Vector3(x, y, z), up = v(0, 1, 0);
const row = f => [f.t, ...[f.guide, f.bucket, f.pivot, f.handle].flatMap(xyz), f.tilt, f.bail, ...xyz(f.jar), f.jarWeight, ...xyz(f.left), ...xyz(f.right),
  f.leftGrip, f.rightGrip, f.bailGrip, ...f.rope.flatMap(xyz), ...f.line.flatMap(xyz), f.turn, f.fill, f.flow, f.level, ...xyz(f.lip), ...xyz(f.mouth)].map(round);

// 1. The winch, and the ways in which everything comes to rest after he lets go.
const frames = [[0, .13], [-.17, .45], [-.316, .45]].flatMap(([floor, by]) => Array.from({length: Math.floor(6.5 / by) + 1}, (_, i) => [floor, ...row(wellFrame(i * by, floor))]));
const releases = [];
for (const from of [.04, .58, 1.223, 2.16, 2.8, 3.95, 4.7, 5.34, 6.2]) for (const after of [.022, .12, .35, .8, 1.5]) for (const [lift, walk] of [[0], [.25], [0, {x: .3, z: .2}]]) {
  const f = releaseWell(wellFrame(from, -.1), after, lift, walk);
  releases.push([from, after, lift, walk ? 1 : 0, ...f ? [f.releaseAt, f.splashAt ?? -1, ...xyz(f.bucket), ...xyz(f.handle), ...xyz(f.jar), f.jarWeight, f.tilt, f.bail, f.fill, f.level, f.turn,
    ...xyz(f.rope[2]), ...xyz(f.line[0]), ...xyz(f.line[2])].map(round) : []]);
}

// 2. What is drawn. The well stands turned and away from the origin.
const site = {id: 7, kind: 'well', name: 'Poço', district: 'Praça', merchant: null, canopy: false, x: 12, y: 2, z: -77, rot: .46};
Object.assign(site, {approach: buildingPoint(site, 0, 1.54), colliders: [{x: site.x, z: site.z, rot: site.rot, hx: .832, hz: .832, bottom: 1.91, top: 2.94},
  ...[-1, 1].map(s => ({...buildingPoint(site, .823 * s, 0), rot: site.rot, hx: .094, hz: .094, bottom: 1.91, top: 4.29}))]});
const wood = new THREE.MeshStandardMaterial(), lift = wellLift(wood, wood, true), pictures = [];
const PARTS = {stone: 'pedra', coping: 'borda', posts: 'postes', spindle: 'eixo', fairlead: 'argola', lever: 'alavanca', guide: 'argola', pail: 'balde', rivets: 'ferragens', bow: 'alça', grip: 'punho', knot: 'nó', jar: 'cantil', return: 'volta'};
const stages = [[wellFrame(0), 1], [wellFrame(1.42, -.2), 1], [wellFrame(2.3), -1], [wellFrame(3.1, -.316), 1], [wellFrame(3.85), -1], [wellFrame(4.61, -.1), 1], [wellFrame(5.4), 1], [wellFrame(6.05), -1],
  [releaseWell(wellFrame(3.9), .3), 1], [releaseWell(wellFrame(2.2), .55, .2), -1], [releaseWell(wellFrame(1.3), .4), 1]];
for (const [f, side] of stages) {
  lift.update(f, side);
  lift.group.position.set(site.x, site.y, site.z);
  lift.group.rotation.y = site.rot + (side < 0 ? Math.PI : 0);
  lift.group.updateMatrixWorld(true);
  const parts = [], meshes = [];
  lift.group.traverse(o => {
    const name = o.name.replace('Well / ', ''), p = v(), q = new THREE.Quaternion(), s = v();
    if (PARTS[name]) {
      o.matrixWorld.decompose(p, q, s);
      if (name !== 'jar' || f.jarWeight > .5) parts.push({part: PARTS[name], at: [...p.toArray(), ...q.toArray()].map(round)});
    } else if (o.isInstancedMesh) {
      const m = new THREE.Matrix4();
      parts.push(...Array.from({length: o.visible ? o.count : 0}, (_, i) => {
        o.getMatrixAt(i, m);
        m.premultiply(o.matrixWorld).decompose(p, q, s);
        return {part: 'gota', at: [...p.toArray(), ...q.toArray(), ...s.toArray()].map(round)};
      }));
    } else if (o.isMesh) {
      // Every 41st vertex of the ropes and every 17th of the water.
      const rope = name === 'tether' || name === 'line', {position, normal, color, uv} = o.geometry.attributes;
      if (!rope && !o.visible) return;
      const turn = new THREE.Matrix3().getNormalMatrix(o.matrixWorld), vertices = [];
      for (let i = 0; i < position.count; i += rope ? 41 : 17) {
        p.fromBufferAttribute(position, i).applyMatrix4(o.matrixWorld);
        const n = v().fromBufferAttribute(normal, i).applyMatrix3(turn);
        vertices.push([...p.toArray().map(round), ...n.toArray().map(x => +x.toFixed(3)), ...Array.from({length: color.itemSize}, (_, k) => +color.array[i * color.itemSize + k].toFixed(4)),
          ...rope ? [uv.getX(i), uv.getY(i)].map(round) : []]);
      }
      const range = o.geometry.drawRange.count;
      meshes.push({order: o.renderOrder, rope, every: rope ? 41 : 17, count: position.count, indices: Number.isFinite(range) ? Math.min(range, o.geometry.index.count) : o.geometry.index.count, vertices});
    }
  });
  // In the order in which they are drawn: the pool, the pail and the flask, the stream.
  meshes.sort((a, b) => a.order - b.order);
  pictures.push({frame: [f.t, f.floor], from: f.releaseAt ?? null, lift: stages.findIndex(s => s[0] === f) === 9 ? .2 : 0, after: f.releaseAt === undefined ? null : round(f.t - f.releaseAt), side, parts, meshes});
}

// 3. Whole visits on level ground, with the ordinary controller, the sounds and everything that the player reads.
const ground = {support: () => 2, ceiling: () => Infinity, move: (p, x, z) => ({x: p.x + x, z: p.z + z})};
const PHASES = ['idle', 'walking', 'turning', 'arrived', 'blocked', 'dip', 'lift', 'tilt', 'pour', 'lower', 'release'];
function audio(cues) {
  const param = {setValueAtTime() {}, linearRampToValueAtTime() {}, cancelScheduledValues() {}, setTargetAtTime() {}};
  const node = {connect() {}, disconnect() {}, gain: {...param}};
  const ctx = {state: 'running', currentTime: 0, createBuffer: (_, n) => ({n, getChannelData: () => ({set() {}})}), createGain: () => ({...node, context: ctx}), createBufferSource() {
    const speed = {value: 1, setValueAtTime(rate) { cues.push(['rate', rate]); }};
    return {...node, playbackRate: speed, start(_, from, lasting) { cues.push([this.buffer.n > 24000 ? 'draw' : 'splash', round(from), lasting === undefined ? -1 : round(lasting), speed.value]); }, stop() { cues.push(['stop']); }};
  }};
  return ctx;
}
/** `at` lists what he does: seconds of the winch, and what. */
function visit({x, z, heading, dt, boost = false, at = null, act = '', trade = true, seconds = 9}) {
  const hero = {pos: buildingPoint(site, x, z), heading}, physics = new Traversal(), events = [], rows = [], cues = [], sound = new WellSound();
  let frame = 0, done = false, holds = 0;
  const well = new WellDraw({clear: () => true, hold: () => { holds++; }, notice: (text, s) => events.push([frame, 'notice', text, s]), fill: () => { events.push([frame, trade ? 'fill' : 'refused']); return trade; }});
  sound.connect(audio(cues), {});
  physics.reset(hero.pos, 2, false);
  let said = '';
  for (; frame * dt < seconds; frame++) {
    if (frame === 3) events.push([frame, well.begin(hero.pos, site) ? 'begin' : 'far']);
    const t = well.touch?.frame.t ?? -1;
    if (boost && t > .5) { if (well.use('pull')) events.push([frame, 'pull']); }
    let walk = 0, jump = false;
    if (at !== null && t >= at || done) {
      if (act === 'drop' && !done) well.use('drop');
      if (act === 'walk') walk = 1;
      if (act === 'jump') jump = !done;
      done = true;
    }
    const before = hero.heading;
    well.prepare(dt, true, !!walk || jump, jump);
    const drive = well.advance(hero, physics.y, dt);
    physics.update(dt, hero, walk || jump ? {x: walk, z: 0, jump, run: false} : drive, ground);
    well.releaseTurn(hero, before, dt);
    well.afterMove(physics.y, hero.pos);
    const heard = cues.length;
    sound.update(well.action?.frame ?? null, true, boost && well.diagnostics().assisted > 0);
    for (const c of cues.slice(heard)) events.push([frame, 'cue', ...c]);
    const words = [well.objective, ...well.controls(hero.pos, 2).map(c => c.id + '=' + c.label)].join('|');
    if (words !== said) events.push([frame, 'says', said = words]);
    if (frame % 5 === 0) rows.push([frame, PHASES.indexOf(well.phase), ...[hero.pos.x, hero.pos.z, physics.y, hero.heading, well.touch?.scale ?? -1, well.touch?.frame.t ?? -1,
      well.action?.frame.bucket.y ?? -9, well.action?.frame.jar.z ?? -9].map(round), well.guard ? 1 : 0, well.busy ? 1 : 0]);
  }
  const d = well.diagnostics();
  return {x, z, heading, dt, boost: boost ? 1 : 0, at, act, trade: trade ? 1 : 0, seconds, holds, totals: [d.refills, d.finished, d.cancelled], events, rows};
}
const visits = [visit({x: .22, z: 1.6, heading: 1.2, dt: 1 / 60}), visit({x: -.3, z: -1.9, heading: -2, dt: 1 / 30, boost: true}), visit({x: 1.5, z: 1.1, heading: .4, dt: .05}),
  visit({x: .1, z: 1.7, heading: 0, dt: 1 / 30, trade: false}), visit({x: 3, z: 3.4, heading: 0, dt: .05, seconds: 2}),
  ...[[.58, 'drop'], [2.16, 'walk'], [3.95, 'jump'], [4.8, 'drop'], [1.3, 'jump'], [5.5, 'walk']].map(([at, act], i) => visit({x: .2 - .1 * i, z: i % 2 ? -1.7 : 1.65, heading: i, dt: i % 2 ? 1 / 60 : 1 / 30, at, act, seconds: at + 5}))];

// 4. The recordings: level of each 40 ms and some exact samples.
const takes = ['draw', 'splash'].map(kind => {
  const s = wellSamples(kind), block = 960;
  return {kind, count: s.length, level: Array.from({length: Math.ceil(s.length / block)}, (_, i) => round(Math.hypot(...s.slice(i * block, (i + 1) * block)))),
    samples: Array.from({length: 60}, (_, i) => Math.floor(i * s.length / 60)).map(i => [i, round(s[i])])};
});

// 5. The hands, on a skeleton with the names and the number of bones that the original solver asks for. Arms open, facing north.
function skeleton() {
  const bones = [], at = new Map();
  const bone = (name, parent, x, y, z) => {
    const b = new THREE.Bone(), from = at.get(parent)?.at ?? v();
    b.name = 'mixamorig' + name;
    b.position.set(x, y, z).sub(from);
    at.get(parent)?.bone.add(b);
    at.set(name, {bone: b, at: v(x, y, z)});
    bones.push(b);
  };
  bone('Hips', '', 0, .98, 0);
  [['Spine', 1.08], ['Spine1', 1.2], ['Spine2', 1.33], ['Neck', 1.49], ['Head', 1.57], ['HeadTop_End', 1.75]].reduce((parent, [name, y]) => { bone(name, parent, 0, y, 0); return name; }, 'Hips');
  for (const [side, s] of [['Left', -1], ['Right', 1]]) {
    const chain = (parent, list) => list.reduce((p, [name, x, y, z]) => { bone(side + name, p, s * x, y, z); return side + name; }, parent);
    chain('Spine2', [['Shoulder', .05, 1.44, 0], ['Arm', .165, 1.44, 0], ['ForeArm', .44, 1.44, 0], ['Hand', .675, 1.44, 0]]);
    for (const [finger, x, z] of [['Index', .093, -.034], ['Middle', .097, -.011], ['Ring', .092, .011], ['Pinky', .083, .032]])
      chain(side + 'Hand', [0, .036, .06, .082].map((d, i) => ['Hand' + finger + (i + 1), .675 + x + d, 1.44, z]));
    chain(side + 'Hand', [[.024, -.028], [.047, -.052], [.07, -.066], [.09, -.076]].map(([x, z], i) => ['HandThumb' + (i + 1), .675 + x, 1.43, z]));
    chain('Hips', [['UpLeg', .1, .93, 0], ['Leg', .1, .5, 0], ['Foot', .1, .09, 0], ['ToeBase', .1, .02, -.13]]);
  }
  while (bones.length < 65) bone('Extra' + bones.length, 'Hips', 0, 1, 0);
  return {bones, at};
}
const {bones, at: joints} = skeleton(), figure = new THREE.Group(), cloth = new THREE.BufferGeometry(), vertices = 13003;
cloth.setAttribute('position', new THREE.BufferAttribute(new Float32Array(vertices * 3), 3));
cloth.setAttribute('skinIndex', new THREE.BufferAttribute(new Uint16Array(vertices * 4), 4));
cloth.setAttribute('skinWeight', new THREE.BufferAttribute(new Float32Array(vertices * 4), 4));
cloth.setIndex(new THREE.BufferAttribute(new Uint16Array(17481 * 3), 1));
const body = new THREE.SkinnedMesh(cloth, wood);
body.add(bones[0]);
figure.add(body);
figure.updateMatrixWorld(true);
body.bind(new THREE.Skeleton(bones));
const pose = createWellPose(figure), palms = {};
for (const side of ['Left', 'Right']) {
  const p = name => joints.get(side + name).at, [i, m, r, k] = ['Index', 'Middle', 'Ring', 'Pinky'].map(n => p('Hand' + n + '1')), sign = side === 'Left' ? -1 : 1;
  const across = v().subVectors(k, i).add(r).sub(m).multiplyScalar(sign).normalize(), back = p('Hand').clone().sub(v().add(i).add(m).add(r).add(k).multiplyScalar(.25)), top = v().crossVectors(back, across).normalize();
  back.crossVectors(across, top);
  palms[side] = new THREE.Quaternion().setFromRotationMatrix(new THREE.Matrix4().makeBasis(across, top, back));
}
const hands = [];
for (const side of [1, -1]) for (const floor of [0, -.2]) for (let t = .15; t < 6.35; t += .155) {
  const f = wellFrame(t, floor), angle = site.rot + (side < 0 ? Math.PI : 0);
  pose.restore();
  figure.position.set(0, floor, 1.185).applyAxisAngle(up, angle).add(v(site.x, site.y, site.z));
  figure.rotation.y = angle;
  if (!pose.apply(site, side, f)) throw Error('the pose was refused');
  figure.updateMatrixWorld(true);
  const d = pose.diagnostics(), at = name => joints.get(name).bone.getWorldPosition(v()), spine = new THREE.Euler().setFromQuaternion(joints.get('Spine').bone.quaternion, 'YXZ');
  hands.push([t, floor, side, round(d.lean), round(spine.y / .45), ...['Left', 'Right'].flatMap(s => {
    const middle = ['Index', 'Middle', 'Ring', 'Pinky'].reduce((p, n) => p.add(at(s + 'Hand' + n + '1')), v()).multiplyScalar(.25);
    const q = joints.get(s + 'Hand').bone.getWorldQuaternion(new THREE.Quaternion()).multiply(palms[s]);
    return [...middle.toArray(), ...q.toArray(), ...at(s + 'Arm').toArray(), ...at(s + 'ForeArm').toArray(), ...at(s + 'Hand').toArray(), s === 'Left' ? d.errorL : d.errorR].map(round);
  })]);
}

// 6. The camera: in the open, around a trunk, and among the houses of Capernaum.
const phone = 390 / 690, shots = [];
function film({station, edge, floor = 0, base, look, head, aspect, fov, fps, until = 6.4, from = -2, seconds = 10, world, walk = () => 0, guide = null}) {
  const view = wellCamera(world.ray, world.floor, world.inside, world.trees), eye = v(), aim = v(), rows = [];
  for (let k = from * fps, n = 0; k < seconds * fps; k++, n++) {
    const t = k / fps, free = t >= until, step = walk(t), h = head.clone().add(v(step, 0, .42 * step)), b = base.clone().add(v(step, 0, .42 * step)), l = look.clone().add(v(step, 0, .42 * step));
    const on = view.update(h, eye.copy(b), aim.copy(l), 1 / fps, aspect, free ? null : station, edge, t < 0 || free ? null : wellFrame(t, floor), fov, guide);
    if (n % Math.round(fps / 5) === 0) rows.push([n, on ? 1 : 0, view.diagnostics().framed ? 1 : 0, ...[...eye.toArray(), ...aim.toArray()].map(round)]);
  }
  return {station: station.id, edge, floor: round(floor), base: base.toArray().map(round), look: look.toArray().map(round), head: head.toArray().map(round), aspect, fov, fps, until, from, seconds, guide: guide && [guide.x, guide.y, guide.z, guide.height].map(round), rows};
}
const rounded = p => v(...p.toArray().map(round));
for (const [aspect, fov, fps, edge, floor, i] of [[phone, 62, 15, 1, 0, 0], [.46, 52, 30, -1, -.316, 3], [16 / 9, 52, 60, 1, 0, 6], [phone, 62, 30, -1, 0, 4], [16 / 9, 52, 15, 1, -.316, 2]]) {
  const yaw = i * Math.PI / 4, head = rounded(v(0, 1.55 + floor, 1.185).applyAxisAngle(up, site.rot + (edge < 0 ? Math.PI : 0)).add(v(site.x, site.y, site.z)));
  shots.push({scene: 'open', ...film({station: site, edge, floor, aspect, fov, fps, head, base: rounded(head.clone().add(v(Math.sin(yaw) * 4.3, 1, Math.cos(yaw) * 4.3))), look: rounded(head.clone().add(v(0, .14, 0))),
    world: {ray: () => 1, floor: () => site.y + .4 + floor, inside: () => false}})});
}
const origin = {...site, id: 0, x: 0, y: 0, z: 0, rot: 0};
for (const [fps, until] of [[10, .63], [30, 2.76], [15, 3.96], [60, 6.4]]) shots.push({scene: 'trunk', ...film({station: origin, edge: 1, aspect: phone, fov: 62, fps, until, from: 0, seconds: until + 4, head: v(0, 1.55, 1.185), base: v(0, 2.43, 5.08), look: v(0, 1.7, 1.185),
  walk: t => Math.min(1.18, Math.max(0, t - until) * 2), world: {ray: () => 1, floor: () => .4, inside: () => false, trees: (x, z, pad) => Math.hypot(x + 2, z - 2.97) < .25 + pad}})});

const town = recordedStreets(json('ios/Dados/ruas.json')), physics = new VillagePhysics(town.terrain, town.homes, town.exterior), wells = town.market.filter(s => s.kind === 'well');
const inTown = {ray: (a, b, r) => physics.ray(a, b, r), floor: (x, z) => physics.heightAt(x, z) + .4, inside: (x, z) => !!physics.at(x, z)};
for (const [i, edge, offset, range, fps] of [[0, 1, 0, 3.7, 15], [1, -1, Math.PI, 5.2, 30], [2, 1, 2.5, 3.7, 15], [3, -1, 1.2, 3.7, 30], [4, 1, 4.4, 5.2, 15], [5, -1, 2.5, 3.7, 15]]) {
  const s = wells[i % wells.length], angle = s.rot + (edge < 0 ? Math.PI : 0), head = v(0, 0, 1.185).applyAxisAngle(up, angle).add(v(s.x, s.y, s.z)), floor = physics.heightAt(head.x, head.z) - s.y;
  head.y += floor + 1.55;
  const base = head.clone().add(v(-Math.sin(offset) * .9725, .233, Math.cos(offset) * .9725).applyAxisAngle(up, angle).multiplyScalar(range)), open = physics.ray(head, base, .16);
  if (open < 1) base.lerpVectors(head, base, Math.max(0, open - .055 / range));
  const by = buildingPoint({x: s.x, z: s.z, rot: angle}, 1.5, 1.3), guide = i === 0 ? {x: by.x, y: physics.heightAt(by.x, by.z), z: by.z, height: 1.65} : null;
  shots.push({scene: 'town', ...film({station: s, edge, floor, aspect: i === 1 ? 16 / 9 : phone, fov: i === 1 ? 52 : 62, fps, head: rounded(head), base: rounded(base), look: rounded(head.clone().add(v(0, .13, 0))), world: inTown, guide})});
}
keep(new URL('../GTACore/Tests/GTACoreTests/Fixtures/well.json', import.meta.url),
  JSON.stringify({frames, releases, pictures, visits, takes, hands, shots}).replaceAll('],[', '],\n[') + '\n', 2e-3);

// 7. Two neighbours show the way: he follows all the way, he lets go and joins again, he draws water at the end and gives thanks.
const models = json('src/data/resident-assets.json');
function crowdWalk({who, from, script}) {
  const crowd = new StreetCrowd(town, models, true), hero = {pos: {...from}, heading: 0}, motion = new Traversal(), dt = 1 / 30, rows = [], events = [];
  let frame = 0;
  const talk = {ask: r => events.push([frame, 'say', 'ask', r.id]), thank: r => events.push([frame, 'say', 'thank', r.id]), guide: (r, key) => { events.push([frame, 'say', key, r.id]); return true; }, rewind: () => events.push([frame, 'hush'])};
  const people = (x, z, p) => crowd.blocks(x, z, p), free = p => !physics.blocked(p.x, p.z) && !physics.at(p.x, p.z);
  const trip = new WellVisit({hero, talk, crowd: () => crowd, clear: (a, b) => physics.clearLine(a, b), free, notice: (text, s) => events.push([frame, 'notice', text, s])});
  const well = new WellDraw({hold: id => trip.drawing(id), notice: (text, s) => events.push([frame, 'notice', text, s]), fill: s => { trip.filled(s.id); events.push([frame, 'fill', s.id]); return true; },
    clear(s, p, q) {
      const n = Math.max(1, Math.ceil(Math.hypot(q.x - p.x, q.z - p.z) / .085));
      let last = physics.heightAt(p.x, p.z);
      for (let i = 0; i <= n; i++) {
        const x = p.x + (q.x - p.x) * i / n, z = p.z + (q.z - p.z) * i / n, y = physics.heightAt(x, z);
        if (y < .25 || Math.abs(y - last) > .032 || Math.abs(y - s.y) > .5 || town.terrain.slopeAt(x, z) > .26 || physics.blocked(x, z) || physics.at(x, z) || crowd.occupied(x, z, .306)) return false;
        last = y;
      }
      return true;
    }});
  const space = {support: (x, z, y, g) => physics.supportAt(x, z, y, g), ceiling: (x, z, y) => physics.ceilingAt(x, z, y),
    move(p, x, z, y, standing) { const step = crowd.pass(p, x, z); return physics.moveBody(p, step.x, step.z, y, standing, (a, b) => people(a, b, p)); }};
  const r = crowd.people[who];
  hero.heading = headingTo(hero.pos, r);
  motion.reset(hero.pos, physics.heightAt(from.x, from.z), false);
  crowd.update(hero.pos, 0);
  let i = 0, shown = '', stage = 0, after = 0;
  const steps = script.slice();
  for (; frame < 4200 && steps.length; frame++) {
    const list = [...crowd.targets(hero.pos).filter(t => physics.clearLine(hero.pos, t.anchor)), ...trip.guide.walk && Math.hypot(hero.pos.x - trip.guide.walk.well.x, hero.pos.z - trip.guide.walk.well.z) < 2.2 && !well.busy
      ? [{id: 'station:' + trip.guide.walk.well.id, label: 'Tirar água', anchor: hero.pos, height: motion.y, kind: 'act', available: true}] : []];
    const offers = trip.options(list, motion.y, true).map(t => t.id + '=' + t.label + (t.explicit ? '!' : '')).filter(t => !t.startsWith('resident:') || trip.active);
    const info = trip.info, text = [...offers, info?.objective ?? '', info?.detail ?? ''].join('|');
    if (text !== shown) events.push([frame, 'offers', shown = text]);
    // One step of the script when its condition holds.
    const [when, value, act] = steps[0], g = trip.guide;
    const ready = when === 'at' ? frame >= value : when === 'walked' ? Math.hypot(hero.pos.x - from.x, hero.pos.z - from.z) > value : when === 'phase' ? g.phase === value && g.phaseTime > 1.9 : when === 'reached' ? trip.diagnostics().wellReached : when === 'free' ? trip.diagnostics().refills > stage && !well.busy : when === 'after' ? frame >= after + value : false;
    let move = null;
    if (ready) {
      steps.shift(); after = frame;
      if (act === 'ask') events.push([frame, 'use', trip.use(String(who)) ? 1 : 0]);
      else if (act === 'draw') events.push([frame, 'draw', well.begin(hero.pos, g.walk.well) ? 1 : 0]);
      else if (act === 'end') break;
      else events.push([frame, 'use', trip.use(act) ? 1 : 0]);
    }
    well.prepare(dt, motion.standing, false, false);
    trip.prepare(dt, true, false);
    const before = hero.heading;
    if (well.active) move = well.advance(hero, motion.y, dt);
    else if (trip.assisted) move = trip.drive(dt);
    motion.update(dt, hero, move ?? {x: 0, z: 0, run: false, jump: false}, space);
    if (!well.active) well.releaseTurn(hero, before, dt);
    well.afterMove(motion.y, hero.pos);
    crowd.update(hero.pos, dt);
    if (frame % 12 === 0) rows.push([frame, ['idle', 'greet', 'out', 'wait', 'there', 'back'].indexOf(g.phase), ...[hero.pos.x, hero.pos.z, hero.heading, r.x, r.z, r.heading, r.speed, r.stride].map(round), trip.assisted ? 1 : 0, trip.facing === null ? -9 : round(trip.facing)]);
  }
  return {who, from: [from.x, from.z], path: trip.guide.walk?.path.map(p => [p.x, p.z].map(round)) ?? null, script, frames: frame, rows, events};
}
// Who can guide, and from where he can ask them.
const scout = new StreetCrowd(town, models, true), candidates = [];
for (const r of scout.people) {
  if (!scout.canGuide(r)) continue;
  for (let k = 0; k < 8; k++) {
    const p = {x: round(r.x + 1.7 * Math.sin(k * Math.PI / 4)), z: round(r.z - 1.7 * Math.cos(k * Math.PI / 4))};
    if (physics.blocked(p.x, p.z, .3) || physics.at(p.x, p.z) || scout.occupied(p.x, p.z, .3) || !physics.clearLine(p, r)) continue;
    candidates.push({who: r.id, from: p});
    break;
  }
}
const willing = scout.people.filter(r => scout.canGuide(r)).map(r => r.id);
const chosen = (process.env.POCO_QUEM ?? '0,1,2').split(',').map(i => candidates[+i]);
const walks = chosen.map((c, i) => crowdWalk({...c, script: [
  [['at', 5, 'ask'], ['reached', 0, 'draw'], ['free', 0, 'thanks'], ['after', 200, 'end']],
  [['at', 5, 'ask'], ['walked', 3.4, 'manual'], ['after', 45, 'follow'], ['phase', 'there', 'stop'], ['after', 200, 'end']],
  [['at', 5, 'ask'], ['walked', 2.5, 'manual'], ['after', 700, 'end']],
][i]}));
if (process.env.POCO_QUEM !== undefined) for (const w of walks) console.log(w.who, w.frames, w.path?.length, JSON.stringify(w.events.filter(e => e[1] !== 'offers')).slice(0, 900));
keep(new URL('../GTACore/Tests/GTACoreTests/Fixtures/well-walk.json', import.meta.url),
  JSON.stringify({willing, walks}).replaceAll('],[', '],\n[') + '\n', 5e-3);
