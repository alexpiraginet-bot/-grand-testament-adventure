# Arquitetura do mundo aberto no iPhone

Pedido de Alex em 22/12/2026: o vídeo "Pescadores de gente" é o piso de qualidade, e o mundo inteiro segue a mesma
estrutura, cheio, povoado e com boa física. Este documento diz como. O histórico das escolhas de motor está em
[`PLANO.md`](PLANO.md); o destino de cada módulo da web, em [`MAPA-MODULOS.md`](MAPA-MODULOS.md).

O vídeo é uma imagem gerada por IA, não a gravação de um motor. Serve de alvo de composição, luz, densidade e ritmo.
A distância até ele é mostrada com fotos do jogo, nunca só afirmada.

## 1. Camadas

```
Dados     relevo, ruas, casas, rotas, falas          public/, ios/Dados/           (a web é a fonte)
Oficina   scripts que modelam, simulam e assam       ios/tools/ (Node, Blender)    → ios/Assets/*.bin
Regras    GTACore: mundo, preenchimento, gente,      Swift puro, testado no Linux e no Mac
          física, missões, câmera, luz, som
Imagem    App: Metal, MetalFX, interface             só compila no Mac
Prova     prévia em CPU, testes, simulador, nota     ios/tools/previa, ios/.github, seção 7
```

Uma camada só conhece as de cima. A regra de jogo nunca importa Metal, por isso o mesmo código roda na prévia deste PC.

## 2. Mundo dividido em células

| Parte | Como fica | Estado em 22/12/2026 |
| --- | --- | --- |
| Relevo | 30 km × 30 km medidos, com a vila em grade mais fina no meio; em volta, 61 km × 61 km modelados, que continuam como espelho de si mesmos | pronto; fora dos 30 km o relevo é modelado |
| Cidades e estradas | Cafarnaum, Corazim, Betsaida, Magdala, Genesaré e Tiberíades; mais longe Nazaré, Caná, Naim, Daberate, Gadara e Gergesa | pronto; feira, casas mobiliadas, poços e gente em todas |
| **Nenhuma parede invisível** | o que segura o herói é desenhado; `OpenWorldTests` anda para fora de todas as bordas e `testSurvey` mostra cada parada no mapa | pronto |
| Peças assadas | cada forma existe uma vez na memória; cada lugar guarda só posição, giro, escala e cor (32 bytes) | pronto |
| **Preenchimento** | regras colocam bancas, barcos, redes, cestos, lenha, cercas e pedras em qualquer cidade, estrada ou margem | **em construção**: `GTACore/Fair` |
| Carga por células | o preenchimento e a gente de cada região nascem quando ele se aproxima e somem depois | gente: pronto; objetos: a fazer |
| Longe | cada forma cara tem uma versão simples, e a cidade inteira vira uma silhueta | casas e barcos: pronto; preenchimento: a fazer |

A colocação por regra, e não à mão, é o que permite um mundo grande com equipe pequena. É o caminho descrito pela
Guerrilla para a vegetação de *Horizon Zero Dawn* e pela Ubisoft para *Far Cry 5* (fontes no fim). As nossas regras são
próprias e determinísticas: a mesma semente dá sempre o mesmo mundo, e o teste confere.

**Regras de colocação.** Nada fica sobre o caminho do herói, na frente de portas, dentro de parede, na água ou em ladeira
que a peça não aceite. Cada objeto sólido entra ao mesmo tempo no desenho, na colisão do herói, na dos objetos e no
mapa de passagem da multidão. Não existe objeto só pintado.

## 3. Gente

- Papéis com rotina: vendedor, comprador, carregador, pescador, tecelão, quem busca água, quem conversa.
- Cada papel nasce de um lugar do preenchimento. Mais bancas trazem mais gente, sem lista à parte.
- Detalhe por distância: corpo completo com dedos perto, malha média, silhueta animada longe.
- Uma pessoa sem malha revisada não aparece. Nenhum corpo de primitivas ou em A-pose.

### A hora da vila (`GTACore/Home`)

