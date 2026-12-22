# Ateliê de Cafarnaum

Este diretório prepara as dez aparências adultas dos [moradores da vila](../../docs/MORADORES-R16.md)
e as seis miniaturas da bolsa. O jogo carrega as malhas e texturas já preparadas.
Cada morador em cena pode ter pose, proporções e cor de roupa próprias, mesmo quando
compartilha a aparência com outro. O herói e os [pescadores do episódio](../../docs/ELENCO.md)
seguem outro processo.

## Conferir o que está no repositório

Com Node 24 e as dependências de `npm ci`, rode na raiz do projeto.

```sh
node --test test/portraits-r16.test.ts test/portrait-charts.test.ts test/portage.test.ts
```

Os testes conferem as identidades, os tamanhos e os hashes dos arquivos, decodificam os
quatro níveis de detalhe, exercitam as articulações e verificam o contato das mãos com os
cestos. Também procuram triângulos UV sem área e saltos de textura nas duas versões mais
distantes das roupas. A inspeção visual continua importante, sobretudo nas costas e na
barra das túnicas durante a caminhada.

| Registro | O que permite conferir |
| --- | --- |
| [Entradas do ateliê](../../docs/atelier-inputs-r16.json) | SHA-256 dos estudos em PNG, pontos faciais, GLB intermediário e GLB com esqueleto. Nos estudos em dupla, registra também a prancha e o lado recortado. |
| [Catálogo do jogo](../../src/data/portraits.json) | `sourceSha256` corresponde a `intermediateSha256`. Cada malha e mapa em [residents-hd](../../public/residents-hd/) tem seu próprio tamanho e SHA-256. |
| [Inventário](../../docs/ui-r16.json) | Em `inventory.assets`, `sourceSha256` identifica o PNG do Blender e `sha256` identifica o WebP usado pela interface. |

Os estudos originais, as coordenadas faciais, os GLBs de trabalho e os modelos de geração
ficam fora do Git. Os hashes identificam uma versão específica desses arquivos. Para refazer
os mesmos personagens é preciso ter acesso aos originais correspondentes. Uma nova geração
pode mudar a topologia e exige rever as calibrações. Já a geometria das miniaturas está
inteira em [still_life.py](still_life.py).

## Da referência ao corpo vestido

O ateliê usa um estudo frontal de corpo inteiro e um retrato, criados para este projeto.
[generate.py](generate.py) envia o estudo frontal em WebP ao ComfyUI local.
O recorte após a remoção do fundo mede 1.024 × 1.024. O grafo usa Pixal3D no caminho
`pixal` e oferece `trellis` para experimentos. Na opção de resolução 2048, o valor
define a etapa de refinamento da forma. As texturas têm resoluções próprias.

O exemplo abaixo pressupõe o ComfyUI já configurado com os nós e recursos do grafo.
A pasta atual deve ser a raiz do projeto. Defina `COMFY` como o diretório de trabalho
do ComfyUI, com `input/padeira-frente.webp`, `output/` e `checks/`. Escolha um inteiro
para `SEED`. A porta padrão é 8197.

```sh
script="$PWD/tools/atelier/generate.py"
(
  cd "${COMFY:?Defina o diretório do ComfyUI}" || exit 1
  python3 "$script" padeira pixal 2048 "${SEED:?Defina a semente}"
)
```

O programa grava o grafo e o identificador da solicitação em `checks/`. Aguarde a conclusão
no ComfyUI. A saída `raw` preserva a superfície densa com cores nos vértices. A saída
`pbr` traz a malha com UVs, cor, normais e propriedades da superfície. O grafo busca
95 mil triângulos nessa etapa. A etapa seguinte lê a primeira primitiva indexada do
GLB PBR, com posições e coordenadas `TEXCOORD_0`.

## Rosto, esqueleto e materiais

Use uma área de trabalho separada das pastas públicas. Os exemplos a seguir partem dos
intermediários já selecionados para a R16. Use Python com NumPy e SciPy. Para medir um
retrato também é preciso o Face Landmarker do MediaPipe. A preparação foi conferida com
Python 3.12, NumPy 2.3.5 e SciPy 1.17.0.

