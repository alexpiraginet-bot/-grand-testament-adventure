// A picture of the relief, to look at: node ios/tools/mundo/ver.mjs OUT.png [x0 z0 side pixels]
import {readFileSync, writeFileSync} from 'node:fs';
import {png} from './png.mjs';
import {shade} from './carta.mjs';
const [target, x0 = -30720, z0 = -30720, side = 61440, size = 1280] = process.argv.slice(2).map((v, i) => i ? +v : v);
writeFileSync(target, png(size, size, shade(readFileSync(new URL('../../Dados/mundo.bin', import.meta.url)), x0, z0, side, size)));
