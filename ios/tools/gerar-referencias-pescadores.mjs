// Runs the ORIGINAL fishermen of the boats and the lost basket in Node 24. The Swift tests compare the port with this file.
//   node ios/tools/gerar-referencias-pescadores.mjs            writes the fixture
//   node ios/tools/gerar-referencias-pescadores.mjs --conferir fails if the committed fixture no longer matches src/
import {publicFile, THREE} from './cenario/gancho.mjs';
import {keep} from './cenario/conferir.mjs';
import {fishingCrew} from '../../src/harbor-ride-crew.ts';
import {BOATS, SKIFF, boatPose} from '../../src/harbor-fleet.ts';
import {PORTRAITS, Portrait, decodePortrait} from '../../src/portrait-geometry.ts';
import {FisherBasketDrift, createFisherBasket} from '../../src/fisher-basket.ts';
import {createCreelCarrier} from '../../src/creel-carrier.ts';
import {harborMaterials} from '../../src/harbor-mesh.ts';
import {vesselScale} from '../../src/regional-boat.ts';
import {BASKET_OWNER, basketGoal, basketHint, basketTarget, fishingLead, useBasket} from '../../src/lake-basket.ts';
import {rng} from '../../src/world-layout.ts';

const round = (v, digits = 5) => +(+v).toFixed(digits) + 0, list = (a, digits) => a.map(v => round(v, digits));
const sample = (x, z, t) => .072 * Math.sin(.54 * x + .76 * z + 1.82 * t);
const rows = m => [0, 1, 2].flatMap(r => [0, 1, 2, 3].map(c => m.elements[c * 4 + r]));
const random = rng(7741), between = (a, b) => a + (b - a) * random(), pick = a => a[Math.floor(random() * a.length)];

// 1. The fishermen: he comes near, is greeted, crosses the stern, calls again and goes away.
const models = new Map(['pescador', 'oleiro'].map(id => {
  const spec = PORTRAITS.find(s => s.id === id), read = a => decodePortrait(new Uint8Array(publicFile(a.url).bytes), spec, a), blank = new THREE.Texture();
  return [id, new Portrait(spec, [...read(spec.full), ...read(spec.street)], blank, blank)];
}));
const JOINTS = [2, 5, 14, 25, 27];
function meet(boat, seconds, path, calls, every) {
  const group = new THREE.Group(), crew = fishingCrew(group, false, sample), frames = [], said = [];
  crew.attach({portraits: {models}}, new AbortController().signal);
  let t = 0, dt = round(1 / 60);
  for (let i = 0; t < seconds; i++) {
    dt = round(i % 5 === 3 ? 1 / 40 : 1 / 60);
    t = round(t + dt);
    const pose = boatPose(BOATS[boat], t, boat, sample), [gap, turn] = path(t), p = {x: round(pose.x + gap * Math.cos(turn)), z: round(pose.z + gap * Math.sin(turn))};
    crew.update(t, p);
    const call = calls.find(c => c.frame === i);
    if (call) said.push([i, call.errand ? Number(crew.acknowledge(boat, p, t)) : crew.greet(boat, p, t)?.line ?? '']);
    const target = crew.target(p, t), errand = crew.target(p, t, boat), f = {t, p: [p.x, p.z], call: Number(target?.id.split(':')[1] ?? -1), errand: Number(!!errand)};
    if (i % every === 0) {
      group.updateMatrixWorld(true);
      f.crew = crew.snapshot().onDeck.map(a => {
        const frame = group.children.find(o => Math.hypot(o.position.x - boatPose(BOATS[a.id], t, a.id, sample).x, o.position.z - boatPose(BOATS[a.id], t, a.id, sample).z) < 1e-6), person = frame.children[0];
        const skin = person.children.find(o => o.isSkinnedMesh), {bones, boneInverses} = skin.skeleton, back = person.matrixWorld.clone().invert(), near = a.distance < 24;
        const cord = frame.children.find(o => /linha/.test(o.name)), at = cord?.visible ? cord.geometry.attributes.position : null, v = new THREE.Vector3();
        const middle = k => { const c = [0, 1, 2].map(j => v.fromBufferAttribute(at, k + j).clone()), m = c[0].clone().add(c[1]).add(c[2]).divideScalar(3); return [m, c[0].distanceTo(m)]; };
        // Both ends of the line and both palms, in the world, and how thick it is.
        const line = at ? [0, 36, 72, 105].map(middle) : [];
        return {id: a.id, fade: round(a.fade), level: a.lod, root: list(rows(person.matrixWorld)), joints: near ? JOINTS.map(j => list(rows(back.clone().multiply(bones[j].matrixWorld).multiply(boneInverses[j])), 4)) : [],
          line: line.flatMap(([m]) => list(frame.localToWorld(m).toArray())), thick: at ? round(line[0][1]) : 0};
      });
    }
    if (f.crew || call) frames.push(f);
    else if (i % 4 === 0) frames.push(f);
  }
  return {boat, frames, said};
}
const crews = [
  meet(5, 24, t => t < 6 ? [44 - 6.6 * t, .4] : t < 9 ? [4.4, .4 + .2 * (t - 6)] : t < 15 ? [4.4 - .35 * (t - 9), 1 + .55 * (t - 9)] : [2.3 + 2.4 * (t - 15), 4.3],
    [{frame: 330}, {frame: 385}, {frame: 480, errand: true}, {frame: 700}, {frame: 900}], 15),
  meet(9, 14, t => t < 4 ? [120 - 26 * t, 2.2] : [16 - 1.25 * Math.min(t - 4, 9), 2.2 - .16 * t], [{frame: 640}, {frame: 645}], 20),
];

