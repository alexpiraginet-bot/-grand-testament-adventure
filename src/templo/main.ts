// The Temple episode's page (templo.html): draws what game.ts holds and feeds it the controls. Everything that
// decides something (missions, people, physics, layout) is in the modules beside this one and is tested without a
// browser; here are only the renderer, the camera, the models and the HUD.
import * as THREE from "three/webgpu";
import data from "../data/templo.json";
import "../neural-display.css";
import "./templo.css";
import { readPreferences } from "../preferences.ts";
import { DisplayCamera } from "../display-camera.ts";
import { viewAspect, desktopBuffer } from "../desktop-view.ts";
import { installedHost } from "../neural-shared.ts";
import { parseDesktopFrame } from "../neural-format.ts";
import { gpuReader } from "../neural-gpu.ts";
import { localDisplay } from "../neural-display.ts";
import { createPostFx, parseAo } from "../postfx.ts";
import { chapterHref, type Chapter } from "../episode-links.ts";
import { currentTabTrip, followsHere } from "../return-trip.ts";
import { LocalSaveStore, recordMission } from "../save.ts";
import { courtOrbit } from "./camera.ts";
import { templePad } from "./pad.ts";
import { eastDoor } from "./east-door.ts";
import { galleries, pilgrimAt } from "./pilgrims.ts";
import { Input } from "../input.ts";
import { ResidentLibrary } from "../resident-models.ts";
import { ResidentActor } from "../resident-actor.ts";
import { DEFAULT_EXPOSURE, TONE_MAPPING, parseTone } from "../look.ts";
import { BUILD_SHA } from "../build-info.ts";
import { TemploGame } from "./game.ts";
import { COURT } from "./layout.ts";
import { counter, WINDUP_S, type Event, type TemploData } from "./missions.ts";
import { createHeavePose, heaveCurve, HEAVE_S, loadHero, type HeaveEdge } from "./hero.ts";
import { boxGeometry, buildCourt, cageGeometry, chairGeometry, coinMesh, footContacts, loadCourtMaterials, stoolGeometry, tableGeometry } from "./scene.ts";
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
  const prefs = readPreferences(), nativeHost = installedHost(window);
  const desktop = parseDesktopFrame(location.hostname, location.hash, !!nativeHost, prefs.windowHeight);
  const passage = currentTabTrip(), origin = passage.arrive("templo");
  for (const link of document.querySelectorAll<HTMLAnchorElement>("[data-destination]")) {
    link.href = chapterHref(link.dataset.destination as Chapter);
    if (origin && link.dataset.destination === "galileia") {
      link.addEventListener("click", e => {
        if (followsHere(e)) passage.depart("galileia", origin);
      });
    }
  }
  const light = mobile || params.get("q") === "low" || prefs.quality === "low";
  const renderer = new THREE.WebGPURenderer({ canvas, antialias: !desktop, forceWebGL: params.get("gl") === "1" });
  let transport = !!desktop && desktop.endpoint !== "native";
  const sizeView = () => {
    const {width, height} = desktop ? desktopBuffer(desktop, viewAspect(innerWidth, innerHeight), transport)
      : {width: Math.max(1,innerWidth), height: Math.max(1,innerHeight)};
    renderer.setPixelRatio(desktop ? 1 : Math.min(devicePixelRatio, light ? 1.35 : 2));
    renderer.setSize(width, height, false);
  };
  sizeView();
  renderer.toneMapping = TONE_MAPPING[parseTone(params.get("tm") ?? params.get("tone"))];
  renderer.toneMappingExposure = DEFAULT_EXPOSURE;
  renderer.shadowMap.enabled = true;
  renderer.shadowMap.type = THREE.PCFShadowMap;
  await renderer.init();
  const backend = (renderer.backend as unknown as { isWebGPUBackend?: boolean }).isWebGPUBackend ? "WebGPU" : "WebGL2";

  say("Recebendo o pátio, o personagem e as pessoas");
  const abort = new AbortController(), library = new ResidentLibrary(), loader = new THREE.TextureLoader(), base = import.meta.env.BASE_URL;
  const [game, materials, actor, , background, environment] = await Promise.all([
    TemploGame.create(ep), loadCourtMaterials(light), loadHero(abort.signal), library.load(light, abort.signal),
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
  sun.shadow.mapSize.set(light ? 2048 : 4096, light ? 2048 : 4096);
  const sc = sun.shadow.camera; sc.left = -24; sc.right = 24; sc.top = 24; sc.bottom = -24; sc.near = 1; sc.far = 160;
  sun.shadow.bias = -0.0004; sun.shadow.normalBias = 0.03;
  scene.add(sun, sun.target);

  const door = eastDoor(materials, light);
  scene.add(buildCourt(game.layout, materials, light), door.root);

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
  const pilgrims = (["south", "east"] as const).flatMap(side => {
    const group = galleries[side].offsets;
    return group.slice(0, light ? 3 : group.length).flatMap((_, i) => {
      const seed = (side === "south" ? 1 : 6) + i;
      const model = loaded[(3 * seed) % loaded.length];
      if (!model) return [];
      const figure = new ResidentActor(model, (seed * 7) % 12);
      figure.root.name = "Peregrino da galeria";
      figure.root.userData.character = { id: side + i, role: "npc", source: "residents-r16/" + model.spec.id };
      scene.add(figure.root);
      return [{side, i, figure}];
    });
  });
  const contacts = footContacts(figures.length + pilgrims.length + 1);
  scene.add(hero, contacts.mesh);
  const heave = createHeavePose(hero);

  const camera = new DisplayCamera(mobile && innerHeight > innerWidth ? 62 : 52, viewAspect(innerWidth, innerHeight), 0.064, 2000);
  const effects = desktop && backend === "WebGPU"
    ? createPostFx(renderer, scene, camera, "master", parseAo(params.get("ao"))) : null;
  const neural = desktop && desktop.endpoint !== "native" && effects
    ? localDisplay(canvas,desktop,() => effects.motion(),() => gpuReader(renderer,effects.motionTexture,desktop.width,desktop.height))
    : null;
  const syncTransport = () => {
    if (transport === !!neural?.enabled) return;
    transport = !!neural?.enabled;
    sizeView();
  };
  syncTransport();
  addEventListener("pagehide", event => {
    if (!event.persisted) neural?.dispose();
  });
  const cam = { yaw: 0, pitch: 0.2, dist: 4.5, reach: 4.5, shake: 0, pos: new THREE.Vector3(COURT.start.x, 2.4, COURT.start.z + 4.6), look: new THREE.Vector3(COURT.start.x, 1.4, COURT.start.z) };
  const input = new Input(canvas, $("joy"), $("knob"), $("act"));
  const sound = new CourtSound();
  input.setSuspended(true);

  // HUD
  const hud = $("hud"), objective = $("objective"), count = $("count"), sub = $("sub"), act = $("act"), fps = $("fps");
  $("ref").textContent = `${ep.ref_pt} · ${ep.lugar}`;
  if (prefs.fps || params.has("debug")) fps.hidden = false;
  let shownLine: string | null = null, shownObjective = -1, shownCount = "", ended = false, visYaw = 0, heaveT = -1, clock = 0;
  let heaveEdge: HeaveEdge = "mesa";
  const travel = $<HTMLDialogElement>("travel"), heading = $("heading");
  const arrow = heading.querySelector("svg")!, distanceText = heading.querySelector("span")!;
  let turnTo: number | null = null, bearing = 0, panorama = 0;
  let lookingOut = false;
  const pause = (gate = false) => {
    if (ended || travel.open || hud.hidden || game.state.phase === "done") return;
    input.setSuspended(true);
    document.exitPointerLock?.();
    $("travel-title").textContent = gate ? "Portão leste" : ep.titulo;
    $("travel-text").textContent = gate ? "Você chegou à saída do Templo. A viagem leva de Jerusalém de volta à Galileia." :
      "Você está em Jerusalém, na Judeia. A viagem de volta começa no portão leste.";
    if (origin) {
      const activity = origin.mode === "story" ? "a jornada" : "a exploração";
      $("travel-text").textContent = `Ao voltar à Galileia, você retoma ${activity} no último ponto seguro.`;
    }
    $("resume").textContent = gate ? "Ficar no Templo" : "Continuar";
    travel.showModal();
    sound.setMuted(true);
  };
  $("leave").onclick = () => pause();
  $("resume").onclick = () => travel.close();
  travel.addEventListener("close", () => {
    if (ended) return;
    game.declineJourney();
    last = performance.now();
    sound.setMuted(false);
    input.setSuspended(false);
    canvas.focus();
  });
  const face = () => { turnTo = bearing; heading.blur(); canvas.focus(); };
  heading.onclick = face;
  addEventListener("keydown", e => {
    if (e.repeat || e.altKey || e.ctrlKey || e.metaKey || hud.hidden || ended || travel.open) return;
    if (e.code === "Escape") { e.preventDefault(); pause(); }
    if (e.code === "KeyF" && !heading.hidden) { e.preventDefault(); face(); }
  });
  const controller = templePad({ pause, act:()=>input.queueAction(), face:()=>{if(!heading.hidden)face();}, key:act.querySelector("kbd")! });
  const onEvent = (e: Event) => {
    if (e.type === "windup") { heaveT = 0; heaveEdge = game.holding?.edge ?? "mesa"; }
    else if (e.type === "flip") { heaveT = WINDUP_S; cam.shake = e.kind === "mesa" ? 0.5 : 0.25; }
    else if (e.type === "line") sound.chime(e.fala.versiculo === "Matt.21.13");
    else if (e.type === "episode-done") {
      // Record only completion. The .current field belongs to the saved
      // Galilee run. Returning never moves it to a chair in another city.
      const store = new LocalSaveStore(), now = Date.now(), profile = store.load(now);
      const saved = store.ensureProfile(profile) &&
        store.write(recordMission(profile, ep.id, ep.missoes.length - 1, ep.missoes.length, now));
      $("episode-saved").textContent = saved ? "Passagem concluída e salva neste aparelho." : "Este aparelho não pôde salvar a conclusão.";
      setTimeout(finish, 1400);
    }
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
    if (travel.open) travel.close();
    hud.hidden = true;
    $("end").hidden = false; input.setSuspended(true); document.exitPointerLock?.();
    $("again").focus();
  };
  $("again").addEventListener("click", () => {
    if (origin) passage.depart("templo", origin);
    location.reload();
  });

  const resize = () => {
    sizeView();
    neural?.reset();
    camera.aspect = viewAspect(innerWidth, innerHeight); camera.fov = mobile && innerHeight > innerWidth ? 62 : 52; camera.updateProjectionMatrix();
  };
  addEventListener("resize", resize);

  let last = performance.now(), frames = 0, fpsClock = 0, fpsNow = 0;
  const fpsLog: number[] = [];
  function frame(now: number) {
    const elapsed = Math.max(.001, (now-last)/1000);
    const pad = controller(now, elapsed);
    if (travel.open || ended) { last=now; return; }
    const dt = Math.min(0.05, elapsed); last = now; clock += dt;
    frames++; fpsClock += elapsed;
    if (fpsClock >= 0.5) { fpsNow = frames / fpsClock; fpsLog.push(fpsNow); if (fpsLog.length > 240) fpsLog.shift(); frames = 0; fpsClock = 0; fps.textContent = `${fpsNow.toFixed(0)} fps · ${backend}`; }

    input.poll(pad);
    const look = input.takeLook(), action = input.takeAction(), h = game.hero, s = game.state;
    if (look.dx || look.dy) {
      turnTo = null;
      lookingOut = false;
      cam.yaw += look.dx * .0042 * prefs.sensitivity / 100;
      cam.pitch = Math.max(-.12, Math.min(.95, cam.pitch + look.dy * .003 * prefs.sensitivity / 100));
    }
    if (turnTo !== null) {
      const angle = Math.atan2(Math.sin(turnTo - cam.yaw), Math.cos(turnTo - cam.yaw));
      cam.yaw += Math.max(-dt * 4.2, Math.min(dt * 4.2, angle));
      cam.pitch += (.23 - cam.pitch) * Math.min(1, dt * 7);
      if (Math.abs(angle) < .01) turnTo = null;
    }
    if (s.phase === "play" && action && game.atExit) { pause(true); return; }
    if (s.phase === "play" && action && game.atLookout) {
      lookingOut = !lookingOut;
      turnTo = lookingOut ? Math.PI : 0;
    }
    const fx = Math.sin(cam.yaw), fz = -Math.cos(cam.yaw), speed = input.run ? RUN : WALK;
    const vx = (Math.cos(cam.yaw) * input.move.x + fx * input.move.y) * speed, vz = (Math.sin(cam.yaw) * input.move.x + fz * input.move.y) * speed;
    if (vx || vz) {
      if (lookingOut) turnTo = null;
      lookingOut = false;
    }
    if (game.offerJourney(vx, door.open)) { pause(true); return; }
    game.walk(vx, vz, dt);
    for (const e of game.update(dt, action && !game.atLookout && !game.atExit)) onEvent(e);
    door.update(dt, game.people.people);

    // the character
    visYaw += (((h.heading - visYaw + Math.PI) % (2 * Math.PI) + 2 * Math.PI) % (2 * Math.PI) - Math.PI) * Math.min(1, dt * (game.holding ? 22 : 12));
    const speaking = s.phase === "line" && game.mission.id === "palavra";
    if (heaveT >= 0) { heaveT = s.phase === "windup" ? WINDUP_S - s.windLeft : heaveT + dt; if (heaveT > HEAVE_S) heaveT = -1; }
    const pose = heaveCurve(heaveT);
    heave.restore();
    actor.update(s.phase === "windup" ? 0 : h.speed, dt, speaking);
    heave.apply(pose.crouch, pose.lift, heaveEdge);
    hero.position.set(h.x, -heave.drop, h.z);
    hero.rotation.y = -visYaw;

    // the people
    contacts.mesh.count = 0;
    contacts.place(h.x, h.z);
    for (const { person: p, figure } of figures) {
      figure.root.visible = p.mode !== "gone";
      if (p.mode === "gone") continue;
      contacts.place(p.x, p.z);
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

    for (const {side, i, figure} of pilgrims) {
      const p = pilgrimAt(side, i, clock);
      const near = (p.x - h.x) ** 2 + (p.z - h.z) ** 2 < 19 ** 2;
      figure.update({...p, y:0, gesture:"idle", time:clock, phase:1.9*i, lod:near ? 1 : 2}, dt);
      contacts.place(p.x, p.z);
    }
    contacts.mesh.instanceMatrix.needsUpdate = true;
    syncBodies();
    for (const t of game.physics.thuds) { sound.thud(t.strength, t.kind); if (t.kind === "mesa") cam.shake = Math.max(cam.shake, t.strength * 0.8); }
    game.physics.thuds.length = 0;
    sound.coins(game.physics.coinNoise(), dt);

    // A player's viewing direction never feeds back into a movement key.
    // The collision boom retracts immediately, and only eases on extension.
    const view = courtOrbit(game.layout, h, cam.yaw, cam.pitch, cam.dist, cam.reach, dt);
    cam.reach = view.reach;
    cam.pos.set(view.x, view.y, view.z);
    hero.visible = view.visible;
    const targetY = 1.42 - heave.drop * .5;
    cam.look.set(h.x, targetY, h.z);
    if (!view.visible) {
      cam.pos.set(h.x, 1.64, h.z);
      cam.look.set(h.x + Math.sin(cam.yaw), 1.64 - Math.tan(cam.pitch), h.z - Math.cos(cam.yaw));
    }
    // The low wall is a viewpoint. Move the eye above the balustrade
    // towards the city only when requested, never on a walk or a drag.
    const facingSouth = Math.max(0, -Math.cos(cam.yaw));
    panorama += ((lookingOut && game.atLookout ? facingSouth ** 2 : 0)-panorama)*(1-Math.exp(-dt*5));
    if (panorama>.001) {
      // The voluntary panorama is a clear vista. Avoid a cropped head
      // along the lower edge of taller mobile screens.
      if (panorama > .65 && camera.aspect < .85) hero.visible = false;
      cam.pos.y += (4.2-cam.pos.y)*panorama;
      cam.pos.z += (h.z-2.52-cam.pos.z)*panorama;
      // On portrait screens keep the olive courtyard and the upper
      // terraces in view above the coping, without changing the walk yaw.
      const narrow = Math.min(1, Math.max(0, (1 - camera.aspect) / .5));
      cam.look.x += narrow * 2.22 * panorama;
      cam.look.y += (3.5 + .92 * narrow - cam.look.y)*panorama;
      cam.look.z += (h.z+8-cam.look.z)*panorama;
    }
    cam.shake = Math.max(0, cam.shake - dt * 2.4);
    const jolt = prefs.shake && view.reach > 1.2 ? cam.shake * cam.shake * .045 : 0;
    camera.position.set(cam.pos.x + Math.sin(clock * 61) * jolt, cam.pos.y + Math.cos(clock * 53) * jolt, cam.pos.z);
    camera.lookAt(cam.look);
    sun.target.position.set(h.x, 0, h.z); sun.position.copy(sun.target.position).addScaledVector(sunDir, 70);

    // the HUD
    if (s.phase !== "intro" && shownObjective !== s.mission) { shownObjective = s.mission; objective.textContent = game.mission.objetivo; }
    const targets = game.targets();
    const c = counter(s, ep, targets), text = c ? `${game.mission.id === "mesas" ? "Mesas" : "Cadeiras"} ${c.done}/${c.total}` : "";
    if (text !== shownCount) { shownCount = text; count.textContent = text; count.hidden = !text; }
    const prompt = s.phase === "play" && (game.atExit || game.atLookout || s.promptVisible);
    const label = game.atExit ? "Viajar à Galileia" :
      game.atLookout ? lookingOut ? "Olhar o portão" : "Ver Jerusalém" : game.mission.acao ?? "";
    if (act.hidden === prompt) act.hidden = !prompt;
    if (prompt && $("actt").textContent !== label) $("actt").textContent = label;
    let destination = null;
    let hint = "Pátio";
    if (s.phase === "play" && !s.promptVisible) {
      if (game.mission.id === "entrar" || h.z > COURT.hz - .5 || h.x > COURT.hx - .5 || game.mission.id === "palavra") {
        destination = h.x > COURT.hx - .5 ? {x: COURT.hx - 2, z: COURT.exit.z}
          : h.z > COURT.inside ? {x:0,z:COURT.inside - .6} : COURT.centre;
      } else {
        const tables = game.mission.id === "mesas";
        hint = tables ? "Mesa" : "Cadeira";
        let d = Infinity;
        for (const t of targets) {
          if (t.kind !== (tables ? "mesa" : "cadeira") || s.turned.includes(t.id)) continue;
          const r = Math.hypot(t.pos.x - h.x, t.pos.z - h.z);
          if (r < d) { d = r; destination = t.pos; }
        }
      }
    }
    heading.hidden = !destination || ended || prompt;
    if (destination) {
      bearing = Math.atan2(destination.x - h.x, h.z - destination.z);
      arrow.style.transform = "rotate(" + (bearing - cam.yaw) + "rad)";
      const hintText = hint + " · " + Math.max(1, Math.round(Math.hypot(destination.x - h.x, destination.z - h.z))) + " m";
      if (distanceText.textContent !== hintText) distanceText.textContent = hintText;
    }
    const line = s.line?.texto ?? null;
    if (line !== shownLine) { shownLine = line; sub.hidden = !line; if (s.line) { $("subt").textContent = s.line.texto; $("subc").textContent = `Bíblia Livre · ${s.line.ref}`; } }

    syncTransport();
    if (!neural?.busy) {
      if (effects) effects.render();
      else renderer.render(scene, camera);
      if (neural) void neural.send();
    }
  }

  // warm up: compile what the first frame needs before the card can be closed
  camera.position.copy(cam.pos); camera.lookAt(cam.look);
  await renderer.compileAsync(scene, camera);
  await renderer.setAnimationLoop(frame);
  go.disabled = false; go.textContent = "Entrar no Templo"; say(`${backend} · ${BUILD_SHA.slice(0, 7)}`);
  go.addEventListener("click", () => {
    $("start").hidden = true; hud.hidden = false; input.setSuspended(false); sound.start();
    for (const e of game.begin()) onEvent(e);
    canvas.focus();
  });
  go.focus();

  if (params.has("debug")) (window as unknown as { __templo: unknown }).__templo = {
    game, cam, backend, build: BUILD_SHA, fpsLog,
    neural: () => neural?.stats() ?? null,
    viewport: () => ({width:innerWidth,height:innerHeight,buffer:[canvas.width,canvas.height],aspect:camera.aspect,vertical:camera.fov,transport}),
    entry: () => ({open:door.open,atExit:game.atExit,atLookout:game.atLookout,cam:camera.position.toArray(),visible:hero.visible}),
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
      people: figures.length, gallery: pilgrims.length, visible: figures.filter(f => f.figure.root.visible).length, awake: game.physics.awake(),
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
