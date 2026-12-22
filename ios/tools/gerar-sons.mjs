// The sounds of the ORIGINAL in Node 24: its synthesised effects go to one file, its tables to Swift, and a long scripted
// walk records every sound it starts. The Swift tests compare the port with that record.
//   node ios/tools/gerar-sons.mjs            writes the three files
//   node ios/tools/gerar-sons.mjs --conferir fails if a committed file no longer matches src/
import './cenario/gancho.mjs';
import {keep} from './cenario/conferir.mjs';
import {readFileSync, writeFileSync} from 'node:fs';

// The clock and the buffers of the browser, without the audio.
globalThis.window = {fetch: globalThis.fetch, AudioContext: class {}};
class Param { value = 1; setValueAtTime(v) { this.value = v; } linearRampToValueAtTime() {} setTargetAtTime(v) { this.value = v; } cancelScheduledValues() {} }
const played = [];
class Context {
  state = 'running'; currentTime = 0; sampleRate = 48000; destination = {};
  listener = {positionX: new Param(), positionY: new Param(), positionZ: new Param(), forwardX: new Param(), forwardY: new Param(), forwardZ: new Param(), upX: new Param(), upY: new Param(), upZ: new Param()};
  createBuffer(_, length, rate) { const data = new Float32Array(length); return {length, duration: length / rate, numberOfChannels: 1, getChannelData: () => data}; }
  createGain() { return {gain: new Param(), connect(to) { this.to = to; }, disconnect() {}}; }
  createStereoPanner() { return {pan: new Param(), isPan: true, connect() {}, disconnect() {}}; }
  createPanner() { return {positionX: new Param(), positionY: new Param(), positionZ: new Param(), connect() {}, disconnect() {}}; }
  createBufferSource() {
    return {playbackRate: new Param(), connect(to) { this.gain = to; }, disconnect() {}, stop() {},
      start(at, offset = 0, duration) { played.push({buffer: this.buffer, at, offset, duration, rate: this.playbackRate.value, node: this.gain, gain: this.gain.gain.value, pan: this.gain.to?.isPan ? this.gain.to.pan.value : null}); }};
  }
}
const {TownAudio} = await import('../../src/town-audio.ts'), {bakeFoley, FOLEY_RATE} = await import('../../src/foley.ts');
const {VILLAGE_CUES, VILLAGE_TAPE} = await import('../../src/foley-atlas.ts'), {streetAtlas, streetScript} = await import('../../src/street-voice-bank.ts');
const {FaunaAudio} = await import('../../src/fauna-audio.ts'), {faunaAudioManifest} = await import('../../src/fauna-audio-manifest.ts');
const {rng} = await import('../../src/world-layout.ts');
// One throw of the net in a few frames: from which frame on it is in each phase. The third way misses the shoal.
const NET = [[2, 'throw'], [8, 'wait'], [14, 'strike'], [17, 'full'], [19, 'haul']], netAt = (way, f) => way ? NET.findLast(([from, phase]) => f >= from && !(way === 2 && phase === 'full'))?.[1] ?? 'idle' : 'idle';

const kinds = readFileSync(new URL('../../src/foley.ts', import.meta.url), 'utf8').match(/const durations=\{([\s\S]*?)\};/)[1].match(/\w+(?=:)/g);
const outputs = [], round = v => +v.toFixed(6);

// 1. Effects without a recording, in one mono file of 24 kHz.
const parts = [], effects = {};
let length = 0;
for (const kind of kinds) if (!VILLAGE_CUES[kind]) {
  const data = bakeFoley(kind);
  effects[kind] = [length, data.length];
  parts.push(data); length += data.length;
}
const wav = Buffer.alloc(44 + length * 2);
wav.write('RIFF', 0); wav.writeUInt32LE(36 + length * 2, 4); wav.write('WAVEfmt ', 8); wav.writeUInt32LE(16, 16); wav.writeUInt16LE(1, 20); wav.writeUInt16LE(1, 22);
wav.writeUInt32LE(FOLEY_RATE, 24); wav.writeUInt32LE(FOLEY_RATE * 2, 28); wav.writeUInt16LE(2, 32); wav.writeUInt16LE(16, 34); wav.write('data', 36); wav.writeUInt32LE(length * 2, 40);
let at = 44;
for (const data of parts) for (const v of data) { wav.writeInt16LE(Math.round(Math.max(-1, Math.min(1, v)) * 32767), at); at += 2; }
outputs.push(['../Dados/efeitos.wav', wav]);

