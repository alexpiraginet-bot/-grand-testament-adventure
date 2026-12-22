// Runs the ORIGINAL residents in Node 24 and records what they do. The Swift tests compare the port with this file.
//   node ios/tools/gerar-referencias-pessoas.mjs            writes the fixture
//   node ios/tools/gerar-referencias-pessoas.mjs --conferir fails if the committed fixture no longer matches src/
import {root, publicFile, THREE} from './cenario/gancho.mjs';
import {readFileSync, writeFileSync} from 'node:fs';
import {crc32} from 'node:zlib';
import {decodePortrait, Portrait, PORTRAITS} from '../../src/portrait-geometry.ts';
import {PortraitActor} from '../../src/portrait-actor.ts';
import {gripBasket} from '../../src/portage-grip.ts';
import {cargoFor} from '../../src/street-cargo.ts';
import {cargoGeometry} from '../../src/portage-art.ts';
import {StreetCrowd} from '../../src/residents.ts';
import {CrowdScene} from '../../src/crowd-scene.ts';
import {VillagePhysics} from '../../src/village-physics.ts';
import {aboveStreet} from '../../src/roof-visit.ts';
import {rng} from '../../src/world-layout.ts';
import {recordedStreets, simpleStreets} from './gerar-ruas.mjs';

const target = new URL('../GTACore/Tests/GTACoreTests/Fixtures/people.json', import.meta.url);
const round = (v, digits = 7) => Number(v.toFixed(digits));
const bytes = a => new Uint8Array(a.buffer, a.byteOffset, a.byteLength);

// ---- meshes: a checksum of every decoded array, and the dyed colours of a few vertices
const blank = new THREE.Texture();
const portraits = new Map();
function mesh(spec, kind) {
  const levels = decodePortrait(new Uint8Array(publicFile(spec[kind].url).bytes), spec, spec[kind]);
  const surfaces = levels.flatMap(level => level.map(g => {
    const {position, normal, uv, skinIndex, skinWeight} = g.attributes;
    return [position.count, g.index.count, crc32(bytes(position.array)), crc32(bytes(normal.array)), crc32(bytes(uv.array)),
      crc32(bytes(skinIndex.array)), crc32(bytes(skinWeight.array)), crc32(bytes(Uint32Array.from(g.index.array)))];
  }));
  return {levels, surfaces};
}
const meshes = PORTRAITS.map(spec => {
  const street = mesh(spec, 'street'), full = mesh(spec, 'full'), [near, mid, far] = street.levels;
  const model = new Portrait(spec, [full.levels[0], near, mid, far], blank, blank);
  portraits.set(spec.id, model);
  const dyes = [0, 5, 11].map(palette => {
    const color = model.dressed(3, palette).attributes.color, n = color.count;
    return {palette, count: n, samples: Array.from({length: 24}, (_, k) => {
      const i = Math.floor(k * n / 24);
      return [i, ...[0, 1, 2].map(c => round(color.array[i * 3 + c]))];
    })};
  });
  return {id: spec.id, street: street.surfaces, full: full.surfaces, dyes};
});

// ---- poses: skinning matrices in model space, after the same sequence of updates
const GESTURES = ['idle', 'greet', 'serve', 'carry', 'work', 'pardon'];
const PURPOSES = ['vendor', 'shopper', 'traveller', 'neighbour', 'conversation', 'shore'];
const rows = m => [0, 1, 2].flatMap(r => [0, 1, 2, 3].map(c => m.elements[c * 4 + r]));
function snapshot(actor, r) {
  const root = actor.root, basket = new THREE.Matrix4(), held = cargoFor(r) !== null && gripBasket(actor, basket);
  root.updateMatrixWorld(true);
  const back = root.matrixWorld.clone().invert();
  const joints = actor.bones.map((b, j) => back.clone().multiply(b.matrixWorld).multiply(actor.skeleton.boneInverses[j]));
  return {level: actor.lod, root: rows(root.matrixWorld).map(v => round(v, 5)), joints: joints.flatMap(rows).map(v => round(v, 4)),
    basket: held ? rows(back.multiply(basket)).map(v => round(v, 5)) : null};
}
// Fields a scene may change; the rest stays as here.
const still = {x: 12.5, y: 3.25, z: -7.75, heading: .7, height: 1.71, build: 1.03, stride: 0, speed: 0, look: 0, gesture: 'idle', time: 4.3,
  phase: 1.9, lod: 0, attention: 0, purpose: 'neighbour', occupation: 2, id: 4, partner: null, deck: false, route: [{x: 0, z: 0}, {x: 1, z: 1}]};
