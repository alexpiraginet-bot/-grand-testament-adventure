// Runs the ORIGINAL ladders and terraces in Node 24, in the recorded streets of Capernaum: the 15 ladders and what they collide with,
// the pose at each instant, whole visits (up, a walk, the jump of an alley, down) and the runs that something closes.
// The Swift tests compare the port with this file.
//   node ios/tools/gerar-referencias-telhados.mjs            writes the fixture
//   node ios/tools/gerar-referencias-telhados.mjs --conferir fails if the committed fixture no longer matches src/
import {root, THREE} from './cenario/gancho.mjs';
import {readFileSync} from 'node:fs';
import {keep} from './cenario/conferir.mjs';
import {recordedStreets} from './gerar-ruas.mjs';
import {VillagePhysics} from '../../src/village-physics.ts';
import {Traversal} from '../../src/traversal.ts';
import {registerRoofAccess, roofLadders} from '../../src/roof-access.ts';
import {coreRoofSites} from '../../src/roof-sites.ts';
import {roofLayout} from '../../src/roof-life-layout.ts';
import {roofDuration, RoofAscent, sampleRoofAscent} from '../../src/roof-ascent.ts';
import {createRoofPose} from '../../src/roof-pose.ts';
import {RoofRun} from '../../src/roof-run.ts';
import {aboveStreet, followLadder, reverseAction, roofHome, RungSound, stairAction} from '../../src/roof-visit.ts';

const json = path => JSON.parse(readFileSync(new URL(path, root), 'utf8')), round = v => +(+v).toFixed(5) + 0;
const xyz = p => [p.x, p.y, p.z], v = (x = 0, y = 0, z = 0) => new THREE.Vector3(x, y, z);
const town = recordedStreets(json('ios/Dados/ruas.json')), physics = new VillagePhysics(town.terrain, town.homes, town.exterior);

// 1. The ladders, and the boxes that the bake adds to the solids of the village.
const ladders = roofLadders(town.homes, physics), solids = {full: [], body: []};
if (ladders.length !== coreRoofSites.length) throw Error('a ladder no longer fits');
// The port has no rule for furnished terraces, because no ladder of Capernaum leads to one.
if (roofLayout(town.homes.filter(h => coreRoofSites.some(([id]) => id === h.id))).length) throw Error('a terrace with a ladder is furnished now');
const box = b => [b.x, b.z, b.hx, b.hz, b.rot, b.bottom, b.top].map(n => +n.toFixed(7));
registerRoofAccess({at: (x, z) => physics.at(x, z), addStationary(b) { solids.full.push(box(b)); physics.addStationary(b); }, addBody(b) { solids.body.push(box(b)); physics.addBody(b); }}, ladders);
if (JSON.stringify(roofLadders(town.homes, physics)) !== JSON.stringify(ladders)) throw Error('the ladders change once they stand');

