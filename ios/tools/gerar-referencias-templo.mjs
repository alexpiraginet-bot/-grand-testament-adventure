// Plays the ORIGINAL Temple phase in Node 24: court, walls, camera, galleries, heave, falls in Rapier, and the frame of the
// page itself, cut out of src/templo/main.ts and run with stand-ins for the screen. The Swift tests compare the port with it.
//   node ios/tools/gerar-referencias-templo.mjs            writes the fixtures
//   node ios/tools/gerar-referencias-templo.mjs --conferir fails if the committed fixtures no longer match src/
import {root, THREE} from './cenario/gancho.mjs';
import {readFileSync} from 'node:fs';
import {stripTypeScriptTypes} from 'node:module';
import {keep} from './cenario/conferir.mjs';
import {CHAIR, COURT, TABLE, local, rng, temploLayout, walkable} from '../../src/templo/layout.ts';
import {boomLimit, courtOrbit} from '../../src/templo/camera.ts';
import {galleries, pilgrimAt} from '../../src/templo/pilgrims.ts';
import {counter, WINDUP_S} from '../../src/templo/missions.ts';
import {HEAVE_S, createHeavePose, heaveCurve} from '../../src/templo/hero.ts';
import {TemploGame} from '../../src/templo/game.ts';
import {TemploPhysics} from '../../src/templo/physics.ts';
import {eastDoor} from '../../src/templo/east-door.ts';
import {recordMission} from '../../src/save.ts';
import {coinMesh} from '../../src/templo/scene.ts';
import {poseBody} from '../../src/portrait-pose.ts';

const ep = JSON.parse(readFileSync(new URL('src/data/templo.json', root), 'utf8')), round = v => +(+v).toFixed(5) + 0;
const layout = temploLayout(ep.nivel), random = rng(41), between = (a, b) => round(a + (b - a) * random());
const save = (name, value) => keep(new URL(`../GTACore/Tests/GTACoreTests/Fixtures/${name}`, import.meta.url), JSON.stringify(value) + '\n');

// 1. The court, where one can stand, and the camera behind him.
const court = {
  furniture: [...layout.tables, ...layout.chairs].map(f => [f.id, ...[f.x, f.z, f.yaw].map(round)]),
  goods: [...layout.stools.map(s => ({...s, yaw: 0})), ...layout.cages].map(g => [g.id, g.owner, ...[g.x, g.z, g.yaw].map(round)]),
  people: layout.people.map(p => [p.id, p.role, p.anchor ?? '', ...[p.x, p.z, p.heading, p.seated ? 1 : 0, p.model, p.palette, p.height, p.build, p.stroll?.x ?? 99, p.stroll?.z ?? 99].map(round)]),
  columns: layout.columns.map(c => [c.x, c.z, c.radius]),
};
const ground = Array.from({length: 900}, (_, i) => {
  const x = i % 3 ? between(-23, 26) : between(-4, 4), z = i % 3 ? between(-16, 16) : between(12, 26);
  return [x, z, walkable(layout, {x, z}) ? 1 : 0];
});
const views = Array.from({length: 260}, () => {
  let p;
  do p = {x: between(-22, 25), z: between(-15, 24.6)}; while (!walkable(layout, p));
  const yaw = between(-3.2, 3.2), pitch = between(-.12, .95), last = between(0, 4.5), o = courtOrbit(layout, p, yaw, pitch, 4.5, last, 1 / 60);
  return [p.x, p.z, yaw, pitch, last, round(boomLimit(layout, p, -Math.sin(yaw), Math.cos(yaw), 4.5)), ...[o.x, o.y, o.z, o.reach].map(round), o.visible ? 1 : 0];
});
const gallery = ['south', 'east'].flatMap((side, k) => galleries[side].offsets.flatMap((_, i) => [0, 7.3, 31.9, 88.8].map(t => {
  const p = pilgrimAt(side, i, t);
  return [k, i, t, ...[p.x, p.z, Math.sin(p.heading), Math.cos(p.heading), p.height, p.build, p.speed, p.stride, p.look].map(round)];
})));

// 2. The heave, on a skeleton with the names of the hero and rest poses of its own.
const tree = {Hips: '', Spine: 'Hips', Spine1: 'Spine', Spine2: 'Spine1', Neck: 'Spine2',
  ...Object.fromEntries(['Left', 'Right'].flatMap(s => [[s + 'Shoulder', 'Spine2'], [s + 'Arm', s + 'Shoulder'], [s + 'ForeArm', s + 'Arm'], [s + 'Hand', s + 'ForeArm'],
    [s + 'UpLeg', 'Hips'], [s + 'Leg', s + 'UpLeg'], [s + 'Foot', s + 'Leg']]))};