const bump = {strength: .8, spoken: true, requested: false, dx: 1, dz: 0, side: 1, lean: 1, motion: 'wait'};
const scenes = [
  [{}], [{stride: 1.1, speed: .7, look: .3}], [{stride: 4.4, speed: .4, heading: -2.4}], [{gesture: 'serve', time: 7.7}],
  [{gesture: 'work', time: 9.1}], [{gesture: 'greet', attention: 4.1, time: 2.2, look: -.4}], [{gesture: 'greet', attention: 1.2, time: 3.9}],
  [{gesture: 'carry', time: 5}], [{purpose: 'shopper', occupation: 3, stride: 2.3, speed: .8}],
  [{purpose: 'shopper', occupation: 0, stride: 5.2, speed: .8, look: .5}],
  [{reaction: {...bump, elapsed: .2}}], [{reaction: {...bump, elapsed: 1.9, lean: -1}}], [{reaction: {...bump, elapsed: .8, spoken: false, lean: -1}, stride: .8, speed: .5}],
];
const poses = PORTRAITS.map((spec, n) => ({id: spec.id, shots: scenes.map(([change]) => {
  const actor = new PortraitActor(portraits.get(spec.id), 0), r = {...still, height: 1.56 + n * .025, ...change};
  actor.update(r, 1 / 60, 4);
  return snapshot(actor, r);
})}));

// The same person seen at changing distances, with gestures that blend into each other.
const blend = {id: 'tecela', frames: []};
{
  const actor = new PortraitActor(portraits.get('tecela'), 2), r = {...still};
  for (let i = 0; i < 150; i++) {
    const dt = i % 3 ? 1 / 60 : 1 / 45, d = i < 40 ? 5.6 - i * .04 : i < 80 ? 4 + (i - 40) * .05 : 6 + (i - 80) * .3;
    r.gesture = GESTURES[Math.floor(i / 25) % 5];
    r.attention = r.gesture === 'greet' ? 4.8 - (i - 25) / 6 : 0;
    r.speed = i % 50 < 25 ? .6 : 0;
    r.stride += r.speed * dt * 5; r.time += dt; r.look = Math.sin(i / 20) * .6; r.lod = d < 10 ? 0 : d < 23 ? 1 : 2;
    actor.update(r, dt, d);
    const s = snapshot(actor, r), pick = [0, 5, 6, 8, 13, 25, 29];
    blend.frames.push({dt, distance: round(d), gesture: GESTURES.indexOf(r.gesture), attention: r.attention, speed: r.speed, stride: r.stride,
      time: r.time, look: r.look, lod: r.lod, level: s.level, joints: pick.flatMap(j => s.joints.slice(j * 12, j * 12 + 12)).map(v => round(v, 4))});
  }
}

// ---- the basket
const baskets = ['bread', 'figs'].flatMap(kind => [0, 1, 2].map(level => {
  const {attributes: {position, normal, color}, index} = cargoGeometry(kind, level), n = position.count;
  return {kind, level, count: n, indices: index.count, order: crc32(bytes(Uint32Array.from(index.array))),
    samples: Array.from({length: 30}, (_, k) => Math.floor(k * n / 30)).map(i => [i, ...[position, normal, color].flatMap(a => [0, 1, 2].map(c => round(a.array[i * 3 + c], 6)))])};
}));

// ---- the streets, their inhabitants and what they do around a walking hero
const json = path => JSON.parse(readFileSync(new URL(path, root), 'utf8'));
const wardrobes = json('src/data/resident-assets.json');
const clothes = (Array.isArray(wardrobes) ? wardrobes : wardrobes.models).map(({id, senior, female}) => [id, Number(!!senior), Number(!!female)]);
const models = clothes.map(([id, senior, female]) => ({id, senior: !!senior, female: !!female}));
const station = s => [s.id, s.kind, s.at ?? '', s.name ?? '', ...[s.x, s.y, s.z, s.rot, s.approach.x, s.approach.z].map(v => round(v, 6)), Number(!!s.merchant), Number(!!s.canopy), s.colliders.length];
const person = r => [r.model, r.palette, r.occupation, PURPOSES.indexOf(r.purpose), r.station?.id ?? -1, r.partner ?? -1, Number(!!r.deck), r.route.length,
  ...[r.x, r.y, r.z, r.heading, r.height, r.build, r.phase, r.pace, r.stride, r.route.reduce((n, p, i) => n + (i + 1) * (p.x + 2 * p.z), 0)].map(v => round(v, 5))];