// 2. The basket pushed by hulls: one that passes, one that comes broadside, and three that close around it.
function pushed(ids, courses, seconds) {
  const drift = new FisherBasketDrift(), log = [];
  let t = 40;
  for (let i = 0; t < 40 + seconds; i++) {
    const dt = round(i % 7 === 2 ? 1 / 30 : 1 / 60);
    t = round(t + dt);
    const at = ids.map((id, k) => { const q = courses[k](t - 40); return q && list(q); });
    drift.step(t, dt, id => { const q = at[ids.indexOf(id)]; return q ? {x: q[0], y: 0, z: q[1], yaw: q[2], pitch: 0, roll: 0} : undefined; });
    log.push([t, dt, ...at.flatMap(q => q ?? [1e6, 0, 0]), round(drift.point.x), round(drift.point.z), round(drift.torque)]);
  }
  return {ids, scales: ids.map(vesselScale), log};
}
const pushes = [
  pushed([SKIFF], [t => [-32 + 3.1 * t, 384.6 + .2 * t, 0]], 9),
  pushed([SKIFF], [t => [-15.4 + .2 * Math.sin(t), 377 + 1.7 * t, .15 * t]], 8),
  pushed([SKIFF, 3, 6], [t => [-21 + .8 * t, 382.6, .2], t => [-10.5 - .8 * t, 383, 2.9], t => t > 1 ? [-16, 393 - 1.3 * t, .05 * t] : null], 7),
];