// 2. The tables.
const swift = v => Array.isArray(v) ? '[' + v.map(swift).join(', ') + ']' : typeof v === 'string' ? JSON.stringify(v) : String(v);
const table = (list, line) => '[\n' + list.map(x => '        ' + line(x) + ',\n').join('') + '    ]';
outputs.push(['../GTACore/Sources/GTACore/Sound/SoundTables.swift', Buffer.from(`// Written by ios/tools/gerar-sons.mjs from src/foley-atlas.ts, src/street-voice-bank.ts and src/fauna-audio-manifest.ts. Do not edit.

/// The materials and gestures that make a sound.
public enum Foley: String, CaseIterable, Sendable {
    case ${kinds.map(k => k).join(', ').replace(/(.{100,130}?), /g, '$1,\n         ')}
}

public enum SoundTables {
    public static let tapeFile = ${swift(VILLAGE_TAPE.file)}, voiceFile = ${swift(streetAtlas.file.split('/').pop())}
    public static let rate = ${FOLEY_RATE}.0
    /// First sample and length of each take in the recording of the village.
    static let tape: [Foley: [[Int]]] = ${table(Object.entries(VILLAGE_CUES), ([k, v]) => `.${k}: ${swift(v)}`)}
    /// First sample and length in efeitos.wav.
    static let effects: [Foley: [Int]] = ${table(Object.entries(effects), ([k, v]) => `.${k}: ${swift(v)}`)}
    /// Start and length in seconds, then level.
    static let voices: [String: [Double]] = ${table(Object.entries(streetAtlas.clips), ([k, v]) => `${swift(k)}: ${swift(v)}`)}
    /// The line that each voice says.
    static let script: [String: String] = ${table(Object.entries(streetScript), ([k, v]) => `${swift(k)}: ${swift(v)}`)}
    static let nature: [NatureClip] = ${table(faunaAudioManifest(), c => `NatureClip(kind: .${c.kind}, gain: ${c.gain}, radius: ${c.radius}${c.interval ? `, interval: ${c.interval}` : ''}${c.takes ? `, takes: ${swift(c.takes)}` : ''})`)}
}
`)]);

// 3. A scripted walk. Each block keeps one way of moving; both versions derive the frames from the same numbers.
const random = rng(4417), pick = list => list[Math.floor(random() * list.length)], ctx = new Context(), town = new TownAudio(ctx, ctx.createGain());
const mat = {id: 3, fixtures: [{kind: 'mat', x: 1, z: .5}], plan: {x: 0, z: 0, rot: .3}};
const deeds = ['station:4', 'door:2', 'water:1', 'shore:fill', 'grain:1', 'mill:1', 'oven:1', 'lamp:1', 'mat:1', 'gift:4', 'basket:pick', 'basket:give', 'animal:0grain:a', 'animal:2pat:a',
  'stride:catch', 'ride:knock', 'ride:splash', 'work:take-prop', 'work:toss', 'work:land', 'work:crack', 'work:sweep-1', 'work:down'];
