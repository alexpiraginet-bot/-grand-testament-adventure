// Lets the original browser modules run in Node: site files, image headers and the few browser globals they touch.
import {createHash} from 'node:crypto';
import {existsSync, readFileSync} from 'node:fs';
import {registerHooks} from 'node:module';

export const root = new URL('../../../', import.meta.url);
globalThis.__env = {BASE_URL: '/', DEV: false, PROD: true, MODE: 'production'};
registerHooks({
  resolve: (name, context, next) => /\.css$/.test(name) ? {url: 'data:text/javascript,', shortCircuit: true} : next(name, context),
  load(url, context, next) {
    if (url.startsWith('file:') && url.endsWith('.json')) return next(url, {...context, format: 'json', importAttributes: {type: 'json'}});
    const loaded = next(url, context);
    const text = /\/src\/.*\.ts$/.test(url) && loaded.source?.toString();
    return text && text.includes('import.meta.env') ? {...loaded, source: text.replaceAll('import.meta.env', 'globalThis.__env')} : loaded;
  },
});

const files = new Map(), key = bytes => createHash('sha256').update(bytes).digest('hex');
export function publicFile(url) {
  const path = String(url).replace(/^(\.?\/)+/, '').split(/[?#]/)[0], file = new URL('public/' + path, root);
  if (!existsSync(file)) return null;
  const bytes = readFileSync(file);
  files.set(key(bytes), path);
  return {path, bytes};
}
const realFetch = globalThis.fetch;
globalThis.fetch = async (url, options) => {
  if (/^https?:/.test(String(url))) return realFetch(url, options);
  const file = publicFile(url);
  return file ? new Response(file.bytes, {headers: {'content-length': String(file.bytes.length)}}) : new Response(null, {status: 404});
};
const {encodedImageSize} = await import(new URL('src/asset-loading.ts', root).href);
/** Stands for a decoded picture: only its size and where the site keeps the file. */
export const picture = (bytes, path) => ({...encodedImageSize(new Uint8Array(bytes)), path, close() {}});
globalThis.createImageBitmap = async (blob, options) => {
  const bytes = new Uint8Array(await blob.arrayBuffer()), path = files.get(key(bytes));
  if (!path) throw Error('Picture without a file on the site');
  return {...picture(bytes, path), flipped: options?.imageOrientation === 'flipY'};
};
// The plants only ask for their pictures when there is a page.
globalThis.document ??= {};
export const THREE = await import('three/webgpu');
for (const type of [THREE.TextureLoader, THREE.ImageLoader]) {
  type.prototype.loadAsync = async function (url) {
    const file = publicFile(url);
    if (!file) throw Error('Missing ' + url);
    const image = picture(file.bytes, file.path);
    if (type === THREE.ImageLoader) return image;
    const texture = new THREE.Texture(image);
    texture.needsUpdate = true;
    return texture;
  };
}
