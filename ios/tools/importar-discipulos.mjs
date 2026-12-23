// Copies the private bodies of Simão, André, Tiago and João into ios/PrivateAssets after checking size and SHA-256 against the
// original manifests. Nothing is downloaded or published, and Git ignores that folder.
//   node ios/tools/importar-discipulos.mjs [--de PASTA_DOS_GLB]
//   node ios/tools/importar-discipulos.mjs --manifesto [--conferir]   only sizes and hashes, for the check in the app (ios/Dados/discipulos.json)
import { readFileSync } from 'node:fs';
import { keep } from './cenario/conferir.mjs';
import { bring, manifest } from './cenario/privadas.mjs';

const read = name => JSON.parse(readFileSync(new URL('../../src/data/' + name, import.meta.url), 'utf8'));
const tiers = { desktop: 'fina', mobile: 'leve' };
const version = (id, tier, p) => ({ url: p.url, bytes: p.expectedBytes, sha256: p.sha256, target: `${id}-${tiers[tier]}.glb` });
const simao = read('npc-assets.json'), cast = read('fishermen-r16.json');
const versions = [
  ...Object.entries(simao.profiles).map(([tier, p]) => version('simao', tier, p)),
  ...Object.entries(cast.actors).flatMap(([id, { profiles }]) => Object.entries(profiles).map(([tier, p]) => version(id, tier, p))),
];
if (process.argv.includes('--manifesto')) keep(new URL('../Dados/discipulos.json', import.meta.url), manifest(versions));
else bring(versions);