- `DayClock` guarda dia e hora; `DayCourse` dá a luz de cada hora. Um dia inteiro sem dormir leva cerca de 29 minutos de jogo, e a opção
  "O dia passa enquanto você joga", em Ajustes, devolve a luz fixa de antes.
- Uma missão pede a hora com `play.ask(.sunset)`, que chama `game.turn(to:)`. Enquanto a cena dura, `HomeDays.hours` segura o relógio. Dormir ou descansar solta as horas,
  e `returnToScene` as devolve perto do objetivo. Perto de um objetivo sem hora marcada, o dia espera no fim da tarde.
- `sendHome` leva para casa, à noite, quem ficou de uma missão e quem foi curado na rua. `StreetHours.isOut` decide por um número da pessoa, e não por sorteio.
- `StreetHours` diz quem está na rua. Quem o jogador vê anda até uma porta (`WayHome`); quem ele não vê já está em casa. Nada some à vista.
  `StreetCrowd.isClosed(banca)` responde se a banca está fechada, e `StallGoods` recolhe a mercadoria onde ninguém olha.
- `BedRest` leva o corpo até a cama, `SleepPose` o deita e `BedCover` dá à manta a forma do que está embaixo dela. `greetMorning` traz o dia novo.
- O registro da casa tem chave própria ao lado do da vila, e um progresso antigo abre sem ele.

### Os gestos livres (`GTACore/Game/FreeGestures.swift`)

- `FreeGesture` lista o que ele pode fazer em qualquer lugar. `known` diz quais já existem e aparecem no leque de botões; os outros têm o lugar guardado.
- `refusal(gesto)` responde nulo, ou o motivo em português, que o leitor de tela fala. Mãos ocupadas, água, barco, jumento, cama e cena passam na frente.
  Num passo de missão que só pede para andar, ele continua livre.
- O jogo pede com `GameInput.gesture`; o resto é da simulação. O analógico, uma ação, uma cena ou a caminhada automática encerram o gesto. Sentado, ele primeiro se levanta.
- O corpo é o de `CarePose` (`hold`) e o de `GroundSeatPose` (`seat`). Sentado, `ClothSheet.seated` solta as dobras da túnica: firme como na sela, ela ficava de pé sobre os joelhos.
  Enquanto ele está no chão, as canelas não são desenhadas, e sentado também os pés não (`SkinnedModel.count(seated:)`): o pano nunca cai igual duas vezes, e uma dobra que escorregasse os mostraria.
- `Resident.heed` faz quem está perto parar e olhar; `StreetActivity.witnesses` limita quantos. Quem foi abençoado fica em `GestureMemory`, no registro das missões, e o cumprimenta por isso.
- Ensinar, Repartir o pão e Chamar estão em `StreetGestures.swift`, e quem vem até ele é movido por `StreetCircle.swift`, não por `StreetMotion`: `crowd.guests` diz quem são.
  Cada um passa por `asked`, `coming`, `staying`, `following` e `leaving`, e no fim está de novo no que fazia. `places` só devolve lugares com chão livre e olhar livre até ele.
- `FreeGestures.view` pede à câmera uma volta para mostrar quem chegou, uma vez por gesto. Se o jogador mexer nela, o pedido cai.
- O que cada gesto faz e os limites de cada um estão em `GESTOS.md`.
- Fala inventada de Jesus não existe aqui. O que ele ensina vem de `Dados/missoes/textos/mc-semeador.json`. O versículo sobre a oração (Mc 1:35 ou 6:46) vem de `Dados/missoes/textos`, e a resposta de quem foi abençoado leva o rótulo "Narrativa do jogo".

## 4. Física

| Sistema | Motor | Estado |
| --- | --- | --- |
| Andar, correr, degraus, escalar, nadar, montar | `Traversal` e `VillagePhysics`, próprios | pronto |
| Cestos, jarros, bancos e tábuas soltos | Jolt 5.7.0 | pronto |
| Barcos flutuando, rede lançada, respingo | próprios, sobre a mesma onda que é desenhada | pronto |
| Toldos, varais e redes ao vento | dobra no vértice, com rajada comum a tudo | varais: pronto; toldos: a fazer |
| Banca que balança, carga que cai, carroça empurrada | Jolt, a partir do preenchimento | a fazer |
| Multidão que abre passagem e reage a esbarrão | `StreetMotion` | pronto, falta densidade |

