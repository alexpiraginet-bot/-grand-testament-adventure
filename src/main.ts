import { DisplayCamera } from "./display-camera.ts";
// Grand Testament Adventure, vertical slice: "Pescadores de gente" (Mark 1:16-20) on the shore of the Sea of Galilee at
// Capernaum. three.js with its WebGPU renderer (WebGPU when the browser has it, WebGL 2 otherwise).
import * as THREE from "three/webgpu";
import episode from "./data/mc-pescadores.json";
import teachingData from './data/mc-ensino.json';
import {beginTeaching,restoreTeaching,stepTeaching,teachingLines,teachingView,recordTeaching,TEACHING_ID,type TeachingStep} from './teaching-journey.ts';
import {WorldStateStore,savedStage,recordStage} from './world-state.ts';
import {BASKET_ID,BASKET_OWNER,basketGoal,basketHint,basketTarget,fishingLead,useBasket,type BasketContext} from './lake-basket.ts';
import {loanHint,type LoanContext} from './fisher-loan.ts';
import {fisherMarkers} from './fisher-markers.ts';
import {anchorEncounter} from './anchor-encounter.ts';
import {anchorStage,saveAnchor,afterAnchor,anilPin,anchorGoal,anilObjective,anchorHint,anchorGuide,CEDRO} from './anchor-story.ts';
import {MarketPlay} from './market-play.ts';
import {benchRest} from './bench-rest.ts';
import {marketScene} from './market-scene.ts';
import {laneCamera} from './lane-camera.ts';
import {groveCamera} from './grove-camera.ts';
import {MarketCamera} from './market-camera.ts';
import {passageShoulder} from './passage-camera.ts';
import {TowCamera} from './tow-camera.ts';
import {DomesticPose} from './domestic-pose.ts';
import {DomesticCamera} from './domestic-camera.ts';
import {roomCamera} from './room-camera.ts';
import {CrowdScene} from './crowd-scene.ts';
import {Household,LIMIT} from './household.ts';
import {homeHeading,homeView,approachDoor} from './door-arrival.ts';
import {SafeFooting} from './safe-footing.ts';
import {shoeFloor} from './shoe-floor.ts';
import {exploration} from './traversal-scene.ts';
import type {GalileePhysics} from './physics/world.ts';
import {depthControls} from './dive-controls.ts';
import {diveFrame,fitUnderwater} from './dive-camera.ts';
import {underwaterScene} from './dive-scene.ts';
import {loadDiveLighting,needsAnalyticBed} from './dive-light-map.ts';
import {createTraversalPose} from './traversal-pose.ts';
import {createWetCloth} from './wet-cloth.ts';
import type {FishingGesture} from './handwork-pose.ts';
import {createShoreSkipping} from './shore-skipping.ts';
import {createSwimWake} from './swim-wake.ts';
import {lakeSampler} from './lake-surface.ts';
import {vesselScale} from './regional-boat.ts';
import {SKIFF,BOATS,boatPose} from './harbor-fleet.ts';
import {FISHING_SPOT} from './harbor-pier.ts';
import {furnishings} from './village-furnishings.ts';
import {lighting} from './village-light.ts';
import {villageHud} from './village-hud.ts';
import './village-hud.css';
import './neural-display.css';
import {townLife} from './town-life-layout.ts';
import {teachingReading} from './teaching-bible.ts';
import {findCastNetWaterPlacement} from './cast-net-water-placement.ts';
import {CAST_NET_ROOT_Y} from './cast-net-placement.ts';
import {loadGalilee} from './galilee-field.ts';
import {galileeRoads} from './galilee-roads.ts';
import {accessTrails} from './galilee-access.ts';
import {galileeAtlas,regionMeasures,trailPrefix} from './galilee-atlas.ts';
import {GalileeJourney} from './galilee-journey.ts';
import {VisitCheckpoint} from './visit-checkpoint.ts';
import {GALILEE_SITES} from './galilee-sites.ts';
import {RoadCruise,walkingRestriction} from './galilee-cruise.ts';
import {BOAT_SPOT,DECK_HINT} from './harbor-ride.ts';
import {connectCoreRoads} from './galilee-roads-core.ts';
import {galileeGrove} from './galilee-grove.ts';
import {galileeLand} from './galilee-land.ts';
import {roofLife} from './roof-life.ts';
import {roofLadders,registerRoofAccess,roofFootprint} from './roof-access.ts';
import {roofLadderArt} from './roof-ladder-art.ts';
import {RoofAscent} from './roof-ascent.ts';
import {RoofRun} from './roof-run.ts';
import {roofTownAt} from './worldmap-terraces.ts';
import {aboveStreet,followLadder,reverseAction,roofHome,RungSound,stairAction} from './roof-visit.ts';
import { decodeHeights, Terrain, type HeightsFile, type WorldMeta } from "./terrain.ts";
import { boat as makeBoat, castNet, farMesh, groundMesh, loadGroundTextures, loadSkyTextures, houses, props, sky, water } from "./world.ts";
import { missionRoutes, insideObstacle, distanceToSegment, type Obstacle } from './world-layout.ts';
import { countVisits } from './analytics.ts';
import { goals as makeGoals, npcs as makeNpcs, shoreDir } from "./episode.ts";
import { distanceToGoal, initialState, restoreState, start as startEpisode, step, readingTime, type EpisodeData, type Event, type Vec2 } from "./missions.ts";
import { EPILOGUE_RADIUS_M, epilogueLine, finishedState, initialRoam, roamDistance, startFree, startRoam, stepRoam } from "./freeroam.ts";
import { discover, distanceToEdge, EDGE_NOTICE_M, nearestUnfound, parseFound, PLACES_KEY, regionPlaces, serializeFound, windName } from "./places.ts";
import {VISIT_BOAT,visitBoatReady,restoreVisitPin,type StoryHull} from './visit-boat.ts';
import { episodeProgress, LocalSaveStore, mergeSaves, recordMission, restartEpisode } from "./save.ts";
import { Cloud, NICK_MESSAGE, newCode, syncOnce, type CloudConfig } from "./cloud.ts";
import { setupCloudPanel } from "./cloudui.ts";
import { setupFeedbackPanel } from "./feedbackui.ts";
import { setupWorldMap } from './worldmap.ts';
import './worldmap.css';
import nuvem from "./data/nuvem.json";
import bibleData from "./data/biblia-cronologica.json";
import { currentStep, type BibleData } from "./bible.ts";
import { setupEpisodes } from "./episodes.ts";
import { currentTabTrip, followsHere, returnMode, returnReading } from "./return-trip.ts";
import { setupBible } from "./bibleui.ts";
import { BLIVRE_NOTICE } from "./credits.ts";
import { Input } from "./input.ts";
import {AnimalCare,animalYards} from './animal-care.ts';
import {setupJournal} from './journal.ts';
import {quickWheel} from './quick-wheel.ts';
import {faunaObstacles} from './fauna-steering.ts';
import {setupPhoto} from './photo.ts';
import {navigation,nearestPoint,stationPin} from './navigation.ts';
import {VillageTasks} from './oficios.ts';
import './oficios.css';
import {groundCover} from './ground-cover.ts';
import {activityProfile} from './simulation-settings.ts';
import {fishingShore} from './fishing-shore.ts';
import {setupHarbor} from './harbor.ts';
import {quarter} from './quarter.ts';
import {handwork} from './handwork.ts';
import {readPreferences,renderRatio} from './preferences.ts';
import {parseDesktopFrame} from './neural-format.ts';
import {viewAspect,desktopBuffer,displayPhoto} from './desktop-view.ts';
import {installedHost} from './neural-shared.ts';
import {gpuReader} from './neural-gpu.ts';
import {localDisplay} from './neural-display.ts';
import { Hud, previewNextAction } from "./hud.ts";
import { Sfx } from "./audio.ts";
import {FaunaAudio,type FaunaSoundHabitat} from './fauna-audio.ts';
import {FAUNA_AUDIO_CREDITS,faunaAudioManifest} from './fauna-audio-manifest.ts';
import {FaunaScene} from './fauna-renderer.ts';
import {supportIncline} from './fauna-steering.ts';
import {RidingTrip} from './riding-trip.ts';
import {ridingWorld} from './riding-world.ts';
import {createPolitePose} from './polite-pose.ts';
import {companionCamera} from './companion-camera.ts';
import {WellVisit} from './well-visit.ts';
import {WellDraw} from './well-draw.ts';
import {WellSound} from './well-sound.ts';
import {wellCamera} from './well-camera.ts';
import {createWellPose} from './well-pose.ts';
import {NEIGHBOUR,faceNeighbour,neighbourPin} from './neighbour-map.ts';
import {LocalTalk} from './local-talk.ts';
import {DonkeyBond} from './donkey-bond.ts';
import {YardSound} from './yard-sound.ts';
import {createPatPose} from './pat-pose.ts';
import {patCamera} from './pat-camera.ts';
import {AnimalSpace,animalClear} from './animal-space.ts';
import {ridingVisual} from './riding-visual.ts';
import {ridingPins,mountDestination,offerRideFirst} from './riding-map.ts';
import {faunaAssetsManifest} from './fauna-assets-manifest.ts';
import {createFaunaPopulation,type FaunaPopulation} from './fauna-population.ts';
import {stepFauna,type FaunaAgent} from './fauna-simulation.ts';
import { requireHero, characterDiagnostics } from './character-quality.ts';
import npcCatalog from './data/npc-assets.json';
import {npcManifest,type NpcCatalog} from './npc-assets.ts';
import {footprints} from './footprints.ts';
import {castEnabled,CAST_IDS,loadCastActor} from './cast-actor.ts';
import {prefetch,prefetchBudget,waitForActors,type Prefetch} from './actor-prefetch.ts';
import {Companions} from './companions.ts';
import {companionShot} from './companions-camera.ts';
import {companionLanding,companionNets} from './companions-landing.ts';
import {loadNpcActor,type NpcActor} from './npc-actor.ts';
import {NpcNavigation,npcSpawn,npcCrossesBox,NPC_MOTION,type NpcGround} from './npc-navigation.ts';
import {REACH,candidates,preferResponder,receiver,switchFocus,type Target,type Receiver} from './interactions.ts';
import {ContextAction,WaterActionBuffer,beginConversation,advanceConversation,conversationLabel,type Conversation} from './context-action.ts';
import { loadTripoAssets, disposeTripoAssets, sceneryMesh } from './tripo-assets.ts';
import { LoadingScreen, loadingProfile, prepareShaders, withDeadline } from './loading.ts';
import { StartupLifecycle } from './startup-lifecycle.ts';
import { streamPipelines, revealScene, BUILD_BUDGET_MS } from './pipeline-stream.ts';
import { abortable } from './asset-loading.ts';
import { BenchRun, benchShots } from "./bench.ts";
import {meshBatches} from './bench-batches.ts';
import { createPostFx, parseAo, parseFx } from "./postfx.ts";
import { CAM_SPRING, parseCam, snap3, spring3, stepBoom, stepSpring3Moving } from "./camera.ts";
import { alternatePasses, atmosphereFog, singlePassSheets, cascadedShadows, reflectedSun, sceneFrame, parseAtmo, parseExposure, parseShadow, parseTone, TONE_MAPPING } from "./look.ts";
import { ease, twoShot, type CineShot } from "./cinematic.ts";
import { BUILD_SHA, describeGpu } from "./build-info.ts";
import { installSessionLog } from "./session-log.ts";
import { memorySummary, renderTargetBytes } from "./bench.ts";
import { sceneTextures } from "./scene-memory.ts";
import {loadFacadeMaterials} from './facade-materials.ts';
import {setupGamepad} from './gamepad.ts';
import './gamepad.css';
import './glass.css';

const ep = episode as unknown as EpisodeData & { personagens: { id: string; ref: string; nome: string }[] };
const params = new URLSearchParams(location.search);
const DEBUG = params.has("debug");
const travel = currentTabTrip();
let returning = travel.arrive("galileia");
if (params.has("episodios")) returning = null;
document.getElementById("episodes-btn")!.addEventListener("click", () => { returning = null; });
setupEpisodes(ep);
// tests on a software renderer (1-2 fps) let game time follow real time: ?debug&dtmax=0.5
const DT_MAX = DEBUG && params.has("dtmax") ? Number(params.get("dtmax")) : 1/12;
const $ = (id: string) => document.getElementById(id)!;
const touchDevice=matchMedia('(pointer: coarse)').matches || 'ontouchstart' in window;
const startupProfile=loadingProfile(touchDevice,navigator.userAgent,navigator.maxTouchPoints,params);
const loading=new LoadingScreen(startupProfile);
const startup=new StartupLifecycle();
let stopRenderer:()=>void=()=>{};
// An episode can be chosen while the village is still downloading. Abort
// pending fetches before WebKit tears down their document. A back/forward
// restore must not resurrect an intentionally cancelled renderer.
let leavingDuringLoad = false;
$("episode-templo").addEventListener("click", event => {
  if (!followsHere(event) || loading.diagnostics().state !== "loading") return;
  leavingDuringLoad = true;
  startup.cancel(new DOMException("Abrindo Jerusalém", "AbortError"));
  stopRenderer();
});
addEventListener("pageshow", event => {
  if (event.persisted && leavingDuringLoad) location.reload();
});
const failStartup=(error:unknown)=>{
  if(!startup.cancel(error))return;
  stopRenderer();
  loading.fail(error instanceof Error?error.message:'Não foi possível abrir o jogo neste navegador.');
};
const disposeTexture=(texture:THREE.Texture)=>{(texture.image as {close?:()=>void}|undefined)?.close?.();texture.dispose();};
const fetchJSON=async <T>(url:string):Promise<T>=>{
  const request=fetch(url,{signal:startup.signal}).then(r=>{
    if(!r.ok)throw new Error(`Recurso do mundo indisponível (${r.status}).`);
    return r.json() as Promise<T>;
  });
  return withDeadline(abortable(request,startup.signal),20000,'Um recurso do mundo demorou a responder.');
};

async function load(regional:boolean) {
  const base = import.meta.env.BASE_URL;
  const [meta, near, far, img] = await Promise.all([
    fetchJSON<WorldMeta & {far:{size:number;n:number}}>(`${base}world/cafarnaum.json`),
    fetchJSON<HeightsFile>(`${base}world/cafarnaum-heights.json`),
    fetchJSON<HeightsFile>(`${base}world/far-heights.json`),
    withDeadline(startup.track(new Promise<HTMLImageElement>((ok,no)=>{
      const i=new Image(),abort=()=>{i.src='';i.onload=i.onerror=null;no(startup.signal.reason);};
      startup.signal.addEventListener('abort',abort,{once:true});
      const clear=()=>startup.signal.removeEventListener('abort',abort);
      i.onload=()=>{clear();ok(i);};i.onerror=()=>{clear();no(new Error('O mapa não pôde ser carregado.'));};
      if(startup.signal.aborted)abort();else i.src=`${base}world/radar.png`;
    }),image=>{image.src='';}),20000,'O mapa demorou a responder.'),
  ]);
  const terrain=new Terrain(meta,decodeHeights(near));
  if(regional){
    try{
      const field=await startup.optional(signal=>loadGalilee(terrain,signal),25000,'A região demorou a responder.');
      terrain.extend(field);
    }catch(error){
      startup.check();
      console.warn('A região não carregou. Cafarnaum continua disponível.',error);
    }
  }
  return { meta, terrain, far: decodeHeights(far), img };
}