const complete = recordedStreets(json('ios/Dados/ruas.json')), simple = simpleStreets();
const roll = plan => new StreetCrowd(plan, models, true);
const towns = [['simple', simple, 9], ['complete', complete, 1]].map(([name, plan, every]) => {
  const {people} = roll(plan);
  return {name, stations: plan.market.map(station), obstacles: plan.obstacles.length, count: people.length, every, people: people.filter((_, i) => i % every === 0).map(person)};
});

const world = new VillagePhysics(complete.terrain, complete.homes, complete.exterior);
const state = r => [r.id, ...[r.x, r.z, r.y, r.heading, r.stride, r.speed, r.look].map(v => round(v, 4)), GESTURES.indexOf(r.gesture), r.lod];
function walk({name, stops, seconds, speed, level = 'light', talk = 0, friends = 0}) {
  const crowd = roll(complete), dt = 1 / 60, frames = seconds * 60, samples = [], events = [];
  crowd.setDensity(level);
  let p = {...stops[0]}, next = 1, bearing = 0, patience = 0;
  crowd.update(p, 0);
  for (let i = 1; i <= frames; i++) {
    const goal = stops[next % stops.length], gx = goal.x - p.x, gz = goal.z - p.z, d = Math.hypot(gx, gz);
    if (d < .6 || patience > 90) { next++; patience = 0; }
    if (d > .001) bearing = Math.atan2(gx, -gz);
    const vx = d > .001 ? gx / d * speed : 0, vz = d > .001 ? gz / d * speed : 0, y = world.heightAt(p.x, p.z);
    const eye = {x: p.x - Math.sin(bearing) * 4, z: p.z + Math.cos(bearing) * 4};
    // Friends follow in a row on the hero's right.
    const row = Array.from({length: friends}, (_, k) => ({x: p.x + Math.cos(bearing) * (k + 1) * .9, z: p.z + Math.sin(bearing) * (k + 1) * .9, radius: .3 + k * .1}));
    crowd.update(p, dt, row, eye);
    let q = {...p};
    if (speed) {
      const high = y > 1.5 && aboveStreet(world, p, y), step = high ? {x: vx * dt, z: vz * dt} : crowd.pass(p, vx * dt, vz * dt);
      q = world.moveBody(p, step.x, step.z, y, true, (x, z) => !high && crowd.blocks(x, z, p));
      const hit = crowd.brush(q, vx, vz, y);
      if (hit) events.push([i, 'brush', hit.id, hit.side, round(hit.strength, 4), hit.speaker, hit.line, hit.reply]);
    }
    if (talk && i % talk === 0) {
      const target = crowd.targets(q)[0];
      if (target) { crowd.greet(Number(target.id.split(':')[1])); events.push([i, 'talk', Number(target.id.split(':')[1]), 0, 0, target.label, '', '']); }
    }
    patience = Math.hypot(q.x - p.x, q.z - p.z) < .004 ? patience + 1 : 0;
    p = {x: q.x, z: q.z};
    if (i % 60 === 0 || i === 1) samples.push({frame: i, hero: [round(p.x, 4), round(p.z, 4)], near: crowd.near.map(state)});
  }
  return {name, stops: stops.map(s => [s.x, s.z]), seconds, speed, level, talk, friends, events, samples};
}
const at = i => ({x: round(complete.market[i].approach.x, 5), z: round(complete.market[i].approach.z, 5)});
const span = r => r.route.reduce((n, p, i) => n + (i ? Math.hypot(p.x - r.route[i - 1].x, p.z - r.route[i - 1].z) : 0), 0);
// The hero takes the way of somebody else, backwards, so they have to meet.
const against = (place, order) => {
  const crowd = roll(complete);
  crowd.update(place, 0);
  return crowd.near.filter(r => r.route.length > 1).sort((a, b) => span(b) - span(a))[order].route.map(p => ({x: round(p.x, 5), z: round(p.z, 5)})).reverse();
};
const homeward = {x: complete.terrain.meta.points.start[0], z: complete.terrain.meta.points.start[1]};
const pier = complete.harbor.piers[0];
const walks = [
  walk({name: 'parado no mercado', stops: [at(2), at(2)], seconds: 12, speed: 0}),
  walk({name: 'contra o fluxo do mercado', stops: against(at(2), 0), seconds: 22, speed: 1.5, talk: 170}),
  walk({name: 'correndo na rua da partida', stops: against(homeward, 1), seconds: 16, speed: 3.4, friends: 2}),
  walk({name: 'cais', stops: [{x: pier.x, z: pier.z + 9}, {x: pier.x, z: pier.z + 9}], seconds: 8, speed: 0, level: 'high'}),
];

