// Writes ios/MAPA-MODULOS.md: where every module of src/ goes in the Swift version. A module that no group
// claims, or that two exact lists claim, is an error, so new files in src/ cannot be forgotten.
//   node ios/tools/mapear-modulos.mjs [--conferir]
import { existsSync, readdirSync, readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('../../', import.meta.url));
const modules = readdirSync(root + 'src', { recursive: true }).map(f => String(f).replaceAll('\\', '/')).filter(f => f.endsWith('.ts')).map(f => f.slice(0, -3)).sort();
const w = s => s.trim().split(/\s+/);

// [modules, or a prefix ending in *], destination, note
const groups = [
  ['Portado e comparado com o TypeScript', 'GTACore, com testes', [
    ['terrain', 'Terrain.swift', ''], ['camera', 'CameraSprings.swift', 'o app ainda não usa a mola de recuo'], ['joystick', 'Joystick.swift', ''],
    ['missions', 'Missions.swift', ''], ['save', 'Save.swift', 'mesmo JSON da web'], ['safe-footing', 'SafeFooting.swift', 'o botão de recuperação ainda não existe no app'],
    ['world-layout', 'WorldLayout.swift', ''], ['districts', 'Districts.swift', ''], ['dwelling-plan', 'Dwelling.swift', ''], ['village-physics', 'VillagePhysics.swift', ''],
  ]],
  ['Portado em parte', 'GTACore e App', [
    ['traversal', 'Traversal.swift', 'faltam o salto com apoio e o mergulho'], ['episode', 'Missions.swift, WorldLayout.swift', 'objetivos e rotas; sem elenco'],
    ['journey', 'Journey.swift', 'textos e rota; sem guia visual'], ['foot-gait', 'Gait.swift', 'só a cadência'],
    ['village-house-placement', 'HousePlacement.swift', 'só a leitura do chão desenhado'], ['main', 'GameSimulation.swift, GameModel.swift', 'laço da primeira fatia'],
    ['input', 'GameView.swift', 'toque; sem teclado'], ['hud', 'HUDView.swift', 'objetivo, falas, botões e cartões'],
    ['hero-posture tripo-assets', 'SkinnedModel.swift, SceneAssets.swift', 'reparo da túnica e hash do herói'],
    ['dwelling-shell village-geometry village-houses facade-materials', 'WorldMeshes.swift, Shaders.metal', 'paredes, degraus, tetos e portas; sem detalhes de fachada'],
    ['ground-surface ground-materials far-surface', 'WorldMeshes.swift, Shaders.metal', 'terreno, trilhas e horizonte'],
    ['lake-surface', 'WorldMeshes.swift, Shaders.metal', 'mesma onda; sem reflexo do cenário'], ['world', 'Renderer.swift, Shaders.metal', 'sol, céu e névoa da manhã'],
    ['character-quality limited-textures', 'Quality.swift, SceneAssets.swift', 'níveis por família de GPU'], ['asset-loading loading startup-lifecycle', 'GameModel.swift', 'carregamento, erro e nova tentativa'],
  ]],
  ['Etapa 2 · base medida', 'GTACore e App', [
    ['traversal-pose traversal-scene traversal-shore traversal-stone traversal-vault', 'Traversal.swift, Pose.swift', 'nado, queda e salto com apoio'],
    ['foot-placement shoe-floor boarding-feet shore-footing', 'FootPlacement.swift', 'pé na aresta real'], ['footprints footprints-material', 'Shaders.metal', ''],
    ['foley foley-atlas audio', 'Audio.swift', 'AVAudioEngine'], ['gamepad gamepad-focus gamepad-input', 'Input.swift', 'GameController'],
    ['postfx look', 'Shaders.metal', 'oclusão e tratamento de imagem'], ['preferences display-camera', 'Settings.swift', ''],
    ['swim-wake', 'Shore/SwimWake.swift', 'espuma, gotas e anéis, comparados quadro a quadro'], ['wet-cloth lake-ripple-depth lake-wind', 'Shaders.metal', ''], ['portrait-actor portrait-geometry portrait-pose photo', 'Photo.swift', ''],
    ['bench bench-batches scene-memory simulation-settings session-log', 'Instruments e -medir', 'as medições passam a ser as do Xcode'],
    ['context-action interactions quick-wheel', 'GameSimulation.swift', ''],
  ]],
  ['Etapa 3 · pessoas e encontros', 'GTACore e App', [
    ['npc-* cast-actor cast-assets animated-actor actor-prefetch runtime-models people rig', 'Actor.swift', 'somente malhas revisadas; os corpos procedurais não são portados'],
    ['companion-camera companions companions-* story-contact walk-in-step guiding-neighbour', 'Companions.swift', ''],
    ['crowd-scene resident-* residents local-talk household polite-pose', 'Residents.swift', ''], ['street-*', 'Street.swift', ''],
    ['encounters teaching-* visit-checkpoint', 'Encounters.swift', ''], ['world-state', 'Story/WorldRecord.swift', 'só os encontros; o resto do registro ainda não é usado'], ['bible bibleui episode-links episodes', 'Bible.swift', 'texto literal com referência'],
    ['journal places radar neighbour-map navigation', 'Journal.swift, Radar.swift', ''], ['cartography cartography-* worldmap worldmap-*', 'Map.swift', ''],
    ['cinematic lane-camera passage-camera', 'Cameras.swift', ''], ['freeroam village-hud credits', 'App', ''],
  ]],
  ['Etapa 4 · casas, ofícios e vila', 'GTACore e App', [
    ['physics/*', 'Objects/', 'Rapier no original, Jolt aqui (Sources/CJolt); faltam os cascos dos barcos e os tecidos'],
    ['interiores interiores-* room-camera domestic-*', 'Interiors.swift', ''], ['roof-* terrace-browser', 'Roofs.swift', ''], ['market-*', 'Market.swift', ''],
    ['handwork handwork-* oficios shard-contact', 'Handwork.swift', ''], ['well-*', 'Well.swift', ''], ['quarter quarter-*', 'Quarter.swift', ''],
    ['village-detail-r13 village-facade-layout village-furnishings village-light village-tape settlement-details fabric-source prop-grounding door-arrival', 'Village.swift', ''],
    ['town-audio town-life-layout yard-sound', 'Audio.swift', ''], ['bench-rest', 'Shore/BenchRest.swift', 'sem a pose sentada do herói'],
    ['ground-cover ground-cover-* ground-village grove grove-* rock-batches rock-grounding', 'Vegetation.swift', 'instâncias na GPU'],
  ]],
  ['Etapa 5 · animais e água', 'GTACore e App', [
    ['fauna-* animal-care animal-space', 'Fauna.swift', ''], ['donkey-* pat-* rider-pose rider-transfer riding riding-* mount-controller tow-camera', 'Riding.swift', ''],
    ['boat-* free-boat-* hull-response regional-boat visit-boat return-trip lake-voyage-* water-path', 'Boats.swift', ''],
    ['harbor harbor-* first-pier-* regional-pier-access pier-grip pier-tools', 'Harbor.swift', ''],
    ['fishing-shore fishing-shore-* fisher-* cast-net-placement cast-net-water-placement cedro-lashing', 'Fishing.swift', ''],
    ['creel-carrier fisher-basket lake-basket', 'Boats/Creel.swift, Boats/BasketDrift.swift, Boats/CreelFavour.swift', 'sem as visitas de barco às outras cidades'],
    ['harbor-ride-crew', 'Boats/FishingCrew.swift', 'com os alcances do computador, também no iPhone'],
    ['anchor-* stone-anchor buoy-contact', 'Anchor.swift', ''], ['dive-* free-dive', 'Dive.swift', ''],
    ['lake-bed-life lake-quay-* lake-shoal lake-tilapia', 'Lake.swift', ''], ['portage portage-*', 'Portage.swift', ''], ['shore-skipping', 'Shore/StoneSkipping.swift', 'sem a pose do braço'], ['shore-detail-r13 shore-skip-pose', 'Shore/', ''],
  ]],
  ['Etapa 6 · Galileia aberta', 'GTACore e App', [['galilee-*', 'Galilee/', 'exige carregar o mundo por partes']]],
  ['Etapa 7 · Templo', 'GTACore e App', [['templo/*', 'Temple/', 'escopo em andamento na web; Deus nunca é personagem']]],
  ['Etapa 9 · nuvem', 'App', [['cloud cloudui share-path', 'Cloud.swift', 'login e iCloud dependem de decisão de Alex']]],
  ['Não é portado', 'continua só na web', [
    ['accountability accountabilityui effort effortui painel project-* support volunteers volunteersui feedback feedbackui', 'web', 'páginas do projeto'],
    ['analytics build-info', 'web', 'o app não coleta dados'], ['neural-* desktop-view', 'web', 'WebGPU e Windows; no iPhone o equivalente é o MetalFX'],
    ['viewer nearby-capacity oficios-panel', 'web', 'ferramentas e limites da página'],
  ]],
];

