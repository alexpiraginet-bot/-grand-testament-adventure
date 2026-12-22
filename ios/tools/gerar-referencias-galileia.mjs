// Walks the ORIGINAL open region in Node 24 and records what it answers: ground, towns, roads, piers, ways on foot, trade,
// travellers and texts. The Swift tests play the same scenes again and compare.
//   node ios/tools/gerar-referencias-galileia.mjs            writes the two fixtures
//   node ios/tools/gerar-referencias-galileia.mjs --conferir fails if they no longer match src/
import {root} from './cenario/gancho.mjs';
import {registerHooks} from 'node:module';
import {readFileSync} from 'node:fs';
import {keep} from './cenario/conferir.mjs';
import {recordedStreets} from './gerar-ruas.mjs';
import {coreStations, homes, market, roads, terrain, towns} from './gerar-galileia.mjs';
import {accessTrails, marketSquare} from '../../src/galilee-access.ts';
import {roadSection} from '../../src/galilee-roads.ts';
import {RegionalGuide} from '../../src/galilee-roads-guide.ts';
import {RoadCruise} from '../../src/galilee-cruise.ts';
import {GalileeJourney} from '../../src/galilee-journey.ts';
import {GALILEE_SITES} from '../../src/galilee-sites.ts';
import {deckHeight, mooring, pierBlocked, pierPlans} from '../../src/lake-voyage-ports.ts';
import {VisitCheckpoint} from '../../src/visit-checkpoint.ts';
import {VillagePhysics} from '../../src/village-physics.ts';
import {StreetCrowd} from '../../src/residents.ts';
import {Household} from '../../src/household.ts';
import {MarketPlay} from '../../src/market-play.ts';
import {rng} from '../../src/world-layout.ts';

const folder = '../GTACore/Tests/GTACoreTests/Fixtures/', round = (v, n = 5) => +(+v).toFixed(n) + 0;
const json = path => JSON.parse(readFileSync(new URL(path, root), 'utf8')), at = p => [round(p.x), round(p.z)];
const length = line => line.reduce((d, q, i) => i ? d + Math.hypot(q.x - line[i - 1].x, q.z - line[i - 1].z) : 0, 0);
const some = (list, n) => list.filter((_, i) => i % Math.max(1, Math.ceil(list.length / n)) === 0 || i === list.length - 1);

// The line at the top of the screen writes into the page: a page with only the parts it looks for.
const part = () => ({textContent: '', style: {}, hidden: false, attributes: {}, classList: {toggle() {}}, children: {},
  setAttribute(k, v) { this.attributes[k] = v; }, getAttribute(k) { return this.attributes[k] ?? null; }, querySelector(k) { return this.children[k] ??= part(); }});
const page = {};
globalThis.document.getElementById = id => page[id] ??= part();
registerHooks({load: (url, context, next) => url.endsWith('.css') ? {format: 'module', source: '', shortCircuit: true} : next(url, context)});
const {districtName, navigation, travelTime} = await import('../../src/navigation.ts');

const village = recordedStreets(json('ios/Dados/ruas.json')), stalls = market.slice(coreStations).flatMap(s => s.colliders);
const all = [...homes, ...towns.flatMap(t => t.homes)], exterior = [...village.exterior, ...stalls], network = [...roads, ...accessTrails()];
const plan = {...village, homes: all, market, exterior, roads, towns, obstacles: [...village.obstacles, ...towns.flatMap(t => t.boxes), ...towns.flatMap(t => t.thresholds), ...stalls]};
const physics = new VillagePhysics(terrain, all, exterior);
const outside = (x, z) => !terrain.inside(x, z, 60) || terrain.heightAt(x, z) < -.55;
const mesh = {blocked: (x, z) => outside(x, z) || physics.blocked(x, z), homes: all, clearLine: (a, b) => physics.clearLine(a, b),
  heightAt: (x, z) => physics.heightAt(x, z), gateOpen: id => !!physics.doors.get(id)?.open};