// ---- where the hero ends up against people who stand still
const contacts = [];
{
  const crowd = roll(complete), random = rng(4403), between = (a, b) => a + (b - a) * random();
  for (const i of [2, 9, 21]) {
    crowd.update(at(i), 0);
    for (let k = 0; k < 90; k++) {
      const r = crowd.near[Math.floor(random() * Math.min(18, crowd.near.length))], a = between(0, 2 * Math.PI), d = between(.45, 1.3);
      const p = {x: round(r.x + Math.cos(a) * d), z: round(r.z + Math.sin(a) * d)};
      const dx = round((r.x - p.x) * between(.02, .4) + between(-.05, .05)), dz = round((r.z - p.z) * between(.02, .4) + between(-.05, .05));
      const s = crowd.pass(p, dx, dz), y = world.heightAt(p.x, p.z);
      const q = world.moveBody(p, s.x, s.z, y, true, (x, z) => crowd.blocks(x, z, p));
      contacts.push([i, ...[p.x, p.z, dx, dz, s.x, s.z, q.x, q.z].map(v => round(v)), Number(crowd.blocks(p.x + dx, p.z + dz, p)), Number(crowd.occupied(p.x, p.z, .3))]);
    }
  }
}

// ---- asking somebody who stands in the way to make room
const requests = [];
for (const i of [2, 40, 77, 120]) {
  const crowd = roll(complete), place = at(i), random = rng(77 + i), tries = [];
  crowd.update(place, 0);
  let offers = 0;
  for (const r of crowd.near.slice()) {
    const a = random() * 2 * Math.PI, d = .85 + random() * .8, p = {x: round(r.x + Math.cos(a) * d), z: round(r.z + Math.sin(a) * d)};
    const hero = {pos: p, heading: round(Math.atan2(r.x - p.x, p.z - r.z) + (random() - .5) * .3), height: round(r.y + .02)};
    const target = crowd.passageTarget(hero), who = target ? Number(target.id.split(':')[1]) : -1;
    const line = target && ++offers === 3 ? crowd.askPassage(who, hero) : null;
    tries.push([p.x, p.z, hero.heading, hero.height, who, line ? line.side : 0]);
    if (!line) continue;
    for (let k = 0; k < 150; k++) crowd.update(p, 1 / 60);
    tries.at(-1).push(...[crowd.people[who].x, crowd.people[who].z, crowd.people[who].heading].map(v => round(v, 4)));
  }
  requests.push({place: [place.x, place.z], tries});
}

// ---- who is drawn, with which level and basket, while the camera goes round the hero
const views = ['light', 'high'].map(level => {
  const scene = new CrowdScene(), crowd = new StreetCrowd(complete, models, level === 'light'), place = {x: round(at(2).x), z: round(at(2).z)}, frames = [];
  scene.crowd = crowd;
  // The portrait of the potter is still loading, as a slow file would be.
  for (const [id, model] of portraits) scene.portraits.models.set(id, id === 'oleiro' ? new Portrait(model.spec, [model.levels[1], ...model.levels.slice(1)], blank, blank) : model);
  for (let i = 0; i < 240; i++) {
    const a = i < 120 ? i * .02 : 3 + i * .01, p = {x: place.x + i * .01, z: place.z}, reach = i < 60 ? 2.4 : 4.4;
    const y = world.heightAt(p.x, p.z), eye = new THREE.Vector3(round(p.x - Math.sin(a) * reach), round(y + 2.4), round(p.z + Math.cos(a) * reach));
    scene.update(p, eye, world, i ? 1 / 60 : 0, []);
    if (i % 24 && i !== 121) continue;
    const seen = scene.diagnostics().agents.filter(r => r.visible).map(r => {
      const actor = scene.active.get(r.id).actor;
      return [r.id, actor.lod, actor.palette];
    });
    frames.push({frame: i, seen, cargo: scene.root.children[0].children.filter(m => m.visible).map(m => [m.name, m.count]).sort()});
  }
  return {level, place: [place.x, place.z], frames};
});

const out = {fonte: 'ios/tools/gerar-referencias-pessoas.mjs', meshes, wardrobes: clothes, poses, blend, baskets, towns, walks, contacts, requests, views};
const text = JSON.stringify(out) + '\n';
if (process.argv.includes('--conferir')) {
  if (readFileSync(target, 'utf8') !== text) { console.error('people.json is out of date: run gerar-referencias-pessoas.mjs'); process.exit(1); }
  console.log('people.json matches src/');
} else {
  writeFileSync(target, text);
  console.log('people.json', text.length, 'bytes');
}
