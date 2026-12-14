// The Temple episode's page (templo.html): draws what game.ts holds and feeds it the controls. Everything that
// decides something (missions, people, physics, layout) is in the modules beside this one and is tested without a
// browser; here are only the renderer, the camera, the models and the HUD.
import * as THREE from "three/webgpu";
import data from "../data/templo.json";
import "./templo.css";
import { Input } from "../input.ts";
import { ResidentLibrary } from "../resident-models.ts";
import { ResidentActor } from "../resident-actor.ts";
import { DEFAULT_EXPOSURE, TONE_MAPPING, parseTone } from "../look.ts";
import { BUILD_SHA } from "../build-info.ts";
import { TemploGame } from "./game.ts";
import { COURT } from "./layout.ts";
import { counter, type Event, type TemploData } from "./missions.ts";
import { createHeavePose, heaveCurve, HEAVE_S, loadHero } from "./hero.ts";
import { boxGeometry, buildCourt, cageGeometry, chairGeometry, coinMesh, loadCourtMaterials, stoolGeometry, tableGeometry } from "./scene.ts";
import { CourtSound } from "./sound.ts";

const ep = data as TemploData;
const $ = <T extends HTMLElement = HTMLElement>(id: string) => document.getElementById(id) as T;
const params = new URLSearchParams(location.search);
const mobile = matchMedia("(pointer: coarse)").matches;
const WALK = 2.3, RUN = 4.4;

