// Plays the ORIGINAL story after the boat in Node 24: the way back, the places, the teaching, the Bible and the six crafts.
// The Swift tests compare the port with this file.
//   node ios/tools/gerar-referencias-historia.mjs            writes the fixture
//   node ios/tools/gerar-referencias-historia.mjs --conferir fails if the committed fixture no longer matches src/
import {root} from './cenario/gancho.mjs';
import {readFileSync} from 'node:fs';
import {keep} from './cenario/conferir.mjs';
import {epilogueLine, initialRoam, startRoam, stepRoam, EPILOGUE_RADIUS_M} from '../../src/freeroam.ts';
import {regionPlaces, discover, nearestUnfound, windName, serializeFound} from '../../src/places.ts';
import {beginTeaching, freshTeaching, onwardPlaceName, stepTeaching, teachingLines, teachingView} from '../../src/teaching-journey.ts';
import {teachingReading} from '../../src/teaching-bible.ts';
import {currentStep, verseKeys, verseStates} from '../../src/bible.ts';
import {goals as episodeGoals} from '../../src/episode.ts';
import {VillageTasks} from '../../src/oficios.ts';
import {Household, fixturePoint} from '../../src/household.ts';
import {MarketPlay} from '../../src/market-play.ts';
import {VillagePhysics} from '../../src/village-physics.ts';
import {rng} from '../../src/world-layout.ts';
import {recordedStreets, terrain} from './gerar-ruas.mjs';

const json = path => JSON.parse(readFileSync(new URL(path, root), 'utf8')), round = v => +v.toFixed(5), xz = p => p && [round(p.x), round(p.z)];
const streets = json('ios/Dados/ruas.json'), ep = json('src/data/mc-pescadores.json'), lesson = json('src/data/mc-ensino.json'), bible = json('src/data/biblia-cronologica.json');
const meta = terrain.meta, at = ([x, z]) => ({x, z}), start = at(meta.points.start), random = rng(1610);

// ---- places and the way back, on one long walk
const list = regionPlaces(meta, ep, (x, z) => terrain.heightAt(x, z), 60).filter(p => terrain.inside(p.x, p.z, 60)), found = new Set();
const line = epilogueLine(ep), roam = initialRoam(), walk = [];
startRoam(roam, line);
const stops = [at(meta.points.barco_margem), at(meta.points.simao), at(meta.points.beach), start, start, list.at(-1), start];
for (let k = 1; k < stops.length; k++) for (let i = 0; i < 40; i++) {
  const a = stops[k - 1], b = stops[k], u = i / 40, p = {x: round(a.x + (b.x - a.x) * u), z: round(a.z + (b.z - a.z) * u)};
  const events = stepRoam(roam, {at: start, radius: EPILOGUE_RADIUS_M}, line, p, .4).map(e => e.type), fresh = discover(list, found, p).map(q => q.id), next = nearestUnfound(list, found, p);
  walk.push([p.x, p.z, roam.phase, events.join(), fresh.join(), next?.place.id ?? '', next ? round(next.dist) : 0, next ? windName(next.target.x - p.x, next.target.z - p.z) : '']);
}

// ---- the teaching: to the yard, away in the middle, back to the end, then to the next house
const place = {court: at(streets.teaching.court), street: streets.teaching.street.map(at), onward: streets.teaching.onward && at(streets.teaching.onward)};
const lines = teachingLines(lesson), teach = [];
let s = beginTeaching(freshTeaching()).next;
const legs = [...place.street, 'press', {x: place.court.x + 16, z: place.court.z}, place.court, 'press', 'wait', ...(place.onward ? [place.onward] : [])];
let here = {...place.street[0]};
const lesson1 = (p, action, dt) => {
  const r = stepTeaching(s, place, lines, {pos: p, action}, dt); s = r.next;
  const v = teachingView(s, place, lesson, lines, p, true);
  teach.push({p: xz(p), action, dt, events: r.events.filter(e => e.type !== 'save').map(e => e.type), phase: s.phase, objective: v.objective, narrative: v.narrative, guidance: v.guidance, scene: v.scene,
    goal: xz(v.goal), dist: v.dist === null ? null : round(v.dist), line: v.line?.texto ?? null, announce: v.announce?.texto ?? null, route: v.route.map(xz)});
};
for (const leg of legs) {
  if (leg === 'press') { lesson1(here, true, .1); continue; }
  if (leg === 'wait') { for (let i = 0; i < 30; i++) lesson1(here, false, .5); continue; }
  const from = here, n = Math.max(1, Math.ceil(Math.hypot(leg.x - from.x, leg.z - from.z) / 3));
  for (let i = 1; i <= n; i++) { here = {x: from.x + (leg.x - from.x) * i / n, z: from.z + (leg.z - from.z) * i / n}; lesson1(here, false, .1); }
}