const all = groups.flatMap(([, , rows]) => rows.flatMap(([names]) => w(names)));
const exact = all.filter(n => !n.endsWith('*')), prefixes = all.filter(n => n.endsWith('*')).map(n => n.slice(0, -1));
const problems = [...exact.filter(n => !modules.includes(n)).map(n => 'não existe: ' + n), ...exact.filter((n, i) => exact.indexOf(n) !== i).map(n => 'repetido: ' + n)];
const owner = m => exact.includes(m) ? m : prefixes.filter(p => m.startsWith(p)).sort((a, b) => b.length - a.length).map(p => p + '*')[0];
for (const m of modules) if (!owner(m)) problems.push('sem destino: ' + m);
for (const p of prefixes) if (!modules.some(m => owner(m) === p + '*')) problems.push('prefixo vazio: ' + p + '*');
if (problems.length) { console.error(problems.join('\n')); process.exit(1); }

const count = rows => modules.filter(m => rows.some(([names]) => w(names).includes(owner(m)))).length;
let text = `# Mapa dos ${modules.length} módulos de \`src/\` para Swift

Gerado por \`node ios/tools/mapear-modulos.mjs\`. O script falha se um módulo novo ficar sem destino.
As etapas são as do [PLANO.md](PLANO.md), que diz o que já está escrito em cada uma. Os nomes de arquivo são os do plano
inicial: o código das etapas 2 a 7 ficou nas pastas de GTACore, com outros nomes.

| Situação | Módulos |
| --- | ---: |
${groups.map(([title, , rows]) => `| ${title} | ${count(rows)} |`).join('\n')}
`;
for (const [title, where, rows] of groups) {
  text += `\n## ${title}\n\nDestino: ${where}.\n\n| Módulos de \`src/\` | Destino | Observação |\n| --- | --- | --- |\n`;
  for (const [names, target, note] of rows) text += `| ${modules.filter(m => w(names).includes(owner(m))).map(m => '`' + m + '`').join(', ')} | ${target} | ${note} |\n`;
}
const file = root + 'ios/MAPA-MODULOS.md';
if (process.argv.includes('--conferir')) {
  if (!existsSync(file) || readFileSync(file, 'utf8').replace(/\r\n/g, '\n') !== text) { console.error('MAPA-MODULOS.md está desatualizado.'); process.exit(1); }
} else writeFileSync(file, text);
console.log(modules.length + ' módulos com destino.');
