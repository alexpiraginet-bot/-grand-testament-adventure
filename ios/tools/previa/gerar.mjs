// Turns Shaders.metal into C++ and writes a table with its functions, for raster.cpp.
//   node gerar.mjs Shaders.metal PASTA
import { readFileSync, writeFileSync } from 'node:fs';
const [, , source, folder] = process.argv, text = readFileSync(source, 'utf8').replace(/\r/g, '').replace(/\/\/.*$/gm, '');
const structs = {};
for (const [, name, body] of text.matchAll(/^struct (\w+) \{([\s\S]*?)^\};/gm)) structs[name] = [...body.matchAll(/^\s*[\w<>]+ (\w+)[^;]*\[\[flat\]\]\s*;/gm)].map(m => m[1]);
const list = [];
for (const { index, 1: stage, 2: result, 3: name, 4: args } of text.matchAll(/^(vertex|fragment) (\w+) (\w+)\(([\s\S]*?)\) \{/gm)) {
  const pass = args.split(/,(?![^\[]*\]\])(?![^<]*>)/).map(a => a.trim().replace(/\s+/g, ' ')).map(a => {
    const [, declared, mark] = a.match(/^(.*?) \[\[(.*)\]\]$/), type = declared.replace(/ ?[&*]?\w+$/, ''), kind = mark.match(/^(\w+)(?:\((\d+)\))?/);
    const plain = type.replace(/\b(constant|const|device)\b ?/g, '').trim(), pointer = /\*\w+$/.test(declared), from = stage === 'vertex' ? 'vertex' : 'fragment';
    if (kind[1] === 'buffer') return pointer ? `(const ${plain} *)d.${from}Buffers[${kind[2]}]` : `*(const ${plain} *)d.${from}Buffers[${kind[2]}]`;
    if (kind[1] === 'texture') return `[&] { ${plain} t; t.t = d.${from}Textures[${kind[2]}]; return t; }()`;
    return { vertex_id: 'id', instance_id: 'instance', stage_in: `*(const ${plain} *)in`, front_facing: 'front' }[kind[1]];
  });
  if (pass.some(p => !p)) throw Error('Argumento desconhecido em ' + name + ': ' + args);
  // `evened` takes the derivative of a derivative.
  list.push({ stage, result, name, pass, derives: /\bevened\(/.test(text.slice(index, text.indexOf('\n}', index))) ? 2 : 1 });
}
let out = 'struct Function { const char *name; int words; const int *flat; int flatCount; int derives; void (*place)(const SoftDraw &, uint, uint, float *); void (*shade)(const SoftDraw &, const float *, bool, float4 *); };\n';
// The room that raster.cpp keeps for what a vertex hands on. A larger struct would write over the stack.
out += 'enum { mostWords = 64 };\n';
for (const f of list) {
  const flat = structs[f.result] ?? [];
  if (flat.length) out += `static const int flat_${f.name}[] = { ${flat.map(m => `(int)offsetof(${f.result}, ${m}) / 4, (int)(offsetof(${f.result}, ${m}) + sizeof(${f.result}::${m}) - 1) / 4`).join(', ')} };\n`;
  if (f.stage === 'vertex') out += `static_assert(sizeof(${f.result}) <= 4 * mostWords, "${f.result} is larger than the room in raster.cpp");\n`;
  out += f.stage === 'vertex' ? `static void run_${f.name}(const SoftDraw &d, uint id, uint instance, float *out) { *(${f.result} *)out = ${f.name}(${f.pass.join(', ')}); }\n`
    : `static void run_${f.name}(const SoftDraw &d, const float *in, bool front, float4 *out) { ${f.result === 'float4' ? '*out = ' : ''}${f.name}(${f.pass.join(', ')}); }\n`;
}
out += 'static const Function functions[] = {\n' + list.map(f => f.stage === 'vertex'
  ? `  { "${f.name}", (int)sizeof(${f.result}) / 4, ${structs[f.result]?.length ? 'flat_' + f.name : 'nullptr'}, ${(structs[f.result]?.length ?? 0) * 2}, 0, run_${f.name}, nullptr },`
  : `  { "${f.name}", 0, nullptr, 0, ${f.derives}, nullptr, run_${f.name} },`).join('\n') + '\n};\nstatic const int functionCount = ' + list.length + ';\n';
const constants = [...text.matchAll(/^constant bool (\w+) \[\[function_constant\((\d)\)\]\];/gm)];
out += `static void setConstants(int bits) { ${constants.map(([, n, i]) => `${n} = bits >> ${i} & 1;`).join(' ')} }\n`;
const body = readFileSync(source, 'utf8').replace(/\r/g, '').replace('#include <metal_stdlib>', '').replace(/^using namespace metal;/m, '')
  .replace(/^constant bool (\w+) \[\[function_constant\(\d\)\]\];/gm, 'static bool $1;').replace(/\[\[[^\]]*\]\]/g, '').replace(/^(vertex|fragment) /gm, 'static ');
writeFileSync(folder + '/functions.h', '#define constant const\n#define device\n#define thread\n' + body + '\n#undef constant\n#undef device\n#undef thread\n' + out);
console.log(list.length + ' funções de sombreamento');