function skeleton() {
  const group = new THREE.Group(), bones = {}, chance = rng(77);
  for (const [name, parent] of Object.entries(tree)) {
    const b = bones[name] = new THREE.Bone();
    b.name = 'mixamorig' + name;
    b.quaternion.set(...[0, 0, 0].map(() => (chance() - .5) * .9), 1).normalize();
    (bones[parent] ?? group).add(b);
  }
  return {group, bones};
}
const turns = bones => Object.values(bones).flatMap(b => b.quaternion.toArray().map(round));
const heave = {bones: Object.entries(tree), rest: Object.values(skeleton().bones).flatMap(b => b.quaternion.toArray().map(v => +v.toFixed(9))), poses: []};
for (const edge of ['mesa', 'encosto', 'assento']) for (const t of [.1, .3, .5, .62, .7, .8, .95, 1.2, 1.5, 1.7]) {
  const {group, bones} = skeleton(), act = createHeavePose(group), c = heaveCurve(t);
  act.apply(c.crouch, c.lift, edge);
  heave.poses.push({edge, t, crouch: round(c.crouch), lift: round(c.lift), drop: round(act.drop), turns: turns(bones)});
}

// 3. Falls. Each one starts in a court of its own; `from` is in the frame of the piece.
const falls = [], rest = [];
const cases = [...layout.tables.flatMap((t, i) => [[0, 1.2], [-.37, -1.2], [.45, 1.2], [i % 2 ? .1 : .3, -1.2]].map(p => [t, ...p])),
  ...layout.chairs.flatMap(c => [[c, .1, -.95], [c, 0, .95]])];
for (const [f, along, across] of cases) {
  const physics = await TemploPhysics.create(layout, ep.nivel.moedas_por_mesa), from = local(f, along, across), p = physics.piece(f.id);
  if (!falls.length) {
    rest.push(...physics.coins.map(c => { const t = c.translation(); return [t.x, t.y, t.z].map(round); }));
    rest.push(...physics.pieces.map(b => { const t = b.body.translation(); return [t.x, t.y, t.z, b.body.worldCom().y].map(round); }));
  }
  const first = layout.tables.indexOf(f) * 40, mine = f.kind === 'mesa' ? physics.coins.slice(first, first + 40) : [];
  let landed = 0, loudest = 0, noise = 0, quiet = 0;
  physics.flip(f.id, from);
  for (let i = 0; i < 120 * 12; i++) {
    physics.step(1 / 120);
    for (const t of physics.thuds) if (t.kind === f.kind) { landed ||= i / 120; loudest = Math.max(loudest, t.strength); }
    physics.thuds.length = 0;
    noise = Math.max(noise, physics.coinNoise());
    if (physics.awake() > 4) quiet = (i + 1) / 120;
  }
  const t = p.body.translation(), far = mine.map(c => { const q = c.translation(); return Math.hypot(q.x - f.x, q.z - f.z); }).sort((a, b) => a - b);
  const shift = local({x: 0, z: 0, yaw: -f.yaw}, t.x - f.x, t.z - f.z);
  falls.push({id: f.id, along, across, tilt: round(physics.tilt(f.id)), shift: [round(shift.x), round(shift.z)], landed: round(landed), loudest: round(loudest),
    noise: round(noise), quiet: round(quiet), coins: far.length ? [far[4], far[20], far[35]].map(round) : []});
  physics.dispose();
}