// ---- ground: anywhere, the seam with the village, and the towns
const random = rng(30720), span = v => (random() - .5) * v;
const ground = [...Array.from({length: 260}, () => [span(30900), span(30900)]), ...Array.from({length: 90}, (_, i) => {
  const along = span(3120), edge = (i % 2 ? 1 : -1) * (1536 + random() * 30);
  return i % 4 < 2 ? [along, edge] : [edge, along];
}), ...towns.flatMap(t => Array.from({length: 24}, () => [t.center.x + span(260), t.center.z + span(260)]))].map(([a, b]) => {
  const x = round(a, 3), z = round(b, 3);
  return [x, z, round(terrain.heightAt(x, z)), round(physics.heightAt(x, z)), Number(physics.blocked(x, z)), Number(terrain.inside(x, z, 60))];
});
const houses = towns.map(t => ({id: t.id, homes: t.homes.length, streets: t.streets.length, metres: round(t.streets.reduce((d, s) => d + length(s.points), 0), 3),
  sample: t.homes.filter((_, i) => i % 7 === 0).map(h => [h.id, ...[h.plan.x, h.plan.z, h.plan.y, h.plan.h, h.plan.foundation, h.plan.rot, h.gate.x].map(v => round(v)), h.steps.length, h.walls.length, h.fixtures.length])}));
const shops = market.filter((s, i) => i >= coreStations || i % 20 === 0).map(s => [s.id, s.kind, s.name, s.district, Number(s.canopy), s.colliders.length,
  ...[s.x, s.y, s.z, s.rot, s.approach.x, s.approach.z, s.merchant?.x ?? 0, s.merchant?.z ?? 0, s.colliders.reduce((n, c, i) => n + (i + 1) * (c.x + 2 * c.z + 3 * c.hx + 4 * c.hz + 5 * c.bottom + 6 * c.top), 0)].map(v => round(v, 4))]);

// ---- roads: the shortest way between any two squares, and from places beside a road
// Rounded as in the fixture, so that both sides start from the same numbers. The last one is in the middle of the lake.
const squares = [marketSquare, ...GALILEE_SITES.map(s => s.square)].map(p => ({x: round(p.x), z: round(p.z)}));
const ends = squares.flatMap((a, i) => [...squares.slice(i + 1), {x: 400, z: 9000}].map(b => [a, b]));
for (let i = 0; i < 26; i++) {
  ends.push([0, 1].map(() => {
    const r = network[Math.floor(random() * network.length)], p = r.points[Math.floor(random() * r.points.length)];
    return {x: round(p.x + span(900), 3), z: round(p.z + span(900), 3)};
  }));
}
const sections = ends.map(([a, b]) => {
  const line = roadSection(network, a, b);
  return {from: at(a), to: at(b), count: line.length, metres: round(length(line), 3), sample: some(line, 5).map(at)};
});

// ---- piers
const ports = pierPlans(terrain, (x, z) => physics.blocked(x, z), 1.42), piers = ports.map(p => ({id: p.site.id, start: round(p.start), heading: round(p.heading), length: p.length,
  places: [p.gate, p.berth, p.approach, mooring(p)].map(at), rot: round(mooring(p).rot)}));
const boards = ports.flatMap(p => Array.from({length: 30}, () => {
  const u = random() * (p.length + 4) - 1, v = span(3), x = round(p.site.x + u * p.forward.x + v * p.right.x, 3), z = round(p.site.z + u * p.forward.z + v * p.right.z, 3);
  return [x, z, round(deckHeight(ports, x, z) ?? -9), Number(pierBlocked(ports, x, z))];
}));