// 3. The basket from the lake to his back, on the cord, on the deck and in the boat of its owner.
function carried(body) {
  const group = new THREE.Group(), hero = new THREE.Group(), shape = createFisherBasket(group, harborMaterials({}, false), false, sample), log = [];
  const carrier = createCreelCarrier(group, shape, sample, () => undefined);
  if (body) for (const [name, y, z] of [['Hips', .83, .02], ['Neck', 1.42, -.21]]) { const b = new THREE.Bone(); b.name = 'mixamorig' + name; b.position.set(0, y, z); hero.add(b); }
  const post = {x: -22.5, z: 372.6}, open = (x, z) => Math.hypot(x - post.x, z - post.z) > .62;
  let t = 12, p = {x: -15.4, z: 384.2}, heading = .3;
  for (let i = 0; i < 1500; i++) {
    const dt = round(i % 6 === 1 ? 1 / 45 : 1 / 60);
    t = round(t + dt);
    const stage = i < 20 ? null : i < 120 ? 'accepted' : i < 1050 ? 'returned' : 'completed';
    const helm = i >= 620 && i < 800, swims = i < 520 || i >= 900 && i < 1050, narrow = i >= 420 && i < 470;
    if (i > 150 && i < 520) { heading = round(heading + (i < 260 ? -.004 : .006)); p = {x: round(p.x - .021), z: round(p.z - .035)}; }
    if (i === 1100) p = {x: 60, z: 384};
    if (i === 1180) p = {x: -21, z: 360};
    if (i === 900) p = {x: -21.2, z: 359.4};
    const y = round(swims ? -1.02 : i < 620 ? -.31 : .04), deck = boatPose({...BOATS[SKIFF], x: p.x, z: p.z}, t, SKIFF, sample);
    hero.position.set(p.x, y, p.z);
    hero.rotation.y = -heading;
    hero.updateMatrixWorld(true);
    const bone = name => body ? list(hero.getObjectByName('mixamorig' + name).getWorldPosition(new THREE.Vector3()).toArray()) : [];
    carrier.update(t, dt, p, stage, hero, helm ? SKIFF : null, deck, swims ? narrow ? () => false : open : undefined);
    const {location, moving, straps, tether} = carrier.diagnose(), item = group.children.find(o => o.visible && /^Cesto de junco/.test(o.name)), cord = tether && group.getObjectByName('Cabo de junco');
    const end = k => { const v = new THREE.Vector3(0, k, 0).applyMatrix4(cord.matrix.compose(cord.position, cord.quaternion, cord.scale)); return list(v.toArray(), 4); };
    log.push({t, dt, p: [p.x, y, p.z, heading], hips: bone('Hips'), neck: bone('Neck'), stage: stage ?? '', helm: helm ? list([deck.x, deck.y, deck.z, deck.yaw, deck.pitch, deck.roll], 6) : [], swims: Number(swims), narrow: Number(narrow),
      place: ['lake', 'back', 'tow', 'deck', 'stern'].indexOf(location), moving: Number(moving), straps: Number(straps), at: item ? list(item.position.toArray()) : [], turn: item ? list(item.quaternion.toArray()) : [],
      cord: cord ? [...end(.5), ...end(-.5)] : []});
  }
  // Every frame moves the original; only some are kept to be compared.
  return {post: [post.x, post.z, .62], log: log.map((r, i) => i % 7 && ![20, 120, 121, 620, 800, 900, 1050, 1100, 1180].includes(i) ? {...r, place: -2, at: [], turn: [], cord: []} : r)};
}

// 4. What he can do about it, and every sentence.
const stages = [null, 'accepted', 'returned', 'completed'], offers = [];
for (let i = 0; i < 700; i++) {
  const stage = pick(stages), aboard = random() < .5, pos = {x: round(between(-3, 3)), z: round(between(-3, 3))}, near = r => ({x: round(pos.x + between(-r, r)), z: round(pos.z + between(-r, r))});
  const deck = aboard && random() < .8 ? {...near(random() < .8 ? .8 : 2), yaw: round(between(-3, 3)), scale: pick([.5, .93, 1, 1.05])} : undefined;
  const owner = random() < .85 ? {id: 'crew:' + pick([5, 5, 5, 7]), available: true, anchor: near(6), height: .3} : null, basket = random() < .9 ? near(4) : null;
  const target = basketTarget(stage, {pos, aboard, deck, owner, basket});
  offers.push([stages.indexOf(stage), pos.x, pos.z, Number(aboard), ...deck ? [deck.x, deck.z, deck.yaw, deck.scale] : [0, 0, 0, 0], ...owner ? [Number(owner.id.slice(5)), owner.anchor.x, owner.anchor.z] : [-1, 0, 0],
    ...basket ? [basket.x, basket.z] : [1e6, 0], ['basket:help', 'basket:pick', 'basket:give'].indexOf(target?.id)]);
}
const here = {pos: {x: 0, z: 0}, aboard: false, owner: {id: 'crew:' + BASKET_OWNER, available: true, anchor: {x: 1, z: 0}, height: 0}, basket: {x: 1, z: 0}};
const words = [[null, 'help'], ['accepted', 'pick'], ['returned', 'give']].map(([stage, step]) => {
  const o = basketTarget(stage, here), r = useBasket(stage, 'basket:' + step, here);
  return [o.label, r.stage, r.speaker, r.line, String(r.seconds), basketHint(o, null, true), basketHint(o, o.id, true)];
});
const goals = [fishingLead(), basketGoal('accepted', {x: 3, z: 4}), basketGoal('returned', null)].map(g => [g.label, g.objective, g.guidance]), stern = fishingLead();

keep(new URL('../GTACore/Tests/GTACoreTests/Fixtures/fishermen.json', import.meta.url),
  JSON.stringify({joints: JOINTS, crews, pushes, carried: [carried(true), carried(false)], offers, words, goals, stern: [stern.x, stern.z]}));
