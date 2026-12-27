// node ios/tools/abertura/dados.mjs: writes ios/Dados/abertura.json from roteiro.json and the private film, with its size and SHA-256.
import { createHash } from 'node:crypto';
import { readFileSync, writeFileSync } from 'node:fs';

const at = new URL('../../', import.meta.url), url = 'PrivateAssets/abertura.mp4';
const plan = JSON.parse(readFileSync(new URL('roteiro.json', import.meta.url))), film = readFileSync(new URL(url, at));
const round = x => Math.round(x * 100) / 100;
// Each scene begins while the one before it fades.
const begin = [];
let t = 0;
for (const scene of plan.cenas) { begin.push(t); t += scene.fim - plan.passagem; }
const data = {
  filme: { url, bytes: film.length, sha256: createHash('sha256').update(film).digest('hex') }, segundos: round(t + plan.passagem), fonte: 'Bíblia Livre (BLIVRE), CC BY 4.0 BR',
  textos: plan.textos.map(x => ({ de: round(begin[x.cena] + x.de), ate: round(begin[x.cena] + x.ate), texto: x.texto, ref: x.ref })),
};
writeFileSync(new URL('Dados/abertura.json', at), JSON.stringify(data, null, 1) + '\n');
console.log(data.segundos, 's,', data.textos.length, 'textos,', data.filme.sha256);