// ---- whole journeys on foot, with the line at the top of the screen
const life = new Household(physics);
life.bind('andar', null);
const wardrobes = json('src/data/resident-assets.json'), models = (Array.isArray(wardrobes) ? wardrobes : wardrobes.models).map(({id, senior, female}) => ({id, senior: !!senior, female: !!female}));
/** `stand` puts people who never move at these metres of the way, side by side, as many as said. */
function travel({name, stops, dt, fast, slow = 0, people = false, stand = [], every}) {
  const guide = new RegionalGuide(mesh, network), cruise = new RoadCruise(), line = navigation(life, all, market, cruise, () => {});
  const crowd = people ? new StreetCrowd(plan, models, true) : null, legs = [];
  let p = {...stops[0]}, now = 0;
  crowd?.update(p, 0);
  for (const goal of stops.slice(1)) {
    line.pin({...goal, label: 'Encomenda · Praça'});
    guide.sync(p, goal, now); guide.advance(Infinity);
    const planned = guide.points, crossing = stand.flatMap(([metres, n]) => {
      let i = 1, left = metres;
      while (Math.hypot(planned[i].x - planned[i - 1].x, planned[i].z - planned[i - 1].z) < left) { left -= Math.hypot(planned[i].x - planned[i - 1].x, planned[i].z - planned[i - 1].z); i++; }
      const a = planned[i - 1], b = planned[i], d = Math.hypot(b.x - a.x, b.z - a.z), ux = (b.x - a.x) / d, uz = (b.z - a.z) / d;
      return Array.from({length: n}, (_, k) => ({x: round(a.x + ux * left - uz * (k - (n - 1) / 2) * .7, 3), z: round(a.z + uz * left + ux * (k - (n - 1) / 2) * .7, 3)}));
    });
    const leg = {from: at(p), to: at(goal), standing: crossing.map(at), count: planned.length, metres: round(length(planned), 3), way: some(planned, 14).map(at), samples: []};
    if (!cruise.start(planned)) throw Error('Sem caminho: ' + name);
    let i = 0;
    while (cruise.active) {
      i++; now += dt * 1000;
      if (i === fast || i === slow) cruise.togglePace();
      crowd?.update(p, dt, [], p);
      p = cruise.step(p, dt, 5.2, (a, x, z) => physics.move(a, x, z, (u, v) => outside(u, v) || !!crowd?.blocks(u, v, a) || crossing.some(q => Math.hypot(q.x - u, q.z - v) < .6)), crowd?.near ?? crossing);
      guide.sync(p, goal, now); guide.advance(Infinity);
      line.update(dt, p, .4, guide.points, guide.hint, true);
      const {span: title, b: metres, small: eta, svg: arrow} = page.waypoint.children, pace = page['road-pace'];
      if (i % every === 0 || !cruise.active) leg.samples.push({frame: i, at: at(p), left: round(cruise.remaining, 3), pace: round(cruise.pace, 4), eta: round(cruise.etaSeconds, 3), passes: cruise.passes,
        path: [guide.points.length, round(length(guide.points), 2)], text: [title.textContent, metres.textContent, eta.hidden ? '' : eta.textContent],
        button: [Number(!pace.hidden), Number(pace.attributes['aria-pressed'] === 'true')], turn: round(Number(arrow.style.transform.slice(7, -4)) + Math.PI / 2, 3)});
      if (i > 60000) throw Error('Não chegou: ' + name);
    }
    leg.frames = i; leg.status = cruise.status; legs.push(leg);
  }
  return {name, dt, fast, slow, people, every, legs};
}
const [square, , , chorazin, magdala, gennesaret] = squares;
const walks = [travel({name: 'Corazim e volta', stops: [square, chorazin, square], dt: .05, fast: 40, every: 160}),
  travel({name: 'Genesaré a Magdala', stops: [gennesaret, magdala], dt: 1 / 30, fast: 90, slow: 1500, every: 260}),
  travel({name: 'Contornar', stops: [chorazin, gennesaret], dt: .05, fast: 30, stand: [[60, 1], [140, 2], [260, 3], [330, 4], [900, 5]], every: 180}),
  travel({name: 'Estrada fechada', stops: [chorazin, magdala], dt: 1 / 30, fast: 0, stand: [[90, 40]], every: 60}),
  travel({name: 'Entre as pessoas', stops: [{x: -14.99, z: -134.78}, square], dt: 1 / 60, fast: 0, people: true, every: 120})];

// ---- a house of another town behind its closed door, asked from far away and beside the handle
const doors = towns.map(t => t.homes.find((h, i) => i > 9 && !physics.doors.get(h.id).open)).map((h, i) => {
  const guide = new RegionalGuide(mesh, network), f = h.fixtures[0], c = Math.cos(h.plan.rot), n = Math.sin(h.plan.rot), inside = {x: round(h.plan.x + f.x * c + f.z * n, 3), z: round(h.plan.z - f.x * n + f.z * c, 3)}, from = squares[(i + 2) % 6];
  const show = () => [guide.gate ?? -1, guide.points.length, round(length(guide.points), 2), guide.hint ?? '', Number(guide.usable)];
  guide.sync(from, inside, 0); guide.advance(Infinity);
  const far = show(), end = guide.points.at(-1);
  guide.sync(end, inside, 1000); guide.advance(Infinity);
  const near = show();
  guide.sync({x: end.x + .2, z: end.z}, inside, 1400); guide.advance(Infinity);
  return {from: at(from), to: at(inside), end: at(end), far, near, beside: show()};
});

