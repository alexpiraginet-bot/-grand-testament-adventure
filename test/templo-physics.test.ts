// Rapier through the real episode. No renderer, fake collisions or forced landing poses.
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { TemploGame, HERO_RADIUS } from "../src/templo/game.ts";
import { local, TABLE, temploLayout } from "../src/templo/layout.ts";
import { type TemploData } from "../src/templo/missions.ts";
import { BOX, COIN, STEP, TemploPhysics } from "../src/templo/physics.ts";

const ep = JSON.parse(readFileSync(new URL("../src/data/templo.json", import.meta.url), "utf8")) as TemploData;
const layout = temploLayout(ep.nivel);

test("hands near either corner lift that end; a central grip rolls the same table right over", async () => {
  // Also replay the contact and the coins with four solver ticks per game frame instead of one.
  async function run(grip: number, side: number, ticks: number) {
    const ph = await TemploPhysics.create(layout, ep.nivel.moedas_por_mesa);
    try {
      const t = layout.tables[0], from = local(t, grip, side * 1.2), b = ph.piece(t.id).body;
      const start = b.rotation();
      ph.flip(t.id, from);
      assert.deepEqual(b.rotation(), start, "the lift must begin at the actual pose");
      const spin = b.angvel(), twist = spin.z * Math.cos(t.yaw) - spin.x * Math.sin(t.yaw);
      if (grip) assert.ok(twist * grip > 0.1, "the gripped end rises higher");
      const trace: number[] = [];
      let peak = 0;
      for (let n = ticks; n <= 8 * 120; n += ticks) {
        assert.equal(ph.step(ticks * STEP), ticks);
        peak = Math.max(peak, b.worldCom().y);
        if (n % 12 === 0) {
          const p = b.translation(), q = b.rotation();
          trace.push(p.x, p.y, p.z, q.x, q.y, q.z, q.w);
          for (const coin of ph.coins.slice(0, ep.nivel.moedas_por_mesa)) {
            const c = coin.translation();
            trace.push(c.x, c.y, c.z);
          }
        }
      }
      const angle = ph.tilt(t.id), com = b.worldCom();
      assert.ok(grip ? angle > 82 && angle < 96 : angle > 155, `settled at ${angle.toFixed(2)}°`);
      assert.ok(peak < 0.95 && peak > 0.62, "a lift about the far feet, not a toss");
      assert.ok((com.x - t.x) * (t.x - from.x) + (com.z - t.z) * (t.z - from.z) > 0, "away from the hands");
      assert.ok(b.isSleeping() && ph.awake() <= 4, "the table and its load come to rest");
      assert.ok(ph.thuds.some(k => k.kind === "mesa"), "an actual impact");
      return trace;
    } finally { ph.dispose(); }
  }
  assert.deepEqual(await run(0.45, 1, 1), await run(0.45, 1, 4));
  await run(-0.43, -1, 1);
  await run(0, 1, 1);
});