// 2. The pose of an even and of an odd ladder, and what a skeleton with long legs does with it.
const contact = (c, kind) => [...xyz(c), c.weight, c.hold, kind === 'hand' ? 1 - c.post : c.bar];
const poses = [ladders[1], ladders[3]].flatMap(l => Array.from({length: Math.ceil(roofDuration(l) / .17) + 1}, (_, i) => {
  const p = sampleRoofAscent(l, i * .17);
  return [l.id, i * .17, ...xyz(p), p.heading, ...contact(p.handL, 'hand'), ...contact(p.handR, 'hand'), ...contact(p.footL), ...contact(p.footR), p.blend, p.rung, p.lean, p.sway].map(round);
}));
const joints = new Map(), figure = new THREE.Group(), body = new THREE.Group(), rest = new Map(), turn = new THREE.Quaternion();
function joint(name, parent, x, y, z, axis = v(0, 1, 0)) {
  const bone = new THREE.Bone(), from = rest.get(parent) ?? v();
  bone.name = name;
  bone.position.set(x, y, z).sub(from);
  (joints.get(parent)?.bone ?? body).add(bone);
  rest.set(name, v(x, y, z));
  joints.set(name, {bone, neutral: new THREE.Quaternion(), axis});
  return joints.get(name);
}
const trunk = {};
[['hips', 1.4], ['spine', 1.5], ['mid', 1.62], ['chest', 1.75], ['neck', 1.9], ['head', 1.98]].reduce((parent, [name, y]) => { trunk[name] = joint(name, parent, 0, y, 0); return name; }, '');
trunk.sides = [-1, 1].map(sign => {
  const n = name => name + sign, down = v(0, -1, 0), out = v(sign, 0, 0);
  return {sign, shoulder: joint(n('shoulder'), 'chest', .05 * sign, 1.86, 0, out), arm: joint(n('arm'), n('shoulder'), .165 * sign, 1.86, 0, out),
    fore: joint(n('fore'), n('arm'), .44 * sign, 1.86, 0, out), hand: joint(n('hand'), n('fore'), .675 * sign, 1.86, 0, out),
    thigh: joint(n('thigh'), 'hips', .1 * sign, 1.35, 0, down), calf: joint(n('calf'), n('thigh'), .1 * sign, .7, 0, down),
    foot: joint(n('foot'), n('calf'), .1 * sign, .05, 0, down), toe: joint(n('toe'), n('foot'), .1 * sign, -.02, -.13, down)};
});
figure.add(body);
figure.updateMatrixWorld(true);
const inverse = new THREE.Matrix4(), solver = createRoofPose(figure, trunk, inverse), bodies = [];
function pose(p, w) {
  body.position.set(0, 0, 0);
  for (const {bone} of joints.values()) bone.quaternion.identity();
  figure.position.set(p.x, p.y, p.z);
  figure.rotation.y = -p.heading;
  figure.updateMatrixWorld(true);
  inverse.copy(figure.matrixWorld).invert();
  solver.apply(p, w);
  figure.updateMatrixWorld(true);
  return name => joints.get(name).bone.getWorldPosition(v()).applyMatrix4(inverse);
}
for (const l of [ladders[1], ladders[3]]) for (let t = .2; t < roofDuration(l) - .05; t += .31) {
  const p = sampleRoofAscent(l, t), hips = pose(p, p.blend)('hips').addScaledVector(rest.get('hips'), p.blend - 1).divideScalar(p.blend), at = pose(p, 1);
  const own = new THREE.Quaternion().setFromAxisAngle(v(0, 1, 0), p.heading);
  const turns = ['hips', 'spine', 'mid', 'chest', 'neck', 'head', 'foot-1', 'foot1'].flatMap(n => joints.get(n).bone.getWorldQuaternion(turn).premultiply(own).toArray());
  const knees = [-1, 1].flatMap(s => {
    const leg = at('foot' + s).sub(at('thigh' + s)).normalize(), knee = at('calf' + s).sub(at('thigh' + s));
    return [...leg.toArray(), ...knee.addScaledVector(leg, -knee.dot(leg)).normalize().toArray()];
  });
  bodies.push([l.id, round(t), ...hips.toArray(), ...turns, ...knees].map(round));
}

// 3. Which ladder he can take from a grid of points around its two ends.
const idle = new RoofAscent(ladders, physics), near = [];
for (const l of [ladders[0], ladders[6], ladders[13]]) for (const [end, y] of [[l.start, 0], [l.end, 0], [l.end, .238], [l.start, .5]]) for (let a = -1.2; a < 1.25; a += .3) for (let s = -1; s < 1.05; s += .25) {
  const p = {x: end.x + a * l.dx - s * l.dz, y: end.y + y, z: end.z + a * l.dz + s * l.dx}, c = idle.near(p);
  near.push([l.id, end === l.start ? 0 : 1, y, a, s, c ? c.ladder.id : -1, c?.up ? 1 : 0, c?.distance ?? 0].map(round));
}

// 4. Whole visits, in the order of main.ts. What he reads and hears goes to the events when it changes.
const main = readFileSync(new URL('src/main.ts', root), 'utf8');
const said = text => { if (!main.includes(text)) throw Error('main.ts no longer says: ' + text); return text; };
const SPACE = other => ({support: (x, z, y, standing) => physics.supportAt(x, z, y, standing), ceiling: (x, z, y) => physics.ceilingAt(x, z, y), riser: (x, z, y) => physics.riserAt(x, z, y),
  move: (p, dx, dz, y, standing) => physics.moveBody(p, dx, dz, y, standing, other)});
