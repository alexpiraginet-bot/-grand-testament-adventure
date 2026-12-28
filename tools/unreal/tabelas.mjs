// The data of the game as data tables of Unreal: one JSON file for each table, and Tabelas.h with the row structs they need, both from the lists below.
// A field in ios/Dados that these lists do not know is an error: nothing is dropped in silence.
//   node tools/unreal/tabelas.mjs --ios PASTA --saida PASTA [--jogo PASTA] [--cabecalho ARQUIVO.h] [--linhas N]
// --ios: the folder ios/ of the game, which lives in the branch claude/ios-nativo-swift-250a68; without it, the ios/ beside tools/. --jogo: the folder with what WorldForUnrealTests and GesturesForUnrealTests wrote (obstaculos.json, portas.json ..., gestos.json). Without it those tables are not written. --linhas: only the first N rows of each table, as in exemplos/.
// Places: x east, z south, metres -> X = x*100, Y = z*100, Z = y*100 (0 where only the ground knows it: ask the terrain).
// Rumo: degrees clockwise from north, as in the game. It is the Yaw of a mesh whose front is -Y ("frente" 0 of the bridge); of an arrow along +X it is Rumo - 90.
// Yaw of a box or a thing that the game has turned by `rot` about its upright axis: -rot, with its x along X and its z along Y. Turns: FQuat(-x, -z, -y, w), as in Placings.cpp.
import { existsSync, mkdirSync, readFileSync, readdirSync, writeFileSync } from 'node:fs';
import { basename, dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const args = process.argv.slice(2), arg = name => { const i = args.indexOf('--' + name); return i < 0 ? undefined : resolve(args[i + 1]); };
const here = dirname(fileURLToPath(import.meta.url)), data = join(arg('ios') ?? join(here, '../../ios'), 'Dados'), out = arg('saida'), header = arg('cabecalho'), game = arg('jogo'), most = args.includes('--linhas') ? +args[args.indexOf('--linhas') + 1] : Infinity;
if (!out && !header) throw new Error('Falta --saida PASTA ou --cabecalho ARQUIVO.h'); if (!(most > 0)) throw new Error('--linhas pede um número'); if (!existsSync(data)) throw new Error(`Não há dados do jogo em ${data}. Use --ios com a pasta ios/ do ramo claude/ios-nativo-swift-250a68`);
const read = path => JSON.parse(readFileSync(join(data, path), 'utf8')), folder = path => readdirSync(join(data, path)).filter(f => f.endsWith('.json')).sort();

// Row structs: field: [type, words]. S text, N name, I whole number, F number, B yes or no, V place, T text shown to the player; [..] a list.
const cpp = { S: 'FString', T: 'FText', N: 'FName', I: 'int32', F: 'float', B: 'bool', V: 'FVector', Q: 'FQuat' }, zero = { S: '', T: '', N: 'None', I: 0, F: 0, B: false, V: { X: 0, Y: 0, Z: 0 }, Q: { X: 0, Y: 0, Z: 0, W: 1 } };
const start = { I: ' = 0', F: ' = 0.f', B: ' = false', V: ' = FVector::ZeroVector', Q: ' = FQuat::Identity' };
const tables = {
  Missoes: ['One mission.', { Ordem: ['F', 'Place in the list; 7.5 stands between 7 and 8'], Titulo: ['T', ''], Passagem: ['T', 'Shown reference'], Lugar: ['T', ''], Resumo: ['T', ''], bCura: ['B', 'Somebody is healed or freed'],
    Hora: ['N', 'Hour at the start'], Tempo: ['N', 'Weather at the start'], Inicio: ['V', 'Where he stands at the start'], Rumo: ['F', 'Degrees clockwise from north'], FimTexto: ['T', 'Words of the end'],
    FimVersiculo: ['N', 'Row of Versiculos'], FimTrecho: ['T', 'Part of the verse that is shown; empty is all of it'], Passos: ['I', 'How many steps']  }],
  Lugares: ['A named place of a mission.', { Missao: ['N', ''], Lugar: ['N', ''], Local: ['V', ''], bTemAltura: ['B', 'Z is given. Otherwise ask the ground'] }],
  Passos: ['One step of a mission, in order.', { Missao: ['N', ''], Ordem: ['I', '0 is the first'], Id: ['N', ''], Tipo: ['N', 'What ends it: see the plan'], Objetivo: ['T', ''], Detalhe: ['T', ''], Quem: ['N', 'Person of the cast'],
    Ate: ['N', 'Place or person to reach'], Raio: ['F', 'Metres round it'], Passo: ['F', 'Metres a second of whom he goes with'], Discipulos: ['[N]', 'Who comes along'], bTrocaDiscipulos: ['B', 'The list above counts, also when it is empty'],
    Gesto: ['N', ''], Parte: ['N', 'Part of the body'], Botao: ['T', 'Words on the button'], Segundos: ['F', 'How long it is held'], Coisa: ['N', 'What he carries'], De: ['N', 'Where he takes it'], Hora: ['N', 'Changes the hour'],
    Tempo: ['N', 'Changes the weather'], Limite: ['F', 'Seconds until it fails and begins again'], Falhou: ['T', 'Words when it failed'], FicaPostura: ['N', 'How the one of Quem stays'], FicaBracos: ['N', ''], FicaOlha: ['N', ''],
    FicaTremor: ['F', 'Below 0: not said'], bFicaCajado: ['B', ''] }],
  Falas: ['What is said, in order. Moment says when.', { Missao: ['N', ''], Passo: ['N', 'Id of the step; None before the first'], Momento: ['N', 'abertura, falas, depois, opcao or alvo'], De: ['N', 'Id of the choice, or the person'], Ordem: ['I', ''],
    Voz: ['N', 'Who speaks; None is the teller'], Texto: ['T', 'Literal verse, or words of the game'], bBiblia: ['B', 'Literal quotation'], Rotulo: ['T', 'The label that must stand beside it'], Versiculo: ['N', 'Row of Versiculos'] }],
  Elenco: ['Who or what stands in the picture of a step.', { Missao: ['N', ''], Passo: ['N', ''], Ordem: ['I', ''], Nome: ['N', ''], Rotulo: ['T', 'As the player reads it'], Figura: ['[N]', 'Rows of Pessoas, one of them'], Cor: ['I', 'Colour of the clothes; -1 not said'],
    Em: ['N', 'Place'], De: ['N', 'Comes from there'], Olha: ['N', 'Looks at: ele is Jesus'], bTemRumo: ['B', ''], Rumo: ['F', ''], Postura: ['S', 'name, or name:height in metres'], Altura: ['F', 'Metres; 0 not said'], Bracos: ['N', ''],
    Grupo: ['N', 'A group of so many round that place'], Quantos: ['I', ''], Elenco: ['I', 'Seed of the group'], Raio: ['F', ''], Aberto: ['F', 'Degrees of the circle that stay open'], Andar: ['F', 'Metres a second'], Ordenado: ['N', 'How a group stands'],
    bSai: ['B', 'Leaves the picture'], Tremor: ['F', 'Below 0: not said'], Lampada: ['N', ''], bCajado: ['B', ''], Maca: ['N', 'A litter'], Doente: ['N', 'Who lies on it'] }],
  Opcoes: ['A choice within a step.', { Missao: ['N', ''], Passo: ['N', ''], Ordem: ['I', ''], Id: ['N', ''], Botao: ['T', ''], bSegue: ['B', 'False: he stays at the choice'] }],
  Alvos: ['One of several people whom a step wants him to go to.', { Missao: ['N', ''], Passo: ['N', ''], Ordem: ['I', ''], Quem: ['N', ''], Botao: ['T', ''], Gesto: ['N', ''], Parte: ['N', ''], Segundos: ['F', ''], FicaEm: ['N', ''], bFicaSai: ['B', ''],
    FicaPasso: ['F', ''], FicaPostura: ['N', ''], FicaBracos: ['N', ''], FicaOlha: ['N', ''], bFicaCajado: ['B', ''], FicaTremor: ['F', 'Below 0: not said'] }],
  Permanece: ['Who stays in the world after a mission.', { Missao: ['N', ''], Ordem: ['I', ''], Nome: ['N', ''], Rotulo: ['T', ''], Figura: ['[N]', ''], Cor: ['I', ''], Em: ['N', ''], bTemRumo: ['B', ''], Rumo: ['F', ''], Olha: ['N', ''], Fala: ['T', 'Words of the game'],
    bNoite: ['B', 'Only at night'], Altura: ['F', ''], bCajado: ['B', ''], Bracos: ['N', ''], Postura: ['S', ''], Lampada: ['N', ''] }],
  Versiculos: ['Literal text of the Bíblia Livre.', { Passagem: ['T', 'Reference of its passage'], Livro: ['N', ''], Capitulo: ['I', ''], Versiculo: ['I', ''], Rotulo: ['T', ''], Texto: ['T', ''] }],
  Abertura: ['Words over the opening film.', { De: ['F', 'Seconds'], Ate: ['F', ''], Texto: ['T', ''], Referencia: ['T', ''] }],
  Pessoas: ['A body of the street.', { Altura: ['F', 'Metres'], bHomem: ['B', ''], Ossos: ['I', ''] }],
  Vilas: ['A town.', { Titulo: ['T', ''], Local: ['V', ''], Praca: ['V', ''], Casas: ['I', ''], Ruas: ['I', ''] }],
  Marcos: ['A landmark of the region.', { Titulo: ['T', ''], Local: ['V', ''] }],
  Trilhas: ['A road between places.', { De: ['N', ''], Para: ['N', ''], Largura: ['F', 'Metres'], Pontos: ['[V]', 'Z is 0: lay it on the ground'] }],
  // From here on what the running game has: --jogo.
  Obstaculos: ['A box that stops somebody or something.', { Vila: ['N', 'Window in which it was found'], Local: ['V', 'Its middle'], Meio: ['V', 'Half of its size'], Yaw: ['F', ''], bPes: ['B', 'Stops the people who walk'], bCorpo: ['B', 'Stops the body of the hero'],
    bPano: ['B', 'Cloth of an awning: only the camera meets it'], bPoste: ['B', 'The pole of an awning, a stake'], bSemLimite: ['B', 'The game has no top or no bottom for it: 1 m under the ground and 6 m over it were put here'] }],
  Copas: ['The leaves of a tree. The camera stops before them, and nothing else does.', { Vila: ['N', ''], Local: ['V', ''], Raio: ['F', 'Metres'] }],
  Portas: ['The leaf of a front door.', { Casa: ['I', ''], Nome: ['T', ''], bDele: ['B', 'The house of Jesus'], Fechada: ['V', 'Middle of the closed leaf'], YawFechada: ['F', ''], Aberta: ['V', ''], YawAberta: ['F', ''], Meio: ['V', 'Half of its size'],
    bComecaAberta: ['B', ''] }],
  Objetos: ['A loose thing that can be pushed, lifted or dropped.', { Id: ['N', ''], Tipo: ['N', ''], Nome: ['T', ''], Local: ['V', 'Its middle'], Meio: ['V', 'Half of its size'], Yaw: ['F', ''], Massa: ['F', 'Kilogrammes'], Atrito: ['F', ''], Quique: ['F', 'Restitution'],
    Densidade: ['F', 'Kilogrammes in a cubic metre'], Empurrao: ['F', 'Share of a push that it takes'], bPreso: ['B', 'Stands until something heavy hits it'], bCarrega: ['B', 'He can carry it'], bCaixa: ['B', 'A box; the others are round'] }],
  PecasSoltas: ['One mesh of a loose thing. The bridge writes the mesh as a shape and leaves out its place.', { Trecho: ['I', 'Number of the chunk: "pecas" of vila.json gives the shape for it'], Forma: ['S', 'Its name, where it has one'], Objeto: ['N', 'Row of Objetos; None belongs to none'], Local: ['V', ''], Giro: ['Q', ''], Escala: ['V', ''],
    De: ['F', 'Drawn from this distance, in metres'], Ate: ['F', ''] }],
  Toldos: ['A cloth of the market that the wind moves.', { Forma: ['S', ''], Local: ['V', ''], Giro: ['Q', ''], Escala: ['V', ''], Ate: ['F', 'Moves up to this distance, in metres'] }],
  Bancas: ['A stall, a well or a bench.', { Id: ['I', ''], Servico: ['N', 'bakery, grains, potter, fruit, fish, well, seat'], Local: ['V', ''], Yaw: ['F', ''], bTemVendedor: ['B', ''], Vendedor: ['V', 'Z is that of the stall'], Fregues: ['V', ''], bToldo: ['B', ''], Bairro: ['N', ''] }],
  Moradores: ['Somebody of the streets, as he is when the street begins.', { Id: ['I', ''], Rotulo: ['T', 'What the player reads'], Figura: ['N', 'Row of Pessoas, or one of the ten older figures'], bSemTingir: ['B', 'In the colours of the figure'], Cor: ['I', 'Dye 0..7'], bIdoso: ['B', ''],
    bMulher: ['B', ''], Altura: ['F', 'Metres'], Corpulencia: ['F', ''], Maneira: ['N', 'How he walks'], Motivo: ['N', 'Why he is in the street'], Oficio: ['I', ''], Passo: ['F', 'Metres a second'], MaisDepressa: ['F', 'The fastest he can go'], Banca: ['I', 'Id of his stall; -1 none'],
    ConversaCom: ['I', 'Id; -1 nobody'], ViajaCom: ['I', 'Id; -1 nobody'], bPier: ['B', 'Keeps to the boards of a pier'], bVolta: ['B', 'The way is a closed loop; otherwise there and back'], Ferramenta: ['N', ''], Carga: ['N', ''], Local: ['V', ''], Rumo: ['F', ''],
    bOlha: ['B', ''], OlhaPara: ['V', 'Z is his own'], Rota: ['[V]', 'Z is 0: lay it on the ground'], NaRua: ['[F]', 'Hours at which he is out: from, to, from, to'] }],
  Gestos: ['A free gesture of the hero, as the game played it.', { Botao: ['T', ''], Clipe: ['S', 'File of the bones, 30 pictures a second'], Quadros: ['I', ''], Comeca: ['F', 'Seconds: the arms set out'], Pleno: ['F', 'The arms are there'], Solta: ['F', 'They go back'], Fim: ['F', ''] }],
};
const played = ['Obstaculos', 'Copas', 'Portas', 'Objetos', 'PecasSoltas', 'Toldos', 'Bancas', 'Moradores', 'Gestos'];

const place = (p, y) => ({ X: round(p[0] * 100), Y: round(p[1] * 100), Z: y === undefined ? 0 : round(y * 100) }), round = v => Math.round(v * 1000) / 1000;
/// Takes the fields out one by one and complains about what is left.
function open(object, where) {
  const left = new Set(Object.keys(object));
  return { take: (k, other) => { left.delete(k); return object[k] ?? other; }, has: k => { left.delete(k); return object[k] !== undefined; }, end: () => { if (left.size) throw new Error(`${where}: campos que o gerador não conhece: ${[...left].join(', ')}`); } };
}
const known = new Set(), rows = Object.fromEntries(Object.keys(tables).map(t => [t, []]));
function row(table, name, values) {
  const own = tables[table][1], out = { Name: name };
  for (const k of Object.keys(values)) if (!own[k]) throw new Error(`${table}: a linha ${name} traz ${k}, que a estrutura não tem`);
  for (const [k, [type]] of Object.entries(own)) out[k] = values[k] ?? (type[0] === '[' ? [] : zero[type]);
  if (known.has(table + ' ' + name)) throw new Error(`${table}: ${name} aparece duas vezes`);
  known.add(table + ' ' + name);
  rows[table].push(out);
}

const books = { Mark: 'Marcos', Matt: 'Mateus', Luke: 'Lucas', John: 'João' }, verses = new Map(), id = v => v?.replaceAll('.', '_');
for (const f of folder('missoes/textos')) {
  const t = open(read('missoes/textos/' + f), f), passage = t.take('ref_pt');
  for (const [key, text] of Object.entries(t.take('versiculos'))) {
    if (verses.has(key)) { if (verses.get(key) !== text) throw new Error(`${f}: ${key} difere entre missões`); continue; }
    const [book, chapter, verse] = key.split('.');
    if (!books[book]) throw new Error(`${f}: livro ${book}`);
    verses.set(key, text);
    row('Versiculos', id(key), { Passagem: passage, Livro: books[book], Capitulo: +chapter, Versiculo: +verse, Rotulo: `Bíblia Livre · ${books[book]} ${chapter}:${verse}`, Texto: text });
  }
}
const stripped = s => s.replace(/\s+/g, ' ').trim();
function words(list, mission, step, moment, from, first = 0) {
  (list ?? []).forEach((w, i) => {
    const o = open(w, `${mission} ${step} ${moment}`), key = o.take('versiculo'), part = o.take('trecho'), told = o.take('narrativa'), voice = o.take('voz');
    o.end();
    if (!key === !told) throw new Error(`${mission} ${step}: uma fala precisa de versículo ou de narrativa, e só de um deles`);
    if (key && !verses.has(key)) throw new Error(`${mission} ${step}: ${key} não está nos textos`);
    if (part && !stripped(verses.get(key)).includes(stripped(part))) throw new Error(`${mission} ${step}: o trecho não é literal em ${key}`);
    const [book, chapter, verse] = key?.split('.') ?? [];
    row('Falas', [mission, step ?? 'inicio', moment, from, first + i].filter(x => x !== undefined).join('__'), { Missao: mission, Passo: step ?? 'None', Momento: moment, De: from ?? 'None', Ordem: first + i, Voz: voice ?? 'None', Texto: told ?? part ?? verses.get(key),
      bBiblia: !!key, Rotulo: key ? `Bíblia Livre · ${books[book]} ${chapter}:${verse}` : 'Narrativa do jogo', Versiculo: id(key) ?? 'None' });
  });
}
const list = v => v ?? [];
for (const f of folder('missoes')) {
  const file = read('missoes/' + f), m = open(file, f), mission = m.take('id'), begin = m.take('inicio'), end = open(m.take('fim'), f + ' fim'), steps = m.take('passos'), places = m.take('lugares');
  row('Missoes', mission, { Ordem: m.take('ordem'), Titulo: m.take('titulo'), Passagem: m.take('ref'), Lugar: m.take('lugar'), Resumo: m.take('resumo'), bCura: m.take('cura', false), Hora: m.take('hora'), Tempo: m.take('tempo'),
    Inicio: place([begin.x, begin.z]), Rumo: begin.rumo, FimTexto: end.take('texto'), FimVersiculo: id(end.take('versiculo')), FimTrecho: end.take('trecho'), Passos: steps.length });
  end.end();
  for (const [name, p] of Object.entries(places)) row('Lugares', `${mission}__${name}`, { Missao: mission, Lugar: name, Local: place(p, p[2]), bTemAltura: p.length > 2 });
  words(m.take('abertura'), mission, undefined, 'abertura');
  steps.forEach((raw, n) => {
    const s = open(raw, `${mission} passo ${n}`), step = s.take('id'), key = `${mission}__${step}`, stays = open(s.take('fica', {}), key + ' fica');
    row('Passos', key, { Missao: mission, Ordem: n, Id: step, Tipo: s.take('tipo'), Objetivo: s.take('objetivo'), Detalhe: s.take('detalhe'), Quem: s.take('quem'), Ate: s.take('ate'), Raio: s.take('raio'), Passo: s.take('passo'),
      bTrocaDiscipulos: s.has('discipulos'), Discipulos: s.take('discipulos'), Gesto: s.take('gesto'), Parte: s.take('parte'), Botao: s.take('botao'), Segundos: s.take('segundos'), Coisa: s.take('coisa'), De: s.take('de'), Hora: s.take('hora'),
      Tempo: s.take('tempo'), Limite: s.take('limite'), Falhou: s.take('falhou'), FicaPostura: stays.take('postura'), FicaBracos: stays.take('bracos'), FicaOlha: stays.take('olha'), FicaTremor: stays.take('tremor', -1), bFicaCajado: stays.take('cajado', false) });
    stays.end();
    words(s.take('falas'), mission, step, 'falas');
    words(s.take('depois'), mission, step, 'depois');
    list(s.take('quadro')).forEach((raw, i) => {
      const q = open(raw, `${key} quadro ${i}`);
      row('Elenco', `${key}__${i}`, { Missao: mission, Passo: step, Ordem: i, Nome: q.take('nome'), Rotulo: q.take('rotulo'), Figura: q.take('figura'), Cor: q.take('cor', -1), Em: q.take('em'), De: q.take('de'), Olha: q.take('olha'), bTemRumo: q.has('rumo'), Rumo: raw.rumo,
        Postura: q.take('postura'), Altura: q.take('altura'), Bracos: q.take('bracos'), Grupo: q.take('grupo'), Quantos: q.take('quantos'), Elenco: q.take('elenco'), Raio: q.take('raio'), Aberto: q.take('aberto'), Andar: q.take('passo'), Ordenado: q.take('ordem'),
        bSai: q.take('sai', false), Tremor: q.take('tremor', -1), Lampada: q.take('lampada'), bCajado: q.take('cajado', false), Maca: q.take('maca'), Doente: q.take('doente') });
      q.end();
    });
    list(s.take('opcoes')).forEach((raw, i) => {
      const o = open(raw, `${key} opção ${i}`), choice = o.take('id');
      row('Opcoes', `${key}__${choice}`, { Missao: mission, Passo: step, Ordem: i, Id: choice, Botao: o.take('botao'), bSegue: o.take('segue', true) });
      words(o.take('falas'), mission, step, 'opcao', choice);
      o.end();
    });
    list(s.take('alvos')).forEach((raw, i) => {
      const a = open(raw, `${key} alvo ${i}`), who = a.take('quem'), t = open(a.take('fica', {}), `${key} alvo ${i} fica`);
      row('Alvos', `${key}__${i}`, { Missao: mission, Passo: step, Ordem: i, Quem: who, Botao: a.take('botao'), Gesto: a.take('gesto'), Parte: a.take('parte'), Segundos: a.take('segundos'), FicaEm: t.take('em'), bFicaSai: t.take('sai', false), FicaPasso: t.take('passo'),
        FicaPostura: t.take('postura'), FicaBracos: t.take('bracos'), FicaOlha: t.take('olha'), bFicaCajado: t.take('cajado', false), FicaTremor: t.take('tremor', -1) });
      words(a.take('depois'), mission, step, 'alvo', `${who}_${i}`);
      t.end(); a.end();
    });
    s.end();
  });
  m.take('permanece').forEach((raw, i) => {
    const p = open(raw, `${mission} permanece ${i}`);
    row('Permanece', `${mission}__${i}`, { Missao: mission, Ordem: i, Nome: p.take('nome'), Rotulo: p.take('rotulo'), Figura: p.take('figura'), Cor: p.take('cor', -1), Em: p.take('em'), bTemRumo: p.has('rumo'), Rumo: raw.rumo, Olha: p.take('olha'), Fala: p.take('fala'),
      bNoite: p.take('noite', false), Altura: p.take('altura'), bCajado: p.take('cajado', false), Bracos: p.take('bracos'), Postura: p.take('postura'), Lampada: p.take('lampada') });
    p.end();
  });
  m.end();
}
read('abertura.json').textos.forEach((t, i) => row('Abertura', `texto_${i}`, { De: t.de, Ate: t.ate, Texto: t.texto, Referencia: t.ref }));
for (const p of read('pessoas.json')) row('Pessoas', p.id, { Altura: p.rig.height, bHomem: p.rig.male, Ossos: p.rig.joints.length });
const world = read('mundo.json');
for (const t of world.towns) row('Vilas', t.id, { Titulo: t.name, Local: place(t.place), Praca: place(t.square), Casas: t.lots.length, Ruas: t.streets.length });
for (const m of world.marks) row('Marcos', m.id, { Titulo: m.name, Local: place(m.at) });
for (const t of world.trails) row('Trilhas', t.id, { De: t.from, Para: t.to, Largura: t.width, Pontos: t.points.map(p => place(p)) });

if (game) {
  const got = name => JSON.parse(readFileSync(join(game, name + '.json'), 'utf8')), deg = v => round(v * 180 / Math.PI), size = (x, z, y) => ({ X: round(x * 100), Y: round(z * 100), Z: round(y * 100) });
  const point = p => size(p[0], p[2], p[1]), quat = q => ({ X: -q[0], Y: -q[2], Z: -q[1], W: q[3] }), scale = s => ({ X: s[0], Y: s[2], Z: s[1] });
  got('obstaculos').forEach((o, i) => row('Obstaculos', `o${i}`, { Vila: o.vila, Local: size(o.x, o.z, (o.base + o.topo) / 2), Meio: size(o.meio_x, o.meio_z, (o.topo - o.base) / 2), Yaw: -deg(o.rot), bPes: o.para_pes, bCorpo: o.para_corpo, bPano: o.pano, bPoste: o.poste, bSemLimite: o.sem_limite }));
  got('copas').forEach((c, i) => row('Copas', `c${i}`, { Vila: c.vila, Local: size(c.x, c.z, c.y), Raio: c.raio }));
  for (const d of got('portas')) row('Portas', `casa_${d.casa}`, { Casa: d.casa, Nome: d.nome, bDele: d.e_dele, Fechada: size(d.fechada[0], d.fechada[1], (d.base + d.topo) / 2), YawFechada: -deg(d.fechada[2]), Aberta: size(d.aberta[0], d.aberta[1], (d.base + d.topo) / 2),
    YawAberta: -deg(d.aberta[2]), Meio: size(d.meio_x, d.meio_z, (d.topo - d.base) / 2), bComecaAberta: d.comeca_aberta });
  const things = got('objetos');
  for (const o of things) row('Objetos', `objeto_${o.ligacao}`, { Id: o.id, Tipo: o.tipo, Nome: o.nome, Local: point(o.centro), Meio: point(o.meio), Yaw: -deg(o.angulo), Massa: o.massa_kg, Atrito: o.atrito, Quique: o.quique, Densidade: o.densidade, Empurrao: o.empurrao, bPreso: o.preso,
    bCarrega: o.carrega, bCaixa: o.caixa });
  got('pecas-soltas').forEach((s, i) => { if (s.ligacao > things.length) throw new Error(`peça ${i}: objeto ${s.ligacao}`); row('PecasSoltas', `p${i}`, { Trecho: s.trecho, Forma: s.forma, Objeto: s.ligacao ? `objeto_${s.ligacao}` : 'None', Local: point(s.lugar), Giro: quat(s.giro), Escala: scale(s.escala), De: s.de_m, Ate: s.ate_m }); });
  got('toldos').forEach((s, i) => row('Toldos', `toldo_${i}`, { Forma: s.forma, Local: point(s.lugar), Giro: quat(s.giro), Escala: scale(s.escala), Ate: s.ate_m }));
  for (const b of got('bancas')) row('Bancas', `banca_${b.id}`, { Id: b.id, Servico: b.servico, Local: point(b.lugar), Yaw: -deg(b.rot), bTemVendedor: b.vendedor.length > 0, Vendedor: b.vendedor.length ? place(b.vendedor, b.lugar[1]) : undefined, Fregues: place(b.fregues, b.lugar[1]), bToldo: b.toldo, Bairro: b.bairro });
  for (const m of got('moradores')) row('Moradores', `morador_${m.id}`, { Id: m.id, Rotulo: m.rotulo, Figura: m.figura || 'None', bSemTingir: m.sem_tingir, Cor: m.cor, bIdoso: m.idoso, bMulher: m.mulher, Altura: m.altura, Corpulencia: m.corpulencia, Maneira: m.maneira, Motivo: m.motivo, Oficio: m.oficio,
    Passo: m.passo, MaisDepressa: m.mais_depressa, Banca: m.banca, ConversaCom: m.conversa_com, ViajaCom: m.viaja_com, bPier: m.no_pier, bVolta: m.volta_fechada, Ferramenta: m.ferramenta || 'None', Carga: m.carga || 'None', Local: point(m.lugar), Rumo: deg(m.rumo), bOlha: m.olha_para.length > 0,
    OlhaPara: m.olha_para.length ? place(m.olha_para, m.lugar[1]) : undefined, Rota: m.rota.map(p => place(p)), NaRua: m.na_rua_h.flat() });
  for (const g of got('gestos').gestos) row('Gestos', g.gesto, { Botao: g.botao, Clipe: g.arquivo, Quadros: g.quadros, Comeca: g.marcas_s.comeca, Pleno: g.marcas_s.pleno, Solta: g.marcas_s.solta, Fim: g.marcas_s.fim });
} else for (const t of played) delete rows[t];

if (out) {
  mkdirSync(out, { recursive: true });
  for (const [t, r] of Object.entries(rows)) writeFileSync(join(out, `DT_${t}.json`), JSON.stringify(r.slice(0, most), null, 1) + '\n');
  console.log(Object.entries(rows).map(([t, r]) => `${t} ${r.length}`).join(' · '));
}
if (header) {
  const fields = ([k, [type, note]]) => {
    const isList = type[0] === '[', plain = isList ? type[1] : type;
    return `${note ? `\t/** ${note} */\n` : ''}\tUPROPERTY(EditAnywhere, BlueprintReadOnly) ${isList ? `TArray<${cpp[plain]}>` : cpp[plain]} ${k}${isList ? '' : start[plain] ?? ''};`;
  };
  writeFileSync(header, `// Written by tools/unreal/tabelas.mjs from ios/Dados. Do not edit: change the list there and run it again.
#pragma once

#include "CoreMinimal.h"
#include "Engine/DataTable.h"
#include "${basename(header, '.h')}.generated.h"

${Object.entries(tables).map(([t, [note, own]]) => `/** ${note} DT_${t}. */\nUSTRUCT(BlueprintType)\nstruct FLinha${t} : public FTableRowBase\n{\n\tGENERATED_BODY()\n\n${Object.entries(own).map(fields).join('\n')}\n};`).join('\n\n')}
`);
}
