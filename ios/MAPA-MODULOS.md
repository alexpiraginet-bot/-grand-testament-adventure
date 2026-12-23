# Mapa dos 400 módulos de `src/` para Swift

Gerado por `node ios/tools/mapear-modulos.mjs`. O script falha se um módulo novo ficar sem destino.
As etapas são as do [PLANO.md](PLANO.md), que diz o que já está escrito em cada uma. Os nomes de arquivo são os do plano
inicial: o código das etapas 2 a 7 ficou nas pastas de GTACore, com outros nomes.

| Situação | Módulos |
| --- | ---: |
| Portado e comparado com o TypeScript | 10 |
| Portado em parte | 24 |
| Etapa 2 · base medida | 37 |
| Etapa 3 · pessoas e encontros | 64 |
| Etapa 4 · casas, ofícios e vila | 97 |
| Etapa 5 · animais e água | 105 |
| Etapa 6 · Galileia aberta | 22 |
| Etapa 7 · Templo | 15 |
| Etapa 9 · nuvem | 3 |
| Não é portado | 23 |

## Portado e comparado com o TypeScript

Destino: GTACore, com testes.

| Módulos de `src/` | Destino | Observação |
| --- | --- | --- |
| `terrain` | Terrain.swift |  |
| `camera` | CameraSprings.swift | o app ainda não usa a mola de recuo |
| `joystick` | Joystick.swift |  |
| `missions` | Missions.swift |  |
| `save` | Save.swift | mesmo JSON da web |
| `safe-footing` | SafeFooting.swift | o botão de recuperação ainda não existe no app |
| `world-layout` | WorldLayout.swift |  |
| `districts` | Districts.swift |  |
| `dwelling-plan` | Dwelling.swift |  |
| `village-physics` | VillagePhysics.swift |  |

## Portado em parte

Destino: GTACore e App.

| Módulos de `src/` | Destino | Observação |
| --- | --- | --- |
| `traversal` | Traversal.swift | faltam o salto com apoio e o mergulho |
| `episode` | Missions.swift, WorldLayout.swift | objetivos e rotas; sem elenco |
| `journey` | Journey.swift | textos e rota; sem guia visual |
| `foot-gait` | Gait.swift | só a cadência |
| `village-house-placement` | HousePlacement.swift | só a leitura do chão desenhado |
| `main` | GameSimulation.swift, GameModel.swift | laço da primeira fatia |
| `input` | GameView.swift | toque; sem teclado |
| `hud` | HUDView.swift | objetivo, falas, botões e cartões |
| `hero-posture`, `tripo-assets` | SkinnedModel.swift, SceneAssets.swift | reparo da túnica e hash do herói |
| `dwelling-shell`, `facade-materials`, `village-geometry`, `village-houses` | WorldMeshes.swift, Shaders.metal | paredes, degraus, tetos e portas; sem detalhes de fachada |
| `far-surface`, `ground-materials`, `ground-surface` | WorldMeshes.swift, Shaders.metal | terreno, trilhas e horizonte |
| `lake-surface` | WorldMeshes.swift, Shaders.metal | mesma onda; sem reflexo do cenário |
| `world` | Renderer.swift, Shaders.metal | sol, céu e névoa da manhã |
| `character-quality`, `limited-textures` | Quality.swift, SceneAssets.swift | níveis por família de GPU |
| `asset-loading`, `loading`, `startup-lifecycle` | GameModel.swift | carregamento, erro e nova tentativa |

## Etapa 2 · base medida

Destino: GTACore e App.

| Módulos de `src/` | Destino | Observação |
| --- | --- | --- |
| `traversal-pose`, `traversal-scene`, `traversal-shore`, `traversal-stone`, `traversal-vault` | Traversal.swift, Pose.swift | nado, queda e salto com apoio |
| `boarding-feet`, `foot-placement`, `shoe-floor`, `shore-footing` | FootPlacement.swift | pé na aresta real |
| `footprints`, `footprints-material` | Shaders.metal |  |
| `audio`, `foley`, `foley-atlas` | Audio.swift | AVAudioEngine |
| `gamepad`, `gamepad-focus`, `gamepad-input` | Input.swift | GameController |
| `look`, `postfx` | Shaders.metal | oclusão e tratamento de imagem |
| `display-camera`, `preferences` | Settings.swift |  |
| `swim-wake` | Shore/SwimWake.swift | espuma, gotas e anéis, comparados quadro a quadro |
| `lake-ripple-depth`, `lake-wind`, `wet-cloth` | Shaders.metal |  |
| `photo`, `portrait-actor`, `portrait-geometry`, `portrait-pose` | Photo.swift |  |
| `bench`, `bench-batches`, `scene-memory`, `session-log`, `simulation-settings` | Instruments e -medir | as medições passam a ser as do Xcode |
| `context-action`, `interactions`, `quick-wheel` | GameSimulation.swift |  |

## Etapa 3 · pessoas e encontros