function visit({at, fps, every, script}) {
  const hero = {pos: {x: at[0], z: at[1]}, heading: at[2]}, motion = new Traversal(), cam = {yaw: at[2] + .8, pitch: .19, idle: 0}, rows = [], events = [];
  let crowd = null, frame = 0, last, terrace, labels = [], offered = [], heard = '';
  const busy = (x, z) => crowd !== null && Math.hypot(x - crowd[0], z - crowd[1]) < crowd[2];
  const free = p => aboveStreet(physics, p, p.y) || !busy(p.x, p.z), dt = 1 / fps;
  const ascent = new RoofAscent(ladders, physics, free), run = new RoofRun(ladders, p => !physics.cameraSolid(p.x, p.y + .9, p.z, .28) && free(p)), knocks = new RungSound();
  const world = SPACE((x, z) => !aboveStreet(physics, {x, z}, motion.y) && busy(x, z));
  motion.reset(hero.pos, physics.supportAt(at[0], at[1], at[3] ?? physics.heightAt(at[0], at[1]) + .1, true), false);
  function step(drive = {x: 0, z: 0, run: false, jump: false}) {
    const jump = drive.jump && !ascent.active, by = {...drive, jump};
    cam.idle += dt;
    if (run.active && (jump || Math.hypot(drive.x, drive.z) > .08)) run.cancel();
    if (ascent.active) {
      const p = ascent.update(dt);
      Object.assign(hero.pos, {x: p.x, z: p.z});
      hero.heading = p.heading;
      motion.reset(hero.pos, p.y, false);
      followLadder(cam, p, dt);
    } else if (run.active) {
      run.update(hero.pos, motion, dt, (h, d) => motion.update(h, hero, d, world));
      if (cam.idle > .42) {
        const angle = hero.heading - cam.yaw, k = 1 - Math.exp(-dt * 3.8);
        cam.yaw += THREE.MathUtils.clamp(k * Math.atan2(Math.sin(angle), Math.cos(angle)), -2.45 * dt, 2.45 * dt);
        cam.pitch += (.34 - cam.pitch) * k;
      }
    } else motion.update(dt, hero, by, world);
    const y = motion.y, above = ascent.active || aboveStreet(physics, hero.pos, y);
    terrace = above && !ascent.active ? motion.airborne ? last : motion.standing ? roofHome(ladders, physics, hero.pos, y) : undefined : undefined;
    last = terrace;
    offered = [];
    let across = null;
    if (ascent.active || above || run.active) {
      if (run.active) offered.push({id: 'roof:stop', label: said(motion.airborne ? 'Assumir controle' : 'Parar corrida')});
      else if (ascent.active) offered.push(reverseAction(hero.pos, y, ascent.up, ascent.approaching));
      else if (motion.standing && terrace) {
        const back = ascent.near({...hero.pos, y}, terrace.id);
        if (back) offered.push(stairAction(back));
        across = run.available(hero.pos, motion);
        if (across) offered.push({id: 'roof:run:' + across.id, label: said('Cruzar o vão')});
      }
    } else if (motion.standing && !motion.wet) {
      const stair = ascent.near({...hero.pos, y});
      if (stair?.up) offered.push(stairAction(stair));
    }
    labels = offered.map(o => o.label);
    const d = run.diagnostics(), back = d.phase === 'retreat', roofs = said('TERRAÇOS DE ') + 'CAFARNAUM', lines = run.active
      ? [roofs, back ? said('Recuando da borda') : said('Rumo à casa ') + (d.to + 1), said(back ? 'Espere a passagem ficar livre antes de tentar outra vez.' : 'Mova-se ou pule para assumir o controle.')]
      : !ascent.active && !terrace ? [] : [ascent.active ? said('ESCADA DE MADEIRA') : roofs,
        ascent.waiting ? said('Aguarde a passagem') : ascent.active ? said(ascent.up ? 'Subindo ao terraço' : 'Voltando à rua') : said('Casa ') + (terrace.home + 1),
        said(ascent.waiting ? 'Você pode esperar ou voltar pela escada.' : ascent.active ? 'A subida e a descida são automáticas. Use a ação para voltar.'
          : across ? 'Para saltar até a casa em frente, corra e pule da beirada ou escolha Cruzar o vão.' : 'Aproxime-se do alto da escada para descer. Você também pode pular da borda.')];
    const now = [labels.join(' / '), ...lines].join(' | ');
    if (now !== heard) events.push([frame, now]);
    heard = now;
    const rung = knocks.update(ascent.pose);
    if (rung) events.push([frame, 'rung ' + rung]);
    if (motion.leap || motion.landed) events.push([frame, motion.leap ? 'leap' : 'landed']);
    if (frame++ % every === 0) rows.push([...xyz({...hero.pos, y}), hero.heading, cam.yaw, cam.pitch].map(round));
  }
  const towards = (x, z, run) => { const a = Math.hypot(x - hero.pos.x, z - hero.pos.z); return {x: (x - hero.pos.x) / a, z: (z - hero.pos.z) / a, run, jump: false}; };
  step();
  for (const [what, ...a] of script) {
    if (what === 'use') {
      const o = offered.find(o => o.label === a[0]), id = Number(o?.id.split(':')[2]);
      if (!o) throw Error('no button ' + a[0] + ' among ' + labels.join(', '));
      if (o.id === 'roof:stop') run.cancel();
      else if (o.id.startsWith('roof:run')) { if (!run.begin(hero.pos, motion, id)) throw Error('refused'); }
      else if (o.id.startsWith('roof:turn')) ascent.reverse();
      else if (ascent.start({...hero.pos, y: motion.y}, hero.heading, id)) motion.reset(hero.pos, motion.y, false);
      else throw Error('refused');
    } else if (what === 'person') crowd = a;
    else if (what === 'nobody') crowd = null;
    else if (what === 'wait') for (let i = 0; i < a[0] * fps - .5; i++) step();
    else if (what === 'done') { let n = 0; do step(); while ((ascent.active || run.active) && ++n < 40 * fps); if (n >= 40 * fps) throw Error('never done'); }
    else if (what === 'go') { let n = 0; while (Math.hypot(a[0] - hero.pos.x, a[1] - hero.pos.z) > .07 && ++n < 12 * fps) step(towards(a[0], a[1], a[2] === 1)); if (n >= 12 * fps) throw Error('never there'); }
    else if (what === 'leap') {
      const from = {...hero.pos}, d = towards(a[0], a[1], true);
      while (Math.hypot(hero.pos.x - from.x, hero.pos.z - from.z) < a[2]) step(d);
      step({...d, jump: true});
      while (motion.airborne) step(d);
    }
  }
  return {at, fps, every, script, frames: frame, rows, events};
}
const [A, B] = [6, 7].map(i => ladders[i]), [C, D] = [11, 12].map(i => ladders[i]), E = ladders[3];
const off = (l, end, a, s = 0) => [end.x + a * l.dx - s * l.dz, end.z + a * l.dz + s * l.dx].map(round), from = (l, a, s, turn) => [...off(l, l.start, a, s), turn];
const up = 'Subir ao terraço', down = 'Descer a escada', cross = 'Cruzar o vão', ends = l => [round(l.end.x), round(l.end.z)];
const visits = [
  // Up from the street, a walk, across the alley, and down the other ladder.
  visit({at: from(A, -1.6, .2, 1), fps: 60, every: 12, script: [['go', ...off(A, A.start, -.2)], ['use', up], ['done'], ['go', ...off(A, A.end, 1.6, 1.3), 1], ['wait', .4], ['go', ...ends(A)], ['wait', .5],
    ['use', cross], ['done'], ['wait', .3], ['go', ...ends(B)], ['wait', .3], ['use', down], ['done'], ['go', ...off(B, B.start, -1.5)], ['wait', .2]]}),
  // He changes his mind twice, and then jumps the alley by himself.
  visit({at: from(C, -.5, -.3, -2), fps: 60, every: 12, script: [['use', up], ['wait', .2], ['use', 'Interromper'], ['done'], ['wait', .1], ['use', up], ['wait', 3.1], ['use', 'Voltar ao chão'], ['wait', 1.3], ['use', 'Voltar ao alto'], ['done'],
    ['wait', .2], ['leap', ...ends(D), 8.35], ['wait', .8], ['go', ...ends(D)], ['wait', .3], ['use', down], ['done']]}),
  // Somebody stands at the foot of the ladder: he waits, goes up again, and comes down once the place is free.
  visit({at: [...ends(E), 2, E.end.y], fps: 30, every: 6, script: [['person', ...off(E, E.start, -.1), .4], ['wait', .1], ['nobody'], ['wait', .1], ['use', down], ['wait', 2], ['person', ...off(E, E.start, -.1), .4], ['wait', 7],
    ['use', 'Voltar ao alto'], ['done'], ['nobody'], ['wait', .2], ['use', down], ['wait', 3], ['person', ...off(E, E.start, 0), .4], ['wait', 6], ['nobody'], ['done'], ['wait', .2]]}),
  // He takes the control back on the run and in the air, and at last jumps down to the street.
  visit({at: [...ends(B), 0, B.end.y], fps: 30, every: 4, script: [['use', cross], ['wait', .5], ['use', 'Parar corrida'], ['wait', .8], ['go', ...ends(B)], ['wait', .4], ['use', cross], ['wait', 1.75], ['use', 'Assumir controle'], ['wait', 1.6],
    ['go', ...off(A, A.end, .3, 1.5)], ['wait', .2], ['leap', ...off(A, A.end, -8, 1.5), .3], ['wait', 1]]}),
  visit({at: [...ends(D), 3, D.end.y], fps: 20, every: 4, script: [['go', ...off(D, D.end, -.28)], ['wait', .5], ['go', ...ends(D)], ['wait', .5], ['use', cross], ['done'], ['wait', .2], ['go', ...ends(C)], ['wait', .4], ['use', down], ['done']]}),
];
// Every ladder, up and down, at a coarse step.
const trips = ladders.map(l => {
  const ascent = new RoofAscent(ladders, physics), way = up => {
    if (!ascent.start(up ? l.start : l.end, up ? 1 : -1, l.id)) throw Error('refused ' + l.id);
    let n = 0, p = ascent.pose;
    while (ascent.active) { p = ascent.update(.1); n++; }
    return [n, ...xyz(p), p.heading];
  };
  return [l.id, ...way(true), ...way(false)].map(round);
});