- Em `$base/generated/`, guarde cada GLB PBR com o nome da versão, por exemplo
  `padeira-2048.glb`. Os sufixos identificam as versões usadas em `sculpt.py`.
- Em `$base/sources/orig/`, coloque os PNGs de retrato e seus arquivos
  `.landmarks.json`. Para medir novamente, defina `FACE_TASK` como o arquivo local
  do detector e execute `measure.py` na imagem correspondente. O script substitui o
  JSON de mesmo nome. Trabalhe numa cópia para preservar os pontos originais.
- A padeira usa `padeira-rosto.png`. O pescador é a exceção que usa
  `pescador-face.png` para a forma e a cor da face e `pescador-rosto.png` para
  amostras do cabelo. Consulte `FACES` em [sculpt.py](sculpt.py).

```sh
base="$PWD/assets-src/atelier"
python3 tools/atelier/measure.py "$FACE_TASK" "$base/sources/orig/padeira-rosto.png"
```

Cada retrato deve conter um rosto. A R16 usa 478 pontos por retrato. O ateliê registra
os olhos, o nariz, a boca e o queixo na cabeça, ajusta a profundidade e reconstrói a
região entre as têmporas. Uma malha mais densa em volta dos olhos e dos lábios recebe
as novas coordenadas de textura. A junção com a cabeça preserva a borda comum e
suaviza as normais.

Para processar o elenco completo em um shell POSIX, use os nomes abaixo na mesma sessão.
Com as fontes conferidas, é possível começar em `sculpt.py`. Para ensaiar apenas uma
aparência até a validação do GLB, use por exemplo `set -- padeira-2048`.

```sh
base="$PWD/assets-src/atelier"
set -- padeira-2048 pescador-2048 oleiro-2048 feirante-118 cordoeiro-81 \
  tecela-148 escriba-247 viajante-66 hortela-139 anciao-337
python3 tools/atelier/sculpt.py "$base" "$@" &&
python3 tools/atelier/bind.py "$base" "$@" &&
node tools/atelier/bake.mjs "$base" "$@" &&
node tools/atelier/export.mjs "$base" "$@" &&
node tools/atelier/check.mjs "$base" "$@"
```

1. [sculpt.py](sculpt.py) grava corpo, rosto, UVs e dados da junção em
   `$base/makers/<versão>/`. O eixo Y aponta para cima e +Z aponta para a frente.
2. [bind.py](bind.py) converte as proporções em metros, alinha tornozelos e tronco e
   cria 31 articulações. A barra da túnica tem pivôs dianteiros e traseiros.
   O cálculo compartilha influências nas costuras e conserva até quatro por vértice.
3. [bake.mjs](bake.mjs) e [finish.mjs](finish.mjs) produzem `face.png` e `body.png`.
   A cor da borda vem da malha original. O ateliê prolonga os pixels das ilhas UV para
   evitar que o fundo apareça quando a textura é reduzida.
4. [export.mjs](export.mjs) grava `generated/<versão>-rig.glb` com corpo, rosto,
   materiais incorporados e sete clipes de animação. Repouso, Caminhar, Trabalhar,
   Cumprimentar, Entregar, Transportar e Conversar usam o mesmo [cálculo de pose](../../src/portrait-pose.ts)
   dos atores no jogo.
5. [check.mjs](check.mjs) chama o validador glTF e amostra 52 posições de um ciclo de
   caminhada. Confira os erros, avisos e alturas dos pés em milímetros em `report.json`
   na pasta de cada versão. As alturas são diagnósticos do ciclo em piso plano.

## Empacotar os moradores para o jogo

**Atenção à lista de versões.** [pack.mjs](pack.mjs) substitui o catálogo inteiro e
escreve em `public/residents-hd/`. Use uma cópia de trabalho e a lista completa de dez
versões acima. O empacotador lê as peças de `makers/` e os mapas do GLB PBR original.
O GLB animado serve para edição e inspeção em outras ferramentas.

```sh
test "$#" -eq 10 &&
node tools/atelier/pack.mjs "$base" "$@" &&
node --test test/portraits-r16.test.ts test/portrait-charts.test.ts test/portage.test.ts
```