// ---- names, hours, checkpoint
const names = [...squares, ...ports.map(p => p.gate), {x: 0, z: 250}, {x: 0, z: 400}, {x: 300, z: 0}, {x: 0, z: -300}, {x: 60, z: 30}, {x: -60, z: 110}, {x: 90, z: 150}].map(p => [...at(p), districtName(p)]);
const hours = [0, .4, 12.2, 60, 60.1, 89, 91, 754, 3601].map(s => [s, travelTime(s)]);
const visits = [];
{
  const box = new Map(), slot = {getItem: k => box.get(k) ?? null, setItem: (k, v) => box.set(k, v)}, visit = new VisitCheckpoint(30720, 60), key = 'gta.visit.30720.visita';
  const show = () => { const c = visit.current; return c && [...at(c.pos), round(c.heading), round(c.yaw), round(c.pitch), c.mark ? c.mark.label : '', c.mark ? round(c.mark.x) : 0, c.port ?? '']; };
  visit.bind('visita', slot);
  for (const [x, z, heading, yaw, pitch, label, mx, mz, port, aboard] of [[12.5, -40.25, 1.5, 9, .2, '', 0, 0, '', 0], [5219.5, -3252.5, -7.5, .5, 2, 'Betsaida', 5231.5, -3258.5, 'port-bethsaida', 0],
    [1, 2, 0, .5, 1, 'Betsaida', 5231.5, -3258.5, 'port-bethsaida', 1], [15400, 0, 0, 0, 0, '', 0, 0, '', 0], [100.5, 100.5, 0, 0, -3, 'a<b', 1, 2, 'port-nowhere', 0], [100.5, 101.5, .25, .5, .75, '   ', 1, 2, 'port-magdala', 0]]) {
    const ok = visit.save({pos: {x, z}, heading, yaw, pitch, mark: label ? {x: mx, z: mz, label} : null, port: port || null}, !!aboard);
    visits.push({does: 'save', given: [x, z, heading, yaw, pitch, label, mx, mz, port, aboard], ok: Number(ok), now: show()});
  }
  for (const radius of [0, .5, 1.3, 2.3, 9]) {
    const c = visit.current.pos, found = visit.resolve(p => Math.hypot(p.x - c.x, p.z - c.z) >= radius, (a, b) => b.x <= a.x + .1);
    visits.push({does: 'resolve', given: [radius], ok: Number(!!found), now: found && at(found.pos)});
  }
  for (const raw of [box.get(key), '', '{', '{"v":2}', '{"v":1,"pos":{"x":1,"z":2},"heading":7,"yaw":-7,"pitch":-1,"mark":{"x":3,"z":4,"label":"Poço"},"port":"port-tiberias"}', '{"v":1,"pos":{"x":1}}',
    JSON.stringify({v: 1, pos: {x: 1, z: 2}, heading: 0, yaw: 0, pitch: 0, mark: null, port: null, extra: 'x'.repeat(2100)})]) {
    box.set(key, raw); visit.bind('visita', slot);
    visits.push({does: 'bind', given: [raw], ok: 1, now: show()});
  }
}

