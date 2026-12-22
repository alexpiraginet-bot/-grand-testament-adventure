import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {Terrain, decodeHeights, type WorldMeta} from '../src/terrain.ts';
import {GALILEE, GalileeField, loadGalilee} from '../src/galilee-field.ts';
import {GALILEE_SITES} from '../src/galilee-sites.ts';

type Reference = {id:string; nome:string; ref:string; tipo:string; x:number; z:number; lon:number; lat:number};
const read = (path:string) => readFileSync(new URL('../' + path, import.meta.url));
const json = (path:string) => JSON.parse(read(path).toString());
const meta = json('public/world/galilee-r17.json');
const original = json('public/world/cafarnaum.json') as WorldMeta;
const centre = json('public/world/cafarnaum-heights.json');
const raw = read('public/' + GALILEE.url);
const makeCore = () => new Terrain(original, decodeHeights(centre));
const core = makeCore();
const field = new GalileeField(raw, core);
core.extend(field);

test('Galilee grid is a pinned little-endian field with complete 13/ Terrarium coverage', () => {
  assert.equal(raw.byteLength, meta.bytes);
  assert.equal(meta.bytes, meta.n * meta.n * 2);
  assert.equal(meta.unit, 'dm');
  assert.equal(createHash('sha256').update(raw).digest('hex'), meta.sha256);
  assert.equal(GALILEE.sha256, meta.sha256);
  assert.deepEqual([field.n, field.step, field.size], [meta.n, meta.step, meta.size]);
  assert.equal((meta.n - 1) * meta.step, meta.size);
  assert.equal(meta.core.heights_sha256, centre.sha256);
  assert.equal(meta.lake_level_m, original.lake_level_m);
  assert.deepEqual(meta.center, original.center);
  assert.equal(meta.size, original.size * 10);
  assert.equal(meta.step, original.step * 2);
  let min = Infinity, max = -Infinity, water = 0;
  for (let i = 0; i < raw.byteLength; i += 2) {
    const sample = raw.readInt16LE(i);
    min = Math.min(min, sample);
    max = Math.max(max, sample);
    if (sample < 0) water++;
  }
  assert.deepEqual([min/10, max/10], meta.relief_range_m);
  assert.equal(water, meta.water_cells);
  const lines = read(meta.sources.tiles_sha256).toString().trim().split(/\r?\n/);
  assert.equal(lines.length, meta.sources.tiles);
  const tiles = new Set(lines.map(line => {
    assert.match(line, /^[a-f0-9]{64}  13\/\d+_\d+\.png$/);
    return line.slice(66);
  }));
  for (let x = 4901; x <= 4909; x++) for (let y = 3299; y <= 3306; y++)
    assert.ok(tiles.has('13/' + x + '_' + y + '.png'));
  assert.equal(tiles.size, 72);
});

test('the extended field preserves Capernaum and closes both sides of the transition at every metre', () => {
  const base = makeCore(), r = base.size / 2, step = field.step;
  assert.equal(core.extent, field.size);
  assert.equal(core.size, base.size);
  assert.deepEqual(core.h, base.h);
  for (let x = -r; x <= r; x += base.step) for (let z = -r; z <= r; z += base.step) {
    assert.equal(field.heightAt(x,z), base.heightAt(x,z));
  }
  for (const sign of [-1, 1]) for (const horizontal of [true, false]) {
    for (let u = -r; u <= r; u++) {
      const sample = (d:number) => horizontal ? core.heightAt(u, sign*(r+d)) : core.heightAt(sign*(r+d), u);
      assert.ok(Math.abs(sample(1e-5) - sample(0)) < 1e-5);
      assert.ok(Math.abs(sample(step - 1e-5) - sample(step)) < 1e-5);
      assert.ok(Math.abs(sample(step / 2) - (sample(0) + sample(step)) / 2) < 1e-7);
    }
  }
  const edge = field.size / 2;
  for (const sx of [-1, 1]) for (const sz of [-1, 1]) {
    assert.equal(field.heightAt(sx*edge,sz*edge), field.heightAt(2*sx*edge,2*sz*edge));
    assert.ok(Math.abs(field.heightAt(sx*(r+1e-5),sz*(r+1e-5)) - base.heightAt(sx*r,sz*r)) < 1e-5);
  }
  assert.ok(core.inside(edge-60, 0, 60));
  assert.ok(!core.inside(edge-59, 0, 60));
});

