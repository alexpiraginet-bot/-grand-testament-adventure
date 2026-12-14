// Plays the Temple episode (Matthew 21:12-13) through with the real court, missions, people and physics, no rendering.
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { TemploGame, HERO_RADIUS } from "../src/templo/game.ts";
import { COURT, TABLE, local, temploLayout, walkable } from "../src/templo/layout.ts";
import { WINDUP_S, type Event, type TemploData } from "../src/templo/missions.ts";
import { TemploPhysics, STEP } from "../src/templo/physics.ts";

const ep = JSON.parse(readFileSync(new URL("../src/data/templo.json", import.meta.url)).toString()) as TemploData;
const DT = 1 / 60;

test("every line on screen is a literal fragment of its Bíblia Livre verse, and the file names its source", () => {
  assert.equal(ep.origem.texto_sha256, "99b62593c3cc6387bbd4aa6aff11103a5c3f5bda87d6257155bdb6576e3e1231", "the BLIVRE file biblia-conectada pins");
  assert.equal(ep.fonte_texto, "Bíblia Livre (BLIVRE), CC BY 4.0 BR");
  assert.deepEqual(ep.missoes.map(m => m.id), ["entrar", "mesas", "cadeiras", "palavra"]);
  for (const m of ep.missoes) {
    const verse = ep.versiculos[m.fala.versiculo];
    assert.ok(verse, `${m.id}: verse ${m.fala.versiculo} is in the file`);
    assert.ok(verse.includes(m.fala.texto), `${m.id}: "${m.fala.texto}" is in ${m.fala.ref}`);
    assert.match(m.fala.ref, /^Mateus 21:1[23]$/);
  }
  assert.equal(Object.keys(ep.versiculos).length, 12, "Matthew's two verses and the three parallel accounts, whole");
  // the passage gives no number of tables or seats: the file must say that the numbers are the game's
  assert.match(ep.nivel.nota, /sem número/);
});

test("the court: everything inside the walls, nobody where a table falls, no two people alike at one table", () => {
  const l = temploLayout(ep.nivel);
  assert.deepEqual(l, temploLayout(ep.nivel), "the same court every time");
  assert.equal(l.tables.length, ep.nivel.mesas);
  assert.equal(l.chairs.length, ep.nivel.cadeiras);
  const pieces = [...l.tables, ...l.chairs];
  for (const a of pieces) {
    assert.ok(Math.abs(a.x) < COURT.hx - COURT.portico - 1 && Math.abs(a.z) < COURT.hz - COURT.portico - 1, `${a.id} stands in the open court`);
    for (const b of pieces) if (a !== b) assert.ok(Math.hypot(a.x - b.x, a.z - b.z) > 3.2, `${a.id} and ${b.id} leave room to fall and to walk`);
  }
  for (const p of l.people) {
    assert.ok(walkable(l, p, 0.3), `${p.id} stands on the floor, clear of walls and columns`);
    assert.ok(p.model >= 0 && p.model <= 9 && p.height >= 1.6 && p.height <= 1.8, `${p.id} is one of the adult residents`);
    for (const q of l.people) if (p !== q) assert.ok(Math.hypot(p.x - q.x, p.z - q.z) > 0.62, `${p.id} and ${q.id} do not overlap`);
    for (const q of l.people) if (p !== q && p.anchor && p.anchor === q.anchor) assert.ok(p.model !== q.model || p.palette !== q.palette, `${p.id} and ${q.id} are not the same figure`);
  }
  for (const t of l.tables) {
    const c = Math.cos(t.yaw), s = Math.sin(t.yaw);
    for (const p of l.people) {
      const dx = p.x - t.x, dz = p.z - t.z, lx = dx * c + dz * s, lz = -dx * s + dz * c;
      // the strip a table sweeps going over either long side
      assert.ok(Math.abs(lx) > TABLE.length / 2 + 0.25 || Math.abs(lz) > TABLE.depth / 2 + 1.9, `${p.id} is not where ${t.id} falls`);
    }
    const changer = l.people.find(p => p.role === "cambista" && p.anchor === t.id)!;
    assert.ok(changer.seated, "the changers are seated (John 2:14)");
  }
  assert.ok(walkable(l, COURT.start, HERO_RADIUS) && walkable(l, { x: 0, z: COURT.hz }, HERO_RADIUS), "the way in is open");
  assert.ok(!walkable(l, { x: 5, z: COURT.hz + 1 }, HERO_RADIUS), "the wall beside the gate is solid");
  assert.ok(!walkable(l, l.columns[0], HERO_RADIUS), "a column is solid");
});

