[← Planta para Unreal](../README.md)

# 03 · Gente e animais

Esta parte descreve quem vive no mundo do jogo: os moradores das ruas, os doentes e atormentados, os discípulos, quem para e escuta, os jumentos e as galinhas. Ela decide quantas pessoas existem, como cada uma passa o dia, como responde aos seis gestos de Jesus, como a cura acontece e o que muda na vida depois dela. Serve a quem vai construir a multidão, os gestos, as curas ou os animais. Quem quer só conhecer o projeto pode começar pela [planta geral](00-planta.md). As palavras que você não conhecer estão no [glossário](../glossario.md).

> **Isto é um plano.** Nenhuma etapa dele foi cumprida no Unreal ainda. Os números desta parte vêm do jogo em Swift, que existe e roda no simulador; ele ainda não rodou num iPhone físico. À parte, há um projeto de teste no Unreal, ainda não publicado; a [P00 §8](00-planta.md#8-o-que-o-unreal-já-tem) diz o que ele tinha quando a planta foi escrita.

**De onde vêm os números.** Do código do jogo em Swift, no commit público `b6f3773`, do ramo `claude/ios-nativo-swift-250a68`. Quando um documento e o código discordam, vale o código, e a discordância está anotada.

**Como ler as fontes.** Um caminho sem pasta inicial parte de `ios/GTACore/Sources/GTACore/`. `App/` é `ios/App/`. `arquivo:linha` é o lugar no commit acima; `:linha` sozinho é outra linha do arquivo citado antes. Nas [seções 10](#10-os-seis-gestos) a 12, `FG`, `SG` e `SC` são `Game/FreeGestures.swift`, `Game/StreetGestures.swift` e `Game/StreetCircle.swift`. O que começa por `unreal/`, e os arquivos `importar.py`, `importar-movimento.py`, `mapa.py`, `filme.py`, `jogar.py` e `Placings.cpp`, são do projeto Unreal, ainda não publicado, assim como a ponte `GTAExport` e a biblioteca `GTABridge`: a citação diz de onde a informação veio, mas o arquivo ainda não pode ser aberto. "Não encontrado" quer dizer que a leitura do código não achou a informação. "Sugestão" marca uma ideia para o Unreal que ninguém experimentou.

<details>
<summary><b>Conteúdo desta parte</b> (toque para abrir)</summary>

- [1. Regras fixas que valem aqui](#1-regras-fixas-que-valem-aqui)
- [2. Do jogo para o Unreal: lugar, rumo, escala, ritmo](#2-do-jogo-para-o-unreal-lugar-rumo-escala-ritmo)
- [3. Quantas pessoas e quanto cada qualidade mostra](#3-quantas-pessoas-e-quanto-cada-qualidade-mostra)
  - [3.1 Quem existe no mundo](#31-quem-existe-no-mundo)
  - [3.2 Orçamento por qualidade](#32-orçamento-por-qualidade)
  - [3.3 Quem fica ativo a cada instante](#33-quem-fica-ativo-a-cada-instante)
- [4. Corpos, guarda-roupa e tintas](#4-corpos-guarda-roupa-e-tintas)
  - [4.1 As figuras prontas](#41-as-figuras-prontas)
  - [4.2 Papéis](#42-papéis)
  - [4.3 Medidas sorteadas de cada pessoa](#43-medidas-sorteadas-de-cada-pessoa)
  - [4.4 Tintas](#44-tintas)
- [5. O desenho de perto e de longe](#5-o-desenho-de-perto-e-de-longe)
- [6. Quem mora na rua: elenco, rotas, trabalho, viajantes](#6-quem-mora-na-rua-elenco-rotas-trabalho-viajantes)
  - [6.1 Ordem em que o elenco é criado](#61-ordem-em-que-o-elenco-é-criado)
  - [6.2 Propósitos](#62-propósitos)
  - [6.3 Em volta das bancas](#63-em-volta-das-bancas)
  - [6.4 Trabalho e ferramentas](#64-trabalho-e-ferramentas)
  - [6.5 Cestos](#65-cestos)
  - [6.6 Viajantes das estradas](#66-viajantes-das-estradas)
  - [6.7 Outras cidades](#67-outras-cidades)
- [7. As horas do dia](#7-as-horas-do-dia)
- [8. Andar, desviar, esbarrar, pedir passagem](#8-andar-desviar-esbarrar-pedir-passagem)
  - [8.1 Corpos e espaço](#81-corpos-e-espaço)
  - [8.2 Decisão e movimento](#82-decisão-e-movimento)
  - [8.3 Esbarrão](#83-esbarrão)
  - [8.4 Pedir passagem](#84-pedir-passagem)
- [9. Conversa e guia do poço](#9-conversa-e-guia-do-poço)
  - [9.1 "Falar"](#91-falar)
  - [9.2 Guia do poço](#92-guia-do-poço)
- [10. Os seis gestos](#10-os-seis-gestos)
  - [10.1 Tempos e recusas comuns](#101-tempos-e-recusas-comuns)
  - [10.2 Orar](#102-orar)
  - [10.3 Abençoar](#103-abençoar)
  - [10.4 Sentar-se](#104-sentar-se)
  - [10.5 Ensinar](#105-ensinar)
  - [10.6 Repartir o pão](#106-repartir-o-pão)
  - [10.7 Chamar](#107-chamar)
  - [10.8 Poses](#108-poses)
- [11. O círculo: quem vem, fica, segue e vai embora](#11-o-círculo-quem-vem-fica-segue-e-vai-embora)
- [12. O que as pessoas lembram](#12-o-que-as-pessoas-lembram)
- [13. Doentes e atormentados: encontrar, curar, libertar](#13-doentes-e-atormentados-encontrar-curar-libertar)
  - [13.1 As oito aflições](#131-as-oito-aflições)
  - [13.2 As vidas](#132-as-vidas)
  - [13.3 Onde e quando aparecem](#133-onde-e-quando-aparecem)
  - [13.4 O encontro e a mão](#134-o-encontro-e-a-mão)
  - [13.5 Depois do toque](#135-depois-do-toque)
- [14. A vida depois da cura e a porta ao pôr do sol](#14-a-vida-depois-da-cura-e-a-porta-ao-pôr-do-sol)
  - [14.1 Vizinhos curados](#141-vizinhos-curados)
  - [14.2 A porta da casa de Simão](#142-a-porta-da-casa-de-simão)
  - [14.3 Memória das curas](#143-memória-das-curas)
- [15. As pessoas de cena](#15-as-pessoas-de-cena)
- [16. Os discípulos](#16-os-discípulos)
  - [16.1 Quem são](#161-quem-são)
  - [16.2 O chamado](#162-o-chamado)
  - [16.3 Como o seguem](#163-como-o-seguem)
- [17. Outros grupos: pescadores nos barcos, portos e o pátio do Templo](#17-outros-grupos-pescadores-nos-barcos-portos-e-o-pátio-do-templo)
- [18. Animais](#18-animais)
  - [18.1 O que existe](#181-o-que-existe)
  - [18.2 Onde vivem](#182-onde-vivem)
  - [18.3 Comportamento](#183-comportamento)
  - [18.4 Cuidar dos animais](#184-cuidar-dos-animais)
- [19. O jumento: carinho, assobio, condução e montaria](#19-o-jumento-carinho-assobio-condução-e-montaria)
  - [19.1 Amizade](#191-amizade)
  - [19.2 Montaria](#192-montaria)
- [20. Peixe e pesca](#20-peixe-e-pesca)
- [21. O que o Unreal já tem e o que falta](#21-o-que-o-unreal-já-tem-e-o-que-falta)
- [22. Ordem de construção e provas de aceitação](#22-ordem-de-construção-e-provas-de-aceitação)
- [23. Lacunas](#23-lacunas)

</details>

---

## 1. Regras fixas que valem aqui

| Regra do projeto | O que ela obriga nesta parte |
|---|---|
| Jesus está sempre ereto, em postura de comando, com rosto original. | Em todo gesto e em toda cura as costas ficam longas e o peito aberto. Para alguém no chão ele desce sobre um joelho, em vez de se curvar ([`Hero/CarePose.swift:1-3`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Hero/CarePose.swift#L1-L3)). Sentado no chão ele mantém o tronco ereto (`Hero/GroundSeatPose.swift`). Conferir sempre de perfil. |
| Deus nunca é personagem. | Nenhuma pessoa, voz ou rosto representa Deus. O tormento aparece como sombra no corpo de quem sofre, nunca como criatura. |
| Só adultos. | Nenhuma figura, altura ou papel de criança existe no código. As alturas da rua vão de 1,54 a 1,83 m. |
| Citação é literal e leva "Bíblia Livre · referência". Fala autoral leva "Narrativa do jogo". | Toda fala de morador, discípulo, doente ou parente é autoral. Só os versículos listados nas [seções 10](#10-os-seis-gestos) e 13 são citações. |
| A Bíblia orienta e nunca tranca o mundo. | Nenhum gesto, cura ou conversa depende de leitura ou de missão concluída. |
| Nenhuma barreira invisível. | Uma pessoa a até 8 m é sempre desenhada, para ninguém virar um obstáculo que não se vê ([`Townspeople.swift:110`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Townspeople.swift#L110)). |
| Nenhum teleporte para resgatar o jogador. | Quando alguém tranca a rua, é a pessoa que cede ([seção 8](#8-andar-desviar-esbarrar-pedir-passagem)). O herói parado nunca é empurrado. |
| Nenhum humano feito de formas simples como substituto. | Quem não tem malha pronta não aparece ([`PersonMesh.swift:2`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/PersonMesh.swift#L2), [`Calling/Disciple.swift:2-3`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Calling/Disciple.swift#L2-L3), `App/Living.swift`). O mesmo vale para os animais ([`Fauna/AnimalModel.swift:1-2`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/AnimalModel.swift#L1-L2)). |

---

## 2. Do jogo para o Unreal: lugar, rumo, escala, ritmo

O jogo mede em metros: x para leste, z para o sul, y para cima. O rumo é em radianos, 0 é o norte (menos z) e cresce no sentido horário. A direção de um rumo `h` é `(x, z) = (sen h, −cos h)`.

| Grandeza do jogo | No Unreal | Onde está |
|---|---|---|
| Lugar `(x, y, z)` em metros | `X = x·100`, `Y = z·100`, `Z = y·100` em centímetros | `lugar` em `unreal/ferramentas/mapa.py:21`, `filme.py` e `jogar.py:25` |
| Lugar sem altura dada | `Z = 0` na tabela; perguntar a altura ao terreno | [`tools/unreal/tabelas.mjs:5`](../../../tools/unreal/tabelas.mjs#L5) |
| Rotação de cópias, quaternion `(qx, qy, qz, qw)` | `Quat(−qx, −qz, −qy, qw)`, normalizado | `unreal/GrandTestament/Source/GrandTestament/Placings.cpp:20`, `mapa.py:134` |
| Escala `(sx, sy, sz)` | `(sx, sz, sy)` | `Placings.cpp:20`, `mapa.py:135` |
| Rumo de uma figura | `Yaw = graus(rumo) + frente` | `filme.py:236`, `jogar.py:120` e `:208` |
| Rumo de uma seta ao longo de +X (um `Pawn`, uma câmera) | `Yaw = graus(rumo) − 90` | [`tabelas.mjs:6`](../../../tools/unreal/tabelas.mjs#L6) |
| Velocidade em m/s | ×100 = cm/s | `jogar.py:196` |

`importar.py` não tem função de lugar nem de rumo: ele traz malhas, texturas e materiais, e o importador de GLB já entrega os eixos do Unreal. A regra acima é a que as outras ferramentas usam, e todas concordam entre si. `importar-movimento.py:114-118` confere cada osso contra `x·100, z·100, y·100` com tolerância de 0,1 cm.

**O valor de `frente`** vem em `movimento.json` para cada clipe:

| Figura | `frente` | Motivo |
|---|---|---|
| Herói, quatro discípulos, galinha, jumento | 0 | A malha exportada olha para o norte do jogo, que é −Y no Unreal. |
| Dezoito figuras de moradores | 180 | A malha do morador olha para +z (sul), `PersonMesh.swift`. |

**Tamanho de um morador** (`filme.py:257-260`, `jogar.py:98-106`). A figura tem uma altura de origem (tabela da [seção 4](#4-corpos-guarda-roupa-e-tintas)). `alto = altura da pessoa ÷ altura da figura`. `largo = alto × corpulência`. A escala do ator é `(largo, largo, alto)`.

**Ritmo do clipe de andar.** `ritmo = passo da pessoa ÷ (velocidade do clipe × largo)` em `jogar.py:107`. `filme.py:230` recusa um ritmo fora de 0,75 a 1,3, porque o pé escorregaria.

**Exemplo.** Um morador em `(12,40; 1,35; −8,00)` m, rumo 1,5708 rad, vai para `(1240; −800; 135)` cm com `Yaw = 90 + 180 = 270`.

---

## 3. Quantas pessoas e quanto cada qualidade mostra

### 3.1 Quem existe no mundo

As pessoas são criadas por um plano fixo. A mesma semente dá sempre a mesma pessoa, com o mesmo número, no mesmo lugar. O número de pessoas não depende da qualidade: a qualidade só decide quantas se movem e aparecem.

| Contagem | Valor | Fonte |
|---|---|---|
| Pessoas no mundo inteiro, sem os viajantes criados em marcha | 17.261 | `DT_Moradores.json`, gravada do jogo em 28/12/2026. O diário contava 17.174 numa versão anterior ([`docs/DIARIO-DESENVOLVIMENTO.md:1699`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/docs/DIARIO-DESENVOLVIMENTO.md#L1699)) |
| Pessoas a até 420 m do centro de Cafarnaum, em x e em z | 1.361 | contado aqui na mesma tabela; o diário dá 1.395 para a vila inteira |
| Pessoas a até 15.360 m do centro, em x e em z (região do lago) | 10.189 | contado aqui na mesma tabela; o diário dá 8.677 numa versão anterior |
| Casas no mundo / em Cafarnaum | 2.599 / 434 | `DT_Portas.json` (2.599 portas); [`docs/DIARIO-DESENVOLVIMENTO.md:1699-1700`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/docs/DIARIO-DESENVOLVIMENTO.md#L1699-L1700) |
| Bancas, poços e assentos no mundo | 1.460 | `DT_Bancas.json`; o diário contava 1.137 |
| Pessoas da vila na versão web (base do plano) | 1.193 | teste [`PeopleStreetTests.swift:35-49`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Tests/GTACoreTests/PeopleStreetTests.swift#L35-L49) |
| Pessoas da região na versão web, das quais viajantes | 5.824 / 2.341 | teste [`GalileePeopleTests.swift:18-23`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Tests/GTACoreTests/GalileePeopleTests.swift#L18-L23) |

O mundo do iPhone tem mais gente que a versão web porque soma três elencos: a gente em volta das bancas (`Fair/Throng.swift`), quem trabalha (`Fair/Labours.swift`) e os moradores das outras cidades (`Galilee/Townsfolk.swift`). O comentário "cerca de mil" em [`StreetCrowd.swift:26`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetCrowd.swift#L26) está desatualizado.

### 3.2 Orçamento por qualidade

| Valor | Essencial | Alto | Ultra | Máximo | Unidade | Constante | Lugar |
|---|---|---|---|---|---|---|---|
| Atividade da rua | `light` | `high` | `ultra` | `max` | — | — | `App/GameModel.swift`, criação de `Townspeople` |
| Alcance | 38 | 70 | 90 | 118 | m | `StreetActivity.range` | [`StreetCrowd.swift:8`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetCrowd.swift#L8) |
| Pessoas ativas ao mesmo tempo | 40 | 100 | 156 | 240 | pessoas | `StreetActivity.limit` | [`StreetCrowd.swift:9`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetCrowd.swift#L9) |
| Testemunhas de um gesto | 5 | 7 | 9 | 12 | pessoas | `witnesses` | [`Game/FreeGestures.swift:46`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/FreeGestures.swift#L46) |
| Ouvintes de um ensino | 6 | 9 | 12 | 16 | pessoas | `listeners` | [`Game/StreetCircle.swift:8`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/StreetCircle.swift#L8) |
| Marcas de pé guardadas | 0 | 96 | 160 | 240 | marcas | `footprints` | [`Quality.swift:73`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Quality.swift#L73) |
| Grãos de poeira do passo | 0 | 30 | 48 | 64 | — | `stepDust` | [`Quality.swift:75`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Quality.swift#L75) |
| Malha de retrato de perto | não | não | sim | sim | — | — | [`App/People.swift:31-67`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/People.swift#L31-L67) |
| Textura dos animais | 512 | 512 | 1024 | 1024 | pixels | — | `App/SceneAssets.swift` |

[`ios/ARQUITETURA.md:123`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/ARQUITETURA.md#L123) fala em 60, 100 e 160 corpos. São metas antigas; o código usa os números da tabela.

O desenhista da multidão recebe no máximo 256 pessoas por quadro, com 40 matrizes cada, e 8 metades de pão (`App/CrowdPainter.swift`). Herói, discípulos e animais dividem outro lote de 24 corpos e 640 ossos (`App/Living.swift`): o herói primeiro, até quatro amigos nas vagas 1 a 4, depois os animais. As pessoas de cena ([seção 15](#15-as-pessoas-de-cena)), a família do barco de Zebedeu, os pescadores e a gente dos portos entram primeiro na lista de 256; a multidão ocupa as vagas que sobram ([`App/Renderer.swift:384-385`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Renderer.swift#L384-L385)).

Nenhum desses números foi medido num iPhone real. No Unreal, o alcance e o limite do nível Máximo são o ponto de partida. **Sugestão:** manter as constantes numa tabela por nível de qualidade e subir o limite só depois de medir o quadro.

### 3.3 Quem fica ativo a cada instante

| Regra | Valor | Lugar |
|---|---|---|
| A lista de candidatos é refeita quando o herói andou mais de | 2,8 m | [`StreetCrowd.swift:116`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetCrowd.swift#L116) |
| Candidatos: quem está a menos de alcance + | 14 m | [`StreetCrowd.swift:118`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetCrowd.swift#L118) |
| Passo de tempo máximo | 0,105 s | [`StreetCrowd.swift:127`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetCrowd.swift#L127) |
| Atrás da câmera e a mais de 8 m, a distância² conta | ×6 | [`StreetCrowd.swift:144`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetCrowd.swift#L144) |
| Quem já estava ativo ganha vantagem de | ×0,95 | [`StreetCrowd.swift:147`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetCrowd.swift#L147) |
| Nível 0: a menos de 10 m e entre os primeiros | 12 | [`StreetCrowd.swift:159`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetCrowd.swift#L159) |
| Nível 1: a menos de 23 m e entre os primeiros | 40 | [`StreetCrowd.swift:159`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetCrowd.swift#L159) |
| Nível 2: todos os outros | — | [`StreetCrowd.swift:159`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetCrowd.swift#L159) |

Quem está fora da lista fica parado no lugar em que estava. Quando o herói dorme ou entra numa cena que esvazia a rua, a multidão inteira adormece (`isAsleep`, [`StreetCrowd.swift:35`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetCrowd.swift#L35) e [`:141`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetCrowd.swift#L141)).

---

## 4. Corpos, guarda-roupa e tintas

### 4.1 As figuras prontas

As dez primeiras figuras vêm da versão web. As oito seguintes foram feitas depois. Todas são de adultos. A lista abaixo foi lida em `figuras.json` da saída do exportador (pasta de trabalho, não publicada) e em `movimento.json`.

| Figura | Sexo | Mais velha | Altura (m) | Triângulos de retrato | Triângulos de rua | Andar (m/s) | Maneira do clipe |
|---|---|---|---|---|---|---|---|
| pescador | homem | não | 1,764 | 111.078 | 31.596 | 1,071 | comum |
| padeira | mulher | não | 1,647 | 111.534 | 31.588 | 0,931 | alegre |
| oleiro | homem | sim | 1,722 | 113.045 | 31.578 | 0,517 | velho |
| feirante | mulher | sim | 1,594 | 110.602 | 31.591 | 0,803 | pesado |
| cordoeiro | homem | não | 1,735 | 110.828 | 23.824 | 0,963 | comum |
| tecela | mulher | não | 1,631 | 111.038 | 31.597 | 0,868 | alegre |
| escriba | homem | não | 1,718 | 108.920 | 31.598 | 1,204 | comum |
| viajante | homem | não | 1,793 | 108.770 | 31.599 | 1,089 | comum |
| hortela | mulher | não | 1,590 | 108.532 | 31.600 | 0,881 | pesado |
| anciao | homem | sim | 1,698 | 111.815 | 31.600 | 0,786 | curvado |
| matriarca | mulher | sim | 1,56 | 44.472 | 31.000 | 0,462 | velho |
| moca | mulher | não | 1,60 | 44.780 | 31.000 | 0,924 | comum |
| forneira | mulher | não | 1,61 | 41.105 | 31.000 | 1,152 | recolhido |
| mestre | homem | sim | 1,70 | 44.646 | 31.353 | 0,581 | velho |
| estivador | homem | não | 1,76 | 44.601 | 31.000 | 1,108 | pesado |
| mercador | homem | não | 1,68 | 44.397 | 31.000 | 1,087 | apressado |
| pastor | homem | não | 1,73 | 44.891 | 31.000 | 1,396 | alegre |
| tintureira | mulher | não | 1,63 | 60.598 | 30.186 | 1,073 | comum |

Cada morador tem 31 ossos no jogo e 35 no Unreal: a ponte acrescenta quatro ossos de bainha. Discípulos: André 47.194 triângulos e 1,736 m; João 46.283 e 1,692 m; Simão 49.503 e 1,744 m; Tiago 48.782 e 1,793 m. Herói: 64.369 triângulos, 627 ossos e 1,763 m. Jumento: 17.688 triângulos e 23 ossos. Galinha: 7.886 triângulos e 22 ossos.

### 4.2 Papéis

O plano da rua dá a cada pessoa um dos dez guarda-roupas ([`Resident.swift:31-37`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Resident.swift#L31-L37)), que fixam sexo e idade. Depois a distribuição de corpos (`StreetCasting.swift`) escolhe qual das dezoito figuras a representa.

| Guarda-roupa | 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 |
|---|---|---|---|---|---|---|---|---|---|---|
| Figura da web | pescador | padeira | oleiro | feirante | cordoeiro | tecela | escriba | viajante | hortela | anciao |
| Mulher | não | sim | não | sim | não | sim | não | não | sim | não |
| Mais velho | não | não | sim | sim | não | não | não | não | não | sim |

| Papel que cada figura prefere | Figuras ([`StreetCasting.swift:26-33`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetCasting.swift#L26-L33)) |
|---|---|
| Banca de peixe | pescador, estivador |
| Banca de pão | padeira, forneira |
| Banca de barro | oleiro, mestre |
| Banca de frutas | feirante, hortela, matriarca, tintureira |
| Banca de grãos | cordoeiro, mercador |
| Poço | moca |
| Cais | pescador, cordoeiro, estivador |
| Estrada | viajante, mercador, pastor |

**A escolha.** Semente 70213 ([`:54`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetCasting.swift#L54)). Para cada pessoa, na ordem do número, cada figura de mesmo sexo e mesma idade recebe uma nota ([`:77-82`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetCasting.swift#L77-L82)):

`nota = 0,6·sorteio + 1,4·serve − 0,02·(vezes já usada − mínimo usado)`

Se a mesma figura já existe a `d` metros, dentro de 26 m (`sight`, [`:44`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetCasting.swift#L44)), a nota perde `60 ÷ (4 + d²) + 1`. Se o companheiro de conversa ou de viagem tem a mesma figura, perde 20. `serve` vale 1 para a banca ou o cais certos, 0,7 para quem combina com a estrada, 0 nos demais casos. Quem carrega cesto só pode ser uma das dez primeiras, porque só elas têm a pegada medida ([`:75-77`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetCasting.swift#L75-L77)).

As oito figuras novas aparecem com as cores de origem quando não há outra igual sem tinta por perto. As dez primeiras são sempre tingidas, porque as texturas delas são escuras demais ([`:83-84`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetCasting.swift#L83-L84)).

### 4.3 Medidas sorteadas de cada pessoa

| Valor | Fórmula | Unidade | Lugar |
|---|---|---|---|
| Altura de mulher | 1,54 + 0…0,196 | m | [`StreetRoutines.swift:124`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetRoutines.swift#L124) |
| Altura de homem | 1,635 + 0…0,196 | m | [`StreetRoutines.swift:124`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetRoutines.swift#L124) |
| Corpulência | 0,87 + 0…0,23 | ×largura | [`StreetRoutines.swift:125`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetRoutines.swift#L125) |
| Passo de quem é mais velho | 0,67 + 0…0,35 | m/s | [`StreetRoutines.swift:127`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetRoutines.swift#L127) |
| Passo dos demais | 0,87 + 0…0,35 | m/s | [`StreetRoutines.swift:127`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetRoutines.swift#L127) |
| Tinta do pano | 0…7 | índice | `Resident.swift` (`palette`) |
| Ocupação | 0…7 | índice | [`StreetRoutines.swift:117-135`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetRoutines.swift#L117-L135) |

As ocupações 0 a 7 são Tecelão, Lavrador, Morador, Artesão, Pastor, Viajante, Pescador e Vizinho, com forma feminina. Quem tem banca é chamado pela banca: Padeira ou Padeiro, Feirante, Mercadora ou Mercador, Oleira ou Oleiro, Pescadora ou Pescador ([`StreetCrowd.swift:233-249`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetCrowd.swift#L233-L249)).

### 4.4 Tintas

As cores são sRGB em hexadecimal. A tinta multiplica a trama do pano pela máscara pintada na segunda UV da malha; a pele, o cabelo e o couro não mudam (`Fair/Cloth.swift`, `unreal/Ponte/Sources/GTAExport/Figures.swift:70`).

| Lista | Cores | Lugar |
|---|---|---|
| Homens | B9AC93, 70675C, 7B7C6A, 7A464B, 51677A, 9D917B, 5E5748, 8E7D58 | [`Fair/Cloth.swift:40`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Cloth.swift#L40) |
| Mulheres | 8A5358, 6F8592, A28C5E, 786F62, 7E8770, BBAE93, 7F6A72, 77775E | [`Fair/Cloth.swift:41`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Cloth.swift#L41) |
| Lã do pastor | DDD0B4, A98F6E, 8A7660, CDBF9F, B9A58A, E0D2B4, 9A8468, C7B48F | [`Fair/Cloth.swift:43`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Cloth.swift#L43) |
| Faixas | 6E2F2A, 34465E, 4E3524 | [`Fair/Cloth.swift:47`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Cloth.swift#L47) |

| Variação | Valor | Lugar |
|---|---|---|
| Desgaste do pano | ×(0,84 + 0…0,26) | [`Fair/Cloth.swift:59`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Cloth.swift#L59) |
| Pano com faixas, só nas dez primeiras figuras | 62 % dos homens, 40 % das mulheres | [`Fair/Cloth.swift:63`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Cloth.swift#L63) |
| Tom da pele | ×0,7 a ×1,2 | [`Fair/Cloth.swift:65-66`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Cloth.swift#L65-L66) |
| Cabelo grisalho | 28 % das pessoas, força 0,3 a 0,85 | [`Fair/Cloth.swift:66`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Cloth.swift#L66) |
| Sem tinta | índice −1: a textura como foi feita | [`Fair/Cloth.swift:51`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Cloth.swift#L51) |

A semente de cada pessoa é `número × 2654435761`. O Unreal deve usar a mesma conta para a pessoa 200 ter a mesma cor nas duas versões.

**No projeto Unreal já existe** o material `M_Corpo`, com as filhas `corpo_<nome>` e `rosto_<nome>` (`Forca` 0,34 para pessoas e 1 para os demais; aspereza mínima 0,35). As tintas, as faixas, o tom da pele e o grisalho **não** estão ligados nele por pessoa. **Sugestão:** passar pano, faixa, pele e cabelo como dados próprios de cada componente (`Custom Primitive Data`), para não criar um material por pessoa.

---

## 5. O desenho de perto e de longe

| Regra | Valor | Lugar |
|---|---|---|
| Nível 0 (retrato, rosto de 1024): câmera a menos de | 4,7 m; sai a 5,4 m | [`PersonPose.swift:351`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/PersonPose.swift#L351) |
| Nível 1: quem tem nível 0 na multidão | [seção 3.3](#33-quem-fica-ativo-a-cada-instante) | [`PersonPose.swift:352`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/PersonPose.swift#L352) |
| Nível 2: a menos de | 17 m | [`PersonPose.swift:352`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/PersonPose.swift#L352) |
| Nível 3: além disso; pose refeita | 18 vezes por segundo | [`PersonPose.swift:359`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/PersonPose.swift#L359) |
| Sempre desenhada, mesmo tapada | a menos de 8 m | [`Townspeople.swift:110`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Townspeople.swift#L110) |
| Visibilidade por raio até a cabeça e até 0,79 m | a cada 0,13 + (número mod 7)·0,027 s | [`Townspeople.swift:114-115`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Townspeople.swift#L114-L115) |
| Quem fica entre a câmera e o herói | desbota | [`Townspeople.swift:192-207`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Townspeople.swift#L192-L207) |
| Sombra | só nos níveis 0 a 2 | [`Townspeople.swift:42`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Townspeople.swift#L42) |
| Dois a menos de 8 m andam fora de compasso | ritmo de 0,9 a 1,1 | [`Townspeople.swift:133-150`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Townspeople.swift#L133-L150) |

**O andar perto.** Quando a pessoa está no nível 0 ou a menos de 11 m da câmera, e anda a menos de 2,3 m/s, os passos vêm de gravações de uma pessoa real; ela as conserva até 12,5 m ([`Walk/StreetWalk.swift:52`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Walk/StreetWalk.swift#L52) e [`:70`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Walk/StreetWalk.swift#L70)). Além disso, o passo é uma curva de oito harmônicas da mesma gravação, medida pelo chão percorrido. As gravações são do conjunto 100STYLE, licença CC BY 4.0, que precisa constar nos créditos ([`Walk/WalkLibrary.swift:2`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Walk/WalkLibrary.swift#L2)).

**Hábitos de cada um** ([`Walk/NearWalk.swift:13-25`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Walk/NearWalk.swift#L13-L25)): cadência ±5,5 %, braços ±20 %, inclinação do tronco ±2,2°, cotovelos ±8°, pontas dos pés ±5°, olhar ±3°.

**Maneiras de andar** ([`Walk/WalkLibrary.swift:149-179`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Walk/WalkLibrary.swift#L149-L179)):

| Maneira | Limite de velocidade (m/s) | Quem recebe ([`Walk/StreetWalk.swift:6-15`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Walk/StreetWalk.swift#L6-L15)) |
|---|---|---|
| velho (`old`) | 0,75 | mais velhos sem cesto |
| arrastando (`dragging`) | 0,75 | doentes |
| manco (`lame`), tateando (`groping`) | 0,85 | doentes |
| curvado (`bent`) | 1,7 | mais velhos com cesto e viajantes mais velhos |
| com cajado (`staff`) | 1,7 | doentes e pessoas de cena |
| comum, ereto, apressado, pesado, abatido, recolhido, alegre, ombros largos | 2,4 | os demais, sorteados por número |

`ereto` (`upright`) é a maneira do herói. Quem tem passo acima de 1,13 m/s anda apressado, alegre ou comum ([`StreetWalk.swift:13`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Walk/StreetWalk.swift#L13)).

**O que os filmes já mostraram** ([`docs/DIARIO-DESENVOLVIMENTO.md:2299-2327`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/docs/DIARIO-DESENVOLVIMENTO.md#L2299-L2327), 27/12/2026): com as gravações, o escorregão mediano do pé caiu de 4,77 para 1,60 cm, com pior caso de 6,7 cm; vizinhos no mesmo compasso caíram de 23,5 % para 9,2 %. Em ladeira o pé flutua 1,6 cm ou afunda 0,9 cm. Manco, arrastando, cego e com cajado ainda não têm gravação própria. Começar, parar e virar não vêm de gravação. Ninguém carrega jarro ou saco andando.

**Sugestão para o Unreal:** três faixas por distância da câmera. Até 12,5 m, malha de retrato ou de rua com `AnimInstance` própria e ajuste de pé no chão. De 12,5 a 40 m, malha de rua com o clipe em ciclo e atualização reduzida. Além disso, cópias instanciadas com a animação em textura. Conferir a troca em filme antes de aceitar.

---

## 6. Quem mora na rua: elenco, rotas, trabalho, viajantes

### 6.1 Ordem em que o elenco é criado

A ordem importa, porque o número da pessoa decide sorteios posteriores. Sementes 14325 e 93487 ([`StreetRoutines.swift:48`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetRoutines.swift#L48)). A sequência está em [`StreetRoutines.swift:197-224`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetRoutines.swift#L197-L224):

1. Mercadores, um por banca.
2. Compradores da primeira banca, depois das outras.
3. Reuniões nos pátios: 9 pares a 7,8–12,8 m do poço ou da praça e 13 passantes a 6,94–15,94 m ([`:264-285`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetRoutines.swift#L264-L285)).
4. Gente da margem do lago ([`:323-365`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetRoutines.swift#L323-L365)).
5. Passantes das rotas principais e das vielas dos bairros.
6. Vizinhos nas portas; 48 % das casas têm duas pessoas ([`:289`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetRoutines.swift#L289)).
7. Recados, praia, carregadores ([`:368-386`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetRoutines.swift#L368-L386)).
8. Moradores das outras cidades (`Galilee/Townsfolk.swift`).
9. Gente em volta das bancas (`Fair/Throng.swift`).
10. Quem trabalha (`Fair/Labours.swift`).

| Regra de espaço ao criar | Valor | Lugar |
|---|---|---|
| Distância livre em volta de cada pessoa | 1,19 m | [`StreetRoutines.swift:56`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetRoutines.swift#L56) |
| Mesma figura e mesma tinta não se repetem a menos de | 12 m | [`StreetRoutines.swift:59-88`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetRoutines.swift#L59-L88) |
| Dois que conversam ficam a pelo menos | 1,22 m | [`StreetRoutines.swift:138-147`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetRoutines.swift#L138-L147) |
| Quem visita a conversa fica parado | 5,5 + 0…8 s | [`StreetRoutines.swift:138-147`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetRoutines.swift#L138-L147) |

### 6.2 Propósitos

| Propósito ([`Resident.swift:5`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Resident.swift#L5)) | O que faz | Pausa entre trechos ([`StreetMotion.swift:22-31`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetMotion.swift#L22-L31)) |
|---|---|---|
| `vendor` | Fica na banca e oferece | não anda |
| `shopper` | Vai da banca à rua e volta | 3,3–7,4 s |
| `traveller`, `neighbour` | Anda uma rota curta de ida e volta | 0,7–3,6 s |
| `conversation` | Fala com o par, com gestos | 7,2–14 s |
| `shore` | Mexe com rede e barco na margem | 2,3–6 s |
| `labour` | Trabalha com ou sem ferramenta | 5,5–12,5 s |

Uma rota de passante tem um primeiro trecho de 2,3 m mais 0 a 12 m. Depois dele, 78 % dobram uma ou duas vezes, com trechos de 1,65 m mais 0 a 4,4 m, e 22 % só vão e voltam em linha reta. A volta curta de quem visita uma conversa tem 2,3 m mais 0 a 4,4 m, e só 22 % dobram ([`StreetRoutines.swift:91-114`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetRoutines.swift#L91-L114)).

### 6.3 Em volta das bancas

`Fair/Throng.swift`: compradores nas duas pontas do balcão com 72 % de chance cada ([`:21`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Throng.swift#L21)), a 0,92–1,42 m. A cada 1,5 m mais 0 a 1,3 m de corredor passa alguém ([`:9`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Throng.swift#L9) e [`:52`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Throng.swift#L52)), dos dois lados, a 0,98–3,38 m do meio ([`:40`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Throng.swift#L40)). Quando há mais de 1,9 m, 42 % são pares ([`:42`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Throng.swift#L42)). Cada um anda 5 m mais 0 a 11 m ([`:44`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Throng.swift#L44)). Fica livre um raio de 19 m em volta dos lugares de cena ([`:41`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Throng.swift#L41)).

### 6.4 Trabalho e ferramentas

| Lugar ([`Fair/Labours.swift:26-61`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Labours.swift#L26-L61)) | Quem | Ferramenta |
|---|---|---|
| Horta | 2 ou 3 pessoas abaixadas, uma sim, uma não com enxada | enxada |
| Vinha | 1 ou 2 | foice |
| Obra | 3 homens | malho em dois deles; o terceiro, nenhuma |
| Tinas e varais | 2 | nenhuma |
| Cais | 2 carregadores, 3 pares que conversam, 3 de pé | nenhuma |
| Campo de trigo | 3 ceifeiros a 2,4 m um do outro | foice |

| Ferramenta ([`Fair/Tools.swift:8-17`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Tools.swift#L8-L17)) | Período (s) | Som, ganho e alcance |
|---|---|---|
| Foice | 2,1 | palha, 0,1 e 11 m |
| Enxada | 1,7 | terra, 0,2 e 13 m |
| Malho | 1,15 | madeira, 0,3 e 26 m |

Quem tem ferramenta não carrega cesto, e o malho é só de homens (`LabourTests`). A malha de cada ferramenta tem menos de 220 triângulos e é feita em código.

### 6.5 Cestos

Um cesto de pão vai com o comprador de ocupação 3 e com o passante de ocupação 5 cujo número não é múltiplo de 3. Um cesto de figos vai com o comprador de ocupação 0 e com o passante de ocupação 1 ([`Resident.swift:118-125`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Resident.swift#L118-L125)). Quem está em banca, em conversa, no cais ou sem rota não leva nada.

### 6.6 Viajantes das estradas

`Galilee/GalileeCaravans.swift`, semente 78279 ([`:64`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/GalileeCaravans.swift#L64)). Cada estrada vira um circuito de ida e volta, e os viajantes giram nele.

| Valor | Número | Lugar |
|---|---|---|
| Um grupo a cada: estrada de 4,4 m ou mais / de 3,7 m ou mais / mais estreita | 70 / 105 / 147 m | [`:115`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/GalileeCaravans.swift#L115) |
| Grupo de dois / de um | 63 % / 37 % | [`:119`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/GalileeCaravans.swift#L119) |
| Passo | 0,95 + 0…0,32 m/s | [`:120`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/GalileeCaravans.swift#L120) |
| Distância entre os dois | 1,12 + 0…0,41 m | [`:120`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/GalileeCaravans.swift#L120) |
| Chamado "Viajante" | 58 % | [`:127`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/GalileeCaravans.swift#L127) |
| Acordam dentro de | alcance + 8 m | [`:151-174`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/GalileeCaravans.swift#L151-L174) |
| Saem além de | alcance + 13 m | [`:183`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/GalileeCaravans.swift#L183) |
| O par corrige a distância com | ±0,17 m/s e espera 0,34 s se o erro passa de 1,65 m | [`:197-205`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/GalileeCaravans.swift#L197-L205) |

O viajante só entra em lugar livre e fora da vista próxima. No Unreal, calcular a posição pelo tempo, sem simular quem está longe, como o jogo faz.

### 6.7 Outras cidades

`Galilee/Townsfolk.swift`: até dois compradores em cada banca ou poço a menos de 11 m do centro da cidade, uma reunião de seis grupos e 22 chegadas ([`:23-26`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/Townsfolk.swift#L23-L26)) e passantes nas vielas, um trecho sim e um não, só em trechos de 6 m ou mais, a 0,92–1,24 m do meio ([`:81-93`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/Townsfolk.swift#L81-L93)). A própria Cafarnaum ganha mais quatro grupos e 11 chegadas junto à padaria e dois grupos e seis chegadas em cada pátio ([`:18-22`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/Townsfolk.swift#L18-L22)).

---

## 7. As horas do dia

O dia começa às 5,0 e o sol se põe às 19,0 ([`Home/DayClock.swift:7`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/DayClock.swift#L7)). Uma hora de dia dura 90 s de jogo e uma hora de noite dura 45 s ([`:15`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/DayClock.swift#L15)). O dia inteiro leva cerca de 29 minutos.

![Quatro mapas de Cafarnaum com pontos para as pessoas na rua: 365 às 5h30, 1.361 ao meio-dia, 726 às 19h e 118 às 22h. Embaixo, uma curva mostra a rua cheia das 7h às 17h30 e quase vazia de madrugada.](../imagens/pranchas/mapa-dia-moradores.png)

*Um dia dos moradores de Cafarnaum. Cada ponto é uma pessoa, no lugar onde o dia dela começa.*

**Quanta gente está na rua** ([`Home/StreetHours.swift:7-9`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/StreetHours.swift#L7-L9)), com reta entre os pontos:

| Hora | 0 | 4,4 | 5,5 | 6,5 | 7,2 | 17,6 | 19 | 20,5 | 22 | 24 |
|---|---|---|---|---|---|---|---|---|---|---|
| Parte da gente | 0,05 | 0,05 | 0,30 | 0,78 | 1,00 | 1,00 | 0,60 | 0,25 | 0,10 | 0,05 |

- Cada pessoa tem uma parte fixa: `parte = fração(número × 0,61803398875)` ([`:24`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/StreetHours.swift#L24)). Ela está na rua quando `parte < valor da tabela`. Os mesmos levantam cedo todos os dias.
- Dois que conversam usam o menor número dos dois e vão para casa juntos ([`:29`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/StreetHours.swift#L29)).
- As bancas abrem às `6,1 + 0,4·parte` e fecham às `18,3 + 0,4·parte` ([`:18-21`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/StreetHours.swift#L18-L21)). Os guardiões de poço e de assento seguem a tabela geral.
- Quem ficou na rua depois de uma missão ou de uma cura sai quando `0,28 + 0,6·parte < valor` ([`:32`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/StreetHours.swift#L32)).

**Ninguém some nem aparece à vista do jogador.** Quem o jogador vê anda até uma porta ou sai de uma (`Home/WayHome.swift`).

| Valor | Número | Lugar |
|---|---|---|
| Passo até a porta | 1,24 m/s | [`WayHome.swift:17`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/WayHome.swift#L17) |
| Pessoas a caminho ao mesmo tempo | 9 | [`WayHome.swift:17`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/WayHome.swift#L17) |
| Porta mais distante | 34 m | [`WayHome.swift:17`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/WayHome.swift#L17) |
| Tempo de desbotar na porta | 0,6 s | [`WayHome.swift:124`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/WayHome.swift#L124) |
| Conta como não vista | além do alcance da cena menos 4 m, ou tapada a mais de 14 m | [`WayHome.swift:147-152`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/WayHome.swift#L147-L152) |
| Pessoas conferidas por quadro | 48 | [`StreetHours.swift:51`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/StreetHours.swift#L51) |
| "Está à vista" | a menos de 9 m, ou raio livre | [`StreetHours.swift:64-69`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/StreetHours.swift#L64-L69) |

Os produtos da banca são recolhidos quando ninguém vê, três balcões por quadro, com o herói a mais de 7 m ([`Home/StallGoods.swift:30-61`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/StallGoods.swift#L30-L61)). Quando ele dorme, o tempo do novo dia é sorteado: 56 % firme, 18 % vento, 16 % nublado, 10 % chuva ([`Home/NewDay.swift:31-37`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/NewDay.swift#L31-L37)). Com chuva as pessoas apressam o passo ([seção 8](#8-andar-desviar-esbarrar-pedir-passagem)).

---

## 8. Andar, desviar, esbarrar, pedir passagem

### 8.1 Corpos e espaço

| Valor | Número (m) | Constante | Lugar |
|---|---|---|---|
| Raio de um morador | 0,335 | `residentRadius` | [`StreetSpace.swift:4`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetSpace.swift#L4) |
| Raio do herói | 0,26 | `heroRadius` | [`StreetSpace.swift:6`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetSpace.swift#L6) |
| Distância mantida do herói | 0,79 | `heroGap` | [`StreetMotion.swift:15`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetMotion.swift#L15) |
| Distância entre moradores | 0,745 | `personGap` | [`StreetMotion.swift:15`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetMotion.swift#L15) |
| Distância da linha da câmera | 0,62 | `viewGap` | [`StreetMotion.swift:15`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetMotion.swift#L15) |
| Distância de outro corpo de raio r | 0,335 + r + 0,055 | `otherGap` | [`StreetMotion.swift:16`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetMotion.swift#L16) |
| Quadrado da grade / busca de vizinhos | 6 / 3 | — | [`StreetSpace.swift:25`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetSpace.swift#L25), [`:148`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetSpace.swift#L148) |
| Círculo livre diante da porta | 0,83, a 1,06 da soleira | — | [`StreetSpace.swift:32`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetSpace.swift#L32) |
| Inclinação máxima do chão | 0,165 | — | [`StreetSpace.swift:129`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetSpace.swift#L129) |
| Degrau máximo | 0,145 em 0,56 | — | [`StreetSpace.swift:131-137`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetSpace.swift#L131-L137) |

### 8.2 Decisão e movimento

Cada pessoa decide de novo a cada 0,21 s (a menos de 18 m), 0,33 s (a menos de 43 m) ou 0,49 s, mais (número mod 6)·0,013 s ([`StreetMotion.swift:447`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetMotion.swift#L447)). Assim a multidão não pensa toda no mesmo quadro.

| Valor | Número | Lugar |
|---|---|---|
| Olha à frente | 0,46 s de caminho, no máximo 1,75 m | [`StreetMotion.swift:84`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetMotion.swift#L84) |
| Faixa do herói / passo para o lado | 0,93 / 1,13 m | [`StreetMotion.swift:69`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetMotion.swift#L69) |
| O mesmo quando ele está montado | 1,24 / 1,48 m | [`StreetMotion.swift:90`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetMotion.swift#L90) |
| Presta atenção nele / troca um olhar | a menos de 9 m / 3,6 m | [`StreetMotion.swift:392`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetMotion.swift#L392), [`:398`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetMotion.swift#L398) |
| Giro | 2,5 rad/s; 1,72 ao se desculpar | [`StreetMotion.swift:469`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetMotion.swift#L469) |
| Aceleração e freio com peso | +1,7 / −3,2 m/s² | [`StreetMotion.swift:522`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetMotion.swift#L522) |
| Aceleração e freio sem peso (longe) | +3,55 / −6 m/s² | [`StreetMotion.swift:522`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetMotion.swift#L522) |
| Passo com pressa ou chuva | `min(max(passo; 1,7); passo·(1 + 0,55·pressa))` | [`StreetMotion.swift:517`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetMotion.swift#L517) |
| Comprimento do ciclo de dois passos | 1,03·altura/1,73 m | [`StreetMotion.swift:536`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetMotion.swift#L536) |
| Parado sem saída por mais de | 0,67 s mais 0 a 1,12 s, próprios de cada um: dá meia-volta | [`StreetMotion.swift:532`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetMotion.swift#L532) |
| Cabeça vira | ±0,76 rad; ±1,06 com o tronco | [`StreetMotion.swift:478-489`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetMotion.swift#L478-L489) |

As funções são: `giveWay` (sai da frente do herói, [`:227-260`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetMotion.swift#L227-L260)), `makeRoom` ([`:281`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetMotion.swift#L281)), passagem pela direita quando dois se cruzam ([`:312-326`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetMotion.swift#L312-L326)) e `turnBack` ([`:344`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetMotion.swift#L344)). A linha entre a câmera e o herói fica livre até 9 m ([`:78`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetMotion.swift#L78)).

Gestos em ciclo de quem está parado ([`:543-557`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetMotion.swift#L543-L557)): mercador 3,8 s de cada 6; trabalhador 6,6 de cada 9; margem 2,3 de cada 6; comprador 1,5 de cada 5.

### 8.3 Esbarrão

O contato conta quando o herói anda a mais de 0,32 m/s e se aproxima a mais de 0,18 m/s ([`StreetContact.swift:147`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetContact.swift#L147), [`:164`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetContact.swift#L164)). A força é `min(1; 0,28 + 0,12·aproximação + 0,025·velocidade)` ([`:172`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetContact.swift#L172)). A mesma pessoa não responde de novo por 6 s nem antes de ele se afastar 1,25 m ([`:124`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetContact.swift#L124), [`:178`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetContact.swift#L178)). A pessoa cede um passo curto de 0,22 m ([`:4`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetContact.swift#L4)). O herói fala no contato e ela responde 1,39 s depois; a troca termina em 3,38 s ([`:5`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetContact.swift#L5)).

| Herói ("Você") | Resposta |
|---|---|
| "Desculpe o esbarrão." | "Não foi nada. Pode passar." |
| "Perdão, tudo bem?" | "Tudo bem, sim. Vá em paz." |
| "Ah, me desculpe!" | "Não se preocupe." |
| "Perdão, eu me distraí." | "Acontece. Boa viagem!" |

Em uma de cada duas vezes o lugar muda a resposta: no cais, "Tudo bem. Cuidado com o cais."; na banca, "Tudo bem. A feira está cheia."; na estrada, "Não foi nada. Boa viagem!" ([`StreetContact.swift:20-25`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetContact.swift#L20-L25) e [`:185-187`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetContact.swift#L185-L187)). Tudo leva "Narrativa do jogo".

Um toque de corpo a menos de 0,335 + 0,26 + 0,12 m por 1,6 s faz a pessoa abrir espaço sozinha ([`StreetCrowd.swift:192-194`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetCrowd.swift#L192-L194)). **Esta é a saída contra ficar preso numa rua cheia. Nunca teleportar.**

### 8.4 Pedir passagem

O botão "Pedir passagem · …" aparece quando alguém está à frente, a até 1,92 m, a no máximo 0,43 m da linha do rumo e com diferença de altura de até 0,31 m ([`StreetCrowd.swift:268-292`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetCrowd.swift#L268-L292)). O herói diz "Com licença, posso passar?" e a pessoa responde, por número mod 3, "Claro, pode passar.", "Pois não. Vá em paz." ou "Fique à vontade." ([`StreetContact.swift:136-137`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetContact.swift#L136-L137)). Ela então dá um passo de lado a 1,26 m/s ([`StreetMotion.swift:518`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetMotion.swift#L518)).

---

## 9. Conversa e guia do poço

### 9.1 "Falar"

O botão "Falar · Padeira" aparece para quem está a menos de 2,5 m ([`StreetCrowd.swift:253`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetCrowd.swift#L253)). A pessoa olha para ele por 4,8 s ([`:263`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetCrowd.swift#L263)) e a fala fica 5,2 s na tela ([`StreetTalk.swift:89`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetTalk.swift#L89)). Na primeira vez ela começa com "A paz esteja com você. "; depois de mais de 8 s, com "Que bom ver você de novo! " ([`:86-92`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetTalk.swift#L86-L92)). O herói se volta para a pessoa por 2,05 s ([`:54`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetTalk.swift#L54)).

| Quem | Fala ([`StreetTalk.swift:10-20`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetTalk.swift#L10-L20)) |
|---|---|
| Grãos | "Leve os grãos ao moinho. Guarde um pouco para as galinhas." |
| Barro | "Leve um jarro meu para outra banca e receba duas moedas." |
| Frutas | "Com uma moeda você compra figos para a viagem." |
| Peixe | "Posso trocar dois punhados de grãos por uma moeda." |
| Pão | "Compro o pão do seu forno. Se precisar de um, eu vendo também." |
| Poço | "O poço tem água fresca." |
| Assento | "Descanse à sombra." |

Quem não tem banca diz uma de oito falas, pela conta `(ocupação + número) mod 8` ([`StreetTalk.swift:21-31`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetTalk.swift#L21-L31)): forno e pão; galinhas e grãos; casas, cestos e moinho; olaria e jarro; burros e cantil; lamparina à noite; trilha ao lago; pôr do sol sobre uma esteira. Copiar o texto exato do arquivo.

A ordem de escolha é: primeiro a lembrança de um gesto ([seção 12](#12-o-que-as-pessoas-lembram)), depois a notícia de um doente ([seção 13.5](#135-depois-do-toque)), depois a fala comum ([`Game/Actions.swift:112-116`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/Actions.swift#L112-L116)). As vozes gravadas têm chave `man.`, `woman.` ou `hero.` mais a palavra de [`Sound/SoundTables.swift:100-127`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Sound/SoundTables.swift#L100-L127).

### 9.2 Guia do poço

Uma pessoa a pé, de mãos livres, sem par e sem posto, a 4–65 m de um poço, pode levar o herói até lá ([`Well/WellGuide.swift:47-52`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Well/WellGuide.swift#L47-L52)). O pedido vale a 2,5 m ([`:56`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Well/WellGuide.swift#L56)).

| Valor | Número | Lugar |
|---|---|---|
| Passo de ida / de volta | 1,32 / 1,16 m/s | [`WellGuide.swift:19`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Well/WellGuide.swift#L19) |
| Cumprimento antes de andar | 2,13 s | [`:185`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Well/WellGuide.swift#L185) |
| Espera quando ele fica a mais de / retoma a menos de | 4,5 / 2,75 m | [`:181-192`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Well/WellGuide.swift#L181-L192) |
| Desiste depois de esperar / de se afastar | 12 s / 12 m | [`:188-192`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Well/WellGuide.swift#L188-L192) |
| Fica no poço | 10 s, mais 7 s se ele tira água | [`:78`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Well/WellGuide.swift#L78), [`:86`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Well/WellGuide.swift#L86) |
| Bloqueado ou com muitos desvios | 7 s ou 28 desvios: volta | [`:218`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Well/WellGuide.swift#L218) |

Diálogo ([`StreetTalk.swift:122-142`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetTalk.swift#L122-L142), textos em [`SoundTables.swift:105-123`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Sound/SoundTables.swift#L105-L123)): "Onde fica o poço?" e "Venha comigo."; no caminho "Só um instante.", "Espero aqui." ou "Perdão, a rua está cheia."; na chegada "Olhe, é bem ali."; no fim "Muito obrigado." e "Vá em paz.".

---

## 10. Os seis gestos

Arquivos: `Game/FreeGestures.swift` (FG), `Game/StreetGestures.swift` (SG), `Game/StreetCircle.swift` (SC). Documento: [`ios/GESTOS.md`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GESTOS.md).

![Linha do tempo de seis gestos: orar, abençoar, sentar-se, ensinar, repartir o pão e chamar. Cada um mostra quantos segundos leva para entrar, quanto fica, quanto leva para sair e o que as pessoas da rua fazem.](../imagens/pranchas/tec-gestos.png)

*Os seis gestos, segundo a segundo, e o que a rua faz.*

### 10.1 Tempos e recusas comuns

| Gesto (chave) | Botão | Entra (s) | Fica (s) | Sai (s) |
|---|---|---|---|---|
| `orar` | Orar | 1,3 | até ele fazer outra coisa | 0,9 |
| `abencoar` | Abençoar | 0,75 | 2,9 | 0,9 |
| `sentar` | Sentar-se | desce 1,5 | até levantar | sobe 1,2 |
| `ensinar` | Ensinar | 0,85 | até o último versículo | 0,9 |
| `repartir` | Repartir o pão | 0,85 | até todos receberem | 0,9 |
| `chamar` | Chamar | 0,7 | 1,9 | 0,8 |

Fonte: FG:34-41 e FG:116. Pedir o mesmo gesto de novo o encerra. Se outro gesto já está à espera, o atual sai em 0,6 s; se as mãos forem necessárias em outra coisa, ele se recolhe em 0,35 s (FG:283). Se a pessoa está a mais de 0,3 rad da frente, ele vira antes, a até 2,9 rad/s e por até 1,3 s (FG:290-297).

**Recusas**, na ordem em que o código testa (FG:158-172). O texto aparece no lugar da ação:

1. "Espere a chegada."
2. "Levante-se da cama primeiro."
3. "No barco, as mãos ficam no remo."
4. "Desça do jumento primeiro."
5. "Saia da água primeiro."
6. "Termine a subida primeiro."
7. "Suas mãos estão ocupadas."
8. "O animal precisa das suas mãos."
9. "Você leva alguém pela mão."
10. "Agora esta cena precisa de você."
11. "Alguém está falando com você."
12. "Espere tocar o chão."

Numa missão, os passos `ir`, `acompanhar`, `procurar`, `abrir`, `levar`, `navegar` e `subir` o deixam livre para os gestos (FG:175-183). Os outros passos não.

### 10.2 Orar

- Quem está a até 7,0 m (`hearing`, FG:103) se cala, um a cada 0,24 s, no limite de testemunhas do nível, e fica atento de 7 a 12 s com reverência 0,75.
- A rua baixa o som e a câmera se aproxima em 2,2 s; a volta leva 1,3 s (FG:253).
- Depois de 3,6 s aparece Marcos 1,35; na oração seguinte, Marcos 6,46; e alternam (`passages`, FG:394). O versículo fica 1,15 vez o tempo de leitura, com o rótulo "Bíblia Livre · referência".
- O jogo não inventa palavras para a oração dele.

### 10.3 Abençoar

- Escolhe a pessoa visível mais próxima até 4,4 m (`blessing`, FG:103). As demais testemunhas olham.
- Reverência 1 para quem tem número mod 5 menor que 3; 0,25 para os outros. A resposta vem 1,9 s depois.
- Respostas (FG:94-101): "Paz para você também, e para quem o espera em casa."; "Eu precisava disso hoje."; "Vou levar esta paz para dentro de casa."; "Ninguém tinha feito isso por mim nesta rua."; "Amém. Que a paz volte para você.".
- A pessoa passa a ser lembrada ([seção 12](#12-o-que-as-pessoas-lembram)).

### 10.4 Sentar-se

- **Depois da base desta planta**, o jogo do iPhone tirou Sentar-se do leque: vista de frente, a túnica tem buracos sobre as canelas (ramo `claude/ios-nativo-swift-250a68`, até o commit `5d18535`, `FreeGesture.offered`). O gesto continua no código e espera a túnica fechar. No Unreal, só oferecer quando a roupa cobrir as pernas do sentado.
- Recusas próprias (FG:186-197): "Você já está sentado."; "O chão aqui está molhado." (água, ou terreno abaixo de 0,1 m fora do cais); "O chão aqui não é plano." (oito pontos a 0,42 m com mais de 0,085 m de diferença); "Aqui não há espaço para se sentar." (parede a 0,08 m ou pessoa a menos de 0,72 m).
- Ele espera parar, no máximo 1,6 s (FG:268), e senta com as pernas cruzadas, quadril a 0,125 m do chão e tronco ereto ([`Hero/GroundSeatPose.swift:28`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Hero/GroundSeatPose.swift#L28)).
- A câmera desce 0,74 m e inclina 0,12 rad (FG:419-420). Andar ou pular o levanta.
- Sentado, ele pode orar, abençoar, ensinar e chamar. Repartir pão pede que se levante.

### 10.5 Ensinar

- Lê a parábola do semeador, da Bíblia Livre: na primeira vez Marcos 4,3 a 4,9; na segunda, 4,14 a 4,20; e alterna (SG:208). O texto vem de [`ios/Dados/missoes/textos/mc-semeador.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/Dados/missoes/textos/mc-semeador.json). O trecho do narrador antes de "disse-lhes: " é retirado (SG:212).
- Começa 0,4 s depois do gesto; entre versículos, 1,3 s; cada um fica 1,15 vez o tempo de leitura (SG:219). Botões: "Próximo versículo" e "Encerrar o ensino" (SG:384-385).
- De pé, ele procura o lado com mais lugar: testa giros de 0, ±0,45, ±0,9, ±1,5, ±2,2 rad e meia-volta, com valor `lugares × (1 − 0,17·|giro|)` (SG:105-109). Sentado, não gira. A câmera vai 0,62 rad para o lado.
- Com menos de três lugares: "A rua aqui é estreita. Num lugar aberto, mais gente se junta." por 3,4 s (SG:111). O ensino continua.
- Convida uma pessoa a cada 1,7–2,2 s. O raio cresce com o tempo: `min(26; 9 + 0,8·segundos)` metros, só para quem está no mesmo piso, com até 1,3 m de diferença (SG:229-243). Quem é mais velho ou não passa de 1,5 m/s só é chamado a até 12 m (SG:234).
- A primeira fila, a menos de 2,75 m, senta-se; não senta quem tem número múltiplo de 4 nem quem carrega cesto (SG:239).
- Quem trabalha, está em banca ou conversa, a até 8,6 m, levanta a cabeça por 2,7 s (SG:245-253). Sem lugar, quem passa para por 5 a 9 s (SG:255-260).
- No fim, até quatro pessoas dizem algo, só sobre versículos já lidos (SG:27-31): Marcos 4,8 "O meu campo tem caminho, pedra e terra boa. Acho que eu também."; 4,4 "Quanta semente minha já ficou para os pássaros!"; 4,7 "Conheço bem esses espinhos. Tenho alguns para arrancar."; 4,20 "Quero que a minha terra seja boa."; e três falas gerais.
- Até duas pedem para segui-lo, no máximo um terço dos ouvintes, até três ao todo e nunca tarde da noite: "Posso ir com você um pouco?" ou "Vou na mesma direção. Posso acompanhar você?" (SG:267-293).

### 10.6 Repartir o pão

![Jesus, de frente e em pé, reparte o pão numa praça. Um homem recebe um pedaço e uma mulher de turbante estende a mão. Outros vizinhos olham.](../imagens/jogo/12-repartir-o-pao.jpg)

*O gesto de repartir o pão, e as pessoas que respondem a ele. Jogo do iPhone, desenhado na prévia do PC.*

- Recusas: "Você não tem pão. Asse um no forno de casa ou compre na banca do padeiro."; "Levante-se para repartir o pão."; "Não há ninguém por perto para receber o pão." (SG:55-59).
- Até quatro pessoas, a menos de 9 m, sem cesto. Os cansados vêm primeiro: os mais velhos e quem anda como velho, curvado, abatido, manco ou com cajado (SG:115-129).
- Lugares a 1,04 m dele, a ±0,36 e ±1,12 rad do rumo da primeira pessoa (SG:124). A câmera vai 1,3 rad para o lado, para mostrar o pão e os rostos.
- Ele parte o pão aos 0,7 s, durante 3,3 s. Cada entrega leva 0,6 s. Um pão sai da bolsa na primeira entrega. Nos primeiros 6 s a prioridade é de quem está cansado. Acaba quando todos têm, ou aos 16 s. Cada um come em 11 s (SG:298-353).
- Falas: "Que pão bom! A paz esteja com a sua casa."; "Um pedaço para mim e um pouco para quem ficou em casa."; "Pão repartido tem outro gosto."; dos cansados: "Eu ainda não tinha comido hoje. A paz esteja com você." e "Você me serviu primeiro. Não vou esquecer." (SG:37-38).

### 10.7 Chamar

- Escolhe a pessoa livre e visível a até 6,5 m e a até 1 rad da frente dele (SG:79-85).
- Recusas: "Já há gente bastante caminhando com você." (três acompanhantes); "Os seus discípulos já caminham com você. Para chamar mais alguém, fique de frente para a pessoa."; "Fique de frente para alguém que esteja livre." (SG:60-65).
- A pessoa responde 1,15 s depois. Quem é mais velho ou anda a no máximo 1,5 m/s recusa com carinho, sem perder a lembrança: "Eu iria, mas as minhas pernas já não acompanham você." ou "Vá na paz. Eu ando devagar demais para ir junto." (SG:33).
- Quem aceita diz "Vou com você.", "Vou, sim. Hoje não me esperam cedo." ou "Eu acompanho você até ali." (SG:34).

### 10.8 Poses

As poses vêm de [`Hero/CarePose.swift:7-31`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Hero/CarePose.swift#L7-L31): `lay`, `lift`, `command`, `invite`, `bless`, `breakBread`, `pray`, `teach`, `look`. Cada uma recebe peso (0 a 1), joelho, ponto a tocar, direção da palma, dedos, duas mãos ou uma, progresso, entrega e olhar. São calculadas no corpo, não são clipes. **Os seis gestos livres já estão gravados** como clipes do herói, um por gesto, na pasta de trabalho `gestos/` (`gestos.json` e seis `heroi_*.glb`), com os tempos em `DT_Gestos`; nenhum foi importado no Unreal ainda. As poses das curas (`lay`, `lift`, `command`, `look`) não têm clipe: precisam de clipes novos ou de um Control Rig. **Sugestão:** usar IK só para pousar a mão no ponto exato.

---

## 11. O círculo: quem vem, fica, segue e vai embora

Uma pessoa pode ser convidada quando não tem banca, par, ferramenta, circuito de estrada nem posto no cais, não está reagindo a um esbarrão, não vai para casa, não é o guia do poço e não está numa parede (`isFree`, SC:84-88).

| Valor | Número | Lugar |
|---|---|---|
| Fases | convidada, vindo, ficando, seguindo, saindo | SC |
| Motivos | lição, pão, caminho | SC |
| Acompanhantes ao mesmo tempo | 3 | SC:50 |
| Tempo máximo ao lado dele | 95 s | SC:50 |
| Distância máxima do lugar onde estava | 75 m | SC:50 |
| Distância a que anda quem vai ao lado dele (`apart`) | 1,15 m | SC:52 |
| Maior distância de onde alguém deixa o que faz para ouvi-lo (`hearing`) | 26 m; 12 m para quem anda devagar | SC:54; SG:234 |
| Fileiras do meio círculo | 2,35 / 3,35 / 4,35 / 5,3 m | SC:96 |
| Meia abertura do meio círculo / um lugar a cada | 1,28 rad / 1,08 m de arco; nunca a menos de 0,92 m de outro | SC:97-104 |
| Desnível aceito | 0,5 m, com linha livre até ele | SC:102 |
| Caminho máximo até o lugar | 36 m | SC:181 |
| Passo de quem vem / de quem sai | `max(1,18; próprio)` / `max(1,1; próprio)` m/s | SC:281, 303 |
| Passo de quem segue | de 0,55 a 2,35 m/s, puxado pelo dele | SC:331 |
| Freio / aceleração | −5 / +2,6 m/s² | SC:437 |

Seguindo, dois vão ao lado e o terceiro vai a 1,75 m ou mais atrás (SC:336-362). Quem segue é liberado quando uma cena precisa dele, quando é tarde, quando ele some por mais de 14 s, quando fica a mais de 17 m, ou quando chega aos 95 s ou aos 75 m (SG:176). Eles nunca passam à frente para se pôr atrás, e contornam quem está parado.

O botão "Seguir seu caminho" se despede de todos quando ele está parado e um deles anda há mais de 3 s, a menos de 4,5 m (SG:387). Despedidas (SG:35-36): "Daqui eu volto. A paz esteja com você.", "Foi bom andar com você. O meu caminho é por ali.", "Preciso voltar. Até outro dia!"; à noite, "Está escurecendo. Vou para casa. A paz esteja com você.".

O círculo não é salvo; a lembrança é. O diário conta que em 651 de 732 pontos da vila há lugar para doze ouvintes ([`ios/GESTOS.md`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GESTOS.md)).

---

## 12. O que as pessoas lembram

`GestureMemory` (FG:50-90), salva com a chave `FreeGestures`, versão 1. O salvamento guarda também o total de pessoas da rua. **Os números das pessoas só valem enquanto o plano da rua for o mesmo**; se o Unreal mudar o plano, a lembrança antiga deve ser descartada, não atribuída a outra pessoa.

| Campo | Sentido |
|---|---|
| `id` | número da pessoa |
| `day` | dia em que aconteceu |
| `isBlessed` | foi abençoada |
| `said`, `greeted` | quantas vezes já falou disso; último dia em que cumprimentou primeiro |
| `deed` | lição, pão ou caminho |
| `prayers`, `lessons` | contadores para alternar os textos |

- No máximo 48 pessoas lembradas; a mais antiga é esquecida (FG:62).
- Quem foi abençoado cumprimenta primeiro, uma vez por dia, a até 2,6 m; depois há 20 s sem outro cumprimento (FG:378-389). Depois de uma bênção, espera 45 s (FG:360).
- No mesmo dia: "Foi você quem me abençoou! Já contei aos vizinhos.", "Ainda penso na bênção que você me deu.", "A sua bênção me acompanhou pela rua toda." Depois: "Eu me lembro da sua bênção. Naquela noite dormi em paz.", "Desde a sua bênção, a minha casa anda mais calma.", "Em casa perguntaram quem me abençoou. Eu falei de você." (FG:97-99).
- Quem viu a oração diz uma vez: "Eu vi você orando. Baixei a voz sem perceber." ou "Quando você orou, a rua inteira ficou quieta." (FG:100).
- Lição, pão e caminho têm falas próprias em SG:39-41.

A lembrança das curas é separada ([seção 14.3](#143-memória-das-curas)).

---

## 13. Doentes e atormentados: encontrar, curar, libertar

Pasta `Healing/`. O comentário de [`RoadOfMercy.swift:1-3`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/RoadOfMercy.swift#L1-L3) cita Mateus 4,23-24 e 8,16-17 e Marcos 6,56 como base. Todas as pessoas, nomes e falas são autorais, com "Narrativa do jogo" ([`LifeStory.swift:1-2`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/LifeStory.swift#L1-L2)).

### 13.1 As oito aflições

| Aflição (chave) | Ação e botão | Segurar (s) | Longe da rua (m) | Marcas no corpo | Versículo mostrado |
|---|---|---|---|---|---|
| Cego (`blind`) | "Tocar os olhos" | 3 | 0–1,1 | sujeira 0,55; pano rasgado 0,2 | Mateus 11,5 (parte) |
| Não anda (`lame`), no chão | "Tomar pela mão" | sobem juntos | 0–1,1 | sujeira 0,7; rasgado 0,3 | Mateus 11,5 (parte) |
| Não anda, com muleta | "Impor a mão" | 2,8 | 0–1,1 | idem | idem |
| Febre (`fever`) | "Pôr a mão na testa", depois "Tomar pela mão" | 2,6 e juntos | dentro de casa | sujeira 0,1 | Mateus 8,17 (parte) |
| Mão ferida (`withered`) | "Tomar a mão ferida" | 2,8 | 0–1,1 | sujeira 0,25 | Mateus 4,23 (parte) |
| Encurvado (`bent`) | "Impor as mãos", as duas | 3,2 | 0–1,1 | sujeira 0,35; rasgado 0,15 | Marcos 6,56 (parte) |
| Doença de pele (`skin`) | "Estender a mão e tocar" | 3 | 2,6–5,5 | sujeira 0,5; feridas 1; rasgado 0,6 | Mateus 11,5 (parte) |
| Não ouve (`deaf`) | "Tocar o ouvido" | 2,8 | 0–1,1 | sujeira 0,1 | Mateus 11,5 (parte) |
| Atormentado (`tormented`) | "Ordenar com autoridade", sem tocar | 6,6 | 2,2–6 | sombra 1; sujeira 0,95; rasgado 1 | Mateus 8,16 (parte) |

Fonte: [`Ailment.swift:20-67`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/Ailment.swift#L20-L67). As partes exatas dos versículos estão em [`:56-67`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/Ailment.swift#L56-L67). Ordem dos encontros: cego, encurvado, atormentado, febre, não anda, pele, não ouve, atormentado, mão ferida ([`:8`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/Ailment.swift#L8)). Nunca dois iguais seguidos.

### 13.2 As vidas

[`LifeStory.swift:35-154`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/LifeStory.swift#L35-L154) traz 34 histórias: 4 de cada aflição e 6 de atormentados. Cada uma tem nome, sexo, idade, como é vista antes de se saber o nome, um parente quando existe, um chamado, duas falas, um agradecimento e duas falas para outros dias. Os doentes de febre, os que não ouvem e os atormentados têm sempre um parente ao lado. Depois das 34, os nomes seguem uma lista de 12 homens e 12 mulheres ([`:157-167`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/LifeStory.swift#L157-L167)).

**Estas falas estão no código Swift, não em `ios/Dados`.** O gerador de tabelas (`tools/unreal/tabelas.mjs`) lê `ios/Dados` e os JSON gravados do jogo rodando (pastas de trabalho `mundo/` e `gestos/`); nenhum dos dois traz essas falas. O mesmo vale para as falas da rua ([seção 9](#9-conversa-e-guia-do-poço)), dos gestos ([seção 10](#10-os-seis-gestos)) e das lembranças ([seção 12](#12-o-que-as-pessoas-lembram)). **Sugestão:** fazer o exportador da ponte escrever essas listas em JSON e criar as tabelas `DT_Vidas`, `DT_FalasDaRua` e `DT_FalasDosGestos`, sem copiar à mão.

### 13.3 Onde e quando aparecem

| Regra | Valor | Lugar |
|---|---|---|
| Confere a cada | 0,45 s | [`RoadOfMercy.swift:59`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/RoadOfMercy.swift#L59) |
| Primeira espera do jogo | 9 s | [`:24`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/RoadOfMercy.swift#L24) |
| Depois de pôr alguém / depois de uma cura | 14 s / 35 s | [`:121`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/RoadOfMercy.swift#L121), [`:130`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/RoadOfMercy.swift#L130) |
| Anel onde é posto | 40 a 116 m dele | [`:9`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/RoadOfMercy.swift#L9) |
| Distância entre dois que esperam | 55 m | [`:8`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/RoadOfMercy.swift#L8) |
| No máximo por perto | 2 numa cidade, 1 numa estrada | [`:11`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/RoadOfMercy.swift#L11) |
| Aparece | só a menos de 108 m e sem ser visto | [`:72`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/RoadOfMercy.swift#L72) |
| Sai | além de 128 m sem ser visto, ou durante uma missão | [`:75`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/RoadOfMercy.swift#L75) |
| É esquecido | além de 200 m | [`:78`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/RoadOfMercy.swift#L78) |
| No máximo esperando no mundo | 6 | [`:80`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/RoadOfMercy.swift#L80) |
| Febre | na casa, com a porta que se abre | [`Encounter.swift:61`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/Encounter.swift#L61) |

O lugar escolhido fica livre de alvos de missão (7 m), da história (5 m), dos lugares de missão (3 m; 6 m no início), das bancas (2,3 m) e das portas (1,9 m) ([`MercyPlaces.swift:36-40`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/MercyPlaces.swift#L36-L40) e [`:123-129`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/MercyPlaces.swift#L123-L129)). Os botões de cura somem durante missões, sobre telhados, sentado, no barco ou montado ([`RoadOfMercy.swift:225-228`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/RoadOfMercy.swift#L225-L228)).

### 13.4 O encontro e a mão

- Ele repara a 13 m ([`Encounter.swift:10`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/Encounter.swift#L10)). O doente ou o parente chama uma vez, entre 1,5 e 13 m ([`:118`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/Encounter.swift#L118)).
- "Ouvir · nome" a 2,5 m (3,4 m para pele e atormentados). Da primeira fala em diante o jogo usa o nome ([`:236-254`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/Encounter.swift#L236-L254)).
- O botão da cura vale a 2,15 m; a ordem com autoridade, a 3,4 m ([`:229-241`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/Encounter.swift#L229-L241)).
- **Segurar o botão.** O progresso sobe enquanto a mão repousa. Solto por mais de 0,4 s, desce a metade da velocidade ([`:313`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/Encounter.swift#L313)). Parado por mais de 4 s, a cura termina sem efeito ([`:320`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/Encounter.swift#L320)). Um toque curto conta por 1,35 s, para quem não pode segurar. Dica: "Com calma. Mantenha o dedo no botão enquanto a mão repousa." ([`:318`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/Encounter.swift#L318)).

**Atormentado.** Se ele corre a mais de 2,1 m/s a menos de 7 m, a pessoa foge a 1,9 m/s e o parente diz "Devagar, senhor. Quem corre para ele só o assusta." ([`:169-204`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/Encounter.swift#L169-L204)). A menos de 5,2 m, andando, ela para. Ordenar com passo acima de 1,9 m/s é recusado: "Chegue com calma. Pare diante dele." ([`:277`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/Encounter.swift#L277)). Durante a palavra, o tormento resiste aos 1,25, 3,15 e 5,0 s, por 1,05 s cada vez ([`:272`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/Encounter.swift#L272)): "A sombra resiste. Ele se encolhe, e o pó gira aos seus pés."; na terceira ele cai de joelhos. Quem solta durante uma resistência volta 0,45 s antes dela: "Ainda não. Permaneça firme, sem pressa." Durante a ordem aparece "Uma palavra, dita sem erguer a voz." O jogo não escreve palavras para ela.

**Aproximação** (`Care.swift`): ele chega a 0,5 m de quem está em pé, 0,66 m de quem está de joelhos ou 1,55 m para ordenar ([`:107`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/Stage/Care.swift#L107)). Para quem está abaixo de 0,98 m de altura, ele desce sobre um joelho ([`:89`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/Stage/Care.swift#L89)). Anda a 0,35–1,35 m/s ([`:238`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/Stage/Care.swift#L238)). Estender a mão leva 0,85 s, ou 1,15 s ajoelhado ([`:290`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/Stage/Care.swift#L290)); recolher, 0,8 s. Levantar alguém leva até 7 s ([`:298-305`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/Stage/Care.swift#L298-L305)). Desiste depois de 9 s se está parado, depois de 18 s em todo caso, ou na quarta tentativa ([`:278-287`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/Stage/Care.swift#L278-L287)), sem teleportar ninguém. O arquivo é `Episodes/Stage/Care.swift`.

### 13.5 Depois do toque

1. A memória é gravada na hora, antes de qualquer cena ([`RoadOfMercy.swift:127-145`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/RoadOfMercy.swift#L127-L145)).
2. Aparece a frase da mudança, por exemplo "Primeiro o vento. Depois as vozes da rua, uma a uma." ([`Ailment.swift:70-81`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/Ailment.swift#L70-L81)).
3. As marcas somem: sombra em 2,6 s, feridas em 4 s, sujeira e rasgos em 5,5 s ([`Encounter.swift:391-392`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/Encounter.swift#L391-L392)).
4. A pessoa vive a cura com o corpo: 10,8 a 15,6 s de movimentos próprios de cada aflição ([`:396-403`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/Encounter.swift#L396-L403), [`:434-537`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/Encounter.swift#L434-L537)).
5. Ela agradece. Na primeira cura de cada tipo, e depois a cada quatro, aparece o versículo; nas outras, uma fala de quem viu: "Vocês viram? Eu vi, com estes olhos.", "Passo por aqui todo dia. Nunca vi uma coisa dessas.", "Corra, vá contar em casa!", "Quem é ele, que faz isso no meio da rua?", "Eu trazia água para essa pessoa. Todo dia, água." ou "Deus se lembrou da nossa rua." ([`RoadOfMercy.swift:140-141`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/RoadOfMercy.swift#L140-L141)).
6. Quem está a menos de 9 m para e olha por 5,5 s ([`:137`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/RoadOfMercy.swift#L137)).
7. Uma pessoa em cada três curadas segue com ele um pouco ([`:157`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/RoadOfMercy.swift#L157)), menos quem foi curado dentro de casa ou na porta de Simão ao pôr do sol.

**Notícias.** Metade das pessoas, na primeira conversa e a cada três, conhece alguém que sofre: "Se é você quem cura, procure o velho cego. Fica a uns 60 passos daqui, a leste." ([`:188-210`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/RoadOfMercy.swift#L188-L210)). O número de passos é a distância dividida por 0,75, arredondada para dezenas, no mínimo 20. A partir daí o mapa mostra um ponto com a descrição, e com o nome depois da conversa ([`:212-220`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/RoadOfMercy.swift#L212-L220)). **Não há contador na tela para o jogador; o que ele fez se vê na rua.**

---

## 14. A vida depois da cura e a porta ao pôr do sol

### 14.1 Vizinhos curados

`HealedLife.swift`: até três presentes ao mesmo tempo ([`:7`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/HealedLife.swift#L7)); chegam a 16–84 m sem serem vistos ([`:110`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/HealedLife.swift#L110)) e saem sem serem vistos além de 100 m ([`:96`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/HealedLife.swift#L96)). Quem o segue anda a 1,45 m/s por até 75 s, e volta se ele fica a mais de 26 m, se está a mais de 150 m do lugar da cura ou se ele monta ([`:47-49`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/HealedLife.swift#L47-L49), [`:85`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/HealedLife.swift#L85)): "Deixe-me ir um pouco com você." e "Daqui eu volto. Vão querer ouvir de mim o que aconteceu.".

A menos de 4,6 m, uma vez por período do dia, a pessoa cumprimenta ([`:124-132`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/HealedLife.swift#L124-L132)): "A paz esteja com você!", "É ele! Venha ver, é ele!", "Que alegria ver você por aqui!", "Bom dia! Hoje eu acordei e agradeci.", "Olhe para mim. De pé, no meio da rua!" ([`:8`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/HealedLife.swift#L8)). O botão "Conversar · nome" vale a 2,3 m e usa as falas para outros dias. Uma pessoa em cada duas, depois de uma conversa, oferece "Receber o pão · nome": "Leve este pão. Foi feito com as minhas mãos, para o seu caminho." ([`:182-196`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/HealedLife.swift#L182-L196)). O doente curado mora na rua onde foi curado, e aparece fazendo coisas do dia a dia ([`:154-172`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/HealedLife.swift#L154-L172)).

### 14.2 A porta da casa de Simão

Depois de cinco curas desde a última noite dessas, as pessoas avisam: "Todos falam disso. Quando o sol se puser, vão levar os doentes à porta da casa de Simão." ([`SunsetCrowd.swift:7`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/SunsetCrowd.swift#L7), [`RoadOfMercy.swift:207`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/RoadOfMercy.swift#L207)). Ao pôr do sol, a menos de 130 m da casa em `(−16,05; 246,15)` ([`SunsetCrowd.swift:14`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/SunsetCrowd.swift#L14), [`:30`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/SunsetCrowd.swift#L30)), há três doentes de aflições diferentes, sem febre, oito pessoas a 4,4–9,5 m e duas lamparinas ([`:8`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/SunsetCrowd.swift#L8), [`:66-95`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/SunsetCrowd.swift#L66-L95)). O sol espera enquanto ele está a menos de 45 m ([`:23`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/SunsetCrowd.swift#L23)). Citações: Marcos 1,32, 1,33 e parte de 1,34 ([`:40`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/SunsetCrowd.swift#L40), [`:46`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/SunsetCrowd.swift#L46)). No mapa: "À porta da casa de Simão". No Unreal, a casa fica em `X = −1605, Y = 24615`.

### 14.3 Memória das curas

Chave `RoadOfMercy`, versão 1 ([`MercyMemory.swift:22-43`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/MercyMemory.swift#L22-L43)).

| Campo | Sentido |
|---|---|
| `next`, `pending` | próxima pessoa da lista e quem ainda não foi achado |
| `waiting` | quem espera: número, lugar, se já foi ouvido, se está no mapa |
| `healed` | até 120 curados: número, lugar, conversas, se deu pão |
| `count` | todas as curas, também as que saíram da lista |
| `evening` | quantas havia na última noite à porta |

---

## 15. As pessoas de cena

As missões e as curas usam pessoas próprias, com número menor que −1000, que não vêm do plano da rua (`Episodes/Stage/StagedPerson.swift`).

| Valor | Número | Lugar |
|---|---|---|
| Figuras de homem / de mulher | 9 / 7 | [`StagedPerson.swift:19-20`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/Stage/StagedPerson.swift#L19-L20) |
| Mais velhos | anciao, oleiro / matriarca, feirante | [`:24-28`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/Stage/StagedPerson.swift#L24-L28) |
| Corpulência | 0,96–1,05 | [`:30`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/Stage/StagedPerson.swift#L30) |
| Passo comum | 1,15 m/s | [`:187`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/Stage/StagedPerson.swift#L187) |
| Giro | 2,6 rad/s; 0,9 em postura baixa (no chão) | [`:390`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/Stage/StagedPerson.swift#L390) |
| Aparece ou some em | 0,7 s, nunca à vista de perto | [`:274`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/Stage/StagedPerson.swift#L274) |
| Preso por mais de | 1,6 s: tenta outro caminho | [`:370`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/Stage/StagedPerson.swift#L370) |
| Alcance de cena | 95 m | [`Stage.swift:127`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/Stage/Stage.swift#L127) |
| Perto do corpo dele | a pessoa cede depois de um toque a menos de 0,95 m: 1,5 s, 0,85 m para o lado | [`Stage.swift:287-301`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/Stage/Stage.swift#L287-L301) |

**Doze posturas** ([`StagePose.swift:117-128`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/Stage/StagePose.swift#L117-L128)): de pé, encurvada, dobrada, agachada, num joelho, ajoelhada, sobre os calcanhares, prostrada, sentada no chão, sentada em altura dada, deitada, recostada. As passagens entre elas têm tempos próprios ([`:207-235`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/Stage/StagePose.swift#L207-L235); por exemplo, de dobrada a de pé, 1,5 + 1,7 s).

**Vinte e oito modos dos braços e da cabeça**, sobre qualquer postura (`StagePose.swift`, a partir de [`:238`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/Stage/StagePose.swift#L238)): repouso, braço doente, cobrir o rosto, cobrir o ouvido, dor, súplica, agradecimento, louvor, enrolado no manto, cajado, vara, cajado ao lado, apontar, oferecer, abraçar, braços cruzados, cobrir a boca, tatear, muleta, segurar a cabeça, mostrar a mão, braçada, saudar, mão escondida, espreguiçar, duas mãos, pousar, envergonhado.

**Grupos** ([`Gathering.swift:26-103`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/Stage/Gathering.swift#L26-L103)): livre, em volta (raio 1,7 m), seguindo, em fila. Anéis de 0,82 em 0,82 m, 0,86 m entre pessoas, até nove filas, passo 1,35 m/s; a fila abre passagem de 1,5 m.

**Coisas de mão** (`Healing/HandThings.swift`): cajado de 1,42 m e muleta, que caem em 0,72 s, e esteira, que é enrolada debaixo do braço. A padiola (`Litter`, [`Episodes/Stage/Stage.swift:415-430`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/Stage/Stage.swift#L415-L430)) tem 2,5 m, vai a 0,74 m do chão com quatro carregadores a 0,9 m/s.

**No Unreal:** nenhuma dessas posturas existe como clipe ou como pose. Sem elas, as missões da [parte 04](04-missoes.md) não podem ser montadas com figuras aprovadas. Pela regra do projeto, não preencher com a pose de origem da malha nem com boneco.

---

## 16. Os discípulos

### 16.1 Quem são

| Discípulo | Maneira de andar | Altura (m) | Lugar ao lado dele (direita; atrás) | Atraso ao segui-lo (s) |
|---|---|---|---|---|
| Simão | pesado | 1,744 | −1,20; −0,10 | 0,30 |
| André | comum | 1,736 | 1,25; 0,25 | 0,48 |
| Tiago | apressado | 1,793 | −0,98; 1,60 | 0,34 |
| João | alegre | 1,692 | 1,02; 1,85 | 0,62 |

Fontes: [`Calling/Disciple.swift:7-19`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Calling/Disciple.swift#L7-L19), [`Calling.swift:105`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Calling/Calling.swift#L105), [`:238`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Calling/Calling.swift#L238). Na conversão, "direita; atrás" é um deslocamento no referencial dele: `mundo = lugar + direita·(cos h; sen h) − atrás·(sen h; −cos h)` em (x, z), e depois ×100 com Y = z.

Sem o arquivo da malha, o discípulo não está lá ([`Disciple.swift:2-3`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Calling/Disciple.swift#L2-L3)). Eles são quatro e nenhum outro o segue de modo permanente. Os outros oito dos Doze existem só na missão do monte (`Episodes/TheTwelve.swift`), com nomes de Marcos 3,16-19 e falas autorais.

### 16.2 O chamado

O primeiro episódio usa Marcos 1,16-20. Simão e André lançam a rede em água rasa, a 9,1 m da margem ([`Calling.swift:100-101`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Calling/Calling.swift#L100-L101)). Tiago e João remendam redes no barco de Zebedeu, que fica com ele e dois empregados: Zebedeu usa a figura anciao, 1,71 m; os outros são pescador, 1,74 m, e cordoeiro, 1,72 m ([`BoatFamily.swift:7-11`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Calling/BoatFamily.swift#L7-L11)). Cada um é chamado uma vez, larga o trabalho, pula do barco em 0,74 s quando está nele ([`Calling.swift:257`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Calling/Calling.swift#L257)) e corre até ele a no máximo 4,35 m/s ([`Calling.swift:275`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Calling/Calling.swift#L275)).

### 16.3 Como o seguem

| Valor | Número | Lugar |
|---|---|---|
| Passo: segue a distância | `min(2,6; 0,7 + 1,2·distância)` m/s | [`Calling.swift:365-401`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Calling/Calling.swift#L365-L401) |
| Alcança o passo dele | `clamp(passo + 0,9; 1,6; 5,5)`, até 5,6 m/s | [`:391`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Calling/Calling.swift#L391), [`:401`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Calling/Calling.swift#L401) |
| Distância dele / entre eles / dos outros | 0,92 / 0,78 / 0,80 m | [`:395`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Calling/Calling.swift#L395) |
| Rua estreita: ao lado vira atrás | fatores 1 / 0,62 / 0,3 | [`:349`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Calling/Calling.swift#L349) |
| Preso por mais de | 1,2 s: caminho próprio | [`:413-418`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Calling/Calling.swift#L413-L418) |
| Água o atrasa em até | 52 % | [`Disciple.swift:74`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Calling/Disciple.swift#L74) |
| Trilha dele guardada | um ponto a cada 0,4 m, 900 pontos | [`Disciple.swift:108`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Calling/Disciple.swift#L108) |
| Animado menos longe | 20 quadros/s além de 26 m; 9 além de 55 m | [`Disciple.swift:86`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Calling/Disciple.swift#L86) |

Quando uma cena o leva para longe, eles voltam 9 m atrás dele, onde ninguém olha ([`:82-86`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Calling/Calling.swift#L82-L86)). Isso vale para os discípulos, nunca para o herói.

Quem fica com ele depois de uma missão é decidido pelo campo `discipulos` de cada passo (`App/GameModel.swift`, `calling.keep`) e pela lista "Permanece" dos dados.

---

## 17. Outros grupos: pescadores nos barcos, portos e o pátio do Templo

**Pescadores** (`Boats/FishingCrew.swift`). Sete pescadores nos barcos 5, 7, 8, 9, 11, 14 e 15, figuras pescador e oleiro, 1,67–1,79 m ([`:7-12`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Boats/FishingCrew.swift#L7-L12)). Trabalham com linha (cordão de 0,012 m). Notam o herói a 13,4 m e o esquecem a 19 m ([`:132-133`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Boats/FishingCrew.swift#L132-L133)). O botão de chamar vale a 7,5 m ([`:14`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Boats/FishingCrew.swift#L14)), e a resposta demora 1,96 s ([`:13`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Boats/FishingCrew.swift#L13)): "Paz pra você! Boa travessia.", "Olá! Cuidado com a linha de pesca.", "Bom te ver por aqui! Vá com calma.", "Que o vento sopre a seu favor!" ([`:15-17`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Boats/FishingCrew.swift#L15-L17)). Existem até 143 m; posados em todo quadro até 22 m, depois a cada 0,072 s, e a cada 0,135 s além de 51 m ([`:113`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Boats/FishingCrew.swift#L113)).

**O cesto de junco** (`Boats/CreelFavour.swift`, `BasketDrift.swift`, `Creel.swift`, `LakeNeighbours.swift`). É um favor livre, fora das missões. O pescador do barco 5, ancorado com a popa em `(−23,84; 357,17)`, perdeu um cesto que boia em volta de `(−16; 385)`. No Unreal: popa `X = −2384, Y = 35717`; cesto `X = −1600, Y = 38500`.

| Etapa guardada | Botão | Onde vale | Fala |
|---|---|---|---|
| nenhuma | "Ajudar o pescador" | a até 7,5 m dele | Pescador: "Meu cesto de junco caiu na água. Está boiando ali ao sul, a uns trinta metros." |
| `accepted` | "Recolher cesto" | a nado, 1,55 m; do barco, 2,65 m ou pela borda | Você: "Peguei o cesto pela alça! Vou devolver ao pescador." |
| `returned` | "Devolver cesto" | 3 m a nado; 7,5 m de barco | Pescador: "É esse mesmo! Obrigado por trazer meu cesto de volta." |
| `completed` | — | — | o barco 5 passa a poder ser emprestado |

Preso por uma rede no fundo, o cesto anda devagar até 1,5 m para leste e oeste e 0,95 m para norte e sul ([`BasketDrift.swift:7-19`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Boats/BasketDrift.swift#L7-L19)), e um casco que passa perto o empurra. Recolhido, ele vai às costas, a reboque por um cordão quando se nada, ou no convés. A etapa fica no registro de encontros com a chave `cafarnaum-cesto-de-junco` ([P04 §10.5](04-missoes.md#105-os-outros-registros)).

**O leme emprestado** (`Boats/FisherLoan.swift`). A até 4,8 m do pescador aparece "Pedir o leme": "Pode subir pela lateral. Eu fico na popa." Depois, "Devolver o leme": "Obrigado! Vou pescar por aqui." Só um barco por vez; o pescador continua a bordo, na popa. O barco 5 só é emprestado depois do cesto devolvido.

**Portos da região** (`Galilee/LakeQuay.swift`). Os portos de Genesaré, Magdala, Tibérias e Betsaida têm um pátio de trabalho com telheiro, toldos, varal, pilhas e um guincho de mão. Em cada um há pessoas fixas: um cordoeiro ou oleiro que trabalha no telheiro e um mercador por toldo (hortela e padeira; feirante e pescador; escriba e tecela; pescador e feirante, na ordem dos portos, [`:69`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/LakeQuay.swift#L69)). A altura delas é 1,63 m mais 0 a 0,135 m ([`:145`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/LakeQuay.swift#L145)). A peça que cairia numa rua, na água ou numa parede é deixada de fora, e com ela a pessoa ([`:99-124`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/LakeQuay.swift#L99-L124)).

**Pátio do Templo** (`Temple/TemplePeople.swift`). Cambistas, vendedores e peregrinos com raio 0,3 m ([`:37`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TemplePeople.swift#L37)). Quando a mesa vai virar, quem está nela sai 1,9 m para o lado, anda a 1,25 m/s e corre a 2,05 m/s ([`:37-38`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TemplePeople.swift#L37-L38), [`:55-63`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TemplePeople.swift#L55-L63)). Depois saem um a um, com 1,1 + 0,5·n s de intervalo, e os peregrinos a menos de 13 m olham por 7 s ([`:66-73`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TemplePeople.swift#L66-L73)). No fim todos os vendedores saem pela porta leste, de 94°, que abre em 0,96 s ([`:189-210`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TemplePeople.swift#L189-L210)). **Ninguém é tocado nem ferido.** Nas galerias andam três peregrinos por lado ([`:162-186`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TemplePeople.swift#L162-L186)).

---

## 18. Animais

### 18.1 O que existe

| Espécie | Malha | Raio (m) | Meia altura (m) | Passeio (m) | Passo (m/s) |
|---|---|---|---|---|---|
| Galinha | sim | 0,28 | 0,23 | 2,8 | 0,24 |
| Jumento | sim | 0,91 | 0,70 | 3,5 | 0,38 |

Fonte: [`Fauna/Animal.swift:9-13`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/Animal.swift#L9-L13). **Ovelhas, cabras e peixes vivos não têm malha e nunca aparecem** ([`Animal.swift:5`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/Animal.swift#L5)). Há sons de ovelha e de pássaro ([`Sound/NatureSound.swift:10-12`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Sound/NatureSound.swift#L10-L12), [`Sound/SoundTables.swift:131-132`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Sound/SoundTables.swift#L131-L132)), mas nenhum corpo. Figura de pássaro: não encontrada. `Fair/Flights.swift` trata de escadas, não de aves. Cavalo, camelo, cachorro e gato: não encontrados.

### 18.2 Onde vivem

O mundo é dividido em quadrados de 128 m, e cada quadrado tem sempre os mesmos animais ([`AnimalHerd.swift:8`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/AnimalHerd.swift#L8), semente 92471). O quadrado a mais de 96 m do herói não é carregado; ele escolhe de novo a cada 16 m; carrega até dois por vez e guarda 24.

| Regra | Valor | Lugar |
|---|---|---|
| Limite de animais ao mesmo tempo | 24 | [`AnimalHerd.swift:33`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/AnimalHerd.swift#L33) |
| Galinhas por quadrado | até 4 grupos de 3 | [`:167-168`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/AnimalHerd.swift#L167-L168) |
| Jumentos por quadrado | até 2 | [`:168`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/AnimalHerd.swift#L168) |
| Moradia | diante das casas, a 4 m da frente | [`:164`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/AnimalHerd.swift#L164) |
| Tamanho | 0,85 a 1,15 | [`:154`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/AnimalHerd.swift#L154) |
| Terreno aceito | altura ≥ 0,25 m, inclinação ≤ 0,45 | [`:129-149`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/AnimalHerd.swift#L129-L149) |
| Galinheiro do início | ponto de início do jogo + (−3,2; +6,8), raio 1,2 m | [`:23`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/AnimalHerd.swift#L23) |
| Jumento do início | ponto de início do jogo + (−4,3; +9,9), raio 1,7 m, rumo 1,14 | [`:24`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/AnimalHerd.swift#L24) |
| Poços de estrada | um jumento amarrado em cada, a (5,2; 1,2) no referencial do poço | [`:28-31`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/AnimalHerd.swift#L28-L31) |

Um jumento que andou com ele guarda o lugar onde ficou ([`:18`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/AnimalHerd.swift#L18), [`:104`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/AnimalHerd.swift#L104)). O teste exige mais de 14 poços com jumento.

### 18.3 Comportamento

| Regra | Valor | Lugar |
|---|---|---|
| Animado dentro de | 45 m | [`AnimalMotion.swift:15`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/AnimalMotion.swift#L15) |
| Notam o herói | a 4,38 m | [`AnimalManners.swift:26`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/AnimalManners.swift#L26) |
| Galinha se afasta quando ele anda a mais de | 1,02 m/s, a até 0,675·tamanho m/s | [`AnimalManners.swift:62`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/AnimalManners.swift#L62) |
| Jumento dá um passo de lado quando ele corre a mais de | 3,55 m/s, a até 1,45·tamanho m/s | [`AnimalManners.swift:40`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/AnimalManners.swift#L40) |
| Todo animal se afasta de um atormentado (sombra acima de 0,3) | a menos de 6,5 m; passo ×1,25, ou ×1,9 a menos de 3,5 m; fica no limite do seu quintal, de cabeça erguida | [`Game/Surroundings.swift:28`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/Surroundings.swift#L28), [`AnimalMotion.swift:9`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/AnimalMotion.swift#L9) e [`:70-75`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/AnimalMotion.swift#L70-L75) |
| Giro | 3,5 rad/s | `AnimalMotion.swift` |
| Galinha parada dá uma bicada a cada | 5 s | [`AnimalGestures.swift:46-49`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/AnimalGestures.swift#L46-L49) |
| Voz da galinha / do jumento | ganho 0,16 a 22 m / 0,1 a 55 m | [`SoundTables.swift:129-130`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Sound/SoundTables.swift#L129-L130) |

O corpo de colisão do jumento tem quatro cápsulas, até 1,36 m; o da galinha, uma, até 0,456 m ([`AnimalBody.swift:26-36`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/AnimalBody.swift#L26-L36)). Ele pula por cima de uma galinha, nunca de um jumento ([`AnimalSpace.swift:46`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/AnimalSpace.swift#L46)).

### 18.4 Cuidar dos animais

| Botão ([`AnimalCare.swift:144-167`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/AnimalCare.swift#L144-L167)) | Resultado |
|---|---|
| "Oferecer grãos" | Gasta grãos. A galinha bica aos 1,22, 1,74 e 2,27 s; o gesto leva 2,65 s ([`:178`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/AnimalCare.swift#L178)). |
| "Dar água ao jumento" | Usa o cantil; 3,55 s ([`:178`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/AnimalCare.swift#L178)). |
| "Acalmar galinha", "Acalmar jumento" | 2,1 s; o animal fica calmo por 8 s ou mais. |
| "Chamar galinha" | Atrai com grãos, a menos de 3,6 m ([`:246-248`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/AnimalCare.swift#L246-L248)). |
| "Conduzir jumento", "Soltar …" | Um animal por vez. Ele anda a 0,95 m/s com o jumento e a 0,6 com a galinha ([`:80`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/AnimalCare.swift#L80)). Solta além de 15 m ou parado por mais de 7 s ([`:241`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/AnimalCare.swift#L241)). |

O próximo punhado espera 32 s (`foodDelay`, [`:65`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/AnimalCare.swift#L65)).

---

## 19. O jumento: carinho, assobio, condução e montaria

### 19.1 Amizade

1. "Fazer carinho" a até 2,5 m, pela lateral, por 3,6 s ([`DonkeyBond.swift:19`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/DonkeyBond.swift#L19), [`:59`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/DonkeyBond.swift#L59)). Se o lado está errado: "Aproxime-se pela lateral, com espaço para se mover." ([`:83`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/DonkeyBond.swift#L83)).
2. O jumento passa a conhecê-lo: "Ele já conhece você. Afaste-se um pouco e assobie para chamá-lo." ([`:162`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/DonkeyBond.swift#L162)).
3. "Assobiar para o jumento", de 2,55 a 15 m ([`AnimalCare.swift:96`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/AnimalCare.swift#L96)). Ele para a até 1,73 m: "O jumento reconheceu o assobio." Desiste depois de 24 s, ou parado por 6 s ([`AnimalCare.swift:224`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/AnimalCare.swift#L224)).

A mão pousa no pescoço por números de vértices da malha revisada do jumento (11.073 vértices, [`AnimalGestures.swift:111-124`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/AnimalGestures.swift#L111-L124)). Se o Unreal reimportar outra malha, esses pontos precisam ser medidos de novo.

### 19.2 Montaria

| Valor | Número | Unidade | Lugar |
|---|---|---|---|
| Velocidade máxima | 4,0 | m/s | [`Riding.swift:26`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/Riding.swift#L26) |
| Velocidade sem correr | 45 % do comando | — | [`RidingTrip.swift:187`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/RidingTrip.swift#L187) |
| Marcha a ré | 0,85 | m/s | [`Riding.swift:27`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/Riding.swift#L27) |
| Aceleração / freio | 3,2 / 4,8 | m/s² | [`Riding.swift:27`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/Riding.swift#L27) |
| Giro parado / na velocidade máxima | 2,7 / 1,3 | rad/s | [`Riding.swift:27`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/Riding.swift#L27) |
| Zona morta do direcional | 0,08 | — | [`Riding.swift:27`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/Riding.swift#L27) |
| Monta a até | 1,8 m, desnível de 0,35 m | m | [`Riding.swift:137`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/Riding.swift#L137) |
| Montar e desmontar | 2,16 | s | [`RidingTrip.swift:18`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/RidingTrip.swift#L18) |
| Fator de ladeira | `clamp(1 − \|inclinação\|·1,22/0,82; 0,46; 1)` | — | [`Riding.swift:245`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/Riding.swift#L245) |
| Inclinação máxima para montar | 0,42 | — | [`RidingWorld.swift:28`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/RidingWorld.swift#L28) |
| Altura do cavaleiro | 1,76 m, raio 0,30 m | m | [`RidingWorld.swift:29`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/RidingWorld.swift#L29) |
| Escala de jumento que se monta | 0,8 a 1,2 | — | [`RidingTrip.swift:121`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/RidingTrip.swift#L121) |

Ele monta e desce por qualquer lado, desde que haja saída livre; se não há, o jogo explica: "Sem espaço para descer. Afaste-se um pouco." ([`RidingTrip.swift:202`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/RidingTrip.swift#L202)). Montado, não passa por portas de casa, não pisa em chão abaixo de 0,25 m nem na beira do lago, e cada passo é conferido contra paredes, árvores, pessoas e animais antes de ser dado ([`RidingWorld.swift:1-3`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/RidingWorld.swift#L1-L3), [`:28`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/RidingWorld.swift#L28), [`:155-165`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/RidingWorld.swift#L155-L165)). Botões: "Montar jumento", "Cancelar", "Continuar montado", "Descer do jumento" ou "Parar e descer". Texto de ajuda: "Arraste até a borda para trotar. Use Frear para parar." A tela mostra "JUMENTO · PASSO", "TROTE" acima de 2 m/s, "RÉ" ou "PARADO" ([`RidingTrip.swift:88-135`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/RidingTrip.swift#L88-L135)). No mapa, o pátio do jumento fica em `(−13,39; 43,23)`: `X = −1339, Y = 4323`.

**O passo do jumento** é calculado casco a casco, com o casco preso ao chão (`DonkeyGait.swift`). O trote entra aos poucos entre `(velocidade ÷ tamanho − 1,3) ÷ 0,7`. A cadência é 0,78 + 0,69·velocidade no passo e 1,35 + 0,315·velocidade no trote. A manta e a corda são feitas em código (`DonkeyPad.swift`), com textura de 512×256: lã B08961, índigo 33414A, garança 86392D e linho E1BC85. A túnica dele cai sobre a sela (`HeroTunic.swift`).

**No Unreal** existem só dois clipes do jumento: parado e andar a 0,38 m/s. Não há clipe de trote, de montar, de desmontar, de carinho nem do herói sentado na sela.

---

## 20. Peixe e pesca

Não há peixes vivos no lago. A pesca é feita com uma rede de arremesso na ponta do primeiro cais, a até 1,48 m dela ([`Crafts/Fishing.swift:50`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Crafts/Fishing.swift#L50)).

| Fase | Tempo (s) | Lugar |
|---|---|---|
| Girar / lançar | 0,31 / 0,91 | [`Fishing.swift:7`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Crafts/Fishing.swift#L7) |
| Espera até o peixe | 2,35 ± 0,36 | [`:7`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Crafts/Fishing.swift#L7), [`:66`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Crafts/Fishing.swift#L66) |
| "Puxar agora!" | a partir de 0,78 depois do peixe | [`:89`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Crafts/Fishing.swift#L89) |
| Bônus / recolher / escapa | 1,1 / 1,2 / 3,63 | [`:7`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Crafts/Fishing.swift#L7) |

Botões, em ordem: "Lançar a rede", "Lançando…", "Aguarde o peixe", "Puxar a rede", "Puxar agora!", "Recolhendo…", "Tentar de novo" ([`:9-12`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Crafts/Fishing.swift#L9-L12)). Puxar na hora certa dá "Três peixes na rede! Você recebeu duas moedas."; fora da hora, "Você pescou um peixe e recebeu uma moeda." ([`:76`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Crafts/Fishing.swift#L76)). A rede tem raio de 1,65 m ([`:118`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Crafts/Fishing.swift#L118)). Os peixes são formas instanciadas dentro da rede, três no máximo ([`:180-184`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Crafts/Fishing.swift#L180-L184)); os peixes da banca são parte da mercadoria. O cesto que um pescador perdeu no lago está na [seção 17](#17-outros-grupos-pescadores-nos-barcos-portos-e-o-pátio-do-templo).

---

## 21. O que o Unreal já tem e o que falta

Isto é um retrato da cópia do projeto lida na manhã de 28/12/2026; hoje ele pode ter mais ([P00 §8](00-planta.md#8-o-que-o-unreal-já-tem)).

**Já existe** no projeto Unreal de teste, ainda não publicado, ou na pasta de trabalho:

| Coisa | Onde |
|---|---|
| Malhas do herói, dos quatro discípulos, dos 18 moradores (retrato e rua), do jumento e da galinha | `/Game/GTA/Figuras/<nome>/`, exportador `unreal/Ponte/Sources/GTAExport/Figures.swift` |
| Clipes parado e andar de cada figura, correr do herói | `/Game/GTA/Figuras/<nome>/Movimento`, `importar-movimento.py`, `Motion.swift` |
| 5.485 rotas de moradores com ponto a cada 0,5 m, 2.102 parados com rumo, 8 caminhos | `movimento.json` (`ruas`, `parados`, `caminhos`) |
| Mapa jogável com o herói e até 16 parados e 12 andando perto do começo | `unreal/ferramentas/jogar.py:10`, `:111-132` |
| Filme com o herói e moradores numa rua | `unreal/ferramentas/filme.py` |
| 23 tabelas, escritas na pasta de trabalho `tabelas/`: missões, elenco, falas, as oito figuras novas, `DT_Moradores` (17.261 pessoas com figura, tinta, altura, corpulência, rota, propósito, horas, ferramenta e carga), `DT_Bancas` (1.460), `DT_Gestos` (6) | `tools/unreal/tabelas.mjs`, `Tabelas.h`, `importar-tabelas.py` (o importador ainda não rodou no editor) |
| Seis gestos do herói, 30 quadros/s, só os ossos, sem o pano | `gestos/heroi_*.glb` e `gestos.json`; fora do projeto na cópia lida |

**Limites do que existe.**
- `jogar.py` é uma escora: os moradores andam numa linha de ida e volta, com um raio vertical para o chão; não desviam, não falam e não têm hora. O próprio arquivo diz que ela é provisória. Na construção, `AResident` toma o lugar dela ([P00 §3.5](00-planta.md#35-gente)).
- As listas `ruas` e `parados` de `movimento.json` deixam de fora viajantes, mercadores, quem carrega cesto, quem trabalha com ferramenta e quem está no cais. `DT_Moradores` tem todos; use a tabela, não o `movimento.json`, para o plano da rua.
- `DT_Pessoas` só recebe as oito figuras de [`ios/Dados/pessoas.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/Dados/pessoas.json). As dez primeiras estão em [`src/data/portraits.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/src/data/portraits.json).
- A biblioteca de regras em DLL (`GTABridge`) tem só `gta_ready()` (`unreal/Ponte/Sources/GTABridge/Bridge.swift`). Nenhuma regra desta parte roda no Unreal ainda.

**Não existia no projeto, na cópia lida:** as poses de gesto dentro do projeto (os clipes estão só em disco), as doze posturas e os modos de braço, o cavalgar, o carinho, as roupas do dia, as marcas da doença, a multidão que desvia, as horas, a conversa, o círculo, a memória, as curas e as gravações de andar por pessoa.

---

## 22. Ordem de construção e provas de aceitação

Tudo abaixo é **sugestão**: a planta não provou nenhum destes passos.

| Passo | O que construir | Prova para seguir adiante |
|---|---|---|
| 1 | Importar `DT_Moradores` e `DT_Bancas`: número, figura, tintas, altura, corpulência, rota, propósito, ocupação, ferramenta, cesto, par | 17.261 linhas, 1.361 delas a até 420 m do centro de Cafarnaum; pessoa 0 a 50 com os mesmos dados |
| 2 | Multidão perto do herói: alcance 118 m, até 240 pessoas, escolha de 2,8 em 2,8 m, atrás da câmera ×6 | Ninguém aparece ou some no quadro; medição do quadro com 240 |
| 3 | Desvio, freio, passagem pela direita, esbarrão, "Pedir passagem" | Atravessar a rua da feira sem empurrar e sem ficar preso |
| 4 | Horas: porta de casa, bancas que fecham | Filme das 17 às 21 h: cada pessoa vista entra por uma porta |
| 5 | Conversa e guia do poço | As sete falas de banca e as oito de rua, com rótulo |
| 6 | Poses do herói: importar os seis clipes de `gestos/`; a descida e a subida de `heroi_sentar` pedem clipe novo ([P00 §8](00-planta.md#8-o-que-o-unreal-já-tem)) | De perfil, tronco ereto em todos; antes e depois lado a lado |
| 7 | Seis gestos, círculo e memória | Todas as recusas provocadas uma a uma |
| 8 | Posturas de cena e curas | Um encontro de cada aflição, do chamado à vida depois |
| 9 | Discípulos com andar gravado e fila em rua estreita | Dez minutos de rua sem ninguém preso ou atravessado |
| 10 | Animais, jumento, montaria com trote | Montar, trotar, descer dos dois lados e no lugar apertado |

A régua de aceitação do projeto (`unreal/CRITERIOS.md`, ainda não publicada) vale para toda figura: a mesma pessoa de frente, de lado, de costas e em três quartos; dobra do corpo limpa; filme de cerca de 20 s ao lado da referência.

---

## 23. Lacunas

1. Poses de cena, de trabalho, de montaria e de carinho não são exportadas nem existem como clipe. Os seis gestos estão gravados na pasta de trabalho `gestos/`, sem o pano, e estavam fora do projeto na cópia lida.
2. As gravações de andar de cada pessoa (perto de 11 m) não são exportadas; o Unreal só tem um clipe de andar por figura.
3. Manco, arrastando, tateando e com cajado não têm gravação própria nem no iPhone.
4. Começar, parar e virar não vêm de gravação para os moradores do iPhone, e no Unreal não existem como clipe.
5. Em ladeira o pé flutua até 1,6 cm ou afunda 0,9 cm no iPhone.
6. Ninguém carrega jarro ou saco andando.
7. Nenhum orçamento de multidão foi medido num iPhone real, nem no Unreal.
8. Ovelhas, cabras, pássaros e peixes vivos não têm corpo; pássaros e ovelhas têm só som.
9. As falas de rua, de gestos e de curas estão em código Swift e não em `ios/Dados`; não chegam às tabelas do Unreal (`gestos.json` traz só as falas ditas durante a gravação).
10. Os acompanhantes do círculo não são salvos: ao reabrir o jogo eles não estão lá (decisão registrada em [`ios/GESTOS.md`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GESTOS.md)).
11. A troca de tecido por hora do dia ou por clima para moradores: não encontrada.
12. O tempo de carregamento da multidão no Unreal: não encontrado.

---

[← 02 · O mundo](02-mundo.md) · [Próxima: 04 · As missões e a história →](04-missoes.md)