Destino: GTACore e App.

| Módulos de `src/` | Destino | Observação |
| --- | --- | --- |
| `actor-prefetch`, `animated-actor`, `cast-actor`, `cast-assets`, `npc-actor`, `npc-assets`, `npc-navigation`, `people`, `rig`, `runtime-models` | Actor.swift | somente malhas revisadas; os corpos procedurais não são portados |
| `companion-camera`, `companions`, `companions-camera`, `companions-landing`, `companions-trail`, `guiding-neighbour`, `story-contact`, `walk-in-step` | Companions.swift |  |
| `crowd-scene`, `household`, `local-talk`, `polite-pose`, `resident-actor`, `resident-models`, `residents` | Residents.swift |  |
| `street-cargo`, `street-contact`, `street-guide-path`, `street-guide-pose`, `street-motion`, `street-neighbours`, `street-reaction-pose`, `street-routines`, `street-space`, `street-voice`, `street-voice-bank` | Street.swift |  |
| `encounters`, `teaching-bible`, `teaching-journey`, `visit-checkpoint` | Encounters.swift |  |
| `world-state` | Story/WorldRecord.swift | só os encontros; o resto do registro ainda não é usado |
| `bible`, `bibleui`, `episode-links`, `episodes` | Bible.swift | texto literal com referência |
| `journal`, `navigation`, `neighbour-map`, `places`, `radar` | Journal.swift, Radar.swift |  |
| `cartography`, `cartography-ink`, `cartography-route`, `cartography-terrain`, `worldmap`, `worldmap-dive`, `worldmap-home`, `worldmap-terraces` | Map.swift |  |
| `cinematic`, `lane-camera`, `passage-camera` | Cameras.swift |  |
| `credits`, `freeroam`, `village-hud` | App |  |

## Etapa 4 · casas, ofícios e vila

Destino: GTACore e App.

| Módulos de `src/` | Destino | Observação |
| --- | --- | --- |
| `physics/capsules`, `physics/contact`, `physics/engine`, `physics/fabric`, `physics/fabric-motion`, `physics/handling`, `physics/hulls`, `physics/land`, `physics/materials`, `physics/placement`, `physics/props`, `physics/stones`, `physics/water`, `physics/weave`, `physics/world` | Objects/ | Rapier no original, Jolt aqui (Sources/CJolt); faltam os cascos dos barcos e os tecidos |
| `domestic-camera`, `domestic-pose`, `domestic-pose-mill`, `interiores`, `interiores-detail`, `interiores-layout`, `interiores-surfaces`, `room-camera` | Interiors.swift |  |
| `roof-access`, `roof-ascent`, `roof-crossings`, `roof-ladder-art`, `roof-life`, `roof-life-art`, `roof-life-layout`, `roof-pose`, `roof-run`, `roof-sites`, `roof-visit`, `terrace-browser` | Roofs.swift |  |
| `market-camera`, `market-layout`, `market-play`, `market-scene` | Market.swift |  |
| `handwork`, `handwork-art`, `handwork-clay`, `handwork-debris`, `handwork-fracture`, `handwork-layout`, `handwork-physics`, `handwork-pose`, `oficios`, `shard-contact` | Handwork.swift |  |
| `well-camera`, `well-draw`, `well-edge`, `well-lift`, `well-pose`, `well-sound`, `well-visit`, `well-water`, `well-winch` | Well.swift |  |
| `quarter`, `quarter-cloth`, `quarter-curves`, `quarter-goods`, `quarter-ground`, `quarter-house`, `quarter-kit`, `quarter-light`, `quarter-lines`, `quarter-lod`, `quarter-masonry`, `quarter-net`, `quarter-pantry`, `quarter-vines`, `quarter-worker` | Quarter.swift |  |
| `door-arrival`, `fabric-source`, `prop-grounding`, `settlement-details`, `village-detail-r13`, `village-facade-layout`, `village-furnishings`, `village-light`, `village-tape` | Village.swift |  |
| `town-audio`, `town-life-layout`, `yard-sound` | Audio.swift |  |
| `bench-rest` | Shore/BenchRest.swift | sem a pose sentada do herói |
| `ground-cover`, `ground-cover-layout`, `ground-cover-shapes`, `ground-village`, `grove`, `grove-camera`, `grove-layout`, `grove-shapes`, `grove-textures`, `rock-batches`, `rock-grounding` | Vegetation.swift | instâncias na GPU |

## Etapa 5 · animais e água

Destino: GTACore e App.