test("the furniture rests until hands are on it; a table goes over its far feet and the money is scattered", async () => {
  const l = temploLayout(ep.nivel);
  const ph = await TemploPhysics.create(l, ep.nivel.moedas_por_mesa);
  assert.equal(ph.coins.length, ep.nivel.mesas * ep.nivel.moedas_por_mesa);
  for (let i = 0; i < 240; i++) ph.step(STEP);
  assert.equal(ph.awake(), 0, "nothing moves by itself");
  assert.ok(ph.coins.every(c => c.translation().y > TABLE.height), "every coin is on a table");
  for (const f of [...l.tables, ...l.chairs]) assert.ok(ph.tilt(f.id) < 1, `${f.id} stands upright`);

  const t = l.tables[0], from = local(t, 0.2, 1.2);
  ph.flip(t.id, from);
  let lift = 0;
  for (let i = 0; i < 120 * 6; i++) { ph.step(STEP); lift = Math.max(lift, ph.piece(t.id).body.worldCom().y); }
  assert.ok(ph.tilt(t.id) > 120, `the table is overturned (${ph.tilt(t.id).toFixed(0)}°)`);
  assert.ok(lift < 0.95, `it is tipped, not thrown into the air (centre of mass no higher than ${lift.toFixed(2)} m)`);
  const at = ph.piece(t.id).body.translation();
  assert.ok((at.x - t.x) * (t.x - from.x) + (at.z - t.z) * (t.z - from.z) > 0, "it went away from the one who turned it");
  const mine = ph.coins.slice(0, ep.nivel.moedas_por_mesa).map(c => c.translation());
  const far = mine.map(c => Math.hypot(c.x - t.x, c.z - t.z)).sort((a, b) => a - b);
  assert.ok(far[Math.floor(far.length / 2)] > 0.8, `the money is scattered (half of it beyond ${far[Math.floor(far.length / 2)].toFixed(2)} m)`);
  assert.ok(mine.every(c => c.y > -0.005 && c.y < 0.2), "every coin is on the ground, none through the floor");
  assert.ok(ph.coins.slice(ep.nivel.moedas_por_mesa).every(c => c.translation().y > TABLE.height), "the other tables' money has not moved");
  assert.ok(ph.thuds.some(k => k.kind === "mesa"), "the fall is heard");
  for (let i = 0; i < 120 * 8; i++) ph.step(STEP);
  assert.ok(ph.awake() <= 4, `it all comes to rest (${ph.awake()} bodies still moving)`);
  ph.dispose();
});

test("the same hands give the same fall", async () => {
  const run = async () => {
    const l = temploLayout(ep.nivel), ph = await TemploPhysics.create(l, ep.nivel.moedas_por_mesa);
    ph.flip(l.tables[1].id, local(l.tables[1], -0.3, -1.2));
    for (let i = 0; i < 360; i++) ph.step(STEP);
    const out = ph.coins.slice(40, 80).map(c => { const p = c.translation(); return [p.x, p.y, p.z]; });
    ph.dispose();
    return out;
  };
  assert.deepEqual(await run(), await run());
});