const blocks = [], names = new Map(), stations = ['potter', 'well', 'fish', 'grains', 'seat', 'fruit', 'bakery'];
let walk = 0, stroke = 0, casts = 0;
// The recording is in memory before the first step.
town.tape.start();
for (let k = 0; k < 400 && !town.stats.field.ready; k++) await new Promise(r => setTimeout(r, 5));
if (!town.stats.field.ready) throw Error('Sem a gravação: ' + town.stats.field.error);
const people = Array.from({length: 9}, (_, i) => ({id: i, x: round((random() - .5) * 16), z: round((random() - .5) * 16), stride: round(random() * 6), station: i % 3 ? null : {kind: stations[i % 7]}}));
const cast = people.map(p => ({...p, station: p.station?.kind ?? ''}));
for (let b = 0; b < 170; b++) {
  const mode = pick(['ground', 'ground', 'ground', 'wade', 'swim', 'jump', 'climb', 'grab', 'stop']), wet = mode === 'wade' || mode === 'swim';
  const block = {frames: 20 + Math.floor(random() * 40), dt: pick([.016667, .016667, .033, .008]), x: round((random() - .5) * 6), z: round((random() - .5) * 6), yaw: round(random() * 6.3), heading: round(random() * 6.3),
    speed: mode === 'stop' ? 0 : mode === 'swim' ? round(1 + random()) : round(random() * 5.2), height: wet ? round(-.2 - random()) : round(random() * 1.4), deck: !wet && random() < .2, inside: wet ? 0 : pick([0, 0, 0, 1, 2]),
    night: random() < .3, talk: random() < .2, wet, swim: mode === 'swim' ? round(.5 + random() * .5) : 0, depth: mode === 'swim' ? 1 : mode === 'wade' ? round(random() * .8) : 0, air: mode === 'jump', climb: mode === 'climb', stone: random() < .5,
    // One impulse at one frame: 1 leap, 2 land, 3 splash, 4 bump, 5 rung, 6 grab.
    impulse: mode === 'jump' ? 1 : mode === 'climb' ? 5 : mode === 'grab' ? 6 : wet ? pick([0, 3]) : pick([0, 2, 4]), when: Math.floor(random() * 12), force: round(random()), side: random() < .5 ? 1 : -1,
    crowd: random() < .6 ? 9 : 0, gait: round(random() * 1.6), deed: random() < .45 ? pick(deeds) : '', service: pick([...stations, 'jar', 'pier', '']), coins: pick([0, 0, 1, -2]), skip: random() < .1 ? round(random()) : 0, net: b % 4 ? 0 : 1 + b / 4 % 2, sounds: []};
  if (block.net) casts++;
  for (let f = 0; f < block.frames; f++) {
    ctx.currentTime += block.dt;
    walk += block.dt * Math.min(2.1, Math.max(.55, block.speed / 2.5)); stroke += block.dt * 5;
    for (const p of people) { p.stride += block.dt * block.gait * 4.2; p.speed = block.gait * (p.id % 2 ? 1 : .2); }
    const hit = f === block.when ? block.impulse : 0, mix = {x: block.x, z: block.z, yaw: block.yaw, heading: block.heading, speed: block.speed, height: block.height, walkTime: walk, deck: block.deck,
      inside: [null, true, mat][block.inside], night: block.night, dialogue: block.talk, fishing: {phase: netAt(block.net, f), casts: block.net && f < 2 ? casts - 1 : casts, elapsed: f < 2 ? 0 : (f - 2) * block.dt}, people: people.slice(0, block.crowd), traversal: {wet: block.wet, airborne: block.air, swim: block.swim, stroke, depth: block.depth,
        land: hit === 2 ? block.force : 0, splash: hit === 3 ? block.force : 0, leap: hit === 1, bump: hit === 4 ? block.force * block.side : 0, grabbed: hit === 6, climbing: block.climb, stone: block.stone, rung: hit === 5 ? block.side : 0, terrace: false}};
    if (f === 5 && block.deed) town.action(block.deed, block.service || undefined, block.coins);
    if (f === 7 && block.skip) town.skip(block.skip, block.side * .4);
    town.world(block.dt, mix);
    for (const [kind, buffer] of town.samples) names.set(buffer, kinds.indexOf(kind));
    for (const p of played.splice(0)) block.sounds.push([f, names.get(p.buffer) ?? -1, Math.round(p.offset * FOLEY_RATE), round(p.gain), round(p.rate), p.pan === null ? 9 : round(p.pan), round(p.at - ctx.currentTime)]);
  }
  blocks.push(block);
}

// Birds and water: when each recording starts, how loud and for how long.
const habitats = Array.from({length: 7}, (_, i) => ({id: `${i % 2 ? 'shore' : 'grove'}-${i}`, kind: i % 2 ? 'lake' : 'birds', x: round((random() - .5) * 90), y: 1, z: round((random() - .5) * 90), radius: i % 2 ? 40 : 48}));
const air = new Context(), nature = new FaunaAudio(air, air.createGain(), faunaAudioManifest(), {habitats, document: null}), lengths = {birds: 7.02, lake: 7.56};
nature.enable();
for (const [id, s] of Object.entries(lengths)) nature.cache.set(id, {...air.createBuffer(1, Math.round(s * 1000), 1000), id});
const starts = [];
for (let i = 0; i < 1500; i++) {
  air.currentTime += .1;
  nature.update(.1, {x: i * .03 - 20, y: 1.5, z: 6, yaw: 0}, []);
  for (const v of nature.voices) if (!v.seen) { v.seen = true; starts.push([i, habitats.findIndex(h => 'habitat:' + h.id === v.emitterId), round(v.level), round(v.until - air.currentTime)]); }
  played.length = 0;
}
outputs.push(['../GTACore/Tests/GTACoreTests/Fixtures/sound.json', Buffer.from(JSON.stringify({kinds, people: cast, blocks, habitats, lengths, starts}) + '\n')]);

for (const [path, bytes] of outputs) {
  const target = new URL(path, import.meta.url);
  if (!path.endsWith('.wav')) { keep(target, bytes.toString('utf8')); continue; }
  if (!process.argv.includes('--conferir')) { writeFileSync(target, bytes); continue; }
  // One step of a 16-bit sample can be the rounding of another processor.
  const old = readFileSync(target), step = process.arch === 'x64' ? 0 : 2;
  let far = old.length === bytes.length ? 0 : Infinity;
  for (let i = 44; far <= step && i + 1 < old.length; i += 2) far = Math.max(far, Math.abs(old.readInt16LE(i) - bytes.readInt16LE(i)));
  if (far > step) { console.error(`DIFERENTE ${path}: amostras a ${far} passos`); process.exit(1); }
}
console.log(`${blocks.length} trechos, ${blocks.reduce((n, b) => n + b.sounds.length, 0)} sons, ${starts.length} chamadas da natureza, efeitos ${(wav.length / 1024).toFixed(0)} KB`);
process.exit(0);