// ---- the reading
const goals = episodeGoals(meta), reading = teachingReading(ep, goals, 'Cafarnaum', true, bible), short = teachingReading(ep, goals, 'Cafarnaum', false, bible);
const entries = r => r.order.entries.map(e => e.kind === 'episodio' ? ['episodio', e.ref, ''] : ['momento', e.moment.ref, e.when]);
const book = r => ({steps: r.steps.map(q => [q.kind, q.verses.join(), q.ref, q.objetivo]), teaching: r.teachingIndex, entries: entries(r), after: r.order.after?.titulo ?? null, gospel: r.order.gospelName,
  verses: verseKeys(r.episode), states: r.steps.concat(0).map((_, k) => [...verseStates(r.steps, k)].map(([key, v]) => key + '=' + v))});
const now = [['play', 0, 'off'], ['line', 1, 'off'], ['play', 2, 'off'], ['done', 2, 'off'], ['done', 2, 'return'], ['done', 2, 'line'], ['done', 2, 'free']].map(q => [...q, currentStep(short.steps, ...q)]);

// ---- the six crafts, over the original household and market
const town = recordedStreets(streets), life = new Household(new VillagePhysics(town.terrain, town.homes, [])), kept = new Map();
const slot = {getItem: k => kept.get(k) ?? null, setItem: (k, v) => kept.set(k, v)};
life.bind('teste', slot);
let carrying = false;
const market = new MarketPlay(town.market, life), tasks = new VillageTasks(life, () => carrying, slot), pick = a => a[Math.floor(random() * a.length)], stalls = town.market.slice(0, 60), crafts = [];
const extras = [['animal:0grain', '', 0], ['animal:0water', '', 0], ['gift:3', '', 0], ['work:take-2', '', 0], ['work:table-1', '', 0], ['work:take-prop', '', 0], ['harbor:net', '', 0], ['harbor:net', '', 1], ['harbor:net', '', 2]];
let before = '';
for (let i = 0; i < 1100; i++) {
  const home = pick(town.homes), fixture = pick(home.fixtures), stall = i % 7 < 3 && market.destination || pick(stalls), near = random() < .5 ? fixturePoint(home, fixture) : stall;
  const p = {x: round(near.x + (random() - .5) * 2.2), z: round(near.z + (random() - .5) * 2.2)}, options = [...life.targets(p), ...market.targets(p)].filter(t => t.available);
  const chosen = options.length ? pick(options) : null, coins = life.trade.coins;
  let ok = false, extra = null;
  carrying = i % 11 === 0;
  if (chosen) {
    const [kind, code] = chosen.id.split(':');
    ok = kind === 'station' ? market.use(+code) : life.use(chosen.id, p);
    if (ok) tasks.action(chosen.id, kind === 'station' ? town.market[+code].kind : undefined, life.trade.coins - coins);
  }
  if (i > 500 && i % 40 === 0) { extra = pick(extras); tasks.action(...extra); }
  const wait = pick([.2, .9, 2.4]), said = life.notice;
  life.tick(wait, p); tasks.tick(); market.tick(wait);
  const cards = tasks.snapshot().cards.map(c => [c.count, c.next?.place ?? '', c.next?.tip ?? '']), text = JSON.stringify(cards);
  crafts.push({at: [p.x, p.z], use: chosen?.id ?? '', ok, extra, carrying, wait, said, after: life.notice, cards: text === before ? null : cards});
  before = text;
}

const out = {fonte: 'ios/tools/gerar-referencias-historia.mjs', places: list.map(p => [p.id, p.nome, round(p.x), round(p.z), p.radius, p.origem, p.ref ?? '']), found: serializeFound(found, list), epilogue: line, walk,
  lines, onward: onwardPlaceName(lesson), teach, long: book(reading), short: book(short), now, crafts, record: kept.get('gta.oficios.r16.teste')};
keep(new URL('../GTACore/Tests/GTACoreTests/Fixtures/story.json', import.meta.url), JSON.stringify(out).replaceAll('},{', '},\n{') + '\n');
if (!process.argv.includes('--conferir')) console.log(`${list.length} lugares, ${teach.length} passos do ensino, ${crafts.length} dos ofícios, ${JSON.parse(out.record).done.length} etapas feitas: ${out.record}`);