// ---- trade: many rounds with full and empty bags, wrong presses and stops in between
const trade = [];
{
  const box = new Map(), slot = {getItem: k => box.get(k) ?? null, setItem: (k, v) => box.set(k, v)};
  const home = new Household(physics), shop = new MarketPlay(market, home), trip = new GalileeJourney(market, home, shop);
  home.bind('rota', slot); trip.bind('rota', slot);
  const show = () => { const v = trip.view(); return [Number(v.active), Number(v.started), v.completed, v.leg, v.total, v.cycle, v.reward, v.station.id, v.title, v.story, v.objective, v.detail, v.from, v.to, v.goods, v.pin.label, v.stage]; };
  const log = (does, ok, given = '') => trade.push({does, given, ok: Number(!!ok), view: show(), bag: [home.bag.grain, home.bag.water, home.bag.flour, home.bag.bread, home.trade.coins, home.trade.figs], said: home.notice});
  const fill = (grain, water, bread, coins, figs) => { Object.assign(home.bag, {grain, water, bread}); Object.assign(home.trade, {coins, figs}); log('bag', true, [grain, water, bread, coins, figs].join()); };
  log('begin', true); log('start', trip.start());
  for (let i = 0; i < 88; i++) {
    if (i % 17 === 5) fill(i % 2 ? 0 : 3, 0, 0, 0, 0);
    if (i % 23 === 9) fill(1, 2, 1, 4, 1);
    if (i === 30) { log('pause', trip.pause()); log('start', trip.start()); }
    if (i === 44) { trip.bind('rota', slot); log('bind', true); }
    const p = trip.view().pin, [target] = trip.targets(p);
    if (i % 11 === 3) log('use', trip.use('journey:0:0:pickup', p), 'journey:0:0:pickup');
    log('use', trip.use(target.id, p), target.id);
  }
}
const pack = data => JSON.stringify({fonte: 'ios/tools/gerar-referencias-galileia.mjs', ...data}).replaceAll('},{', '},\n{').replaceAll('],[', '],\n[') + '\n';
keep(new URL(folder + 'galilee.json', import.meta.url), pack({ground, houses, shops, sections, piers, boards, walks, doors, names, hours, visits, trade}));

// ---- the people of the region, and the traffic of a road over minutes
const crowd = new StreetCrowd(plan, models, true), purposes = ['vendor', 'shopper', 'traveller', 'neighbour', 'conversation', 'shore'], gestures = ['idle', 'greet', 'serve', 'carry', 'work', 'pardon'];
const people = crowd.people.filter((r, i) => i % 9 === 0 && i > 2000).map(r => [r.id, r.model, r.palette, r.occupation, purposes.indexOf(r.purpose), r.station?.id ?? -1, r.partner ?? -1, r.travellingWith ?? -1, Number(!!r.loop), r.route.length,
  ...[r.x, r.z, r.y, r.heading, r.height, r.build, r.phase, r.pace, r.stride].map(v => round(v, 4))]);
function watch({name, road = -1, from = 0, square, seconds, speed}) {
  const c = new StreetCrowd(plan, models, true), line = road < 0 ? [square] : roads[road].points, dt = 1 / 20, samples = [];
  let i = from, p = {...line[i]};
  c.update(p, 0);
  for (let frame = 1; frame <= seconds * 20; frame++) {
    let left = speed * dt;
    while (left > 1e-9 && i + 1 < line.length) {
      const q = line[i + 1], d = Math.hypot(q.x - p.x, q.z - p.z);
      if (d <= left) { p = {...q}; i++; left -= d; } else { p = {x: p.x + (q.x - p.x) * left / d, z: p.z + (q.z - p.z) * left / d}; left = 0; }
    }
    c.update(p, dt, [], p);
    if (frame % 200 === 0) samples.push({frame, hero: at(p), active: c.caravans.active.length, near: c.near.map(r => [r.id, ...[r.x, r.z, r.y, r.heading, r.speed].map(v => round(v, 4)), gestures.indexOf(r.gesture), r.lod])});
  }
  return {name, road, from, square: square ? at(square) : [], seconds, speed, samples};
}
const longest = roads.map((r, i) => [i, length(r.points)]).sort((a, b) => b[1] - a[1]);
const watches = [watch({name: 'parado na estrada', road: longest[0][0], from: 40, seconds: 240, speed: 0}), watch({name: 'pela estrada', road: longest[3][0], from: 6, seconds: 180, speed: 5.2}),
  watch({name: 'praça de Magdala', square: magdala, seconds: 60, speed: 0})];
keep(new URL(folder + 'galilee-people.json', import.meta.url), pack({total: crowd.people.length, first: crowd.caravans.first, travelling: crowd.caravans.travelling, people, watches}));
if (!process.argv.includes('--conferir')) {
  for (const w of walks) for (const l of w.legs) console.log(w.name, l.metres, 'm', l.frames, l.status, 'desvios', l.samples.at(-1).passes, JSON.stringify(l.samples[1]?.text));
  for (const w of watches) console.log(w.name, w.samples.map(s => s.near.length + '/' + s.active).join(' '));
  console.log('rota', trade.at(-1).view.slice(2, 6).join(), 'portos', piers.length, 'gente', crowd.people.length);
}
