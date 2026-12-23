// Measures the ORIGINAL drawing of the private hen and donkey: how far the skin reaches in both clips, the hand of the private
// hero on the neck, and the pad. Only measures are written, nothing of the meshes. Needs ios/PrivateAssets (importar-animais.mjs, importar-heroi.mjs); without them it stops.
//   node ios/tools/gerar-referencias-animais.mjs            writes the fixture
//   node ios/tools/gerar-referencias-animais.mjs --conferir fails if the committed fixture no longer matches src/
import {root, THREE} from './cenario/gancho.mjs';
import {existsSync, readFileSync} from 'node:fs';
import {GLTFLoader} from 'three/addons/loaders/GLTFLoader.js';
import {keep} from './cenario/conferir.mjs';
import {createNuzzle} from '../../src/donkey-nuzzle.ts';
import {donkeyPad} from '../../src/donkey-pad.ts';
import {createPatPose} from '../../src/pat-pose.ts';
import {createRiderPose} from '../../src/rider-pose.ts';
import {riderApproach, riderTransfer} from '../../src/rider-transfer.ts';
import {requireHero} from '../../src/character-quality.ts';

const file = name => new URL(`ios/PrivateAssets/${name}-1024.glb`, root), hero = new URL('ios/oficina-privada/molde/heroi.glb', root), list = v => v.map(x => +x.toFixed(5));
if (![file('galinha'), file('jumento'), hero].every(f => existsSync(f))) { console.log('Sem as malhas privadas: nada a medir.'); process.exit(0); }

/** Without its pictures, which Node cannot open. */
async function load(from) {
  const raw = readFileSync(from), n = raw.readUInt32LE(12), doc = JSON.parse(raw.toString('utf8', 20, 20 + n));
  for (const mesh of doc.meshes) for (const p of mesh.primitives) delete p.material;
  for (const key of ['images', 'textures', 'samplers', 'materials', 'extensionsRequired', 'extensionsUsed']) delete doc[key];
  raw.fill(32, 20, 20 + n); raw.write(JSON.stringify(doc), 20);
  const {scene, animations} = await new GLTFLoader().parseAsync(new Uint8Array(raw).buffer, ''), place = new THREE.Group();
  place.add(scene);
  return {place, scene, animations, mixer: new THREE.AnimationMixer(scene), mesh: scene.getObjectByProperty('isSkinnedMesh', true)};
}
function play({place, mixer, animations}, name, t) {
  mixer.stopAllAction(); mixer.clipAction(THREE.AnimationClip.findByName(animations, name)).reset().play(); mixer.setTime(t); place.updateMatrixWorld(true);
}
/** Lowest, highest and middle point. */
function reach(mesh) {
  const low = new THREE.Vector3(Infinity, Infinity, Infinity), high = low.clone().negate(), sum = new THREE.Vector3(), p = new THREE.Vector3(), n = mesh.geometry.attributes.position.count;
  for (let i = 0; i < n; i++) { mesh.getVertexPosition(i, p).applyMatrix4(mesh.matrixWorld); low.min(p); high.max(p); sum.add(p); }
  return list([...low, ...high, ...sum.divideScalar(n)]);
}

const hen = await load(file('galinha')), donkey = await load(file('jumento')), clips = [];
for (const [a, kind, name, times] of [[hen, 'chicken', 'bird-walk-inplace-r8-r2', [0, .21, .55]], [donkey, 'donkey', 'donkey-walk-inplace-r8', [.1, .44, .83]], [donkey, 'donkey', 'donkey-idle-r8', [0, .7, 1.9]]])
  for (const t of times) { play(a, name, t); clips.push({kind, walks: name.includes('walk'), t, reach: reach(a.mesh)}); }

const nuzzle = createNuzzle(donkey.place, donkey.scene), touches = [];
for (const side of [-1, 1]) for (const [t, scale] of [[.3, 1], [1, 1], [1.7, 1], [2.4, .6], [3.2, 1]]) {
  nuzzle.restore(); play(donkey, 'donkey-idle-r8', t);
  const {point, normal} = nuzzle.apply(side, t, scale);
  touches.push({side, t, scale, palm: list([...point, ...normal]), reach: reach(donkey.mesh)});
}
nuzzle.restore(); play(donkey, 'donkey-idle-r8', .7);

