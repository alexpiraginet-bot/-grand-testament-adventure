// Copies the private hen and donkey into ios/PrivateAssets after checking size and SHA-256 against the original manifest.
// Nothing is downloaded or published, and Git ignores that folder.
//   node ios/tools/importar-animais.mjs [--de PASTA_DOS_GLB]
//   node ios/tools/importar-animais.mjs --manifesto [--conferir]   only sizes and hashes, for the check in the app (ios/Dados/animais.json)
import { FAUNA_ASSET_PROFILES } from '../../src/fauna-assets-manifest.ts';
import { keep } from './cenario/conferir.mjs';
import { bring, manifest } from './cenario/privadas.mjs';

const names = { chicken: 'galinha', donkey: 'jumento' };
const versions = FAUNA_ASSET_PROFILES.flatMap(({ kind, desktop, mobile }) => [[desktop, 1024], [mobile, 512]]
  .map(([asset, size]) => ({ url: asset.url, bytes: asset.expectedBytes, sha256: asset.sha256, target: `${names[kind]}-${size}.glb` })));
if (process.argv.includes('--manifesto')) keep(new URL('../Dados/animais.json', import.meta.url), manifest(versions));
else bring(versions);