test("from the gate the five lifts give both kinds of fall, with room for people and coins", async () => {
  const g = await TemploGame.create(ep), ph = g.physics;
  const halfDiagonal = Math.hypot(TABLE.length, TABLE.height, TABLE.depth) / 2;
  const boxRadius = Math.hypot(BOX.x, BOX.y, BOX.z) / 2;
  let furnitureGap = Infinity, coinGap = Infinity, low = Infinity, high = -Infinity;
  let side = 0, inverted = 0;
  try {
    g.begin();
    g.hero.z = 12;
    for (let n = 0; n <= 6 * 120; n++) g.update(STEP, false);
    for (const t of g.layout.tables) {
      // The player approaches each table from due south. No special aim or chosen local grip.
      Object.assign(g.hero, { x: t.x, z: t.z + 1.2 });
      g.update(STEP, false);
      const blockers = ph.obstacles().length;
      assert.equal(g.update(STEP, true)[0]?.type, "windup");
      assert.equal(ph.obstacles().length, blockers);
      assert.ok(ph.obstacles(true).length > blockers, "only walkers steer clear in anticipation");
      let flipped = false;
      for (let n = 0; n < Math.round(3.92 / STEP); n++) {
        const events = g.update(STEP, false);
        if (events.some(e => e.type === "flip" && e.id === t.id)) flipped = true;
        if (!flipped) continue;
        const people = g.people.bodies();
        for (const p of ph.pieces) {
          if ((p.kind !== "mesa" && p.kind !== "caixa") || p.body.isSleeping()) continue;
          const a = p.body.translation(), q = p.body.rotation();
          // A full bounding sphere around the rotated volume, not a point at the feet.
          const h = p.kind === "mesa" ? TABLE.height : 0;
          const x = a.x + h * (q.x * q.y - q.w * q.z), z = a.z + h * (q.z * q.y + q.w * q.x);
          const radius = p.kind === "mesa" ? halfDiagonal : boxRadius;
          for (const o of people) furnitureGap = Math.min(furnitureGap, Math.hypot(x - o.x, z - o.z) - radius - o.r);
        }
        for (const coin of ph.coins) {
          if (coin.isSleeping()) continue;
          const a = coin.translation(), v = coin.linvel();
          low = Math.min(low, a.y); high = Math.max(high, a.y);
          if (Math.hypot(v.x, v.y, v.z) <= 0.05) continue;
          for (const o of people) coinGap = Math.min(coinGap, Math.hypot(a.x - o.x, a.z - o.z) - COIN.radius - o.r);
        }
      }
      assert.ok(flipped);
      assert.equal(ph.obstacles(true).length, blockers, "temporary corridor has cleared");
      const angle = ph.tilt(t.id);
      if (angle > 80 && angle < 98) side++;
      if (angle > 155) inverted++;
    }
    assert.ok(side > 0 && inverted > 0 && side + inverted === layout.tables.length);
    assert.ok(furnitureGap > 0 && furnitureGap < 3, `moving furniture to people: ${furnitureGap} m`);
    assert.ok(coinGap > 0 && coinGap < 3, `moving coins to people: ${coinGap} m`);
    assert.ok(low > 0 && high > TABLE.height + 0.04, `coin centres: ${low} to ${high} m`);

    // The upturned edge must now block a real walk even though the body origin is on the opposite side.
    const t = layout.tables.find(t => ph.tilt(t.id) < 98)!;
    const b = ph.piece(t.id).body, a = b.translation(), q = b.rotation();
    const x = 2 * (q.x * q.y - q.w * q.z), z = 2 * (q.z * q.y + q.w * q.x);
    Object.assign(g.hero, { x: a.x + x * 1.5, z: a.z + z * 1.5 });
    for (let i = 0; i < 120; i++) g.walk(-2 * x, -2 * z, STEP);
    const d = (g.hero.x - a.x) * x + (g.hero.z - a.z) * z;
    assert.ok(d >= TABLE.height + HERO_RADIUS - 0.01 && d < 1.3, `walking stopped at the rim, ${d} m from the feet`);
  } finally { g.dispose(); }
});

test("overlapping coins on the paving stop rocking and wake on contact", async () => {
  const ph = await TemploPhysics.create(layout, ep.nivel.moedas_por_mesa);
  try {
    // Stress the contacts with all five loads at once. This grip leaves several overlapping coins.
    for (const t of layout.tables) ph.flip(t.id, local(t, -0.37, -1.2));
    for (let n = 0; n < 8 * 120; n++) ph.step(STEP);
    assert.equal(ph.awake(), 0, "no residual rocking or rattling");
    assert.equal(ph.coinNoise(), 0, "the coin sound stops at rest");
    const coin = ph.coins.reduce((a, b) => a.translation().x > b.translation().x ? a : b);
    const start = coin.translation();
    let touched = false;
    for (let n = 0; n <= 32; n++) {
      ph.setHero({ x: start.x + 0.26 - n * 0.014, z: start.z });
      ph.step(STEP);
      if (!coin.isSleeping()) touched = true;
    }
    assert.ok(touched, "a coin at rest is still a dynamic body");
    for (let n = 0; n < 4 * 120; n++) ph.step(STEP);
    assert.equal(ph.awake(), 0, "the pile settles again");
  } finally { ph.dispose(); }
});