// The hand lands, strokes, and lets go while he walks off sideways or backwards. Three calls of three.js show the goals on their way
// to the bones: where the head is, every turn of the body (yaw, pitch, roll) and the way from the shoulder to the wrist.
const {root: body} = requireHero(await load(hero)), pose = createPatPose(body), rider = createRiderPose(body), hands = [];
if (!pose.available || !rider.available) throw Error('The hero has no hand for this');
const joints = ['Hips', 'Head', ...['Left', 'Right'].flatMap(s => ['ForeArm', 'Hand', 'HandIndex3', 'HandThumb3', 'Leg', 'Foot', 'ToeBase'].map(n => s + n))].map(n => body.getObjectByName('mixamorig' + n) ?? body.getObjectByName('mixamorig:' + n));
/** Where these bones are in the world. */
const places = () => list(joints.flatMap(b => [...new THREE.Vector3().setFromMatrixPosition(b.matrixWorld)]));
let seen;
const spy = (type, name, note) => { const own = type.prototype[name]; type.prototype[name] = function (...a) { note?.(this, ...a); return own.apply(this, a); }; };
const own = THREE.Bone.prototype.getWorldPosition;
THREE.Bone.prototype.getWorldPosition = function (out) { own.call(this, out); if (seen) seen.head ??= [...out.clone().applyMatrix4(body.matrixWorld.clone().invert())]; return out; };
spy(THREE.Quaternion, 'setFromAxisAngle', (q, axis, angle) => { if (seen && !seen.wrist) seen.turns.push(angle); });
spy(THREE.Vector3, 'subVectors', (v, a) => { if (seen) seen.wrist ??= [...a]; });
for (const [side, away] of [[1, [.12, .02]], [1, [-.1, .08]], [-1, [-.1, .07]]]) for (let i = 1; i <= 24; i++) {
  const t = +(Math.min(i, 16) * .14).toFixed(2), scale = +Math.min(1, 1 - (i - 16) / 9).toFixed(6), k = Math.max(0, i - 16) / 8;
  const palm = [-6.4 + .04 * side, 1.02 + .04 * Math.sin(i), 2.45 + .03 * Math.cos(i)].map(x => +x.toFixed(4)), normal = [-side * .97, .1, .2];
  pose.restore();
  body.position.set(-6.4 + away[0] * k, .1, 3.01 + away[1] * k); body.rotation.y = .1 * side; body.updateMatrixWorld(true);
  seen = {turns: []};
  if (!pose.apply(side, t, {point: new THREE.Vector3(...palm), normal: new THREE.Vector3(...normal)}, scale)) throw Error('No pose');
  hands.push({side, t, scale, hero: [...body.position, body.rotation.y].map(x => +x.toFixed(6)), palm: [...palm, ...normal], head: list(seen.head), wrist: list(seen.wrist), turns: list(seen.turns), bones: places()});
  seen = null;
}

const pad = donkeyPad(donkey.place, donkey.scene), cloth = pad.group.children[0], {attributes, index} = cloth.geometry, lifts = [];
donkey.place.updateMatrixWorld(true);
for (const lift of [0, .3, .5, 1]) { pad.update(undefined, lift); lifts.push({lift, reach: reach(cloth), grip: list([...pad.seat, ...pad.leftHand, ...pad.rightKnee])}); }

// On its back: from the street to the saddle on both sides, then riding at a walk, at a trot and backwards with the reins to one side.
pose.restore();
const heroMesh = body.getObjectByProperty('isSkinnedMesh', true), rides = [];
donkey.place.position.set(3, 1.2, -4);
for (const [side, scale, steps] of [[1, 1, [.04, .2, .33, .5, .62, .75, .9]], [-1, .87, [.07, .3, .45, .57, .7, .85]], [1, 1.15, [1, 1, 1, 1]], [-1, 1, [1, 1]]]) {
  donkey.place.rotation.set(.05, -.7, side * .06, 'YXZ'); donkey.place.scale.setScalar(scale); donkey.place.updateMatrixWorld(true);
  const foot = new THREE.Vector3(side * .74, 0, .05).applyMatrix4(donkey.place.matrixWorld), {origin} = riderApproach(donkey.place, foot);
  rider.apply(0, null);
  steps.forEach((mount, i) => {
    rider.restore();
    body.position.copy(foot); body.rotation.set(0, .3, 0); body.updateMatrixWorld(true);
    const lift = THREE.MathUtils.smoothstep(mount, .46, .645), climbs = mount < 1, gait = climbs ? [0, 0, 0, 0] : [[.13, .9, .4, 0], [.38, 1.6, .9, .7], [.71, 2.2, -1.9, 1], [.9, -.4, .3, 0]][i];
    pad.update(undefined, lift);
    const [phase, speed, turn, trot] = gait, transfer = climbs ? riderTransfer(mount, side, origin, pad, scale) : undefined;
    if (!rider.apply(1 / 60, {anchor: donkey.place, points: pad, mount, phase, speed, turn, trot, transfer})) throw Error('He does not sit');
    rides.push({side, scale, bank: side * .06, mount, gait, foot: list([...foot]), place: list([...body.position, ...body.quaternion]), bones: places(), pad: list(['seat', 'leftHand', 'rightHand', 'leftKnee', 'rightKnee'].flatMap(k => [...pad[k]])), moved: rider.diagnostics().clothVertices, reach: reach(heroMesh)});
  });
}
rider.restore();
const {data} = cloth.material.map.image, sums = [0, 0, 0, 0];
data.forEach((v, i) => { sums[i % 4] += v; });
keep(new URL('../GTACore/Tests/GTACoreTests/Fixtures/fauna-measures.json', import.meta.url), JSON.stringify({fonte: 'ios/tools/gerar-referencias-animais.mjs', clips, touches, hands, rides,
  pad: {vertices: attributes.position.count, indices: index.count, shade: +attributes.color.array.reduce((n, v, i) => i % 3 ? n : n + v, 0).toFixed(3), lifts, image: sums}}).replaceAll('},{', '},\n{') + '\n');