## 5. Um quadro na GPU do iPhone

A GPU da Apple trabalha por blocos da tela em memória interna. Cada troca de passe grava e relê a imagem toda, então
o desenho usa poucos passes grandes, e o que não sai do passe fica sem memória (`memoryless`).

```
1  sombra do sol       2 cascatas; perto, a borda abre com a distância   pronto
2  reflexo do lago     metade da resolução, só quando há água à vista   pronto
3  cena                HDR, MSAA 4× na memória do bloco                 pronto
4  sombra de contato   profundidade → oclusão e sol na poeira, a 1/2    pronto
5  tons e película     ACES, exposição, névoa, borrão, brilho           pronto, brilho a fazer
6  ampliação           MetalFX espacial hoje; temporal depois           temporal a fazer
```

O MetalFX temporal pede o deslocamento de cada ponto entre dois quadros, também para corpos animados. Entra depois da
sombra de contato, e só com medição num iPhone.

As pegadas não têm passe nem malha: `Footprints` guarda onde cada sola apoiou, e o chão lê as que estão perto numa tabela
do quadro (`PrintField`, o mesmo desenho nos dois lados).

A poeira dos passos (`StepDust`) e os ciscos que brilham nos feixes de sol são quadrados desenhados no fim da cena, sem passe
e sem textura. O sol é lido por vértice; perto do chão a nuvem some aos poucos pela altura dele, porque a profundidade da cena
não pode ser lida ali.

O borrão do movimento da câmera (`OpenShutter`) mora no passe dos tons. O caminho de cada ponto sai da profundidade e das câmeras
deste quadro e do anterior, medidas a partir do olho: a origem que anda de 256 em 256 m não entra na conta. Corte de câmera, pausa,
giro do aparelho e a descida do céu (`goingAlong` nulo) não borram. Quem caminha com ele, discípulo ou gente da rua, fica nítido.

## 6. Orçamento por quadro

São **metas de projeto, sem medição** em aparelho. Um iPhone físico decide.

`bash ios/tools/previa/previa.sh orcamento` conta 26 vistas na prévia e reprova a que passar do limite escrito em `ios/tools/previa/orcamento.json`. Rodar antes de
entregar qualquer mudança que ponha algo na cena. `"contar": true` num pedido da prévia mostra os números de cada passe.

| | alto | ultra | máximo |
| --- | --- | --- | --- |
| Triângulos visíveis | 0,8 milhão | 1,4 milhão | 2,2 milhões |
| Chamadas de desenho | 700 | 1.000 | 1.400 |
| Pessoas com corpo | 60 | 100 | 160 |
| Memória do cenário | 250 MB | 350 MB | 450 MB |

Contado em 27/12/2026. **Olhando para um lado só**, os onze lugares fotografados no alto e os três no ultra estão dentro das metas de triângulos e de chamadas. Quem joga gira a câmera, e **numa volta
inteira nem todos cabem**. O pior de 16 direções em cada coluna, com o aparelho deitado; a cena e as chamadas são as que têm meta:

| Volta inteira | Cena, alto | Reflexo, alto | Chamadas, alto | Cena, ultra | Reflexo, ultra | Chamadas, ultra |
| --- | --- | --- | --- | --- | --- | --- |
| Magdala, rua | **885 mil** | 0 | 517 | 1,37 milhão | 0 | 556 |
| Cafarnaum, aguaceiro | 798 mil | 626 mil | **825** | 1,03 milhão | 749 mil | 895 |
| Terraço | **860 mil** | 0 | 592 | 1,10 milhão | 0 | 655 |
| Sala de teto aberto (Mc 2) | 556 mil | 0 | 497 | 1,31 milhão | 0 | 522 |
| Praia da primeira missão | **1,19 milhão** | 1,09 milhão | **920** | 1,40 milhão | 1,21 milhão | 991 |

Em **negrito**, o que passa da meta. O que isso quer dizer, sem enfeite:

