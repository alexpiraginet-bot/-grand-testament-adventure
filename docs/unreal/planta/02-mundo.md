[← Planta para Unreal](../README.md)

# 02 · O mundo

Esta parte descreve o lugar onde o jogo acontece: o relevo, as vilas, as casas, os cais, o lago, o Templo, os objetos, a água, o tempo e as horas. Ela decide as medidas, os lugares e as contas para refazer o mesmo mundo no Unreal Engine 5.9. Serve a quem vai montar o mapa, a colisão, os objetos, a água, os barcos ou o céu. A planta da vila é uma composição do jogo sobre o relevo atual do lago, não uma reconstrução histórica. As palavras que você não conhecer estão no [glossário](../glossario.md).

> **Isto é um plano.** Nenhuma etapa dele foi cumprida no Unreal ainda. Os números desta parte vêm do jogo em Swift, que existe e roda no simulador; ele ainda não rodou num iPhone físico. À parte, há um projeto de teste no Unreal, ainda não publicado; a [P00 §8](00-planta.md#8-o-que-o-unreal-já-tem) diz o que ele tinha quando a planta foi escrita.

**De onde vêm os números.** Do código do jogo em Swift, no commit público `b6f3773`, do ramo `claude/ios-nativo-swift-250a68`. Quando um documento e o código discordam, vale o código.

**Como ler os caminhos.** `G/` é `ios/GTACore/Sources/GTACore/`. `App/` é `ios/App/`. `J/` é `ios/GTACore/Sources/CJolt/`. `arquivo:linha` aponta para a linha do commit acima; `:linha` sozinho é outra linha do arquivo citado antes. Dois atalhos são do projeto Unreal, ainda não publicado: `P/` é `unreal/Ponte/Sources/GTAExport/` e `F/` é `unreal/ferramentas/`. A citação diz de onde a informação veio, mas esses arquivos ainda não podem ser abertos. "Pasta de dados" é a pasta que `F/juntar-dados.mjs` monta com todos os arquivos do app.

**Como ler as marcas.** "não encontrado" quer dizer que o código não tem a informação. "sugestão" quer dizer uma ideia para o Unreal que ninguém testou. "calculado" quer dizer que a conta foi feita aqui, com as fórmulas do código.

<details>
<summary><b>Conteúdo desta parte</b> (toque para abrir)</summary>

- [1. Regras fixas que valem nesta parte](#1-regras-fixas-que-valem-nesta-parte)
- [2. Coordenadas e conversão para o Unreal](#2-coordenadas-e-conversão-para-o-unreal)
- [3. Tamanho do mapa](#3-tamanho-do-mapa)
  - [3.1 Distâncias de desenho do app](#31-distâncias-de-desenho-do-app)
- [4. Arquivos e formatos](#4-arquivos-e-formatos)
  - [4.1 O que há em `ios/Dados` e na pasta de dados](#41-o-que-há-em-iosdados-e-na-pasta-de-dados)
  - [4.2 Registros dos arquivos JSON](#42-registros-dos-arquivos-json)
  - [4.3 `GTAC` versão 5 (`cenario.bin`, `galileia.bin`, `templo.bin`)](#43-gtac-versão-5-cenariobin-galileiabin-templobin)
  - [4.4 Formato dos lugares para o Unreal: `GTAP` versão 2](#44-formato-dos-lugares-para-o-unreal-gtap-versão-2)
- [5. Montagem do mundo](#5-montagem-do-mundo)
- [6. Cafarnaum](#6-cafarnaum)
- [7. Casas e interiores](#7-casas-e-interiores)
- [8. Casa de Jesus, sinagoga e salões](#8-casa-de-jesus-sinagoga-e-salões)
  - [8.1 A casa onde ele mora](#81-a-casa-onde-ele-mora)
  - [8.2 Sinagoga e salões (`Hall`)](#82-sinagoga-e-salões-hall)
- [9. Feira e mobília da rua](#9-feira-e-mobília-da-rua)
- [10. Região, vilas e estradas](#10-região-vilas-e-estradas)
  - [10.1 Vilas](#101-vilas)
  - [10.2 Construções grandes](#102-construções-grandes)
  - [10.3 Estradas](#103-estradas)
  - [10.4 Marcos](#104-marcos)
- [11. Cais e porto](#11-cais-e-porto)
  - [11.1 Os três píeres da vila](#111-os-três-píeres-da-vila)
  - [11.2 Os quatro portos da região](#112-os-quatro-portos-da-região)
- [12. Barcos](#12-barcos)
  - [12.1 A frota](#121-a-frota)
  - [12.2 Como o barco flutua e anda](#122-como-o-barco-flutua-e-anda)
- [13. Templo](#13-templo)
- [14. Colisão](#14-colisão)
  - [14.1 A forma](#141-a-forma)
  - [14.2 Seis grades](#142-seis-grades)
  - [14.3 Parede, poste, pano, corda e coisa solta](#143-parede-poste-pano-corda-e-coisa-solta)
  - [14.4 Nunca ficar preso](#144-nunca-ficar-preso)
  - [14.5 Degraus e chão](#145-degraus-e-chão)
  - [14.6 No Unreal hoje e sugestão](#146-no-unreal-hoje-e-sugestão)
- [15. Objetos soltos](#15-objetos-soltos)
  - [15.1 Espécies](#151-espécies)
  - [15.2 O mundo da física](#152-o-mundo-da-física)
  - [15.3 Empurrar, pegar e lançar](#153-empurrar-pegar-e-lançar)
  - [15.4 Vento nos objetos](#154-vento-nos-objetos)
  - [15.5 Objetos na água](#155-objetos-na-água)
- [16. Jarros, redes, sacos, cordas e toldos](#16-jarros-redes-sacos-cordas-e-toldos)
  - [16.1 Barro que quebra](#161-barro-que-quebra)
  - [16.2 Peças macias](#162-peças-macias)
  - [16.3 Poço](#163-poço)
- [17. Água e lago](#17-água-e-lago)
  - [17.1 A superfície](#171-a-superfície)
  - [17.2 Aparência que o app desenha](#172-aparência-que-o-app-desenha)
  - [17.3 Entrar na água, vau e nado](#173-entrar-na-água-vau-e-nado)
  - [17.4 Pegadas e poeira](#174-pegadas-e-poeira)
- [18. Vento e tempo](#18-vento-e-tempo)
  - [18.1 Um só vento](#181-um-só-vento)
  - [18.2 Tempo](#182-tempo)
  - [18.3 O que o tempo muda](#183-o-que-o-tempo-muda)
- [19. Dia e noite](#19-dia-e-noite)
  - [19.1 Relógio](#191-relógio)
  - [19.2 Sol e lua](#192-sol-e-lua)
  - [19.3 Cor e força por hora](#193-cor-e-força-por-hora)
  - [19.4 O que a hora muda](#194-o-que-a-hora-muda)
- [20. Plantas e solo](#20-plantas-e-solo)
- [21. O que o exportador já grava](#21-o-que-o-exportador-já-grava)
- [22. O que falta](#22-o-que-falta)
- [23. Ordem de construção (sugestão)](#23-ordem-de-construção-sugestão)
- [24. Lacunas e coisas conhecidas por terminar](#24-lacunas-e-coisas-conhecidas-por-terminar)

</details>

---

## 1. Regras fixas que valem nesta parte

1. **Não há parede invisível.** O terreno continua para sempre: fora do último arquivo de alturas, ele segue como espelho de si mesmo ([`G/Galilee/WiderField.swift:21-27`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/WiderField.swift#L21-L27)). Todo obstáculo é uma coisa que se vê.
2. **Não há teleporte para socorrer o jogador.** Quem fica preso sai andando, nadando ou subindo. O motor foi feito para isso ([seção 14.4](#144-nunca-ficar-preso)). O app de hoje ainda tem o botão "Voltar a lugar seguro" ([`App/MenuView.swift:138`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/MenuView.swift#L138)), que contraria a regra. Esse botão não deve passar para o Unreal.
3. **A Bíblia orienta e nunca tranca o mundo.** Nenhum lugar deste capítulo exige leitura ou missão para ser alcançado a pé.
4. **Gente feita de formas simples não entra** como substituto de alguém que falta. Uma banca sem vendedor fica sem vendedor.
5. **Só há adultos** nas ruas, nos barcos e no templo. **Deus nunca é personagem.**
6. **Jesus fica ereto e em postura de comando** também quando o mundo o obriga a um gesto: subir degrau, remar, sentar no banco, pegar um jarro. O rosto é original.
7. **Textos.** Citação é literal e leva "Bíblia Livre · referência". Texto criado leva "Narrativa do jogo". Os nomes dos barcos ([seção 12](#12-barcos)) são do jogo e não de barcos reais da época ([`G/Boats/FreeBoats.swift:8`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Boats/FreeBoats.swift#L8)).
8. **O que é incerto é dito.** O relevo além de 15,36 km não é um levantamento ([`G/Galilee/WiderField.swift:1-2`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/WiderField.swift#L1-L2)). O lugar e o desenho da sinagoga são uma escolha do jogo ([`G/Homes/Synagogue.swift:1-4`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Homes/Synagogue.swift#L1-L4)).

## 2. Coordenadas e conversão para o Unreal

O jogo usa metros: x para o leste, z para o sul, y para cima. O zero de y é a superfície do lago. O rumo 0 é o norte (menos z) e cresce no sentido do relógio.

`F/importar.py` **não tem função de coordenadas**. Ele entrega o GLB, em metros e com y para cima, ao Interchange do Unreal, que faz a troca de eixos. `F/importar-movimento.py:118` confere essa troca, e `F/mapa.py:21-23` a escreve por extenso:

| Grandeza | No jogo | No Unreal | Onde |
| --- | --- | --- | --- |
| Lugar | (x, y, z) em metros | X = x·100, Y = z·100, Z = y·100, em centímetros | `F/mapa.py:21-23` |
| Giro (quaternião) | (qx, qy, qz, qw) | (−qx, −qz, −qy, qw) | `F/mapa.py:134` |
| Escala | (sx, sy, sz) | (sx, sz, sy) | `F/mapa.py:135` |
| Norte | −z | −Y | consequência da primeira linha |
| Rumo de uma figura da ponte, com a frente em −Y | graus, relógio, 0 = norte | Yaw = rumo | [`tools/unreal/tabelas.mjs:6`](../../../tools/unreal/tabelas.mjs#L6) |
| Rumo de uma seta, câmera ou `ACharacter`, com a frente em +X | graus | Yaw = rumo − 90 | [`tools/unreal/tabelas.mjs:6`](../../../tools/unreal/tabelas.mjs#L6) |
| `rot` de casa, banca, obstáculo ou monumento (radianos) | a entrada olha para (sen rot, cos rot) em (x, z) | Yaw = −rot em graus | fórmula em [`G/WorldLayout.swift:86-96`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/WorldLayout.swift#L86-L96) |
| `yaw` de barco (radianos) | a proa é +x local e olha para (cos yaw, −sen yaw) | Yaw = −yaw em graus | [`G/Boats/SkiffPilot.swift:22`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Boats/SkiffPilot.swift#L22) |
| Direção da luz | azimute A (relógio, do norte) e altura H do sol | Rotator da `DirectionalLight`: Yaw = A + 90, Pitch = −H (calculado) | [`G/Home/DayCourse.swift:19-23`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/DayCourse.swift#L19-L23) |
| Direção do vento | (0,894; 0,447) em (x, z) | vetor (0,894; 0,447; 0), Yaw 26,6 (calculado) | [`G/Weather/Air.swift:25`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Weather/Air.swift#L25) |

Um ponto local de uma casa vai ao mundo por: x = x₀ + cos(rot)·lx + sen(rot)·lz e z = z₀ − sen(rot)·lx + cos(rot)·lz ([`G/WorldLayout.swift:86-96`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/WorldLayout.swift#L86-L96)). A entrada é o lado +lz.

Medida pelo jogo inteiro: velocidade em m/s vira cm/s (×100), aceleração em m/s² vira cm/s² (×100), massa continua em kg e tempo continua em segundos.

## 3. Tamanho do mapa

O mundo é formado por três grades de altura, uma dentro da outra. A mais fina manda na sua área.

| Camada | Lado | Grade | Passo | Unidade no arquivo | Limites no Unreal | Onde |
| --- | --- | --- | --- | --- | --- | --- |
| Vila (Cafarnaum) | 3.072 m | 257 × 257 | 12 m | centímetros | ±153.600 cm | `cafarnaum.json`; [`G/Galilee/GalileeField.swift:23`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/GalileeField.swift#L23) |
| Região do lago | 30.720 m | 1.281 × 1.281 | 24 m | decímetros | ±1.536.000 cm | [`G/Galilee/GalileeField.swift:7`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/GalileeField.swift#L7), [`:28`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/GalileeField.swift#L28) |
| Terra em volta | 61.440 m | 1.281 × 1.281 | 48 m | decímetros | ±3.072.000 cm | [`G/Galilee/WiderField.swift:6`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/WiderField.swift#L6) |
| Além disso | sem fim | espelho da terra em volta | 48 m | — | até 1.000 km, limite só numérico | [`G/Galilee/WiderField.swift:21-27`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/WiderField.swift#L21-L27); [`G/Terrain.swift:122`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Terrain.swift#L122) |

As emendas não têm degrau. A região usa os centímetros da vila nos vértices comuns e mistura as duas alturas ao longo de uma célula de 24 m ([`G/Galilee/GalileeField.swift:32-36`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/GalileeField.swift#L32-L36), [`:52-62`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/GalileeField.swift#L52-L62)). A terra em volta encontra a borda da região ao longo de 48 m ([`G/Galilee/WiderField.swift:38-43`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/WiderField.swift#L38-L43)).

| Dado do relevo da vila | Valor | Unidade | Fonte |
| --- | --- | --- | --- |
| Centro do mundo | lon 35,575; lat 32,881111 | graus | `cafarnaum.json`, `center` |
| Nível do lago | −213 | m em relação ao mar | `cafarnaum.json`, `lake_level_m` |
| Altura mínima e máxima | −9,0 e 227,6 | m em relação ao lago | `cafarnaum.json`, `relief_range_m` |
| Pontos da linha da margem | 313 | pontos | `cafarnaum.json`, `shoreline` |
| Células com água | 26.366 | vértices da grade | `cafarnaum.json`, `water_cells` |
| Fundo do lago | 0,25 m na beira, inclinação 1:14, no máximo 9 m | m | `cafarnaum.json`, `level_design.sea_bed` |

O fundo do lago é do jogo: a fonte só tem a superfície da água. As fontes do relevo são blocos públicos de terreno (SRTM/GMTED2010, ETOPO1), e os lugares vêm de dados CC BY 4.0. As duas licenças estão em `cafarnaum.json`, `sources`, e a atribuição precisa seguir com o jogo.

O chão desenhado não é a interpolação bilinear. Cada quadrado se parte em dois triângulos, pela diagonal que vai de leste-norte a oeste-sul (triângulos a, c, b e c, d, b) ([`G/HousePlacement.swift:5-26`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/HousePlacement.swift#L5-L26)). Casas, pés e objetos usam esse chão. Se o Unreal usar outra diagonal, pés e soleiras ficam fora do lugar nas encostas.

**Pontos conhecidos da vila** (`cafarnaum.json`, `points`):

| Ponto | x, z (m) | X, Y (cm) |
| --- | --- | --- |
| Início (`start`) | −9,1; 35,1 | −910; 3.510 |
| Praia (`beach`) | −12; 335 | −1.200; 33.500 |
| Simão (`simao`) | −204,5; 433,8 | −20.450; 43.380 |
| Barco de Zebedeu (`barco`) | −386,5; 551,8 | −38.650; 55.180 |
| Margem desse barco (`barco_margem`) | −368; 533,4 | −36.800; 53.340 |

### 3.1 Distâncias de desenho do app

O app não carrega o mundo por níveis. Ele desenha por distância, e todos os limites são multiplicados por `detail`.

| Qualidade | `detail` | Relva até (m) | Pedrinhas e palha até (m) | Pegadas | Poeira de passo | Gotas de chuva |
| --- | --- | --- | --- | --- | --- | --- |
| essencial | 0,6 | 8,5 | 6,5 | 0 | 0 | 1.100 |
| alto | 0,8 | 13,5 | 10 | 96 | 30 | 2.200 |
| ultra | 1 | 17 | 12,5 | 160 | 48 | 3.400 |
| máximo | 1,25 | 24 | 18 | 240 | 64 | 5.200 |

Fonte: [`G/Quality.swift:63-77`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Quality.swift#L63-L77). O terreno da região usa passos de 12, 24, 48, 96, 192 e 384 m, com anéis em 72, 216, 432, 792, 1.176, 1.632, 2.256 e 3.072 m ([`G/Galilee/GalileeLand.swift:33`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/GalileeLand.swift#L33)), em 1.584 quadrados de 768 m ([`:1-3`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/GalileeLand.swift#L1-L3)). Depois dessa área, 56 × 56 quadrados andam com o jogador ([`:4`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/GalileeLand.swift#L4)).

Sugestão: no PC o Nanite dispensa esses anéis para o que o exportador já grava. A terra em volta e o espelho sem fim precisam de outra solução ([seção 22](#22-o-que-falta)).

## 4. Arquivos e formatos

### 4.1 O que há em `ios/Dados` e na pasta de dados

| Arquivo | Bytes | O que é |
| --- | --- | --- |
| `cafarnaum.json` | 11.823 | Dados da vila: tamanho, pontos, margem, fontes |
| `cafarnaum-heights.json` | 176.312 | Alturas da vila: `{unit, n, sha256, b64}`, int16 little-endian em base64, centímetros, 257 × 257, por linhas, linha 0 = norte ([`G/Terrain.swift:30-54`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Terrain.swift#L30-L54), [`:61`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Terrain.swift#L61)) |
| `far-heights.json` | 69.304 | Morros ao longe: 161 × 161, decímetros, lado de 30.000 m (passo de 187,5 m) |
| `galilee-r17.bin` | 3.281.922 | Alturas da região: int16 little-endian sem cabeçalho, decímetros, 1.281 × 1.281 |
| `mundo.bin` | 3.281.922 | Alturas da terra em volta, mesmo formato, passo de 48 m |
| `galileia.json` | 155.226 | Cinco vilas do lago: lotes, ruas, 142 bancas |
| `mundo.json` | 181.215 | Seis vilas distantes, 30 estradas, 10 marcos |
| `galilee-roads-r17.json` | 72.562 | 33 estradas da região do lago |
| `ruas.json` | 182.234 | Obstáculos, frentes de trabalho e percursos para a gente das ruas |
| `G/Resources/objetos.json` | não medido | 1.138 objetos soltos da vila e as caixas dos três píeres |
| `cenario.bin` | 12.078.114 | Vila assada: malhas, cópias, sólidos, píeres, solo |
| `galileia.bin` | 16.020.890 | Mobília das vilas do lago e os quatro portos |
| `templo.bin` | 975.875 | Malhas do átrio do templo |
| `templo.json` | 3.459 | Passos e quantidades da cena do templo |
| `oficina/pecas.bin` e `.json` | 736.788 e 10.316 | 43 peças de oficina (toldos, sacos, rochas, muros, tenda, prensa) |
| `oficina/moveis.bin` e `.json` | 646.924 e 10.233 | Quatro peças macias com ossos (rede, toldo, saco, corda) |
| `oficina/sons.wav` e `.json` | 1.517.580 e 3.729 | Sons de contato, 24.000 Hz |
| `Materiais/*.webp` | — | 12 matérias × cor, relevo e massa |

As 12 matérias, nesta ordem, com o vão da textura em metros e a força do relevo (`F/importar.py:11-13`, iguais a [`App/Shaders.metal:583-584`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L583-L584)):

| Matéria | Vão (m) | Relevo | Matéria | Vão (m) | Relevo |
| --- | --- | --- | --- | --- | --- |
| basalto | 2,0 | 1,25 | praia | 2,4 | 1,0 |
| reboco | 2,4 | 0,8 | casco | 2,0 | 1,0 |
| terra | 3,0 | 1,0 | calcada | 3,0 | 1,0 |
| telhado | 3,0 | 1,1 | la | 0,6 | 0,8 |
| patio | 2,4 | 1,15 | cantaria | 1,2 | 1,3 |
| junco | 1,2 | 1,0 | madeira | 1,2 | 1,0 |

### 4.2 Registros dos arquivos JSON

| Registro | Campos, na ordem | Unidades |
| --- | --- | --- |
| Lote (`galileia.json`, `mundo.json`) | x, z, largura, fundo, altura, rot, variante | m, radianos |
| Banca (`galileia.json`, `stations`) | tipo, x, z, rot, y, base, toldo, distrito | m, radianos |
| Caixa (`ruas.json`, `cenario.bin`) | x, z, meia largura, meio fundo, rot, base, topo | m, radianos |
| Trecho da história (`ruas.json`, `story`) | ax, az, bx, bz, raio | m |
| Píer (`objetos.json`) | x, z, comprimento, meia largura, topo, base | m |
| Estrada | `from`, `to`, `width`, `points` | m |

`ruas.json` tem 1.053 caixas de detalhe, 72 lugares de trabalho, 15 escadotes, 1.866 troncos, 4 trechos da história, a área do ensino e o porto com 3 píeres, 78 obstáculos e 7 lamparinas.

### 4.3 `GTAC` versão 5 (`cenario.bin`, `galileia.bin`, `templo.bin`)

O cabeçalho é `GTAC` e três `u32`: tamanho do JSON, tamanho comprimido e tamanho aberto ([`G/Scenery.swift:118-137`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Scenery.swift#L118-L137)). Depois vêm o JSON, um bloco deflate sem cabeçalho e as imagens. Aberto, o bloco traz, em sequência: peças de 128 bytes, cópias de 32 bytes, vértices de 24 bytes, índices `u16`, solo com 2 bytes por texel e faces de rocha com 36 bytes cada.

| Registro | Conteúdo | Onde |
| --- | --- | --- |
| Peça | matéria, marcas, faixas de vértices, índices e cópias, caixa, vento, brilho, distância mínima e máxima, centro, raio, nome | [`G/Scenery.swift:185-206`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Scenery.swift#L185-L206) |
| Marcas da peça | 1 faz sombra, 4 balança, 16 porta, 32 cobertura do solo, 64 móvel, 128 posta pelo app | [`G/Scenery.swift:185-206`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Scenery.swift#L185-L206) |
| Vértice | lugar 3 × `u16` dentro da caixa, vento `u16`, normal octaédrica 2 × `i16`, cor 4 × `u8` ao quadrado, u e v em `f32` | [`G/Scenery.swift:87`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Scenery.swift#L87); `P/Scenery.swift:43-50` |
| Cópia | lugar 3 × `f32`, cor `u32`, quaternião 4 × `i16`, escala 3 × meia precisão, `u16` = número do objeto solto + 1 | [`G/LoosePieces.swift:6-25`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/LoosePieces.swift#L6-L25) |

| Conteúdo | `cenario.bin` | `galileia.bin` | `templo.bin` |
| --- | --- | --- | --- |
| Peças | 12.915 | 25.184 | 42 |
| Cópias | 73.325 | 86.101 | 298 |
| Vértices | 437.603 | 958.703 | 92.911 |
| Triângulos (índices ÷ 3) | 498.242 | 911.011 | 68.996 |
| Nomes, materiais, texturas | 323, 74, 38 | 148, 53, 33 | 42, 14, 11 |
| Faces de rocha da margem | 8.460 | 0 | 0 |

Listas de sólidos do `cenario.bin` ([`G/Scenery.swift:23-34`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Scenery.swift#L23-L34)):

| Lista | Quantidade | Quem encontra |
| --- | --- | --- |
| `homes` | 434 | Contorno das casas, para distribuir plantas e mobília |
| `village` | 1.025 | Todos: corpo, gente, visão e câmera |
| `trees` | 1.866 | Todos |
| `harbor` | 73 | Distribuição de plantas e mobília |
| `doors` | 434 | Vãos das portas, que ficam livres |
| `roots` | 1.866 | x, z e raio de cada raiz |
| `loose` | 632 | Caixas dos objetos soltos, que a física acrescenta |
| `bodies` | 330 | Só o corpo que anda: balcões, degraus de escada, vigas de toldo |
| `screens` | 213 | Só a câmera: toldos |
| `later` | 87 | Só a cobertura do solo: mesas e escadas |
| `stones` | 50 | Muros de pedra seca que se podem escalar |
| `story` | 4 | Percursos que a história mantém livres |

O mapa de solo gasto cobre de (−432, −176) a (176, 592), com 1.824 × 2.304 texels, isto é, 3 texels por metro. O primeiro byte é terra pisada e o segundo é o abrigo de muros e raízes ([`G/Scenery.swift:70-74`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Scenery.swift#L70-L74)).

### 4.4 Formato dos lugares para o Unreal: `GTAP` versão 2

`GTAP`, `u32` 2, `u32` número de formas. Para cada forma: `u32` número, `u32` 1 quando só acende à noite, `f32` distância máxima em metros, `u32` quantas, e para cada cópia 13 × `f32`: lugar (3), quaternião (4), escala (3), cor linear (3) (`P/Scenery.swift:73-84`). Os números são os do jogo, em metros. Quem lê faz a conversão da [seção 2](#2-coordenadas-e-conversão-para-o-unreal).

## 5. Montagem do mundo

[`G/GameSimulation.swift:5-83`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/GameSimulation.swift#L5-L83) (`struct Cafarnaum`) monta tudo nesta ordem. A ordem importa, porque cada etapa só usa o espaço que sobrou, e o sorteio usa sementes fixas (`SeededRandom`, [`G/WorldLayout.swift:60-70`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/WorldLayout.swift#L60-L70)). Trocar a ordem dos sorteios muda a vila.

1. Terreno da vila e percursos das missões, com raio de 1,35 m, passo de busca de 4 m e terreno acima de −0,35 m ([`G/WorldLayout.swift:133-149`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/WorldLayout.swift#L133-L149)).
2. Lotes: núcleo antigo (semente 611) e bairros (semente 2977).
3. Uma casa inteira por lote (`planDwelling`), e a escolha da casa de Jesus.
4. Região: alturas, estradas, vilas, bancas.
5. Mobília da rua (`Furnishing`, semente 1163), que respeita percursos, portas, pés de escada e muros escaláveis.
6. Física da vila (`VillagePhysics`), portos, muros e píeres.
7. Listas extras: só corpo, só câmera, só câmera nos píeres, folhagem.

A consequência para o Unreal é prática: o mundo não está todo em arquivo. Casas, monumentos, cascos, bancas, toldos e muros nascem desse código. `P/` roda o mesmo código e grava o resultado. Não se deve refazer a distribuição em Blueprint.

A altura do chão é a tábua do píer, quando há uma, ou a altura da física ([`G/GameSimulation.swift:76-82`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/GameSimulation.swift#L76-L82)).

## 6. Cafarnaum

A vila tem 434 casas, com números de 0 a 433.

![Planta de Cafarnaum vista de cima. As casas ficam em fileiras dos dois lados da Rua do lago, que desce do norte até a praia. No sul há três cais e barcos no Mar da Galileia. Onze círculos numerados marcam os lugares das missões e seis letras marcam praças e pátios.](../imagens/pranchas/mapa-cafarnaum.png)

*Cafarnaum no jogo: casas, bancas, árvores, cais e os lugares das missões. É uma composição sobre o relevo de hoje, não uma reconstrução histórica.*

| Núcleo | Valor | Onde |
| --- | --- | --- |
| Semente do núcleo | 611 | [`G/WorldLayout.swift:236-333`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/WorldLayout.swift#L236-L333) |
| Grade de quarteirões | 9 × 9, a cada 16 m, em torno da origem | [`G/WorldLayout.swift:236-333`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/WorldLayout.swift#L236-L333) |
| Lote: largura × fundo | 5,8–8,8 × 4,8–6,8 m | [`G/WorldLayout.swift:286-287`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/WorldLayout.swift#L286-L287) |
| Altura | 2,45–3,40 m | [`G/WorldLayout.swift:261`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/WorldLayout.swift#L261) |
| Inclinação máxima do lote | 0,26 | [`G/WorldLayout.swift:236-333`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/WorldLayout.swift#L236-L333) |
| Semente dos bairros | 2977 | `G/Districts.swift` |
| Lote dos bairros: largura × fundo × altura | 7,28–9,24 × 5,94–7,85 × 2,71–3,58 m | `G/Districts.swift` |
| Inclinação máxima nos bairros | 0,125 | `G/Districts.swift` |

**Pátios e praça** ([`G/Districts.swift:9-27`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Districts.swift#L9-L27)):

| Lugar | x, z (m) | Raio (m) | X, Y (cm) |
| --- | --- | --- | --- |
| Mercado das oliveiras | −93; 19 | 12 | −9.300; 1.900 |
| Praça do poço | 92; 47 | 12 | 9.200; 4.700 |
| Pátio dos oleiros | 2; −90 | 12 | 200; −9.000 |
| Pátio do trigo | −55; 245 | 11 | −5.500; 24.500 |
| Feira dos pescadores | −95; 305 | 11 | −9.500; 30.500 |
| Praça central dos bairros | −39; 86 | 10,8 | −3.900; 8.600 |

Há nove ruas de bairro com raio de 1,5 a 2,1 m. A praça onde começa a exploração livre fica em (−8,87; 40,656) ([`G/Galilee/GalileeRoads.swift:71`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/GalileeRoads.swift#L71)).

**Bancas assadas** (`G/Market.swift`). Os serviços são padaria, grãos, cerâmica, frutas, peixe, poço e assento. A semente é 3507. Cada pátio recebe um poço no centro e 8 bancas num raio de 6,18 m ([`:94-101`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Market.swift#L94-L101)). Ao longo da rua vem uma banca a cada 9 a 16 m.

| Peça | Medida (m) | Onde |
| --- | --- | --- |
| Área da banca | 2,78 × 2,34 | [`G/Market.swift:63`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Market.swift#L63) |
| Mesa: meias medidas e topo | 1,107 × 0,464; 0,879 | [`G/Market.swift:76-84`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Market.swift#L76-L84) |
| Postes do toldo: meia largura, lugares, topo | 0,069; ±1,236 e ±0,94; 2,44 | [`G/Market.swift:76-84`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Market.swift#L76-L84) |
| Poço: meia largura e topo da mureta | 0,832; 0,94 | [`G/Market.swift:76-84`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Market.swift#L76-L84) |
| Postes do poço | ±0,823; meia largura 0,094; topo 2,29 | [`G/Market.swift:76-84`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Market.swift#L76-L84) |
| Vendedor e comprador | −0,951 e +1,22 no eixo da frente | `G/Market.swift` |
| Desnível máximo do chão | 0,33; assento 0,185 | [`G/Market.swift:68`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Market.swift#L68) |

**Muros escaláveis.** Há 50, em `stones`. A mão alcança bordas de 0,44 a 1,6 m acima dos pés, com meia largura de pelo menos 0,40 m e meia espessura de pelo menos 0,195 m ([`G/Quay.swift:171-173`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Quay.swift#L171-L173)). O salto corrido por cima serve para muros de 0,51 a 0,825 m (`G/StoneVault.swift`).

**Escadotes para os telhados.** São 15, numa lista de casa e lado ([`G/Roofs/RoofLadder.swift:37-39`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Roofs/RoofLadder.swift#L37-L39)). Meia largura 0,385 m, raio do degrau 0,033 m, montante 0,96 m acima do telhado, parapeito 0,238 m, inclinação 0,28 ([`:20-23`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Roofs/RoofLadder.swift#L20-L23)).

## 7. Casas e interiores

Toda casa pode ser visitada. Ela tem um pátio aberto na frente e cômodos cobertos atrás. Não há tela de carregamento entre rua e casa.

| Medida | Valor | Unidade | Constante e lugar |
| --- | --- | --- | --- |
| Espessura da parede | 0,34 | m | `wallThickness`, [`G/Dwelling.swift:4`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Dwelling.swift#L4) |
| Vão da porta, largura × altura | 1,54 × 2,18 | m | `gateWidth`, `gateHeight`, [`:5-6`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Dwelling.swift#L5-L6) |
| Folha, largura × espessura | 1,495 × 0,085 | m | `leafWidth`, `leafDepth`, [`:7-8`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Dwelling.swift#L7-L8) |
| Abertura máxima da folha | π/2 | rad | `maxSwing`, [`:9`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Dwelling.swift#L9) |
| Tempo de abrir ou fechar | 0,69 | s | `doorSeconds`, [`G/VillagePhysics.swift:10`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/VillagePhysics.swift#L10) |
| Degrau: pisada × largura | 0,29 × 1,85 | m | `stepRun`, `stepWidth`, [`:10-11`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Dwelling.swift#L10-L11) |
| Espelho do degrau, no máximo | 0,182 | m | [`:163-174`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Dwelling.swift#L163-L174) |
| Degraus por casa, no máximo | 9 | — | [`:163-174`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Dwelling.swift#L163-L174) |
| Piso acima do ponto mais alto do lote | 0,045 | m | [`:87`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Dwelling.swift#L87) |
| Altura mínima da casa | 2,68 | m | [`:93`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Dwelling.swift#L93) |
| Passagem interna | 1,44 × 2,16 | m | [`:104`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Dwelling.swift#L104) |
| Janela, largura | 0,66 + (número mod 3) · 0,065 | m | [`:107`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Dwelling.swift#L107) |
| Janela, base e topo | 1,34 e 1,99 | m | [`:107`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Dwelling.swift#L107) |
| Laje dos cômodos de trás | 0,21 | m | [`:143`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Dwelling.swift#L143) |
| Cobertura do pórtico e poste | 0,16 e 0,135 | m | [`:147`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Dwelling.swift#L147), [`:149`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Dwelling.swift#L149) |

As linhas sem nome de arquivo são de `G/Dwelling.swift`.

**Plantas** ([`G/Dwelling.swift:96`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Dwelling.swift#L96)): pátio (`court`), pórtico (`portico`, com largura a partir de 6,6 m) e dupla (`twin`, com largura a partir de 7,22 m e número divisível por 3).

**Utensílios fixos** ([`G/Dwelling.swift:154-160`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Dwelling.swift#L154-L160)), com raio e altura em metros: grão e água 0,296 e 0,76; forno 0,46 e 1,04; moinho 0,36 e 0,47; lamparina 0,225 e 0,86. A esteira não tem corpo.

**Portas.** Uma porta começa aberta quando o número da casa mod 13 é 7 ([`G/VillagePhysics.swift:135`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/VillagePhysics.swift#L135)). O jogo recusa o movimento quando a folha varreria alguém e responde "afaste-se" ([`:439-446`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/VillagePhysics.swift#L439-L446)). Uma folha em movimento para e volta em vez de atravessar uma pessoa ([`:448-459`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/VillagePhysics.swift#L448-L459)).

**Interiores.** Cada casa recebe piso, bacia, panos, ervas ou bandeja, cama e prateleiras de ofício, com semente 8831 + número · 1727 ([`G/Homes/Rooms.swift:20-65`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Homes/Rooms.swift#L20-L65)). As peças aparecem a 13 m, e as de ofício a 39 m ([`:71`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Homes/Rooms.swift#L71)). Na vila e nas cinco vilas do lago os cômodos vêm assados. Nas vilas distantes quem mobília é o código do app.

**Casa como construção.** `HouseBuilder` faz paredes, fundações, cantos, cobertura, vãos, cortina, vigas, junco e barro ([`G/Homes/HouseBuilder.swift:47-417`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Homes/HouseBuilder.swift#L47-L417)). A aparência usa a semente número · 24571 + 477, e o reboco segue a lista 0,72; 0,4; 0,2; 0,56; 0,08 ([`:20`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Homes/HouseBuilder.swift#L20)). Os quarteirões têm até 5 casas em quadrados de 29 m ([`G/Homes/HouseSectors.swift:28`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Homes/HouseSectors.swift#L28)).

**Escada de pedra para o terraço** ([`G/Fair/Flights.swift:8`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Flights.swift#L8), [`:23`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Flights.swift#L23)): a cada terceira casa, largura 0,94 m, pisada 0,27 m, espelho 0,236 m, patamar 0,86 m, de 9 a 17 degraus.

## 8. Casa de Jesus, sinagoga e salões

### 8.1 A casa onde ele mora

É a casa mais próxima do ponto de início que tenha pórtico, mais de 6 m de fundo e mais de 8 m de largura ([`G/Home/HomeHouse.swift:19-21`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/HomeHouse.swift#L19-L21)). Os lugares abaixo são locais, em metros, com +z para a porta.

| Peça | Lugar (x, z) | Medida | Onde |
| --- | --- | --- | --- |
| Cama | x de 1,14 a 3,2; z −2,3 | meia largura 0,43; topo 0,45 | [`:10-15`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/HomeHouse.swift#L10-L15) |
| Onde ele fica ao levantar | 2,3; −1,53 | — | [`:10-15`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/HomeHouse.swift#L10-L15) |
| Mesa baixa | −2,35; −1,36 | não anotada aqui | [`:16`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/HomeHouse.swift#L16) |
| Arca | 3,62; −0,86 | não anotada aqui | [`:16`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/HomeHouse.swift#L16) |
| Bacia | 2,55; 0,3 | — | [`:16`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/HomeHouse.swift#L16) |
| Forno | 3,3; 0,66 | como na [seção 7](#7-casas-e-interiores) | [`:24-28`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/HomeHouse.swift#L24-L28) |
| Água | 1,62; 0,36 | como na [seção 7](#7-casas-e-interiores) | [`:24-28`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/HomeHouse.swift#L24-L28) |
| Lamparina | 3,55; −2,46 | como na [seção 7](#7-casas-e-interiores) | [`:24-28`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/HomeHouse.swift#L24-L28) |

Também há cabides e uma bancada com canga, serra, enxó, esquadro, prumo, macete e formões (`G/Home/HomeFurniture.swift`). Jarro, cesto, cesto de frutas e saco podem ser pegos ([`G/Home/HomeHouse.swift:104-111`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/HomeHouse.swift#L104-L111)). As peças assadas "Interior /", "Casa / mat" e "Casa / lamp" dessa casa são retiradas ([`:117-130`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/HomeHouse.swift#L117-L130)).

Dormir na cama passa para o dia seguinte e devolve todos os objetos ao lugar (`G/Home/NewDay.swift`).

### 8.2 Sinagoga e salões (`Hall`)

A sinagoga de Cafarnaum fica em (−62,6; 174), com rot −0,1 ([`G/Homes/Synagogue.swift:99`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Homes/Synagogue.swift#L99)), isto é, X −6.260, Y 17.400, Yaw +5,7. Os outros salões usam a mesma planta. O ensino de Marcos 1:21-22 acontece dentro dela, com as folhas da porta abertas ([`:424-426`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Homes/Synagogue.swift#L424-L426)).

![Interior da sinagoga, com pouca luz. Jesus, de perfil e em pé, olha para homens e mulheres sentados em bancos de pedra. Atrás dele há uma coluna pintada de vermelho embaixo, uma lamparina e uma janela pequena.](../imagens/jogo/05-sinagoga.jpg)

*Dentro da sinagoga, na missão "O sábado na sinagoga" (Marcos 1:21-28). Jogo do iPhone, desenhado na prévia do PC.*

| Medida | Valor (m) | Onde |
| --- | --- | --- |
| Largura × fundo externos | 14,4 × 17,2 | [`:15`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Homes/Synagogue.swift#L15) |
| Parede | 0,8 | [`:15`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Homes/Synagogue.swift#L15) |
| Largura dos degraus de entrada | 4,6 | [`:15`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Homes/Synagogue.swift#L15) |
| Meia largura da nave | 3,3 | [`:17`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Homes/Synagogue.swift#L17) |
| Altura dos lados e da nave | 4,35 e 6,2 | [`:17`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Homes/Synagogue.swift#L17) |
| Laje e arquitrave | 0,3 e 3,72 | [`:17`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Homes/Synagogue.swift#L17) |
| Porta | 2,4 × 3,05 | [`:18`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Homes/Synagogue.swift#L18) |
| Raio da coluna | 0,29 | [`:18`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Homes/Synagogue.swift#L18) |
| Colunas no eixo z | −5,1; −1,7; 1,7; 5,1 | [`:19`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Homes/Synagogue.swift#L19) |
| Bancos: topo e fundo | 0,42 até 1,0; 0,84 até 0,5 | [`:21`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Homes/Synagogue.swift#L21) |
| Espelho do degrau, no máximo | 0,175, até 9 degraus | [`:80-90`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Homes/Synagogue.swift#L80-L90) |

A chuva não entra em casa nem em salão. Só a parte coberta conta como abrigo: a frente da casa é um pátio aberto ([`G/VillagePhysics.swift:253-262`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/VillagePhysics.swift#L253-L262)).

## 9. Feira e mobília da rua

`Furnishing` põe na vila as peças que o app acrescenta às assadas. As distâncias são medidas ao longo do caminho principal, do início à praia ([`G/Fair/Furnishing.swift:51-60`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Furnishing.swift#L51-L60)).

![Jesus, de costas, diante de um poço de pedra numa feira à beira do lago. Há bancas com jarros e pães, toldos listrados, uma mulher com um cesto e barcos na água.](../imagens/jogo/02-feira-dos-pescadores.jpg)

*A Feira dos pescadores, na beira do lago. Jogo do iPhone, desenhado na prévia do PC.*

| Peça na vila | De (m) | Até (m) | A cada (m) |
| --- | --- | --- | --- |
| Panos de parede a parede | 0 | 170 | 7,5 |
| Pórticos nas casas | — | — | em 55 % das casas |
| Oliveiras | 0 | 330 | 17 |
| Bancas próximas | 4 | 112 | 3,3 |
| Trecho denso da feira | 0 | 96 | — |
| Carroças | 0 | — | 38 |
| Bancas espaçadas | 96 | 300 | 15 |
| Coisas de casa na porta | — | — | em 62 % das casas |

Em cada rua das outras vilas: panos até 90 m a cada 9; coberturas de 24 a 70 m a cada 16; árvores até 160 m a cada 21; feira densa até 60 m; bancas de 3 a 70 m a cada 6; carroças a cada 46 m ([`G/Fair/Furnishing.swift:100-105`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Furnishing.swift#L100-L105)).

| Medida | Valor (m) | Onde |
| --- | --- | --- |
| Tampo da banca | 0,864 | [`G/Fair/Fair.swift:7`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Fair.swift#L7) |
| Corredor livre | 1,12 | [`:18`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Fair.swift#L18) |
| Mesa sólida, meias medidas | 0,95 × 0,39 | [`:99`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Fair.swift#L99) |
| Postes: meia largura, lugar, topo | 0,05; ±1,1; 2,2 | [`:100`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Fair.swift#L100) |
| Vendedor e comprador | ±1,36 ao lado; 1,0 à frente | [`:91`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Fair.swift#L91), [`:102`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Fair.swift#L102) |
| Toldo vivo até; toldo parado até | 34; 190 | [`:116`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Fair.swift#L116) |
| Carroça sólida: meias medidas e topo | 0,74 × 0,88; 1,12 | [`:200-201`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Fair.swift#L200-L201) |
| Varais da carroça | 0,38 × 0,95; 0,5 | [`:200-201`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Fair.swift#L200-L201) |
| Pano sobre a rua | meia largura abaixo de 3,9; topo acima de 2,75 | [`G/Fair/Shade.swift:76-77`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Shade.swift#L76-L77) |
| Tronco de oliveira | meia largura 0,3; topo 2,4 | [`G/Fair/Shade.swift:159-168`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Shade.swift#L159-L168) |

A mercadoria some da vista à noite, e as bancas abrem entre 6,1 e 18,3 h, com até 0,4 h de diferença entre elas ([`G/Home/StreetHours.swift:18-21`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/StreetHours.swift#L18-L21)).

As peças da oficina substituem estas assadas: "Blocos da margem", "Seixos de basalto", as pedras de campo sem nome (108 índices) e os arbustos ([`G/Fair/Dressing.swift:138-142`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Dressing.swift#L138-L142)). Uma pedra ganha corpo a partir de 0,24 m de altura ([`:144-157`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Dressing.swift#L144-L157)).

**Praia.** Dois lugares de chamado: Simão e Zebedeu ([`G/Fair/Strand.swift:192-222`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Strand.swift#L192-L222)). Barcos encalhados têm corpo de 0,92 da meia medida, 0,84 da boca e topo 0,86 vezes a escala ([`:22-58`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Strand.swift#L22-L58)). O monte de rede tem 0,72 × 0,42 m e topo 0,36 ([`:91`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Strand.swift#L91)). Molhes de pedra têm 19 a 26 m de comprimento e ficam onde o fundo está entre −2,6 e 0,5 m ([`:130-178`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Strand.swift#L130-L178)).

## 10. Região, vilas e estradas

![Mapa da região em volta do Mar da Galileia, com o relevo sombreado. Cafarnaum fica ao norte do lago. Aparecem também Betsaida, Corazim, Genesaré, Magdala, Tibérias, Gergesa, Gadara, Caná, Nazaré, Daberate e Naim, ligadas por estradas.](../imagens/pranchas/mapa-regiao.png)

*A região em volta do lago, com vilas, portos e estradas do jogo. Dentro do quadro tracejado o relevo é medido; fora dele, é modelado.*

### 10.1 Vilas

A praça é o lugar onde se pode ficar em pé ([`G/Galilee/GalileeRoads.swift:73-93`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/GalileeRoads.swift#L73-L93)).

| Vila | Casas | Ruas | Praça x, z (m) | Praça X, Y (cm) | Fonte |
| --- | --- | --- | --- | --- | --- |
| Cafarnaum | 434 | 9 de bairro e os percursos | −8,87; 40,66 | −887; 4.066 | [seção 6](#6-cafarnaum) |
| Betsaida | 221 | 25 | 5.219,5; −3.252,7 | 521.950; −325.270 | `galileia.json` |
| Tibérias | 378 | 48 | −2.692,5; 11.959,6 | −269.250; 1.195.960 | `galileia.json` |
| Corazim | 214 | 29 | −1.020,7; −3.353,1 | −102.070; −335.310 | `galileia.json` |
| Magdala | 252 | 33 | −5.744,5; 6.014,1 | −574.450; 601.410 | `galileia.json` |
| Genesaré | 180 | 34 | −6.324,3; 2.287,9 | −632.430; 228.790 | `galileia.json` |
| Nazaré | 183 | 14 | −25.790; 20.180 | −2.579.000; 2.018.000 | `mundo.json` |
| Caná | 152 | 15 | −25.370; 6.770 | −2.537.000; 677.000 | `mundo.json` |
| Naim | 112 | 12 | −21.450; 27.950 | −2.145.000; 2.795.000 | `mundo.json` |
| Daberate | 107 | 8 | −19.130; 20.750 | −1.913.000; 2.075.000 | `mundo.json` |
| Gadara | 281 | 17 | 9.720; 25.000 | 972.000; 2.500.000 | `mundo.json` |
| Gergesa | 85 | 7 | 6.820; 6.290 | 682.000; 629.000 | `mundo.json` |

São 1.245 casas nas cinco vilas do lago e 920 nas seis distantes. Com Cafarnaum, são 2.599 (calculado). As cinco vilas do lago têm 142 bancas assadas: 39 assentos, 22 de frutas, 19 poços, 17 de cerâmica, 16 padarias, 16 de peixe e 13 de grãos.

Nazaré, Caná, Naim e Daberate ficam em x abaixo de −17.000 e z acima de 2.000, ou perto disso. Nessa área a pedra é calcária e clara, em vez de basalto: a cor é multiplicada por (3,6; 3,2; 2,55) ([`G/Galilee/Bedrock.swift:7-9`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/Bedrock.swift#L7-L9)).

### 10.2 Construções grandes

`Monument` tem estes tipos ([`G/Homes/Monument.swift:7`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Homes/Monument.swift#L7), [`:16-32`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Homes/Monument.swift#L16-L32)). As medidas são meia largura, meio fundo e queda de terreno aceita, em metros.

| Tipo | Medidas | Tipo | Medidas |
| --- | --- | --- | --- |
| Porta da cidade (`gate`) | 9,1; 5,0; 1,5 | Torre do cais (`tower`) | 2,5; 3,3; 1,2 |
| Salão (`hall`) | 6,6; 7,4; 1,3 | Muro inacabado com o guindaste (`works`) | 5,0; 2,95; 0,5 |
| Tanques de salga (`vats`) | 4,0; 2,7; 0,5 | Horta (`garden`) | 5,3; 3,4; 0,9 |
| Eira (`threshing`) | 5,4; 5,4; 0,7 | Vinha (`vineyard`) | 5,1; 3,1; 1,2 |
| Varais de rede (`racks`) | 3,2; 3,0; 0,5 | Casa isolada (`home`) | 4,2; 3,1; 0 |
| Guarita de campo (`watchtower`) | 2,2; 2,4; 1,0 | Túmulo (`tomb`) | 3,1; 3,2; 1,6 |
| Cais de pedra (`quay`) | 13; 2,95; 9 | | |

| Vila | O que recebe | Onde |
| --- | --- | --- |
| Tibérias | porta, salão, 2 trechos do muro inacabado (`works`) | [`G/Fair/Landmarks.swift:71-95`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Landmarks.swift#L71-L95) |
| Magdala | salão, 3 tanques, cais com torre | idem |
| Corazim | 2 eiras, trigo, 14 terraços | idem |
| Betsaida | 4 varais de rede | idem |
| Genesaré | 3 guaritas, 26 hortas e vinhas, 5 campos de trigo | idem |
| Nazaré | salão, 2 guaritas, 8 lotes, eira, 16 terraços | [`G/Fair/Countryside.swift:243-287`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Countryside.swift#L243-L287) |
| Caná | 2 guaritas, 12 lotes, eira, 9 terraços | idem |
| Naim | porta, 3 eiras, 5 lotes, 10 terraços | idem |
| Daberate | 2 eiras, 8 lotes, guarita | idem |
| Gadara | porta, salão, torre, 2 trechos de muro inacabado (`works`), 8 lotes, 8 terraços | idem |
| Gergesa | 3 varais, 4 lotes | idem |

Esses números são o que o código pede. Uma peça só é posta quando o terreno passa de 0,3 m acima do lago e cai no máximo 0,3 m sob ela ([`G/Fair/Plot.swift:99-105`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Plot.swift#L99-L105)), por isso a contagem final pode ser menor. O exportador imprime a contagem real.

### 10.3 Estradas

Há 33 estradas na região, com 3,3 a 4,8 m de largura, e 30 na terra em volta, com 2,6 m (subida do Tabor) a 4,4 m (Tibérias ao desaguadouro). O traçado das do lago só aceita terreno acima de 0,22 m e inclinação até 0,32 ([`G/Galilee/GalileeRoads.swift:264-279`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/GalileeRoads.swift#L264-L279)). Dois acessos extras ligam a praça da vila à rede, com 1,8 e 1,9 m ([`:43-67`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/GalileeRoads.swift#L43-L67)). As 30 estradas da terra em volta já estão em `DT_Trilhas.json`. As 33 da região ainda não.

A beira da estrada traz muros de pedra em peças de 2 m com topo de 0,86 m (0,5 nas pontas), rochas, tendas, carroças, poços, campos e sítios ([`G/Fair/Countryside.swift:47-142`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Countryside.swift#L47-L142)):

| Peça | Primeira | Depois, a cada |
| --- | --- | --- |
| Carroça | 60–150 m | 170–430 m |
| Acampamento | 150–350 m | 420–920 m |
| Poço | 700–2.000 m | 2.400–3.900 m |
| Campo | 300–1.000 m | 900–2.000 m |
| Sítio | 1.100–2.000 m | 2.300–4.000 m |

Onde uma estrada acaba além de 29.000 m há um pouso de caravana com até 5 tendas ([`G/Fair/Countryside.swift:213-239`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Countryside.swift#L213-L239)). Ele dá um fim visível ao caminho, sem barreira.

### 10.4 Marcos

| Marco | x, z (m) | Marco | x, z (m) |
| --- | --- | --- | --- |
| Monte Tabor | −17.248; 21.640 | Vale de Bete-Netofa | −22.904; 7.468 |
| Séforis | −27.578; 14.195 | Rio Jordão | −374; 24.028 |
| Colina de Moré | −20.099; 29.413 | Desfiladeiro do Jarmuque | 11.686; 20.696 |
| Hipos | 7.918; 11.383 | Hazor | −654; −15.139 |
| Vale de Jezreel | −27.111; 27.359 | Monte Meron | −15.145; −13.021 |

Os marcos são nomes no mapa. Não foi encontrada construção própria para eles. Também não foi encontrada água corrente no Rio Jordão.

## 11. Cais e porto

![Vista do alto: casas de pedra com telhado de barro, uma palmeira, a praia, os píeres e vários barcos à vela no lago, com montes ao fundo.](../imagens/jogo/03-lago-e-pieres.jpg)

*O lago, os píeres e os barcos, vistos por cima das casas. Jogo do iPhone, desenhado na prévia do PC.*

### 11.1 Os três píeres da vila

Eles saem da margem para o sul (+z). A primeira parte é de alvenaria e o resto são tábuas sobre estacas ([`G/Scenery.swift:46-53`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Scenery.swift#L46-L53)).

| Píer | x, z da raiz (m) | Comprimento | Meia largura | Topo | Base |
| --- | --- | --- | --- | --- | --- |
| Oeste | −3,65; 330,5 | 30 | 1,49 | 0,61 | 0,1635 |
| Centro | 24,52; 331,2 | 28 | 1,57 | 0,57 | 0,16643 |
| Leste | 61,52; 333,6 | 21,5 | 1,28 | 0,50 | 0,128 |

As tábuas sobem da margem nos primeiros 4,5 m ([`G/StreetPlan.swift:8`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetPlan.swift#L8); [`G/Objects/ObjectKind.swift:121-131`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/ObjectKind.swift#L121-L131)). O píer só vale entre z 330 e 361 ([`G/Quay.swift:50`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Quay.swift#L50)). Cada poste é um corpo de 0,185 × 0,15 m de meia medida, com a base a −2 m ([`G/Quay.swift:33-37`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Quay.swift#L33-L37)).

Entre os postes há corda. Na vila, tábuas e guardas param a câmera e não a mão ([`G/VillagePhysics.swift:118-119`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/VillagePhysics.swift#L118-L119)). Nos portos da região a corda é corpo: meia espessura de 0,046 m e topo 0,56 m acima da tábua ([`G/PierDock.swift:113`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/PierDock.swift#L113)). Onde não há corda, ele cai no lago. Isso é intencional: não há guarda invisível.

As 8.460 faces de rocha da margem são pisáveis. O pé testa um anel de 0,13 m, e a canela de 0,30 m encontra a pedra alta antes da sola ([`G/Quay.swift:13`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Quay.swift#L13), [`:57-68`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Quay.swift#L57-L68)).

### 11.2 Os quatro portos da região

[`G/Galilee/RegionalPorts.swift:10-15`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/RegionalPorts.swift#L10-L15). O giro conta 45° por unidade e a direção é (cos a, sen a) em (x, z).

| Porto | x, z (m) | Giro | Comprimento | X, Y (cm) | Yaw da seta |
| --- | --- | --- | --- | --- | --- |
| Genesaré | −4.296; 3.768 | 1 | 38 | −429.600; 376.800 | 45 |
| Magdala | −5.256; 5.952 | 0 | 44 | −525.600; 595.200 | 0 |
| Tibérias | −2.544; 11.760 | −1 | 38 | −254.400; 1.176.000 | −45 |
| Betsaida | 3.384; −840 | 2 | 44 | 338.400; −84.000 | 90 |

A largura é 1,86 m. O topo vai de 0,035 m acima do chão a 0,60 m, em 7 m ([`:40`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/RegionalPorts.swift#L40)). O porto só é aceito com chão entre 0,10 e 0,55 m e canal com mais de 0,88 m de fundo ([`:60-76`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/RegionalPorts.swift#L60-L76)). Cada porto tem guincho com elevação de 1,51 m e velocidade de até 0,71 m/s ([`G/Galilee/LakeQuay.swift:7`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/LakeQuay.swift#L7), [`:29`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/LakeQuay.swift#L29)), alpendre, sombra, varal, pilha e palmeira. A carga é de figos, pescado salgado, tecidos e pescado ([`:68`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/LakeQuay.swift#L68)). A prancha de embarque fica em pé e é obstáculo até a barca encostar ([`G/PierDock.swift:130-135`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/PierDock.swift#L130-L135)).

## 12. Barcos

### 12.1 A frota

O casco tem 8,3 m de comprimento, 2,3 m de boca e 0,365 m de calado ([`G/Boats/Hull.swift:18`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Boats/Hull.swift#L18)). Há 19 barcos perto da vila, cada um com lugar, giro, escala, vela e deriva ([`:21-29`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Boats/Hull.swift#L21-L29)):

| Nº | x, z (m) | yaw (rad) | Escala | Vela | Nº | x, z (m) | yaw (rad) | Escala | Vela |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 0 | −6,78; 355,5 | −1,66 | 1 | rizada | 10 | 68; 372 | 0,06 | 1,02 | rizada |
| 1 | −0,48; 349,3 | 1,61 | 0,93 | sem | 11 | −58; 389 | −0,27 | 1,03 | cheia |
| 2 | −0,33; 358,47 | −1,43 | 0,91 | cheia | 12 | −108; 359 | −0,61 | 0,96 | sem |
| 3 | 11,5; 362,4 | −0,21 | 1 | cheia | 13 | −152; 379 | −1,31 | 1,05 | cheia |
| 4 | 21,4; 355,7 | −1,52 | 0,93 | sem | 14 | −118; 459 | 2,74 | 1 | cheia |
| 5 | −22,4; 356,38 | 0,49 | 0,92 | rizada | 15 | −68; 518 | −0,54 | 1 | cheia |
| 6 | −33; 367 | −0,87 | 0,94 | cheia | 16 | −229,3; 582 | −2,21 | 1 | cheia |
| 7 | 47; 383 | 0,54 | 1,02 | cheia | 17 | −283; 611,7 | 1,23 | 1,04 | cheia |
| 8 | 6; 401 | −1,95 | 1,05 | cheia | 18 | −427,4; 669,8 | −1,4 | 0,98 | cheia |
| 9 | −10,3; 414 | 2,79 | 0,89 | cheia | | | | | |

O nº 4 é o barco de pesca do jogador (`Fleet.skiff`, [`:20`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Boats/Hull.swift#L20)). Estão soltos os nº 3, 6, 10, 12, 13, 16, 17 e 18; amarrados os 0, 1 e 2; com pescadores os 5, 7, 8, 9, 11, 14 e 15 ([`G/Boats/FreeBoatWater.swift:7-11`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Boats/FreeBoatWater.swift#L7-L11)). Quatro barcas de carga têm os números 41 (Genesaré), 42 (Magdala), 43 (Tibérias) e 44 (Betsaida) ([`G/Galilee/CargoBoat.swift:13`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/CargoBoat.swift#L13)).

### 12.2 Como o barco flutua e anda

A pose vem de quatro amostras da onda em ±2,61 m no comprimento e ±0,97 m na largura, vezes a escala ([`G/Boats/Hull.swift:44-53`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Boats/Hull.swift#L44-L53)). O barco parado balança em volta do cabo: ângulo 0,016 ou 0,061 · sen(0,47 t + 2,09 n) ([`:56-61`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Boats/Hull.swift#L56-L61)). Um tripulante de 78 kg faz o casco de 1.689 kg inclinar ([`:67-68`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Boats/Hull.swift#L67-L68)).

| Regra | Valor | Onde |
| --- | --- | --- |
| Passo de cálculo | 1/120 s | `G/Boats/FreeBoatPilot.swift` |
| Força do remo; correndo | 2,3; 3,55 | `G/Boats/FreeBoatPilot.swift` |
| Ré; freio contra o andar; solto | 1,46; 1,65; 0,97 | [`G/Boats/FreeBoatPilot.swift:184`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Boats/FreeBoatPilot.swift#L184) |
| Área da vela cheia; rizada; sem correr | 1; 0,155; ×0,46 | [`G/Boats/FreeBoatPilot.swift:172`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Boats/FreeBoatPilot.swift#L172) |
| Resistência | v · ((0,277 + 0,179·\|v\|) · arrasto + freio) | [`G/Boats/Hull.swift:96`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Boats/Hull.swift#L96) |
| Giro | 1,17 − 0,138 · min(5,8; \|v\|) | [`G/Boats/Hull.swift:98`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Boats/Hull.swift#L98) |
| Mola da âncora; amortecimento | 23; 3,9 | [`G/Boats/FreeBoatPilot.swift:101-102`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Boats/FreeBoatPilot.swift#L101-L102) |
| Vento na vela | min(1,4; √max(0,7; vento/3,5)) | [`G/Weather/Air.swift:32`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Weather/Air.swift#L32) |
| Elasticidade no píer; em outros | 0,19; 0,24 | [`G/Boats/HullContact.swift:62`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Boats/HullContact.swift#L62) |
| Folga mínima do fundo | 0,10 m | [`G/Boats/FreeBoatWater.swift:97`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Boats/FreeBoatWater.swift#L97) |
| Velocidade de cruzeiro da travessia | 3,55 m/s | [`G/Boats/SkiffPilot.swift:399`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Boats/SkiffPilot.swift#L399) |
| Atracação | 1,85 a 2,17 m/s | [`G/Boats/SkiffPilot.swift:422`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Boats/SkiffPilot.swift#L422) |
| Relógio da travessia em água funda | até 4 vezes, além de 3,1 m de fundo | [`G/Boats/SkiffPilot.swift:228-230`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Boats/SkiffPilot.swift#L228-L230) |
| Içar e baixar a vela | 0,53/s e 0,81/s | [`G/Boats/SkiffPilot.swift:236`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Boats/SkiffPilot.swift#L236) |

A unidade das forças do remo não está escrita no código. Elas entram na conta como aceleração (não encontrado como força em newtons).

A saída do porto passa pelo portão (21,4; 369,4) ([`G/Boats/SkiffPilot.swift:21`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Boats/SkiffPilot.swift#L21)). A embarcação do píer funciona com z de 347 a 359 e até 1 m do eixo ([`G/Boats/PierGangway.swift:113`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Boats/PierGangway.swift#L113)). O barco fica onde o jogador o deixou até o fim da visita ([`G/Boats/FreeBoats.swift:1-2`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Boats/FreeBoats.swift#L1-L2)).

A esteira do barco guarda 37 marcas em 3,46 s ([`G/Boats/BoatWater.swift:112`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Boats/BoatWater.swift#L112)). Remo e casco abrem anéis na água só onde tocam nela.

## 13. Templo

O átrio é uma cena à parte, com origem própria. Ele não fica em lugar nenhum do mapa da Galileia. A missão é `mt-templo` (Mateus 21:12-13), com quatro passos: entrar, mesas, cadeiras e palavra.

![Jesus, de costas, no átrio do Templo. No pátio de pedra clara há mesas com moedas, cambistas sentados, compradores e uma fileira de colunas.](../imagens/jogo/06-atrio-do-templo.jpg)

*O átrio do Templo, com as mesas dos cambistas. Jogo do iPhone, desenhado na prévia do PC.*

| Medida | Valor | Onde |
| --- | --- | --- |
| Átrio | 44 × 30 m (meias 22 e 15) | `hx`, `hz`, [`G/Temple/TempleCourt.swift:48`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TempleCourt.swift#L48) |
| Muros | 9 m | `wall`, [`:48`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TempleCourt.swift#L48) |
| Entrada sul: lugar e meia largura | (0; 15); 2,6 m | `gate`, [`:50`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TempleCourt.swift#L50) |
| Saída leste: lugar e meia largura | (22; −2); 2,4 m | `exit`, [`:50`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TempleCourt.swift#L50) |
| Onde ele começa; centro | (0; 21,5); (0; 2) | [`:51`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TempleCourt.swift#L51) |
| Fim visível do caminho a leste e ao sul | 25,0 m e 24,82 m | `eastStop`, `southStop`, [`:53`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TempleCourt.swift#L53) |
| Dentro do átrio | z menor que 12,6 | `inside`, [`:55`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TempleCourt.swift#L55) |
| Profundidade do pórtico | 4,5 m | `portico`, [`:57`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TempleCourt.swift#L57) |
| Colunas: raio e altura | 0,46 m; 6,4 m, a cada 3,5 m | [`:119-122`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TempleCourt.swift#L119-L122); [`G/Temple/TemplePhysics.swift:125`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TemplePhysics.swift#L125) |
| Mesa | 1,56 × 0,78 × 0,78 m, tampo de 0,06 | `Table`, [`:44`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TempleCourt.swift#L44) |
| Cadeira | 0,46 × 0,44 m, assento 0,46, encosto 0,96 | `Chair`, [`:45`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TempleCourt.swift#L45) |
| Andar e correr no átrio | 2,3 e 4,4 m/s | [`G/Temple/TempleSimulation.swift:15`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TempleSimulation.swift#L15) |

Os dois fins do caminho são coisas que se veem: uma soleira de madeira a leste e um parapeito de pedra ao sul ([`:52-53`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TempleCourt.swift#L52-L53)), com 0,68 m de altura ([`G/Temple/TemplePhysics.swift:128-134`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TemplePhysics.swift#L128-L134)). Eles não são barreira invisível. Devem continuar visíveis no Unreal.

O código tem lugar para 6 mesas e 5 cadeiras ([`G/Temple/TempleCourt.swift:65-68`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TempleCourt.swift#L65-L68)). Os dados pedem 5 mesas, 4 cadeiras e 40 moedas por mesa (`templo.json`, `nivel`), e a cena usa os dados. O texto bíblico não diz número, e a nota do arquivo registra isso.

**Física do templo** (`G/Temple/TemplePhysics.swift`): mundo próprio, passo de 1/120 s, gravidade 9,81 m/s² e 300 passos de repouso antes de alguém entrar ([`:104-106`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TemplePhysics.swift#L104-L106)). As constantes de contato são mais finas que as da vila, porque há moedas: raio convexo 0,003 m, penetração 0,0004 m, folga 0,004 m, velocidade mínima de quique 0,2 m/s, 2 s antes de dormir ([`J/CourtJolt.cpp:24-29`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/CJolt/CourtJolt.cpp#L24-L29)).

| Peça | Medida | Peça | Medida |
| --- | --- | --- | --- |
| Moeda | raio 0,0165 m, meia espessura 0,0026 m | Banco | raio 0,17 m, altura 0,42 m |
| Gaiola | raio 0,27 m, altura 0,42 m | Caixa | 0,22 × 0,10 × 0,16 m |

As mãos levantam a borda próxima e a mesa vira por cima dos pés do outro lado, para longe dele ([`:248`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TemplePhysics.swift#L248)). Uma pega fora do centro faz a mesa torcer. Jesus fica ereto ao fazer isso. Moeda que rola devagar é freada, porque num chão de pedra ela não rolaria por minutos ([`:311-331`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TemplePhysics.swift#L311-L331)).

A luz do templo é fixa: sol na direção (0,52; 0,82; 0,56), cor `0xfff0d4`, força 2,9 ([`G/Temple/TempleLight.swift:6-7`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TempleLight.swift#L6-L7)). `P/` não exporta `templo.bin`.

## 14. Colisão

### 14.1 A forma

O jogo tem uma colisão própria, com caixas em pé e giradas em torno do eixo vertical, guardadas numa grade de 8 m ([`G/VillagePhysics.swift:13`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/VillagePhysics.swift#L13)). Uma caixa (`Obstacle`) tem x, z, meia largura, meio fundo, giro, base e topo ([`G/WorldLayout.swift:36-58`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/WorldLayout.swift#L36-L58)). O corpo de Jesus é um cilindro.

| Corpo | Valor | Constante e lugar |
| --- | --- | --- |
| Raio | 0,30 m (30 cm) | `bodyRadius`, [`G/VillagePhysics.swift:5`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/VillagePhysics.swift#L5) |
| Altura | 1,78 m (178 cm) | `bodyHeight`, [`:6`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/VillagePhysics.swift#L6) |
| Degrau que ele sobe | 0,26 m (26 cm) | `bodyStep`, [`:7`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/VillagePhysics.swift#L7) |
| Coisa solta que ele pisa por cima | 0,12 m (12 cm) | `looseStep`, [`:9`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/VillagePhysics.swift#L9) |
| Fatia de movimento | 0,06 m | `bodySlice`, [`:11`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/VillagePhysics.swift#L11) |
| Tentativas de empurrão por fatia | 4 | [`:402`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/VillagePhysics.swift#L402) |

### 14.2 Seis grades

Cada caixa entra só nas grades de quem deve encontrá-la ([`G/VillagePhysics.swift:115-122`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/VillagePhysics.swift#L115-L122), [`:170-190`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/VillagePhysics.swift#L170-L190)).

| Grade | Quem a usa | O que entra |
| --- | --- | --- |
| `bodies` | Gente e animais que andam | Paredes, bancas, troncos, portas |
| `volumes` | Corpo do jogador, em três dimensões | O mesmo, e tudo de `addBody` |
| `sight` | Linhas de visão e câmera | O mesmo, com soleiras, degraus e panos |
| `rails` | Só a câmera | Guardas e tábuas dos píeres |
| `crowns` | Só a câmera | Copas de árvores e parreiras |
| `nearby` | Busca de casas | Casas, com 3 m de folga |

Paredes e lajes com base a partir de 1,9 m não param a gente que anda ([`:145-147`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/VillagePhysics.swift#L145-L147)). A parede desce até o fundo da fundação, para ninguém entrar por baixo numa encosta ([`:143-144`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/VillagePhysics.swift#L143-L144)).

### 14.3 Parede, poste, pano, corda e coisa solta

| Coisa | Como se reconhece | Corpo do jogador | Gente | Câmera |
| --- | --- | --- | --- | --- |
| Parede, muro, banca | caixa comum | para e desliza ao longo dela | dá a volta | para |
| Poste ou estaca | `isPole`: maior meia medida até 0,13 m | para | dá a volta | o braço da câmera ignora |
| Coisa estreita (tronco, pilar, tábua ao lado da cabeça) | `isSlight` | para | dá a volta | ignorada quando a câmera está em modo firme |
| Pano, toldo | `isCloth` | passa | passa | para, menos em modo firme |
| Guarda e tábua do píer da vila | `addRail` | a mão passa por cima; postes param | — | para |
| Corda do porto da região | caixa com 0,046 m de meia espessura | para até 0,56 m | — | não entra na lista da câmera |
| Copa de árvore | elipsoide, 0,85 da caixa | passa | passa | dá a volta |
| Balcão, degrau de escada, viga | `bodies` do arquivo, `addBody` | para | não entra na grade | não entra |
| Coisa solta | `isLoose` | empurra; para se passar de 0,12 m | dá a volta | para |
| Cesto ou bandeja | `isLight` | depois de um instante de encosto as pernas seguem | dá a volta | para |

Fontes: [`G/WorldLayout.swift:40-54`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/WorldLayout.swift#L40-L54); [`G/VillagePhysics.swift:177-190`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/VillagePhysics.swift#L177-L190), [`:323-328`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/VillagePhysics.swift#L323-L328), [`:360-437`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/VillagePhysics.swift#L360-L437); [`G/Game/Foliage.swift:7`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/Foliage.swift#L7); [`G/PierDock.swift:100-117`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/PierDock.swift#L100-L117).

Regra exata de `isSlight` ([`G/WorldLayout.swift:54`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/WorldLayout.swift#L54)): pano; ou maior meia medida até 0,36 m; ou espessura vertical menor que 0,2 m com menor meia medida acima de 0,3 m; ou espessura vertical menor que 0,7 m com meias medidas abaixo de 0,16 e 0,6 m.

O raio de visão entre pessoas é medido a 1,08 m do chão, com 0,012 m de folga ([`G/VillagePhysics.swift:356-358`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/VillagePhysics.swift#L356-L358)). O da câmera usa 0,12 a 0,14 m ([`:307`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/VillagePhysics.swift#L307), [`:318`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/VillagePhysics.swift#L318)).

### 14.4 Nunca ficar preso

Três regras substituem o socorro por teleporte:

1. Quem já está dentro de uma caixa pode sempre se mover para fora dela (`leaving`, [`G/VillagePhysics.swift:392-397`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/VillagePhysics.swift#L392-L397)).
2. Uma coisa solta que encosta nele conta como saída, e não como parede ([`:395-396`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/VillagePhysics.swift#L395-L396)).
3. Uma coisa leve deixa as pernas passarem depois de um instante (`shoves`, [`:126-127`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/VillagePhysics.swift#L126-L127), [`:405`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/VillagePhysics.swift#L405)).

### 14.5 Degraus e chão

O pé sobe um degrau de casa por um perfil: os primeiros 33 % da pisada são planos e o resto é rampa até o próximo ([`G/VillagePhysics.swift:275-280`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/VillagePhysics.swift#L275-L280)). No ar, ele só aceita subir o próprio terreno, até 60 % de inclinação ([`:416-419`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/VillagePhysics.swift#L416-L419)). O salto e a queda estão no capítulo do personagem. Os valores que dependem do mundo são estes ([`G/Traversal.swift:7-25`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Traversal.swift#L7-L25)):

| Regra | Valor | Unreal | Constante |
| --- | --- | --- | --- |
| Gravidade do herói de hoje, com peso | 9,81 m/s² | 981 cm/s² | `hasWeight`, [`:42`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Traversal.swift#L42) |
| Impulso do salto de hoje | 3,13 a 3,38 m/s, conforme a velocidade | 313 a 338 cm/s | [`:43`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Traversal.swift#L43); [P01 §7.2](01-heroi.md#72-pulo) |
| Altura do salto de hoje (calculado) | 0,50 a 0,58 m | 50 a 58 cm | v²/2g |
| Gravidade e impulso da versão web, sem peso | 12,9 m/s²; 4,82 m/s (0,90 m de altura) | 1.290; 482 | `gravity`, `launch`, [`:8-9`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Traversal.swift#L8-L9) |
| Queda máxima | 24 m/s | 2.400 cm/s | `fallLimit` |
| Encaixe no chão | 0,158 m | 15,8 cm | `snap` |

No aplicativo os corpos têm sempre peso, por isso valem as três primeiras linhas; só o salto corrido por cima de um muro usa ainda 12,9 e 4,82 ([P01 §7.3](01-heroi.md#73-saltar-uma-mureta-stonevaultswift74118)). Os objetos soltos usam 9,81.

### 14.6 No Unreal hoje e sugestão

Isto é um retrato da cópia do projeto lida na manhã de 28/12/2026; hoje ele pode ter mais ([P00 §8](00-planta.md#8-o-que-o-unreal-já-tem)).

`F/importar.py:331` importa sem colisão simples, e `F/mapa.py:126` desliga a colisão das cópias. O que segura o personagem hoje é a colisão por triângulos do chão e das peças fixas, que o motor faz depois de abrir o mapa (`F/jogar.py:299`). Bancas, muros e árvores repetidas não seguram ninguém.

Sugestão: exportar as caixas das seis grades em um arquivo único e criar por ele componentes `UBoxComponent` ou corpos do Chaos, com quatro canais: "Corpo", "Gente", "Visão" e "Câmera". Cada linha da tabela 14.3 vira uma combinação de respostas. A outra saída, também sugestão, era deixar a física do jogo numa DLL e usar o Unreal só para desenhar. A decisão de 28/12/2026 a descartou: a física é a do motor ([P00 §2](00-planta.md#2-a-decisão-de-que-tudo-depende)).

## 15. Objetos soltos

### 15.1 Espécies

[`G/Objects/ObjectKind.swift:26-38`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/ObjectKind.swift#L26-L38):

| Espécie | Nome no jogo | Massa (kg) | Atrito | Quique | Densidade (kg/m³) | Empurrão |
| --- | --- | --- | --- | --- | --- | --- |
| `basket` | cesto | 1,25 | 0,61 | 0,19 | 190 | 0,95 |
| `coil` | rolo de corda | 2,35 | 0,73 | 0,13 | 760 | 0,72 |
| `jar` | jarro | 4,1 | 0,48 | 0,24 | 1.680 | 0,69 |
| `pitcher` | jarro de barro | 2,7 | 0,54 | 0,22 | 1.550 | 0,72 |
| `bread` | cesto de pães | 1,8 | 0,62 | 0,12 | 360 | 0,86 |
| `fruit` | cesto de frutas | 4,9 | 0,59 | 0,10 | 730 | 0,58 |
| `grain` | cesto de grãos | 4,7 | 0,64 | 0,10 | 810 | 0,58 |
| `fish` | bandeja de peixe | 3,2 | 0,47 | 0,13 | 880 | 0,76 |
| `bench` | banco | 14 | 0,52 | 0,12 | 690 | 0,46 |
| `stall` | banca | 94 | 0,80 | 0,11 | 720 | 0,23 |
| `amphora` | ânfora cheia | 32 | 0,70 | 0,17 | 1.260 | 0,31 |
| `sack` | saco de grãos | 4,9 | 0,86 | 0,02 | 640 | 0,50 |
| `stone` | pedra | 0,26 | 0,51 | 0,35 | 2.660 | 1,08 |

`objetos.json` traz 1.138 objetos assados: 473 jarros, 217 ânforas, 79 bancos, 75 bancas, 60 jarros de barro, 60 pedras, 57 bandejas de peixe, 45 de frutas, 42 de pães, 21 de grãos, 5 cestos e 4 rolos. A feira acrescenta os seus, com nomes "feira:n" ([`G/Fair/Dressing.swift:80-91`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Dressing.swift#L80-L91)). Com ela são 6.584 objetos (`DT_Objetos.json`), 5.446 deles da feira.

Banca e ânfora são ancoradas ([`G/Objects/ObjectKind.swift:43`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/ObjectKind.swift#L43)). A ânfora se solta quando a quebra está ligada. Banca e banco são caixas. Os redondos são cascos convexos de 12 lados ([`:47-55`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/ObjectKind.swift#L47-L55)).

### 15.2 O mundo da física

| Regra | Valor | Onde |
| --- | --- | --- |
| Passo | 1/120 s, um só fio | `G/Objects/ObjectPhysics.swift`; `J/CJolt.cpp` |
| Quadro mais longo aceito | 1/12 s | [`G/Objects/ObjectPhysics.swift:92`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/ObjectPhysics.swift#L92) |
| Entra na física a menos de; sai a mais de | 12 m; 20 m | [`:91`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/ObjectPhysics.swift#L91) |
| Corpos acordados, no máximo | 32 no celular, 96 no computador | [`:44`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/ObjectPhysics.swift#L44) |
| Capacidade | 4.096 corpos | [`G/Objects/SolidWorld.swift:16`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/SolidWorld.swift#L16) |
| Gravidade | −9,81 m/s² | [`G/Objects/SolidWorld.swift:19`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/SolidWorld.swift#L19) |
| Amortecimento linear; angular | 0,14; 0,82 | [`G/Objects/SolidWorld.swift:58`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/SolidWorld.swift#L58) |
| Raio convexo; penetração; folga | 0,004; 0,002; 0,01 m | [`J/CJolt.cpp:33-40`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/CJolt/CJolt.cpp#L33-L40) |
| Velocidade mínima de quique | 0,3 m/s | [`J/CJolt.cpp:33-40`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/CJolt/CJolt.cpp#L33-L40) |
| Atrito e quique entre dois corpos | média; com pessoas, o menor | [`J/CJolt.cpp:87-94`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/CJolt/CJolt.cpp#L87-L94) |
| Atrito e quique do chão | 0,72; 0,09 | [`G/Objects/ObjectGround.swift:91`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/ObjectGround.swift#L91) |
| Atrito e quique das paredes | 0,57; 0,25 | [`G/Objects/ObjectGround.swift:101`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/ObjectGround.swift#L101) |

Um objeto fica sem peso e parado até alguém tocá-lo ([`G/Objects/ObjectPhysics.swift:336-349`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/ObjectPhysics.swift#L336-L349)). Assim, uma pilha montada pelo código nunca desaba sozinha. As pessoas são cápsulas que o jogo move (raio 0,32 m, altura 1,73 m, até 16 m), e uma coisa que encosta em alguém para ([`G/Objects/ObjectPeople.swift:15`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/ObjectPeople.swift#L15), [`:34`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/ObjectPeople.swift#L34), [`:72-84`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/ObjectPeople.swift#L72-L84)). A pedra ignora o jogador ([`G/Objects/ObjectPhysics.swift:343`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/ObjectPhysics.swift#L343)).

Sugestão: no Chaos, use corpos dormindo com `StartAwake` desligado, CCD ligado nos objetos arremessados e o mesmo passo fixo de 1/120 s.

### 15.3 Empurrar, pegar e lançar

| Regra | Valor | Onde |
| --- | --- | --- |
| Alcance do empurrão | raio do corpo + 0,068 m | [`G/Objects/ObjectPush.swift:24-72`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/ObjectPush.swift#L24-L72) |
| Velocidade mínima; para pedra | 0,22; 2,8 m/s | idem |
| Impulso | (quantia · empurrão · firmeza − v) · massa; quantia até 5,6 | idem |
| Ânfora empurrada devagar (menos de 2,2 m/s) | firmeza 0,3 | idem |
| Balanço da ancorada | mola 330 (banca) ou 238, freio 11, até 0,085 rad | [`:84-99`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/ObjectPush.swift#L84-L99) |
| Peso máximo que ele leva | 5,0 kg | `carryLimit`, [`G/Objects/ObjectKind.swift:59`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/ObjectKind.swift#L59) |
| Alcance da mão; cone | 1,5 m; 100° | [`G/Objects/ObjectHands.swift:13`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/ObjectHands.swift#L13), [`:19`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/ObjectHands.swift#L19) |
| Altura alcançada | −0,47 a 1,52 m | [`:69`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/ObjectHands.swift#L69) |
| Erguer; baixar | 0,335 s; 0,28 s | [`:18`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/ObjectHands.swift#L18) |
| Segurar para lançar | 0,38 s | [`:15`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/ObjectHands.swift#L15) |
| Lançar: à frente; para cima | 6,4 − 0,43 · massa; 2,85 − 0,16 · massa (m/s) | [`:144-145`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/ObjectHands.swift#L144-L145) |
| Lançar pedra | 11,8 e 0,98 m/s | [`:144-145`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/ObjectHands.swift#L144-L145) |
| Onde fica a coisa carregada | 0,43 m à frente, a 1,045 m do chão | [`:175`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/ObjectHands.swift#L175) |
| Não pega na água além de | 0,52 m de fundo | [`:65`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/ObjectHands.swift#L65) |

Quem nada ou escala solta o que carrega ([`:171`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/ObjectHands.swift#L171)). A caixa do objeto anda com ele, para a gente dar a volta.

### 15.4 Vento nos objetos

A força é 0,6 · arrasto · área · v². A coisa só anda quando a força passa de atrito · massa · 9,81 ([`G/Objects/ObjectWind.swift:25-44`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/ObjectWind.swift#L25-L44)). O arrasto é 1,1 no cesto, 1,2 em banco e banca, 0,42 no barro, 0,5 em pedra e peixe e 0,8 nos outros ([`:7-14`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/ObjectWind.swift#L7-L14)). Uma parede a menos de 3,2 m a barlavento reduz o vento a 0,3 ([`:55-65`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/ObjectWind.swift#L55-L65)).

### 15.5 Objetos na água

| Regra | Valor | Onde |
| --- | --- | --- |
| Flutua | densidade abaixo de 1.000 kg/m³ | [`G/Objects/ObjectWater.swift:73`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/ObjectWater.swift#L73) |
| Empuxo | 9,81 · parte submersa · 1.000 / densidade | [`:78`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/ObjectWater.swift#L78) |
| Arrasto | 4,8 pedra; 3,4 outros | [`:79`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/ObjectWater.swift#L79) |
| Respingo | 0,17 + 0,052 · v − 0,098 · vy | [`:62`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/ObjectWater.swift#L62) |
| Pedra quica | desce mais de 0,18 m/s, anda mais de 4,6 m/s, ângulo raso, até 3 vezes | [`:64-65`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/ObjectWater.swift#L64-L65) |

O gesto próprio de quicar pedrinha na praia é outro sistema: até 5 quiques, entre 0,9 e 19 m, e só com água livre à frente ([`G/Shore/StoneSkipping.swift:8-10`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Shore/StoneSkipping.swift#L8-L10)).

## 16. Jarros, redes, sacos, cordas e toldos

### 16.1 Barro que quebra

| Regra | Valor | Onde |
| --- | --- | --- |
| Força do golpe | \|Δv\|/(1 + quique) + 0,9 · meia altura · \|Δgiro\| | [`G/Objects/ObjectBreaks.swift:62-71`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/ObjectBreaks.swift#L62-L71) |
| Jarro e jarro de barro quebram a | 3,5 m/s | [`:7-13`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/ObjectBreaks.swift#L7-L13) |
| Ânfora quebra a | 1,9 m/s | [`:7-13`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/ObjectBreaks.swift#L7-L13) |
| Cacos ficam | 75 s | [`:28`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/ObjectBreaks.swift#L28) |
| Volta inteiro | depois de 110 s, com ele a mais de 30 m | [`:28`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/ObjectBreaks.swift#L28), [`:94-103`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/ObjectBreaks.swift#L94-L103) |
| Quebras ao mesmo tempo | 5 | [`:42`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/ObjectBreaks.swift#L42) |

O jarro da oficina se parte em 6 colunas × 4 faixas e 2 alças, e a tigela em 7 × 2 ([`G/Crafts/Clay.swift:29`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Crafts/Clay.swift#L29), [`:45`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Crafts/Clay.swift#L45)). As malhas são "Caco / jar 0" a "jar 31" e "Caco / bowl 0" a "bowl 20", no `cenario.bin`. Os cacos têm espessura, mas o corte é fixo.

A régua de aceitação do projeto (`unreal/CRITERIOS.md`, ainda não publicada) pede objetos com interior, em pedaços grandes que contêm os menores. Sugestão: uma Geometry Collection por espécie de barro, com dois níveis, e o limite de quebra calculado pela fórmula acima. Só jarro, jarro de barro e ânfora quebram hoje. Cesto e caixote não quebram (não encontrado no código).

### 16.2 Peças macias

Não há simulação de pano ao vivo no app. A rede e o toldo são malhas com ossos e clipes gravados na oficina, a 30 quadros por segundo e com até 64 ossos ([`G/Soft/SoftFile.swift:51`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Soft/SoftFile.swift#L51)).

| Peça | Ossos | Clipes (quadros) | Usada pelo app |
| --- | --- | --- | --- |
| rede | 48 | reunida (60, laço), lançar (44), cair (85), puxar (162), arrastar (72, laço), monte (48) | sim ([`App/SoftView.swift:29`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/SoftView.swift#L29)) |
| toldo | 24 | brisa, vento, rajada (120 cada, laço) | sim ([`App/SoftView.swift:29`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/SoftView.swift#L29)) |
| saco | 12 | parado (2), erguer (60), carregar (33, laço), cair (55) | não encontrado |
| corda | 16 | nenhum | não encontrado |

**Toldo.** Os três clipes têm a mesma duração e fase, por isso dois vizinhos se misturam sem salto. Eles valem sozinhos com vento 0,25, 0,6 e 1,0. Abaixo de 0,25 o pano volta ao repouso ([`G/Soft/SoftWind.swift:8`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Soft/SoftWind.swift#L8), [`:23-28`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Soft/SoftWind.swift#L23-L28)). A força é média · (1 + 0,42 sen(0,2 d + 0,41 t) + 0,27 sen(0,5 d + 0,97 t + 1,3) + 0,14 sen(d + 1,34 t)), com d = 0,27 x + 0,31 z ([`:31-34`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Soft/SoftWind.swift#L31-L34)).

**Rede de pesca.** O arco segue uma parábola com 9,81 m/s² ([`G/Soft/SoftCast.swift:29`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Soft/SoftCast.swift#L29)). Os tempos são: segurar 1,9 s, balançar 0,52, voar 0,92, afundar 1,7, esperar 1,1, puxar 4,4, erguer 1,0 ([`G/Calling/CastNet.swift:97`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Calling/CastNet.swift#L97)). O raio é 2,15 m ([`:6`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Calling/CastNet.swift#L6)). Uma rede solta no ar cai mesmo assim ([`G/Soft/SoftCast.swift:18-20`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Soft/SoftCast.swift#L18-L20)).

**Corda.** `RopeChain` é a única simulação de corda: 16 pontos, passo de 1/120 s, 40 voltas de ajuste, 3 m de comprimento e raio de 0,013 m ([`G/Soft/RopeChain.swift:5-17`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Soft/RopeChain.swift#L5-L17)). A corda não estica: uma ponta puxada além do comprimento escorrega na mão. Não encontrei uso dela no app.

Sugestão: importar rede e toldo como `SkeletalMesh` com os clipes gravados e misturar por vento em um Blend Space. O Chaos Cloth pode vir depois, com os clipes como referência de aparência.

### 16.3 Poço

Tirar água leva 6,4 s. A água corre do balde para o cantil de 3,50 a 4,46 s, e aos 4,64 s o cantil conta como cheio (`filled`, [`G/Well/Winch.swift:8-9`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Well/Winch.swift#L8-L9)). O eixo fica a 2,08 m, a água a 0,473 m e a borda a 0,92 m ([`:11`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Well/Winch.swift#L11)). O balde tem 0,203 m de altura ([`:12`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Well/Winch.swift#L12)), e a corda, 0,012 m ([`:15`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Well/Winch.swift#L15)).

## 17. Água e lago

### 17.1 A superfície

A altura vem de uma fórmula, igual no motor e no desenho ([`G/WorldMeshes.swift:177-197`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/WorldMeshes.swift#L177-L197); [`App/Shaders.metal:2375-2390`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L2375-L2390)). Por isso nadador, barco e imagem usam a mesma onda. Com x, z em metros, t em segundos e p a profundidade local:

```
base   = 0,028·sen(0,54x + 0,21z − 1,1t) + 0,017·sen(−0,29x + 0,41z − 0,77t)
base  *= 0,39 + 0,61·suave((p + 0,08) / 0,163)
altura = agitação·base + max(0, agitação − 4,2)·mar_curto
altura *= 0,3 + 0,7·smoothstep(0,03; 1,1; p)
```

```
corre = 0,894x + 0,447z      através = 0,894z − 0,447x
sobe  = sen(0,98·corre + 0,9·sen(0,23·através + 0,11t) − 2,1t)
mar_curto = 0,019·(sobe + 0,4·sobe² − 0,2)·(0,72 + 0,28·sen(0,37·através − 0,16·corre + 0,3t))
```

A agitação é min(4,2; max(0,35; vento/3,5)) vezes o mar da cena ([`G/Weather/Air.swift:30`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Weather/Air.swift#L30)). Em um dia comum ela não passa de 4,2, por isso o mar curto só aparece em uma tempestade de missão, que aumenta `swell` ([`G/Weather/Climate.swift:56-57`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Weather/Climate.swift#L56-L57)).

| Agitação | Quando | Onda de base, no máximo (calculado) |
| --- | --- | --- |
| 1 | brisa de 3,5 m/s | ±4,5 cm |
| 2,43 | vento de 8,5 m/s | ±10,9 cm |
| 4 | temporal de 14 m/s | ±18 cm |

O lago é raso de ondas de propósito. A malha do app tem 88 anéis × 128 lados em volta da câmera, com raio 0,35 k + 16.000 · u⁹ ([`G/WorldMeshes.swift:139-147`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/WorldMeshes.swift#L139-L147)).

**No Unreal hoje.** `F/mapa.py:26-67` faz um material de água próprio, com 9 ondas, em um plano parado de 30.720 m (`:192-195`). A fórmula não é a do jogo. Um barco que siga a fórmula do jogo vai flutuar fora da superfície desenhada. As cores de água do material são espalhamento (0,0011; 0,0018; 0,0016) e absorção (0,0085; 0,0030; 0,0042) por centímetro.

Sugestão: pôr a fórmula acima no World Position Offset, em um único arquivo `.ush` que também seja usado pela regra dos barcos. As ondas pequenas do material atual podem ficar só na normal.

### 17.2 Aparência que o app desenha

Fonte: [`App/Shaders.metal:2402-2505`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L2402-L2505). Cor do corpo da água, linear: raso (0,150; 0,372; 0,352), médio (0,058; 0,222; 0,262) entre 0,2 e 1,9 m, fundo (0,0210; 0,0860; 0,1300) entre 1,9 e 7 m. O reflexo segue Fresnel com 0,02 na vertical.

A espuma da beira nasce entre −0,6 e 8,7 cm de água e se rompe em línguas. Cristas brancas aparecem com o vento, a partir de 0,3 da escala de aspereza, e em água com mais de 0,5 m. A tempestade desenha riscos de espuma a favor do vento. A chuva desenha anéis até 24 m. A luz do fundo raso (cáustica) aparece até 1,4 m de água.

Toques na água abrem até 4 anéis ao mesmo tempo, que crescem 1,29 m/s e vivem 1,16 s ([`G/Lake.swift:51-64`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Lake.swift#L51-L64)). Reflexo de verdade só é desenhado a até 144 m da margem ([`:68-70`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Lake.swift#L68-L70)).

### 17.3 Entrar na água, vau e nado

A profundidade é a altura do lago menos a do chão, sem tábua ou barco ([`G/Traversal.swift:518`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Traversal.swift#L518)).

| Regra | Valor | Unreal | Onde |
| --- | --- | --- | --- |
| Molhado; seco | pés abaixo de −0,025; −0,006 m | −2,5; −0,6 cm | [`:542`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Traversal.swift#L542) |
| Vau: velocidade | ×(1 − 0,49 · suave(profundidade)) | igual | [`:463`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Traversal.swift#L463), [`:486`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Traversal.swift#L486) |
| Começa a nadar | 0,96 m de fundo | 96 cm | `swimStart`, [`:15`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Traversal.swift#L15) |
| Volta a andar | 0,83 m de fundo | 83 cm | `swimEnd`, [`:16`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Traversal.swift#L16) |
| Pés abaixo da superfície ao nadar | 1,24 m | 124 cm | `waterline`, [`:14`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Traversal.swift#L14) |
| Nado; nado rápido | 1,62; 2,48 m/s | 162; 248 cm/s | [`:23-24`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Traversal.swift#L23-L24) |
| Fôlego do nado rápido | 0,59 s | igual | `boostTime`, [`:17`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Traversal.swift#L17) |
| Onda levanta o corpo | só com mais de 0,65 m de fundo | 65 cm | [`:519`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Traversal.swift#L519) |
| Freio da queda na água | até e^(−5,7 t) | igual | [`:532`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Traversal.swift#L532) |
| Sair pela borda: tempo e alcance | 1,02 s; 0,418 m | 41,8 cm | [`:18-19`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Traversal.swift#L18-L19) |

O mergulho livre não existe no jogo: os pés nunca descem mais que a linha de flutuação enquanto ele nada.

Efeitos do contato: 120 gotas e 12 rendas de espuma por passo na água ([`G/Shore/FootSplash.swift:15`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Shore/FootSplash.swift#L15)), anéis de nado com 1,52 s de vida e 66 gotas ([`G/Shore/SwimWake.swift:24`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Shore/SwimWake.swift#L24)). Os cais da região não deixam nadar por entre as estacas, mas quem está embaixo sempre sai ([`G/PierDock.swift:119-128`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/PierDock.swift#L119-L128)).

### 17.4 Pegadas e poeira

Pegadas de Jesus ficam até 100, e as dos outros até 150 ([`G/Shore/Footprints.swift:64`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Shore/Footprints.swift#L64)). Duram 170 s na areia e 75 s no pó ([`:66`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Shore/Footprints.swift#L66)), e a água as apaga. Há pegada só quando a sola desce e se afastou mais de 12 cm da anterior ([`:41-49`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Shore/Footprints.swift#L41-L49)). A poeira do passo tem 64 nuvens ([`G/Shore/StepDust.swift:11`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Shore/StepDust.swift#L11)).

## 18. Vento e tempo

### 18.1 Um só vento

Um único valor move plantas, panos, lago, velas, objetos leves, chuva, poeira e som. Ele sopra de oeste-noroeste para leste-sudeste, em direção ao lago ([`G/Weather/Air.swift:25`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Weather/Air.swift#L25)).

| Derivado do vento | Fórmula | Onde |
| --- | --- | --- |
| Balanço das plantas | min(2,8; (v/3,5)^0,72) | [`:28`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Weather/Air.swift#L28) |
| Agitação do lago | clamp(v/3,5; 0,35; 4,2) · mar da cena | [`:30`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Weather/Air.swift#L30) |
| Força nas velas | min(1,4; √max(0,7; v/3,5)) | [`:32`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Weather/Air.swift#L32) |
| Ritmo do relógio do vento | 0,6 a 1,9 | [`:34`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Weather/Air.swift#L34) |
| Rajada no lugar | 1 + 0,18 sen(0,2 d − 0,41 c) + 0,12 sen(0,5 d − 0,97 c + 1,3) + 0,06 sen(d − 1,34 c), com d = 0,27 x + 0,31 z | [`:37-40`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Weather/Air.swift#L37-L40) |
| Altura | ×(0,5 + 0,25 · altura), altura de 0 a 2 m | [`:49-53`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Weather/Air.swift#L49-L53) |

As linhas são de `G/Weather/Air.swift`, e c é o relógio do vento. Esse relógio acelera com o vento. Assim o balanço nunca salta quando o vento muda.

### 18.2 Tempo

[`G/Weather/Climate.swift:18-48`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Weather/Climate.swift#L18-L48):

| Tempo | Vento (m/s) | Nuvem | Chuva | Dura (s) | Depois vem |
| --- | --- | --- | --- | --- | --- |
| bom (`fair`) | 3,5 | 0 | 0 | 260–430 | vento 0,6; nublado 0,4 |
| vento (`windy`) | 8,5 | 0,22 | 0 | 120–210 | bom 0,55; nublado 0,25; temporal 0,2 |
| nublado (`overcast`) | 5 | 0,86 | 0 | 70–130 | chuva 0,55; bom 0,3; vento 0,15 |
| chuva (`rain`) | 6 | 1 | 0,55 | 100–170 | nublado 0,3; temporal 0,25; bom 0,45 |
| temporal (`squall`) | 14 | 1 | 1 | 70–115 | chuva 0,45; bom 0,55 |

Os primeiros 300 s são sempre de tempo bom, com semente 41 ([`:63-67`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Weather/Climate.swift#L63-L67)). O tempo não muda enquanto alguém fala ou uma cena corre ([`:71`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Weather/Climate.swift#L71)). O jogador pode fixar o tempo ([`:55`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Weather/Climate.swift#L55)).

Nada muda de uma vez. O vento sobe com constante de 9 s e cai com 14 s, a nuvem leva 13 s e a chuva 6 s ([`:79-82`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Weather/Climate.swift#L79-L82)). A chuva só começa com nuvem acima de 0,62. O chão molha em 24 s de chuva cheia, ou em 44 s de chuva comum, e seca em 142 s com céu limpo e mais devagar com nuvem, até 850 s (calculado de `(1,2 − nuvem)/170`, [`:86`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Weather/Climate.swift#L86)).

O relâmpago é um clarão macio dentro das nuvens, a cada 16 a 38 s, só no temporal. O trovão vem 1,4 a 6 s depois ([`:109-120`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Weather/Climate.swift#L109-L120)). Depois de dormir, o novo dia sorteia: bom 56 %, vento 18 %, nublado 16 %, chuva 10 % ([`G/Home/NewDay.swift:31-37`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/NewDay.swift#L31-L37)).

### 18.3 O que o tempo muda

![Jesus, de costas, em pé numa rua molhada sob a chuva. Há poças que refletem o céu, bancas com jarros, panos no varal e um homem idoso curvado sobre o cajado.](../imagens/jogo/10-rua-na-chuva.jpg)

*A mesma cidade na chuva, com poças no chão. Jogo do iPhone, desenhado na prévia do PC.*

| Muda | Como | Onde |
| --- | --- | --- |
| Sol | ×(1 − 0,93 · nuvem) | [`G/DayLight.swift:84`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/DayLight.swift#L84) |
| Luz do céu | ×(1 + (0,62 + 0,75 · noite) · nuvem − 0,26 · chuva) | [`:86`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/DayLight.swift#L86) |
| Névoa | acinzenta e escurece; a chuva esconde a outra margem | [`:90`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/DayLight.swift#L90); [`App/Shaders.metal:258-259`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L258-L259) |
| Chão molhado | escurece até 44 %, aspereza ×0,45 com mínimo 0,14, película que reflete o céu | [`App/Shaders.metal:213-220`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L213-L220) |
| Casa por dentro | seca | [`App/Shaders.metal:208`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L208) |
| Chuva no ar | gotas em uma caixa de 7 a 24 m que segue o olho, queda de 7,6 a 9,2 m/s | [`App/Shaders.metal:2543`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L2543) |
| Respingos no chão | coroas em volta dele, em um quadrado de 17 m | [`App/Shaders.metal:2569`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L2569) |
| Nuvens | andam a favor do vento, 0,013 por segundo na textura do céu | [`App/Shaders.metal:310-326`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L310-L326) |
| Poeira no ar | some com nuvem e chuva e volta quando o chão seca | [`G/DayLight.swift:102-107`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/DayLight.swift#L102-L107) |

Panos pendurados se inclinam por atan(0,25 · v²) e ondulam ([`App/Shaders.metal:1059-1088`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L1059-L1088)). Folhas e galhos usam a mesma função de rajada.

`F/importar.py` já traz o vento por vértice em TEXCOORD_1 (primeiro valor: vento; segundo: 1 quando pende), mas o material ainda não usa.

## 19. Dia e noite

| ![Jesus, de costas, num píer de pedra pela manhã. A água é clara, com pedras no fundo, e há barcos à vela e montes ao longe.](../imagens/jogo/07-cais-de-manha.jpg) | ![O mesmo píer ao pôr do sol: céu laranja e rosa, velas refletidas na água e Jesus, de costas, olhando o lago.](../imagens/jogo/08-cais-ao-por-do-sol.jpg) | ![O mesmo píer à noite: céu com estrelas, velas claras pela luz da lua, pequenas lamparinas acesas e Jesus sozinho, de costas.](../imagens/jogo/09-cais-a-noite.jpg) |
|:---:|:---:|:---:|
| O cais de manhã. | O mesmo cais ao pôr do sol. | O mesmo cais à noite, com as lamparinas acesas. |

*O mesmo lugar em três horas. Jogo do iPhone, desenhado na prévia do PC.*

### 19.1 Relógio

| Regra | Valor | Constante e lugar |
| --- | --- | --- |
| Nascer; pôr do sol | 5,0 h; 19,0 h | `dawn`, `dusk`, [`G/Home/DayClock.swift:7`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/DayClock.swift#L7) |
| Hora de um jogo novo | 7,5 h | `hour(of: .morning)`, [`:13`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/DayClock.swift#L13); o save leva a hora |
| Ele acorda | 5,7 h | `rising`, [`:7`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/DayClock.swift#L7) |
| Lamparinas se apagam | 6,6 h | `lampless`, [`:7`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/DayClock.swift#L7) |
| Uma hora de dia | 90 s | [`:15`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/DayClock.swift#L15) |
| Uma hora de noite | 45 s | [`:15`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/DayClock.swift#L15) |
| Um dia inteiro (calculado) | 14 · 90 + 10 · 45 = 1.710 s, ou 28,5 min | [`:15`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/DayClock.swift#L15) |
| Hora da luz do filme de referência | 16,12 h | `filmed`, [`:11`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/DayClock.swift#L11) |
| Noite | antes de 4,8 ou a partir de 19,2 | [`:38`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/DayClock.swift#L38) |

O jogador pode desligar a passagem do dia. Uma missão pode segurar a hora ([`:69-80`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/DayClock.swift#L69-L80)).

### 19.2 Sol e lua

[`G/Home/DayCourse.swift:8-17`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/DayCourse.swift#L8-L17). Com t = (hora − 12)/7:

- azimute do sol = 188 + 190,3 t − 72,3 t³, em graus, do norte, sentido do relógio;
- altura do sol = 58,4 · sen(π (hora − 5)/14), em graus;
- a lua cheia sobe quando o sol se põe: azimute 95 + 16,5 · horas desde as 19, altura 8 + 34 · sen(π · horas/10).

| Hora | Azimute (calculado) | Altura (calculado) | Luz no Unreal: Yaw; Pitch |
| --- | --- | --- | --- |
| 5 | 70° | 0° | 160; 0 (a luz usa no mínimo 7) |
| 8,4 | 100° | 40° | 190; −40 |
| 12 | 188° | 58° | 278; −58 |
| 16,12 | 285° | 35° | 15; −35 |
| 19 | 306° | 0° | 36; 0 (mínimo 7) |

A luz anda em passos de 0,25° e nunca fica abaixo de 7° ([`:58`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/DayCourse.swift#L58), [`:83-87`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/DayCourse.swift#L83-L87)). O sol apaga antes de a lua acender, para nenhuma sombra saltar ([`:69-73`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/DayCourse.swift#L69-L73)). No Unreal os passos de 0,25° podem ser dispensados se a sombra virtual não tremer (sugestão).

**Diferença a corrigir.** `F/mapa.py:146` põe o sol com Pitch −34 e Yaw −128, isto é, um sol a sudeste, de manhã. A luz de referência do jogo, a das 16,12 h, vem de oeste-noroeste: Yaw 15 e Pitch −35. Quem compara as duas imagens hoje compara horas diferentes.

### 19.3 Cor e força por hora

[`G/Home/DayCourse.swift:38-55`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/DayCourse.swift#L38-L55); os valores das 16,12 h e do pôr do sol estão em [`G/DayLight.swift:8-17`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/DayLight.swift#L8-L17). As cores são sRGB em hexadecimal, e o jogo as converte para linear.

| Hora | Sol | Força | Luz do céu | Ambiente | Céu alto | Rebatida do chão | Névoa | Água ao longe |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| −3,8 a 4 (lua) | a9c4ff | 2,3 | 1,3 | 0,44 | 8ea8ea | 5a6387 | 263a5e | 2a4060 |
| 4,9 | b9c6f2 | 1,2 | 1,12 | 0,40 | 9aa9e2 | 676a86 | 56618c | 4b5c7c |
| 5,6 | ffb27e | 3,2 | 1,15 | 0,50 | c2c6ee | 9a705c | c99c94 | 857f8c |
| 6,8 | ffd09a | 4,7 | 1,62 | 0,78 | d2dbf3 | ae8a60 | d0bda6 | 758896 |
| 8,4 | ffdfb4 | 5,5 | 1,96 | 0,96 | d9e2f4 | b8915d | d0c8b8 | 6d8b9f |
| 12 | fff0d9 | 6,1 | 2,15 | 1,0 | d8e4f7 | bf9d6c | cdcec6 | 6a8ea5 |
| 16,12 | ffcf96 | 5,7 | 2,05 | 1,0 | dbe0f0 | bd9058 | dcc8aa | 6d8b9c |
| 17,95 | ffbd82 | 3,96 | 1,07 | 0,48 | d1c8ef | af6d4c | e69d79 | 9a8071 |
| 18,7 | ff935c | 3,0 | 0,90 | 0,40 | aaa5dc | 85605a | b67c74 | 75687a |
| 19,3 | b9c6f2 | 1,2 | 1,05 | 0,38 | 929fdc | 64637f | 525a86 | 475372 |
| 20,2 (lua) | a9c4ff | 2,3 | 1,3 | 0,44 | 8ea8ea | 5a6387 | 263a5e | 2a4060 |

As forças são números do desenho do app, sem unidade física. O mapa atual usa 75.000 lux e exposição manual ISO 100, 1/125 s, f/11 (`F/mapa.py:150,164-165`). Sugestão: partir da proporção da coluna "Força" (12 h = 6,1) e ajustar a exposição olhando a mesma vista nas duas versões.

O céu do app mistura três fotos: dia, pôr do sol e noite. Quando a hora passa, cada foto gira para a mancha de luz ficar onde está o astro ([`G/DayLight.swift:28-29`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/DayLight.swift#L28-L29), [`:109-110`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/DayLight.swift#L109-L110)).

### 19.4 O que a hora muda

| Muda | Como | Onde |
| --- | --- | --- |
| Gente na rua | parte dos moradores: 0,05 às 0 h; 0,3 às 5,5; 1 das 7,2 às 17,6; 0,6 às 19; 0,1 às 22 | [`G/Home/StreetHours.swift:7-9`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/StreetHours.swift#L7-L9) |
| Bancas | abrem às 6,1 h e fecham às 18,3 h, com até 0,4 h de diferença | [`:18-21`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/StreetHours.swift#L18-L21) |
| Mercadoria | é recolhida à noite, fora da vista | `G/Home/StallGoods.swift` |
| Lamparinas, nichos e luz na fachada | acendem ao entardecer | [`G/Hearths.swift:153-161`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Hearths.swift#L153-L161) |
| Fogo e forno | chama de 0,797 m, brasas | `G/Hearths.swift` |
| Luz de cômodo | o dia entra pela passagem | `G/Home/RoomLight.swift` |
| Poeira nos feixes de luz | mais forte com sol baixo | [`G/DayLight.swift:95-100`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/DayLight.swift#L95-L100) |

O exportador marca o que só acende à noite: peças com `_luz_` no nome e o segundo número de cada forma no arquivo de lugares. `F/mapa.py:89,115` deixa essas peças de fora. Falta ligá-las à hora.

## 20. Plantas e solo

**Árvores da vila.** Oliveira, palmeira, arbusto, erva, capim e junco vêm assados com três níveis de detalhe ("detail", "lane", "ridge"). Há 1.866 troncos.

**Bosque da região.** `GalileeGrove` planta por quadrados de 96 m ([`G/Galilee/GalileeGrove.swift:102`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/GalileeGrove.swift#L102)) oliveira, palmeira, basalto, moita, aveia, fiada de pedra, contato, trigo, taboa, beira e cascalho ([`:6-12`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/GalileeGrove.swift#L6-L12)). O tronco tem raio de 0,26 m (`G/Game/OpenRegion.swift`). O bosque depende do lugar do jogador, e o exportador grava as formas "Bosque / …", mas não os lugares.

**Culturas.** Junco, trigo, alho-poró, fava, vinha, pimpinela espinhosa e mostarda têm lugares fixos em `Dressing.plants`. O desenho de cada folha é feito no app, a partir de números de forma ([`App/PlantView.swift:37-50`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/PlantView.swift#L37-L50)). Nada disso é malha.

**Relva.** Nasce no próprio desenho, onde o mapa de solo diz que ninguém pisa. As lâminas ficam a 0,26 m uma da outra perto dele e a 0,52 m mais longe ([`App/MeadowView.swift:28-31`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/MeadowView.swift#L28-L31)). O alcance está na [seção 3.1](#31-distâncias-de-desenho-do-app).

**Chão.** O material mistura terra pisada, cascalho, praia, relva e calçada. `F/chao.hlsl` já traz a maior parte. O próprio arquivo diz o que falta: estradas e vilas da região, ruas calçadas, pedras soltas na praia, poças e luz que se move no fundo da água (`F/chao.hlsl:2`). Magdala tem calçada num raio de 420 m em torno de (−5.744,5; 6.014,1), e Tibérias num raio de 620 m em torno de (−2.692,5; 11.959,6) ([`App/Shaders.metal:637`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L637)). As estradas da região são uma imagem paginada (`G/Galilee/RoadField.swift`).

Sugestão: relva, culturas e bosque combinam com PCG ou Landscape Grass, desde que a regra de onde plantar venha do jogo (`G/Shore/Meadow.swift`), e não de um novo sorteio.

## 21. O que o exportador já grava

O programa é `GTAExport DADOS SAIDA [conta|figuras|movimento|chao|casas|cenario|regiao]` (`P/main.swift:1-47`). Ele abre os mesmos arquivos que o app e roda o mesmo código de montagem.

| Parte | Saída | Conteúdo |
| --- | --- | --- |
| `chao` (`P/Land.swift`) | `chao-vila.glb`, `chao-regiao-00..19.glb` | Ladrilhos de 1.536 m com célula de 12 m: os da vila e 396 da região (±15.360 m), com 32.768 triângulos cada |
| | `mundo/solo.bin`, `solo.json` | Mapa de solo gasto da vila, 2 bytes por texel, com lugar e tamanho |
| `casas` (`P/Town.swift`) | `casas-K.glb` | Todas as casas em quarteirões, 120 por arquivo: inteiras na vila, simples nas outras vilas (`:41-55`) |
| | `obras.glb` | Construções grandes (`obra_i`), salões (`salao_i`) e os dois cascos (`:58-63`) |
| `cenario` (`P/Scenery.swift`) | `v-fixo-K.glb`, `v-formas-K.glb` | Peças únicas juntas por quadrado de 128 m; formas que se repetem |
| | `v-lugares.bin`, `casco-lugares.bin` | Lugares das cópias da vila, inclusive as que o app acrescenta; barcos na areia, vistos até 900 m |
| | `vila.json`, `texturas/v_N.webp` | Materiais, nomes e ligação entre peça e forma |
| `regiao` | os mesmos, com prefixo `r` | Mobília das vilas do lago e dos portos |

Cada vértice do chão leva: UV0 = (x/768; −z/768), UV1 e UV2 = tom da terra e distância até o lago, e a cor do morro visto de longe (`P/Land.swift:17-20`). Nas casas e no cenário: UV0 em metros ou da textura, UV1 com céu visível ou vento, UV2 e UV3 com o tom, que pode passar de 1 (`P/Town.swift:1-2`; `P/Scenery.swift:39-51`).

**O que o projeto Unreal de teste, ainda não publicado, montava na cópia lida em 28/12/2026.** `F/importar.py` traz tudo com Nanite, menos as peças transparentes. `F/mapa.py` monta `/Game/GTA/Mapas/Cafarnaum` com chão, casas, cenário fixo, cópias `v` e `casco`, lago, céu e quatro vistas. As cópias `r` da região não são postas (`F/mapa.py:197-198`). Sem o chão da região, tudo além de 1.550 m do centro é pulado (`:95,113`). O ator `APlacings` (`Source/GrandTestament/Placings.cpp`) faz em C++ o mesmo que `copias()`.

**Tabelas.** `tools/unreal/tabelas.mjs` grava 23 tabelas ([P00 §5](00-planta.md#5-as-tabelas-de-dados)). Catorze vêm de `ios/Dados`, entre elas `DT_Vilas` (seis vilas distantes), `DT_Marcos` (10) e `DT_Trilhas` (30). Nove vêm do jogo rodando, por dois gravadores: `DT_Obstaculos` (92.633 caixas), `DT_Copas` (1.377), `DT_Portas` (2.599), `DT_Objetos` (6.584), `DT_PecasSoltas` (8.012), `DT_Toldos` (1.486), `DT_Bancas` (1.460), `DT_Moradores` (17.261) e `DT_Gestos` (6). Todas estão na pasta de trabalho `tabelas/`, que não está no repositório. `tools/unreal/importar-tabelas.py` ainda não rodou no editor, como diz a sua segunda linha.

`P/Count.swift` imprime a contagem completa com o comando `conta`. As saídas do exportador e os JSON novos (`ponte-json/`) estão em pastas de trabalho, não publicadas. O total de obras não foi conferido.

## 22. O que falta

Isto é um retrato da cópia do projeto lida na manhã de 28/12/2026; hoje ele pode ter mais ([P00 §8](00-planta.md#8-o-que-o-unreal-já-tem)).

| Falta | Hoje | Consequência se ficar assim |
| --- | --- | --- |
| Colisão das caixas | `DT_Obstaculos` e `DT_Copas` estão escritas e fora do projeto. No mapa há só os triângulos do chão e das peças fixas | Ele atravessa bancas, muros, árvores e carroças repetidas |
| Portas | A forma vem do exportador, sem lugares (`P/Scenery.swift:112,158`); os lugares estão em `DT_Portas`, fora do projeto | Casas sem folha, sem abrir nem fechar |
| Objetos soltos | A forma vem do exportador; os lugares dos 6.584 estão em `DT_Objetos` e as peças deles em `DT_PecasSoltas`, fora do projeto | Nada para empurrar, pegar ou quebrar |
| Cobertura do solo (pedrinhas, palha, folhas, ervas) | Forma sem lugares | Chão nu de perto |
| Toldos e rede vivos | `moveis.bin` não é exportado. Dos toldos vão a forma simples, de longe, e os lugares (`DT_Toldos`) | Panos duros e simples a dois metros do olho |
| Peças postas a cada quadro (poço, ofícios, moinho, chama, cabo e carga do porto, remos, leme) | Forma sem lugares | Poço sem balde, porto sem guincho, barco sem remo |
| Barcos na água | Só os encalhados têm lugar | Lago vazio |
| Píeres | A malha vai com o cenário. Faces de rocha, postes e tábuas não têm arquivo de colisão | Píer sem apoio exato e sem queda na água |
| Terra além de 15,36 km | Não é gravada. As casas e obras das vilas distantes são | Nazaré, Caná, Naim, Daberate e Gadara ficam sem chão |
| Mundo sem fim | Não existe no Unreal | O mapa acaba em uma borda. A regra 1 cai |
| Estradas, praças calçadas e terra pisada da região | Faltam no material | A região parece campo contínuo |
| Bosque e culturas | Só formas | Região sem árvores e campos vazios |
| Templo | Não é exportado | A missão não tem cenário |
| Lamparinas à noite | Peças separadas, mas fora do mapa | Noite sem luz |
| Vento | Está nos vértices e não é usado | Plantas paradas |
| Onda do jogo | O material usa outra | Barco e nadador fora da superfície |
| Chuva, molhado, poças, relâmpago | Nada | Um só tempo |
| Hora do dia | Um sol fixo, em outra direção | Uma só hora |
| Regras | `GTABridge` exporta só `gta_ready` | Todas as fórmulas deste capítulo teriam de ser reescritas |

`Gergesa` fica dentro de ±15.360 m e tem chão. As outras cinco vilas distantes têm x ou z acima desse limite (calculado com a [seção 10.1](#101-vilas)).

## 23. Ordem de construção (sugestão)

Esta ordem é uma sugestão. Cada passo termina com algo que se pode ver e medir.

1. **Onde vivem as regras.** Decidido em 28/12/2026: os sistemas do Unreal movem corpo, objetos, água e barcos, e o Swift dá dados e números ([P00 §2](00-planta.md#2-a-decisão-de-que-tudo-depende)). Este capítulo é, portanto, a especificação.
2. **Importar as caixas.** `DT_Obstaculos` e `DT_Copas` já existem; faltam píeres (tábuas) e faces de rocha. Prova: andar do início à praia e bater em cada banca, com o mesmo resultado nas duas versões.
3. **Importar o que se move.** `DT_Portas`, `DT_Objetos` e `DT_PecasSoltas` já existem; faltam os barcos e os lugares das peças postas a cada quadro. Prova: contagens iguais às da tabela.
4. **Acertar o sol.** Pôr as 16,12 h (Yaw 15, Pitch −35) e comparar a mesma vista nas duas versões.
5. **Ligar a onda do jogo** ao lago e pôr um barco nela.
6. **Hora e tempo.** As tabelas 18.2 e 19.3 viram curvas. Chuva, molhado e lamparinas vêm em seguida.
7. **Panos, rede e vento.**
8. **Região.** Cópias `r`, estradas, bosque, terra em volta e a continuação sem fim.
9. **Barro que quebra**, com interior.
10. **Templo**, como mapa próprio.

Para a terra sem fim, há duas ideias, ambas sugestão: World Partition com ladrilhos de 1.536 m para os 61.440 m, e ladrilhos espelhados criados em volta do jogador além disso. O espelho é uma conta simples (`fold`), e a inclinação na borda é plana, sem linha visível. As coordenadas grandes do Unreal 5 suportam as distâncias, mas o jogo limita a 1.000 km.

**Conferências rápidas**, com o resultado que o jogo dá:

| Conferência | Resultado esperado |
| --- | --- |
| Lago | Z = 0 em toda parte, com ±4,5 cm de onda na brisa |
| Início da visita | X −910, Y 3.510, sobre o chão |
| Sinagoga | X −6.260, Y 17.400, Yaw +5,7 |
| Porta de casa | 154 × 218 cm; abre em 0,69 s |
| Degrau de 26 cm | sobe. De 27 cm, para |
| Água de 96 cm | começa a nadar |
| Cesto no caminho | não prende ninguém |
| Ponta do píer sem corda | ele cai na água |
| Um dia sem dormir | 28,5 min |

## 24. Lacunas e coisas conhecidas por terminar

1. O botão "Voltar a lugar seguro" contraria uma regra do projeto e ainda está no menu do app ([`App/MenuView.swift:138`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/MenuView.swift#L138)).
2. O saco com clipes (erguer, carregar, cair) e a corda simulada existem em dados e no motor, mas não foi encontrado uso no app.
3. O mergulho livre da versão web não foi portado. No Unreal também não há regra para ele.
4. [`ios/ARQUITETURA.md`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/ARQUITETURA.md) lista como pendente a banca que balança com o vento e a carroça que se empurra. A carroça é obstáculo fixo.
5. Só barro quebra. Cesto, caixote e móveis não quebram. A régua de aceitação (`unreal/CRITERIOS.md`) pede cesto e caixote com interior.
6. Os dez marcos (Tabor, Séforis, Hipos e outros) são nomes e lugares. Não foi encontrada construção nem água própria neles.
7. A terra entre 15,36 e 30,72 km foi feita de alturas conhecidas, e não de um levantamento. A certeza de cada lugar está em [`ios/tools/mundo/LEIA-ME.md`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/tools/mundo/LEIA-ME.md).
8. O código pede quantidades de obras por vila, e a contagem final depende do terreno. O número real precisa do comando `conta`, que não foi rodado para esta parte.
9. A unidade física das forças do remo, da luz e do vento por vértice não está escrita no código.
10. A profundidade real do lago não existe nos dados. O fundo é do jogo, com até 9 m.
11. As medidas da mesa baixa e da arca da casa de Jesus estão em `G/Home/HomeFurniture.swift` e não foram copiadas aqui.
12. Dentro do lago da região, a origem das alturas do fundo em `galilee-r17.bin` não foi conferida.

---

[← 01 · O herói, os controles e a câmera](01-heroi.md) · [Próxima: 03 · Gente e animais →](03-gente.md)