// 4. What moves in the picture: the leaves of the door, the colours of the money, and people on their seats. The page bends the
// bones of its own residents and lowers them .42 m. The same angles bend the portraits, which the app uses; .372 m puts their soles on the floor.
const plain = () => new THREE.MeshStandardMaterial(), gate = eastDoor({ashlar: plain(), darkWood: plain()}, false);
for (let i = 0; i < 90; i++) gate.update(1 / 60, [{mode: 'leave', x: COURT.eastStop - 1, z: COURT.exit.z}]);
const leaves = ['norte', 'sul'].map(side => gate.root.getObjectByName('Folha ' + side)).map(o => [o.position.x, o.position.z, o.rotation.y].map(round));
const money = coinMesh(12, plain()), coins = Array.from({length: 12}, (_, i) => { const c = new THREE.Color(); money.getColorAt(i, c); return c.toArray().map(round); });
const portraits = JSON.parse(readFileSync(new URL('src/data/portraits.json', root), 'utf8'));
const seated = ['pescador', 'tecela'].flatMap(id => [1, .4].map(k => {
  const {rig} = portraits.find(p => p.id === id), b = rig.joints.map(() => new THREE.Bone());
  rig.joints.forEach((j, i) => { const from = rig.joints[j.parent]; if (from) b[j.parent].add(b[i]); b[i].position.set(...j.pivot.map((x, n) => x - (from?.pivot[n] ?? 0))); });
  poseBody(b, rig, {stride: 0, move: 0, time: 1.7, look: 0, greeting: 0, serve: 0, work: 1, carry: 0, talk: 0});
  b[0].position.y -= .372 * k * rig.height / 1.73;
  for (const leg of [7, 19]) [-1.45, 1.5, -.05].forEach((to, n) => { b[leg + n].rotation.x += (to - b[leg + n].rotation.x) * k; });
  b[0].updateMatrixWorld(true);
  return {id, k, places: [5, 8, 9, 10, 14, 20, 21, 22].map(j => new THREE.Vector3().setFromMatrixPosition(b[j].matrixWorld).toArray().map(round))};
}));

// 5. The frame of the page. `cut` fails when the text of the page changed, so the pieces can never be stale.
const page = readFileSync(new URL('src/templo/main.ts', root), 'utf8').replaceAll('\r\n', '\n');
function cut(from, to) {
  const a = page.indexOf(from), b = page.indexOf(to, a);
  if (a < 0 || b < 0 || page.indexOf(from, a + 1) >= 0) throw Error(`main.ts: ${from}`);
  return page.slice(a, b);
}
const code = stripTypeScriptTypes([
  cut('  const cam = {', '  const input = new Input'), cut('  const hud = $("hud")', '  $("ref").textContent'), cut('  let shownLine: string', '  $("again").addEventListener'),
  cut('  let last = performance.now(), frames', '  // warm up:'),
].join('\n').replace('async function', 'function'));