| Módulos de `src/` | Destino | Observação |
| --- | --- | --- |
| `animal-care`, `animal-space`, `fauna-assets-manifest`, `fauna-audio`, `fauna-audio-manifest`, `fauna-avoidance`, `fauna-gestures`, `fauna-population`, `fauna-renderer`, `fauna-simulation`, `fauna-steering` | Fauna.swift |  |
| `donkey-bond`, `donkey-gait`, `donkey-nuzzle`, `donkey-pad`, `mount-controller`, `pat-approach`, `pat-camera`, `pat-pose`, `rider-pose`, `rider-transfer`, `riding`, `riding-map`, `riding-trip`, `riding-visual`, `riding-world`, `tow-camera` | Riding.swift |  |
| `boat-contact`, `boat-deck`, `free-boat-pilot`, `free-boat-play`, `free-boat-rig`, `free-boat-water`, `hull-response`, `lake-voyage-ports`, `lake-voyage-rig`, `lake-voyage-water`, `regional-boat`, `return-trip`, `visit-boat`, `water-path` | Boats.swift |  |
| `first-pier-access`, `first-pier-bridges`, `first-pier-channel`, `first-pier-gates`, `first-pier-helm`, `harbor`, `harbor-fishing`, `harbor-fleet`, `harbor-mesh`, `harbor-pier`, `harbor-ride`, `harbor-ride-buoyancy`, `harbor-ride-pilot`, `harbor-ride-rig`, `harbor-sky`, `harbor-strand`, `pier-grip`, `pier-tools`, `regional-pier-access` | Harbor.swift |  |
| `cast-net-placement`, `cast-net-water-placement`, `cedro-lashing`, `fisher-loan`, `fisher-markers`, `fishing-shore`, `fishing-shore-bank`, `fishing-shore-tackle` | Fishing.swift |  |
| `creel-carrier`, `fisher-basket`, `lake-basket` | Boats/Creel.swift, Boats/BasketDrift.swift, Boats/CreelFavour.swift | sem as visitas de barco às outras cidades |
| `harbor-ride-crew` | Boats/FishingCrew.swift | com os alcances do computador, também no iPhone |
| `anchor-buoy`, `anchor-encounter`, `anchor-story`, `anchor-view`, `anchor-visit`, `buoy-contact`, `stone-anchor` | Anchor.swift |  |
| `dive-bubbles`, `dive-camera`, `dive-caustics`, `dive-controls`, `dive-light-map`, `dive-optics`, `dive-scene`, `free-dive` | Dive.swift |  |
| `lake-bed-life`, `lake-quay-batches`, `lake-quay-buildings`, `lake-quay-layout`, `lake-quay-props`, `lake-quay-rig`, `lake-quay-scene`, `lake-quay-shore`, `lake-quay-worker`, `lake-quay-yard`, `lake-shoal`, `lake-tilapia` | Lake.swift |  |
| `portage`, `portage-art`, `portage-grip` | Portage.swift |  |
| `shore-skipping` | Shore/StoneSkipping.swift | sem a pose do braço |
| `shore-detail-r13`, `shore-skip-pose` | Shore/ |  |

## Etapa 6 · Galileia aberta

Destino: GTACore e App.

| Módulos de `src/` | Destino | Observação |
| --- | --- | --- |
| `galilee-access`, `galilee-atlas`, `galilee-caravans`, `galilee-cruise`, `galilee-field`, `galilee-fields-layout`, `galilee-fields-shapes`, `galilee-grove`, `galilee-grove-layout`, `galilee-grove-shapes`, `galilee-grove-trails`, `galilee-journey`, `galilee-land`, `galilee-land-grid`, `galilee-land-scenery`, `galilee-land-surface`, `galilee-passing`, `galilee-roads`, `galilee-roads-core`, `galilee-roads-guide`, `galilee-sites`, `galilee-towns` | Galilee/ | exige carregar o mundo por partes |

## Etapa 7 · Templo

Destino: GTACore e App.

| Módulos de `src/` | Destino | Observação |
| --- | --- | --- |
| `templo/camera`, `templo/east-door`, `templo/exterior`, `templo/game`, `templo/hero`, `templo/layout`, `templo/main`, `templo/missions`, `templo/pad`, `templo/people`, `templo/physics`, `templo/pilgrims`, `templo/scene`, `templo/sound`, `templo/stone` | Temple/ | escopo em andamento na web; Deus nunca é personagem |

## Etapa 9 · nuvem

Destino: App.

| Módulos de `src/` | Destino | Observação |
| --- | --- | --- |
| `cloud`, `cloudui`, `share-path` | Cloud.swift | login e iCloud dependem de decisão de Alex |

## Não é portado

Destino: continua só na web.

| Módulos de `src/` | Destino | Observação |
| --- | --- | --- |
| `accountability`, `accountabilityui`, `effort`, `effortui`, `feedback`, `feedbackui`, `painel`, `project-plan`, `project-plan-ui`, `project-stats`, `support`, `volunteers`, `volunteersui` | web | páginas do projeto |
| `analytics`, `build-info` | web | o app não coleta dados |
| `desktop-view`, `neural-display`, `neural-format`, `neural-gpu`, `neural-shared` | web | WebGPU e Windows; no iPhone o equivalente é o MetalFX |
| `nearby-capacity`, `oficios-panel`, `viewer` | web | ferramentas e limites da página |