test('regional destinations keep the BLIVRE names and projected geocodes separate from market positions', () => {
  const names = new Map([
    ['Cafarnaum','Mark.2.1'], ['Corazim','Matt.11.21'], ['Betsaida','Luke.9.10'],
    ['Magdala','Matt.15.39'], ['Tibérias','John.6.23'], ['Genesaré','Luke.5.1'], ['mar da Galileia','Mark.1.16'],
  ]);
  const places = meta.places as Reference[];
  assert.equal(places.length, names.size);
  assert.equal(new Set(places.map(p => p.nome)).size, names.size);
  assert.equal(meta.sources.inputs['fontes/blivre/porbr2018_vpl.zip'], json('src/data/biblia-cronologica.json').origem.texto_sha256);
  const rad = Math.PI / 180;
  const factor = Math.cos(rad * original.center.lat) * 40075016.686 / (2 * Math.PI);
  const mercY = (lat:number) => Math.asinh(Math.tan(rad * lat));
  for (const p of places) {
    assert.equal(names.get(p.nome), p.ref);
    assert.ok(Math.abs((p.lon - original.center.lon) * rad * factor - p.x) <= .05);
    assert.ok(Math.abs((mercY(original.center.lat) - mercY(p.lat)) * factor - p.z) <= .05);
    assert.ok(core.inside(p.x, p.z, 60));
    assert.equal(core.heightAt(p.x, p.z) < 0, p.tipo === 'w');
  }
  for (const site of GALILEE_SITES) {
    const ref = places.find(p => p.nome === site.name);
    assert.ok(ref);
    assert.deepEqual([site.x,site.z], [ref.x,ref.z]);
    assert.ok(core.heightAt(site.square.x,site.square.z) > 0);
  }
});

test('the dry grid has a continuous route from Capernaum to each market, and the lake stays open to the south', () => {
  // A terrain connectivity test, independent of roads, vegetation and buildings.
  const {n, h, step} = field;
  const at = (x:number,z:number) => Math.round(z/step+n/2-.5)*n + Math.round(x/step+n/2-.5);
  const reached = new Uint8Array(h.length), queue = new Uint32Array(h.length);
  let inUse = 0;
  function visit(k:number, from:number) {
    if (!reached[k] && h[k] > .55 && Math.abs(h[k] - h[from]) <= .35 * step) {
      reached[k] = 1;
      queue[inUse++] = k;
    }
  }
  visit(at(0,0), at(0,0));
  for (let i = 0; i < inUse; i++) {
    const k = queue[i], x = k % n;
    if (x > 0) visit(k-1,k);
    if (x + 1 < n) visit(k+1,k);
    if (k >= n) visit(k-n,k);
    if (k + n < h.length) visit(k+n,k);
  }
  for (const {square, name} of GALILEE_SITES) assert.equal(reached[at(square.x,square.z)], 1, name);
  for (let z = 1500; z <= field.size / 2; z += step) assert.ok(field.heightAt(1400,z) <= -.5);
  assert.equal(field.heightAt(1400,field.size / 2), -9);
});

test('field decoder handles non-aligned subarrays and rejects malformed or incorrectly sized inputs', () => {
  assert.throws(() => new GalileeField(raw.subarray(2),core), /length/);
  const other = new Terrain({...original, step:24}, decodeHeights(centre));
  assert.throws(() => new GalileeField(raw,other), /grid/);
  const padded = new Uint8Array(raw.byteLength + 2);
  padded.set(raw,1);
  const decoded = new GalileeField(padded.subarray(1,1+raw.length),core);
  assert.equal(decoded.h[0], Math.fround(raw.readInt16LE(0)/10));
  assert.deepEqual(decoded.h,field.h);
});

test('the loader verifies the response before use and never publishes corrupt or cancelled work', async t => {
  const source = Uint8Array.from(raw);
  let fake = () => new Response(source);
  const mock = t.mock.method(globalThis, 'fetch', async (url:string, options:RequestInit) => {
    assert.ok(url.endsWith(GALILEE.url));
    assert.ok(options.signal instanceof AbortSignal);
    return fake();
  });
  const local = makeCore();
  const valid = await loadGalilee(local);
  assert.deepEqual(valid.h,field.h);
  const cancelled = AbortSignal.abort();
  await assert.rejects(loadGalilee(local, cancelled), {name:'AbortError'});
  assert.equal(mock.mock.callCount(),1);
  fake = () => new Response(null,{status:404});
  await assert.rejects(loadGalilee(local), /HTTP 404/);
  fake = () => new Response(source.subarray(1));
  await assert.rejects(loadGalilee(local), /Unexpected asset size/);
  source[3] ^= 1;
  fake = () => new Response(source);
  await assert.rejects(loadGalilee(local), /integrity/);
  assert.equal(local.region,undefined);
});