- No alto, Magdala passa 11%, o terraço 7% e a praia 49% da meta de triângulos; o aguaceiro e a praia passam da meta de chamadas. No ultra tudo cabe, com a praia encostada no limite.
- O limite dessas voltas em `orcamento.json` é o custo de hoje mais 8%, e não a meta. Ele impede que piore; não diz que está bom.
- A meta não conta o reflexo nem as sombras. Na praia, cena e reflexo somam na mesma direção 2,27 milhões de triângulos no alto e 2,60 no ultra, a conta mais alta das voltas.
- O **máximo não foi contado**, em direção nenhuma. Dezesseis direções também não são todas: em Magdala, vinte acharam 932 mil.
- São triângulos e chamadas, não tempo. Quantos quadros isso dá num iPhone, ninguém mediu.

O espelho do lago só é desenhado quando há água ou areia molhada na imagem e nenhuma parede a esconde inteira, e **nunca debaixo de um teto**: a sala de teto aberto gastava nele mais de um milhão
de triângulos sem mostrar uma gota.

**Quando o aparelho não dá conta** (`QualityPace`, regras testadas no pacote, **sem medição** num iPhone): morno, a imagem encolhe 8%; quente ou em Pouca Energia, vale o nível de
baixo, e o essencial tem um degrau próprio; crítico ou em Pouca Energia, 30 quadros. Três segundos seguidos com quadros perdidos e a placa ocupada encolhem a imagem 10%, até 70%, e ela volta
devagar. Quando o iOS avisa que falta memória, ficam só as paredes que estão à vista, e a reserva
de paredes volta depois de 30 segundos calmos com 200 MB livres (o dobro da espera, até 8 minutos, se o aviso se repetir logo). Os dois números são escolha, sem medição. Uma casa fica
com a parede que mostra até a próxima existir. O que só serve para montar o cenário sai da memória depois da abertura.

### Quanto custa cada técnica de imagem

**Contado no código dos shaders, sem medição** de tempo. São leituras de textura por ponto da imagem desenhada (antes da ampliação), no pior caso
de cada nível; a memória é conta com a maior imagem de cada nível (1,6, 2,3 e 3,0 milhões de pontos). Quente ou em Pouca Energia, a borda da
sombra, a luz do ar, a luz que atravessa, as pegadas, a poeira e o borrão usam os números do nível de baixo; mapas, reflexo e sombra de contato ficam como foram carregados.

| Técnica | essencial | alto | ultra | máximo | Passe e memória |
| --- | --- | --- | --- | --- | --- |
| Ruído procedural | igual | igual | igual | igual | nenhuma leitura; o shader chama `noise` em até 3 lugares na parede, 16 no chão e 19 na água, nem todos no mesmo ponto |
| Mapas de normais | 1 a 2 na parede, 3 no chão, mais 2 a 4 na rua, 1 em gente e objetos | igual | igual | igual | sem passe; texturas de 512 no essencial, 1024 nos outros |
| Mapas de aspereza | na mesma leitura das normais em parede e rua; 1 em gente, objetos e chão | igual | igual | igual | sem passe |
| Sombra de contato | não tem | 17 por ponto da meia imagem, 17 para juntar, 5 nos tons: 13,5 | 13,5 | 13,5 | 2 passes à metade; 13, 18 e 24 MB com a profundidade guardada |
| Céu fotografado | 1, com 1 a mais em cada troca de céu e 1 nas estrelas | igual | igual | igual | sem passe |
| Sombra suave | 4, borda de uma largura só | 14 perto dele, 9 longe | 20 perto, 9 longe | 28 perto, 16 longe | os 2 passes que já existiam; mapas de 8, 34, 75 e 134 MB |
| Reflexo plano | só o céu | cena de novo a 35% do lado | a 45% | a 50% | 1 passe quando há água à vista; 2, 6 e 9 MB; 1 leitura na água |
| Luz que atravessa | não tem | pano fino lê a sombra também do lado escuro; folha, nada a mais; na pele, nada | igual | igual | sem passe |
| Partículas | chuva 1.100 | poeira 30, ciscos 300, chuva 2.200 | 48, 500, 3.400 | 64, 900, 5.200 | sem passe e sem textura; sombra lida por vértice, até 4 |
| Luz volumétrica | não tem | 10 por ponto da meia imagem: 2,5 | 14: 3,5 | 20: 5 | nos passes da sombra de contato; dos MB dela, 3, 5 e 6 |
| Borrão de movimento | não tem | 0 parado, 1 quando a câmera anda, 6 onde algo passa depressa | 0, 1, 7 | 0, 1, 9 | no passe dos tons; 416 bytes por quadro. Em volta dele, mais 1 por amostra |
| Correção de cor | 2 | 2 | 2 | 2 | no passe dos tons, e 96 leituras por quadro para medir a luz |
| Pegadas | não tem | 96 | 160 | 240 | sem passe; tabela de 17 KB por quadro, até 4 pegadas por ponto do chão |

