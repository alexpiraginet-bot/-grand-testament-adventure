// Runs the ORIGINAL residents in Node 24 and records what they do. The Swift tests compare the port with this file.
//   node ios/tools/gerar-referencias-pessoas.mjs            writes the fixture
//   node ios/tools/gerar-referencias-pessoas.mjs --conferir fails if the committed fixture no longer matches src/
import {root, publicFile, THREE} from './cenario/gancho.mjs';
import {readFileSync, writeFileSync} from 'node:fs';
import {crc32} from 'node:zlib';
import {decodePortrait, Portrait, PORTRAITS} from '../../src/portrait-geometry.ts';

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

const out = {fonte: 'ios/tools/gerar-referencias-pessoas.mjs', meshes};
const text = JSON.stringify(out) + '\n';
if (process.argv.includes('--conferir')) {
  if (readFileSync(target, 'utf8') !== text) { console.error('people.json is out of date: run gerar-referencias-pessoas.mjs'); process.exit(1); }
  console.log('people.json matches src/');
} else {
  writeFileSync(target, text);
  console.log('people.json', text.length, 'bytes');
}
