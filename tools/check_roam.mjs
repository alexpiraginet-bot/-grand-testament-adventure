// Browser check of what comes after the episode: "Continuar explorando", the way back to the village, the clause of
// Mark 1:21, the region's places and the notice at its edge. The three missions are reached with the ?debug hooks
// (teleport + action), as tools/shots.mjs does; this is not a walked playthrough. Chromium viewport/touch emulation,
// not a physical phone. Waits are on game state, so it also passes on a software renderer (under 1 fps).
//   npm run build && npx vite preview --port 4173 &   then   node tools/check_roam.mjs [url] [outdir]
import { createRequire } from "node:module";
import { mkdirSync, writeFileSync } from "node:fs";
import assert from "node:assert/strict";
import { checkGuide } from "./check_ui_helpers.mjs";
const { chromium } = createRequire(import.meta.url)(process.env.PLAYWRIGHT_PATH || "playwright");

const URL_ = process.argv[2] ?? "http://localhost:4173/";
const OUT = process.argv[3] ?? "shots/roam";
mkdirSync(OUT, { recursive: true });
const report = { url: URL_, note: "Missions reached by debug teleport and action; Chromium emulation, not a physical phone.", runs: {} };
const LONG = { timeout: 600000, polling: 150 };

async function run(name, ctxOpts) {
  const browser = await chromium.launch({ channel: process.env.PLAYWRIGHT_CHANNEL || undefined });
  const ctx = await browser.newContext(ctxOpts);
  const page = await ctx.newPage();
  const errors = [], warnings = [];
  page.on("pageerror", (e) => errors.push(String(e)));
  page.on("console", (m) => { if (m.type() === "error") errors.push(m.text().slice(0, 300)); else if (m.type() === "warning") warnings.push(m.text().slice(0, 300)); });
  page.on("response", (r) => { if (r.status() >= 400) errors.push(`HTTP ${r.status()} ${r.url()}`); });
  const touch = !!ctxOpts.hasTouch;
  const g = (fn, arg) => page.evaluate(fn, arg);
  // Reading pixels can take more than Playwright's 30 s default on a shared software renderer.
  const shot = (stage) => page.screenshot({ path: `${OUT}/${name}-${stage}.png`, timeout: 180000 });
  const text = (sel) => page.evaluate((s) => document.querySelector(s)?.textContent ?? null, sel);
  const shown = (sel) => page.evaluate((s) => { const e = document.querySelector(s); return !!e && !e.hidden && getComputedStyle(e).display !== "none"; }, sel);
  const press = async (sel) => { if (touch) await page.tap(sel, { timeout: 300000 }); else await page.click(sel, { timeout: 300000 }); };
  const load = async (dtmax = 0.5) => {
    const url = new URL(URL_);
    url.searchParams.set("debug", "1");
    url.searchParams.set("dtmax", String(dtmax));
    await page.goto(url.href, { waitUntil: "load" });
    await page.waitForFunction(() => window.__gta?.roam && !document.getElementById("go").disabled, null, LONG);
  };
  const r = {};
  // First load, on the game's own clock (at most 0.05 s of game time per frame): the notice of the first place. With
  // the 0.5 s per frame the rest of this check uses, the notice's 6 s are over in twelve frames, fewer than this
  // renderer needs between seeing it and taking its picture (two runs passed on state alone and showed no notice).
  await load(0.05);
  const places = await g(() => window.__gta.roam().places);
  r.places = places.map((p) => `${p.id}: ${p.nome} (${p.origem}${p.ref ? `, ${p.ref}` : ""})`);
  assert.equal(places.length, 5, "five places in this region");
  assert.deepEqual(await g(() => window.__gta.roam().found), [], "a fresh browser has found nothing");
  await press("#go");
  await page.waitForFunction(() => window.__gta.state.phase === "play", null, LONG);

  // the walk begins inside the village: it is found at once, and the HUD says what kind of place it is. Read in the
  // same page task that sees the place found: the notice is there from that frame, faint, and then comes in.
  const first = await (await page.waitForFunction(() => {
    const e = document.getElementById("placefound"), t = (id) => document.getElementById(id).textContent;
    return window.__gta.roam().found.includes("Capernaum")
      && { name: t("placename"), count: t("placecount"), note: t("placenote"), shown: !e.hidden && getComputedStyle(e).display !== "none" && Number(getComputedStyle(e).opacity) >= 0.2 };
  }, null, LONG)).jsonValue();
  assert.deepEqual(first, { name: "Cafarnaum", count: "Lugar encontrado · 1 de 5", note: "Lugar com fonte", shown: true }, "the found place is announced");
  // fully in and inside the screen, with nothing above it in the tree hiding it. (The HUD takes no pointer events, so
  // "what is at its centre" always answers the canvas: that test said nothing and was dropped. The picture is looked at.)
  const opaque = () => { const e = document.getElementById("placefound"), b = e.getBoundingClientRect();
    let visible = true;
    for (let n = e; n && n !== document.documentElement; n = n.parentElement) { const c = getComputedStyle(n);
      visible &&= c.display !== "none" && c.visibility === "visible" && c.opacity === "1"; }
    return !e.hidden && getComputedStyle(e).opacity === "1"
      && { inView: b.width > 0 && b.height > 0 && b.left >= 0 && b.right <= innerWidth && b.top >= 0 && b.bottom <= innerHeight, visible }; };
  const seen = await (await page.waitForFunction(opaque, null, LONG)).jsonValue();
  assert.deepEqual(seen, { inView: true, visible: true }, "the notice is drawn opaque inside the screen");
  await shot("0-lugar");
  assert.deepEqual(await g(opaque), { inView: true, visible: true }, "the notice was still fully there when the picture was taken");
  // Second load, on the fast clock, for the rest: the walk resumes where it was and the place stays found
  await load();
  assert.deepEqual(await g(() => window.__gta.roam().found), ["Capernaum"], "the place found is remembered across a reload");
  await press("#go");
  await page.waitForFunction(() => window.__gta.state.phase === "play", null, LONG);
  assert.equal(await g(() => window.__gta.roam().phase), "off", "no exploring mode while the episode is played");

  // the three missions, by the debug hooks
  const P = await g(() => window.__gta.meta.points);
  const head = (a, b) => Math.atan2(b[0] - a[0], -(b[1] - a[1]));
  const tp = (x, z, h) => g(([x, z, h]) => window.__gta.teleport(x, z, h), [x, z, h]);
  await tp(P.beach[0], P.beach[1], head(P.start, P.beach));
  await page.waitForFunction(() => window.__gta.state.mission === 1, null, LONG);
  await tp(P.simao[0] + (P.beach[0] - P.simao[0]) * 0.015, P.simao[1] + (P.beach[1] - P.simao[1]) * 0.015, head(P.beach, P.simao));
  await page.waitForFunction(() => window.__gta.state.promptVisible, null, LONG);
  await g(() => window.__gta.act());
  await page.waitForFunction(() => window.__gta.state.mission === 2, null, LONG);
  await tp(P.barco_margem[0] + (P.simao[0] - P.barco_margem[0]) * 0.03, P.barco_margem[1] + (P.simao[1] - P.barco_margem[1]) * 0.03, head(P.simao, P.barco));
  await page.waitForFunction(() => window.__gta.state.promptVisible, null, LONG);
  await g(() => window.__gta.act());
  await page.waitForFunction(() => window.__gta.state.phase === "done", null, LONG);
  assert.deepEqual(await g(() => window.__gta.roam().found), ["Capernaum", "margem", "redes", "barco"], "the passage's places were found on the way");
  assert.equal(await text("#placecount"), "Lugar encontrado · 4 de 5");
  assert.equal(await text("#placenote"), "Marcos 1:20 · Posição escolhida pelo jogo");

  // the end card offers to keep exploring; until then nothing roams
  await page.waitForFunction(() => !document.getElementById("end").hidden, null, LONG);
  assert.equal(await text("#roam"), "Continuar explorando");
  assert.equal(await text("#again"), "Jogar de novo");
  assert.equal(await g(() => window.__gta.roam().phase), "off");
  await shot("1-fim");
  await press("#roam");
  await page.waitForFunction(() => window.__gta.roam().phase === "return" && document.getElementById("end").hidden, null, LONG);
  // The way back opens with its narrative, shown for 7 s of game time, and its line is the next verse, still unread,
  // so it asks for the Bible (tools/check_bible.mjs checks the panel).
  // Read the notice in the same page task: separate reads outlast the narrative on a software
  // renderer (they did on b1959be, where the label was read after the Bible had been opened and closed).
  const NARRATIVE = "Os que foram chamados agora caminham com ele. A trilha sobe de volta à vila.";
  const opening = await (await page.waitForFunction(() => {
    const t = (s) => document.querySelector(s)?.textContent ?? null, scene = document.getElementById("scene-development");
    return t("#mk") === "EPÍLOGO" && { objective: t("#objt"), dist: t("#dist"), label: t(".journey-label"), body: t(".journey-body"),
      allPresent: window.__gta.followers().length === 4, scene: scene && !scene.hidden ? scene.textContent : null };
  }, null, LONG)).jsonValue();
  const { allPresent, ...intro } = opening;
  assert.deepEqual(intro, { objective: "Abra a Bíblia", dist: "Marcos 1:21", label: "Narrativa do jogo", body: NARRATIVE,
    scene: allPresent ? null : "Cena em desenvolvimento · personagens em preparação." });
  await g(() => window.__gta.openBible());
  await page.waitForFunction(() => document.getElementById("biblia")?.open === true, null, LONG);
  await page.keyboard.press("Escape");
  await page.waitForFunction(() => document.getElementById("biblia")?.open === false && document.getElementById("objt").textContent === "Volte a Cafarnaum", null, LONG);
  assert.equal(await text("#objt"), "Volte a Cafarnaum");
  assert.match(await text("#dist"), /^\d+ m$/);
  // by now the narrative may have given way to the guidance; either is right, each under its own label
  const journey = await g(() => ({ label: document.querySelector(".journey-label").textContent, body: document.querySelector(".journey-body").textContent }));
  assert.ok((journey.label === "Narrativa do jogo" && journey.body === NARRATIVE) || (journey.label === "Orientação" && journey.body === "Suba pela trilha até as casas."),
    `after the Bible the journey line is the narrative or the guidance: ${JSON.stringify(journey)}`);
  assert.equal(await shown("#sub"), false, "no line on screen yet");
  assert.deepEqual(await g(() => window.__gta.narrativeFollowers().sort()), ["andre", "joao", "simao", "tiago"], "the four follow him in the story");
  // The debug jump from the nets to the boat can leave Simão more than 100 m behind.
  // A loaded rig outside the visibility radius must not produce a phantom radar dot.
  const checkFollowers = async () => {
    const drawn = await g(() => {
      const game = window.__gta, hero = game.player.pos, npc = game.npc(), cast = game.cast(), scene = game.characters();
      const actors = [{ id: "simao", ...npc }, ...cast.slots].map(a => {
        const p = a.navigation?.pos;
        return { id: a.id, status: a.status, pos: p, distance: p && Math.hypot(hero.x - p.x, hero.z - p.z) };
      });
      return { cast: cast.enabled, actors, drawn: scene.rendered.filter(a => a.role === "npc" && a.skinnedMeshes > 0).map(a => a.id).sort(),
        followers: game.followers().map(f => f.id).sort(), radar: scene.radarFollowers.map(f => f.id).sort() };
    });
    const allowed = drawn.cast ? ["andre", "joao", "simao", "tiago"] : ["simao"];
    assert.ok(drawn.actors.every(a => allowed.includes(a.id)), "only approved actors can join the group");
    const ready = drawn.actors.filter(a => a.status === "ready");
    assert.ok(ready.every(a => Number.isFinite(a.distance)), "every ready companion has a position");
    const expected = ready.filter(a => a.distance <= 100).map(a => a.id).sort();
    assert.deepEqual(drawn.drawn, expected, "every nearby ready companion is drawn with a rig");
    assert.deepEqual(drawn.followers, expected, "every visible companion follows");
    assert.deepEqual(drawn.radar, expected, "the radar matches the visible companions");
    return drawn;
  };
  r.boat = await checkFollowers();
  r.simao = r.boat.actors[0].status;
  await shot("2-epilogo");
  if (r.simao === "ready" && !r.boat.followers.includes("simao")) {
    const p = r.boat.actors[0].pos;
    await tp(p.x + 2, p.z, 0);
    await page.waitForFunction(() => window.__gta.npc().actor?.visible, null, LONG);
    r.regrouped = await checkFollowers();
    assert.ok(r.regrouped.radar.includes("simao"), "Simão returns to the group when the player gets close again");
  }

  // he can walk again (the episode's end had stopped him): a few game seconds forward change his position
  if (!touch) {
    const before = await g(() => ({ ...window.__gta.player.pos }));
    const t1 = (await g(() => window.__gta.state.time)) + 1.5;
    await page.keyboard.down("KeyW");
    await page.waitForFunction((t) => window.__gta.state.time >= t, t1, LONG);
    await page.keyboard.up("KeyW");
    const after = await g(() => ({ ...window.__gta.player.pos }));
    r.walkedM = +Math.hypot(after.x - before.x, after.z - before.z).toFixed(2);
    assert.ok(r.walkedM > 0.5, `walking works while exploring (${r.walkedM} m)`);
  }

  // back in the village: the clause of Mark 1:21, literal, with its reference
  await tp(P.start[0], P.start[1] + 10, head(P.beach, P.start));
  // Capture the text and visibility in the same frame, before the short line expires.
  const verse = await (await page.waitForFunction(() => {
    const game = window.__gta;
    if (game.roam().phase !== "line" || document.getElementById("sub").hidden) return false;
    const c = game.cine(), journey = document.getElementById("journey");
    return { text: document.getElementById("subt").textContent, ref: document.getElementById("subr").textContent,
      journey: !journey.hidden && getComputedStyle(journey).display !== "none", cine: { why: c.why, shot: !!c.shot } };
  }, null, LONG)).jsonValue();
  assert.equal(verse.text, "“Eles entraram em Cafarnaum”");
  assert.equal(verse.ref, "BÍBLIA LIVRE · MARCOS 1:21");
  assert.equal(verse.journey, false, "the game's own words yield to Scripture");
  r.cine = verse.cine;
  await shot("3-fala");
  await page.waitForFunction(() => window.__gta.roam().phase === "free", null, LONG);
  // Near Cafarnaum the next teaching scene takes precedence. Verify its
  // destination and the action at the computed courtyard without starting it.
  const court = await g(() => window.__gta.teaching().layout.teaching.court);
  const checkTeaching = async () => {
    await page.waitForFunction(() => window.__gta.teaching().state.phase === "walk"
      && document.getElementById("mk").textContent === "CAFARNAUM · ENSINAMENTOS" && document.getElementById("sub").hidden
      && document.getElementById("dist").textContent === Math.round(window.__gta.teaching().view.dist) + " m", null, LONG);
    assert.deepEqual(await g(() => window.__gta.teaching().view.goal), court);
    assert.equal(await text("#objt"), "Vá ao lugar onde a cidade se reúne");
    const p = await g(() => ({ ...window.__gta.player.pos }));
    assert.equal(await text("#dist"), `${Math.round(Math.hypot(p.x - court.x, p.z - court.z))} m`);
  };
  await tp(...P.start, head(P.start, P.beach));
  await checkTeaching();
  await tp(court.x, court.z, 0);
  await page.waitForFunction(() => window.__gta.teaching().state.phase === "ready" && window.__gta.actions().receiver.to === "mission", null, LONG);
  assert.equal(await text("#objt"), "Comece a ensinar");
  assert.equal(await text(touch ? "#actt" : "#promptt"), "Ensinar");
  assert.ok(await shown(touch ? "#act" : "#prompt"), "teaching action is visible at the courtyard");
  await shot("3-patio");
  // The courtyard is at most 60 m from the start. One third of the way
  // to the beach is in the overlap between the local and regional guides.
  const corridor = P.start.map((v, i) => v + (P.beach[i] - v) / 3);
  await tp(...corridor, head(P.start, P.beach));
  await checkTeaching();
  await page.waitForFunction(() => document.querySelector(".journey-label").textContent === "Orientação", null, LONG);
  await checkGuide(page, "Lugares encontrados: 4 de 5. O mais próximo por encontrar fica a noroeste.", touch ? "touch" : "mouse");
  // Outside town, the remaining discovery is once again the main objective.
  await tp(...P.beach, head(P.beach, P.start));
  await page.waitForFunction(() => document.getElementById("mk").textContent === "EXPLORAÇÃO LIVRE" && document.getElementById("sub").hidden, null, LONG);
  assert.equal(await text("#objt"), "Encontre os lugares da região");
  // From the shore (-12, 335) the lookout (-264, -300) is 683 m away,
  // 21.6 degrees west of north, inside the compass's north sector.
  assert.equal(await text("#dist"), "683 m");
  await page.waitForFunction(() => document.querySelector(".journey-label").textContent === "Orientação", null, LONG);
  assert.equal(await text(".journey-body"), "Lugares encontrados: 4 de 5. O mais próximo por encontrar fica a norte.");
  await shot("4-livre");

  // the lookout: a place only the relief gives, named by the game and labelled as such
  const top = places.find((p) => p.id === "mirante");
  await tp(top.x, top.z, head([top.x, top.z], P.beach));
  await page.waitForFunction(() => window.__gta.roam().found.length === 5, null, LONG);
  assert.equal(await text("#placename"), "Mirante do mar da Galileia");
  assert.equal(await text("#placecount"), "Lugar encontrado · 5 de 5");
  assert.equal(await text("#placenote"), "Nome do jogo sobre o relevo real");
  await page.waitForFunction(() => document.querySelector(".journey-body").textContent === "Todos os 5 lugares desta região foram encontrados.", null, LONG);
  assert.equal(await text(".journey-label"), "Orientação");
  assert.equal(await text("#objt"), "Explore a região");
  assert.equal(await text("#dist"), "");
  await shot("5-mirante");

  // the edge of the region: said before the invisible limit stops him
  const edgeAt = await g(() => { const G = window.__gta; return G.meta.size / 2 - 60 - 20; });
  await tp(0, -edgeAt, 0);
  await page.waitForFunction(() => document.querySelector(".journey-body").textContent.startsWith("Aqui termina"), null, LONG);
  assert.equal(await text(".journey-body"), "Aqui termina a região desta versão. Volte em direção a Cafarnaum.");
  assert.equal(await text(".journey-label"), "Orientação");
  const warning = page.locator("#hud .journey-body");
  assert.ok(await warning.isVisible(), "the map-edge warning remains visible on small screens");
  const box = await warning.boundingBox(), viewport = page.viewportSize();
  assert.ok(box.x >= -1 && box.y >= -1 && box.x + box.width <= viewport.width + 1
    && box.y + box.height <= viewport.height + 1, "the warning fits inside the viewport");
  r.edgeM = +(await g(() => window.__gta.roam().edge)).toFixed(1);
  assert.ok(r.edgeM > 0 && r.edgeM <= 40, `inside the region, within the notice distance (${r.edgeM} m)`);
  await shot("6-limite");

  // the map opens while exploring too (it used to need a mission in play)
  await press("#mapbtn");
  await page.waitForFunction(() => document.getElementById("worldmap")?.open === true, null, LONG);
  await page.keyboard.press("Escape");
  await page.waitForFunction(() => document.getElementById("worldmap")?.open === false, null, LONG);

  // what was found is kept in this browser, and a finished episode can be skipped to walk the region with the four
  await load();
  assert.equal(await g(() => window.__gta.roam().found.length), 5, "found places survive a reload");
  assert.equal(await text("#go"), "Jogar de novo");
  assert.equal(await text("#novo"), "Explorar a região");
  await press("#novo");
  await page.waitForFunction(() => window.__gta.roam().phase === "free" && window.__gta.state.phase === "done", null, LONG);
  await checkTeaching();
  assert.equal(await g(() => window.__gta.narrativeFollowers().length), 4, "the four are with him in the story");
  assert.equal(await g(() => document.querySelectorAll("#counter i.on").length), 4, "the counter is drawn full without a mission having run");
  assert.equal(await shown("#sub"), false, "no line is replayed for a player who only came to explore");
  await tp(...corridor, head(P.start, P.beach));
  await checkTeaching();
  await page.waitForFunction(() => document.querySelector(".journey-label").textContent === "Orientação", null, LONG);
  await checkGuide(page, "Todos os 5 lugares desta região foram encontrados.", touch ? "touch" : "mouse");
  await tp(...P.beach, head(P.beach, P.start));
  await page.waitForFunction(() => document.getElementById("mk").textContent === "EXPLORAÇÃO LIVRE", null, LONG);
  assert.equal(await text("#objt"), "Explore a região");
  assert.equal(await text("#dist"), "");
  const save = await g(() => { const s = window.__gta.save(); return { current: s.current, completions: Object.values(s.episodes)[0]?.completions }; });
  assert.deepEqual(save, { current: null, completions: 1 }, "exploring leaves the saved record as it was");
  await shot("7-explorar");

  // The optional fauna (fauna-renderer.ts) gives each asset 30 s of real time. On a software renderer that expires,
  // its texture loads are aborted and GLTFLoader logs "Couldn't load texture blob:". Only when the game itself
  // reported that timeout are those lines set apart, and counted in the report; any other error fails the check.
  const faunaTimedOut = warnings.some((w) => /Animal opcional indisponível/.test(w) && /timed out|TimeoutError/i.test(w));
  const real = faunaTimedOut ? errors.filter((e) => !/^THREE\.GLTFLoader: Couldn't load texture blob:/.test(e)) : errors;
  assert.deepEqual(real, [], `no page, console or HTTP errors (warnings: ${JSON.stringify(warnings.slice(0, 6))})`);
  r.errors = real.length; r.faunaTimedOut = faunaTimedOut; r.faunaTextureErrorsSetApart = errors.length - real.length;
  report.runs[name] = r;
  console.log(`${name}: ok ${JSON.stringify(r.cine)}${r.walkedM !== undefined ? `, andou ${r.walkedM} m` : ""}, limite a ${r.edgeM} m` +
    (faunaTimedOut ? `; fauna opcional expirou neste renderizador (30 s reais): ${r.faunaTextureErrorsSetApart} erros de textura dela postos à parte` : ""));
  await browser.close();
}

// As in check_touch, a slow software renderer can run the two viewports in separate processes.
const only = process.env.ONLY?.split(",");
assert.ok(!only || only.every(name => ["celular", "pc"].includes(name)), "unknown ONLY viewport");
if (!only || only.includes("celular")) await run("celular", { viewport: { width: 390, height: 844 }, hasTouch: true, isMobile: true, deviceScaleFactor: 1 });
if (!only || only.includes("pc")) await run("pc", { viewport: { width: 1280, height: 800 } });
writeFileSync(`${OUT}/report.json`, JSON.stringify(report, null, 1));
console.log(JSON.stringify({ ok: true, runs: Object.keys(report.runs) }));