async function visit(steps) {
  const game = await TemploGame.create(ep), elements = {}, texts = [], rows = [], log = [], timers = [], seen = {}, saved = [];
  const element = id => elements[id] ??= {hidden: id !== 'act', textContent: '', style: {}, open: false, on: {}, focus() {}, blur() {}, replaceChildren() {},
    querySelector: s => element(id + ' ' + s), addEventListener(type, f) { this.on[type] = f; }, showModal() { this.open = true; }, close() { this.open = false; this.on.close(); }};
  const {group: hero, bones} = skeleton(), look = new THREE.Vector3(), camera = {position: new THREE.Vector3(), aspect: 390 / 844, lookAt: v => look.copy(v)};
  const input = {move: {x: 0, y: 0}, run: false, look: {dx: 0, dy: 0}, action: false, poll() {}, setSuspended() {}, queueAction() {},
    takeLook() { return this.look; }, takeAction() { const a = this.action; this.action = false; return a; }};
  const figure = of => ({root: {}, bones: Array.from({length: 13}, () => ({position: {}, rotation: {}})), update(p) { seen[of] = p; }});
  const door = eastDoor({ashlar: new THREE.MeshStandardMaterial(), darkWood: new THREE.MeshStandardMaterial()}, true);
  let clock = 0, drawn = {}, cues = [];
  const env = {
    THREE, COURT, WINDUP_S, HEAVE_S, WALK: 2.3, RUN: 4.4, ep, game, counter, heaveCurve, pilgrimAt, courtOrbit, recordMission, $: element, camera, hero, input, door, prefs: {sensitivity: 100, shake: true, fps: false},
    params: new Map(), origin: null, canvas: element('c'), mobile: true, templePad: () => () => null, syncTransport() {}, syncBodies() {}, neural: null, effects: null, backend: 'node',
    renderer: {render() {}}, scene: null, addEventListener() {}, document: {createElement: () => ({append() {}})}, performance: {now: () => clock}, setTimeout: (f, ms) => timers.push([clock + ms, f]),
    contacts: {mesh: {instanceMatrix: {}}, place() {}}, sun: new THREE.DirectionalLight(), sunDir: new THREE.Vector3(0, 1, 0), heave: createHeavePose(hero),
    figures: game.people.people.map(person => ({person, figure: figure(person.spot.id)})), pilgrims: [],
    actor: {root: hero, update(speed, dt, speaking) { drawn = {speed, speaking}; }}, passage: null, location: null,
    sound: {setMuted() {}, chime: final => cues.push(final ? 'word' : 'line'), thud: (s, kind) => { if (s >= .06) cues.push(kind === 'mesa' ? 'table' : 'wood'); }, coins() {}},
    LocalSaveStore: class { load() { return {episodes: {}}; } ensureProfile() { return true; } write(p) { saved.push(p); return true; } },
  };
  const page = new Function(...Object.keys(env), code + '\nreturn {frame, onEvent, pause, face, cam, state: () => ({ended, visYaw, panorama, bearing})};')(...Object.values(env));
  const word = s => { const i = texts.indexOf(s); return i < 0 ? texts.push(s) - 1 : i; };
  const onStep = game.update.bind(game);
  let frame = 0;
  game.update = (dt, action) => { const events = onStep(dt, action); for (const e of events) log.push([frame, e.type, e.id ?? e.mission ?? e.fala?.ref ?? '']); return events; };
  element('hud').hidden = false;
  for (const s of steps) {
    if (s.begin) for (const e of game.begin()) { log.push([frame, e.type, e.mission]); page.onEvent(e); }
    if (s.menu) page.pause();
    if (s.stay) element('travel').close();
    if (s.face && !element('heading').hidden) page.face();
    input.action = !!s.act;
    const travel = element('travel');
    let there = !s.to;
    for (let n = Math.round((s.s ?? 14) * 64); n > 0; n--) {
      const h = game.hero, dx = s.to ? s.to[0] - h.x : 0, dz = s.to ? s.to[1] - h.z : 0, d = Math.hypot(dx, dz), yaw = page.cam.yaw;
      if (s.to && d < .12) { there = true; break; }
      if (s.until && (s.until === 'open' ? travel.open : game.state.phase === s.until)) break;
      const c = Math.cos(yaw), k = Math.sin(yaw);
      input.move = s.to ? {x: (dx * c + dz * k) / d, y: (dx * k - dz * c) / d} : {x: s.x ?? 0, y: s.y ?? 0};
      input.run = !!s.run;
      input.look = {dx: 1.6 * (s.lx ?? 0), dy: 1.6 * (s.ly ?? 0)};
      // 64 frames a second: a step without rounding, so that a wait ends in the same frame everywhere.
      clock += 1000 / 64;
      frame++;
      for (const t of timers.splice(0)) if (t[0] <= clock + 1e-6) t[1](); else timers.push(t);
      page.frame(clock);
      if (frame % 20 && n > 1) continue;
      const st = page.state(), g = game.state, line = element('sub').hidden ? '' : element('subt').textContent + '|' + element('subc').textContent;
      rows.push({f: frame, n: [['intro', 'play', 'windup', 'line', 'done'].indexOf(g.phase), g.mission, travel.open ? travel.on && element('travel-title').textContent === ep.titulo ? 1 : 2 : 0, st.ended ? 1 : 0, hero.visible === false ? 0 : 1, drawn.speaking ? 1 : 0,
        word(element('objective').textContent), word(element('count').hidden ? '' : element('count').textContent), word(element('act').hidden ? '' : element('actt').textContent),
        word(element('heading').hidden ? '' : element('heading span').textContent), word(line)],
        h: [h.x, h.z, Math.sin(st.visYaw), Math.cos(st.visYaw), h.speed, page.cam.yaw, page.cam.pitch, hero.position.y, door.open, st.panorama].map(round),
        c: [...camera.position.toArray(), ...look.toArray()].map(round), g: element('heading').hidden ? 0 : round(st.bearing - page.cam.yaw)});
    }
    // A route that runs into something would say nothing about the phase.
    if (!there) throw Error(`step ${steps.indexOf(s)}: ${s.to} was not reached, he is at ${round(game.hero.x)}, ${round(game.hero.z)}`);
    // Everyone at the end of the step, as the page asks them to be drawn, and what was heard in it.
    s.people = game.people.people.map(p => {
      const q = seen[p.spot.id] ?? {};
      return [['home', 'away', 'watch', 'leave', 'gone'].indexOf(p.mode), ...[p.x, p.z, Math.sin(p.heading), Math.cos(p.heading), p.speed, p.stride, p.look, p.seated].map(v => +v.toFixed(3) + 0), ['idle', 'serve', 'work'].indexOf(q.gesture)];
    });
    s.cues = [...new Set(cues)].sort();
    s.tilts = [...layout.tables, ...layout.chairs].map(f => Math.round(game.physics.tilt(f.id)));
    s.end = frame;
    cues = [];
  }
  game.dispose();
  return {steps, texts, log, rows, saved: saved.map(p => [p.episodes[ep.id].missionsDone, p.episodes[ep.id].completions])};
}

