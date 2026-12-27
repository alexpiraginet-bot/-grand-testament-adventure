// Writes ios/GrandTestament.xcodeproj. Run it again after changing resources or build settings here.
//   node ios/tools/gerar-projeto.mjs [--conferir]
//   node ios/tools/gerar-projeto.mjs --modelos    only says which private models are missing, wrong or too many
// Swift and Metal files need nothing: Xcode 16 or later follows the folders App and UITests.
import { createHash } from 'node:crypto';
import { existsSync, mkdirSync, readdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const ios = fileURLToPath(new URL('../', import.meta.url));
const id = name => createHash('sha256').update('gta-ios:' + name).digest('hex').slice(0, 24).toUpperCase();
const quote = v => /^[A-Za-z0-9_./]+$/.test(v) ? v : '"' + v.replace(/\\/g, '\\\\').replace(/"/g, '\\"').replace(/\n/g, '\\n') + '"';
const write = (v, d = 2) => {
  const pad = '\t'.repeat(d);
  if (Array.isArray(v)) return '(\n' + v.map(x => pad + '\t' + write(x, d + 1) + ',\n').join('') + pad + ')';
  if (typeof v === 'object') return '{\n' + Object.entries(v).map(([k, x]) => pad + '\t' + quote(k) + ' = ' + write(x, d + 1) + ';\n').join('') + pad + '}';
  return quote(String(v));
};

// Everything is read from the web version: no copies to keep in step.
const resources = [
  ['../public/world/cafarnaum.json', 'text.json'], ['../public/world/cafarnaum-heights.json', 'text.json'],
  ['../public/world/far-heights.json', 'text.json'], ['../src/data/mc-pescadores.json', 'text.json'],
  ['../src/data/tripo-assets.json', 'text.json'], ['../src/data/portraits.json', 'text.json'], ['Dados/ruas.json', 'text.json'], ['Dados/andares.json', 'text.json'], ['Dados/movimento.bin', 'file'], ['Dados/corpos.json', 'text.json'], ['Dados/animais.json', 'text.json'], ['Dados/discipulos.json', 'text.json'], ['Dados/pessoas.json', 'text.json'], ['Dados/abertura.json', 'text.json'], ['Dados/missoes', 'folder'],
  ['../public/residents-hd', 'folder'],
  ['../public/textures/ground', 'folder'], ['../public/textures/dwellings', 'folder'],
  ['../public/textures/facade-r13', 'folder'], ['../public/grove', 'folder'], ['../public/harbor/sky', 'folder'], ['PrivateAssets', 'folder'], ['Materiais', 'folder'], ['Dados/oficina/sons.json', 'text.json'], ['Dados/oficina/sons.wav', 'audio.wav'], ['Dados/oficina/moveis.json', 'text.json'], ['Dados/oficina/moveis.bin', 'file'],
  ['../public/world/radar.png', 'image.png'], ['../public/inventory', 'folder'], ['../public/audio', 'folder'], ['Dados/efeitos.wav', 'audio.wav'],
  ['../src/data/biblia-cronologica.json', 'text.json'], ['../src/data/mc-ensino.json', 'text.json'], ['../src/data/attribution.json', 'text.json'],
  ['Dados/LICENSE-Jolt.txt', 'text'], ['Assets/cenario.bin', 'file'],
  ['../public/world/galilee-r17.bin', 'file'], ['../src/data/galilee-roads-r17.json', 'text.json'], ['Dados/galileia.json', 'text.json'], ['Dados/mundo.bin', 'file'], ['Dados/mundo.json', 'text.json'], ['Assets/galileia.bin', 'file'],
  ['../src/data/templo.json', 'text.json'], ['../public/textures/templo', 'folder'], ['Assets/templo.bin', 'file'],
  ['../public/textures/sky/clouds-background.webp', 'file'], ['../public/textures/sky/clouds-environment.webp', 'file'],
];

// The whole folder goes into the app, so nothing else may be there.
const read = f => JSON.parse(readFileSync(join(ios, `Dados/${f}.json`), 'utf8'));
const models = Object.assign({}, ...['corpos', 'discipulos', 'animais'].map(read));
for (const p of read('pessoas')) for (const f of [p.full, p.street, ...Object.values(p.maps)]) models[f.url.replace('PrivateAssets/', '')] = f;
// The film before a new story.
models[read('abertura').filme.url.replace('PrivateAssets/', '')] = read('abertura').filme;
const listed = new Set(Object.keys(models)), own = join(ios, 'PrivateAssets');
const strange = readdirSync(own, { recursive: true, withFileTypes: true }).filter(e => !e.isDirectory()).map(e => join(e.parentPath, e.name).slice(own.length + 1).replaceAll('\\', '/'))
  .filter(f => !listed.has(f) && !['.gitignore', 'LEIA-ME.md'].includes(f) && !f.endsWith('.DS_Store'));
// Whoever copies the folder by hand hears it here, and not first from the phone.
if (process.argv.includes('--modelos')) {
  const wrong = Object.entries(models).flatMap(([f, m]) => {
    const at = join(own, f);
    if (!existsSync(at)) return ['falta: ' + f];
    const data = readFileSync(at);
    return data.length === m.bytes && createHash('sha256').update(data).digest('hex') === m.sha256 ? [] : ['é de outra versão ou veio incompleto: ' + f];
  }).concat(strange.map(f => 'sobra, tire dali: ' + f));
  for (const w of wrong) console.error('  ' + w);
  if (!wrong.length) console.log(listed.size + ' modelos conferem.');
  process.exit(wrong.length ? 1 : 0);
}
if (strange.length) throw new Error('PrivateAssets entra inteira no app e só pode ter os arquivos das listas de Dados. Tire dali: ' + strange.join(', '));
for (const [path] of resources) if (!existsSync(join(ios, path))) throw new Error('Falta ' + path);

const objects = {};
const add = (name, value) => { objects[id(name)] = value; return id(name); };
// Loja is Release without the launch arguments of the tests. It is what Product > Archive builds, and the only one for the review of the App Store.
// TestFlight is Loja with the line of measures in the settings.
const settings = (name, build, base) => add(`list ${name}`, {
  isa: 'XCConfigurationList', defaultConfigurationIsVisible: 0, defaultConfigurationName: 'Release',
  buildConfigurations: ['Debug', 'Release', 'Loja', 'TestFlight'].map(c => add(`${name} ${c}`, { isa: 'XCBuildConfiguration', name: c, ...(base && { baseConfigurationReference: base }), buildSettings: build(c === 'Debug', { Loja: 'LOJA', TestFlight: 'LOJA TESTE' }[c]) })),
});

// Shared settings. It reads the team of whoever signs from a file that Git ignores.
const config = add('file Projeto.xcconfig', { isa: 'PBXFileReference', lastKnownFileType: 'text.xcconfig', path: 'Projeto.xcconfig', sourceTree: '<group>' });
const files = resources.map(([path, type]) => add('file ' + path, { isa: 'PBXFileReference', lastKnownFileType: type, name: path.split('/').pop(), path, sourceTree: '<group>' }));
const resourceFiles = resources.map(([path], i) => add('build ' + path, { isa: 'PBXBuildFile', fileRef: files[i] }));
const app = add('product app', { isa: 'PBXFileReference', explicitFileType: 'wrapper.application', includeInIndex: 0, path: 'GrandTestament.app', sourceTree: 'BUILT_PRODUCTS_DIR' });
const tests = add('product tests', { isa: 'PBXFileReference', explicitFileType: 'wrapper.cfbundle', includeInIndex: 0, path: 'GrandTestamentUITests.xctest', sourceTree: 'BUILT_PRODUCTS_DIR' });
const appFolder = add('folder App', { isa: 'PBXFileSystemSynchronizedRootGroup', path: 'App', sourceTree: '<group>' });
const testFolder = add('folder UITests', { isa: 'PBXFileSystemSynchronizedRootGroup', path: 'UITests', sourceTree: '<group>' });
const products = add('group Products', { isa: 'PBXGroup', children: [app, tests], name: 'Products', sourceTree: '<group>' });
const shared = add('group Resources', { isa: 'PBXGroup', children: files, name: 'Recursos compartilhados', sourceTree: '<group>' });
const main = add('group main', { isa: 'PBXGroup', children: [config, appFolder, testFolder, shared, products], sourceTree: '<group>' });
const core = add('package GTACore', { isa: 'XCLocalSwiftPackageReference', relativePath: 'GTACore' });
const product = add('dependency GTACore', { isa: 'XCSwiftPackageProductDependency', productName: 'GTACore' });
const linked = add('build GTACore', { isa: 'PBXBuildFile', productRef: product });
const phase = (isa, name, list) => add(name, { isa, buildActionMask: 2147483647, files: list, runOnlyForDeploymentPostprocessing: 0 });
const project = id('project'), target = id('target app');
// Git does not have the private models, and without them the game does not open. An archive is made to be sent, so it must have them all.
// The play button with an iPhone only warns: the world without the hero still opens for who has no models (-diagnostico-sem-heroi).
// Xcode runs the script in a sandbox that reads nothing in this folder but the declared inputs: every model is one.
const guard = add('app guard', {
  isa: 'PBXShellScriptBuildPhase', name: 'Conferir modelos privados', buildActionMask: 2147483647, files: [],
  inputPaths: Object.keys(models).map(f => '$(SRCROOT)/PrivateAssets/' + f), outputPaths: [],
  alwaysOutOfDate: 1, runOnlyForDeploymentPostprocessing: 0, shellPath: '/bin/sh',
  shellScript: `[ "$ACTION" = install ] || { [ "$PLATFORM_NAME" = iphoneos ] && [ "$CODE_SIGNING_ALLOWED" != NO ]; } || exit 0
if shasum -a 256 -c - <<LISTA
${Object.entries(models).map(([f, m]) => m.sha256 + '  $SRCROOT/PrivateAssets/' + f).join('\n')}
LISTA
then exit 0; fi
if [ "$ACTION" != install ]; then
  echo 'warning: Falta um modelo privado em ios/PrivateAssets, ou ele é de outra versão. O jogo pode não abrir no iPhone. Rode ios/tools/preparar-mac.sh, que diz qual é.'
  exit 0
fi
echo 'error: Faltam modelos privados em ios/PrivateAssets, ou eles não são os registrados em ios/Dados. Sem eles o jogo não abre.'
exit 1
`,
});

const common = {
  CODE_SIGN_STYLE: 'Automatic', CURRENT_PROJECT_VERSION: 1, MARKETING_VERSION: '0.1.0', GENERATE_INFOPLIST_FILE: 'YES',
  SWIFT_VERSION: '5.0', TARGETED_DEVICE_FAMILY: 1, PRODUCT_NAME: '$(TARGET_NAME)', SWIFT_EMIT_LOC_STRINGS: 'NO',
};
add('target app', {
  isa: 'PBXNativeTarget', name: 'GrandTestament', productName: 'GrandTestament', productType: 'com.apple.product-type.application', productReference: app,
  buildConfigurationList: settings('app', (debug, store) => ({
    // Who plays on the own phone with a free account needs another name: SUFIXO in Equipe.xcconfig, never in what goes to the store.
    ...common, PRODUCT_BUNDLE_IDENTIFIER: 'app.grandtestament.adventure' + (store ? '' : '$(SUFIXO)'), INFOPLIST_KEY_CFBundleDisplayName: 'Grand Testament',
    ASSETCATALOG_COMPILER_APPICON_NAME: 'AppIcon',
    // The check of the private models reads their folder.
    ENABLE_USER_SCRIPT_SANDBOXING: 'NO',
    // The only cryptography is SHA-256, to check its own files. The app has no network code.
    INFOPLIST_KEY_ITSAppUsesNonExemptEncryption: 'NO',
    INFOPLIST_KEY_LSApplicationCategoryType: 'public.app-category.adventure-games', INFOPLIST_KEY_UILaunchScreen_Generation: 'YES',
    INFOPLIST_KEY_UIApplicationSceneManifest_Generation: 'YES', INFOPLIST_KEY_UIStatusBarHidden: 'YES', INFOPLIST_KEY_UIRequiresFullScreen: 'YES',
    INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone: 'UIInterfaceOrientationPortrait UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight',
    LD_RUNPATH_SEARCH_PATHS: ['$(inherited)', '@executable_path/Frameworks'],
  })),
  buildPhases: [guard, phase('PBXSourcesBuildPhase', 'app sources', []), phase('PBXFrameworksBuildPhase', 'app frameworks', [linked]), phase('PBXResourcesBuildPhase', 'app resources', resourceFiles)],
  buildRules: [], dependencies: [], fileSystemSynchronizedGroups: [appFolder], packageProductDependencies: [product],
});
const proxy = add('proxy', { isa: 'PBXContainerItemProxy', containerPortal: project, proxyType: 1, remoteGlobalIDString: target, remoteInfo: 'GrandTestament' });
const testTarget = add('target tests', {
  isa: 'PBXNativeTarget', name: 'GrandTestamentUITests', productName: 'GrandTestamentUITests', productType: 'com.apple.product-type.bundle.ui-testing', productReference: tests,
  buildConfigurationList: settings('tests', () => ({ ...common, PRODUCT_BUNDLE_IDENTIFIER: 'app.grandtestament.adventure.uitests', TEST_TARGET_NAME: 'GrandTestament' })),
  buildPhases: [phase('PBXSourcesBuildPhase', 'test sources', []), phase('PBXFrameworksBuildPhase', 'test frameworks', []), phase('PBXResourcesBuildPhase', 'test resources', [])],
  buildRules: [], fileSystemSynchronizedGroups: [testFolder],
  dependencies: [add('test dependency', { isa: 'PBXTargetDependency', target, targetProxy: proxy })],
});
add('project', {
  isa: 'PBXProject', attributes: { BuildIndependentTargetsInParallel: 1, LastSwiftUpdateCheck: 2600, LastUpgradeCheck: 2600, TargetAttributes: { [testTarget]: { TestTargetID: target } } },
  buildConfigurationList: settings('project', (debug, store) => ({
    ALWAYS_SEARCH_USER_PATHS: 'NO', CLANG_ENABLE_MODULES: 'YES', ENABLE_USER_SCRIPT_SANDBOXING: 'YES', IPHONEOS_DEPLOYMENT_TARGET: '17.0', SDKROOT: 'iphoneos',
    SUPPORTED_PLATFORMS: 'iphoneos iphonesimulator', SUPPORTS_MACCATALYST: 'NO', MTL_FAST_MATH: 'YES',
    ...(debug
      ? { ENABLE_TESTABILITY: 'YES', ONLY_ACTIVE_ARCH: 'YES', DEBUG_INFORMATION_FORMAT: 'dwarf', MTL_ENABLE_DEBUG_INFO: 'INCLUDE_SOURCE', SWIFT_ACTIVE_COMPILATION_CONDITIONS: 'DEBUG', SWIFT_OPTIMIZATION_LEVEL: '-Onone' }
      : { DEBUG_INFORMATION_FORMAT: 'dwarf-with-dsym', MTL_ENABLE_DEBUG_INFO: 'NO', SWIFT_COMPILATION_MODE: 'wholemodule', VALIDATE_PRODUCT: 'YES', ...(store && { SWIFT_ACTIVE_COMPILATION_CONDITIONS: store }) }),
  }), config),
  developmentRegion: 'pt-BR', hasScannedForEncodings: 0, knownRegions: ['pt-BR', 'Base'], mainGroup: main, minimizedProjectReferenceProxies: 1,
  packageReferences: [core], preferredProjectObjectVersion: 77, productRefGroup: products, projectDirPath: '', projectRoot: '', targets: [target, testTarget],
});

const pbxproj = '// !$*UTF8*$!\n{\n\tarchiveVersion = 1;\n\tclasses = {\n\t};\n\tobjectVersion = 77;\n\tobjects = {\n'
  + Object.keys(objects).sort((a, b) => objects[a].isa.localeCompare(objects[b].isa) || (a < b ? -1 : 1)).map(k => `\t\t${k} = ${write(objects[k])};\n`).join('')
  + `\t};\n\trootObject = ${project};\n}\n`;

const reference = (blueprint, name, file) => `<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="${blueprint}" BuildableName="${file}" BlueprintName="${name}" ReferencedContainer="container:GrandTestament.xcodeproj"/>`;
const appReference = reference(target, 'GrandTestament', 'GrandTestament.app');
const scheme = `<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="2600" version="1.7">
  <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES">
    <BuildActionEntries>
      <BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">
        ${appReference}
      </BuildActionEntry>
    </BuildActionEntries>
  </BuildAction>
  <TestAction buildConfiguration="Release" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES">
    <Testables>
      <TestableReference skipped="NO">
        ${reference(testTarget, 'GrandTestamentUITests', 'GrandTestamentUITests.xctest')}
      </TestableReference>
    </Testables>
  </TestAction>
  <LaunchAction buildConfiguration="Release" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" debugServiceExtension="internal" allowLocationSimulation="NO">
    <BuildableProductRunnable runnableDebuggingMode="0">
      ${appReference}
    </BuildableProductRunnable>
    <CommandLineArguments>
      <CommandLineArgument argument="-medir" isEnabled="NO"/>
      <CommandLineArgument argument="-diagnostico-sem-heroi" isEnabled="NO"/>
    </CommandLineArguments>
  </LaunchAction>
  <ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" savedToolIdentifier="" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES">
    <BuildableProductRunnable runnableDebuggingMode="0">
      ${appReference}
    </BuildableProductRunnable>
  </ProfileAction>
  <AnalyzeAction buildConfiguration="Debug"/>
  <ArchiveAction buildConfiguration="Loja" revealArchiveInOrganizer="YES"/>
</Scheme>
`;
const workspace = `<?xml version="1.0" encoding="UTF-8"?>
<Workspace version="1.0">
  <FileRef location="self:"/>
</Workspace>
`;

for (const [path, text] of [['project.pbxproj', pbxproj], ['project.xcworkspace/contents.xcworkspacedata', workspace], ['xcshareddata/xcschemes/GrandTestament.xcscheme', scheme]]) {
  const file = join(ios, 'GrandTestament.xcodeproj', path);
  if (process.argv.includes('--conferir')) {
    if (!existsSync(file) || readFileSync(file, 'utf8').replace(/\r\n/g, '\n') !== text) { console.error('Desatualizado: ' + path); process.exitCode = 1; }
  } else { mkdirSync(dirname(file), { recursive: true }); writeFileSync(file, text); }
}
if (!process.exitCode) console.log('GrandTestament.xcodeproj ' + (process.argv.includes('--conferir') ? 'confere.' : 'gerado.'));