async function main() {
  // the session diary (session-log.ts): errors, device/context loss and unclean ends, kept in this tab only
  const slog = installSessionLog(window);
  if (slog.previous?.uncleanEnd) console.warn("Sessão anterior desta aba terminou sem fechamento limpo (recarga ou queda).");
  const canvas = $("c") as HTMLCanvasElement;
  const touch = touchDevice;
  // the claude.ai page passes no query string, only a #name: #alta / #baixa choose the quality there, #fps shows the FPS
  const hash = location.hash.slice(1);
  const prefs=readPreferences();
  const nativeHost=installedHost(window);
  const desktop=parseDesktopFrame(location.hostname,location.hash,!!nativeHost,prefs.windowHeight);
  const quality = params.get("q") ?? (desktop&&prefs.quality==="auto"?"ultra":null) ?? (hash === "baixa" || startupProfile.compat ? "low" : prefs.quality==="auto"?"high":prefs.quality);
  const q = quality === "low" ? 0.55 : 1;
  // ?fx=alto|master: post-processing under measurement (postfx.ts); without it the game renders exactly as before
  const fxLevel = desktop&&!startupProfile.compat?"master":parseFx(params.get("fx")??(startupProfile.compat?"off":prefs.fx));
  // ?tm= ?exp= ?atmo=1 ?shadow=csm: look options under measurement (look.ts); without them, the shipped render
  const visual = { tone: parseTone(params.get("tm")), exposure: parseExposure(params.get("exp")),
    atmo: parseAtmo(params.get("atmo")), shadow: parseShadow(params.get("shadow")) };

  // WebGPU only on a real adapter; iOS defaults to the bounded WebGL profile.
  // Device/context loss is terminal with an explicit retry, never an automatic reload loop.
  loading.stage('Preparando a imagem');
  let forceWebGL = params.get("gl") === "1" || startupProfile.compat;
  type AdapterInfo = { isFallbackAdapter?: boolean; vendor?: string; architecture?: string; device?: string; description?: string };
  let adapterInfo: AdapterInfo | null = null;            // names the GPU in bench reports (build-info.ts)
  if (!forceWebGL) {
    const gpu = (navigator as unknown as { gpu?: { requestAdapter(): Promise<{ isFallbackAdapter?: boolean; info?: AdapterInfo } | null> } }).gpu;
    const ad = gpu ? await withDeadline(abortable(gpu.requestAdapter(),startup.signal),8000,'O dispositivo gráfico demorou a responder.').catch(() => null) : null;
    adapterInfo = ad?.info ?? null;
    forceWebGL = !ad || !!ad.isFallbackAdapter || !!ad.info?.isFallbackAdapter;
  }
  startup.check();
  // GPU timestamps only while benchmarking (bench.ts): they cost queries every frame
  const renderer = new THREE.WebGPURenderer({ canvas, antialias: quality !== "low" && fxLevel === "off", forceWebGL, logarithmicDepthBuffer: true,
    trackTimestamp: params.has("bench") });
  const syncResolution=()=>renderer.setPixelRatio(desktop?1:renderRatio(prefs.scale,startupProfile.mobile,quality,devicePixelRatio,innerWidth,innerHeight));
  let transport=!!desktop&&desktop.endpoint!=='native';
  const sizeView=()=>{
    const {width,height}=desktop?desktopBuffer(desktop,viewAspect(innerWidth,innerHeight),transport)
      :{width:innerWidth,height:innerHeight};
    // Desktop uses pixel ratio 1. Three writes both canvas attributes even
    // for an identical size, discarding the current buffer on an F8 toggle.
    // On ultrawide the native and processing widths really do differ.
    if(desktop&&canvas.width===width&&canvas.height===height)return;
    renderer.setSize(width,height,false);
  };
  syncResolution();sizeView();
  renderer.toneMapping = TONE_MAPPING[visual.tone];
  renderer.toneMappingExposure = visual.exposure;
  renderer.shadowMap.enabled = true;
  renderer.shadowMap.type = THREE.PCFShadowMap;
  let rendererReady=false,rendererDisposed=false;
  stopRenderer=()=>{
    // three's dispose/setAnimationLoop may initialise an uninitialised renderer. Wait for its real init.
    if(!rendererReady||rendererDisposed)return;rendererDisposed=true;
    void renderer.setAnimationLoop(null).then(()=>renderer.dispose()).catch(error=>console.warn('Renderer cleanup failed',error));
  };
  const lost=()=>failStartup(new Error('O navegador interrompeu a imagem. Abra no modo compatível para tentar novamente.'));
  canvas.addEventListener('webglcontextlost',event=>{event.preventDefault();lost();});
  // the session diary records a real loss, not the one stopRenderer causes by disposing after a startup failure
  canvas.addEventListener("webglcontextlost", () => { if (!rendererDisposed) slog.mark("context-lost", "webglcontextlost"); });
  const initialising=renderer.init().then(()=>{rendererReady=true;if(startup.signal.aborted)stopRenderer();});
  await withDeadline(abortable(initialising,startup.signal),20000,'Não foi possível iniciar a imagem neste navegador.');
  startup.check();
  loading.complete('renderer','Recebendo o mundo');
  const be = renderer.backend as unknown as { isWebGPUBackend?: boolean; device?: { lost: Promise<unknown> } };
  const backend = be.isWebGPUBackend ? "WebGPU" : "WebGL2";
  // ?pipelines=sync keeps the previous behaviour, to measure one against the other
  const pipelines=params.get('pipelines')==='sync'?null:streamPipelines(renderer);
  const gl = (renderer.backend as unknown as { gl?: WebGL2RenderingContext | null }).gl ?? null;
  const glInfo = gl?.getExtension("WEBGL_debug_renderer_info");
  const gpuName = describeGpu({ webgpu: be.isWebGPUBackend ? adapterInfo : null,
    webglRenderer: gl && glInfo ? String(gl.getParameter(glInfo.UNMASKED_RENDERER_WEBGL)) : null });
  slog.setBackend(backend);
  be.device?.lost.then((info) => {
    const why = info as { message?: string; reason?: string } | undefined;
    if (!rendererDisposed && why?.reason !== "destroyed") slog.mark("device-lost", why?.message ?? "device lost");
    lost();
  });

  const regionalDefault=!!nativeHost||(!startupProfile.mobile&&quality==='ultra');
  const territory=params.get('region')??prefs.region;
  const wantRegion=territory==='galilee'||(territory==='auto'&&regionalDefault);
  const aoMode=parseAo(params.get("ao"));
  const analyticBed=needsAnalyticBed(wantRegion,visual.shadow,fxLevel,aoMode);
  const [{ meta, terrain, far, img }, assets, groundTextures, skyTextures,houseMaps,lightAtlas] = await Promise.all([
    load(wantRegion).then(value=>{loading.complete('world',value.terrain.region?'Mapa da Galileia preparado':'Mapa de Cafarnaum preparado');return value;}),
    startup.track(loadTripoAssets({mobile:startupProfile.mobile,onProgress:p=>loading.updateAssets(p),signal:startup.signal}),disposeTripoAssets),
    withDeadline(startup.track(loadGroundTextures(startupProfile.mobile,startup.signal),maps=>Object.values(maps).forEach(disposeTexture)),25000,'As texturas do terreno demoraram a responder.').then(value=>{loading.complete('ground','Terreno preparado');return value;}),
    withDeadline(startup.track(loadSkyTextures(startupProfile.mobile||quality==='low'),maps=>Object.values(maps).forEach(disposeTexture)),25000,'O céu demorou a responder.').then(value=>{loading.complete('sky','Iluminação preparada');return value;}),
    withDeadline(startup.track(loadFacadeMaterials(startupProfile.mobile,startup.signal),sets=>Object.values(sets).forEach(maps=>Object.values(maps).forEach(disposeTexture))),25000,'As texturas da vila demoraram a responder.'),
    analyticBed?null:startup.track(loadDiveLighting(startup.signal),map=>{if(map)disposeTexture(map);}),
  ]);
  startup.check();
  const actor=requireHero(assets.heroi);
  const rider=ridingVisual(actor.root);
  const traversalPose=createTraversalPose(actor.root);
  const politePose=createPolitePose(actor.root);
  const patPose=createPatPose(actor.root);
  const wellPose=createWellPose(actor.root);
  const wetCloth=createWetCloth(actor.root);
  startup.signal.addEventListener('abort',wetCloth.dispose,{once:true});
  if(loading.diagnostics().failed>0)throw new Error('Alguns modelos não chegaram. Confira a conexão e tente novamente.');
  loading.stage('Montando sua jornada');

  const scene = new THREE.Scene();
  const sunDir = new THREE.Vector3(0.45, 0.92, 0.7).normalize();
  const backdrop=sky(sunDir,skyTextures.background);scene.add(backdrop);
  if (visual.atmo) scene.fogNode = atmosphereFog(sunDir);    // replaces the linear fog below (NodeManager reads fogNode first)
  else scene.fog = new THREE.Fog(0x9daab9, 400, 16000);
  // Smaller panorama for reflections; avoid generating an environment from the 4K background.
  scene.environment = skyTextures.environment;
  scene.environmentRotation.y=-.38;
  scene.environmentIntensity = 0.55;
  const hemi=new THREE.HemisphereLight(0xcfe0f5,0x7d6c4f,1.25);scene.add(hemi);
  const sun = new THREE.DirectionalLight(0xfff0d4, 2.7);
  sun.castShadow = true;
  // three cascades each clone this shadow, so ?shadow=csm keeps their total under the single map's:
  // 3 x 2048² against 4096² on PC, 3 x 512² against 1024² on phones and at q=low
  const shadowSize = visual.shadow === "csm" ? (startupProfile.mobile || quality === "low" ? 512 : 2048)
    : startupProfile.mobile || quality === "low" ? 1024 : 4096;
  sun.shadow.mapSize.set(shadowSize, shadowSize);
  const sc = sun.shadow.camera; sc.left = -28; sc.right = 28; sc.top = 28; sc.bottom = -28; sc.near = 1; sc.far = 220;
  sun.shadow.bias = -0.0004; sun.shadow.normalBias = 0.03;
  scene.add(sun, sun.target);
  const csm = visual.shadow === "csm" ? cascadedShadows(sun) : null;

  const P = meta.points;
  const movementMargin = 60;
  const pt = (p: [number, number]): Vec2 => ({ x: p[0], z: p[1] });
  const keep=missionRoutes(terrain);
  const ground=groundMesh(terrain,terrain.n-1,keep,groundTextures);
  scene.add(ground);
  const roads=galileeRoads(terrain);
  const highlands=terrain.region?galileeLand(scene,terrain,groundTextures,startupProfile.mobile||quality==='low'):null;
  if(highlands)startup.signal.addEventListener('abort',highlands.dispose,{once:true});
  const fm = highlands?undefined:farMesh(far, meta.far.size, meta.far.n);
  if(fm){fm.position.y = -.3;scene.add(fm);}
  const lake = await startup.track(Promise.resolve(water(highlands?36864:meta.far.size,terrain,{mobile:startupProfile.mobile || quality==='low',
    reflection:!startupProfile.mobile && quality!=='low'})),value=>{value.mesh.geometry.dispose();value.mesh.material.dispose();}); scene.add(lake.mesh);
  const REDUCED_MOTION = matchMedia("(prefers-reduced-motion: reduce)").matches;
  const softWater=startupProfile.mobile||quality==='low';
  const refreshShadow=reflectedSun(sun,!softWater);
  const lakeY=lakeSampler(terrain,softWater);
  const wake=createSwimWake(scene,terrain,softWater,REDUCED_MOTION,actor.root);
  startup.signal.addEventListener('abort',wake.dispose,{once:true});
  const cap = meta.places.find((p) => p.id === "Capernaum") ?? { x: 0, z: 0 };
  const town = houses(terrain,cap.x,cap.z,keep,assets,houseMaps,startupProfile.mobile||quality==="low",roads);
  const network=highlands?[...roads,...accessTrails()]:roads;
  const lanes=[...network,...town.towns.flatMap(t=>t.streets)];
  connectCoreRoads(ground,groundTextures,highlands?.setRoads(lanes)??undefined);
  const localArea=<T extends Vec2>(items:T[])=>terrain.region?items.filter(p=>Math.max(Math.abs(p.x),Math.abs(p.z))<terrain.size/2):items;
  const localPlans=town.plans.slice(0,town.coreCount);
  const localBoxes=localArea(town.boxes);
  scene.add(town.group);
  const harbor=setupHarbor(scene,terrain,houseMaps,startupProfile.mobile||quality==='low',fm);
  const ride=harbor.ride;
  const deck=(x:number,z:number)=>ride.deckHeight(x,z)??harbor.deckHeight(x,z);
  const footSurface=(x:number,z:number)=>ride.floor(x,z)??deck(x,z)??town.physics.heightAt(x,z);
  let support=footSurface;
  actor.setGround((x,z)=>support(x,z),()=>ride.access?.tread);
  const household=new Household(town.physics);
  const contents=furnishings(town.homes,household,houseMaps,startupProfile.mobile);
  scene.add(contents.group);
  const commerce=new MarketPlay(town.market,household);
  const journey=new GalileeJourney(town.market,household,commerce);
  const markets=marketScene(town.market,houseMaps,startupProfile.mobile);
  const residents=new CrowdScene();
  harbor.useCrew(residents,startup.signal);
  const greetingCamera=new MarketCamera();
  const domesticCamera=new DomesticCamera();
  const chamber=roomCamera(town.physics);
  const domesticPose=new DomesticPose(actor.root,household);
  let shoulder=0;
  const shoulderProbe=new THREE.Vector3();
  const towCamera=new TowCamera();
  const neighborhood=quarter(terrain,town.homes,town.market,houseMaps,startupProfile.mobile||quality==='low',town.boxes);
  const roofs=roofLife(town.homes,houseMaps,startupProfile.mobile||quality==='low');
  scene.add(markets.group,residents.root,neighborhood.group,roofs.group);
  startup.signal.addEventListener('abort',roofs.dispose,{once:true});
  const life=townLife({terrain,start:pt(P.start),beach:pt(P.beach),routes:keep,plans:localPlans,boxes:localBoxes,margin:movementMargin});
  const work=handwork(town,actor.root,household,commerce,houseMaps,startupProfile.mobile||quality==='low',[...keep,...life?.keepClear??[]]);
  let physical:GalileePhysics|undefined,physicsState='idle';
  const loadedHands=()=>work.carrying||!!physical?.hands.carrying;
  const tasks=new VillageTasks(household,()=>loadedHands());
  scene.add(work.group);town.boxes.push(...work.boxes);
  town.physics.addMarketCovers(town.market);
  for(const box of work.boxes)town.physics.addBody(box);
  // Keep the same world-space anchors for static collision, movement,
  // wooden rungs, the map and the street planner. Reserve them before props.
  const ladders=roofLadders(town.homes,town.physics);
  registerRoofAccess(town.physics,ladders);
  town.boxes.push(...ladders.map(roofFootprint));
  const ladderArt=roofLadderArt(ladders,houseMaps,startupProfile.mobile||quality==='low');
  scene.add(ladderArt.group);
  startup.signal.addEventListener('abort',ladderArt.dispose,{once:true});
  const vegetation=props(terrain,[...keep,...life?.keepClear??[]],q,assets,[...localArea(town.boxes),...localArea(town.thresholds),...harbor.obstacles],lanes); scene.add(vegetation);
  const grove=highlands?galileeGrove(scene,terrain,lanes,[...town.boxes,...town.thresholds],startupProfile.mobile||quality==='low'):null;
  if(grove)startup.signal.addEventListener('abort',grove.dispose,{once:true});
  const treeBlocked=(x:number,z:number,r:number)=>!!vegetation.userData.treeBlocked?.(x,z,r)||!!grove?.blocked(x,z,r);
  ground.userData.bindVillage?.(localArea(town.boxes),localArea(town.thresholds),vegetation.userData.treeSpots);
  const margins=groundCover(terrain,{lanes,routes:[...keep,...life?.keepClear??[]],obstacles:[...town.boxes,...harbor.obstacles],
    doors:town.thresholds,trees:vegetation.userData.treeSpots,low:startupProfile.mobile||quality==='low',ultra:quality==='ultra'});
  scene.add(margins.group);
  startup.signal.addEventListener('abort',margins.dispose,{once:true});

  work.setBlocker((x,z,r)=>treeBlocked(x,z,r)||harbor.blocked(x,z));
  // Attach ambience to actual tree positions and the mapped shore, not a global sound bed.
  const treeSpots:{x:number;y:number;z:number}[]=vegetation.userData.treeSpots.map(
    ({x,y,z}:{x:number;y:number;z:number})=>({x,y:y+2,z}));
  const habitats:FaunaSoundHabitat[]=[];
  const nearRoute=(p:{x:number;z:number})=>Math.min(...keep.map(s=>distanceToSegment(p.x,p.z,s)));
  for(const point of treeSpots.sort((a,b)=>nearRoute(a)-nearRoute(b))) {
    if(nearRoute(point)>65||habitats.filter(h=>h.kind==='birds').length>=24)continue;
    if(habitats.some(h=>h.kind==='birds'&&Math.hypot(h.x-point.x,h.z-point.z)<55))continue;
    habitats.push({id:`grove-${habitats.length}`,kind:'birds',...point,radius:48});
  }
  const shoreSpots=meta.shoreline.map(([x,z])=>({x,y:.1,z})).filter(p=>terrain.inside(p.x,p.z)&&nearRoute(p)<45).sort((a,b)=>nearRoute(a)-nearRoute(b));
  for(const point of shoreSpots) {
    if(habitats.filter(h=>h.kind==='lake').length>=24)break;
    if(habitats.some(h=>h.kind==='lake'&&Math.hypot(h.x-point.x,h.z-point.z)<45))continue;
    habitats.push({id:`shore-${habitats.length}`,kind:'lake',...point,radius:40});
  }

  // the boat of Zebedeu, along the shore, and the net of Simão and André in the water
  const theBoat = makeBoat(assets);
  const boatPos = pt(P.barco), shoreB = pt(P.barco_margem);
  theBoat.group.position.set(boatPos.x, 0, boatPos.z);
  const alongShore=shoreDir(meta,boatPos);
  theBoat.group.rotation.y = -Math.atan2(alongShore.z,alongShore.x);
  scene.add(theBoat.group);
  const castMode=castEnabled(window);
  const landing=castMode?companionLanding(theBoat.group,shoreB,boatPos,(x,z)=>town.physics.ground(x,z)):null;
  const landed=()=>!visiting?landing:null;

  // The cast is optional. Story names alone cannot create renderables or colliders.
  const names = Object.fromEntries(ep.personagens.map((p) => [p.id, p.nome]));
  const specs = makeNpcs(meta, names);
  const nets=castMode?companionNets(terrain,pt(P.simao),sceneryMesh(assets['rede-amontoada'])):null;
  if(nets?.stowed){scene.add(nets.stowed.pile);town.boxes.push(nets.stowed.box);}
  const net = castNet(assets);
  {
    const s = specs[0].pos, a = specs[0].facing;
    const x=s.x + Math.sin(a) * 3.2 + (specs[1].pos.x - s.x) / 2,z=s.z - Math.cos(a) * 3.2 + (specs[1].pos.z - s.z) / 2;
    net.geometry.computeBoundingBox();const bounds=net.geometry.boundingBox!;
    const placement=findCastNetWaterPlacement(terrain,{min:bounds.min.toArray(),max:bounds.max.toArray()},{...(nets?.cast??{x,z}),rot:net.rotation.y},{rootY:CAST_NET_ROOT_Y});
    net.userData.waterPlacement=placement;
    net.visible=!!placement;
    if(placement){net.position.set(placement.x,placement.y,placement.z);scene.add(net);}
  }

  const strand=fishingShore(terrain,houseMaps,{
    routes:[...keep,...(life?.keepClear??[])],
    obstacles:[...town.boxes,...harbor.obstacles,...(landing?[landing.box]:[])],
    doors:town.thresholds,trees:vegetation.userData.treeSpots,
    low:startupProfile.mobile||quality==='low',ultra:quality==='ultra',
  });
  scene.add(strand.group);
  startup.signal.addEventListener('abort',strand.dispose,{once:true});

  // Preserve the delivered skin, skeleton and shared normalization ancestor.
  const hero = actor;
  const heroSource = 'tripo-r1/hero-native-skeleton';
  scene.add(hero.root);
  const player = { pos: pt(P.start), heading: Math.atan2(P.beach[0] - P.start[0], -(P.beach[1] - P.start[1])), speed: 0 };
  let simao:NpcActor|null=null,simNav:NpcNavigation|null=null,npcStarted=false,optionalActorsStarted=false;
  let npcStatus='not-started',npcError:string|null=null;
  const actualNpc=()=>simao?.root.visible&&simao.root.parent&&simNav?simNav:null;
  const npcFollowers=()=>{
    const nav=actualNpc();
    return [...(nav&&state.followers.includes('simao')?[{id:'simao',pos:nav.pos,kind:'follower' as const}]:[]),
      ...companions.followers()];
  };

  const camera = new DisplayCamera(touch && innerHeight > innerWidth ? 62 : 52, viewAspect(innerWidth,innerHeight), 0.1, 60000);
  const cam = { yaw: player.heading, pitch: 0.2, dist: touch && innerHeight > innerWidth ? 5.2 : 4.4, idle: 0 };
  // ?cam=mola: the head the camera looks at trails him on a spring, and the camera eases back out after a wall (camera.ts)
  const camMode = parseCam(params.get("cam"));
  const pivot = spring3(player.pos.x, 0, player.pos.z), boom = { x: cam.dist, v: 0 };
  const headWas: [number, number, number] = [player.pos.x, 0, player.pos.z];   // the head one frame ago (moving target)

  const input = new Input(canvas, $("joy"), $("knob"), $("act"));
  const depthBar=depthControls($("hud"),startup.signal);
  $("prompt").onclick=()=>{input.queueAction();$("prompt").blur();};
  // Each modal owns its pause reason; closing one must not clear another panel's pause.
  const panelPauses = new Set<'feedback'|'worldmap'|'biblia'|'overlay'|'journal'|'photo'>();
  const setPanelPaused = (panel:'feedback'|'worldmap'|'biblia'|'overlay'|'journal'|'photo',open:boolean) => {
    const changed=panelPauses.has(panel)!==open;
    if(open)panelPauses.add(panel);else panelPauses.delete(panel);
    input.setSuspended(panelPauses.size>0);
    if(panelPauses.size)depthBar.hide();
    syncAudio();
    if(changed&&panel!=='overlay')sfx.panel(panel,open);
  };
  setupFeedbackPanel((open) => setPanelPaused('feedback',open));
  const sfx = new Sfx();
  const streetTalk=new LocalTalk(player,()=>residents.crowd);
  ride.onSplash(()=>sfx.action('ride:splash'));
  ride.onImpact?.(hit=>{
    sfx.action('ride:knock',hit.kind);
    if(hit.speed>1.25)gamepad.feedback();
  });
  work.onImpact((kind,broken)=>sfx.action(broken?'work:crack':'work:land',kind));
  const hud = new Hud(ep, meta, img, input.touch, keep);
  const goals = makeGoals(meta);
  const state = initialState();
  const contextAction=new ContextAction(),waterBuffer=new WaterActionBuffer();
  let actionFocus:string|null=null,activeTalk:Conversation|null=null;
  let actionReceiver:Receiver={to:'none'},nearActions:Target[]=[],hasMissionAction=false;
  const focusButton=document.createElement('button');focusButton.type='button';focusButton.id='switch-action';
  focusButton.className='action-switch';focusButton.hidden=true;focusButton.textContent=input.touch?'Trocar ação':'Trocar ação · Q';
  focusButton.setAttribute('aria-label','Trocar alvo da ação');$('hud').append(focusButton);
  focusButton.addEventListener('click',()=>input.queueFocus());
  let ended = false,visiting=false;
  // after the episode (freeroam.ts): keep exploring, the way back to the village and the clause of Mark 1:21
  const roam = initialRoam();
  const epilogue = epilogueLine(ep);
  const roamGoal = { at: pt(P.start), radius: EPILOGUE_RADIUS_M };       // where the walk began, inside the village
  // the lane and the shore walked the other way, for the radar's dots on the way back
  const wayBack = keep.slice().reverse().map((r) => ({ ...r, ax: r.bx, az: r.bz, bx: r.ax, bz: r.az }));
  // the region's places (places.ts) and the ones this browser has already found
  const catalogue = {...meta,places:[...meta.places,...GALILEE_SITES.map(s=>({id:s.id,nome:s.name,x:s.x,z:s.z,square:s.square}))]};
  // Keep finds across quality switches, including the places outside the small map.
  const allPlaces = regionPlaces(catalogue, ep, (x, z) => terrain.heightAt(x, z), movementMargin);
  const regionList = allPlaces.filter(p=>terrain.inside(p.x,p.z,movementMargin));
  const storedPlaces = parseFound((() => { try { return localStorage.getItem(PLACES_KEY); } catch { return null; } })(), allPlaces);
  const foundPlaces = new Set(regionList.filter(p=>storedPlaces.has(p.id)).map(p=>p.id));
  const homeName = regionList.find((p) => p.origem === "fonte")?.nome ?? null;
  hud.setFoundPlaces(regionList.filter((p) => foundPlaces.has(p.id)));
  // the Bible (bible.ts, bibleui.ts): the passage verse by verse, in its place in the chronological reading. Opening it
  // is how the player learns the next step: until then the mission line asks for it and the radar shows no goal.
  const {steps:bibleSteps,episode:bibleEpisode,order:bibleOrder,teachingIndex:teachingBibleIndex}=teachingReading(ep,goals,homeName,!!life,bibleData as BibleData);
  const stepNow = () => roam.phase==='free'&&life?teachingBibleIndex+(teaching.phase==='done'?1:0):currentStep(bibleSteps, state.phase, state.mission, roam.phase);
  let bibleRead = -1;                                   // the furthest step whose verses were opened
  const sealedStep = () => { if(visiting)return null;const k = stepNow(); return k < bibleSteps.length && bibleRead < k ? bibleSteps[k] : null; };
  const bible = setupBible({
    episode: bibleEpisode, steps: bibleSteps, entries: bibleOrder.entries, after: bibleOrder.after, gospelName: bibleOrder.gospelName,
    current: stepNow,
    canOpen: () => !panelPauses.size&&!$("hud").hidden && state.phase !== "intro" && Boolean($("credits").hidden && $("nuvem").hidden && $("end").hidden),
    onOpenChange: (open) => setPanelPaused("biblia", open),
    onRead: (step) => { bibleRead = Math.max(bibleRead, step); },
    notice: BLIVRE_NOTICE, orderSource: "Ordem de leitura: roteiro editorial do Bíblia Conectada. Texto de cada passagem: Bíblia Livre, sem alteração.",
  });
  $("obj").addEventListener("click", () => bible.open());
  // One graph, created by Go; audio never participates in startup readiness.
  let natureAudio:FaunaAudio|null=null,natureRunning=false;
  let faunaScene:FaunaScene|null=null,faunaPopulation:FaunaPopulation|null=null,faunaAgents:FaunaAgent[]=[];
  const pedestrians=(x:number,z:number,r:number)=>{
    const nav=actualNpc();
    return companions.occupied(x,z,r)||!!residents.crowd?.occupied(x,z,r)||
      !!nav&&((x-nav.pos.x)**2+(z-nav.pos.z)**2<(r+NPC_MOTION.radius)**2);
  };
  const bystander=(x:number,z:number,r:number)=>pedestrians(x,z,r)||
    faunaAgents.some(a=>a.kind!=='fish'&&(x-a.x)**2+(z-a.z)**2<(r+a.radius)**2);
  work.setBystander(bystander);
  ride.setPierOccupancy((x,z)=>bystander(x,z,.30));
  const animals=new AnimalCare(household,()=>faunaScene?.visibleApprovedAgents()??[]);
  const yardSound=new YardSound(),wellSound=new WellSound();
  const yardSpace=new AnimalSpace((x,z,r)=>town.physics.blocked(x,z,r)||treeBlocked(x,z,r)||
    work.blocked(x,z,r)||pedestrians(x,z,r));
  const mountTrip=new RidingTrip({
    world:ridingWorld({physics:town.physics,margin:movementMargin,obstacles:[...town.boxes,...town.thresholds,...harbor.obstacles],
      blocked:(x,z,r)=>treeBlocked(x,z,r)||work.blocked(x,z,r)||!!landed()&&insideObstacle(x,z,landed()!.box,r)||
        !!nets?.stowed&&insideObstacle(x,z,nets.stowed.box,r),
      shore:(x,z)=>deck(x,z)!==null||harbor.blocked(x,z)||ride.blocked(x,z),occupied:pedestrians,animals:()=>faunaAgents}),
    nearby:p=>animals.riders(p),ready:a=>rider.available&&!!faunaScene?.saddle(a),
    hold:(a,on)=>animals.riding(a,on),tell:(msg,time)=>household.say(msg,time),
    incline:a=>{if(faunaPopulation)supportIncline(a,faunaPopulation.habitatTerrain)},
  });
  const hoofFloor=(x:number,z:number)=>town.physics.heightAt(x,z);
  let faunaStarted=false,faunaStatus='not-started',faunaError:string|null=null;
  let faunaBlocked:(x:number,z:number)=>boolean=()=>false;
  const AUDIO_KEY='gta:audio-muted';
  let audioMuted=(()=>{try{return localStorage.getItem(AUDIO_KEY)==='1';}catch{return false;}})();
  sfx.setMuted(audioMuted);
  const audioAllowed=()=>!document.hidden&&!startup.signal.aborted&&state.phase!=='intro'&&!panelPauses.size&&
    $('credits').hidden&&$('nuvem').hidden&&$('end').hidden&&!($('feedback') as HTMLDialogElement).open;
  const syncAudio=()=>{
    const allowed=audioAllowed();sfx.setPaused(!allowed);
    const running=allowed&&!audioMuted;
    streetTalk.sync(running&&visiting,prefs.voices);
    if(!running||!visiting){yardSound.stop();wellSound.stop();}
    if(natureAudio&&running!==natureRunning){if(running)natureAudio.resume();else natureAudio.stop();natureRunning=running;}
  };
  const soundButton=document.createElement('button');soundButton.id='soundbtn';soundButton.type='button';soundButton.className='credbtn';
  const updateSoundButton=()=>{
    soundButton.disabled=!sfx.available;
    soundButton.textContent=!sfx.available?'Som indisponível':audioMuted?'Som desligado':'Som ligado';
    soundButton.setAttribute('aria-pressed',String(sfx.available&&!audioMuted));
    soundButton.setAttribute('aria-label',!sfx.available?'Este navegador não oferece áudio para o jogo':audioMuted?'Ativar som do jogo':'Silenciar som do jogo');
  };
  updateSoundButton();$('sound-anchor').before(soundButton);soundButton.hidden=true;
  soundButton.addEventListener('click',()=>{
    audioMuted=!audioMuted;sfx.setMuted(audioMuted);updateSoundButton();
    try{localStorage.setItem(AUDIO_KEY,audioMuted?'1':'0');}catch{/* Preference still works for this page. */}
    if(!audioMuted)sfx.resumeFromGesture();syncAudio();
  });
  const resumeAudioFromGesture=()=>{if(audioAllowed()&&!audioMuted)sfx.resumeFromGesture();};
  addEventListener('pointerdown',resumeAudioFromGesture,{capture:true,passive:true});
  addEventListener('keydown',resumeAudioFromGesture,{capture:true});
  document.addEventListener('visibilitychange',syncAudio);
  addEventListener('pagehide',()=>{streetTalk.sync(false,0);yardSound.stop();wellSound.stop();natureAudio?.stop();natureRunning=false;sfx.setPaused(true);});
  const overlayIsOpen=()=>!$('credits').hidden||!$('nuvem').hidden||!$('end').hidden;
  const syncOverlay=()=>setPanelPaused('overlay',overlayIsOpen());
  const audioPanels=new MutationObserver(syncOverlay);
  for(const id of ['credits','nuvem','end'])audioPanels.observe($(id),{attributes:true,attributeFilter:['hidden']});
  startup.signal.addEventListener('abort',()=>{
    wellSound.dispose();yardSound.dispose();streetTalk.dispose();mountTrip.reset();wellPose.dispose();patPose.dispose();rider.dispose();residents.dispose();
    markets.dispose();
    natureAudio?.dispose();natureRunning=false;sfx.setPaused(true);audioPanels.disconnect();
    faunaScene?.dispose();faunaPopulation?.clear();faunaPopulation=null;faunaAgents=[];faunaBlocked=()=>false;faunaStatus='disposed';
    simao?.dispose();simao=null;simNav=null;npcStatus='disposed';
  },{once:true});
  const audioCreditHeading=document.createElement('h4');audioCreditHeading.textContent='Gravações de natureza';
  const audioCredit=document.createElement('p');audioCredit.textContent='Gravações modernas usadas na recriação: ';
  FAUNA_AUDIO_CREDITS.forEach((source,i)=>{if(i)audioCredit.append(', ');const link=document.createElement('a');link.textContent=source.author;link.href=source.url;link.target='_blank';link.rel='noopener';audioCredit.append(link);});
  audioCredit.append(' (Freesound). ');
  const audioLicense=document.createElement('a');audioLicense.href='https://creativecommons.org/publicdomain/zero/1.0/';audioLicense.textContent='CC0 1.0';audioLicense.target='_blank';audioLicense.rel='noopener';audioCredit.append(audioLicense,'. ');
  const audioSources=document.createElement('a');audioSources.href=`${import.meta.env.BASE_URL}audio/fauna/SOURCES.json`;audioSources.textContent='Registro das adaptações';audioSources.target='_blank';audioSources.rel='noopener';audioCredit.append(audioSources);
  const foley=document.createElement('a');foley.href=import.meta.env.BASE_URL+'audio/vila/SOURCES.json';
  foley.textContent='Passos e objetos · fontes CC0';foley.target='_blank';foley.rel='noopener';audioCredit.append(' · ',foley);
  $('credbody').append(audioCreditHeading,audioCredit);
  // WebKit may stop fetches before pagehide and let the next resident in
  // the queue start in a detached document. Cancel optional downloads at
  // the start of navigation. No prompt, and no disposal of the main scene.
  const downloads = new AbortController();
  const castSignal = AbortSignal.any([startup.signal, downloads.signal]);
  let streamingCast = false;
  const stopDownloads = () => { if (streamingCast) downloads.abort(); };
  addEventListener("pageshow", event => {
    if (event.persisted && downloads.signal.aborted) location.reload();
  });
  const failFauna=(error:unknown)=>{
    yardSpace.sync([]);bond.reset();
    if(mountTrip.active){mountTrip.reset();recover();}
    faunaScene?.dispose();faunaPopulation?.clear();faunaPopulation=null;faunaAgents=[];faunaBlocked=()=>false;
    faunaError=String(error);faunaStatus=castSignal.aborted?'disposed':'unavailable';
    if(!castSignal.aborted)console.warn('Fauna opcional indisponível; a jornada continua.',error);
  };
  const maxAnimals=startupProfile.mobile?24:48;
  const createFauna=(manifest:ReturnType<typeof faunaAssetsManifest>)=>new FaunaScene(manifest,{mobile:startupProfile.mobile,signal:castSignal,maxAgents:maxAnimals,
    animateRadius:45,visibleRadius:90,onError:(kind,error)=>console.warn(`Animal opcional indisponível: ${kind}`,error)});
  const prepareFauna=async()=>{
    const fauna=createFauna(faunaAssetsManifest(false,import.meta.env.BASE_URL));
    try{await fauna.load();return fauna;}catch(error){fauna.dispose();throw error;}
  };
  let preparedFauna:Prefetch<FaunaScene>|undefined;
  const startFauna=async()=>{
    if(faunaStarted||castSignal.aborted)return;faunaStarted=true;
    try{
      const manifest=faunaAssetsManifest(startupProfile.mobile,import.meta.env.BASE_URL);
      if(!manifest.length){faunaStatus='no-approved-assets';return;}
      faunaStatus='loading';
      const optional=preparedFauna?await preparedFauna.take():createFauna(manifest);
      if(castSignal.aborted){optional.dispose();return;}
      faunaScene=optional;scene.add(optional.root);
      if(!preparedFauna)await optional.load();
      if(castSignal.aborted)return;
      const loaded=new Set(optional.diagnostics().loadedKinds),approved=manifest.filter(asset=>loaded.has(asset.kind));
      if(!approved.length){faunaStatus='unavailable';return;}
      // Static obstacle buckets keep each nearby animal query independent of the full town size.
      faunaBlocked=faunaObstacles([...town.boxes,...town.thresholds,...harbor.obstacles],treeBlocked);
      // Use the fitted visual footprints, never an older plan or prop collider as a house.
      faunaPopulation=createFaunaPopulation({courtyards:animalYards(P.start),
        occupied:(x,z,r)=>companions.occupied(x,z,r)||!!residents.crowd?.occupied(x,z,r),terrain:{size:terrain.extent,meta:terrain.meta,inside:terrain.inside.bind(terrain),
        heightAt:(x,z)=>town.physics.ground(x,z)},routes:keep,buildings:town.plans,
        blocked:faunaBlocked,playableMargin:movementMargin,species:approved.map(asset=>asset.kind),
        bodies:Object.fromEntries(approved.map(asset=>[asset.kind,asset.body])),maxAgents:maxAnimals});
      faunaStatus='ready';
    }catch(error){failFauna(error);}
  };
  const cruise=new RoadCruise();
  const yardAlongRoute=(p:Vec2,q:Vec2,margin:number)=>
    yardSpace.routeBlocked(p,q,town.physics.heightAt(p.x,p.z),margin);
  const changePace=()=>{
    if(!cruise.eligible||panelPauses.size||overlayIsOpen()||hudEl.hidden)return;
    const accelerated=cruise.togglePace();
    household.say(accelerated?'Viagem acelerada. O passo volta ao normal perto do destino.':'Velocidade normal.');
  };
  const compass=navigation(household,town.homes,town.market,cruise,changePace);
  window.addEventListener('keydown',e=>{
    if(e.code!=='KeyT'||e.repeat||e.ctrlKey||e.altKey||e.metaKey||
      e.target instanceof Element&&e.target.closest('input,select,textarea,[contenteditable]'))return;
    changePace();
  },{signal:startup.signal});
  const expedition=()=>visiting&&highlands?journey.view():null;
  const activeTrip=()=>{const v=expedition();return v?.active?v:null;};
  const matchesPin=(p:Vec2|null,b:Vec2|null)=>!!p&&!!b&&Math.hypot(p.x-b.x,p.z-b.z)<.01;
  let previousStop:Vec2|null=null;
  const pinTask=()=>{
    const stop=activeTrip()?.pin??null;
    previousStop=stop;compass.pin(stop);
  };
  let portMark:Vec2|null=null;
  const atlas=galileeAtlas(terrain,network,lanes);
  let walkingTo:Vec2|null=null,doorHeading:number|null=null,doorOrbit:number|null=null,doorSettle=0;
  const walkBlock=()=>drawing.active?'Solte a corda antes de seguir a pé':bond.active?'Termine o carinho para seguir a pé':mountTrip.active?'Desça do jumento para seguir a pé':ascent.active||motion.inMotion||motion.depth>.5||!ride.active&&motion.y-footSurface(player.pos.x,player.pos.z)>.17?'Volte a pisar em terra firme para seguir':walkingRestriction({
    visiting,aboard:ride.active,carrying:loadedHands(),delivery:!!commerce.destination,
    talking:!!activeTalk,leading:animals.walkSpeed!==null,
  });
  hud.setVillage(town.homes,town.market,compass.waypointAt,atlas);
  const map=setupWorldMap({terrain,image:img,homes:town.homes,stations:town.market,ladders,atlas,
    expedition:activeTrip,diveNote:()=>anchorGuide(anilStage()),fishingTask:()=>visiting&&!fishingStage()&&residents.portraits.models.has('pescador')?
      fishingLead():fishingTask(),
    census:()=>{
      const crowd=residents.crowd;
      if(!crowd)return residents.status==='unavailable'?'unavailable':'pending';
      const travellers=crowd.caravans?.travelling??0;
      return {locals:crowd.people.length-travellers,travellers,active:crowd.near.length,limit:crowd.limit};
    },
    ports:()=>[{...BOAT_SPOT,label:'Porto de Cafarnaum'},...ride.ports()],
    fishermen:label=>visiting?fisherMarkers(harbor.crew,ride,fishingStage(),label,anilStage()==='returned'):[],
    vessels:()=>visiting?ride.markers():[],pierTasks:()=>visiting?ride.pierTasks():[],pierPlans:()=>ride.piers,aboard:()=>ride.active,
    walkBlock,
    walk:points=>{
      walkingTo=compass.waypointAt();
      if(!walkingTo||!cruise.start(points))return false;
      doorSettle=0;
      const end=points.at(-1)!;
      doorHeading=homeHeading(household,compass.waypointAt(),end,map.routeGate());
      // Lead a street entrance. In a small room the nearest free wall
      // is often across the handle, so the eye follows the path instead.
      doorOrbit=town.physics.at(end.x,end.z)?null:doorHeading;
      household.say(cruise.eligible?(touch?'Toque em 4× para acelerar. Mova o analógico para parar.':'T para acelerar a viagem. Mova o personagem para assumir o controle.'):'Mova o personagem para assumir o controle.');
      return true;
    },
    neighbour:()=>visiting&&!mountTrip.active&&!ride.active&&!commerce.destination?
      neighbourPin(residents.crowd,player.pos,(p,r)=>!blocked(p.x,p.z,false)&&!town.physics.at(p.x,p.z)&&
        Math.abs(town.physics.heightAt(p.x,p.z)-r.y)<.43&&town.physics.clearLine(p,r)):null,
    ridingPins:()=>visiting&&faunaStatus==='ready'&&rider.available?
      ridingPins(mountTrip,faunaScene?.visibleApprovedAgents()??[],player.pos,!!highlands):[],
    animals:()=>animals.markers(),waypoint:compass.waypointAt,pin:compass.pin,
    clearLine:(a,b)=>town.physics.clearLine(a,b),
    heightAt:(x,z)=>deck(x,z)??town.physics.heightAt(x,z),
    gateOpen:id=>{
      const door=town.physics.doors.get(id);return !!door&&(door.moving?!door.open:door.open);
    },
    activities:()=>[{...harbor.fishingSpot,label:'Pesca no cais'},...(visiting?[ride.spot]:[]),...work.tables.map(t=>({...t.approach,label:'Mesa de artesanato'}))],
    visiting:()=>visiting,delivery:()=>commerce.destination,blocked:(x,z)=>blocked(x,z,false),episode:ep,routes:keep,goals,buildings:town.boxes,movementMargin,
    player:()=>player,state:()=>state,
    canOpen:()=>!panelPauses.size&&!$("hud").hidden && (state.phase==='play'||state.phase==='line'||roam.phase!=='off') && Boolean($("credits").hidden && $("nuvem").hidden && $("end").hidden),
    onOpenChange:open=>setPanelPaused('worldmap',open),button:$("mapbtn") as HTMLButtonElement});

  $('radarbtn').onclick=()=>map.openLocal();
  let refreshFrames:(()=>void)|undefined;
  let resizeTimer:ReturnType<typeof setTimeout>;
  addEventListener("resize", () => { clearTimeout(resizeTimer);resizeTimer=setTimeout(()=>{
    syncResolution();
    sizeView();refreshFrames?.();
    camera.aspect = viewAspect(innerWidth,innerHeight);
    camera.fov = touch && innerHeight > innerWidth ? 62 : 52;
    camera.updateProjectionMatrix();
    if (csm?.camera) csm.updateFrustums();          // cascades follow the new fov/aspect (no-op before their first build)
  },150); });

  // ---- saved progress (save.ts): this browser's copy, autosaved
  const store = new LocalSaveStore();
  let save = store.load(Date.now());
  const visit=new VisitCheckpoint(terrain.extent,movementMargin);
  let visitLocal=false;
  const binding=()=>{
    const slot=(()=>{try{return localStorage;}catch{return null;}})();
    household.bind(save.id,slot);
    journey.bind(save.id,slot);visit.bind(save.id,slot);
    tasks.bind();
  };
  binding();
  let savedAt = { x: player.pos.x, z: player.pos.z }, sinceSave = 0, playedSince = 0;
  const persist = (show: boolean) => {
    if (state.phase === "intro") return;
    household.persist();work.persist();
    // A saved point must be reachable by an ordinary walker. A fall, a table,
    // open water or a half-completed climb never displaces a safe stop.
    const hold=!ride.active&&(mountTrip.active||ascent.active||motion.inMotion||motion.depth>.5||
      !motion.wet&&motion.y>footSurface(player.pos.x,player.pos.z)+.19);
    if(hold&&show)household.say('Seu ponto de retorno fica na última posição segura em terra ou no cais.');
    if(visiting){
      const dock=ride.voyage,back=hold?footing.latest:null;
      const saved=visit.save({pos:back?.pos??player.pos,heading:back?.heading??player.heading,yaw:cam.yaw,pitch:cam.pitch,
        port:back?back.port:dock.ashore?dock.portId:null,mark:compass.waypointAt()},ride.active||hold&&!back);
      if(!ride.active&&(!hold||back))visitLocal=visitLocal&&saved;
      if(show&&saved&&visitLocal&&!hold)hud.flashSaved();
      if(show&&ride.active)household.say('No lago, o ponto de retorno fica no último cais.');
      sinceSave=0;if(!ride.active&&(!hold||back))savedAt={...back?.pos??player.pos};playedSince=0;return;
    }
    const now = Date.now();
    save = { ...save, updatedAt: now, playSeconds: save.playSeconds + playedSince,
      current: state.phase === "done" ? null : { episode: ep.id, mission: state.mission, pos: { ...(hold?footing.latest?.pos??savedAt:player.pos) }, heading: player.heading } };
    playedSince = 0; sinceSave = 0; if(!hold)savedAt = { ...player.pos };
    if (store.write(save) && show) hud.flashSaved();
    if (show || now - cloudPushedAt > 60_000) pushCloud(false);     // a ticked mission at once; walking, once a minute
  };

  // ---- the cloud copy (cloud.ts): off until src/data/nuvem.json is switched on (tests: ?debug&nuvem=1)
  const cloud = new Cloud({ ...(nuvem as CloudConfig), enabled: (nuvem as CloudConfig).enabled || (DEBUG && params.get("nuvem") === "1") });
  const CODE_KEY = "gta:cloud-code";
  const readCode = () => { try { return localStorage.getItem(CODE_KEY); } catch { return null; } };
  const writeCode = (c: string) => { try { localStorage.setItem(CODE_KEY, c); } catch { /* the panel still shows it */ } };
  const NICK_KEY = "gta:nick";
  let nick: string | null = (() => { try { return localStorage.getItem(NICK_KEY); } catch { return null; } })();
  const keepNick = (n: string | null) => { nick = n; try { if (n) localStorage.setItem(NICK_KEY, n); } catch { /* shown this session */ } };
  let cloudPushedAt = 0, cloudState: "off" | "synced" | "offline" = cloud.enabled ? "offline" : "off";
  const pushCloud = (keepalive: boolean) => {
    if (!cloud.enabled) return;
    let code = readCode();
    if (!code) { code = newCode(); writeCode(code); }
    cloudPushedAt = Date.now();
    cloud.put(code, save, keepalive).then(() => { cloudState = "synced"; }, () => { cloudState = "offline"; });
  };
  if (cloud.enabled && readCode()) {
    // meet the cloud copy before the start card, so "Continuar" shows the furthest mission (at most 4 s)
    const r = await Promise.race([syncOnce(save, readCode()!, cloud), new Promise<null>((ok) => setTimeout(() => ok(null), 4000))]);
    if (r) { save = r.save; cloudState = r.status; if (r.status === "synced") { store.write(save); if (r.nick) keepNick(r.nick); } }
  }
  addEventListener("pagehide", () => { persist(false); pushCloud(true); });
  // The guide and Bible are in-game departures. Keep the two independent
  // checkpoints separate, including when a player owns both of them.
  document.addEventListener("click", e => {
    if (!followsHere(e) || !(e.target instanceof Element) || !e.target.closest("a.map-temple,a.bible-temple") ||
        state.phase === "intro" || state.phase === "done") return;
    persist(false);
    stopDownloads();
    if (store.status !== "ok" || (visiting ? !visitLocal || !visit.current : save.current?.episode !== ep.id)) return;
    travel.depart("templo", {
      profile: save.id, mode: visiting ? "exploration" : "story",
      readStep: !visiting && bibleRead === stepNow() ? bibleRead : undefined,
    });
  });
  // A page restored from the back-forward cache still has the old in-memory
  // record. Merge a finished trip before the next Galilee autosave.
  addEventListener("pageshow", event => {
    if (!event.persisted) return;
    const latest = store.load(Date.now());
    if (latest.id === save.id) save = mergeSaves(save, latest);
  });
  document.addEventListener("visibilitychange", () => { if (document.visibilityState === "hidden") persist(false); });

  const worldStore=new WorldStateStore();
  let worldRecord=worldStore.load(save.id,'cafarnaum-r15',Date.now());
  let awaitCedro:{pin:ReturnType<typeof compass.waypointAt>}|null=null;
  function anilStage(){return visiting?anchorStage(worldRecord):null;}
  function anilGoal(){return anchorGoal(anilStage(),()=>harbor.crew.mapPoint(CEDRO));}
  function fishingStage(){return visiting?savedStage(worldRecord,BASKET_ID):null;}
  function fishingTask(){return basketGoal(fishingStage(),harbor.basket.point);}
  let teaching=restoreTeaching(savedStage(worldRecord,TEACHING_ID)),teachingAnnounceLeft=0;
  const teachingText=teachingLines(teachingData);
  const applyTeaching=(result:TeachingStep)=>{
    teaching=result.next;
    const next=recordTeaching(worldRecord,result.events,Date.now());
    if(next!==worldRecord){worldRecord=next;worldStore.write(worldRecord);}
    for(const event of result.events){
      if(event.type==='line')sfx.line();
      if(event.type==='done'){sfx.done();teachingAnnounceLeft=readingTime(teachingData.depois.texto);}
    }
  };
  const currentTeaching=()=>life&&roam.phase==='free'?teachingView(teaching,life.teaching,teachingData,teachingText,player.pos,input.touch):null;

  const handle = (evs: Event[]) => {
    for (const e of evs) {
      if (e.type === "mission-start") sfx.thump(e.mission ? 0.28 : 0.55);
      if (e.type === "line") sfx.line();
      if (e.type === "mission-done" && e.mission < ep.missoes.length - 1) sfx.done();
      // Follow events already update narrative state in missions.ts. They create no absent visual actors.
      if (e.type === "mission-done") {
        save = recordMission(save, ep.id, e.mission, ep.missoes.length, Date.now());
        persist(true);
      }
      if (e.type === "episode-done") {
        sfx.finale();
        ended = true;
        save = { ...save, current: null };
        persist(false);
        setTimeout(() => hud.end(state.filled), 1200);
      }
    }
  };

  // the start card: continue a run in progress, or start one (a finished episode starts a new run, keeping its record)
  const total = ep.missoes.length;
  let prog = episodeProgress(save, ep.id);
  const canContinue=()=>prog.missionsDone<total&&(prog.missionsDone>0||(save.current?.episode===ep.id&&save.current.mission===0));
  let resumable = canContinue();
  const openGame = () => {
    const graph=sfx.start();
    if(graph){
      streetTalk.connect(graph.context,graph.output);
      yardSound.connect(graph.context,graph.output);wellSound.connect(graph.context,graph.output);
    }
    if(graph&&!natureAudio)natureAudio=new FaunaAudio(graph.context,graph.output,faunaAudioManifest(import.meta.env.BASE_URL),{habitats,maxVoices:3,onError:(id,error)=>console.warn(`Som opcional indisponível: ${id}`,error)});
    hud.show();
    sfx.setPaused(false);
  };
  /** A player who finished the episode can explore without replaying it. Narrative progress keeps four names;
   * only actors with a loaded, visible rig may become actual radar followers. */
  const beginExplore = () => {
    if(visiting)return;
    openGame();
    Object.assign(state, finishedState(ep, goals));
    ended = true;
    player.pos.x = P.start[0]; player.pos.z = P.start[1];
    player.heading = Math.atan2(P.beach[0] - P.start[0], -(P.beach[1] - P.start[1]));
    cam.yaw = player.heading;
    startFree(roam);
    newFooting();
    syncAudio();void startOptionalActors();
  };
  const beginPlay = (resume: boolean) => {
    if(visiting)return;
    openGame();
    if (resume) {
      Object.assign(state, restoreState(ep, goals, prog.missionsDone));
      const c = save.current;
      const k = state.mission;
      const checkpoint = k === 0 ? pt(P.start) : goals[k - 1].at;
      const ok = c && c.episode === ep.id && c.mission === k && terrain.inside(c.pos.x, c.pos.z, movementMargin) && !blocked(c.pos.x, c.pos.z);
      player.pos.x = ok ? c.pos.x : checkpoint.x; player.pos.z = ok ? c.pos.z : checkpoint.z;
      player.heading = ok ? c.heading : Math.atan2(goals[k].at.x - player.pos.x, -(goals[k].at.z - player.pos.z));
      cam.yaw = player.heading;
      handle([{ type: "mission-start", mission: k }]);
    } else {
      save = restartEpisode(save, ep.id, Date.now());
      handle(startEpisode(state));
    }
    newFooting();
    syncAudio();persist(false);void startOptionalActors();
  };
  const showStartCard = () => {
    if(household.saveId!==save.id)binding();
    $('visit-label').textContent=visit.current?'Retomar exploração':highlands?'Explorar a Galileia':'Explorar Cafarnaum';
    $('visit-market').hidden=!visit.current;
    prog = episodeProgress(save, ep.id);
    resumable = canContinue();
    const where = cloudState === "synced" ? "neste aparelho e na nuvem" : "neste aparelho";
    const who = nick ? `Jogando como ${nick}. ` : "";
    const note = store.status === "ok" ? `${who}O progresso fica salvo automaticamente ${where}.`
      : store.status === "newer" ? "Este progresso foi salvo por uma versão mais nova do jogo: atualize a página para continuar."
      : "Este navegador não está deixando salvar (janela anônima?). Dá pra jogar, mas o progresso não fica.";
    if (resumable) hud.startCard({ primary: `Continuar · Missão ${prog.missionsDone + 1} de ${total}`, secondary: "Começar do zero", note });
    else if (prog.completions > 0) hud.startCard({ primary: "Jogar de novo", secondary: "Explorar a região", note: `Episódio concluído ${prog.completions === 1 ? "1 vez" : `${prog.completions} vezes`}. ${note}` });
    else hud.startCard({ primary: "Iniciar jornada", note });
  };
  // ---- same-scene benchmark (bench.ts, tools/bench.mjs): ?bench flies the fixed shots, no HUD, and times every frame
  const num = (k: string, d: number) => { const v = Number(params.get(k)); return Number.isInteger(v) && v > 0 ? v : d; };
  const bench = params.has("bench") ? new BenchRun(benchShots(P, (x, z) => terrain.heightAt(x, z)), num("warmup", 30), num("frames", 180)) : null;
  // GPU time per frame from the renderer's timestamp queries, one resolve in flight at a time (a sample may lag a frame)
  const gpuTimer = backend === "WebGPU" ? renderer.hasFeature("timestamp-query")
    : !!(renderer.backend as unknown as { disjoint?: unknown }).disjoint;
  if (bench && !gpuTimer) bench.gpuUnavailable = backend === "WebGPU" ? "sem timestamp-query neste adaptador" : "sem EXT_disjoint_timer_query_webgl2";
  let gpuPending = false, gpuLast: number | null = null, lastShotName = "";
  let benchLoadMs = NaN, benchHold = -1;             // after the timed route, hold(i) re-shows a shot for its picture
  if (bench) $("start").hidden = true;
  const fx = createPostFx(renderer, scene, camera, fxLevel, aoMode);
  let drawn=0;
  const drawFrame = sceneFrame(scene, () => {
    if(alternatePasses(lake.mesh,!!neural?.verified&&!!refreshShadow,drawn++))refreshShadow?.();
    if (fx) fx.render(); else renderer.render(scene, camera);
  });
  const neural=desktop&&desktop.endpoint!=='native'&&backend==='WebGPU'&&fx?localDisplay(canvas,desktop,()=>fx.motion(),
    ()=>gpuReader(renderer,fx.motionTexture,desktop.width,desktop.height)):null;
  if(neural)startup.signal.addEventListener('abort',neural.dispose,{once:true});
  if(desktop)canvas.style.objectFit='fill';
  refreshFrames=neural?.reset;
  const syncTransport=()=>{
    if(transport===!!neural?.enabled)return;
    transport=!!neural?.enabled;
    sizeView();
  };
  syncTransport();
  // Enable the start button only after the first scene has actually rendered.
  if (cloud.enabled) setupCloudPanel({
    ensureCode: async () => {
      let code = readCode();
      if (!code && Object.keys(save.episodes).length === 0 && !nick) return null;   // nothing to keep yet: no empty row in the cloud
      if (!code) { code = newCode(); writeCode(code); }
      await cloud.put(code, save); cloudState = "synced";
      return code;
    },
    useCode: async (code) => {
      try {
        const remote = await cloud.get(code);
        if (!remote) return "notfound";
        save = mergeSaves(save, remote.save);
        writeCode(code); store.write(save); await cloud.put(code, save); cloudState = "synced";
        keepNick(remote.nick);
        return "ok";
      } catch { return "offline"; }
    },
    onRestored: showStartCard,
    nick: () => nick,
    checkNick: async (n) => { try { return NICK_MESSAGE[await cloud.nickCheck(n)] ?? "Não deu para conferir agora."; } catch { return "Sem conexão agora."; } },
    setNick: async (n) => {
      try {
        let code = readCode();
        if (!code) { code = newCode(); writeCode(code); }
        await cloud.put(code, save);                       // the nickname lives with the save
        const r = await cloud.nickSet(code, n);
        if (r === "ok") { keepNick(n); cloudState = "synced"; }
        return { ok: r === "ok", message: NICK_MESSAGE[r] ?? "Não deu para salvar agora." };
      } catch { return { ok: false, message: "Sem conexão agora. Tente de novo em instantes." }; }
    },
  });
  const go = $("go") as HTMLButtonElement, novo = $("novo") as HTMLButtonElement;
  go.addEventListener("click", () => beginPlay(resumable));
  const beginVisit=(resume:boolean,lakeStart=false)=>{
    if(state.phase!=='intro'||go.disabled)return;
    // Preserve this visitor's village profile on a first visit. Never
    // replace a saved campaign with a free-exploration position.
    visitLocal=store.ensureProfile(save);
    if(!visitLocal)visit.bind(save.id,null);
    visiting=true;
    openGame();
    Object.assign(state,initialState(),{phase:'play'});
    // Unlike the story's own aftermath, a new visit has no scene cast.
    // Never infer eligibility from progress counts on the start card.
    if(visitBoatReady(ep,state,save,visitLocal?store.load(Date.now()):null,visiting,
      !landed()&&!companions.bodies().length,!!assets['barco-galileia']))storyHull.id=VISIT_BOAT;
    const first=town.market[0];
    const facing=-first.rot;
    const {x,z}=first.approach;
    const back={x:x-2.9*Math.sin(facing),z:z+2.9*Math.cos(facing)};
    const origin=blocked(back.x,back.z)||!town.physics.clearLine(first.approach,back)?first.approach:back;
    const last=resume?visit.current:null;
    const restored=last&&visit.resolve(p=>!blocked(p.x,p.z,false),(a,b)=>town.physics.clearLine(a,b));
    if(lakeStart){
      player.pos.x=FISHING_SPOT.x;player.pos.z=FISHING_SPOT.z-4.15;
      player.heading=cam.yaw=Math.PI;cam.pitch=.16;
      household.say(input.touch?'Corra até a ponta do cais e toque em Pular.':
        'Corra até a ponta do cais e aperte '+($('how-key').textContent||'Espaço')+' para pular.',5);
    }else if(restored){
      if(restored.port)ride.restorePort(restored.port);
      Object.assign(player.pos,restored.pos);
      player.heading=restored.heading;cam.yaw=restored.yaw;cam.pitch=restored.pitch;
    }else{
      Object.assign(player.pos,origin);player.heading=cam.yaw=facing;cam.pitch=.15;
      if(last)household.say('O caminho mudou. Você voltou à praça de Cafarnaum.');
    }
    newFooting();
    // Validate the actual berth before restoring a saved boat marker.
    if(storyHull.id===VISIT_BOAT)ride.prepareFleet(t,0,storyHull);
    if(restored)compass.pin(restoreVisitPin(restored.mark,ride.markers()));
    else if(journey.view()?.active)compass.pin(journey.view()!.pin);
    hudEl.classList.add("visiting");
    syncAudio();void startOptionalActors();persist(false);
    if(!visitLocal)household.say('A posição desta visita não pôde ser salva neste aparelho.',5);
  };
  $("visit").addEventListener("click",()=>beginVisit(true));
  $("visit-market").addEventListener("click",()=>beginVisit(false));
  $("visit-lake").addEventListener("click",()=>beginVisit(false,true));
  // starting over erases a run in progress: the button asks once more, in place
  let armed: ReturnType<typeof setTimeout> | undefined;
  novo.addEventListener("click", () => {
    // with the episode finished and no run in progress, the second button is "Explorar a região": nothing to erase
    if (!resumable && prog.completions > 0) { beginExplore(); return; }
    if (!armed) {
      novo.textContent = "Apagar a missão em andamento? Toque de novo"; novo.classList.add("armed");
      armed = setTimeout(() => { armed = undefined; novo.textContent = "Começar do zero"; novo.classList.remove("armed"); }, 4000);
      return;
    }
    clearTimeout(armed); beginPlay(false);
  });
  ($("again") as HTMLButtonElement).addEventListener("click", () => location.reload());
  // "Continuar explorando": the card goes, the region stays open (freeroam.ts)
  const beginRoam = () => {
    if (state.phase !== "done" || roam.phase !== "off") return;
    $("end").hidden = true;
    startRoam(roam, epilogue);
    syncAudio();
  };
  ($("roam") as HTMLButtonElement).addEventListener("click", beginRoam);

  // ---- movement
  const bodyBlocked = (x:number,z:number,withNpc=true) => {
    if(!terrain.inside(x,z,movementMargin)||treeBlocked(x,z,.26))return true;
    const nav=withNpc?actualNpc():null;
    if(withNpc&&companions.occupied(x,z))return true;
    const beach=landed();
    if(beach&&insideObstacle(x,z,beach.box,.3)||nets?.stowed&&insideObstacle(x,z,nets.stowed.box,.3))return true;
    return Boolean(nav&&Math.hypot(x-nav.pos.x,z-nav.pos.z)<NPC_MOTION.radius+.3);
  };
  // A guided walk never plans a swim, and followers stay on dry land.
  const outsideWalkable=(x:number,z:number,withNpc=true)=>bodyBlocked(x,z,withNpc)||
    harbor.blocked(x,z)||ride.blocked(x,z)||work.blocked(x,z)||(deck(x,z)===null&&terrain.heightAt(x,z)<-.55)||
    !!(withNpc&&residents.crowd?.blocks(x,z,player.pos));
  const blocked=(x:number,z:number,withNpc=true)=>outsideWalkable(x,z,withNpc)||town.physics.blocked(x,z);
  if(highlands)ride.useLake(terrain,(x,z)=>blocked(x,z,false),{maps:houseMaps,lanes,residents,signal:startup.signal});

  // Static buckets keep bounded follower searches independent of the full village object count.
  const npcCells=new Map<string,Obstacle[]>(),npcCellSize=24;
  for(const box of [...town.boxes,...vegetation.userData.trunks??[],...harbor.obstacles,...(landing?[landing.box]:[])]){const radius=Math.hypot(box.hx,box.hz);
    for(let z=Math.floor((box.z-radius)/npcCellSize);z<=Math.floor((box.z+radius)/npcCellSize);z++)
      for(let x=Math.floor((box.x-radius)/npcCellSize);x<=Math.floor((box.x+radius)/npcCellSize);x++){
        const key=`${x}:${z}`,list=npcCells.get(key)??[];list.push(box);npcCells.set(key,list);
      }
  }
  const npcGround:NpcGround={heightAt:(x,z)=>terrain.heightAt(x,z),inside:(x,z)=>terrain.inside(x,z,movementMargin),
    blocked:(x,z)=>(npcCells.get(`${Math.floor(x/npcCellSize)}:${Math.floor(z/npcCellSize)}`)??[]).some(box=>(box!==landing?.box||!visiting)&&insideObstacle(x,z,box,0)),
    segmentBlocked:(a,b,radius)=>{
      for(let z=Math.floor((Math.min(a.z,b.z)-radius)/npcCellSize);z<=Math.floor((Math.max(a.z,b.z)+radius)/npcCellSize);z++)
        for(let x=Math.floor((Math.min(a.x,b.x)-radius)/npcCellSize);x<=Math.floor((Math.max(a.x,b.x)+radius)/npcCellSize);x++)
          if((npcCells.get(`${x}:${z}`)??[]).some(box=>(box!==landing?.box||!visiting)&&npcCrossesBox(a,b,box,radius)))return true;
      return false;
    }};
  const companions=new Companions({
    scene,hero:player,state,specs,net:net.visible?net.position:null,landing,
    world:{...npcGround,heightAt:(x,z)=>town.physics.ground(x,z)},mobile:startupProfile.mobile,
    simao:()=>simNav,visiting:()=>visiting,occupied:(x,z,r)=>!!residents.crowd?.occupied(x,z,r),
  });
  const storyHull:StoryHull&{scale:number}={...boatPos,yaw:theBoat.group.rotation.y,scale:1};
  const mayBoard=()=>visiting&&!loadedHands()&&animals.walkSpeed===null;
  const bond=new DonkeyBond({
    care:animals,ready:a=>patPose.available&&!!faunaScene?.canPat(a),
    clear:(a,p,q)=>{
      const length=Math.hypot(q.x-p.x,q.z-p.z),n=Math.max(1,Math.ceil(length/.085));
      let last=town.physics.heightAt(p.x,p.z);
      for(let i=0;i<=n;i++){
        const x=p.x+(q.x-p.x)*i/n,z=p.z+(q.z-p.z)*i/n;
        const y=town.physics.heightAt(x,z);
        if(y<.25||Math.abs(y-last)>.032||Math.abs(y-a.y)>.42||terrain.slopeAt(x,z)>.26||blocked(x,z,false)||town.physics.at(x,z)||deck(x,z)!==null||
           pedestrians(x,z,.306)||ride.quayBlocked(x,z))return false;
        last=y;
      }
      for(const b of faunaAgents)
        if(b!==a&&b.kind!=='fish'&&(b.x-a.x)**2+(b.z-a.z)**2<20&&!animalClear(b,p,q))return false;
      return true;
    },
    tell:(text,seconds)=>household.say(text,seconds),
    cue:k=>{if(k==='stop')yardSound.stop();else if(!audioMuted&&audioAllowed())yardSound.start(k);},
  });
  const explorer=exploration({
    brush:(p,y,vx,vz)=>companions.brush(actualNpc(),p,y,vx,vz),
    touch:(p,y,vx,vz)=>{if(!resting.active&&!mountTrip.active&&!ride.active)physical?.foot.touch(p,y,vx,vz);},mayBoard,physics:town.physics,stones:town.stoneWalls,harbor,deck,wave:lakeY,crowd:()=>residents.crowd,
    animals:()=>faunaScene?yardSpace:null,precise:()=>bond.active||drawing.active,
    boat:()=>landed()?undefined:storyHull,other:bodyBlocked,say:(line,seconds)=>household.say(line,seconds)});
  const {motion,path:swimPath,submersion}=explorer;
  const wellVisit=new WellVisit({hero:player,crowd:()=>residents.crowd,talk:streetTalk,
    clear:(a,b)=>town.physics.clearLine(a,b),
    free:p=>!blocked(p.x,p.z,false)&&!town.physics.at(p.x,p.z)&&deck(p.x,p.z)===null&&
      !faunaAgents.some(a=>a.kind!=='fish'&&(a.x-p.x)**2+(a.z-p.z)**2<(a.radius+.34)**2),
    notice:(s,t)=>household.say(s,t)});
  const drawing=new WellDraw({
    clear:(s,p,q)=>{
      const length=Math.hypot(q.x-p.x,q.z-p.z),n=Math.max(1,Math.ceil(length/.085));
      let last=town.physics.heightAt(p.x,p.z);
      for(let i=0;i<=n;i++){
        const x=p.x+(q.x-p.x)*i/n,z=p.z+(q.z-p.z)*i/n;
        const y=town.physics.heightAt(x,z);
        if(y<.25||Math.abs(y-last)>.032||Math.abs(y-s.y)>REACH.rise||terrain.slopeAt(x,z)>.26||
          blocked(x,z,false)||town.physics.at(x,z)||deck(x,z)!==null||
          pedestrians(x,z,.306)||ride.quayBlocked(x,z))return false;
        last=y;
      }
      for(const b of faunaAgents)if(b.kind!=='fish'&&(b.x-s.x)**2+(b.z-s.z)**2<25&&!animalClear(b,p,q))return false;
      return true;
    },
    notice:(s,t)=>household.say(s,t),
    hold:id=>wellVisit.drawing(id),
    fill:s=>{
      if(!work.canTrade(s.id)||!commerce.use(s.id,true))return false;
      wellVisit.filled(s.id);tasks.action('station:'+s.id,s.kind,0);gamepad.feedback();
      return true;
    },
  });
  const bedHeight=(x:number,z:number)=>town.physics.ground(x,z);
  const lakeView=underwaterScene(scene,camera,lake.mesh,bedHeight,houseMaps,softWater,actor.root,lightAtlas);
  startup.signal.addEventListener('abort',lakeView.dispose,{once:true});
  const anil=anchorEncounter(scene,bedHeight,houseMaps,softWater,lakeY,(x,z)=>explorer.shore.canSurface(x,z));
  startup.signal.addEventListener('abort',anil.dispose,{once:true});
  const clearTow=(x:number,z:number)=>terrain.heightAt(x,z)<-.28&&explorer.shore.canFloat(x,z);
  explorer.carry(player.pos,footSurface(player.pos.x,player.pos.z));
  const resting=benchRest(town.physics,(x,z)=>bodyBlocked(x,z)||!!residents.crowd?.occupied(x,z,.34));
  const ascent=new RoofAscent(ladders,town.physics,p=>aboveStreet(town.physics,p,p.y)||
    !bodyBlocked(p.x,p.z)&&!residents.crowd?.occupied(p.x,p.z,.30));
  const roofRun=new RoofRun(ladders,p=>!town.physics.cameraSolid(p.x,p.y+.9,p.z,.28)&&
    (aboveStreet(town.physics,p,p.y)||!bodyBlocked(p.x,p.z)&&!residents.crowd?.occupied(p.x,p.z,.30)));
  const woodSteps=new RungSound();
  let lastRoof:ReturnType<typeof roofHome>;
  const streetAbove=()=>ascent.active||!ride.active&&aboveStreet(town.physics,player.pos,motion.y);
  const shoes=shoeFloor(town.physics,harbor,deck);
  support=(x,z)=>mountTrip.active||motion.inMotion||ascent.active?motion.y:ride.active?shoes.aboard(x,z,footSurface(x,z)):
    shoes.onLand(x,z,motion.y);
  const footing=new SafeFooting();
  const firm=(p:Vec2)=>!blocked(p.x,p.z)&&
    (deck(p.x,p.z)??town.physics.heightAt(p.x,p.z))>=-.08&&!residents.crowd?.occupied(p.x,p.z,.34);
  const markStop=()=>footing.remember(player,ride.voyage.ashore?ride.voyage.portId:null,firm);
  function newFooting(){
    mountTrip.reset();
    tracks.clear();roofRun.cancel();lastRoof=undefined;
    explorer.carry(player.pos,footSurface(player.pos.x,player.pos.z));
    resting.reset();ascent.reset();woodSteps.update(null);
    footing.reset();markStop();savedAt={...player.pos};
  }
  function recover(){
    if(state.phase==='intro')return;
    const stop=footing.retreat(player.pos,firm,(a,b)=>town.physics.clearLine(a,b));
    if(!stop){
      household.say('O ponto de volta está ocupado. Espere a passagem liberar e tente de novo.');
      return;
    }
    drawing.reset();wellSound.stop();wellView.reset();wellVisit.cancel();streetTalk.rewind();bond.reset();yardSound.stop();
    cruise.cancel();roofRun.cancel();anil.clear();activeTalk=null;actionFocus=null;contextAction.clear();
    mountTrip.reset();
    if(ride.active||ride.anchored||ride.voyage.ashore)ride.secure(stop.port);
    ride.loan?.reset();tracks.clear();
    Object.assign(player.pos,stop.pos);
    resting.reset();ascent.reset();woodSteps.update(null);
    player.speed=0;cam.yaw=player.heading=stop.heading;cam.pitch=.19;
    explorer.carry(player.pos,footSurface(player.pos.x,player.pos.z));
    persist(false);
    household.say('Você voltou a um ponto seguro. A jornada continua.',2.8);
  }
  const loadSimao=async()=>loadNpcActor(npcManifest(npcCatalog as NpcCatalog,startupProfile.mobile,import.meta.env.BASE_URL),{signal:castSignal});
  let preparedSimao:Prefetch<NpcActor>|undefined;
  const preparedCast=new Map<string,Prefetch<Awaited<ReturnType<typeof loadCastActor>>>>();
  let castPreparation:AbortController|undefined;
  const startNpc=async()=>{
    if(npcStarted||castSignal.aborted)return;npcStarted=true;npcStatus='loading';
    let loaded:NpcActor|null=null;
    try{
      loaded=await(preparedSimao?.take()??loadSimao());
      if(castSignal.aborted){loaded.dispose();return;}
      const following=state.followers.includes('simao'),story=specs.find(s=>s.id==='simao')!;
      const near=following?{x:player.pos.x-Math.sin(player.heading)*2.7,z:player.pos.z+Math.cos(player.heading)*2.7}:story.pos;
      // One validated initial placement before visibility; never relocate an existing follower to catch up.
      const spawn=npcSpawn({...npcGround,blocked:(x,z)=>npcGround.blocked(x,z)||Math.hypot(x-player.pos.x,z-player.pos.z)<1.6},near);
      if(!spawn)throw Error('Não há um ponto de apoio seguro para Simão nesta posição.');
      const facing=castMode&&!visiting&&net.visible?Math.atan2(net.position.x-spawn.x,spawn.z-net.position.z):story.facing;
      simNav=new NpcNavigation(npcGround,spawn,following?player.heading:facing,startupProfile.mobile?800:1600);
      simao=loaded;simao.place(spawn,terrain.heightAt(spawn.x,spawn.z),simNav.heading);scene.add(simao.root);npcStatus='ready';
    }catch(error){loaded?.dispose();simao=null;simNav=null;npcError=String(error);npcStatus=castSignal.aborted?'disposed':'unavailable';
      if(!castSignal.aborted)console.warn('Simão visual indisponível; o encontro narrativo continua.',error);
    }
  };
  // Separate queues: a slow or missing animal asset must not empty the plaza.
  // Only the installed edition prefetches its local residents on the start card.
  let crowdReady:Promise<void>|undefined;
  const startCrowd=()=>crowdReady??=residents.load({
    terrain,homes:town.homes,market:town.market,
    obstacles:[...town.boxes,...town.thresholds,...vegetation.userData.trunks??[],...harbor.obstacles],
    routes:keep,work:work.tables,story:life?.keepClear,harbor,roads,towns:town.towns,
  },startupProfile.mobile,startupProfile.mobile||quality==='low',castSignal,quality==='ultra',()=>{
    // If the map paused play during loading, compute the local roster once
    // without ticking the simulation or waiting for the first movement.
    if(map.isOpen())residents.crowd?.update(player.pos,0,[],camera.position);
    map.refreshCensus();
  });
  const startOptionalActors=async()=>{
    if(optionalActorsStarted)return;optionalActorsStarted=true;
    if(visiting)castPreparation?.abort(); // the free visit has no narrative crew
    streamingCast = true;
    addEventListener("beforeunload", stopDownloads, {once:true});
    try {
      const residentsReady=startCrowd();
      if(startupProfile.mobile){await startFauna();await startNpc();}
      else await Promise.all([startFauna(),startNpc()]);
      if(castMode&&!visiting&&!castSignal.aborted)
        await companions.start(CAST_IDS,id=>preparedCast.get(id)?.take()??loadCastActor(id,startupProfile.mobile,castSignal),castSignal);
      await residentsReady;
    } finally {
      streamingCast = false;
      removeEventListener("beforeunload", stopDownloads);
    }
  };

  const tmp = new THREE.Vector3(), tmp2 = new THREE.Vector3();
  const wish=new THREE.Vector3(),laneAim=new THREE.Vector3();
  const laneRay=(a:THREE.Vector3,b:THREE.Vector3,r:number)=>Math.min(
    explorer.shore.ray(a,b,null),town.physics.ray(a,b,r),harbor.ray(a,b,r),
    ride.quayRay(a,b,r),work.ray(a,b,r),landed()?.ray(a,b,r)??1);
  const laneFloor=(x:number,z:number)=>Math.max(deck(x,z)??town.physics.heightAt(x,z),0)+.4;
  const laneInside=(x:number,z:number)=>!!town.physics.at(x,z);
  const lane=laneCamera(laneRay,laneFloor,laneInside);
  const trees=groveCamera(scene,treeBlocked,laneRay,laneFloor,laneInside);
  const together=companionCamera(laneRay,laneFloor,laneInside,treeBlocked);
  const patView=patCamera(laneRay,laneFloor,laneInside,treeBlocked);
  const wellView=wellCamera(laneRay,laneFloor,laneInside,treeBlocked);
  let framing='off';
  // the story's two-shots (cinematic.ts): chosen when a line starts, blended in and out; cameraSolid matches the
  // obstruction test the follow camera already uses for houses and walls
  const cine: { shot: CineShot | null; k: number; left: boolean; why: string; ids: string[]; aim: THREE.Vector3; yaw: number; pitch: number } =
    { shot: null, k: 0, left: false, why: "", ids: [], aim: new THREE.Vector3(), yaw: 0, pitch: 0 };
  // Frame actual rigs when visible. For absent participants, retain encounter locations (nets/boat),
  // not invented actors; the narrative remains usable if the optional GLB fails.
  const cinePlace = new Map(specs.map((s) => [s.id, s.pos]));
  const cineSubjects = () => [player.pos, ...cine.ids.flatMap((id) => {
    const actual=id==='simao'?actualNpc()?.pos:companions.position(id);
    const p=actual??((id==='tiago'||id==='joao')&&landed()?landing!.center:cinePlace.get(id));
    return p?[p]:[];
   })];
  const tracks=footprints({
    root:actor.root,ground:town.physics,field:ground.userData.soilField,deck:(x,z)=>deck(x,z),
    sun,sunDir,ultra:quality==='ultra',reduced:REDUCED_MOTION,wetOnly:startupProfile.mobile||quality==='low'
  });
  scene.add(tracks.group);startup.signal.addEventListener('abort',tracks.dispose,{once:true});
  const hudEl = $("hud");
  const sunlight=lighting(scene,sun,sunDir,hemi,backdrop,REDUCED_MOTION);
  const homeHud=villageHud(hudEl,household,input.touch);
  sunlight(household.period,0);
  contents.update(player.pos,0);markets.update(player.pos,null,0);neighborhood.update(player.pos,0,household.period);
  harbor.update(0,player.pos);
  const cameraSolid = (x:number,y:number,z:number)=>town.physics.cameraSolid(x,y,z,.2)||ride.quaySolid(x,y,z,.2)||!!landed()?.solid(x,y,z,.2);
  let last = performance.now(), fpsFrames = 0, fpsT = 0;
  let measuredNR=false,lastPresent=0;
  const fpsLog: number[] = [];
  const fpsEl = $("fps");
  const photo=setupPhoto({cam,period:()=>household.period,paused:on=>setPanelPaused('photo',on),refresh:()=>neural?.reset(),
    frame:()=>displayPhoto(neural?.image??canvas,desktop,camera.aspect)});
  const applyOptions=()=>{
    residents.setDensity(activityProfile(prefs.density,!!desktop,quality));
    work.setClayContacts(!!desktop&&prefs.clayContacts);
    fpsEl.hidden=!(prefs.fps||params.has("fps")||hash==="fps");
    hudEl.classList.toggle('compact',prefs.compact);
    hudEl.style.setProperty('--type-scale',String(prefs.subtitles/100));
    const dpr=renderer.getPixelRatio();
    if(!desktop&&dpr!==renderRatio(prefs.scale,startupProfile.mobile,quality,devicePixelRatio,innerWidth,innerHeight))syncResolution();
  };
  applyOptions();
  const routeTarget=(k:string)=>{
    if(k==='expedition')return activeTrip()?.pin??null;
    if(k==='delivery'&&commerce.destination)return stationPin(commerce.destination);
    if(k==='pier')return {...harbor.fishingSpot,label:'Pesca no cais'};
    if(k==='worktable')return nearestPoint(player.pos,work.tables.map(t=>({...t.approach,label:'Mesa de artesanato'})));
    if(k==='donkey'||k==='chicken'){
      const a=nearestPoint(player.pos,animals.markers().filter(a=>a.kind===k))??animalYards(P.start).find(a=>a.preferred===k);
      if(a)return {x:a.x,z:a.z,label:k==='donkey'?'Jumento':'Galinha'};
    }
    return compass.locate(k,player.pos);
  };
  const journal=setupJournal({prefs,tasks,home:household,recover,touch:input.touch,quality,fx:fxLevel,backend,desktop:!!desktop,neural,
    fullScreen:nativeHost?()=>nativeHost.postMessage('ui:fullscreen'):null,
    regional:!!highlands,regionalDefault,expedition,aboard:()=>ride.active,visitSaved:()=>visitLocal&&journey.local&&household.local,
    travel:mode=>{
      if(!expedition())return false;
      if(mode==='start'){
        if(!journey.start())return false;
        pinTask();
      }else{
        const task=activeTrip();
        if(!task||!journey.pause())return false;
        if(matchesPin(task.pin,compass.waypointAt()))compass.pin(null);
        previousStop=null;
        household.say('Rota em pausa. Retome em Jornada quando quiser.');
      }
      persist(false);return true;
    },
    variableResolution:!!nativeHost&&!!desktop&&(desktop.endpoint==='native'||location.hash==='#nr=auto.shared'),
    village:()=>({total:residents.crowd?.people.length??0,travellers:residents.crowd?.caravans?.travelling??0,near:residents.crowd?.near.length??0,
      limit:residents.crowd?.limit??0,range:residents.crowd?.range??0,houses:town.homes.length,
      pieces:work.pieces,tables:work.tables.length}),
    playing:()=>!hudEl.hidden,free:()=>visiting||roam.phase==='free',discoveries:()=>[foundPlaces.size,regionList.length],
    paused:on=>setPanelPaused('journal',on),screen:()=>canvas.width+' × '+canvas.height,
    save:()=>persist(false),photo:photo.open,apply:applyOptions,canOpen:()=>!panelPauses.size&&!overlayIsOpen(),
    guide:()=>document.querySelector('.journey-body')?.textContent||'Consulte o mapa para decidir seu próximo passo.',
    route:k=>{
      const p=routeTarget(k);
      if(p){compass.pin(p);map.openLocal(p);}else map.openLocal();
    },
  });
  const wheel=quickWheel(()=>!hudEl.hidden&&!panelPauses.size&&!overlayIsOpen(),open=>setPanelPaused('journal',open),k=>{
    if(k==='bag'||k==='settings')journal.open(k);
    else if(k==='photo')photo.open();
    else if(k==='map')map.openLocal();
    else if(k==='bible')bible.open();
    else {
      const p=routeTarget(k);
      if(p)compass.pin(p);
    }
  });
  const gamepad=setupGamepad({input,map,photo,cam,wheel,neural,signal:startup.signal,playing:()=>!hudEl.hidden,
    paused:()=>panelPauses.size>0||overlayIsOpen()});
  const feedback=(id:string,service?:string,coins=0)=>{tasks.action(id,service,coins);sfx.action(id,service,coins);gamepad.feedback();};
  let t = 0,waterAngle=0,vesselZoom=0;
  type LakeReply={line:string;speaker:string;until:number};
  let crewReply:LakeReply|null=null,basketReply:LakeReply|null=null;
  const skipping=createShoreSkipping(scene,actor.root,terrain,{
    clear:(x,z)=>!bodyBlocked(x,z)&&!town.physics.blocked(x,z,.32)&&deck(x,z)===null&&!ride.quayBlocked(x,z)&&
      !residents.crowd?.occupied(x,z,.68)&&!explorer.shore.blocked(x,z,player.pos)&&
      !faunaAgents.some(a=>a.kind!=='fish'&&Math.hypot(a.x-x,a.z-z)<a.radius+.67),
    skip:(x,z,strength,heading)=>{if(wake.skip(x,z,strength,heading))sfx.skip(strength);},
    wave:(x,z)=>lakeY(x,z,t),say:note=>household.say(note),
  });
  startup.signal.addEventListener('abort',skipping.dispose,{once:true});
  // Defer both the bindings and WASM until the first live frame, outside
  // the loading screen, intro, Bible and the route to the Temple.
  function startPhysics(){
    physicsState='loading';
    void import('./physics/world.ts').then(async m=>{
      const world=await m.GalileePhysics.create(startupProfile.mobile);
      if(startup.signal.aborted){world.dispose();return;}
      try{
        m.register(world.props,town,markets,harbor,contents);
        world.terrain(town.physics,harbor.piers);
        world.fabric.attach(scene);
        const clearStones=m.placeStones(world.props,scene,town.physics,harbor.piers);
        startup.signal.addEventListener('abort',clearStones,{once:true});
        world.hulls.source={
          time:()=>t,wave:lakeY,ports:()=>ride.piers,
          moved:id=>id===SKIFF?ride.pose:ride.moved(id),
          story:()=>landed()?undefined:ride.moved(VISIT_BOAT)??{
            ...boatPos,y:Math.sin(t*1.1)*.05,yaw:storyHull.yaw,roll:0,pitch:Math.sin(t*.9)*.015},
        };
        world.populate=people=>{
          people.begin(player.pos);
          const first=actualNpc();
          if(first)people.add('simao',first.pos,town.physics.ground(first.pos.x,first.pos.z),NPC_MOTION.radius);
          for(const {id,pos,radius} of companions.bodies())people.add(id,pos,town.physics.ground(pos.x,pos.z),radius);
          for(const r of residents.crowd?.near??[])if((r.x-player.pos.x)**2+(r.z-player.pos.z)**2<256)
            people.add('street:'+r.id,r,r.y,.335,r.height);
          for(const a of faunaScene?.visibleApprovedAgents()??[])people.animal(a);
          harbor.crew.eachFoot((id,p)=>people.add('boat:'+id,p,p.y));
          people.end();
        };
        world.water.lake={
          wave:(x,z)=>lakeY(x,z,t),bed:(x,z)=>town.physics.ground(x,z),
          splash:(x,z,power,heading)=>{if(wake.skip(x,z,power,heading))sfx.skip(power);},
        };
        world.hands.space!.support=(x,z,ceiling)=>Math.max(deck(x,z)??-Infinity,
          town.physics.supportAt(x,z,ceiling,false));
        world.hands.onRelease=toss=>{
          if(toss)sfx.action('work:toss');
          gamepad.feedback();
        };
        world.foot.onContact=({prop,speed,mass})=>{
          if(mass>=10)motion.catchStep('load',speed);
          if(speed>1.2){
            sfx.action('work:land',prop.kind==='jar'||prop.kind==='amphora'?'jar':prop.kind==='basket'?'basket':'yarn');
            if(speed>3.6)gamepad.feedback();
          }
        };
      }
      catch(error){world.dispose();throw error;}
      physical=world;physicsState='ready';
      startup.signal.addEventListener('abort',()=>world.dispose(),{once:true});
    }).catch(error=>{
      physicsState='failed';
      console.warn('Física de objetos indisponível',error);
    });
  }
  window.addEventListener('blur',()=>physical?.hands.cancelPress(),{signal:startup.signal});
  document.addEventListener('visibilitychange',()=>physical?.hands.cancelPress(),{signal:startup.signal});
  let frozen = false;                                    // ?debug only (__gta.freeze): the story's clock held; camera and controls run

  // the bench flies its shots without the start card, so it is never held here
  const waitingToStart=()=>state.phase==='intro' && !bench;
  const frame = () => {
    syncAudio();
    if(startup.signal.aborted)return;
    if(!bench)gamepad.poll(performance.now());
    if(document.hidden || waitingToStart()){last=performance.now();return;}
    // Keep player control and collision ticks independent from the neural display latency.
    if(desktop)syncTransport();
    const skipDisplay=!!neural?.busy&&!bench;
    const now = performance.now();
    // Nothing will be drawn: let the next tick cover this time too, so the
    // simulation never costs more than the images it feeds.
    if(skipDisplay&&now-last<34)return;
    const real = (now - last) / 1000; last = now;
    const paused = panelPauses.size>0||overlayIsOpen();
    // A menu is static DOM. Keep the last frame on screen and let the GPU rest.
    if(paused)physical?.hands.cancelPress();
    if(paused&&!photo.active&&!bench)return;
    const dt = paused ? 0 : Math.min(DT_MAX, real); t += dt;  // modal panels pause mission time as well as controls
    const shot = bench ? bench.shot ?? bench.shots[benchHold] ?? null : null;
    if (shot) {
      // stand him 4.5 m ahead of the shot's eye, facing its way, so shadows and vegetation detail follow as in play
      const dx = shot.target[0] - shot.eye[0], dz = shot.target[2] - shot.eye[2], l = Math.hypot(dx, dz) || 1;
      player.pos.x = shot.eye[0] + (dx / l) * 4.5; player.pos.z = shot.eye[2] + (dz / l) * 4.5;
      player.heading = Math.atan2(dx, -dz);
    }
    // A pending texture read or a rejected network frame is not a
    // presentation. Only the accepted neural output becomes visible.
    const showingNR=!!neural?.verified;
    if(showingNR!==measuredNR){
      measuredNR=showingNR;fpsFrames=fpsT=0;lastPresent=neural?.presented??0;
      fpsEl.textContent='';
    }
    if(neural&&showingNR){
      fpsFrames+=neural.presented-lastPresent;
      lastPresent=neural.presented;
    }else if(!skipDisplay)fpsFrames++;
    fpsT += real;                           // the FPS counter uses real time
    if (fpsT >= 1) { fpsLog.push(fpsFrames / fpsT); if (fpsLog.length > 120) fpsLog.shift(); fpsEl.textContent = `${showingNR?'NR · teste':backend}\n${(fpsFrames / fpsT).toFixed(0)} fps`; fpsFrames = 0; fpsT = 0; }

    input.poll(gamepad.axes(dt));
    const look = input.takeLook();
    const roaming = roam.phase !== "off";
    const playing = !paused && (state.phase === "play" || state.phase === "line" || roaming);
    if (!paused && (playing || ended)) {
      cam.yaw += look.dx * 0.0042 * prefs.sensitivity/100;
      cam.pitch = Math.max(-0.25, Math.min(0.85, cam.pitch + look.dy * 0.003 * prefs.sensitivity/100));
    }
    if (look.dx || look.dy) cam.idle = 0; else cam.idle += dt;

    if(household.saveId!==save.id)binding();
    if(playing&&!frozen&&!shot){
      household.tick(dt,player.pos);tasks.tick();commerce.tick(dt);
    }
    const viewpoint=shot?{x:shot.eye[0],z:shot.eye[2]}:player.pos;
    town.sync(viewpoint);roofs.update(viewpoint,t);ladderArt.update(viewpoint);
    highlands?.update(viewpoint);
    grove?.update(viewpoint,t);
    const trip=activeTrip();
    if(trip&&!matchesPin(trip.pin,previousStop)){
      // A normal purchase can change which stall is needed. Never replace
      // an unrelated pin, in particular a chosen destination on the lake.
      if(matchesPin(previousStop,compass.waypointAt()))compass.pin(trip.pin);
      previousStop=trip.pin;
    }
    if(highlands&&portMark!==compass.waypointAt()){
      portMark=compass.waypointAt();ride.setDestination(map.isWaterPin(portMark)?null:portMark);
    }
    const live=playing&&!frozen&&!shot&&(!ended||roaming);
    const activeDt=live?dt:0;
    const freeHands=live&&!activeTalk&&state.phase!=='line'&&roam.phase!=='line'&&teaching.phase!=='line'&&teachingAnnounceLeft<=0;
    const canRest=freeHands&&!mountTrip.active&&!ride.active&&!cruise.active&&!loadedHands()&&animals.walkSpeed===null&&
      !animals.gesture&&!harbor.gesture&&!skipping.busy;
    if(resting.active&&!canRest&&!paused&&!frozen)resting.reset();
    const jumpRequest=input.takeJump();
    const jump=!!jumpRequest&&freeHands&&!motion.climbing&&!ascent.active;
    if(anil.visit.active&&live&&(!submersion.active||submersion.rising||!canRest||jump||Math.hypot(input.move.x,input.move.y)>.08||
      Math.abs(look.dx)+Math.abs(look.dy)>.02))anil.visit.cancel();
    const divingBefore=submersion.active;
    if(submersion.active&&anil.visit.active&&submersion.manual)submersion.resumeBed();
    depthBar.update(submersion,live&&!anil.visit.active&&!photo.active,activeDt,
      divingBefore?gamepad.depth():null);
    explorer.prepare(player,t,cam.yaw,activeDt,freeHands&&!mountTrip.active&&!ride.active&&!streetAbove());
    const localStreet=visiting&&canRest&&!ascent.active&&!roofRun.active&&!resting.active&&!motion.wet&&
      !streetAbove()&&!motion.climbing&&deck(player.pos.x,player.pos.z)===null;
    if(activeDt>0){
      streetTalk.tick(activeDt,cam.yaw,!visiting||!freeHands||ride.active||mountTrip.active||motion.wet||streetAbove());
      const manual=jump||Math.hypot(input.move.x,input.move.y)>.08;
      if(look.dx||look.dy)bond.dismiss();
      drawing.prepare(activeDt,localStreet&&motion.standing,manual,jump);
      bond.prepare(activeDt,localStreet&&motion.standing&&!wellVisit.active&&!drawing.busy,manual);
      wellVisit.prepare(activeDt,localStreet&&!bond.active,manual);
    }
    if(roofRun.active&&live&&(jump||Math.hypot(input.move.x,input.move.y)>.08||!canRest))
      roofRun.cancel();
    if(cruise.active){
      const manual=jump||Math.hypot(input.move.x,input.move.y)>.08;
      const block=walkBlock();
      if(compass.waypointAt()!==walkingTo||block||manual){
        cruise.cancel();
        if(manual&&!block)
          household.say('Caminhada manual. O destino continua no mapa.',1.8);
      }
    }
    if(doorSettle>0){
      if(cruise.status!=='arrived'||!live||!prefs.autoCamera||REDUCED_MOTION||
        look.dx||look.dy||jump||Math.hypot(input.move.x,input.move.y)>.08)doorSettle=0;
      else{
        cam.yaw=homeView(cam.yaw,cam.yaw,doorOrbit,0,Math.min(dt,doorSettle));
        doorSettle=Math.max(0,doorSettle-dt);
      }
    }
    // walk relative to the camera
    let mv = 0;
    const previousX = player.pos.x, previousZ = player.pos.z;
    const overSide=ride.active&&Math.abs(input.move.x)>.38?Math.sign(input.move.x):0;
    const side=jumpRequest?.side??overSide;
    // dropAnchor rechecks the deck, traffic and water at the moment of
    // release. Never redirect a blocked HUD dive to the opposite rail.
    const diving=jump&&ride.active&&!motion.airborne&&side!==0&&explorer.dive(player,side);
    const blockedDive=jump&&!!jumpRequest?.side&&!diving;
    if(blockedDive&&ride.active&&!motion.airborne)household.say('Passagem bloqueada. Escolha um lado livre.',2);
    if(mountTrip.active){
      if(live){
        const side=Math.cos(cam.yaw),front=Math.sin(cam.yaw);
        mountTrip.advance(dt,player,{
          x:front*input.move.y+side*input.move.x,z:-side*input.move.y+front*input.move.x,
          run:input.run,brake:jump,allowReverse:input.move.y<-.12,
        });
        explorer.carry(player.pos,mountTrip.y);
        if(jump&&mountTrip.seated)gamepad.feedback();
        // Steering is relative to the camera. Rotating it towards the mount
        // here would continuously bend a held diagonal and defeat backing up.
        if(!mountTrip.active){markStop();persist(false);}
      }
    }else if(ride.active){
      if(live){
        ride.tick(player,cam,input,prefs.autoCamera,dt,t);
        if(ride.active&&!ride.crossing)explorer.aboard(player,dt,jump&&!blockedDive&&ride.canHop&&!motion.airborne);
        else explorer.carry(player.pos,footSurface(player.pos.x,player.pos.z));
        if(!ride.active&&visiting)persist(false);
      }
    }else if(shot){
      explorer.carry(player.pos,footSurface(player.pos.x,player.pos.z));
    }else if(ascent.active){
      const pose=ascent.update(activeDt)!;
      player.pos.x=pose.x;player.pos.z=pose.z;player.heading=pose.heading;
      explorer.carry(player.pos,pose.y);
      if(prefs.autoCamera&&!REDUCED_MOTION&&!photo.active)followLadder(cam,pose,activeDt);
    }else if(drawing.active){
      if(live)explorer.manual(player,activeDt,drawing.advance(player,motion.y,activeDt));
    }else if(bond.active){
      if(live)explorer.manual(player,activeDt,bond.advance(player,activeDt));
    }else if(anil.visit.steering&&submersion.active){
      anil.visit.swim(player,activeDt,(time,drive)=>explorer.manual(player,time,drive));
    }else if(roofRun.active){
      roofRun.update(player.pos,motion,activeDt,(h,d)=>explorer.manual(player,h,d));
      if(prefs.autoCamera&&!REDUCED_MOTION&&!photo.active&&cam.idle>.42&&activeDt>0){
        const angle=player.heading-cam.yaw,k=1-Math.exp(-activeDt*3.8);
        cam.yaw+=THREE.MathUtils.clamp(k*Math.atan2(Math.sin(angle),Math.cos(angle)),-2.45*activeDt,2.45*activeDt);
        cam.pitch+=(.34-cam.pitch)*k;
      }
    }else if (playing && (!ended || roaming)) {
      const fx = Math.sin(cam.yaw), fz = -Math.cos(cam.yaw);
      const dx = fx * input.move.y + Math.cos(cam.yaw) * input.move.x, dz = fz * input.move.y + Math.sin(cam.yaw) * input.move.x;
      const l = Math.hypot(dx, dz);
      if(cruise.active&&!frozen&&!shot){
        const before=cruise.remaining;
        const next=cruise.step(player.pos,dt,5.2,(p,x,z)=>town.physics.move(p,x,z,(u,v)=>
          outsideWalkable(u,v)||visiting&&yardSpace.blocks(u,v,p,town.physics.heightAt(p.x,p.z))),residents.crowd?.near,
          visiting&&faunaScene?yardAlongRoute:undefined);
        const vx=next.x-player.pos.x,vz=next.z-player.pos.z;
        if(Math.hypot(vx,vz)>.0001){
          const turn=Math.atan2(vx,-vz);
          const align=(a:number,k:number)=>a+Math.atan2(Math.sin(turn-a),Math.cos(turn-a))*Math.min(1,k*dt);
          player.heading=approachDoor(player.heading,align(player.heading,12),doorHeading,before,cruise.remaining);
          if(prefs.autoCamera&&cam.idle>.85){
            const walkYaw=align(cam.yaw,3);
            cam.yaw=REDUCED_MOTION?walkYaw:homeView(cam.yaw,walkYaw,doorOrbit,cruise.remaining,dt);
            if(cruise.status==='arrived'&&doorOrbit!==null&&!REDUCED_MOTION)doorSettle=.88;
          }
          Object.assign(player.pos,next);
        }
        if(cruise.status==='blocked')household.say('Passagem ocupada. Contorne o obstáculo ou atualize a rota no mapa.');
        else if(cruise.status==='arrived'){
          const nearby=mountDestination(walkingTo)?nearestPoint(player.pos,animals.markers().filter(a=>a.kind==='donkey')):null;
          if(walkingTo&&'label' in walkingTo&&walkingTo.label===NEIGHBOUR){
            const helper=faceNeighbour(residents.crowd,player.pos,footSurface(player.pos.x,player.pos.z),
              (a,b)=>town.physics.clearLine(a,b));
            if(helper){
              player.heading=Math.atan2(helper.x-player.pos.x,player.pos.z-helper.z);
              if(prefs.autoCamera)cam.yaw=player.heading;
              doorSettle=0;actionFocus='well:'+helper.id;
              household.say('Escolha Pedir o caminho do poço.',2.5);
            }else household.say('O morador seguiu pela rua. Procure outra pessoa com as mãos livres.',3.5);
          }else if(nearby&&Math.hypot(nearby.x-player.pos.x,nearby.z-player.pos.z)<4){
            player.heading=Math.atan2(nearby.x-player.pos.x,player.pos.z-nearby.z);
            if(prefs.autoCamera)cam.yaw=player.heading;
            doorSettle=0;
            // The walk is over. Its cancellation prompt would cover the
            // animal during a short trip from the market.
            household.say('',0);
          }else if(trip&&matchesPin(walkingTo,trip.pin)){
            const s=trip.station;
            player.heading=Math.atan2(s.x-player.pos.x,player.pos.z-s.z);
            if(prefs.autoCamera)cam.yaw=player.heading;
            household.say(trip.detail);
          }else household.say('Fim do percurso.');
          persist(false);
        }
        explorer.carry(player.pos,footSurface(player.pos.x,player.pos.z));
      }else if(wellVisit.assisted&&live){
        const guided=wellVisit.drive(activeDt);
        explorer.manual(player,activeDt,guided);
        const facing=wellVisit.facing;
        if(facing!==null&&prefs.autoCamera&&cam.idle>.65&&!REDUCED_MOTION&&!photo.active){
          const a=facing-cam.yaw,k=1-Math.exp(-3.18*activeDt);
          cam.yaw+=THREE.MathUtils.clamp(k*Math.atan2(Math.sin(a),Math.cos(a)),-1.95*activeDt,1.95*activeDt);
          cam.pitch+=(.285-cam.pitch)*k*.45;
        }
      }else if(!frozen||l>.08){
        const drive={x:dx,z:dz,run:input.run,jump:jump&&!diving&&!blockedDive,walkSpeed:animals.walkSpeed,loaded:loadedHands()};
        const lastHeading=player.heading;
        explorer.manual(player,dt,resting.guide(player,motion,drive,dt));
        bond.releaseTurn(player,lastHeading,activeDt);
        drawing.releaseTurn(player,lastHeading,activeDt);
        // Keep the manual look direction. Guided routes handle framing above.
      }
    }
    if(live){
      if(physicsState==='idle')startPhysics();
      if(physical){
        physical.advance(activeDt,player.pos);
      }
      drawing.afterMove(motion.y,player.pos);
    }
    input.setJumpMode(!freeHands||motion.climbing||ascent.active?'hidden':
      mountTrip.active?mountTrip.seated?'brake':'hidden':ride.active?
      !ride.canHop?'hidden':overSide&&ride.clearSide(overSide)&&!motion.airborne?'dive':'jump':motion.edgeStone!==null?'vault':motion.button,overSide);
    if(live&&(motion.leap||motion.kick||motion.grabbed))gamepad.feedback();
    if(live&&motion.tripped){
      sfx.action('stride:catch');
      gamepad.feedback();
    }
    if(((motion.inMotion||ride.active)&&household.notice.startsWith('Corra até a ponta'))||
      (!ride.walking&&(household.notice===DECK_HINT.walking||household.notice===DECK_HINT.returning))||
      (motion.climbing&&/pela beirada|pela lateral/.test(household.notice)))household.say('',0);
    if(live&&motion.swimming&&swimPath.active&&prefs.autoCamera&&!REDUCED_MOTION&&cam.idle>.65){
      const a=player.heading-cam.yaw;
      cam.yaw+=Math.atan2(Math.sin(a),Math.cos(a))*(1-Math.exp(-2.58*dt));
    }
    // Colliding with a wall must stop the walk cycle instead of walking in place.
    mv = dt>0&&(!ride.active||ride.crossing) ? Math.hypot(player.pos.x-previousX,player.pos.z-previousZ)/dt : 0;
    if(mountTrip.mount>0||ascent.active&&!ascent.approaching)mv=0;
    if(ride.access?.active)mv=live?ride.access.speed:0;
    if(ride.walking)mv=live?ride.walkSpeed:0;
    player.speed = mv;
    if(bond.waiting&&mv<.08&&localStreet&&motion.standing)
      bond.look(player,activeDt);
    if (playing && state.phase === 'line' && mv < .06) {
      const target = state.mission === 2 ? (landed()?.center??boatPos) : goals[state.mission].at;
      const dx=target.x-player.pos.x,dz=target.z-player.pos.z;
      if(Math.hypot(dx,dz)>.1){const delta=Math.atan2(dx,-dz)-player.heading;player.heading+=Math.atan2(Math.sin(delta),Math.cos(delta))*Math.min(1,dt*7);}
    }
    if(skipping.heading!==null&&mv<.16&&!motion.inMotion){
      const d=skipping.heading-player.heading;
      player.heading+=Math.atan2(Math.sin(d),Math.cos(d))*(1-Math.exp(-14*activeDt));
    }
    if(divingBefore&&(!submersion.active||submersion.rising))depthBar.hide();
    if(divingBefore&&!submersion.active&&motion.swimming){
      // Do not restart a dive with the press that brought us to the surface.
      actionFocus=swimPath.available?'shore:return':null;
      contextAction.clear();
    }
    const gy=motion.y,overhead=streetAbove();
    // Keep the origin on the HUD during a jump. Only grounded feet on the
    // destination can transfer the address or enable an action there.
    const terrace=overhead&&!ascent.active?(motion.airborne?lastRoof:
      motion.standing?roofHome(ladders,town.physics,player.pos,gy):undefined):undefined;
    lastRoof=terrace;
    if(live&&!mountTrip.active&&!overhead&&motion.standing&&!motion.wet&&!ride.active&&
      Math.abs(gy-footSurface(player.pos.x,player.pos.z))<.15)markStop();
    wellPose.restore();patPose.restore();rider.restore();
    hero.root.position.set(player.pos.x,gy,player.pos.z);
    hero.root.rotation.y = -player.heading;
    skipping.restore();
    politePose.restore();
    traversalPose.restore();
    domesticPose.restore();
    // Play the actual number of strides while traversing in fast-forward.
    const strideRate=cruise.active?Math.max(1,mv/5.2):1;
    shoes.prepare(player);
    actor.update(motion.climbing||ascent.active&&!ascent.approaching?0:mv/strideRate*(1-motion.swim)*(1-motion.air),dt*strideRate,
      animals.gesture||state.phase==='line'&&state.line?.ref==='Marcos 1:17'||
      roam.phase==='free'&&teaching.phase==='line'&&teaching.index===0,loadedHands());

    if(simao&&simNav){
      const allowed=audioAllowed()&&!frozen&&!shot;
      companions.advanceSimao(simNav,dt,state.followers.includes('simao'),!allowed||state.phase==='line'||roam.phase==='line'||teaching.phase==='line'||!!activeTalk);
      if(allowed&&(state.phase==='line'&&state.mission===1||activeTalk)){const desired=Math.atan2(player.pos.x-simNav.pos.x,-(player.pos.z-simNav.pos.z)),delta=desired-simNav.heading;simNav.heading+=Math.atan2(Math.sin(delta),Math.cos(delta))*Math.min(1,dt*4);}
      simao.place(simNav.pos,terrain.heightAt(simNav.pos.x,simNav.pos.z),simNav.heading);
      const visible=Math.hypot(player.pos.x-simNav.pos.x,player.pos.z-simNav.pos.z)<=100;
      simao.update(dt,simNav.speed,visible,!allowed);
    }

    companions.update(dt,!audioAllowed()||frozen||!!shot,roam.phase==='line'||teaching.phase==='line'||!!activeTalk);

    // Exactly one read and one destination. Revalidate the painted label after
    // movement: a disappearing actor never redirects E to its neighbour.
    if(worldRecord.saveId!==save.id){
      worldRecord=worldStore.load(save.id,'cafarnaum-r15',Date.now());teaching=restoreTeaching(savedStage(worldRecord,TEACHING_ID));
      basketReply=crewReply=null;anil.clear();awaitCedro=null;harbor.carrier.reset();waterBuffer.reset();ride.loan?.reset();
    }
    if(life&&roam.phase==='free'&&!paused&&!frozen&&!shot)applyTeaching(beginTeaching(teaching));
    const actionPressed=input.takeAction(),changeFocus=input.takeFocus();
    const handButton=input.actionHeld||gamepad.holding();
    if(live&&freeHands)physical?.hands.button(player,gy,activeDt,handButton);
    else physical?.hands.cancelPress();
    const actionAllowed=live&&!motion.airborne&&!motion.climbing&&state.phase!=='line'&&roam.phase!=='line'&&teaching.phase!=='line'&&teachingAnnounceLeft<=0;
    if(crewReply&&(crewReply.until<=t||ride.active||!motion.wet))crewReply=null;
    if(basketReply&&(basketReply.until<=t||!visiting))basketReply=null;
    anil.expire(t,visiting);
    // The portrait library can finish streaming after the stone is
    // discovered. Only replace the mark that was selected at the time.
    if(awaitCedro){
      if(anilStage()!=='returned'||compass.waypointAt()!==awaitCedro.pin||trip||commerce.destination||cruise.active)awaitCedro=null;
      else{
        const mark=anilGoal();
        if(mark){compass.pin(mark);awaitCedro=null;}
      }
    }
    const recordAnil=(result:NonNullable<ReturnType<typeof anil.progress>>)=>{
      const before=worldRecord;
      worldRecord=saveAnchor(worldRecord,result.next,Date.now());
      if(before!==worldRecord){
        const old=compass.waypointAt(),busy=!!trip||!!commerce.destination||cruise.active;
        const mark=anilGoal();
        awaitCedro=result.next==='returned'&&!mark&&!busy&&(!old||anilPin(old))?{pin:old}:null;
        const pin=afterAnchor(old,busy,result.next,mark);
        if(pin!==old)compass.pin(pin);
        if(!worldStore.write(worldRecord))household.say('A descoberta vale só nesta visita.',3.5);
        if(result.next==='marked')sfx.done();
      }
      anil.speak(result,t);actionFocus=null;gamepad.feedback();
    };
    const discovery=anil.progress(anilStage(),player,gy,submersion,activeDt);
    if(discovery)recordAnil(discovery);
    if(fishingStage()==='accepted')harbor.carrier.prepare(t,activeDt,player.pos);
    const basketContext=():BasketContext|null=>{
      if(!actionAllowed||!mayBoard()||activeTalk||swimPath.active||cruise.active||crewReply||basketReply||anil.reply||
        (ride.active?!ride.manual:!motion.wet))return null;
      const stage=fishingStage();
      if(stage==='completed')return null;
      const pos=ride.active?ride.seat:player.pos;
      const helm=ride.helm;
      return {pos,aboard:ride.active,basket:stage==='accepted'?harbor.basket.point:null,
        deck:stage==='accepted'&&helm!==null?{...ride.helmPose,scale:vesselScale(helm)}:undefined,
        owner:stage==='accepted'?null:harbor.crew.target(pos,t,BASKET_OWNER)};
    };
    let basketOffer:ReturnType<typeof basketTarget>=null;
    let loanOffer:Target|null=null;
    const loanContext=(owner:Target|null):LoanContext|null=>{
      if(!owner||!actionAllowed||!mayBoard()||!motion.wet||ride.active||basketOffer||crewReply||basketReply||
        swimPath.active||cruise.active||activeTalk)return null;
      return {pos:player.pos,basket:fishingStage(),owner};
    };
    const addBasketOffer=()=>{
      if(!basketOffer)return;
      if(basketOffer.id==='basket:help')nearActions.push(basketOffer);
      else nearActions.unshift(basketOffer);
    };
    let anilOffer:ReturnType<typeof anil.offer>=null;
    const cedroContext=()=>{
      if(!visiting||!actionAllowed||!mayBoard()||activeTalk||swimPath.active||cruise.active||crewReply||basketReply||
        anil.reply||basketOffer||submersion.active||(ride.active?!ride.manual||ride.helm!==CEDRO:!motion.wet))return null;
      const pos=ride.active?ride.seat:player.pos;
      return {pos,owner:harbor.crew.target(pos,t,CEDRO)};
    };
    const addCedro=()=>{
      anilOffer=anil.offer(anilStage(),cedroContext());
      if(anilOffer?.step==='tell')nearActions.unshift(anilOffer);
      else if(anilOffer)nearActions.splice(nearActions[0]?.id==='crew:'+CEDRO?1:nearActions.length,0,anilOffer);
    };
    const canDive=visiting&&canRest&&motion.swimming&&!submersion.active&&!swimPath.active&&
      motion.depth>=3.1&&motion.button==='swim'&&!crewReply&&!basketReply&&!anil.reply&&
      fishingStage()!=='returned'&&submersion.ready(player.pos);
    const currentAction=():Receiver=>{
      if(submersion.active){
        nearActions=[];hasMissionAction=false;activeTalk=null;
        if(actionAllowed&&!submersion.rising){
          nearActions.push({id:'shore:rise',kind:'act',label:'Voltar à superfície',anchor:{...player.pos},height:gy,available:true});
          anilOffer=visiting?anil.offer(anilStage(),anil.onBed(player.pos,gy,submersion)):null;
          if(anilOffer)nearActions.push(anilOffer);
        }
        if(actionFocus&&!nearActions.some(o=>o.id===actionFocus))actionFocus=null;
        return receiver({ongoing:null,candidates:nearActions,chosen:actionFocus,mission:null});
      }
      if(drawing.active||drawing.touch){
        nearActions=actionAllowed?drawing.controls(player.pos,gy):[];
        if(actionFocus&&!nearActions.some(t=>t.id===actionFocus))actionFocus=null;
        hasMissionAction=false;activeTalk=null;
        return receiver({ongoing:null,candidates:nearActions,chosen:actionFocus,mission:null});
      }
      if(bond.active||bond.touch){
        nearActions=actionAllowed&&bond.active?bond.options([],player.pos,gy,true):[];
        hasMissionAction=false;activeTalk=null;actionFocus=null;
        return receiver({ongoing:null,candidates:nearActions,chosen:null,mission:null});
      }
      if(mountTrip.active){
        nearActions=actionAllowed?mountTrip.controls(player.pos,gy):[];
        hasMissionAction=false;activeTalk=null;actionFocus=null;
        return receiver({ongoing:null,candidates:nearActions,chosen:null,mission:null});
      }
      if(ascent.active||overhead||roofRun.active){
        nearActions=[];hasMissionAction=false;activeTalk=null;
        if(roofRun.active&&freeHands){
          nearActions.push({id:'roof:stop',label:motion.airborne?'Assumir controle':'Parar corrida',kind:'act',
            height:gy,anchor:{...player.pos},available:true});
        }else if(actionAllowed&&ascent.active)
          nearActions.push(reverseAction(player.pos,gy,ascent.up,ascent.approaching));
        else if(actionAllowed&&motion.standing&&canRest&&terrace){
          const back=ascent.near({...player.pos,y:gy},terrace.id);
          if(back)nearActions.push(stairAction(back));
          const across=roofRun.available(player.pos,motion);
          if(across)nearActions.push({id:'roof:run:'+across.id,kind:'act',label:'Cruzar o vão',
            height:gy,anchor:{...player.pos},available:true});
        }
        if(actionFocus&&!nearActions.some(target=>target.id===actionFocus))actionFocus=null;
        return receiver({ongoing:null,candidates:nearActions,chosen:actionFocus,mission:null});
      }
      basketOffer=basketTarget(fishingStage(),basketContext());
      const hello=actionAllowed&&motion.wet&&!ride.active&&!swimPath.active&&!crewReply&&!basketReply&&!anil.reply?harbor.crew.target(player.pos,t):null;
      loanOffer=hello?ride.loan?.target(loanContext(hello))??null:null;
      if(motion.swimming){
        nearActions=hello?[hello]:[];hasMissionAction=false;activeTalk=null;
        if(loanOffer)nearActions.push(loanOffer);
        addBasketOffer();addCedro();
        // Crossing the 3.1 m depth contour shouldn't turn "Voltar ao barco"
        // into a dive just before E. An explicit Q/touch choice still wins.
        const back=actionAllowed&&swimPath.available;
        if(actionAllowed&&canDive&&!hello&&!basketOffer&&!loanOffer&&!anilOffer)
          nearActions.push({id:'shore:dive',kind:'act',label:'Mergulhar',anchor:{...player.pos},height:gy,available:true});
        if(back) {
          const last=nearActions.at(-1);
          const index=swimPath.prioritizeReturn && last?.id==='shore:dive' ? nearActions.length-1 : nearActions.length;
          nearActions.splice(index,0,{id:'shore:return',kind:'act',label:swimPath.label,anchor:{...player.pos},height:gy,available:true});
        }
        if(actionFocus&&!nearActions.some(o=>o.id===actionFocus))actionFocus=null;
        return receiver({ongoing:null,candidates:nearActions,chosen:actionFocus,mission:null});
      }
      if(physical?.hands.carrying){
        nearActions=actionAllowed?physical.hands.targets(player,gy):[];
        if(actionFocus&&!nearActions.some(target=>target.id===actionFocus))actionFocus=null;
        hasMissionAction=false;
        return receiver({ongoing:null,candidates:nearActions,chosen:actionFocus,mission:null});
      }
      const nav=actualNpc();
      const targets:Target[]=nav&&simao?.root.visible?[{id:'talk:simao',kind:'talk',label:'Conversar com Simão',
        anchor:{...nav.pos},height:terrain.heightAt(nav.pos.x,nav.pos.z),available:true}]:[];
      if(actionAllowed)targets.push(...household.targets(player.pos),...commerce.targets(player.pos),...work.targets(player),...harbor.targets(player.pos),...animals.targets(player.pos),
        ...residents.crowd?.targets(player.pos,household.trade.figs>0)??[]);
      if(visiting&&actionAllowed){
        if(freeHands&&!ride.active&&!cruise.active&&!resting.active&&motion.standing&&!motion.wet&&
          !loadedHands()&&!harbor.gesture&&!skipping.busy&&deck(player.pos.x,player.pos.z)===null)
          targets.push(...mountTrip.offers(player.pos,gy));
        if(!ride.active&&!activeTalk&&!cruise.active&&motion.standing&&!motion.wet&&deck(player.pos.x,player.pos.z)===null&&
          !loadedHands()&&!commerce.destination&&fishingStage()!=='returned'&&!crewReply&&!basketReply&&
          !harbor.gesture&&!animals.gesture&&animals.walkSpeed===null){
          const pass=residents.crowd?.passageTarget({pos:player.pos,heading:player.heading,height:gy});
          if(pass)targets.push(pass);
        }
        if(ride.active)targets.length=0;
        else if(trip)targets.push(...journey.targets(player.pos));
        targets.push(...ride.targets(player.pos));
      }
      if(physical&&actionAllowed&&canRest&&motion.standing&&!resting.active&&!bond.active&&!drawing.busy&&
        !ascent.active&&!roofRun.active&&!motion.swimming)targets.push(...physical.hands.targets(player,gy));
      nearActions=actionAllowed?candidates(targets,{pos:player.pos,heading:player.heading,height:gy},{
        clearLine:(a,b)=>town.physics.clearLine(a,b),deepWater:p=>!ride.active&&(deck(p.x,p.z)??terrain.heightAt(p.x,p.z))<-.52,
      }):[];
      offerRideFirst(nearActions);
      nearActions=preferResponder(nearActions,explorer.responder);
      if(hello)nearActions.push(hello);
      if(loanOffer)nearActions.push(loanOffer);
      addBasketOffer();addCedro();
      if(actionAllowed&&!ride.active&&motion.wet&&motion.standing&&motion.depth<=.82&&household.bag.water<LIMIT){
        nearActions.push({id:'shore:fill',kind:'act',label:'Encher cantil',anchor:{...player.pos},height:gy,available:true});
      }
      if(actionAllowed&&!ride.active&&!activeTalk&&motion.standing&&mv<.16&&!cruise.active&&!loadedHands()&&
        !harbor.gesture&&!animals.gesture&&animals.walkSpeed===null&&skipping.canStart(player.pos,gy,cam.yaw))
        nearActions.push({id:'shore:skip',kind:'act',label:'Quicar pedrinha',anchor:{...player.pos},height:gy,available:true});
      if(actionAllowed&&canRest&&!resting.active&&motion.standing&&!motion.wet){
        const stair=ascent.near({...player.pos,y:gy});
        if(stair?.up)nearActions.unshift(stairAction(stair));
      }
      if(actionAllowed&&resting.active)resting.actions(nearActions,player.pos,gy);
      if(actionAllowed&&localStreet&&motion.standing){
        const available=!commerce.destination&&!basketReply&&!crewReply&&!anil.reply;
        nearActions=wellVisit.options(nearActions,gy,available&&!bond.calling);
        nearActions=bond.options(nearActions,player.pos,gy,!wellVisit.active&&(available||!!bond.calling));
      }
      if(activeTalk && !paused && !frozen && (!nav || !simao?.root.visible || state.phase==='line'||roam.phase==='line'||teaching.phase==='line'||Math.hypot(nav.pos.x-player.pos.x,nav.pos.z-player.pos.z)>3.2
        ||gy<0||Math.abs(gy-terrain.heightAt(nav.pos.x,nav.pos.z))>.5||npcGround.segmentBlocked!(player.pos,nav.pos,.04)))activeTalk=null;
      if(drawing.busy){
        const busyId='station:'+drawing.action?.station.id;
        nearActions=nearActions.filter(t=>t.id!==busyId);
      }
      if(actionFocus&&!nearActions.some(target=>target.id===actionFocus))actionFocus=null;
      const goal=goals[state.mission];
      const allowMission=actionAllowed&&!visiting;
      const lessonAction=allowMission?currentTeaching()?.action:null;
      // A remote walk can cross thousands of grid cells back to the court.
      // Test that sight line only when teaching is actually on offer.
      const teachingReach=lessonAction&&life&&gy>=0&&Math.abs(gy-terrain.heightAt(life.teaching.court.x,life.teaching.court.z))<1.5&&
        !npcGround.segmentBlocked!(player.pos,life.teaching.court,.3);
      const mission=!allowMission?null:state.phase==='play'&&goal?.kind==='call'&&Math.hypot(goal.at.x-player.pos.x,goal.at.z-player.pos.z)<=goal.radius
        ?{label:ep.missoes[state.mission].acao??'Chamar'}:teachingReach?{label:lessonAction}:null;
      hasMissionAction=!!mission;
      return actionAllowed&&state.phase!=='line'&&roam.phase!=='line'&&teaching.phase!=='line'?receiver({ongoing:activeTalk?{label:conversationLabel(activeTalk)}:null,candidates:nearActions,chosen:actionFocus,mission}):{to:'none'};
    };
    const chooseAction=()=>waterBuffer.filter(currentAction(),t,actionFocus);
    actionReceiver=chooseAction();
    if(changeFocus && nearActions.length && !activeTalk){
      const current=actionReceiver.to==='target'?actionReceiver.id:actionFocus;
      actionFocus=current===nearActions.at(-1)?.id?null:switchFocus(nearActions,current);
      actionReceiver=chooseAction();contextAction.clear();
    }
    const selected=contextAction.take(actionPressed,actionReceiver);
    if(selected.to!=='none'){
      explorer.endAside();bond.dismiss();
      if(resting.active&&(selected.to!=='target'||selected.id!==resting.leaveId))resting.reset();
    }
    if(selected.to==='target'&&selected.id===resting.leaveId){resting.leave();gamepad.feedback();}
    else if(selected.to==='target'&&selected.id==='talk:simao')activeTalk=beginConversation(state.followers.includes('simao'));
    else if(selected.to==='target'){
      const [kind,code]=selected.id.split(':');
      if(kind==='prop'&&physical){
        const used=physical.hands.use(selected.id,player,gy,handButton);
        if(used&&code==='take'){
          household.say('Toque para pousar. Segure e solte para arremessar.',3.8);
          sfx.action('work:take-prop');gamepad.feedback();
          cruise.cancel();swimPath.cancel();doorSettle=0;
        }
        actionFocus=null;contextAction.clear();
      }else if(kind==='rope'&&visiting){
        if(drawing.use(code))gamepad.feedback();
        actionFocus=null;contextAction.clear();
      }else if(kind==='bond'&&visiting){
        if(bond.use(selected.id,player.pos)){
          gamepad.feedback();cruise.cancel();swimPath.cancel();doorSettle=0;streetTalk.rewind();
          if(bond.active)household.say('',0);
        }
        actionFocus=null;contextAction.clear();
      }else if(kind==='well'&&visiting){
        if(wellVisit.use(code)){
          gamepad.feedback();swimPath.cancel();doorSettle=0;
          if(wellVisit.active&&compass.waypointAt()?.label===NEIGHBOUR)compass.pin(null);
        }
        actionFocus=null;contextAction.clear();
      }else if(kind==='mount'){
        if(mountTrip.use(selected.id,player,gy)){
          actionFocus=null;cruise.cancel();resting.reset();contextAction.clear();gamepad.feedback();
        }
      }else if(kind==='roof'){
        if(code==='stop'){
          roofRun.cancel();gamepad.feedback();
        }else if(code==='run'){
          if(canRest&&roofRun.begin(player.pos,motion,Number(selected.id.split(':')[2]))){
            cruise.cancel();resting.reset();gamepad.feedback();
          }
        }else if(code==='turn'){
          if(ascent.reverse())gamepad.feedback();
        }else if(canRest&&ascent.start({...player.pos,y:gy},player.heading,Number(selected.id.split(':')[2]))){
          cruise.cancel();resting.reset();explorer.carry(player.pos,gy);input.setJumpMode('hidden');
          gamepad.feedback();
        }
      }else if(kind==='anchor'){
        if(submersion.active){
          if(anil.focus(selected.id,anilStage(),anil.onBed(player.pos,gy,submersion))){
            actionFocus=null;contextAction.clear();waterBuffer.reset();
          }
        }else{
          const ctx=cedroContext();
          const result=ctx&&anil.answer(selected.id,anilStage(),ctx.pos,ctx.owner);
          if(ctx&&result&&harbor.crew.acknowledge(CEDRO,ctx.pos,t))recordAnil(result);
        }
      }else if(kind==='basket'){
        const ctx=basketContext(),result=useBasket(fishingStage(),selected.id,ctx);
        if(ctx&&result&&(code==='pick'||harbor.crew.acknowledge(BASKET_OWNER,ctx.pos,t))){
          const follow=map.isFishingPin(compass.waypointAt());
          worldRecord=recordStage(worldRecord,BASKET_ID,result.stage,Date.now());
          if(follow)compass.pin(fishingTask());
          if(!worldStore.write(worldRecord))household.say('O progresso da busca só vale nesta visita.',3.5);
          basketReply={line:result.line,speaker:result.speaker,until:t+result.seconds};
          if(code!=='help')sfx.action(selected.id);
          actionFocus=null;gamepad.feedback();
        }
      }else if(kind==='loan'){
        const ctx=loanContext(harbor.crew.target(player.pos,t));
        const reply=ride.handoff?.(selected.id,ctx,id=>harbor.crew.acknowledge(id,player.pos,t));
        if(reply){
          if(code.startsWith('return-'))swimPath.clear();
          crewReply={...reply,until:t+3.2};actionFocus=null;gamepad.feedback();
        }
      }else if(kind==='crew'){
        const message=harbor.crew.greet(Number(code),player.pos,t);
        if(message){
          if(Number(code)===CEDRO&&anilStage()==='marked')message.line='Sua boia ficou firme, amigo. Já vejo o anil daqui!';
          crewReply={...message,until:t+3.1};gamepad.feedback();
        }
      }else if(kind==='shore'){
        if(code==='return')swimPath.toggle();
        else if(code==='dive'&&canDive){
          if(submersion.start(player.pos)){actionFocus=null;waterBuffer.reset();}
        }else if(code==='rise'){anil.visit.cancel();submersion.rise();}
        else if(code.startsWith('off-')){
          if(!explorer.dive(player,Number(code.slice(4))))household.say('A lateral ficou ocupada. Vire para um trecho livre.');
        }
        else if(code==='skip')skipping.start(player.pos,gy,cam.yaw,cam.pitch);
        else if(code==='fill'){
          household.bag.water=LIMIT;household.persist();sfx.action(selected.id);
          household.say('Cantil cheio. Guarde a água para a caminhada.',2.6);
        }
        gamepad.feedback();
      }else if(kind==='passage'&&visiting){
        const reply=residents.crowd?.askPassage(Number(code),{pos:player.pos,heading:player.heading,height:gy});
        if(reply){explorer.beginAside(reply);actionFocus=null;gamepad.feedback();}
      }else if((kind==='resident'||kind==='gift')&&residents.crowd){
        const r=residents.crowd.greet(Number(code));
        if(r){
          // As the hero slows down, a second passer-by may become closer.
          // Keep the addressee until out of reach. Each gift needs a new switch.
          actionFocus='resident:'+r.id;
          if(kind==='gift'){
            if(commerce.offer(r,residents.crowd)){
              if(visiting)streetTalk.visit(r,true);
              feedback(selected.id);
            }
          }else{
            commerce.converse(r,residents.crowd);
            if(visiting)streetTalk.visit(r,false);
          }
          if(prefs.shake&&residents.hasPortrait(r.id))greetingCamera.start(r,false);
        }
      }else if(kind==='station'&&visiting&&town.market[Number(code)]?.kind==='well'){
        if(work.canTrade(Number(code))){
          if(!localStreet||!motion.standing||bond.calling)household.say('Pare junto à borda com as mãos livres.',2.6);
          else if(drawing.begin(player.pos,town.market[Number(code)])){
            gamepad.feedback();swimPath.cancel();doorSettle=0;
          }
        }
        actionFocus=null;contextAction.clear();
      }else if(kind==='station'||(kind==='journey'&&visiting&&!ride.active)){
        const coinsBefore=household.trade.coins;
        const ok=work.canTrade(Number(code))&&(kind==='journey'?journey.use(selected.id,player.pos):commerce.use(Number(code)));
        if(ok){
          const station=town.market[Number(code)];
          if(station?.kind==='well')wellVisit.filled(station.id);
          if(kind==='station'&&station?.kind==='seat'&&canRest)resting.begin(station,player,motion);
          feedback(selected.id,station?.kind,household.trade.coins-coinsBefore);
          if(kind==='journey'){pinTask();persist(false);}
        }
        const vendor=residents.crowd?.near.find(r=>r.station?.id===Number(code));
        if(vendor){
          vendor.attention=2.3;
          if(prefs.shake&&residents.hasPortrait(vendor.id))greetingCamera.start(vendor,true);
        }
      }else if(kind==='animal'){
        if(animals.use(selected.id,player.pos))feedback(selected.id);
      }else if(kind==='ride'&&visiting){
        if(!ride.active)persist(false);
        household.say(ride.use(selected.id,player,cam,loadedHands(),animals.walkSpeed!==null));
        feedback(selected.id);
        if(selected.id==='ride:deck'){actionFocus=null;contextAction.clear();}
      }else if(kind==='harbor'){
        const catchResult=loadedHands()?{message:'Deixe sua carga antes de lançar a rede.',coins:0}:harbor.use(player.pos);
        if(catchResult.coins>0){
          household.trade.coins+=catchResult.coins;household.persist();
        }
        household.say(catchResult.message);
        if(!loadedHands())feedback(selected.id,undefined,catchResult.coins);
      }else if(kind==='work'){
        if(work.use(selected.id,player))feedback(selected.id);
      }else if(household.use(selected.id,player.pos)){
        feedback(selected.id);domesticCamera.start(selected.id);domesticPose.start(selected.id);
      }
    }
    else if(selected.to==='ongoing'&&activeTalk)activeTalk=advanceConversation(activeTalk);
    if (!visiting && !paused && !frozen && state.phase !== "intro") handle(step(state, ep, goals, { pos: player.pos, groundHeight: gy, action:selected.to==='mission' }, dt));
    actionReceiver=chooseAction();
    if (!paused && !frozen && roaming) for (const e of stepRoam(roam, roamGoal, epilogue, player.pos, dt)) {
      if (e.type === "line") sfx.line();
      if (e.type === "epilogue-done") sfx.done();
    }
    if(life&&roam.phase==='free'&&!paused&&!frozen&&!shot){
      applyTeaching(beginTeaching(teaching));
      applyTeaching(stepTeaching(teaching,life.teaching,teachingText,{pos:player.pos,action:selected.to==='mission'},dt));
      teachingAnnounceLeft=Math.max(0,teachingAnnounceLeft-dt);
      actionReceiver=chooseAction();
    }
    // the region's places, found on foot at any time (not while the bench flies its shots)
    if (!paused && !shot && state.phase !== "intro") {
      const fresh = discover(regionList, foundPlaces, player.pos);
      if (fresh.length) {
        try { localStorage.setItem(PLACES_KEY, serializeFound(new Set([...storedPlaces,...foundPlaces]),allPlaces)); } catch { /* found for this visit only */ }
        hud.placeFound(fresh[fresh.length - 1], foundPlaces.size, regionList.length);
        hud.setFoundPlaces(regionList.filter((p) => foundPlaces.has(p.id)));
      }
    }
    // The walk can last many kilometres. Local visits checkpoint more often
    // than the campaign, which still commits immediately at mission steps.
    if (!paused && (state.phase === "play" || state.phase === "line")) {
      playedSince += real; sinceSave += dt;
      if (!ride.active&&sinceSave > (visiting?4:15) && Math.hypot(player.pos.x - savedAt.x, player.pos.z - savedAt.z) > (visiting ? .4 : 3)) persist(false);
    }

    // In the optional scene the keel rests on shore, so the vessel cannot bob.
    const visitPose=visiting&&storyHull.id===VISIT_BOAT?ride.moved(VISIT_BOAT):undefined;
    if(landing&&!visiting)landing.place();
    else if(visitPose){
      theBoat.group.position.set(visitPose.x,visitPose.y,visitPose.z);
      theBoat.group.rotation.set(visitPose.roll,visitPose.yaw,visitPose.pitch,'YXZ');
    }else{
      theBoat.group.position.set(boatPos.x,Math.sin(t*1.1)*.05,boatPos.z);
      theBoat.group.rotation.set(0,storyHull.yaw,Math.sin(t*.9)*.015);
    }
    lake.update(t,player.pos);harbor.update(t,player.pos);

    // camera behind and above his shoulders, kept above the ground
    const indoors=overhead?null:town.physics.at(player.pos.x,player.pos.z);
    const zoom=ride.active?ride.zoom:0;
    vesselZoom=REDUCED_MOTION||shot?zoom:THREE.MathUtils.damp(vesselZoom,zoom,5.7,dt);
    const afloat=photo.active?0:vesselZoom;
    const swimView=photo.active&&!submersion.active?0:motion.swim;
    const normalRange=indoors?Math.min(2.48,cam.dist):THREE.MathUtils.lerp(cam.dist*(1-.18*swimView)+1.65*mountTrip.cameraLift,innerHeight>innerWidth?13.6:11.75,afloat);
    towCamera.update(player.pos,motion.swimming&&fishingStage()==='returned'?harbor.carrier.towPoint:undefined,
      cam.yaw,normalRange,camera.fov,camera.aspect,activeDt,
      visiting&&prefs.autoCamera&&!REDUCED_MOTION&&!photo.active&&!shot&&!indoors&&!ride.active);
    const followY=ride.active&&!ride.crossing?ride.seat.y+.36*(gy-ride.seat.y):motion.followY;
    const immersion=diveFrame(submersion.offset,Math.max(.54,followY+1.55-resting.cameraDrop+mountTrip.cameraLift),
      normalRange+towCamera.back,indoors?Math.min(.39,cam.pitch):cam.pitch+.075*afloat+.075*swimView,innerHeight>innerWidth,photo.active,camera.aspect,camera.fov);
    const cd=immersion.dist,eyeY=immersion.y;
    let cp=immersion.angle;
    const head = new THREE.Vector3(player.pos.x,eyeY,player.pos.z);
    const springy = !photo.active&&camMode === "mola" && state.phase !== "intro" && !shot;
    if (springy) {
      // a teleport or a cut (more than 6 m away) snaps; otherwise the head trails him, critically damped
      // the head moved from headWas to here during the frame: step toward it moving, so the trail is the same at any fps
      if (Math.hypot(pivot.x.x - head.x, pivot.y.x - head.y, pivot.z.x - head.z) > 6) {
        snap3(pivot, head.x, head.y, head.z); headWas[0] = head.x; headWas[1] = head.y; headWas[2] = head.z;
      }
      const now3: [number, number, number] = [head.x, head.y, head.z];
      stepSpring3Moving(pivot, headWas, now3, REDUCED_MOTION ? CAM_SPRING.pivotReduced : CAM_SPRING.pivot, dt);
      if (dt > 0) { headWas[0] = now3[0]; headWas[1] = now3[1]; headWas[2] = now3[2]; }
      head.set(pivot.x.x, pivot.y.x, pivot.z.x);
    } else { snap3(pivot, head.x, head.y, head.z); headWas[0] = head.x; headWas[1] = head.y; headWas[2] = head.z; }
    // A trailing camera pivot can cross a wall at a corner. Reset to the
    // player's head instead of starting the boom inside solid geometry.
    if(town.physics.cameraSolid(head.x,head.y,head.z,.13)){
      head.set(player.pos.x,eyeY,player.pos.z);
      snap3(pivot,head.x,head.y,head.z);
    }
    // Against the quay the orbit would collapse all the way into the
    // swimmer's head. Raise the eye just enough to clear the timber first.
    const orbit=(angle:number)=>tmp.set(head.x-Math.sin(cam.yaw)*Math.cos(angle)*cd,
      head.y+Math.sin(angle)*cd,head.z+Math.cos(cam.yaw)*Math.cos(angle)*cd);
    let lift=0;
    if(!photo.active&&!shot&&(motion.wet||motion.climbing||swimView>.05)){
      let angle=cp;
      for(let i=0;i<7;i++){
        orbit(angle);
        const hit=Math.min(explorer.shore.ray(head,tmp,motion.climbing?motion.edgeBoat:null),harbor.ray(head,tmp,.12),ride.quayRay(head,tmp,.12),town.physics.ray(head,tmp,.12));
        if(hit*cd>=Math.min(2.85,cd)||angle>=1.38)break;
        angle=Math.min(1.38,angle+.22);
      }
      lift=Math.max(0,angle-cp);
    }
    waterAngle=REDUCED_MOTION||photo.active||shot?lift:Math.max(lift,waterAngle*Math.exp(-6.4*dt));
    cp=Math.min(1.38,cp+waterAngle);
    orbit(cp);
    // Ease out to the right as a counter comes into view. Offset the eye
    // more than the aim, so a shopkeeper remains visible beyond the hero.
    let storeFacing=0;
    const rightX=Math.cos(cam.yaw),rightZ=Math.sin(cam.yaw);
    if(!overhead&&!indoors&&playing&&!photo.active&&!shot&&prefs.shake&&!REDUCED_MOTION){
      storeFacing=Math.max(storeFacing,work.framing);
      for(const r of residents.crowd?.near??[]){
        if(!r.station)continue;
        const x=r.x-player.pos.x,z=r.z-player.pos.z;
        const ahead=x*rightZ-z*rightX;
        if(ahead<.7||ahead>5.35)continue;
        const across=Math.abs(x*rightX+z*rightZ);
        if(across>1.55)continue;
        storeFacing=Math.max(storeFacing,(1-THREE.MathUtils.smoothstep(ahead,2.85,5.35))*
          (1-THREE.MathUtils.smoothstep(across,.53,1.55)));
      }
    }
    if(!storeFacing&&!overhead&&visiting&&playing&&!indoors&&!activeTalk&&!ride.active&&!cruise.active&&
      !photo.active&&!shot&&prefs.shake&&prefs.autoCamera&&!REDUCED_MOTION&&
      motion.standing&&!motion.wet&&mv<.18&&cam.idle>.16&&Math.hypot(input.move.x,input.move.y)<.08){
      storeFacing=passageShoulder(player.pos,cam.yaw,cd*Math.cos(cp),actionReceiver,nearActions,shoulder,offset=>{
        shoulderProbe.set(tmp.x+rightX*offset,tmp.y,tmp.z+rightZ*offset);
        return town.physics.ray(head,shoulderProbe,.19)===1&&town.physics.ray(tmp,shoulderProbe,.19)===1&&
          work.ray(head,shoulderProbe,.19)===1;
      },faunaAgents);
    }
    shoulder=photo.active||shot?0:THREE.MathUtils.damp(shoulder,storeFacing,6.8,dt);
    if(Math.abs(shoulder)<.001)shoulder=0;
    // Offset the underwater boom so that the hands, profile and stroke
    // remain readable. Manual and reduced-motion settings keep the axis.
    const flank=prefs.autoCamera&&!REDUCED_MOTION?immersion.side:0;
    tmp.x+=rightX*(shoulder+flank);tmp.z+=rightZ*(shoulder+flank);
    if(immersion.blend>0)fitUnderwater(tmp,head,immersion.blend,bedHeight,
      !photo.active&&camera.aspect<1?cd:0);
    else{
      const floor = Math.max(deck(tmp.x,tmp.z)??town.physics.heightAt(tmp.x,tmp.z),0)+.4;
      if (tmp.y < floor) tmp.y = floor;
    }
    if (state.phase === "intro") {
      // the start card: a slow turn around him
      const a = t * 0.12 + player.heading + Math.PI * 0.85;
      tmp.set(player.pos.x - Math.sin(a) * 7, head.y + 1.6, player.pos.z + Math.cos(a) * 7);
    }
    // Narrow lanes need camera obstruction, otherwise orbiting places the viewer inside a wall.
    wish.copy(tmp);
    const cameraDistance=head.distanceTo(tmp);
    const hullHit=explorer.shore.ray(head,tmp,ride.helm??ride.access?.vessel??(motion.climbing?motion.edgeBoat:null));
    const impact=Math.min(hullHit,town.physics.ray(head,tmp,.16),harbor.ray(head,tmp,.16),ride.quayRay(head,tmp,.16),work.ray(head,tmp,.16),landed()?.ray(head,tmp,.16)??1);
    if(impact<1)tmp.lerpVectors(head,tmp,Math.max(.095,impact*cameraDistance-.055)/cameraDistance);
    if (springy) {
      // in at once when a wall cuts the view, back out on the spring (reduced motion: no ease, straight to the test)
      const allowed = head.distanceTo(tmp);
      const use = REDUCED_MOTION ? (boom.x = allowed) : stepBoom(boom, allowed, CAM_SPRING.outward, dt);
      if (allowed > 1e-6) tmp.sub(head).multiplyScalar(use / allowed).add(head);
    } else { boom.x = head.distanceTo(tmp); boom.v = 0; }
    // a line being read: the composed two-shot (cinematic.ts), unless the player walks out of it or asks for less motion
    const lineOn = state.phase === "line" || roam.phase === "line";   // a mission's line, or the epilogue's
    if (lineOn && !cine.left && prefs.shake && !REDUCED_MOTION) {
      if (!cine.shot) {
        const g = goals[state.mission];
        // who the line is about: those called now; back in the village the hero alone, since no one is drawn beside him
        cine.ids = roam.phase === "line" ? [] : g.kind === "call" ? g.npcs : [];
        const people = cineSubjects().map((p) => ({ x: p.x, z: p.z, ground: terrain.heightAt(p.x, p.z) }));
        const hfov = 2 * Math.atan(Math.tan((camera.fov * Math.PI) / 360) * camera.aspect);
        const shotWorld={heightAt:(x:number,z:number)=>terrain.heightAt(x,z),solid:cameraSolid};
        const allPresent=castMode&&cine.ids.length===2&&cine.ids.every(id=>id==='simao'?actualNpc():companions.position(id));
        const groupShot=allPresent?companionShot(people,hfov,camera.aspect,shotWorld,tmp,state.mission===2?landed()?.center:undefined):null;
        cine.shot=groupShot??twoShot(people,hfov,shotWorld,tmp);
        if (!cine.shot) { cine.left = true; cine.why = "no-clear-shot"; }   // nowhere clear to stand: stay with the game camera
        else { cine.why = "shot"; cine.aim.set(cine.shot.look.x, cine.shot.look.y, cine.shot.look.z); cine.yaw = cam.yaw; cine.pitch = cam.pitch; }
      }
      if (Math.hypot(input.move.x, input.move.y) > 0.3 && !cine.left) { cine.left = true; cine.why = "moved"; }
      // turning the view (a drag, or anything else that sets the yaw or pitch) means the player wants the camera back,
      // as walking does; during a line nothing else turns it
      if ((look.dx || look.dy || cam.yaw !== cine.yaw || cam.pitch !== cine.pitch) && !cine.left && cine.shot) { cine.left = true; cine.why = "looked"; }
    }
    if (!lineOn) { cine.left = false; if (cine.k < 0.001) cine.shot = null; }
    const want = lineOn && !cine.left && cine.shot ? 1 : 0;
    cine.k += (want - cine.k) * Math.min(1, dt * 2.6);
    const k = cine.shot&&!photo.active ? ease(cine.k) : 0;
    if (k > 0 && cine.shot) {
      lane.reset();trees.reset();chamber.reset();framing='off';
      // the eye holds still; the aim follows the centre of what is framed as he moves, eased
      const ps = cineSubjects();
      const cx = ps.reduce((a, p) => a + p.x, 0) / ps.length, cz = ps.reduce((a, p) => a + p.z, 0) / ps.length;
      const cy = ps.reduce((a, p) => a + Math.max(terrain.heightAt(p.x, p.z), 0), 0) / ps.length + 1.45;
      cine.aim.lerp(tmp2.set(cx, cy, cz), Math.min(1, dt * 3));
      const e = cine.shot.eye, l = cine.aim;
      camera.position.set(tmp.x + (e.x - tmp.x) * k, tmp.y + (e.y - tmp.y) * k, tmp.z + (e.z - tmp.z) * k);
      camera.lookAt(head.x + (l.x - head.x) * k, head.y + 0.15 + (l.y - head.y - 0.15) * k, head.z + (l.z - head.z) * k);
    } else {
      const roomAdjusted=chamber.update(head,wish,tmp,dt,!!indoors&&state.phase!=='intro'&&!shot&&!photo.active&&
        !lineOn&&!activeTalk&&!motion.wet&&prefs.autoCamera&&!REDUCED_MOTION&&cam.idle>.2);
      camera.position.copy(tmp);
      const side=(shoulder*.24+towCamera.side+flank*.218+(photo.active?0:mountTrip.mount*.21))*THREE.MathUtils.smoothstep(head.distanceTo(tmp),.6,2.6);
      // Keep the resting face above the action row. Near a wall the arm
      // shortens, so reduce the downward correction with the orbit.
      const range=head.distanceTo(tmp);
      // Orbit from above walls, but aim closer to the saddle. Framing the
      // rider from the eye alone clips the legs and hooves at close range.
      const ridingTilt=photo.active?0:mountTrip.frameCamera(activeDt);
      const drop=(resting.cameraTilt+ridingTilt)*THREE.MathUtils.smoothstep(range,.65,2.82);
      laneAim.set(head.x+rightX*side,head.y+Math.min(.15,range*.056)-Math.abs(side)*.38-swimView*.27-drop+immersion.aim,head.z+rightZ*side);
      const exterior=state.phase!=='intro'&&!shot&&!indoors&&!photo.active&&!lineOn&&!activeTalk&&
        !ride.active&&afloat<.05&&!motion.wet&&swimView<.05&&(!motion.climbing||motion.edgeStone!==null);
      framing=lane.update(head,wish,camera.position,laneAim,cam.yaw,dt,exterior);
      if(roomAdjusted)framing='room';
      trees.update(head,camera.position,dt,exterior&&framing==='free'&&!overhead&&
        !ascent.active&&!motion.climbing&&!roomAdjusted,laneAim);
      if(!exterior||REDUCED_MOTION||!prefs.shake||!prefs.autoCamera||overhead||mountTrip.active||motion.inMotion||
        ascent.active||roomAdjusted||cruise.active||resting.active||photo.active||!live)together.reset();
      else together.update(head,camera.position,laneAim,activeDt,cam.yaw,camera.aspect,wellVisit.framingPhase,
        cam.idle>.62?wellVisit.framed:null,camera.fov);
      if(!exterior||overhead||mountTrip.active||motion.inMotion||ascent.active||roomAdjusted||
        cruise.active||resting.active||photo.active||REDUCED_MOTION||!prefs.shake||!prefs.autoCamera)patView.reset();
      else patView.update(head,camera.position,laneAim,activeDt,camera.aspect,
        (bond.active?cam.idle>.62?bond.reserved:null:bond.waiting),bond.cameraSide,bond.seconds,camera.fov,
        faunaScene?.touchPoint?.point??null);
      if(!exterior||overhead||mountTrip.active||motion.inMotion||ascent.active||roomAdjusted||cruise.active||
        resting.active||photo.active||REDUCED_MOTION||!prefs.shake||!prefs.autoCamera)wellView.reset();
      else wellView.update(head,camera.position,laneAim,activeDt,camera.aspect,
        cam.idle>.62?drawing.station:null,drawing.side,drawing.active?drawing.action?.frame??null:null,camera.fov,wellVisit.framed);
      camera.lookAt(laneAim);
    }
    const greeting=photo.active?0:greetingCamera.update(camera,town.physics,player.pos,paused?0:dt,drawing.busy||mountTrip.active||!!shot||overhead||!!activeTalk||lineOn||REDUCED_MOTION||
      cruise.active||ride.active||mv>.06||!prefs.shake||
      !!look.dx||!!look.dy||Math.hypot(input.move.x,input.move.y)>.12||!playing&&!paused);
    domesticCamera.update(camera,town.physics,player.pos,paused?0:dt,
      drawing.busy||mountTrip.active||!!shot||frozen||photo.active||overhead||!!activeTalk||lineOn||greeting>0||REDUCED_MOTION||!prefs.shake||ride.active||!playing&&!paused,
      !!look.dx||!!look.dy||Math.hypot(input.move.x,input.move.y)>.12||mv>.06||changeFocus);
    hudEl.classList.toggle('greeting',greeting>.47);
    const inspecting=submersion.active&&!photo.active&&!shot&&anil.lens(camera,anil.visit,REDUCED_MOTION);
    const post=anil.stern.draw(camera,t,()=>ride.moved(CEDRO)??boatPose(BOATS[CEDRO],t,CEDRO,lakeY),BOATS[CEDRO].scale,
      visiting&&motion.wet&&!ride.active&&!shot&&!photo.active&&!submersion.active&&prefs.autoCamera&&!REDUCED_MOTION&&
      !swimPath.active&&!jump&&!look.dx&&!look.dy&&Math.hypot(input.move.x,input.move.y)<.08);
    hero.root.visible=!!shot||!photo.noHero&&!inspecting&&!post&&greeting<.73&&camera.position.distanceToSquared(head)>.78**2;
    const handGesture:FishingGesture|undefined=motion.inMotion||motion.air>0?undefined:harbor.gesture;
    const hand=work.update(player,shot||frozen?0:dt,handGesture,motion.swim>0||motion.swimming||motion.climbing,physical?.hands.grip);
    physical?.hands.follow(activeDt,player,gy,hand,motion.swimming||motion.climbing);
    domesticPose.update(paused||frozen?0:dt,mv,mountTrip.active||!!shot||overhead||!!activeTalk||lineOn||ride.active||motion.inMotion||loadedHands()||!!handGesture||animals.gesture);
    if(ride.active&&!ride.access?.active&&!motion.inMotion&&motion.air===0)ride.hands(hero.root);
    traversalPose.apply(activeDt,{speed:mv,loaded:loadedHands(),oars:handGesture?.oars,swim:motion.swim,air:motion.air,vy:motion.vy,stroke:motion.stroke,
      land:motion.land,stumble:motion.stumble,bump:explorer.bump,depth:motion.depth,seat:resting.pose,roof:ascent.pose??undefined,...motion.pose,...(anil.visit.pose?{anchor:anil.visit.pose}:{})});
    if(visiting&&freeHands&&!ride.active&&!mountTrip.active&&!motion.wet)
      streetTalk.aside(explorer.aside,explorer.replying);
    if(!photo.active&&!overhead&&!shot&&!mountTrip.active&&!resting.active&&!motion.inMotion&&!motion.wet&&!ride.active)
      politePose.apply(activeDt,streetTalk.pose,loadedHands()||!!handGesture||!!animals.gesture||!!bond.touch||!!drawing.touch);
    harbor.carrier.update(t,activeDt,player.pos,fishingStage(),hero.root,ride.crossing?null:ride.helm,ride.helmPose,motion.swimming?clearTow:undefined);
    skipping.update(activeDt,player.pos,cam.yaw,ride.active||motion.inMotion||loadedHands()||mv>.25||!!activeTalk||!!handGesture);
    const waterY=motion.wet&&!ride.active?lakeY(player.pos.x,player.pos.z,t):undefined;
    wetCloth.update(activeDt,waterY!==undefined,waterY);
    const surfaceSwim=submersion.offset<.24;
    wake.update(activeDt,{...player.pos,heading:player.heading,speed:surfaceSwim?mv:0,wet:surfaceSwim&&motion.wet&&!ride.active,depth:motion.depth,
      swim:surfaceSwim?motion.swim:0,stroke:motion.stroke,splash:surfaceSwim?motion.splash:0,kick:surfaceSwim&&motion.kick,walkTime:actor.walkTime});
    hudEl.classList.toggle("cine", k > 0.5);
    // Animal downloads do not gate Go. Empty/pending catalogues never generate a population.
    // Muting audio does not freeze animals; menus/visibility use the same independent pause gate.
    const mountDiscs=mountTrip.bodies();
    if(faunaPopulation&&faunaScene&&audioAllowed()){
      try{
        const view=faunaPopulation.update(player.pos);
        if(view.agents!==faunaAgents){faunaAgents=view.agents;faunaScene.sync(faunaAgents);}
        animals.tick(dt,player.pos);
        const animal=mountTrip.animal;
        const walker=!ride.active&&!mountTrip.active&&!streetAbove()&&!motion.wet?
          {...player.pos,y:motion.y,vx:motion.vx,vz:motion.vz,id:bond.reserved?.id,
            clearFor:bond.calling??bond.waiting??undefined}:undefined;
        stepFauna(faunaAgents,faunaPopulation.habitatTerrain,faunaBlocked,player.pos,dt,{activeRadius:45,ridden:animal?.id,hero:walker,
          occupied:(x,z,r)=>pedestrians(x,z,r)||mountDiscs.some(p=>(x-p.x)**2+(z-p.z)**2<(r+p.radius)**2)});
        faunaScene.update(dt,player.pos,{visit:visiting,ground:hoofFloor,pat:bond.touch,riding:animal?{animal,amount:mountTrip.mount}:undefined});
        yardSpace.sync(faunaScene.visibleApprovedAgents());
      }catch(error){failFauna(error);}
    }
    const hooves=rider.apply(activeDt,mountTrip,faunaScene);
    if(drawing.touch&&!shot&&!mountTrip.active&&!ride.active){
      const {station,side,frame,scale}=drawing.touch;
      wellPose.apply(station,side,frame,scale,drawing.walkingGuard);
    }
    if(drawing.guard&&!shot&&!mountTrip.active&&!ride.active){
      const {station,side,frame}=drawing.guard;
      if(Math.hypot(player.pos.x-station.x,player.pos.z-station.z)<1.65)wellPose.brace(station,side,frame.floor,drawing.walkingGuard);
    }
    if(bond.touch&&!shot&&!loadedHands()&&!mountTrip.active&&!ride.active&&!motion.inMotion&&faunaScene?.touchPoint)
      patPose.apply(bond.touch.side,bond.touch.t,faunaScene.touchPoint,bond.touch.scale);
    const rung=woodSteps.update(ascent.pose);
    if(playing&&!shot&&!frozen)sfx.world(dt,{...player.pos,hooves,mounted:mountTrip.animal?.id,immersion:submersion.blend,yaw:cam.yaw,heading:player.heading,speed:mv,height:gy,walkTime:actor.walkTime,
      traversal:{wet:motion.wet,airborne:motion.airborne,swim:motion.swim,stroke:motion.stroke,land:motion.landed,
        splash:motion.splash,leap:motion.leap,bump:explorer.sound,depth:motion.depth,climbing:motion.climbing||ascent.active,grabbed:motion.grabbed,stone:motion.edgeStone!==null,rung,terrace:!!terrace},
      ride,creel:fishingStage()==='accepted'?harbor.basket.afloat:null,
      fishing:harbor.diagnostics.fishing,deck:ride.active||motion.clearingBoat||deck(player.pos.x,player.pos.z)!=null,inside:indoors,
      night:household.period==='night',people:residents.crowd?.near,animals:faunaScene?.visibleApprovedAgents(),
      dialogue:!!activeTalk||state.phase==='line'||streetTalk.speaking});
    if(natureRunning)natureAudio?.update(dt,{x:player.pos.x,y:hero.root.position.y+1.55,z:player.pos.z,yaw:cam.yaw},faunaScene?.visibleApprovedAgents()??[]);
    sunlight(photo.light,photo.active?2.5:dt);
    tracks.update(activeDt,actor.walkTime,mv,mountTrip.mount>0||ride.active||motion.inMotion||motion.wet||overhead,camera,
      motion.climbing||motion.airborne?undefined:waterY);
    neighborhood.update(shot?{x:shot.eye[0],z:shot.eye[2]}:player.pos,t,photo.light);
    contents.update(player.pos,t,domesticPose.lever);
    markets.update(player.pos,commerce.bucket,commerce.pull,t,visiting?drawing.action:undefined);
    if(live)physical?.finish(player.pos,gy,t);
    wellSound.update(drawing.action?.frame??null,visiting&&live&&!audioMuted&&audioAllowed(),drawing.boostedPull);
    if((!paused||photo.active)&&residents.crowd){
      const nav=actualNpc();
      residents.update(player.pos,camera.position,town.physics,frozen||shot?0:dt,
        [...(mountTrip.active?faunaAgents.filter(a=>a!==mountTrip.animal):faunaAgents),...mountDiscs,...(nav?[nav.pos]:[]),...companions.bodies().map(b=>({...b.pos,radius:b.radius}))],
        !aboveStreet(town.physics,player.pos,gy));
    }
    sun.position.set(player.pos.x + sunDir.x * 120, hero.root.position.y + sunDir.y * 120, player.pos.z + sunDir.z * 120);
    sun.target.position.set(player.pos.x, hero.root.position.y, player.pos.z);
    anil.update(t,activeDt,player.pos,submersion.active,anilStage(),visiting,
      !ride.active&&motion.swimming&&submersion.offset<.39);
    lakeView.update(activeDt,t,player.pos,gy,submersion.active,submersion.offset,motion.kick);

    if (state.phase !== "intro") {
      const g = state.phase === "done" ? null : goals[state.mission].at;
      // The counter records the passage; radar marks require actual approved scene actors (R9).
      const followers = npcFollowers();
      // the audit of R6 found an invisible wall at the region's limit: say where it is before he reaches it
      const edge = distanceToEdge(terrain.extent, movementMargin, player.pos.x, player.pos.z);
      const notice = edge <= EDGE_NOTICE_M ? `Aqui termina a região desta versão.${homeName ? ` Volte em direção a ${homeName}.` : ""}` : null;
      const closed = sealedStep();                                 // the step still unread in the Bible, if any
      const lesson=currentTeaching();
      // A local favour can share the compass without taking over the
      // automatic pilot, an existing delivery or a chosen map pin.
      const favour=fishingTask(),tracked=!!compass.waypointAt()&&map.isFishingPin(compass.waypointAt());
      const offer=basketHint(basketOffer,actionReceiver.to==='target'?actionReceiver.id:null,input.touch);
      const invitation=loanHint(loanOffer,actionReceiver.to==='target'?actionReceiver.id:null,input.touch);
      const anilText=anchorHint(anilOffer,actionReceiver.to==='target'?actionReceiver.id:null,input.touch);
      const trackingAnil=anilPin(compass.waypointAt());
      const anilTask=trackingAnil||!compass.waypointAt()&&Math.hypot(player.pos.x+5,player.pos.z-403)<90?
        anilObjective(anilStage()):null;
      const range=favour?Math.hypot(favour.x-player.pos.x,favour.z-player.pos.z):Infinity;
      const extra=favour&&range<130&&!trip&&!commerce.destination&&!cruise.active&&
        !swimPath.active&&(!ride.active||ride.manual)&&!motion.climbing&&motion.button!=='climb'&&
        (!compass.waypointAt()||tracked)?favour:null;
      const guide=wellVisit.active&&!lineOn?wellVisit.info:null;
      if(submersion.active&&!lineOn){
        const {overhead:covered,reason}=submersion.diagnostics();
        const depth=(submersion.offset+.34).toFixed(1).replace('.',',');
        const objective=covered?'Afaste-se do casco':submersion.rising?'Voltando à superfície':
          'Subida em '+Math.ceil(submersion.remaining)+' s';
        const sceneHint=anil.visit.approaching?'Aproxime-se. Mova-se para cancelar.':
          anil.visit.active?'Use o movimento para voltar ao nado.':anilText;
        const detail=covered?'Nade para o lado até sair de baixo do barco.':
          reason==='time'?'Hora de respirar. A subida é automática.':
          reason==='shallow'?'O fundo está mais perto. Você vai voltar à superfície.':
          reason==='obstacle'?'Há uma embarcação ou cais à frente.':
          submersion.rising?'Você pode continuar nadando durante a subida.':
          sceneHint??(input.touch?'Segure as setas para subir ou descer. Auto acompanha o fundo.':
            'Z sobe, X desce e C alterna entre profundidade fixa e automática.');
        hud.roam({kind:'free',activity:(submersion.manual?'MANUAL · ':'MERGULHO · ')+depth+' m',objective,dist:null,
          line:null,narrative:detail,guidance:detail,routes:[]},state,player.pos,player.heading,null,followers,notice,dt,input.touch);
      }else if(drawing.active&&!lineOn){
        const detail=input.touch?'Mova o analógico para soltar.':'Ande ou pule para soltar a corda.';
        hud.roam({kind:'free',activity:'Poço',objective:drawing.objective,dist:null,line:null,
          narrative:detail,guidance:detail,routes:[]},state,player.pos,player.heading,null,followers,notice,dt,input.touch);
      }else if(bond.active&&!lineOn){
        const detail='Para parar, mova-se ou escolha Cancelar carinho.';
        hud.roam({kind:'free',activity:'Jumento',objective:bond.approaching?'Chegue pela lateral':'Carinho no pescoço',
          dist:null,line:null,narrative:detail,guidance:detail,routes:[]},state,player.pos,player.heading,null,followers,notice,dt,input.touch);
      }else if(guide){
        hud.roam({kind:'free',activity:guide.title,objective:guide.objective,dist:null,line:null,
          narrative:guide.detail,guidance:guide.detail,routes:[]},state,player.pos,player.heading,null,followers,notice,dt,input.touch);
      }else if(mountTrip.active&&!lineOn){
        const drive=mountTrip.diagnostics();
        const pace=drive.reverse?'RÉ':mountTrip.speed>2?'TROTE':mountTrip.speed>.04?'PASSO':'PARADO';
        const objective=drive.phase==='return'?'Voltando ao apoio':drive.phase==='approach'?'Aproximando pela lateral':
          drive.phase==='mount'?'Subindo na manta':drive.phase==='stopping'?'Procurando apoio':
          drive.phase==='dismount'||drive.phase==='leave'?'Descendo para a rua':
          drive.blocked?'Passagem ocupada':drive.phase==='brake'?drive.canStop?'Solte o direcional':'Freando':'Siga pelas ruas largas';
        const detail=drive.blocked?'Puxe para trás para recuar.':
          !mountTrip.seated?'Espere o movimento terminar ou cancele.':
          input.touch?'Arraste até a borda para trotar. Use Frear para parar.':'Shift para trotar, Espaço para frear. Puxe para trás para recuar.';
        hud.roam({kind:'free',activity:'JUMENTO · '+pace,objective,dist:null,line:null,narrative:detail,guidance:detail,routes:[]},
          state,player.pos,player.heading,null,followers,notice,dt,input.touch);
      }else if(roofRun.active&&!lineOn){
        const run=roofRun.diagnostics();
        const detail=run.phase==='retreat'?'Espere a passagem ficar livre antes de tentar outra vez.':'Mova-se ou pule para assumir o controle.';
        hud.roam({kind:'free',activity:'TERRAÇOS DE '+roofTownAt(player.pos).toUpperCase(),
          objective:run.phase==='retreat'?'Recuando da borda':'Rumo à casa '+(run.to!+1),dist:null,
          line:null,narrative:detail,guidance:detail,routes:[]},state,player.pos,player.heading,null,followers,notice,dt,input.touch);
      }else if((ascent.active||terrace)&&!lineOn){
        const climbing=ascent.active,up=ascent.up,waiting=ascent.waiting;
        const activity=climbing?'ESCADA DE MADEIRA':'TERRAÇOS DE '+roofTownAt(player.pos).toUpperCase();
        const objective=waiting?'Aguarde a passagem':climbing?(up?'Subindo ao terraço':'Voltando à rua'):'Casa '+(terrace!.home+1);
        const detail=waiting?'Você pode esperar ou voltar pela escada.':climbing?'A subida e a descida são automáticas. Use a ação para voltar.':
          nearActions.some(a=>a.id.startsWith('roof:run:'))?
          'Para saltar até a casa em frente, corra e pule da beirada ou escolha Cruzar o vão.':
          'Aproxime-se do alto da escada para descer. Você também pode pular da borda.';
        hud.roam({kind:'free',activity,objective,dist:null,line:null,narrative:detail,guidance:detail,routes:[]},
          state,player.pos,player.heading,null,followers,notice,dt,input.touch);
      }else if(extra){
        const help=offer??extra.guidance;
        hud.roam({kind:'free',activity:'CESTO DE JUNCO',objective:extra.objective,dist:tracked?null:range,
          narrative:help,guidance:help,line:null,routes:[]},state,player.pos,player.heading,extra,followers,notice,dt,input.touch);
      }else if(offer&&!favour&&!trip&&!commerce.destination&&(!compass.waypointAt()||tracked)){
        hud.roam({kind:'free',activity:'ENCONTRO OPCIONAL',objective:'O cesto do pescador',dist:null,
          narrative:offer,guidance:offer,line:null,routes:[]},state,player.pos,player.heading,null,followers,notice,dt,input.touch);
      }else if(ride.active){
        const view=ride.view(input.touch);
        if(offer){view.guidance=offer;view.narrative=offer;}
        const channel=ride.mooring?.capture();
        const marker=ride.access?.active?null:channel&&channel.range<13&&!compass.waypointAt()?channel.gate:
          ride.helm!==null&&ride.helm!==SKIFF?null:ride.goal;
        hud.roam(view,state,player.pos,player.heading,marker,followers,notice,dt,input.touch);
      }else if(visiting&&motion.swimming){
        const climb=motion.button==='climb';
        const nearBoat=explorer.shore.closest(player.pos,mayBoard());
        hud.roam({kind:'free',activity:'MAR DA GALILEIA',objective:swimPath.active?'Nadando de volta':
          climb?motion.edgeBoat!==null?'Suba a bordo':'Suba pela borda':anilTask??nearBoat?.label??(canDive?'Águas profundas':'A nado'),
          dist:swimPath.active?Math.round(swimPath.remaining):null,line:null,narrative:offer??anilText??invitation??'Você pode nadar até outra margem.',
          guidance:offer??anilText??invitation??(climb?'Use o salto para se apoiar e subir.':swimPath.active?'Mova-se para retomar o controle.':
            nearBoat?.message??(canDive&&swimPath.prioritizeReturn?(input.touch?'Use Trocar ação para mergulhar.':'Use Q para escolher Mergulhar.'):
            canDive?'Mergulhe para explorar o fundo. Em 28 segundos você começa a subir.':
            'Use o impulso para nadar mais rápido. Perto do cais, olhe para a beirada para subir.')),routes:[]},
          state,player.pos,player.heading,swimPath.active?swimPath.goal:null,followers,notice,dt,input.touch);
      }else if(visiting){
        const dest=commerce.destination,task=activeTrip();
        const endpoint=task?.pin??dest?.approach??null;
        const d=cruise.active&&matchesPin(walkingTo,endpoint)?cruise.remaining:
          endpoint?Math.hypot(endpoint.x-player.pos.x,endpoint.z-player.pos.z):null;
        const free=highlands?'Explore a Galileia':'Explore Cafarnaum';
        const supportHint=offer??invitation??(motion.edgeStone!==null&&!motion.climbing?
          'Use Subir para apoiar as mãos na pedra e passar para o outro lado.':null);
        const activity=task?'ROTA · ETAPA '+task.leg+' DE '+task.total:undefined;
        hud.roam({kind:'free',activity,objective:task?.objective??(dest?'Entregue o jarro':free),dist:d,line:null,
          narrative:task?.story??(highlands?'As bancas de Cafarnaum recebem viajantes de toda a região.':'Aproxime-se de uma banca para negociar.'),
          guidance:supportHint??task?.detail??(dest?'Siga a marca de entrega no mapa.':highlands?'Abra Jornada no menu para começar uma rota.':'Visite uma casa ou converse com um morador.'),routes:[]},
          state,player.pos,player.heading,endpoint,followers,notice,dt,input.touch);
      } else if(lesson&&(lesson.phase==='line'||lesson.phase==='ready'||teachingAnnounceLeft>0||
        (lesson.dist!==null&&lesson.dist<185))){
        const next=nearestUnfound(regionList,foundPlaces,player.pos);
        const progress=next?`Lugares encontrados: ${foundPlaces.size} de ${regionList.length}. O mais próximo por encontrar fica a ${windName(next.target.x-player.pos.x,next.target.z-player.pos.z)}.`
          :`Todos os ${regionList.length} lugares desta região foram encontrados.`;
        hud.teaching(lesson,state,player.pos,player.heading,followers,dt,input.touch,teachingAnnounceLeft>0,
          worldStore.status==='ok'?'':'O progresso deste encontro vale só nesta visita.',notice,
          lesson.phase==='walk'&&lesson.dist!==null&&lesson.dist>30?progress:'');
      }
      else if (roaming) {
        const back = roam.phase === "return";
        // free: the radar points to the nearest place not yet found, so the open region has somewhere to go
        const next = roam.phase === "free" ? nearestUnfound(regionList, foundPlaces, player.pos) : null;
        const count = `Lugares encontrados: ${foundPlaces.size} de ${regionList.length}.`;
        hud.roam({
          kind: roam.phase === "line" ? "line" : back ? "return" : "free",
          objective: back || roam.phase === "line" ? `Volte a ${homeName ?? "onde a caminhada começou"}` : next ? "Encontre os lugares da região" : "Explore a região",
          dist: back ? roamDistance(roam, roamGoal, player.pos) : next ? next.dist : null, line: roam.line,
          narrative: back ? "Os que foram chamados agora caminham com ele. A trilha sobe de volta à vila."
            : "O episódio termina aqui. A região continua aberta para caminhar.",
          guidance: back ? "Suba pela trilha até as casas."
            : next ? `${count} O mais próximo por encontrar fica a ${windName(next.target.x - player.pos.x, next.target.z - player.pos.z)}.`
            : `Todos os ${regionList.length} lugares desta região foram encontrados.`,
          routes: back ? wayBack : [],
        }, state, player.pos, player.heading, back ? (closed ? null : roamGoal.at) : next ? { x: next.target.x, z: next.target.z } : null, followers, notice, dt,
          input.touch, closed ? { ref: closed.ref } : null, followers.length===4);
      } else hud.update(state, player.pos, player.heading, closed ? null : g, distanceToGoal(state, goals, player.pos), followers, input.touch, dt, notice,
        closed ? { ref: closed.ref } : null, castMode&&(state.mission===1?
          !!actualNpc()&&!!companions.position('andre'):!!companions.position('joao')&&!!companions.position('tiago')));
      const actionLabel=actionReceiver.to==='none'?null:actionReceiver.label;
      hud.contextAction(actionLabel,input.touch);
      focusButton.hidden=!actionAllowed||!!activeTalk||nearActions.length+(hasMissionAction?1:0)<2||actionReceiver.to==='none';
      const currentId=actionReceiver.to==='target'?actionReceiver.id:null;
      const focusIndex=!focusButton.hidden&&currentId?nearActions.findIndex(a=>a.id===currentId):-1;
      const nextAction=focusIndex>=0?nearActions[focusIndex+1]??(!hasMissionAction?nearActions[0]:undefined):undefined;
      previewNextAction(focusButton,nextAction);
      const passing=freeHands&&!lineOn&&!activeTalk?anil.spoken??basketReply??crewReply??streetTalk.caption??explorer.dialogue():null;
      hud.conversation(!paused&&activeTalk&&!state.line&&!roam.line&&teaching.phase!=='line'?activeTalk.lines[activeTalk.index]:passing?.line??null,passing?.speaker);
      homeHud(player.pos,dt,actionAllowed&&!activeTalk&&!overhead,actionReceiver.to==='target'&&actionReceiver.id!=='talk:simao',
        visiting&&actionReceiver.to==='none'&&!ride.active&&!motion.wet&&!motion.inMotion&&deck(player.pos.x,player.pos.z)===null);
      // Keep the marked object moving even while land guidance is suspended.
      const landPath=map.getPath();
      hud.route=ride.active?[]:trailPrefix(landPath,player.pos,140);
      compass.update(dt,player.pos,cam.yaw,hud.route,ride.active?null:map.getHint(),tracked||trackingAnil&&!!anilTask||map.isPierPin(compass.waypointAt()));
      contextAction.present(actionReceiver);waterBuffer.painted(actionReceiver,t);
    }
    if(skipDisplay)return;
    vegetation.userData.update(player.pos.x,player.pos.z,t);
    margins.update(player.pos.x,player.pos.z,REDUCED_MOTION?0:t);
    strand.update(player.pos.x,player.pos.z,REDUCED_MOTION?0:t);
    if (shot) { camera.position.set(...shot.eye); camera.lookAt(...shot.target); }
    if (shot && shot.name !== lastShotName) { lastShotName = shot.name; slog.mark("shot", shot.name); }
    pipelines?.frame(BUILD_BUDGET_MS);
    const cpuMs = performance.now() - now;                  // the frame's main-thread work before rendering
    renderer.info.reset();
    drawFrame();
    if(neural&&(!paused||photo.active)){
      void neural.send().then(shown=>{if(shown)photo.afterRender();});
    }else photo.afterRender();
    if (shot && bench && !bench.done) {
      if (Number.isNaN(benchLoadMs)) benchLoadMs = now;      // first measured frame, ms since navigation start
      if (gpuTimer && !gpuPending) {
        gpuPending = true;
        renderer.resolveTimestampsAsync("render").then((ms) => { gpuLast = typeof ms === "number" ? ms : null; }, () => { gpuLast = null; })
          .finally(() => { gpuPending = false; });
      }
      bench.record(real * 1000, renderer.info.render.drawCalls, renderer.info.render.triangles, { gpuMs: gpuLast, cpuMs });
    }
  };
  hero.root.position.set(player.pos.x,terrain.heightAt(player.pos.x,player.pos.z),player.pos.z);
  camera.position.set(player.pos.x,hero.root.position.y+3,player.pos.z+5);
  camera.lookAt(player.pos.x,hero.root.position.y+1.5,player.pos.z);
  vegetation.userData.update(player.pos.x,player.pos.z,t);
  margins.update(player.pos.x,player.pos.z,0);
  strand.update(player.pos.x,player.pos.z,0);
  let localActors:Promise<boolean>|undefined;
  const actorBudget=prefetchBudget(!!nativeHost,desktop?.endpoint,backend,startupProfile.mobile,!!bench);
  if(actorBudget!==null){
    streamingCast=true;addEventListener('beforeunload',stopDownloads,{once:true});
    loading.stage('Preparando moradores e animais');
    preparedSimao=prefetch(loadSimao,castSignal);
    preparedFauna=prefetch(prepareFauna,castSignal);
    castPreparation=new AbortController();
    const signal=AbortSignal.any([castSignal,castPreparation.signal]);
    let queue:Promise<unknown>=Promise.resolve();
    if(castMode)for(const id of CAST_IDS){
      const actor=prefetch(()=>loadCastActor(id,false,signal),signal,queue);
      preparedCast.set(id,actor);queue=actor.ready;
    }
    const crowd=startCrowd();
    if(actorBudget>0)localActors=waitForActors([crowd,preparedSimao.ready,preparedFauna.ready,queue],startup.signal,actorBudget);
  }
  const vegetationReady=vegetation.userData.ready?withDeadline(abortable(vegetation.userData.ready,startup.signal),18000,'O bosque demorou a carregar.').catch(()=>{}):undefined;
  const [actorsReady]=await Promise.all([localActors,vegetationReady]);
  if(actorsReady===false)console.warn('Preparação local de personagens continua em segundo plano.');
  loading.complete('scene','Preparando luz e materiais');
  startup.check();
  const sheets=singlePassSheets(scene);
  lakeView.prepare(true);anil.prepare(true);
  try{
    // Post-processing draws the scene with extra outputs, so its pipelines are
    // not the ones compileAsync prepares. Draw through it and wait for those.
    const compile=pipelines&&fx?(async()=>{
      for(let round=0;round<4;round++){
        // The second and third passes include what the first view cannot see.
        const restore=round===1||round===2?revealScene(scene):null;
        try{refreshShadow?.();pipelines.frame();fx.render();}finally{restore?.();}
        await pipelines.settled(60000);startup.check();
      }
    })():renderer.compileAsync(scene,camera);
    await prepareShaders(abortable(compile,startup.signal),
      ()=>loading.compiling(wantRegion,startupProfile.compat&&quality==='low'&&fxLevel==='off'));
  }finally{lakeView.prepare(false);anil.prepare(false);}
  startup.check();
  refreshShadow?.();
  if(!pipelines||!fx)renderer.render(scene,camera); // Already initialised and compiled, synchronous render in r186.
  startup.check();
  if (fx) fx.render();                              // ?fx: its passes and post shaders compile behind the loading screen too
  if(nativeHost&&neural)void neural.send(true);
  loading.complete('frame','Imagem pronta');
  if(!loading.ready())throw new Error('A inicialização foi interrompida.');
  showStartCard();
  // Arriving from the east gate is equivalent to clicking the correct
  // Continue button, never New Game. Respect any menu opened during load.
  if (returning && !bench && !panelPauses.size && !overlayIsOpen() && !document.querySelector("dialog[open]") &&
      store.status === "ok" && state.phase === "intro" && !go.disabled) {
    const mode = returnMode(returning, save.id, !!visit.current,
      resumable && save.current?.episode === ep.id && save.current.mission === prog.missionsDone);
    if (mode === "exploration") beginVisit(true);
    if (mode === "story") {
      bibleRead = returnReading(returning, prog.missionsDone);
      beginPlay(true);
    }
  }
  returning = null;
  if(nativeHost&&!bench)void startCrowd();
  await renderer.setAnimationLoop(frame);
  startup.check();
  if (bench) (window as unknown as Record<string, unknown>).__gtaBench = {
    get done() { return bench.done; },
    hold: (i: number) => { benchHold = i; },
    results: () => ({ ...bench.results(), fx: fxLevel, ao: fx?.ao ?? null,
      antialiasing: fx?.antialiasing ?? (quality === "low" ? "none" : "msaa4"), temporal: fx?.temporal ?? false,
      look: { ...visual, exposure: visual.tone === "off" ? null : visual.exposure }, backend, quality, loadMs: benchLoadMs, warmup: bench.warmup, framesPerShot: bench.frames,
      build: { sha: BUILD_SHA, three: THREE.REVISION }, gpu: gpuName, userAgent: navigator.userAgent, heroSource,
      models: { loaded: Object.keys(assets).length },
      // estimates, labelled as such: textures per format/origin, and the canvas (colour + depth, MSAA when on)
      memory: { renderer: { ...renderer.info.memory }, textures: memorySummary(sceneTextures(scene)),
        canvasBytes: renderTargetBytes(innerWidth, innerHeight, renderer.getPixelRatio(), 4 + 4, fxLevel === "off" && quality !== "low" ? 4 : 1) },
      session: { status: slog.status, loads: slog.snapshot().loads, uncleanEnds: slog.snapshot().uncleanEnds, previous: slog.previous },
      viewport: [innerWidth, innerHeight], pixelRatio: renderer.getPixelRatio(), textureBytes: renderer.info.memory.texturesSize }),
  };

  if (DEBUG) {
    (window as unknown as Record<string, unknown>).__gta = {
      backend,build:BUILD_SHA,gpu:gpuName,display:()=>({width:canvas.width,height:canvas.height,quality,fx:fxLevel}),
      batches:()=>meshBatches(scene,camera),
      objects:()=>physical?.props.nearby()??[],
      physics:(reset=false)=>({state:physicsState,...physical?.diagnostics(reset)}),
      viewport:()=>({width:canvas.clientWidth,height:canvas.clientHeight,aspect:camera.aspect,vertical:camera.fov,transport}),
      state, player, meta, goals, fpsLog, cam, heroSource, visiting:()=>visiting,
      visitPoint:()=>visit.current,journey:()=>journey.view(),
      galilee:()=>({extent:terrain.extent,land:highlands?.diagnostics(),grove:grove?.diagnostics(),ports:ride.ports(),voyage:ride.voyage,roads:roads.length,
        streets:town.towns.reduce((sum,t)=>sum+t.streets.length,0),network:network.length,
        distance:regionMeasures(terrain.extent,network).metres,
        locals:residents.crowd?.caravans?.first??residents.crowd?.people.length,local:town.coreCount,
        towns:town.towns.map(({id,name,center,homes})=>({id,name,center,houses:homes.length,firstId:homes[0]?.id,
          market:town.market.filter(s=>s.district===name||s.district==='Praça de '+name).length}))}),
      traversal:()=>({...explorer.diagnose(),...(ascent.active?{mode:'ladder',grounded:false,climbing:true,button:null}:{}),visible:hero.root.visible,time:t,footing:footing.latest,pose:traversalPose.diagnostics(),cloth:wetCloth.diagnostics(),water:wake.diagnostics(),skip:skipping.diagnostics(),anchored:ride.anchored,canDive:ride.canSwim}),
      actor: () => actor.diagnostics(),domesticPose:()=>domesticPose.diagnostics(),
      courtesy:()=>({...streetTalk.diagnostics(),guide:wellVisit.diagnostics(),pair:together.diagnostics(),pose:politePose.diagnostics()}),
      // Explicit debug snapshots only. Measure the deformed mesh, including
      // the hem and feet, instead of just testing the camera pivot.
      silhouette:()=>{
        const p=new THREE.Vector3();
        let left=Infinity,right=-Infinity,top=Infinity,bottom=-Infinity,count=0,outside=0;
        actor.root.traverseVisible(child=>{
          const mesh=child as THREE.SkinnedMesh;
          if(!mesh.isSkinnedMesh||!mesh.geometry.attributes.position)return;
          for(let i=0,n=mesh.geometry.attributes.position.count;i<n;i++){
            mesh.getVertexPosition(i,p).applyMatrix4(mesh.matrixWorld).project(camera);
            const x=(1+p.x)*.5,y=(1-p.y)*.5;
            left=Math.min(left,x);right=Math.max(right,x);top=Math.min(top,y);bottom=Math.max(bottom,y);count++;
            if(x<0||x>1||y<0||y>1||p.z< -1||p.z>1)outside++;
          }
        });
        return {left,right,top,bottom,count,outside};
      },
      characters:()=>({...characterDiagnostics(scene),npcVisuals:npcStatus,npcColliders:[
        ...(actualNpc()?[{id:'simao',pos:{...actualNpc()!.pos},radius:NPC_MOTION.radius}]:[]),...companions.bodies()],
        radarFollowers:npcFollowers().map(f=>({id:f.id,pos:{...f.pos}}))}),
      cast:()=>({enabled:castMode&&!visiting,slots:companions.diagnostics(),landing:landed()?.box??null}),
      npc:()=>({encounters:companions.encounters,status:npcStatus,error:npcError,profile:startupProfile.mobile?'mobile':'desktop',actor:simao?.diagnostics()??null,navigation:simNav?.diagnostics()??null,
        y:simao?.root.position.y??null,groundHeight:simNav?terrain.heightAt(simNav.pos.x,simNav.pos.z):null,constants:NPC_MOTION}),
      audio:()=>({...sfx.stats,nature:natureAudio?.stats??null,habitats,visibleAnimalEmitters:faunaScene?.visibleApprovedAgents().filter(a=>a.kind!=='fish').length??0}),
      well:()=>({...drawing.diagnostics(),pose:wellPose.diagnostics(),camera:wellView.diagnostics(),sound:wellSound.diagnostics(),waterCount:household.bag.water}),
      bond:()=>({...bond.diagnostics(),camera:patView.diagnostics(),pose:patPose.diagnostics(),sound:yardSound.diagnostics()}),
      fauna:()=>({care:animals.diagnostics(),status:faunaStatus,error:faunaError,profile:startupProfile.mobile?'mobile':'desktop',
        renderer:faunaScene?.diagnostics()??null,population:faunaPopulation?.diagnostics()??null,
        visible:faunaScene?.visibleApprovedAgents().map(a=>({id:a.id,kind:a.kind,x:a.x,y:a.y,z:a.z,speed:a.speed,
          heading:a.heading,scale:a.scale,radius:a.radius,halfHeight:a.halfHeight,incline:a.incline?{...a.incline}:undefined,
          care:a.care?{response:a.care.response,sated:a.care.sated,settled:a.care.settled}:null,groundHeight:town.physics.ground(a.x,a.z),blockedStatic:faunaBlocked(a.x,a.z)}))??[]}),
      assets: Object.keys(assets),
      residents:()=>residents.diagnostics(),
      markets:()=>({stations:town.market,delivery:commerce.destination,bucket:commerce.bucket,bench:resting.diagnostics()}),
      neural:()=>neural?.stats()??null,
      groundCover:()=>margins.stats,fishingShore:()=>strand.stats,tracks:()=>tracks.diagnostics(),
      work:()=>work.snapshot(),harbor:()=>harbor.diagnostics,quarter:()=>neighborhood.stats,roofs:()=>roofs.stats,
      dive:()=>({...submersion.diagnostics(),...lakeView.diagnostics(),camera:camera.position.toArray(),
        ready:motion.swimming&&motion.depth>=3.1&&submersion.ready(player.pos)}),
      rider:()=>({...mountTrip.diagnostics(),visual:rider.diagnostics(),saddles:faunaScene?.visibleApprovedAgents()
        .filter(a=>faunaScene?.saddle(a)).map(a=>a.id)??[]}),
      terraces:()=>({ladders,art:ladderArt.stats,climb:ascent.diagnostics(),run:roofRun.diagnostics(),overhead:streetAbove(),rung:woodSteps.side}),
      tasks:()=>tasks.snapshot(),gamepad:gamepad.state,
      route:()=>({mark:compass.waypointAt(),points:hud.route,hint:map.getHint(),length:map.getPath().length,
        cruise:cruise.status,remaining:cruise.remaining,pace:cruise.pace,fast:cruise.accelerated,eta:cruise.etaSeconds,passes:cruise.passes,waiting:cruise.waiting}),
      navigation:()=>compass.waypointAt(),
      world: {...town.group.userData.counts,...vegetation.userData.counts},
      worldQuality:()=>({houses:town.diagnostics,ground:(ground.material as THREE.Material).userData.groundSurface,
        lake:lake.mesh.userData.lakeSurface,castNet:{visible:net.visible,waterPlacement:net.userData.waterPlacement,contact:net.userData.castNetContact}}),
      routes:keep,
      village:()=>({homes:town.homes,...household.snapshot(),notice:household.notice,location:streetAbove()?null:town.physics.at(player.pos.x,player.pos.z)?.id??null,
        floor:town.physics.heightAt(player.pos.x,player.pos.z),...town.physics.diagnostics}),
      blocked,
      quality,
      loading:()=>({...loading.diagnostics(),assetProfiles:Object.entries(assets).map(([id,asset])=>({id,...asset?.userData?.loadingProfile})),maxTextureDimension:Math.max(0,...Object.values(assets).flatMap(asset=>(asset?.userData?.loadingProfile?.images??[]).flatMap((i:{width:number;height:number})=>[i.width,i.height])))}),
      start: () => beginPlay(resumable), save: () => save, persist: () => persist(false), cloudState: () => cloudState,
      act: () => input.queueAction(),
      actions:()=>({receiver:{...actionReceiver},shown:contextAction.snapshot(),focus:actionFocus,candidates:nearActions.map(t=>({...t})),crewReply,
        conversation:activeTalk?{actorId:activeTalk.actorId,index:activeTalk.index,text:activeTalk.lines[activeTalk.index],kind:'narrative'}:null}),
      anil:()=>({stage:anilStage(),goal:anilGoal(),owner:harbor.crew.mapPoint(CEDRO),...anil.report()}),
      basket:()=>({stage:fishingStage(),goal:fishingTask(),reply:basketReply,prop:harbor.basket.diagnostics(),...harbor.carrier.diagnose()}),
      teaching:()=>({state:{...teaching},view:currentTeaching(),layout:life,storage:worldStore.status,record:worldRecord}),
      freeze: (on: boolean) => { frozen = on; },
      // exploring after the episode (freeroam.ts) and the region's places (places.ts)
      roam: () => ({ phase: roam.phase, line: roam.line, goal: roamGoal, places: regionList, found: [...foundPlaces],
        edge: distanceToEdge(terrain.extent, movementMargin, player.pos.x, player.pos.z) }),
      beginRoam, beginExplore,
      sheets,
      pipelines:()=>pipelines?{pending:pipelines.pending,requested:pipelines.requested,deferred:pipelines.deferred}:null,
      // the Bible (bible.ts): the step being played, the furthest one read, and the panel
      bible: () => ({ step: stepNow(), read: bibleRead, sealed: sealedStep() !== null, steps: bibleSteps, open: bible.isOpen() }),
      openBible: () => bible.open(),
      session: () => ({ status: slog.status, previous: slog.previous, record: slog.snapshot() }),
      cine: () => ({ k: cine.k, left: cine.left, why: cine.why, shot: cine.shot, on: hudEl.classList.contains("cine"),
        // fraction of the shot's people whose chest projects inside the central 90% of the picture
        framed: cine.shot ? cineSubjects().filter((p) => { const v = tmp2.set(p.x, Math.max(terrain.heightAt(p.x, p.z), 0) + 1.2, p.z).project(camera);
          return Math.abs(v.x) < 0.9 && Math.abs(v.y) < 0.9 && v.z < 1; }).length / cineSubjects().length : 0,
        camera: camera.position.toArray() }),
      teleport: (x: number, z: number, heading?: number) => {
        player.pos.x = x; player.pos.z = z;
        newFooting();motion.reset(player.pos,footSurface(x,z));
        if (heading !== undefined) { player.heading = heading; cam.yaw = heading; }
      },
      followers: () => npcFollowers(),
      npcPositions: () => [...(actualNpc()?[{id:'simao',...simNav!.diagnostics(),y:simao!.root.position.y,
        groundHeight:terrain.heightAt(simNav!.pos.x,simNav!.pos.z),inBoat:false}]:[]),...companions.positions()],
      narrativeFollowers: () => [...state.followers],
      narrativeLocations: () => specs.map(spec=>({id:spec.id,pos:{...spec.pos},inBoat:spec.inBoat})),
      // the camera this frame and whether it is inside a building's footprint (no margin), for tools/check_camera.mjs
      camera: () => { const c = camera.position;
        return { pos: c.toArray(), mode: camMode, framing, inside:town.physics.cameraSolid(c.x,c.y,c.z,0) }; },
      info: () => ({ calls: renderer.info.render.drawCalls, triangles: renderer.info.render.triangles, textureBytes: renderer.info.memory.texturesSize }),
    };
  }
}

countVisits();
main().catch((e) => {
  if (leavingDuringLoad && startup.signal.aborted) return;
  console.error(e);
  failStartup(e);
});