async function boot() {
  const canvas = $<HTMLCanvasElement>("c"), stage = $("stage"), go = $<HTMLButtonElement>("go");
  const say = (text: string) => { stage.textContent = text; };
  $("start-ref").textContent = ep.ref_pt;

  say("Preparando a imagem");
  const renderer = new THREE.WebGPURenderer({ canvas, antialias: true, forceWebGL: params.get("gl") === "1" });
  renderer.setPixelRatio(Math.min(devicePixelRatio, mobile ? 1.5 : 2));
  renderer.setSize(innerWidth, innerHeight, false);
  renderer.toneMapping = TONE_MAPPING[parseTone(params.get("tone"))];
  renderer.toneMappingExposure = DEFAULT_EXPOSURE;
  renderer.shadowMap.enabled = true;
  renderer.shadowMap.type = THREE.PCFShadowMap;
  await renderer.init();
  const backend = (renderer.backend as unknown as { isWebGPUBackend?: boolean }).isWebGPUBackend ? "WebGPU" : "WebGL2";

  say("Recebendo o pátio, o personagem e as pessoas");
  const abort = new AbortController(), library = new ResidentLibrary(), loader = new THREE.TextureLoader(), base = import.meta.env.BASE_URL;
  const [game, materials, actor, , background, environment] = await Promise.all([
    TemploGame.create(ep), loadCourtMaterials(mobile), loadHero(abort.signal), library.load(mobile, abort.signal),
    loader.loadAsync(base + "textures/sky/clouds-background.webp"), loader.loadAsync(base + "textures/sky/clouds-environment.webp"),
  ]);
  say("Montando o pátio");

  const scene = new THREE.Scene();
  background.colorSpace = environment.colorSpace = THREE.SRGBColorSpace;
  environment.mapping = THREE.EquirectangularReflectionMapping;
  const dome = new THREE.Mesh(new THREE.SphereGeometry(900, 48, 24), new THREE.MeshBasicMaterial({ map: background, side: THREE.BackSide, fog: false, depthWrite: false, toneMapped: false }));
  dome.rotation.y = -0.38; dome.renderOrder = -1; scene.add(dome);
  scene.environment = environment; scene.environmentRotation.y = -0.38; scene.environmentIntensity = 0.6;
  scene.add(new THREE.HemisphereLight(0xcfe0f5, 0x9c8a66, 1.15));
  const sunDir = new THREE.Vector3(0.52, 0.82, 0.56).normalize();
  const sun = new THREE.DirectionalLight(0xfff0d4, 2.9);
  sun.castShadow = true;
  sun.shadow.mapSize.set(mobile ? 2048 : 4096, mobile ? 2048 : 4096);
  const sc = sun.shadow.camera; sc.left = -24; sc.right = 24; sc.top = 24; sc.bottom = -24; sc.near = 1; sc.far = 160;
  sun.shadow.bias = -0.0004; sun.shadow.normalBias = 0.03;
  scene.add(sun, sun.target);

  scene.add(buildCourt(game.layout, materials));

  // furniture and coins: one mesh per body, posed from the physics each frame
  const shapes = { mesa: tableGeometry(), cadeira: chairGeometry(), banco: stoolGeometry(), gaiola: cageGeometry(), caixa: boxGeometry() };
  const pieces = game.physics.pieces.map(piece => {
    const mesh = new THREE.Mesh(shapes[piece.kind], piece.kind === "gaiola" ? materials.wicker : piece.kind === "caixa" || piece.kind === "banco" ? materials.darkWood : materials.wood);
    mesh.name = piece.id; mesh.castShadow = mesh.receiveShadow = true; mesh.matrixAutoUpdate = false;
    scene.add(mesh);
    return { piece, mesh, fresh: true };
  });
  const coins = coinMesh(game.physics.coins.length, materials.coin);
  scene.add(coins);
  const m4 = new THREE.Matrix4(), v3 = new THREE.Vector3(), q4 = new THREE.Quaternion(), one = new THREE.Vector3(1, 1, 1);
  const coinSize = new THREE.Vector3(1.3, 1.5, 1.3);       // drawn a little over their physical size: at four metres a true coin is a single pixel
  const coinFresh = new Uint8Array(game.physics.coins.length).fill(1);
  const syncBodies = () => {
    for (const p of pieces) {
      if (!p.fresh && p.piece.body.isSleeping()) continue;
      const t = p.piece.body.translation(), r = p.piece.body.rotation();
      p.mesh.matrix.compose(v3.set(t.x, t.y, t.z), q4.set(r.x, r.y, r.z, r.w), one);
      p.mesh.matrixWorldNeedsUpdate = true; p.fresh = !p.piece.body.isSleeping();
    }
    let moved = false;
    game.physics.coins.forEach((body, i) => {
      const asleep = body.isSleeping();
      if (asleep && !coinFresh[i]) return;
      const t = body.translation(), r = body.rotation();
      coins.setMatrixAt(i, m4.compose(v3.set(t.x, t.y, t.z), q4.set(r.x, r.y, r.z, r.w), coinSize));
      coinFresh[i] = asleep ? 0 : 1; moved = true;
    });
    if (moved) coins.instanceMatrix.needsUpdate = true;
  };
  syncBodies();

  // the people: the village's own adult residents, dressed from the same wardrobe
  const loaded = [...library.models.values()];
  const figures = game.people.people.map(person => {
    const model = library.models.get(person.spot.model) ?? loaded[person.spot.model % Math.max(1, loaded.length)];
    if (!model) return null;                       // a figure that did not arrive is left out, never replaced by a stand-in
    const figure = new ResidentActor(model, person.spot.palette);
    figure.root.userData.character = { id: person.spot.id, role: "npc", source: `residents-r16/${model.spec.id}` };
    scene.add(figure.root);
    return { person, figure };
  }).filter(f => f !== null);

  const hero = actor.root;
  scene.add(hero);
  const heave = createHeavePose(hero);

  const camera = new THREE.PerspectiveCamera(mobile && innerHeight > innerWidth ? 62 : 52, innerWidth / innerHeight, 0.1, 2000);
  const cam = { yaw: 0, pitch: 0.2, dist: 4.5, idle: 9, shake: 0, pos: new THREE.Vector3(COURT.start.x, 2.4, COURT.start.z + 4.6), look: new THREE.Vector3(COURT.start.x, 1.4, COURT.start.z) };
  const input = new Input(canvas, $("joy"), $("knob"), $("act"));
  const sound = new CourtSound();

  // HUD
  const hud = $("hud"), objective = $("objective"), count = $("count"), sub = $("sub"), act = $("act"), fps = $("fps");
  $("ref").textContent = `${ep.ref_pt} · ${ep.lugar}`;
  if (params.has("debug")) fps.hidden = false;
  let shownLine: string | null = null, shownObjective = -1, shownCount = "", ended = false, visYaw = 0, heaveT = -1, clock = 0;
  const onEvent = (e: Event) => {
    if (e.type === "windup") heaveT = 0;
    else if (e.type === "flip") cam.shake = e.kind === "mesa" ? 0.5 : 0.25;
    else if (e.type === "line") sound.chime(e.fala.versiculo === "Matt.21.13");
    else if (e.type === "episode-done") setTimeout(finish, 1400);
  };
  const finish = () => {
    if (ended) return; ended = true;
    $("verses").replaceChildren(...["Matt.21.12", "Matt.21.13"].map((key, i) => {
      const p = document.createElement("p"), b = document.createElement("b");
      b.textContent = `Mateus 21:${12 + i}`; p.append(b, ep.versiculos[key]);
      return p;
    }));
    $("parallels").textContent = `O mesmo momento em ${ep.paralelos.join(" · ")}.`;
    $("level-note").textContent = ep.nivel.nota;
    $("end").hidden = false; input.setSuspended(true); document.exitPointerLock?.();
    $("again").focus();
  };
  $("again").addEventListener("click", () => location.reload());

  const resize = () => {
    renderer.setSize(innerWidth, innerHeight, false);
    camera.aspect = innerWidth / innerHeight; camera.fov = mobile && innerHeight > innerWidth ? 62 : 52; camera.updateProjectionMatrix();
  };
  addEventListener("resize", resize);

  let last = performance.now(), frames = 0, fpsClock = 0, fpsNow = 0;
  const fpsLog: number[] = [];
  function frame(now: number) {
    const dt = Math.min(0.05, Math.max(0.001, (now - last) / 1000)); last = now; clock += dt;
    frames++; fpsClock += dt;
    if (fpsClock >= 0.5) { fpsNow = frames / fpsClock; fpsLog.push(fpsNow); if (fpsLog.length > 240) fpsLog.shift(); frames = 0; fpsClock = 0; fps.textContent = `${fpsNow.toFixed(0)} fps · ${backend}`; }

    input.poll();
    const look = input.takeLook(), action = input.takeAction(), h = game.hero, s = game.state;
    if (look.dx || look.dy) { cam.yaw += look.dx * 0.0042; cam.pitch = Math.max(-0.12, Math.min(0.95, cam.pitch + look.dy * 0.003)); cam.idle = 0; }
    else cam.idle += dt;
    const fx = Math.sin(cam.yaw), fz = -Math.cos(cam.yaw), speed = input.run ? RUN : WALK;
    const vx = (Math.cos(cam.yaw) * input.move.x + fx * input.move.y) * speed, vz = (Math.sin(cam.yaw) * input.move.x + fz * input.move.y) * speed;
    game.walk(vx, vz, dt);
    for (const e of game.update(dt, action)) onEvent(e);

    // the character
    visYaw += (((h.heading - visYaw + Math.PI) % (2 * Math.PI) + 2 * Math.PI) % (2 * Math.PI) - Math.PI) * Math.min(1, dt * 12);
    const speaking = s.phase === "line" && game.mission.id === "palavra";
    if (heaveT >= 0) { heaveT += dt; if (heaveT > HEAVE_S) heaveT = -1; }
    const pose = heaveCurve(heaveT);
    heave.restore();
    actor.update(h.speed, dt, speaking);
    heave.apply(pose.crouch, pose.lift);
    hero.position.set(h.x, -heave.drop, h.z);
    hero.rotation.y = -visYaw;

    // the people
    for (const { person: p, figure } of figures) {
      figure.root.visible = p.mode !== "gone";
      if (p.mode === "gone") continue;
      const d2 = (p.x - h.x) ** 2 + (p.z - h.z) ** 2;
      figure.update({ x: p.x, y: 0, z: p.z, heading: p.heading, height: p.spot.height, build: p.spot.build, stride: p.stride, speed: p.speed,
        look: p.look, gesture: p.seated > 0.5 || p.mode === "home" ? p.gesture : "idle", time: clock, phase: p.spot.model * 1.3, lod: d2 < 81 ? 0 : d2 < 484 ? 1 : 2 }, dt);
      if (p.seated > 0.001) {
        // seated: hips down to the seat, thighs forward, shins down
        const b = figure.bones, k = p.seated;
        b[0].position.y -= 0.42 * k;
        for (const leg of [3, 8]) { b[leg].rotation.x += (-1.45 - b[leg].rotation.x) * k; b[leg + 1].rotation.x += (1.5 - b[leg + 1].rotation.x) * k; b[leg + 2].rotation.x += (-0.05 - b[leg + 2].rotation.x) * k; }
      }
    }

    syncBodies();
    for (const t of game.physics.thuds) { sound.thud(t.strength, t.kind); if (t.kind === "mesa") cam.shake = Math.max(cam.shake, t.strength * 0.8); }
    game.physics.thuds.length = 0;
    sound.coins(game.physics.coinNoise(), dt);

    // the camera: behind the character, turned by the player; it comes round on its own after a while of walking
    if (cam.idle > 1.6 && h.speed > 0.6) cam.yaw += (((h.heading - cam.yaw + Math.PI) % (2 * Math.PI) + 2 * Math.PI) % (2 * Math.PI) - Math.PI) * Math.min(1, dt * 0.9);
    const flat = Math.cos(cam.pitch) * cam.dist;
    let cx = h.x - Math.sin(cam.yaw) * flat, cz = h.z + Math.cos(cam.yaw) * flat;
    const inGate = Math.abs(h.x - COURT.gate.x) < COURT.gate.half && h.z > COURT.hz - 1.2;
    if (h.z < COURT.hz && !inGate) { cx = Math.max(-COURT.hx + 0.5, Math.min(COURT.hx - 0.5, cx)); cz = Math.max(-COURT.hz + 0.5, Math.min(COURT.hz - 0.5, cz)); }
    else if (h.z >= COURT.hz - 1.2) cx = Math.max(-COURT.gate.half + 0.4 + (h.z > COURT.hz + 1.4 ? -30 : 0), Math.min(COURT.gate.half - 0.4 + (h.z > COURT.hz + 1.4 ? 30 : 0), cx));
    const k = Math.min(1, dt * 9);
    cam.pos.x += (cx - cam.pos.x) * k; cam.pos.z += (cz - cam.pos.z) * k; cam.pos.y += (1.55 + Math.sin(cam.pitch) * cam.dist - cam.pos.y) * k;
    cam.look.x += (h.x - cam.look.x) * k; cam.look.z += (h.z - cam.look.z) * k; cam.look.y += (1.42 - heave.drop * 0.5 - cam.look.y) * k;
    cam.shake = Math.max(0, cam.shake - dt * 2.4);
    const jolt = cam.shake * cam.shake * 0.06;
    camera.position.set(cam.pos.x + Math.sin(clock * 61) * jolt, cam.pos.y + Math.cos(clock * 53) * jolt, cam.pos.z);
    camera.lookAt(cam.look);
    sun.target.position.set(h.x, 0, h.z); sun.position.copy(sun.target.position).addScaledVector(sunDir, 70);

    // the HUD
    if (s.phase !== "intro" && shownObjective !== s.mission) { shownObjective = s.mission; objective.textContent = game.mission.objetivo; }
    const c = counter(s, ep, game.targets()), text = c ? `${game.mission.id === "mesas" ? "Mesas" : "Cadeiras"} ${c.done}/${c.total}` : "";
    if (text !== shownCount) { shownCount = text; count.textContent = text; count.hidden = !text; }
    const prompt = s.promptVisible && !ended;
    if (act.hidden === prompt) { act.hidden = !prompt; $("actt").textContent = game.mission.acao ?? ""; }
    const line = s.line?.texto ?? null;
    if (line !== shownLine) { shownLine = line; sub.hidden = !line; if (s.line) { $("subt").textContent = s.line.texto; $("subc").textContent = `Bíblia Livre · ${s.line.ref}`; } }

    renderer.render(scene, camera);
  }

  // warm up: compile what the first frame needs before the card can be closed
  camera.position.copy(cam.pos); camera.lookAt(cam.look);
  await renderer.compileAsync(scene, camera);
  await renderer.setAnimationLoop(frame);
  go.disabled = false; go.textContent = "Entrar no Templo"; say(`${backend} · ${BUILD_SHA.slice(0, 7)}`);
  go.addEventListener("click", () => {
    $("start").hidden = true; hud.hidden = false; sound.start();
    for (const e of game.begin()) onEvent(e);
    canvas.focus();
  });
  go.focus();

  (window as unknown as { __templo: unknown }).__templo = {
    game, cam, backend, build: BUILD_SHA, fpsLog,
    teleport(x: number, z: number, heading?: number) { game.hero.x = x; game.hero.z = z; if (heading !== undefined) { game.hero.heading = heading; cam.yaw = heading; } },
    act() { input.queueAction(); },
    /** Draws `frames` game frames back to back and waits for the GPU to finish them: what the machine can produce,
     * measured without waiting for the screen (a preview pane hands out few frames of its own). */
    async bench(frames = 240) {
      const device = (renderer.backend as unknown as { device?: GPUDevice }).device, t0 = performance.now();
      for (let i = 0; i < frames; i++) frame(last + 1000 / 60);
      await device?.queue.onSubmittedWorkDone();
      const ms = (performance.now() - t0) / frames;
      return { frames, msPerFrame: +ms.toFixed(2), fps: +(1000 / ms).toFixed(1), gpuWaited: !!device, size: [canvas.width, canvas.height] };
    },
    /** Runs the game `seconds` ahead at 60 steps a second, drawing each one: a hidden tab is given few frames of its own. */
    step(seconds: number) { for (let i = Math.round(seconds * 60); i > 0; i--) frame(last + 1000 / 60); },
    info: () => ({ backend, build: BUILD_SHA, fps: fpsNow, mission: game.mission.id, phase: game.state.phase, turned: [...game.state.turned],
      people: figures.length, visible: figures.filter(f => f.figure.root.visible).length, awake: game.physics.awake(),
      calls: (renderer.info as unknown as { render?: { drawCalls?: number; triangles?: number } }).render ?? null,
      heroBones: actor.diagnostics().bones, clips: actor.diagnostics().clips, heave: heave.available }),
  };
}

boot().catch(error => {
  console.error(error);
  const go = document.getElementById("go") as HTMLButtonElement | null, stage = document.getElementById("stage");
  if (go) go.textContent = "Não foi possível abrir o pátio";
  if (stage) stage.textContent = error instanceof Error ? error.message : String(error);
});