// 6. A stroll without touching anything: every wall, view, text and question. Both engines rest, so all of it is exact.
const stroll = await visit([
  {s: 1}, {begin: 1, s: .5}, {s: 1.4, y: -1}, {act: 1, s: 1.6}, {act: 1, s: 1.2}, {act: 1, s: 1}, {s: .4, lx: 6, ly: -3}, {menu: 1, s: .3}, {stay: 1, s: .2}, {face: 1, s: 1.2},
  {s: 1.5, x: 1}, {s: 1, x: -1, y: .4}, {to: [0, 13.4], run: 1}, {s: .7, y: 1}, {s: 1, x: -1}, {s: 3.6}, {face: 1, s: 1}, {to: [-10, 11], run: 1}, {s: 3, x: -1, run: 1},
  {s: 2.4, lx: 9, ly: 2}, {to: [-15.4, 8.8], run: 1}, {to: [-19.6, 8.8], run: 1}, {to: [-19.9, 3], run: 1}, {s: 2.5, y: 1, run: 1, lx: -5}, {to: [-15.7, -8.7], run: 1}, {to: [-15.7, -13.5], run: 1}, {s: 2, lx: 12, ly: -5}, {to: [-5.2, -13.7], run: 1}, {to: [-5.2, -9.2], run: 1}, {face: 1, s: 1.4},
  {s: 1.6, y: 1}, {s: 1.4, x: .6, y: .6, lx: 2}, {to: [14, -4], run: 1}, {to: [20.4, -2]}, {to: [23.6, -2.2]}, {act: 1, s: .3}, {stay: 1, s: .6}, {s: 1.2, x: 1, lx: 4}, {s: 1, lx: -14}, {to: [19.5, -2], run: 1}, {s: 1},
]);

// 7. The whole passage: five tables, four seats, the word, the way out.
const by = (f, along, across) => { const p = local(f, along, across); return [round(p.x), round(p.z)]; };
const wait = f => ({s: 5, until: f});
const [t1, t2, t3, t4, t5] = layout.tables, [c1, c2, c3, c4] = layout.chairs;
const passage = await visit([
  {begin: 1, s: .3}, {to: [0, 12.2], run: 1}, {s: .4}, wait('play'),
  {to: by(t1, .2, 1.4), run: 1}, {to: by(t1, .2, 1.1)}, {act: 1, s: 2.5}, {to: [1.4, 7.6]}, {to: by(t2, -.3, 1.4), run: 1}, {to: by(t2, -.3, 1.1)}, {act: 1, s: 2.5},
  {to: [9.5, 5.5], run: 1}, {to: by(t5, 0, 1.4), run: 1}, {to: by(t5, 0, 1.1)}, {act: 1, s: 2.5}, {to: by(t4, .4, 1.5), run: 1}, {to: by(t4, .4, 1.1)}, {act: 1, s: 2.5},
  {to: [-4.5, .8], run: 1}, {to: by(t3, .1, -1.4)}, {to: by(t3, .1, -1.1)}, {act: 1, s: 2}, wait('line'), {s: .5}, wait('play'), {s: 4},
  {to: [-9.3, .4], run: 1}, {to: [-9.3, 3.4], run: 1}, {to: by(c1, 0, -3.1), run: 1}, {s: 2}, {to: by(c1, 0, -1.2)}, {act: 1, s: 2.5}, {to: by(c2, 0, -3.1), run: 1}, {s: 2}, {to: by(c2, 0, -1.2)}, {act: 1, s: 2.5},
  {to: by(c3, 0, -3.1), run: 1}, {s: 2}, {to: by(c3, 0, -1.2)}, {act: 1, s: 2.5}, {to: by(c4, 0, -3.1), run: 1}, {s: 2}, {to: by(c4, 0, -1.2)}, {act: 1, s: 2}, wait('play'),
  {to: [4, 1], run: 1}, {to: [15, 3.5], run: 1}, {s: 6}, {to: [19.5, .4], run: 1}, {s: 14, to: [24.55, -.6]}, {s: 3, until: 'open', x: 1}, {s: .2}, {stay: 1, s: .5}, {to: [19, 1.5], run: 1}, {to: [8, 4], run: 1},
  {act: 1, s: 1}, wait('done'), {s: 8, until: 'done'}, {s: 2},
]);

if (!passage.log.some(e => e[1] === 'episode-done') || passage.saved.length !== 1) throw Error('the passage did not end');
save('temple.json', {court, ground, views, gallery, heave, rest, falls, leaves, coins, seated});
save('temple-visit.json', {stroll, passage});
