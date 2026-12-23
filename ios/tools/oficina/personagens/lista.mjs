// Lista dos modelos privados prontos: bytes, SHA-256, vértices, triângulos, juntas e clipes. Só números, nenhuma malha.
// node ios/tools/oficina/personagens/lista.mjs [PASTA]   →   PASTA/lista.json
import { createHash } from 'node:crypto'
import { readFileSync, readdirSync, writeFileSync } from 'node:fs'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'

const folder = process.argv[2] ?? join(dirname(fileURLToPath(import.meta.url)), '../../../oficina-privada/novo'), out = {}
for (const file of readdirSync(folder).filter(f => f.endsWith('.glb')).sort()) {
  const data = readFileSync(join(folder, file)), doc = JSON.parse(data.subarray(20, 20 + data.readUInt32LE(12))), part = doc.meshes[0].primitives[0], binary = 28 + data.readUInt32LE(12)
  const images = doc.images.map(i => { const v = doc.bufferViews[i.bufferView]; return { nome: i.name, tipo: i.mimeType, bytes: v.byteLength, lado: side(data.subarray(binary + (v.byteOffset ?? 0), binary + (v.byteOffset ?? 0) + v.byteLength)) } })
  out[file] = {
    bytes: data.length, sha256: createHash('sha256').update(data).digest('hex'), vertices: doc.accessors[part.attributes.POSITION].count, triangulos: doc.accessors[part.indices].count / 3,
    juntas: doc.skins[0].joints.length, clipes: Object.fromEntries((doc.animations ?? []).map(a => [a.name, +Math.max(...a.samplers.map(s => doc.accessors[s.input].max[0])).toFixed(4)])), mapas: images,
  }
}
writeFileSync(join(folder, 'lista.json'), JSON.stringify(out, null, 1) + '\n')
for (const [k, v] of Object.entries(out)) console.log(k, v.vertices, 'v', v.triangulos, 't', v.juntas, 'j', Object.keys(v.clipes).join(','), v.bytes, 'bytes', v.sha256.slice(0, 12), v.mapas.map(m => m.lado).join('/'))

/** Width of a WebP picture. */
function side(b) {
  if (b.toString('latin1', 0, 4) !== 'RIFF') return null
  const kind = b.toString('latin1', 12, 16)
  return kind === 'VP8X' ? 1 + b.readUIntLE(24, 3) : kind === 'VP8L' ? 1 + (b.readUInt32LE(21) & 0x3fff) : b.readUInt16LE(26) & 0x3fff
}