O nível de retrato mantém a geometria detalhada. O arquivo de rua reúne três reduções
do corpo e do rosto. As metas do simplificador são aproximadas. Consulte `surfaces`
no catálogo para as contagens efetivas.

| Nível | Corpo em triângulos | Rosto em triângulos |
| --- | ---: | ---: |
| Rua próxima | 26.500 ou 19.500 para o cordoeiro | 5.100 |
| Rua intermediária | 7.060 | 1.230 |
| Rua distante | 1.640 | 359 |

Ao simplificar uma roupa, os vértices de um triângulo podem acabar em regiões distintas
da textura e formar uma faixa de cor. Para metas de corpo abaixo de 20 mil triângulos,
[chart.mjs](chart.mjs) busca uma ilha UV comum na malha original, verifica a área depois
da quantização e separa vértices de costura quando necessário. Na túnica do cordoeiro,
duas superfícies quase coincidem. [linen.mjs](linen.mjs) alinha as normais das dobras
e a ordem dos vértices das faces nos quatro níveis do jogo. A fenda irregular nas costas
ainda pode aparecer. Esta correção atua na iluminação e preserva a forma da túnica.

Cada aparência ocupa dois arquivos `.mesh` comprimidos com gzip e sete mapas WebP.
A [biblioteca de retratos](../../src/portrait-geometry.ts) carrega primeiro as versões
de rua. No perfil Leve, a cor do corpo mede 1.024 px por lado e o rosto 512 px.
Nos perfis Alto e Ultra, o corpo usa 2.048 e 4.096 px, respectivamente, e o rosto
usa 1.024 px. Esses dois perfis também carregam a malha de retrato, as normais de
2.048 px e o mapa de oclusão e rugosidade de 1.024 px. A [troca de detalhe](../../src/portrait-actor.ts)
entra no retrato abaixo de 4,7 m e volta à rua a partir de 5,4 m, evitando alternâncias
rápidas junto ao limite.

## Miniaturas do inventário

[still_life.py](still_life.py) constrói as seis peças, os materiais, a iluminação e
a câmera ortográfica no Blender 4.3 ou posterior. Rode na raiz do projeto.

```sh
blender -b -t 2 -P tools/atelier/still_life.py -- assets-src/atelier/icons
```

Para renderizar só alguns objetos, acrescente os nomes desejados após o diretório.
As opções são `wheat` (grãos), `water` (água), `flour` (farinha), `bread` (pão),
`figs` (figos) e `coin` (moedas). Cada render usa Cycles, AgX, 48 amostras e semente
186 para a distribuição dos elementos. A saída é um PNG RGBA de 512 × 512.

A conversão para WebP com transparência é uma etapa separada. Com os PNGs originais,
Sharp 0.35.5 e libwebp 1.6.0, este procedimento reproduziu os seis SHA-256 da R16.
O exemplo grava os WebP junto dos PNGs na área de trabalho.

```sh
node --input-type=module <<'JS'
import sharp from 'sharp'
import { readFile, writeFile } from 'node:fs/promises'
import { createHash } from 'node:crypto'
const catalog = JSON.parse(await readFile('docs/ui-r16.json'))
const sha = bytes => createHash('sha256').update(bytes).digest('hex')
for (const item of catalog.inventory.assets) {
  const path = 'assets-src/atelier/icons/' + item.file.split('/').pop()
  const png = await readFile(path.replace('.webp', '.png'))
  const webp = await sharp(png).webp({quality: 94, effort: 5, smartSubsample: false}).toBuffer()
  console.log(path, 'PNG', sha(png) === item.sourceSha256, 'WebP', sha(webp) === item.sha256)
  await writeFile(path, webp)
}
JS
```

Confira as imagens reduzidas na tela **Bolsa** e os hashes antes de substituir
[as miniaturas](../../public/inventory/). Versões diferentes do Blender e do
codificador podem produzir outros bytes.
A [interface](../../src/journal.ts) associa cada nome à quantidade da partida e às
rotas de **Obter** e **Usar**.