O que as técnicas novas de 27 e 28/12/2026 (sombra suave, luz volumétrica, borrão) somaram num ponto ao sol, perto dele, numa corrida: 13 a 14 leituras no alto,
21 a 22 no ultra e 26 no máximo. Se um iPhone não der conta, a ordem sugerida para cortar é: amostras da borda da sombra, depois da luz do ar, depois do borrão.

## 7. Como uma mudança é aceita

1. **Quinze lugares fixos** do mundo são fotografados antes e depois, com a mesma câmera e a mesma hora.
2. **Antes e depois lado a lado** vão para Alex e para o diário. Sem o par, a mudança não conta como feita.
3. **Testes** do núcleo passam, e as referências da web continuam iguais.
4. **Nota de um revisor que não construiu nada**, de 0 a 10, contra o quadro equivalente do vídeo: luz, chão, casas,
   água, gente, objetos, enquadramento, mapa e painel. No máximo duas rodadas por etapa.
5. **Mac do GitHub**: o app compila, os toques passam e as fotos do simulador saem. Só então se diz "roda no iPhone simulado".

Desempenho, calor e memória só existem com um iPhone na mão. Até lá, ficam escritos como "sem medição".

## 8. Ordem

| # | Entrega | Pronto quando |
| --- | --- | --- |
| A | Preenchimento de Cafarnaum e da praia | rua e praia com a densidade do vídeo |
| B | O mesmo em todas as cidades, estradas e margens | nenhum dos quinze lugares parece vazio |
| C | Sombra de contato, sol na rua, céu e brilho | nota de luz e chão igual ou maior que 7 |
| D | Mais gente, por papel, em toda cidade | 30 ou mais pessoas no quadro da feira |
| E | Física do preenchimento | banca, carga e carroça reagem ao herói |
| F | Mapa em relevo, objetivo, discípulos e versículo como no vídeo | toques do simulador passam |
| G | MetalFX temporal e medição | iPhone físico |

## Fontes

Lidas em 22/12/2026. Das palestras da GDC só a página e, na de *Horizon*, o PDF público estão abertos; nenhum número delas foi usado aqui.

- Anthropic: [Prompting Claude Opus 5.6](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-6) e [What's new](https://platform.claude.com/docs/en/models/opus-5-6/whats-new-opus-5-6). Não há guia oficial da Anthropic sobre motores de jogo; as páginas dizem que o modelo constrói cenas 3D e simulações por código e que o visual melhora quando se pede acabamento.
- [Getting the most out of Opus 5.6](https://claude.dev/blog/getting-the-most-out-of-opus-5-6/): nota objetiva, revisor que não participou, segunda rodada com limite.
- Apple: [Game Porting Toolkit, guias para agentes](https://github.com/apple/game-porting-toolkit) (GPU por blocos e MetalFX temporal), [GPU do A19](https://developer.apple.com/videos/play/tech-talks/111431), [Metal na WWDC26](https://developer.apple.com/wwdc26/guides/metal/).
- [Colocação procedural em *Horizon Zero Dawn*](https://www.guerrilla-games.com/media/News/Files/GDC2017_VanMuijden_GPUBasedProceduralPlacementInHorizonZeroDawn.pdf), [relevo de *Far Cry 5*](https://gdcvault.com/play/1025261/), [HLOD na documentação da Epic](https://dev.epicgames.com/documentation/en-us/unreal-engine/world-partition---hierarchical-level-of-detail-in-unreal-engine).