test("the whole episode: in, the tables, the seats, the word; nobody is touched and the sellers and buyers leave", async () => {
  const g = await TemploGame.create(ep);
  const seen: Event[] = [], lines: string[] = [];
  let closest = Infinity, towardsHero = 0;
  const heldAt = new Map<string, number>();        // how far each piece was from the player when it left his hands
  const tick = (action = false) => {
    const ev = g.update(DT, action);
    for (const e of ev) {
      seen.push(e);
      if (e.type === "line") lines.push(e.fala.texto);
      if (e.type === "flip") { const at = g.physics.piece(e.id).body.translation(); heldAt.set(e.id, Math.hypot(g.hero.x - at.x, g.hero.z - at.z)); }
    }
    // while a table or a seat is moving, how near is it to anyone?
    for (const p of g.physics.pieces) {
      if ((p.kind !== "mesa" && p.kind !== "cadeira") || p.body.isSleeping()) continue;
      const v = p.body.linvel();
      if (Math.hypot(v.x, v.y, v.z) < 0.25) continue;
      const at = p.body.translation(), margin = p.kind === "mesa" ? 1.15 : 0.7;
      for (const q of g.people.people) if (q.mode !== "gone") closest = Math.min(closest, Math.hypot(q.x - at.x, q.z - at.z) - margin);
      if (heldAt.has(p.id)) towardsHero = Math.max(towardsHero, heldAt.get(p.id)! - Math.hypot(g.hero.x - at.x, g.hero.z - at.z));
    }
    return ev;
  };
  const wait = (seconds: number) => { for (let i = 0; i < seconds / DT; i++) tick(); };
  const place = (x: number, z: number) => { g.hero.x = x; g.hero.z = z; };

  assert.deepEqual(tick(), [], "nothing happens before the start card is closed");
  assert.deepEqual(g.begin(), [{ type: "mission-start", mission: 0 }]);
  tick();
  assert.equal(g.state.mission, 0, "outside the gate the first mission stands");

  // mission 1: walking in through the gate (the real walk, against the real walls)
  for (let i = 0; i < 20 / DT && g.state.phase === "play"; i++) { g.walk(0, -2.5, DT); tick(); }
  assert.ok(g.inside, "the player walked in through the gate");
  assert.equal(g.state.phase, "line");
  assert.equal(lines.at(-1), "Jesus entrou no Templo de Deus");
  wait(6);
  assert.equal(g.mission.id, "mesas");

  // mission 2: each table from one of its long sides
  g.layout.tables.forEach((t, k) => {
    const side = local(t, k % 2 ? -0.25 : 0.2, k % 3 ? 1.2 : -1.2);
    place(side.x, side.z);
    tick();
    assert.ok(g.state.promptVisible, `${t.id}: the prompt shows within reach`);
    assert.equal(g.state.target, t.id);
    const ev = tick(true);
    assert.deepEqual(ev, [{ type: "windup", id: t.id, kind: "mesa" }]);
    const held = [g.hero.x, g.hero.z];
    g.walk(3, 0, DT);
    assert.deepEqual([g.hero.x, g.hero.z], held, "the controls do not walk the player away while the hands are on the table");
    wait(WINDUP_S + 0.1);
    assert.ok(seen.some(e => e.type === "flip" && e.id === t.id), `${t.id} goes over`);
    wait(3.2);
    assert.ok(g.physics.tilt(t.id) > 120, `${t.id} is overturned`);
  });
  assert.equal(lines.at(-1), "virou as mesas dos cambistas");
  wait(6);
  assert.equal(g.mission.id, "cadeiras");

  // mission 3: a seat cannot be turned over while someone sits on it; the seller gets up when the player comes near
  g.layout.chairs.forEach((c, k) => {
    const side = local(c, 0.1, k % 2 ? 1.15 : -1.15);
    place(side.x, side.z);
    tick();
    assert.ok(!g.state.promptVisible, `${c.id}: no prompt while the seller is still on it`);
    assert.deepEqual(tick(true), [], "and the action does nothing");
    for (let i = 0; i < 6 / DT && !g.state.promptVisible; i++) tick();
    assert.ok(g.state.promptVisible, `${c.id}: the seller has stood up and stepped clear`);
    tick(true);
    wait(WINDUP_S + 3);
    assert.ok(g.physics.tilt(c.id) > 60, `${c.id} is overturned (${g.physics.tilt(c.id).toFixed(0)}°)`);
  });
  assert.equal(lines.at(-1), "e as cadeiras dos que vendiam pombas.");
  wait(6);
  assert.equal(g.mission.id, "palavra");

  // mission 4: the word, said in the court
  place(COURT.centre.x, COURT.centre.z);
  tick();
  assert.ok(g.state.promptVisible);
  tick(true);
  assert.equal(lines.at(-1), "Está escrito: “Minha casa será chamada casa de oração”; mas vós a tornastes em covil de ladrões!");
  wait(12);
  assert.equal(g.state.phase, "done");
  assert.deepEqual(seen.filter(e => e.type === "mission-done").length, 4);
  assert.equal(seen.at(-1)!.type, "episode-done");

  wait(45);
  assert.equal(g.people.remaining(["cambista", "vendedor", "comprador"]), 0, "all who were selling and buying have left");
  assert.equal(g.people.remaining(["peregrino"]), g.layout.people.filter(p => p.role === "peregrino").length, "the pilgrims stay");
  assert.ok(closest > 0, `no table or seat came near anyone while it moved (margin ${closest.toFixed(2)} m)`);
  assert.ok(towardsHero < 0.08, `and each piece went away from the one who turned it, never back at him (${towardsHero.toFixed(2)} m)`);
  assert.ok(g.physics.coins.every(c => c.translation().y > -0.005), "no coin went through the floor");
  g.dispose();
});
