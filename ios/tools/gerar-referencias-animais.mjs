// Measures the ORIGINAL drawing of the private hen and donkey: how far the skin reaches in both clips, the hand on the neck and
// the pad. Only measures are written, nothing of the meshes. Needs ios/PrivateAssets (importar-animais.mjs); without them it stops.
//   node ios/tools/gerar-referencias-animais.mjs            writes the fixture
//   node ios/tools/gerar-referencias-animais.mjs --conferir fails if the committed fixture no longer matches src/
import {root, THREE} from './cenario/gancho.mjs';
import {existsSync, readFileSync} from 'node:fs';
import {GLTFLoader} from 'three/addons/loaders/GLTFLoader.js';
import {keep} from './cenario/conferir.mjs';
import {createNuzzle} from '../../src/donkey-nuzzle.ts';
import {donkeyPad} from '../../src/donkey-pad.ts';

const file = name => new URL(`ios/PrivateAssets/${name}-1024.glb`, root), list = v => v.map(x => +x.toFixed(5));
if (!['galinha', 'jumento'].every(n => existsSync(file(n)))) { console.log('Sem as malhas privadas: nada a medir.'); process.exit(0); }

/** Without its pictures, which Node cannot open. */
async function load(name) {
  const raw = readFileSync(file(name)), n = raw.readUInt32LE(12), doc = JSON.parse(raw.toString('utf8', 20, 20 + n));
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

const hen = await load('galinha'), donkey = await load('jumento'), clips = [];
for (const [a, kind, name, times] of [[hen, 'chicken', 'bird-walk-inplace-r8-r2', [0, .21, .55]], [donkey, 'donkey', 'donkey-walk-inplace-r8', [.1, .44, .83]], [donkey, 'donkey', 'donkey-idle-r8', [0, .7, 1.9]]])
  for (const t of times) { play(a, name, t); clips.push({kind, walks: name.includes('walk'), t, reach: reach(a.mesh)}); }

const nuzzle = createNuzzle(donkey.place, donkey.scene), touches = [];
for (const side of [-1, 1]) for (const [t, scale] of [[.3, 1], [1, 1], [1.7, 1], [2.4, .6], [3.2, 1]]) {
  nuzzle.restore(); play(donkey, 'donkey-idle-r8', t);
  const {point, normal} = nuzzle.apply(side, t, scale);
  touches.push({side, t, scale, palm: list([...point, ...normal]), reach: reach(donkey.mesh)});
}
nuzzle.restore(); play(donkey, 'donkey-idle-r8', .7);

const pad = donkeyPad(donkey.place, donkey.scene), cloth = pad.group.children[0], {attributes, index} = cloth.geometry, lifts = [];
donkey.place.updateMatrixWorld(true);
for (const lift of [0, .3, .5, 1]) { pad.update(undefined, lift); lifts.push({lift, reach: reach(cloth), grip: list([...pad.seat, ...pad.leftHand, ...pad.rightKnee])}); }
const {data} = cloth.material.map.image, sums = [0, 0, 0, 0];
data.forEach((v, i) => { sums[i % 4] += v; });
keep(new URL('../GTACore/Tests/GTACoreTests/Fixtures/fauna-measures.json', import.meta.url), JSON.stringify({fonte: 'ios/tools/gerar-referencias-animais.mjs', clips, touches,
  pad: {vertices: attributes.position.count, indices: index.count, shade: +attributes.color.array.reduce((n, v, i) => i % 3 ? n : n + v, 0).toFixed(3), lifts, image: sums}}).replaceAll('},{', '},\n{') + '\n');