// 5. Crossings that something closes on the way, seen by the class alone: a wall from `wall[0]` to `wall[1]` metres that appears after `after` seconds.
const closed = [];
for (const l of [A, B, C, D]) for (const [fps, wall, after] of [[14, [11.4, 12], 1.42], [30, [11.4, 12], 1.52], [60, [11.4, 12], 1.6], [30, [4, 4.6], .5], [4, [11.4, 12], 1.5], [30, [11.4, 12], 0]]) {
  const hero = {pos: {x: l.end.x, z: l.end.z}, heading: 1}, motion = new Traversal(), world = SPACE(), dt = 1 / fps, rows = [], states = [];
  let time = 0, state = '';
  motion.reset(hero.pos, l.end.y, false);
  const run = new RoofRun(ladders, q => { const d = (q.x - l.end.x) * l.dx + (q.z - l.end.z) * l.dz; return time < after || d < wall[0] || d > wall[1]; });
  const started = run.begin(hero.pos, motion, l.id);
  for (let i = 0; run.active && i < 400; i++) {
    run.update(hero.pos, motion, dt, (h, d) => motion.update(h, hero, d, world));
    time += dt;
    const now = run.diagnostics().phase;
    if (now !== state) states.push([i, now]);
    state = now;
    if (i % Math.ceil(fps / 7) === 0) rows.push([...xyz({...hero.pos, y: motion.y})].map(round));
  }
  closed.push({ladder: l.id, fps, wall, after, started: started ? 1 : 0, states, rows});
}

const lines = list => '[\n' + list.map(e => JSON.stringify(e)).join(',\n') + ']';
keep(new URL('../GTACore/Tests/GTACoreTests/Fixtures/roofs.json', import.meta.url),
  `{"ladders":${lines(ladders.map(l => [l.id, l.home, ...xyz(l), l.dx, l.dz, l.run, l.step, l.count, ...xyz(l.start), ...xyz(l.end)].map(n => +n.toFixed(7))))},\n"full":${lines(solids.full)},\n"body":${lines(solids.body)},\n`
  + `"poses":${lines(poses)},\n"bodies":${lines(bodies)},\n"near":${lines(near)},\n"trips":${lines(trips)},\n"visits":${lines(visits)},\n"closed":${lines(closed)}}\n`, 2e-5);
