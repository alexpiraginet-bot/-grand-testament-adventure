[← Planta para Unreal](../README.md)

# 01 · O herói, os controles e a câmera

Esta parte descreve Jesus como personagem do jogador: como ele anda, corre, pula, nada, sobe e se senta, o que cada botão faz e como a câmera o acompanha. Ela decide os números que o Unreal precisa igualar: velocidade, freio, giro, altura do degrau, distância da câmera. Serve a quem vai construir o movimento, a animação, os controles ou a câmera. Quem quer só conhecer o projeto pode começar pela [planta geral](00-planta.md). As palavras que você não conhecer estão no [glossário](../glossario.md).

> **Isto é um plano.** Nenhuma etapa dele foi cumprida no Unreal ainda. Os números desta parte vêm do jogo em Swift, que existe e roda no simulador; ele ainda não rodou num iPhone físico. À parte, há um projeto de teste no Unreal, ainda não publicado; a [P00 §8](00-planta.md#8-o-que-o-unreal-já-tem) diz o que ele tinha quando a planta foi escrita.

**De onde vêm os números.** Do código do jogo em Swift, no commit público `b6f3773`, do ramo `claude/ios-nativo-swift-250a68`. Quando um documento e o código discordam, vale o código.

**Como ler as fontes.** Um caminho sem pasta inicial parte de `ios/GTACore/Sources/GTACore/`. `App/` é `ios/App/`. `src/` é a versão web, na raiz do repositório. `arquivo:linha` é o lugar no commit acima; `:linha` sozinho é outra linha do arquivo citado antes. O que começa por `unreal/`, e os arquivos `importar.py`, `importar-movimento.py`, `mapa.py`, `filme.py`, `jogar.py` e `Placings.cpp`, são do projeto Unreal, ainda não publicado, assim como a ponte `GTAExport` e a biblioteca `GTABridge`: a citação diz de onde a informação veio, mas o arquivo ainda não pode ser aberto. "Não encontrado" quer dizer que a leitura do código não achou a informação. "Sugestão" marca uma ideia para o Unreal que ninguém experimentou ainda.

<details>
<summary><b>Conteúdo desta parte</b> (toque para abrir)</summary>

- [1. Regras fixas que valem aqui](#1-regras-fixas-que-valem-aqui)
- [2. Eixos, unidades e ângulos: do jogo para o Unreal](#2-eixos-unidades-e-ângulos-do-jogo-para-o-unreal)
  - [2.1 Conversão usada pelas ferramentas](#21-conversão-usada-pelas-ferramentas)
  - [2.2 Câmera](#22-câmera)
  - [2.3 Outras unidades](#23-outras-unidades)
- [3. O quadro: a ordem do que acontece](#3-o-quadro-a-ordem-do-que-acontece)
- [4. Entradas](#4-entradas)
  - [4.1 `GameInput` (`GameSimulation.swift:85–98`)](#41-gameinput-gamesimulationswift8598)
  - [4.2 Toque (o que existe no aplicativo)](#42-toque-o-que-existe-no-aplicativo)
  - [4.3 O texto do botão de pulo (`Game/Movement.swift:304–314`)](#43-o-texto-do-botão-de-pulo-gamemovementswift304314)
  - [4.4 Teclado e controle](#44-teclado-e-controle)
  - [4.5 Ângulo da câmera por ponto arrastado](#45-ângulo-da-câmera-por-ponto-arrastado)
- [5. O corpo do herói e o movimento com peso](#5-o-corpo-do-herói-e-o-movimento-com-peso)
  - [5.1 Medidas do corpo](#51-medidas-do-corpo)
  - [5.2 O passo da física (`Traversal.swift:295–364`)](#52-o-passo-da-física-traversalswift295364)
  - [5.3 Velocidades e forças com peso (`Game/Weight.swift`)](#53-velocidades-e-forças-com-peso-gameweightswift)
  - [5.4 O corpo desenhado](#54-o-corpo-desenhado)
- [6. A máquina de estados](#6-a-máquina-de-estados)
  - [6.1 Dois níveis](#61-dois-níveis)
  - [6.2 Quem move o corpo: a ordem de prioridade (`Game/Movement.swift:55–95`)](#62-quem-move-o-corpo-a-ordem-de-prioridade-gamemovementswift5595)
  - [6.3 Estados e passagens](#63-estados-e-passagens)
- [7. Cada estado em detalhe](#7-cada-estado-em-detalhe)
  - [7.1 Chão, paredes e gente](#71-chão-paredes-e-gente)
  - [7.2 Pulo](#72-pulo)
  - [7.3 Saltar uma mureta (`StoneVault.swift:74–118`)](#73-saltar-uma-mureta-stonevaultswift74118)
  - [7.4 Escalar uma borda](#74-escalar-uma-borda)
  - [7.5 Queda, pouso e tropeço](#75-queda-pouso-e-tropeço)
  - [7.6 Água](#76-água)
  - [7.7 Telhados](#77-telhados)
  - [7.8 Sentar num banco, numa esteira, no chão](#78-sentar-num-banco-numa-esteira-no-chão)
  - [7.9 Dormir (`Home/BedRest.swift`, `Home/BedPlay.swift`)](#79-dormir-homebedrestswift-homebedplayswift)
  - [7.10 Jumento (`Fauna/Riding.swift`, `Fauna/RidingTrip.swift`)](#710-jumento-faunaridingswift-faunaridingtripswift)
  - [7.11 Barco](#711-barco)
  - [7.12 Gestos livres (`Game/FreeGestures.swift`)](#712-gestos-livres-gamefreegesturesswift)
  - [7.13 Carregar, empurrar, arremessar](#713-carregar-empurrar-arremessar)
  - [7.14 Andar sozinho até um destino (`Galilee/RoadCruise.swift`, `Game/Wayfaring.swift`)](#714-andar-sozinho-até-um-destino-galileeroadcruiseswift-gamewayfaringswift)
  - [7.15 Lugar guardado e o "voltar" do menu](#715-lugar-guardado-e-o-voltar-do-menu)
  - [7.16 Dentro de uma ação de missão](#716-dentro-de-uma-ação-de-missão)
- [8. O que ele pega, lança, abre e opera](#8-o-que-ele-pega-lança-abre-e-opera)
  - [8.1 Quem recebe o botão de ação (`Interactions.swift`)](#81-quem-recebe-o-botão-de-ação-interactionsswift)
  - [8.2 Objetos soltos (`Objects/ObjectKind.swift:24–40`)](#82-objetos-soltos-objectsobjectkindswift2440)
  - [8.3 Portas](#83-portas)
  - [8.4 Outras coisas que ele opera](#84-outras-coisas-que-ele-opera)
- [9. A câmera](#9-a-câmera)
  - [9.1 Olhar](#91-olhar)
  - [9.2 O braço](#92-o-braço)
  - [9.3 Colisão](#93-colisão)
  - [9.4 Câmeras especiais](#94-câmeras-especiais)
  - [9.5 Primeira imagem](#95-primeira-imagem)
- [10. O filme de abertura e a descida do céu](#10-o-filme-de-abertura-e-a-descida-do-céu)
  - [10.1 O filme](#101-o-filme)
  - [10.2 A descida (`Game/SkyArrival.swift`)](#102-a-descida-gameskyarrivalswift)
- [11. A fase do Templo](#11-a-fase-do-templo)
- [12. O que o projeto Unreal já tem e o que falta](#12-o-que-o-projeto-unreal-já-tem-e-o-que-falta)
- [13. Montagem proposta no Unreal](#13-montagem-proposta-no-unreal)
  - [13.1 Dois caminhos para o movimento](#131-dois-caminhos-para-o-movimento)
  - [13.2 Peças](#132-peças)
  - [13.3 Animação](#133-animação)
- [14. Provas de aceitação](#14-provas-de-aceitação)
- [15. Lacunas](#15-lacunas)

</details>

---

## 1. Regras fixas que valem aqui

| Regra do projeto | O que ela obriga nesta parte |
|---|---|
| Jesus está sempre ereto, em postura de comando, com rosto original. | O corpo usa `bearing: .command` e `manner: .upright` ([`Game/Stance.swift:9`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/Stance.swift#L9)). Nenhum clipe de espera, de carga ou de caminhada pode curvar o tronco dele. A pose de descanso variada (`RestingPose`) não existe para ele: ela é nula quando a postura é de comando (`Hero/HeroBody.swift`, comentário de `resting`). Conferir sempre de perfil. |
| Deus nunca é personagem. | Nenhuma câmera, voz ou controle dá corpo a Deus. |
| Só adultos. | Vale para quem ele chama, abençoa e ensina. |
| Citação é literal e leva o rótulo "Bíblia Livre · referência". Fala autoral leva "Narrativa do jogo". | Vale para as legendas do filme de abertura ([seção 10](#10-o-filme-de-abertura-e-a-descida-do-céu)), para a oração e o ensino ([seção 7.12](#712-gestos-livres-gamefreegesturesswift)). |
| A Bíblia orienta e nunca tranca o mundo. | Nenhum estado, botão ou gesto depende de ter lido um texto. |
| Nenhuma barreira invisível. | O que segura o corpo tem de estar visível. O mundo de hoje não tem borda para o corpo ([seção 7.1](#71-chão-paredes-e-gente)); o do Unreal também não pode ter uma que não se veja. |
| Nenhum teleporte para resgatar o jogador. | Nenhum estado move o herói de volta sozinho. Há um caso a confrontar: o botão "voltar" do menu ([seção 7.15](#715-lugar-guardado-e-o-voltar-do-menu)). |
| Nenhum humano feito de formas simples como substituto. | Se a malha do herói não carregar, abre-se o fluxo de erro. A cápsula de colisão nunca é desenhada. |

---

## 2. Eixos, unidades e ângulos: do jogo para o Unreal

O jogo mede em metros: x para leste, z para o sul, y para cima. O rumo (`heading`) é em radianos, 0 é o norte (menos z) e cresce no sentido horário. O vetor para a frente de um rumo `h` é `(x, z) = (sen h, −cos h)` e o rumo de um vetor é `atan2(dx, −dz)` ([`Missions.swift:148`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Missions.swift#L148)).

### 2.1 Conversão usada pelas ferramentas

| Grandeza do jogo | No Unreal | Onde está |
|---|---|---|
| Lugar `(x, y, z)` em metros | `X = x·100`, `Y = z·100`, `Z = y·100` em centímetros | `lugar`, `unreal/ferramentas/mapa.py:23` e `filme.py:29` |
| Rotação de cópias, quaternion `(qx, qy, qz, qw)` | `Quat(−qx, −qz, −qy, qw)` | `mapa.py:134` |
| Escala `(sx, sy, sz)` | `(sx, sz, sy)` | `mapa.py:135` |
| Rumo de uma **malha** cuja frente é −Y ("frente 0" da ponte) | `Yaw = rumo em graus` | `filme.py:236` e o comentário no alto de `tools/unreal/tabelas.mjs` |
| Rumo de uma **seta** ao longo de +X (câmera, `ControlRotation`, frente de um `Pawn`) | `Yaw = rumo em graus − 90` | o mesmo comentário; `jogar.py` faz assim com o `PlayerStart` e gira a malha +90° dentro do personagem |
| Malhas em GLB | entram pelo Interchange, que já entrega esses eixos em centímetros; `importar.py` não gira nem escala nada à mão | `importar.py`, `importar-movimento.py` (`confere` compara os ossos com `x·100, z·100, y·100`) |

`importar.py` não tem uma função própria de rumo. A regra do rumo está em `filme.py`, em `jogar.py` e em `tabelas.mjs`, e as três concordam.

Conferência da conta: a malha do herói olha para −Y com `Yaw 0`, que é o norte. Com `Yaw 90` ela olha para +X, que é o leste. No jogo, rumo 90° também é o leste. A malha original olha para o sul e o código já a vira meia-volta (`rig.visual.turn = Rotation3(yaw: .pi)`, `Hero/HeroBody.swift`, no início da classe); a ponte exporta depois dessa volta, por isso `frente` vale 0 (`movimento.json`).

### 2.2 Câmera

| Grandeza do jogo | No Unreal |
|---|---|
| `yaw` (rumo para onde a câmera olha) | `ControlRotation.Yaw = yaw° − 90` |
| `pitch` positivo = olho acima dele, olhando para baixo | `ControlRotation.Pitch = −pitch°` |
| Lente vertical `fov` em graus | O `FOV` do Unreal é horizontal: `hfov = 2·atan(tan(fov/2)·largura/altura)` |

| Tela | Lente vertical | Proporção | Lente horizontal calculada |
|---|---|---|---|
| Deitada, celular | 52° | 2,17 | 93,2° |
| Deitada, 16:9 | 52° | 1,778 | 81,9° |
| Em pé, celular | 62° | 0,46 | 30,9° |

Se a lente horizontal ficar fixa, a imagem muda de tamanho com a janela. Sugestão: recalcular `hfov` sempre que a proporção mudar, ou usar a restrição de proporção que mantém o campo vertical.

### 2.3 Outras unidades

Velocidade em m/s vira cm/s com ×100. Aceleração em m/s² vira cm/s² com ×100. Radianos viram graus com ×57,2958. Uma taxa `r` "por segundo" num filtro quer dizer `valor += (alvo − valor)·(1 − e^(−r·dt))`; ela não muda de unidade. `ease(t) = t²(3 − 2t)` com `t` entre 0 e 1 ([`Math.swift:21`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Math.swift#L21)). `smoothstep(x, a, b)` recebe o valor primeiro e os limites depois ([`PersonMesh.swift:296`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/PersonMesh.swift#L296)).

---

## 3. O quadro: a ordem do que acontece

`GameSimulation.update(dt, input, now)` faz um quadro inteiro ([`GameSimulation.swift:583–636`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/GameSimulation.swift#L583-L636)). A ordem importa: o botão mostrado na tela foi decidido no quadro anterior e a ação é testada de novo com a posição deste quadro.

| Nº | Passo | O que faz |
|---|---|---|
| 1 | Guarda | Sai se `dt` não for positivo e finito. |
| 2 | Entrada vazia | Enquanto a câmera desce do céu ou o jogo espera a pessoa, a entrada vira vazia (linha 586). |
| 3 | `arrival.update` | Avança a descida do céu. Depois soma o tempo e limpa a lista de feitos do quadro. |
| 4 | `look` | Gira a câmera com o dedo ([seção 9.1](#91-olhar)). |
| 5 | `prepare` | Decide se o pulo vale e interrompe o que o jogador interrompeu mexendo no analógico ([`Game/Movement.swift:23–37`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/Movement.swift#L23-L37)). |
| 6 | `travel` | Monta o mundo que o corpo sente: chão, teto, paredes, pessoas, animais, água, bordas que se podem segurar (185–242). |
| 7 | `seekPath` | Procura o caminho até o destino, no máximo 3 ms por quadro ([`Game/Wayfaring.swift:91`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/Wayfaring.swift#L91)). |
| 8 | `float` | Move os barcos. |
| 9 | `move` | Move o herói. É a parte com prioridades da [seção 6.2](#62-quem-move-o-corpo-a-ordem-de-prioridade-gamemovementswift5595). |
| 10 | `steer` | Remos, leme, vela e vara do barco emprestado. |
| 11 | Tropeço | Se tropeçou neste quadro, registra o feito `stride:catch`. |
| 12 | Vida da vila | Pátios, casa, tarefas, mercado, hora do dia, tempo. |
| 13 | Vento e chuva | O vento chega à vela. A pressa da rua é `smoothstep(chuva, 0,1, 0,6)`. |
| 14 | `gestures.update` | Avança o gesto livre. |
| 15 | `live` | Pessoas, animais e objetos soltos. |
| 16 | `fishing.update` | Rede de pesca. |
| 17 | `animate` | Calcula a pose do herói, depois põe na mão dele o que ele carrega. |
| 18 | `accompany` | Discípulos. |
| 19 | `perform` | Cenas das missões. |
| 20 | `step` | Passos: som, poeira, pegada. |
| 21 | `stir`, `neighbours.float` | O que ele agita ao passar; o barco do pescador. |
| 22 | `use` | Se houve toque na ação, executa o alvo **de agora** (linha 620). |
| 23 | `missions.step` | Avança a missão. A altura do chão é infinita quando não é praia. Ao concluir, grava. |
| 24 | `story.step`, `carry`, `leadOn`, `keepUp` | História da rua, entrega, guia, lugar guardado. |
| 25 | `target` | Decide o botão de ação que a tela vai mostrar (634). |

O aplicativo limita `dt` a 0,1 s ([`App/Screen.swift:420`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Screen.swift#L420)). Ele não chama a simulação com o menu aberto, com o aplicativo fora da tela ou atrás do filme até perto do fim ([`App/GameModel.swift:515–563`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/GameModel.swift#L515-L563)). Toques únicos (pulo, ação) são apagados depois de um quadro (531–535). O jogo grava a cada 10 s (538).

**No Unreal.** Sugestão: um único `Tick`, o de quem conduz a simulação, antes da física e da animação, na mesma ordem, em vez de cada ator com o seu `Tick`. A física do corpo é dividida em passos de 1/120 s ([seção 5.2](#52-o-passo-da-física-traversalswift295364)) e o resultado não pode depender da taxa de quadros.

---

## 4. Entradas

### 4.1 `GameInput` ([`GameSimulation.swift:85–98`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/GameSimulation.swift#L85-L98))

| Campo | Significado |
|---|---|
| `moveX`, `moveY` | Analógico: direita e frente, comprimento de no máximo 1. |
| `run` | Correr. |
| `lookX`, `lookY` | Pontos arrastados desde o quadro anterior. |
| `jump` | Um toque no botão de pulo. |
| `action` | Um toque no botão de ação. |
| `actionHeld` | A ação continua apertada (serve para arremessar). |
| `gesture` | Gesto livre escolhido no leque. |

O movimento é relativo à câmera desenhada, isto é, ao `yaw` mais o desvio lateral da câmera: `x = sen·moveY + cos·moveX`, `z = −cos·moveY + sen·moveX` ([`Game/Movement.swift:45–47`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/Movement.swift#L45-L47)). Um empurrão menor que 0,08 conta como nenhum ([`Traversal.swift:306`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Traversal.swift#L306)).

### 4.2 Toque (o que existe no aplicativo)

| Controle | Valor | Fonte |
|---|---|---|
| Zona do analógico | x < 45% da largura **e** y > 35% da altura | [`App/GameView.swift:60`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/GameView.swift#L60) |
| Centro de repouso | 88 pt da borda segura esquerda, 96 pt acima da borda segura de baixo | [`App/GameView.swift:52`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/GameView.swift#L52) |
| Raio do analógico | 56 pt | `Joystick.radius`, [`Joystick.swift:20`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Joystick.swift#L20) |
| Captura | Toque a até 89,6 pt do centro usa o centro; mais longe, o analógico nasce sob o dedo | `captureRatio` 1,6, linhas 21–27 |
| Correr | Dedo além de 95% do raio, 53,2 pt | `runRatio`, linhas 23 e 34 |
| Botão do analógico desenhado | 48 pt | [`App/HUDView.swift:288`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/HUDView.swift#L288) |
| Olhar | Qualquer outro dedo; um dedo anda, um dedo olha | [`App/GameView.swift:65–79`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/GameView.swift#L65-L79) |

| Botão | Tamanho e lugar | O que faz | Fonte |
|---|---|---|---|
| Ação | 82 pt, à direita | Só aparece quando existe um alvo. O texto é sempre o da coisa que vai receber o toque. Age **quando o dedo encosta**, porque segurar é arremessar. | [`App/HUDView.swift:164–170`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/HUDView.swift#L164-L170), `HoldButton` 264–276 |
| Trocar ação | 118 × 44 pt, entre os dois | Só aparece com mais de um alvo. Passa para o próximo. | [`App/HUDView.swift:171–178`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/HUDView.swift#L171-L178) |
| Pulo | 82 pt, embaixo à direita, 40 pt acima da margem de 16 pt | O texto muda com o estado ([seção 4.3](#43-o-texto-do-botão-de-pulo-gamemovementswift304314)). Some quando não faz nada. | [`App/HUDView.swift:179–181`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/HUDView.swift#L179-L181), `PanelLayout` em [`Game/ReliefMap.swift:186–240`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/ReliefMap.swift#L186-L240) |
| Gestos | 60 pt, ao lado do pulo | Abre um leque com seis gestos. O leque ocupa o lugar do minimapa com o celular em pé. | [`App/HUDView.swift:134–158`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/HUDView.swift#L134-L158), [`Game/ReliefMap.swift:243–256`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/ReliefMap.swift#L243-L256) |
| 4× / 1× | 52 × 44 pt, no alto | Aparece na caminhada automática longa ([seção 7.14](#714-andar-sozinho-até-um-destino-galileeroadcruiseswift-gamewayfaringswift)). | [`App/HUDView.swift:96–104`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/HUDView.swift#L96-L104) |
| Menu | 44 pt, no alto à direita | Abre o menu; o jogo para. | [`App/HUDView.swift:105–108`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/HUDView.swift#L105-L108) |

Ajustes do menu que mexem nesta parte: sensibilidade da câmera de 40% a 200%, em passos de 5, padrão 100% ([`App/MenuView.swift:328–329`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/MenuView.swift#L328-L329), [`App/GameModel.swift:167`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/GameModel.swift#L167)).

### 4.3 O texto do botão de pulo ([`Game/Movement.swift:304–314`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/Movement.swift#L304-L314))

| Situação | Texto |
|---|---|
| Abertura da missão, mãos ocupadas, escalando, na escada do telhado | sem botão |
| Montado e já sentado no jumento | Frear |
| Sentado no chão pelo gesto | Levantar |
| No barco, analógico apontado para um lado livre | Nadar |
| No barco, sem lado escolhido | Pular (salto pequeno no lugar) |
| Andando, com borda alcançável à frente | Subir |
| Em água funda | Nadar (impulso) |
| Qualquer outra | Pular |

### 4.4 Teclado e controle

**O aplicativo de hoje não lê teclado nem controle.** A busca em `ios/App`, em `ios/GTACore` e nos testes de tela não achou nenhuma leitura; só há um arquivo planejado, `Input.swift`, em [`ios/MAPA-MODULOS.md:69`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/MAPA-MODULOS.md#L69). O README também lista "controle" entre o que está fora. A versão Unreal precisa dos dois, e a única referência que existe é a versão web, abaixo.

**Teclado e mouse da versão web ([`src/input.ts`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/src/input.ts))**

| Entrada | O que faz | Linha |
|---|---|---|
| W A S D ou setas | Anda; a diagonal é normalizada | 163–166 |
| Shift esquerdo ou direito | Corre | 167 |
| Espaço | Pulo | 73–77 |
| E ou Enter | Ação; mantida, segura a ação | 89 e 41 |
| Q | Trocar ação | 88 |
| Arrastar com o botão esquerdo ou direito | Olha; cada ponto vale 0,5 | 94–101 |
| Duplo clique | Prende o ponteiro, e o mouse olha sem botão | 104 |

**Controle da versão web ([`src/gamepad.ts:156–177`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/src/gamepad.ts#L156-L177), [`src/gamepad-input.ts`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/src/gamepad-input.ts))**. Os nomes são pela posição: sul, leste, oeste e norte.

| Entrada | O que faz |
|---|---|
| Analógico esquerdo | Anda |
| Analógico direito | Olha |
| RB ou L3 apertado | Corre |
| Sul | Ação; mantida, segura a ação |
| Leste | Pulo. Nadando, impulso ou subir na borda. Montado, freia. |
| Oeste, ou direcional esquerda/direita | Trocar ação |
| Norte | Bolsa |
| Direcional para cima | Objetivo e texto bíblico |
| Direcional para baixo | Modo foto |
| LB | Roda rápida de oito opções, também com o analógico além de 0,28 |
| L3 com o analógico parado | Ritmo da estrada (4×) |
| View | Mapa local |
| Menu | Pausa |
| Analógico para o lado + leste, no barco | Salta por aquele lado |
| LT, RT e L3 no mergulho | Subir, descer e fixar a profundidade |

O modo foto, a bolsa, a roda rápida e o mergulho livre só existem na versão web. O README do iOS diz que mergulho, diário e modo foto ainda estão fora do aplicativo.

| Medida do controle | Valor | Fonte |
|---|---|---|
| Zona morta do analógico esquerdo | 0,17, circular, com reescala do anel | [`gamepad-input.ts:29–35`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/src/gamepad-input.ts#L29-L35) |
| Zona morta do direito | 0,19, circular | linha 63 |
| Ganho do olhar | `0,35 + 0,65·comprimento` | linha 41 |
| Velocidade máxima do olhar | 690 pontos/s na horizontal e 474 na vertical, somados como pontos de mouse já reduzidos | linha 42 |
| Isso em ângulo | 690 × 0,0042 = 2,90 rad/s (166°/s) e 474 × 0,003 = 1,42 rad/s (81°/s), com sensibilidade 100% | [`src/main.ts:1526–1527`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/src/main.ts#L1526-L1527) |
| Limiar para apertar e para soltar | 0,57 e 0,36 | linha 60 |
| Botão já apertado ao conectar | Ignorado até soltar | linhas 64–68 |
| Limiar de direção | 0,53 | linhas 114–119 |
| Repetição ao segurar | primeira em 365 ms, depois a cada 116 ms | linhas 92–94 |
| Vibração | 68 ms, forte 0,14, fraca 0,32, no máximo uma a cada 125 ms; desligada com movimento reduzido | [`src/gamepad.ts:135–145`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/src/gamepad.ts#L135-L145) |

### 4.5 Ângulo da câmera por ponto arrastado

| Entrada | Horizontal | Vertical | Fonte |
|---|---|---|---|
| Toque, sensibilidade 100% | 1,6 × 0,0042 = 0,00672 rad/pt (0,385°) | 1,6 × 0,003 = 0,0048 rad/pt (0,275°) | [`Game/Framing.swift:12–26`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/Framing.swift#L12-L26) |
| Mouse (web) | 0,5 × 0,0042 = 0,0021 rad/ponto (0,120°) | 0,5 × 0,003 = 0,0015 rad/ponto (0,086°) | [`src/input.ts:101`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/src/input.ts#L101), [`src/main.ts:1526–1527`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/src/main.ts#L1526-L1527) |

Arrastar para a direita vira a câmera para a direita. Arrastar para baixo aumenta o `pitch`, isto é, o olho sobe e olha para baixo.

---

## 5. O corpo do herói e o movimento com peso

### 5.1 Medidas do corpo

![Desenho técnico visto de lado. Jesus em pé, ereto, dentro de um contorno de 1,78 m de altura e 0,30 m de raio. A câmera fica 2,45 m atrás dele, a 2,25 m do chão, inclinada 16 graus para baixo, com campo de visão de 52 graus.](../imagens/pranchas/tec-heroi-camera.png)

*O corpo dele e a câmera, com as medidas do jogo de hoje. A silhueta serve só para dar a escala.*

| Medida | Valor | Constante | Fonte | Unreal |
|---|---|---|---|---|
| Raio | 0,30 m | `bodyRadius` | [`VillagePhysics.swift:5`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/VillagePhysics.swift#L5) | 30 cm |
| Altura | 1,78 m | `bodyHeight` | linha 6 | meia altura da cápsula 89 cm |
| Degrau que sobe andando | 0,26 m | `bodyStep` | linha 7 | `MaxStepHeight` 26 cm |
| Degrau sobre coisa solta | 0,12 m | `looseStep` | linha 9 | 12 cm |
| Fatia de cada teste de colisão | 0,06 m | `bodySlice` | linha 11 | 6 cm |
| Velocidade máxima de queda | 24 m/s | `Motion.fallLimit` | [`Traversal.swift:10`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Traversal.swift#L10) | 2400 cm/s |

A posição do herói é o ponto **entre os pés**, não o centro da cápsula. No Unreal, `Z do ator = y·100 + 89` se a raiz for a cápsula.

### 5.2 O passo da física ([`Traversal.swift:295–364`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Traversal.swift#L295-L364))

A física roda em passos iguais de no máximo 1/120 s; o quadro nunca vale mais que 0,25 s. Dentro de cada passo a ordem é: escalada (se houver), recuperação do pouso, decisão do pulo, passagem sobre a mureta, velocidade, movimento horizontal com deslize, altura, tropeço. O corpo perde a parte da velocidade que entra na parede (linhas 347–349): parado contra uma parede, ele não anda no lugar.

### 5.3 Velocidades e forças com peso (`Game/Weight.swift`)

O movimento livre usa "peso": o chão empurra com uma força limitada. É ligado por `hasWeight` e vale só para o andar comandado pelo analógico; uma caminhada guiada precisa terminar num ponto exato e não usa peso.

![Gráfico da velocidade em metros por segundo. Ele sai do lugar, anda a 1,45, passa a 1,9, corre a 4,6 e para. Embaixo, quanto tempo e quantos metros cada arranque e cada parada levam.](../imagens/pranchas/tec-andar-correr.png)

*Sair, andar, correr e parar. As curvas foram calculadas com as forças do jogo, em chão plano.*

| Grandeza | Valor | Constante | Linha | Unreal |
|---|---|---|---|---|
| Caminhada calma | 1,45 m/s | `calm` | 7 | 145 cm/s |
| Caminhada ligeira, analógico todo | 1,9 m/s | `walk` | 7 | 190 cm/s |
| Corrida | 4,6 m/s | `run` = `Motion.runSpeed` | 7 | 460 cm/s |
| Empurrão para andar | 4,4 m/s² | `start` | 9 | 440 cm/s² |
| Empurrão para correr | 6,2 m/s² | `sprint` | 9 | 620 cm/s² |
| Freio | 5,4 m/s² | `brake` | 9 | 540 cm/s² |
| Força para o lado | 5,6 m/s² | `side` | 9 | 560 cm/s² |
| Giro parado | 4,4 rad/s | `turn` | 11 | 252°/s |
| Giro correndo | 3,2 rad/s | `runningTurn` | 11 | 183°/s |
| Aceleração do giro | 32 rad/s² | `twist` | 11 | 1833°/s² |

**Do analógico para a velocidade** (linhas 16–18):

- Com empurrão abaixo de 0,8: `1,45·sen(90°·empurrão/0,8)`. O polegar descansa perto de quatro quintos e a caminhada calma se mantém sozinha.
- De 0,8 a 0,95: sobe suavemente de 1,45 para 1,9 m/s.
- Correndo: `4,6·empurrão`.

**Como a velocidade muda** (linhas 24–44):

- O empurrão enfraquece com a velocidade: `força·(1 − 0,72·velocidade/máxima)`, com mínimo de 1,1 m/s².
- O que vai ao longo do caminho e o que vai para o lado dividem uma mesma elipse: quem freia forte não vira forte.
- Da imobilidade, o primeiro passo espera o corpo olhar para o lado certo. A prontidão vai de 0,02 a 1 enquanto o cosseno entre o corpo e o alvo vai de 0,1 a 0,8.
- O freio de quem só caminha é mais brando: 68% até 1,9 m/s, 100% a partir de 3,6 m/s.

**O que reduz a velocidade-alvo** ([`Traversal.swift:484–499`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Traversal.swift#L484-L499)):

| Causa | Fator |
|---|---|
| Ladeira | `e^(−3,5·abs(rampa+0,05))/e^(−0,175)`, entre 0,42 e 1,06 ([`Game/Weight.swift:21`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/Weight.swift#L21)). A rampa é medida em 0,9 m e filtrada a 8/s. |
| Água até a cintura | `1 − 0,49·ease(profundidade do corpo na água)` |
| Recuperação de queda | `1 − 0,69·ease(recuperação)` |
| Tropeço | `1 − 0,46·tropeço` |
| Carregando algo | ×0,86 |
| Conduzindo alguém pela mão, sem correr | 1,15 m/s fixos ([`Game/Movement.swift:53`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/Movement.swift#L53)) |

**Para onde o corpo olha.** Parado ou devagar, olha para onde o analógico manda. A partir de 0,6 m/s mistura a direção real, até 70% a 3 m/s. A velocidade de giro pedida é `11·ângulo que falta`, limitada pela tabela.

### 5.4 O corpo desenhado

O corpo desenhado não gira junto com o rumo da simulação: ele o segue com uma mola, porque um tronco sobre dois pés não vira tão depressa quanto um polegar (`Hero/HeroBody.swift`, `turn`).

| Situação | Mola do giro do corpo |
|---|---|
| Andando ou parado | 12 rad/s (`calmTurn`) |
| Correndo | sobe para 26 rad/s entre 2,2 e 3,6 m/s |
| Mãos trabalhando | sobe para 40 rad/s, aos poucos (9/s) |
| Salto de rumo maior que 0,35 rad num quadro | segue de imediato |
| Parado e virando mais de 0,42 rad | toca a gravação de giro no lugar, com um passo de cada pé; ele olha até 0,15 s antes de mover |

O andar é escolhido a cada momento entre gravações de pessoas reais ("motion matching", `Walk/MotionWalk.swift`). A biblioteca roda a 60 Hz, olha 0,2, 0,4 e 0,7 s à frente ([`Walk/MotionLibrary.swift:31`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Walk/MotionLibrary.swift#L31)) e lê [`ios/Dados/movimento.bin`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/Dados/movimento.bin). As gravações de quem anda ereto ([`Hero/RecordedGait.swift:474–479`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Hero/RecordedGait.swift#L474-L479)):

| Gravação | Velocidade em que serve | Papel |
|---|---|---|
| `firme` | 0–0,92 m/s | andar lento, a referência da postura ereta |
| `passeio` | 0,92–1,56 | andar calmo |
| `ligeiro` | 1,56–2,12 | andar rápido |
| `trote` | 2,12–3,9 | corrida leve |
| `corrida` | 3,9–9 | corrida |
| `partida` | 0–4,3 | arranque para a corrida |
| `parada` | 0–6 | freada da corrida |
| `saida` | 0–2 | primeiro passo de quem anda |
| `chegada` | 0–2,2 | último passo de quem anda |
| `esquina` | 0,6–2,4 | curva andando |
| `giro` | 0–0,1 | volta no lugar |

As velocidades são para uma perna do comprimento da pessoa gravada e são ajustadas à perna do herói. A cadência medida é de 146 passos por minuto a 2,6 m/s e 185 a 5 m/s na corrida ([`Walk/MotionWalk.swift:97`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Walk/MotionWalk.swift#L97)).

**A ordem das camadas da pose** (`HeroBody.update` e `walk`): pés e pernas da gravação, postura de comando, colocação dos pés no chão, mãos com objeto, tarefa doméstica, movimento geral (pulo, água, banco, escada), cortesia com quem passa, pedra quicada, sela, poço, carinho no animal, sentar no chão, cuidado ou gesto, virar mesa, cama, roupa, rosto. A roupa vem depois do corpo e o olhar vem por último.

**Postura de comando** ([`Hero/HeroPosture.swift:5–10`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Hero/HeroPosture.swift#L5-L10) e 59–68): costas longas, peito aberto, olhar no horizonte e perna reta sob o corpo. A correção é aplicada nos ossos do peito, ombros, pescoço e cabeça, com limites de 4,8° para cada ombro e 7,5° para a cabeça, e giro de 1,8° do peito e 3,5° do pescoço. O convite é uma mão aberta à frente, "nem saudação, nem dedo que aponta".

**Peso do corpo** ([`Hero/Balance.swift:23-95`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Hero/Balance.swift#L23-L95)). O corpo inteiro se inclina um pouco a partir dos pés quando acelera, freia ou faz curva, como um pêndulo preso nos tornozelos. Em Jesus o limite é quase nulo: 0,012 rad (0,7°) andando e 0,022 rad (1,3°) correndo; para trás, 0,3 disso; para o lado, 0,4 disso. Parado, o quadril passa 0,017 m para uma perna e troca a cada 6,5 a 12 s. A respiração vai de 0,23 a 0,62 por segundo com o esforço. O olhar vira antes do corpo, até 0,5 rad. Na água, no ar, sentado, na escada e no barco, nada disso vale.

**Rosto** (`Hero/Face.swift`). Usa nove ossos: `face_jaw`, `face_lid_L/R`, `face_eye_L/R`, `face_brow_L/R` e `face_mouth_L/R`. Existem no herói e nos quatro discípulos; os 18 moradores não têm ossos de rosto (`ponte-json/movimento.json`, da pasta de trabalho, `esqueletos`). Os animais também não.

| O quê | Valor | Linha |
|---|---|---|
| Piscar | a cada 2,4 a 5,6 s; às vezes duas vezes seguidas, com 0,28 s entre elas | 41–44 |
| Pálpebra | fecha em 0,07 s, abre até 0,24 s, 33° | 46, 65 |
| Olhos | até 24° para o lado e 14° para cima ou para baixo; o resto é da cabeça | 76–94 |
| Mandíbula | até 7° na fala mais forte | 64 |
| Boca sem voz gravada | quatro sílabas por segundo, em frases com pausa (`murmur`) | 35–38 |

Na Galileia a boca do herói só se move quando ele diz Marcos 1:17 e chama os discípulos ([`Game/Stance.swift:48–53`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/Stance.swift#L48-L53)); no Templo, sempre que ele fala ([`Temple/TempleSimulation.swift:286`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TempleSimulation.swift#L286)). No gesto de ensinar e nas outras missões a boca não se move hoje. Os olhos fecham no sono. **No Unreal (sugestão):** três animações aditivas (piscar, olhar, falar) sobre os nove ossos, depois da pose do corpo; nada de rosto pronto de biblioteca, porque o rosto aprovado é este.

---

## 6. A máquina de estados

### 6.1 Dois níveis

O jogo tem uma máquina pequena da física, `Traversal`, com seis modos ([`Traversal.swift:91`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Traversal.swift#L91)): chão, vadear, nadar, pular, cair e escalar. Em volta dela, vários sistemas tomam o corpo por algum tempo (montaria, barco, telhado, banco, cama, poço, cuidado, gesto). Só um manda por quadro.

### 6.2 Quem move o corpo: a ordem de prioridade ([`Game/Movement.swift:55–95`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/Movement.swift#L55-L95))

| Prioridade | Quem comanda | Quando |
|---|---|---|
| 1 | Jumento | viagem montada ativa, da aproximação à saída |
| 2 | Barco | a bordo; o barco leva o herói |
| 3 | Telhado | escada, travessia de terraços |
| 4 | Gesto que prende os pés | gesto que está no meio, ou sentado no chão |
| 5 | Poço | está na corda |
| 6 | Encontro com o jumento | mão no pescoço do animal |
| 7 | Cuidado com alguém | vai até a pessoa; barrado por 0,3 s, pede licença a quem está na frente |
| 8 | Caminhada automática | destino marcado e acionado |
| 9 | Cama | da aproximação ao levantar |
| 10 | Visita guiada | um vizinho o leva até o poço |
| 11 | **Livre** | todo o resto: analógico, contornar quina, banco, empurrar |

Regra comum a quase todos: **mexer o analógico interrompe e devolve o controle ao jogador**. É isso que impede uma sequência de virar prisão. A interrupção passa por uma saída animada, nunca por um corte.

### 6.3 Estados e passagens

| Estado | Entra quando | Velocidade | Sai para |
|---|---|---|---|
| **Parado** | sem empurrão e velocidade perto de zero | 0 | virar, andar, correr, pular, qualquer ação |
| **Virar no lugar** | parado e o alvo está a mais de 0,42 rad | até 4,4 rad/s | andar (quando o corpo olha para o caminho), parado |
| **Andar** | empurrão ≥ 0,08 sem correr | 0–1,9 m/s | correr, parar, pular, vadear |
| **Correr** | botão de correr e empurrão | até 4,6 m/s | andar, parar, pular, saltar mureta, tropeçar |
| **Parar** | solta o analógico | freio de 3,7 a 5,4 m/s² | parado |
| **Tropeçar** | corre a mais de 3,04 m/s e pisa um ressalto de 0,067 a 0,26 m, ou leva o choque de um objeto pesado | perde até 26,5% da velocidade | continua correndo; dura 0,29 s |
| **Pular** | toque no pulo, no chão ou até 0,104 s depois de sair dele | sobe 0,50 m parado, 0,58 m correndo | pousar, cair |
| **Saltar mureta** | pulo correndo de frente para uma mureta de 0,51 a 0,825 m | 3,4–4,22 m/s | pousar do outro lado; se o lugar fechar, cai onde está |
| **Escalar borda** | "Subir" diante de barco, cais, muro de pedra | 1,02 s | parado em cima, ou no leme se era barco |
| **Cair** | o chão some mais que 0,158 m sob os pés | gravidade 9,81 m/s² | pousar, água |
| **Pousar** | toca o chão | perde até 61% da velocidade | parado, andar; a recuperação dura até 0,516 s |
| **Vadear** | corpo abaixo da água, até 0,96 m de fundo | até 49% mais lento | nadar, chão |
| **Nadar** | fundo ≥ 0,96 m; deixa de nadar com < 0,83 m | 1,62 ou 2,48 m/s | vadear, escalar borda |
| **Escada do telhado** | "Subir ao terraço" ou "Descer a escada" | um degrau a cada 0,46 s | terraço, rua |
| **No telhado** | chegou ao terraço | anda e corre normalmente | escada, travessia, pular para a rua |
| **Travessia entre terraços** | "Cruzar o vão" num dos dois pares | 4,6 m/s | outro terraço, ou queda controlada |
| **Sentar em banco ou esteira** | "Descansar" ou lugar de cena | anda a até 1,55 m/s até o lugar | levantar |
| **Sentar no chão** | gesto Sentar-se | desce em 1,5 s | "Levantar" ou analógico, 1,2 s |
| **Deitar** | "Deitar-se" na cama da casa | ver 7.9 | acordar e levantar |
| **Montar** | "Montar jumento" | montar leva 2,16 s | montado |
| **Montado** | sentado no jumento | até 4,0 m/s, ré 0,85 | "Descer do jumento" |
| **A bordo, no convés** | "Andar no convés" ou carona | 1,03 m/s andando, 1,58 correndo | leme, saltar na água |
| **Ao leme** | embarcou no barco emprestado | o barco: remo, vela | convés, atracar, saltar |
| **Carregar** | "Pegar …" | ×0,86 | pousar, arremessar; na água, solta |
| **Empurrar** | anda contra algo solto ou alguém | [seção 7.13](#713-carregar-empurrar-arremessar) | livre |
| **Na corda do poço** | "Tirar água" | parado, 6,4 s | livre, a qualquer momento |
| **Dentro de uma ação de missão** | "Chamar", cuidar, levantar, conduzir pela mão ([seção 7.16](#716-dentro-de-uma-ação-de-missão)) | anda sozinho até a pessoa, 0,35 a 1,35 m/s | livre no fim, ou se o jogador se move |
| **Virar mesa (Templo)** | ação diante da mesa | 0,62 s de preparo + 1 s | livre |

---

## 7. Cada estado em detalhe

### 7.1 Chão, paredes e gente

O chão é o mais alto entre o terreno e os apoios da vila, o cais e o convés de um barco ([`Game/Movement.swift:188–190`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/Movement.swift#L188-L190)). O corpo desliza em paredes.

**Contornar uma quina** (`Game/Rounding.swift`): se o jogador empurra reto contra algo por 0,4 s, o corpo tenta sozinho 40°, 65° e 90° para os dois lados, olhando até 1,95 m, por no máximo 2,2 s. Depois descansa 0,8 s, e só tenta duas vezes no mesmo lugar (1,5 m).

**A borda do mundo.** No jogo de hoje o corpo não encontra borda. O aplicativo carrega a terra em volta (`mundo.bin`, [`App/SceneAssets.swift:204`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/SceneAssets.swift#L204); [`Galilee/Galilee.swift:65`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/Galilee.swift#L65)), e com ela `Terrain.inside` só recusa um ponto a mais de 1.000.000 m (`farthest`, [`Terrain.swift:119–130`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Terrain.swift#L119-L130)). Depois do último arquivo de alturas a terra segue como espelho de si mesma ([P02 §1](02-mundo.md#1-regras-fixas-que-valem-nesta-parte)). O limite de 60 m antes do fim do mapa (`margin`, [`GameSimulation.swift:297`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/GameSimulation.swift#L297), usado em [`Game/Movement.swift:194`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/Movement.swift#L194)) só vale para um mapa sem essa terra, como o dos testes ou o de um pacote sem `mundo.bin`. No Unreal, o mapa que acaba precisa de um limite que se vê, ou o mundo tem de continuar.

### 7.2 Pulo

| Grandeza | Valor | Fonte |
|---|---|---|
| Impulso com peso | `3,13 + 0,25·smoothstep(velocidade, 1,5, 4,5)` m/s, 3,13 a 3,38 | [`Traversal.swift:43`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Traversal.swift#L43) |
| Gravidade com peso | 9,81 m/s² | linha 42 |
| Altura do salto | 0,50 m parado, 0,58 m correndo (calculada) | — |
| Impulso e gravidade sem peso (versão web) | 4,82 m/s e 12,9 m/s², salto de 0,90 m | linhas 8–9 |
| Tolerância depois de sair do chão | 0,104 s | `grace`, 11 |
| Memória do toque antes de pousar | 0,145 s | `buffer`, 12 |
| Teto livre mínimo | 0,065 m acima da cabeça | 445 |
| Carregando | impulso ×0,77 | 446 |
| Em água rasa | `×(1 − 0,46·ease(profundidade/0,96))` | 447 |
| Bloqueio depois de queda forte | enquanto a recuperação for ≥ 0,52 | 335 |
| Controle no ar | 6,3 m/s² com o analógico, 1,9 sem | 470 |

No ar o giro do corpo usa a taxa de 15,5/s. Um salto que bate a cabeça para ali e cai.

### 7.3 Saltar uma mureta ([`StoneVault.swift:74–118`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StoneVault.swift#L74-L118))

Todas as condições valem ao mesmo tempo:

| Condição | Valor |
|---|---|
| Está correndo, sem carga, em pé e fora da água | — |
| Altura do pé | ≥ 0,15 m |
| Velocidade | de 3,4 a 5,25 m/s |
| Analógico | ≥ 0,78 |
| Direção | até 15° da perpendicular ao muro |
| Altura do muro | 0,51 a 0,825 m |
| Meia espessura | ≤ 0,26 m |
| Distância até o muro | 0,755 a 1,24 m |
| Desnível do pouso | 0,455 a 0,87 m |
| Um pulo comum não passaria | se o pulo livre passa por cima com 0,24 m de sobra, ele só pula |
| Ponto da mão | a 0,61 m ou mais das pontas do muro |
| Chão da partida | plano, variação ≤ 0,024 m |
| Chão da travessia e do pouso | variação ≤ 0,125 m, sem ninguém no caminho |

A travessia vai a `max(3,4; min(4,22; 0,84·velocidade))` m/s. O arco do corpo sobre a pedra usa 12,9 m/s² e 4,82 m/s (`Motion.gravity`, `Motion.launch`) também quando ele anda com peso (`pose` e `floor`). A mão fica a 0,345 m para o lado. O caminho é verificado a cada quadro; se fechar, ele cai de onde está e nunca atravessa. A altura da câmera segue `followY`, que não treme com o corpo ([`Traversal.swift:155`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Traversal.swift#L155)).

### 7.4 Escalar uma borda

A borda é testada antes do pulo e de novo no quadro do toque, porque o barco pode ter se movido. São bordas: o costado de um barco (pé abaixo de 0,04 m ou no lago, a até 1,64 m), o cais (pé abaixo de 0,2 m), o cais de outro porto (1,64 m) e muros de pedra ([`Game/Movement.swift:216–240`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/Movement.swift#L216-L240)).

| Fase | Quando (fração de 1,02 s) |
|---|---|
| Braços alcançam a borda, corpo a 0,418 m dela | primeiros 25% |
| Corpo sobe até 0,78 m abaixo do chão de cima | de 6% a 52% |
| Corpo passa por cima | de 41% a 87,5% |
| Avança para o ponto de pé | de 36% a 100% |
| No barco, vira para o leme | de 69% a 100% |

Se o que ele toca não é a parte baixa do costado, ele nada ou anda ao longo do casco, a até 1,62 m/s, até achá-la (`goAlong`, 392–415).

### 7.5 Queda, pouso e tropeço

| Grandeza | Valor | Fonte |
|---|---|---|
| Começa a cair | chão mais de 0,158 m abaixo | `Motion.snap` |
| Força do pouso | `(velocidade de queda − 1,2)/6,6`, de 0 a 1 | [`Traversal.swift:565`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Traversal.swift#L565) |
| Peso do pouso | `ease((queda − 5,02)/3,9)`, menos em água | 571 |
| Perda de velocidade | até 61% × peso | 574 |
| Recuperação | até 0,516 s | 332 |

5,02 m/s equivale a uma queda de 1,28 m e 8,92 m/s a uma de 4,06 m (calculado com 9,81 m/s²). **Dano e morte por queda: não encontrados.** Uma queda alta só dá um pouso pesado.

O tropeço dura 0,29 s, com o máximo aos 0,064 s. Força `(0,56 + 0,44·(v − 3,04)/2,16)`, ×0,88 quando é degrau. Só pode repetir depois de 0,74 s. Não tira o controle nem consome um pulo. Ele não tropeça na beira de um desnível: olha 1,08 m à frente antes.

### 7.6 Água

| Grandeza | Valor | Constante |
|---|---|---|
| Linha d'água no corpo | 1,24 m | `waterline` |
| Começa a nadar | fundo ≥ 0,96 m | `swimStart` |
| Deixa de nadar | fundo < 0,83 m | `swimEnd` |
| Nado | 1,62 m/s, ×(1 ± 0,095) com a braçada | `swimSpeed` |
| Nado rápido (correr) | 2,48 m/s | `swimFast` |
| Aceleração | 5,5 com analógico, 4,4 sem, 10 no impulso | [`Traversal.swift:469`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Traversal.swift#L469) |
| Impulso (botão "Nadar") | +1,78 m/s durante 0,59 s, um a cada 1,02 s | `boostTime`, 382 |
| Giro | 7,2/s | 480 |

As constantes estão em [`Traversal.swift:7–25`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Traversal.swift#L7-L25). Ao saltar do barco: 4,25 m/s para o lado e 3,96 m/s para cima, sem comando por 0,47 s (`jumpOverboard`, 256–265). Mergulho livre existe só na versão web.

### 7.7 Telhados

Há **15 escadas** fixas, cada uma num lado de uma casa ([`Roofs/RoofLadder.swift:37–39`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Roofs/RoofLadder.swift#L37-L39)).

| Grandeza | Valor | Fonte |
|---|---|---|
| Distância para subir | ≤ 1,08 m, desvio lateral ≤ 0,88 m | [`Roofs/RoofAscent.swift:95–97`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Roofs/RoofAscent.swift#L95-L97) |
| Aproximação | 1,47 m/s, giro 4,33 rad/s | linha 29 |
| Degraus | 11 a 15, a cada 0,285–0,31 m | [`Roofs/RoofLadder.swift:71–72`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Roofs/RoofLadder.swift#L71-L72) |
| Tempo | 0,69 s para alcançar + 0,46 s por degrau + 1,95 s na borda + 0,34 s em pé: 8,0 a 9,9 s | [`Roofs/RoofPose.swift:27`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Roofs/RoofPose.swift#L27), [`:36`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Roofs/RoofPose.swift#L36) |
| Mureta do telhado | 0,238 m | [`Roofs/RoofLadder.swift:22`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Roofs/RoofLadder.swift#L22) |
| Desce | a mesma pose ao contrário | — |

A subida pode ser invertida no meio, com uma freada de 0,1 s. Se houver alguém no destino, ele espera com os dois pés apoiados.

**Travessia** (`Roofs/RoofRun.swift`): só em dois pares de casas, 337↔338 (18,583 m de uma ponta de escada à outra, desnível 0,189 m) e 396↔397 (18,854 m, 0,346 m). Começa parado a até 0,42 m da ponta da escada, corre a 4,6 m/s, sobe na mureta de 0,238 m, corre 0,30 m sobre a pedra (`onStone`, linha 53), salta e pousa 4,1 a 6,7 m adiante. Bloqueado, recua a 1,4 m/s por no máximo 2 s. O analógico ou o pulo cancelam a qualquer momento.

Botões: "Subir ao terraço", "Descer a escada", "Cruzar o vão", "Parar corrida", "Assumir controle", "Interromper", "Voltar ao chão", "Voltar ao alto" ([`Roofs/RoofVisit.swift:95–117`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Roofs/RoofVisit.swift#L95-L117)).

### 7.8 Sentar num banco, numa esteira, no chão

**Banco** (`Shore/BenchRest.swift`): fases caminhar, virar, baixar, sentado, levantar.

| Grandeza | Valor |
|---|---|
| Altura do assento | 0,43 a 0,646 m |
| Caminhada até lá | ≤ 1,55 m/s, ≤ 2,72 s, ≤ 2,85 m |
| Virar | 0,18 s + 0,43 s por meia-volta |
| Baixar | 0,75 s |
| Levantar | 0,48 s; 0,195 s se o analógico mandar |
| Quadril atrás dos pés | 0,457 m |

O pulo de quem está sentado só levanta. O botão de ação mostra "Parar" no caminho e "Levantar" sentado.

**Chão**, pelo gesto Sentar-se ([`Game/FreeGestures.swift:186–197`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/FreeGestures.swift#L186-L197)): ele procura um lugar em oito pontos a 0,42 m; o chão tem de variar no máximo 0,085 m, estar seco, livre num raio de 0,08 m e sem ninguém a menos de 0,72 m. Desce em 1,5 s e sobe em 1,2 s. Sentado no chão, ele só fala com quem está perto.

### 7.9 Dormir (`Home/BedRest.swift`, `Home/BedPlay.swift`)

Vale na cama da casa dele. "Deitar-se" aparece a partir das 17,2 h ou antes do amanhecer; fora disso, "Sentar-se e descansar" ([`Home/BedPlay.swift:8`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/BedPlay.swift#L8)).

| Fase | Tempo |
|---|---|
| Caminhar até a cama | ≤ 1,35 m/s, ≤ 7 s |
| Virar | 0,22 s + 0,62 s por meia-volta |
| Baixar | 0,95 s |
| Respirar antes de reclinar | 0,35 s |
| Reclinar | 2,7 s |
| Cobrir-se | 1,7 s |
| Adormecer | 2,0 s |
| Noite | 7,6 s, com a imagem sobre os telhados |
| Acordar | 1,9 s |
| Descobrir, sentar | 1,2 s e 2,3 s |
| Levantar | 0,7 s |

A tela escurece em volta do sono e do amanhecer.

### 7.10 Jumento (`Fauna/Riding.swift`, `Fauna/RidingTrip.swift`)

| Grandeza | Valor |
|---|---|
| Alcance para montar | 1,8 m, desnível ≤ 0,35 m, animal de escala 0,8 a 1,2 |
| Montar e descer | 2,16 s cada |
| Passo sem correr | 45% da máxima: 1,8 m/s |
| Trote com correr | 4,0 m/s |
| Ré | 0,85 m/s; só com o analógico para trás |
| Aceleração e freio | 3,2 e 4,8 m/s² |
| Giro | 2,7 rad/s devagar, 1,3 rad/s rápido; aceleração 9,0 rad/s² |
| Ladeira | fator de 0,46 a 1 |
| Raio e altura do cavaleiro | 0,30 e 1,76 m |

O jumento não escorrega de lado, e o jogo sempre mantém uma saída livre para descer. O pulo vira "Frear". A tela mostra "JUMENTO · PARADO", "PASSO", "TROTE" ou "RÉ". Botões: "Montar jumento", "Cancelar", "Continuar montado", "Descer do jumento", "Parar e descer".

### 7.11 Barco

**Remos e vela** (`Boats/SkiffPilot.swift`, `Boats/Hull.swift`):

| Grandeza | Valor |
|---|---|
| Barcos | 19 plantas; casco de 8,3 m, boca 2,3 m, calado 0,365 m |
| Força do remo | 2,3; correndo 3,55; ré 1,46; freio 1,65 |
| Velocidade de cruzeiro (calculada pela resistência) | ≈ 2,9 m/s remando, ≈ 3,7 m/s forte, ≈ 2,2 m/s de ré |
| Leme | filtro 3,85/s; giro `(1,17 − 0,138·velocidade)·leme` rad/s |
| Içar a vela | 0,53/s; recolher 0,81/s |
| Pode içar | a mais de 114 m da entrada do porto, fundo < −2,2 m, folga > 6 m |
| Piloto automático | 3,55 m/s, até 4× com vela |

**Convés** (`Boats/DeckWalk.swift`): 1,03 m/s andando, 1,58 correndo, resposta de 23/s. O peso dele inclina o casco.

**Entrar e sair.** "Embarcar" é recusado com as mãos cheias. No barco, analógico para um lado (> 0,38) mais pulo salta para a água; só o pulo dá um salto no lugar. Botões: "Embarcar", "Içar vela", "Recolher vela", "Assumir o leme", "Retomar remos", "Andar no convés", "Voltar ao leme", "Voltar ao cais", "Voltar a Cafarnaum", "Navegar para …", "Atracar no cais", "Desembarcar", "Saltar na água", "Pedir o leme", "Devolver o leme" ([`Boats/BoatRide.swift:285–315`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Boats/BoatRide.swift#L285-L315), [`Boats/PierHelm.swift:20–30`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Boats/PierHelm.swift#L20-L30), [`Boats/FisherLoan.swift:10`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Boats/FisherLoan.swift#L10)).

O vento, as ondas, o cais e os próprios barcos estão na parte 02 ([P02 §11](02-mundo.md#11-cais-e-porto), [P02 §12](02-mundo.md#12-barcos), [P02 §17](02-mundo.md#17-água-e-lago) e [P02 §18](02-mundo.md#18-vento-e-tempo)). Aqui interessa que o barco comanda o corpo e que o corpo volta ao chão pela mesma física.

### 7.12 Gestos livres (`Game/FreeGestures.swift`)

Seis gestos: Orar, Abençoar, Sentar-se, Ensinar, Repartir o pão e Chamar. Depois da base desta planta o jogo do iPhone deixou de oferecer Sentar-se no leque, que ficou com cinco (ramo `claude/ios-nativo-swift-250a68`, até o commit `5d18535`): vista de frente, a túnica tem buracos sobre as canelas. O gesto volta quando a túnica fechar.

| Gesto | Entrada | Mantém | Saída |
|---|---|---|---|
| Orar | 1,3 s | até o jogador parar | 0,9 s |
| Ensinar | 0,85 s | até o último versículo | 0,9 s |
| Repartir o pão | 0,85 s | até todos terem um pedaço, no máximo 16 s depois de partido ([`Game/StreetGestures.swift:327`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/StreetGestures.swift#L327)) | 0,9 s |
| Chamar | 0,7 s | 1,9 s | 0,8 s |
| Abençoar | 0,75 s | 2,9 s | 0,9 s |
| Sentar-se | 1,5 s até o chão | até o jogador levantar | 1,2 s |

Os tempos estão em [`Game/FreeGestures.swift:32–41`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/FreeGestures.swift#L32-L41) e 116.

O mesmo botão liga e desliga. Um toque no analógico também para. Os que mantêm os pés presos deixam o corpo onde está; nenhum é uma cena fechada.

- **Abençoar** vira para a pessoa a no máximo 2,9 rad/s, em até 1,3 s. O alcance é 4,4 m. O vizinho responde a partir de 1,9 s.
- **Orar** cala a rua (até 75% mais baixa) e mostra, depois de 3,6 s, Marcos 1:35 ou 6:46, literais e com o rótulo da Bíblia. O olhar vai 6 m à frente e 5,2 m acima do chão dele.
- **Ensinar** usa as parábolas de Marcos 4:3–9 e 4:14–20, literais. São no máximo 6, 9, 12 ou 16 ouvintes conforme a qualidade gráfica ([`Game/StreetCircle.swift:8`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/StreetCircle.swift#L8)). Eles são chamados de até `min(26; 9 + 0,8·s)` m, com `s` os segundos de ensino, e os lentos de até 12 m. O raio de 7,0 m e o número 5, 7, 9 ou 12 são das testemunhas da oração ([`Game/FreeGestures.swift:46`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/FreeGestures.swift#L46), [`:103`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/FreeGestures.swift#L103)).
- **Repartir o pão** precisa de pão na bolsa e de alguém a até 9 m. Não multiplica pães.
- **Chamar** precisa de alguém a até 6,5 m e a menos de 1 rad da frente dele. Quem aceita vai com ele.

Recusas, com mensagem na tela (158–172): na abertura, na cama, no barco, montado, na água, no telhado, com as mãos ocupadas, conduzindo alguém, falando, no ar, ou quando a cena precisa dele. Nenhum gesto cura, dá pontos ou exige leitura.

### 7.13 Carregar, empurrar, arremessar

Ver a [seção 8](#8-o-que-ele-pega-lança-abre-e-opera). No corpo: carregando, a velocidade é ×0,86 e o pulo ×0,77. Entrar na água solta o objeto.

**Empurrar** ([`Game/Movement.swift:145–172`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/Movement.swift#L145-L172)): acontece com o analógico acima de 0,35 e avanço menor que 0,5 m/s.

| Tempo empurrando | O que acontece |
|---|---|
| 0,13 s | as pernas afastam cestos leves por 0,6 s |
| a cada 0,4 s | o corpo faz mais força, de +1,2 m/s até 3,6 m/s, e empurra o que está solto |
| a cada 0,4 s, nunca antes | quem está na frente é convidado a dar um passo para o lado (161–168) |
| na força máxima, a partir da terceira vez (1,2 s) | a multidão se abre e os animais deixam passar |

A força de contato com um objeto e a pedra que balança estão em `Objects/ObjectPush.swift`.

### 7.14 Andar sozinho até um destino (`Galilee/RoadCruise.swift`, `Game/Wayfaring.swift`)

Vale para qualquer marca em terra a mais de 2 m, com um caminho encontrado (`canFollow`). Ele vai a 4,6 m/s e reduz nas curvas. É recusado, com o motivo na tela, na corda, no carinho ao jumento, montado, no ar, em água com mais de 0,5 m e com as mãos ocupadas (`walkBlock`).

O botão 4× só aparece em caminhos de mais de 200 m. Ele não acelera o relógio do mundo: aumenta a distância andada por quadro, até quatro vezes, e a passada cresce na mesma proporção (`strideRate`, [`Game/Stance.swift:43`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/Stance.swift#L43)). O ganho cai ao longo de 24 m e termina quando faltam 90 m ([`RoadCruise.swift:18`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/RoadCruise.swift#L18), [`:149–164`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/RoadCruise.swift#L149-L164)).

Parado há 0,21 s com gente ou um pátio à frente, ele tenta contornar. Bloqueado por 1,6 s, desiste; se está esperando alguém passar, espera até 6 s (128–129). Qualquer toque no analógico devolve o controle. A câmera vira sozinha para o caminho se o jogador não mexe nela há 0,85 s, a uma taxa de 3/s.

### 7.15 Lugar guardado e o "voltar" do menu

O jogo guarda o lugar só em pé, em terra, sem montaria, na rua ([`GameSimulation.swift:645–658`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/GameSimulation.swift#L645-L658)). Também guarda até 36 pontos firmes a 1,48 m ou mais um do outro ([`SafeFooting.swift:21–26`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/SafeFooting.swift#L21-L26)).

`recover()` ([`Game/Wayfaring.swift:304–321`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/Wayfaring.swift#L304-L321)) é o botão "Voltar a lugar seguro" do menu ([`App/MenuView.swift:138`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/MenuView.swift#L138)): põe o herói no último ponto firme, ou no mais perto num raio de até 9,2 m, e diz "Você voltou a um ponto seguro. A jornada continua." **Move o corpo de imediato.** O código nunca o chama sozinho; só o jogador. Mesmo assim ele toca na regra "nenhum teleporte para resgatar o jogador" e precisa de decisão da direção do projeto antes de ir para o Unreal ([P00 §10.1](00-planta.md#101-o-que-só-a-direção-do-projeto-decide)). Sugestão: trocar por um caminho a pé guiado até o ponto firme, e só tratar o caso de estar realmente preso.

### 7.16 Dentro de uma ação de missão

Uma missão é uma lista de passos. Os tipos são `ir`, `acompanhar`, `conduzir`, `procurar`, `abrir`, `cuidar`, `levantar`, `gesto`, `levar`, `escutar`, `escolher`, `navegar`, `subir`, `cada`, `esperar` e `cena` ([`Episodes/EpisodeScript.swift:56–82`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodeScript.swift#L56-L82)). Em quase todos o jogador anda livre. O corpo só é tomado quando as mãos dele fazem algo por alguém (`Episodes/Stage/Care.swift`).

| Ato | O que o corpo faz |
|---|---|
| Impor a mão | a mão pousa numa parte da pessoa |
| Levantar | toma a mão da pessoa e os dois sobem juntos |
| Ordenar | o braço vai na direção dela, com autoridade e sem tocar |
| Convidar | mão aberta para alguém, que pode vir |
| Abençoar, partir o pão, orar, ensinar, olhar | fica onde está |

| Fase | Regra | Linha |
|---|---|---|
| Aproximar | 1,2 m/s nos cantos; no trecho final `2,6·distância`, de 0,35 a 1,35 m/s; chega a 0,05 m | 233–245 |
| Alguém no caminho | parado há 0,3 s, pede passagem; há 1,2 s, tenta outro lado, até 3 vezes; desiste depois de 9 s sem avançar ou 18 s ao todo | 248–252, 278–288 |
| Virar para a pessoa | taxa de 7/s, até ficar a menos de 0,16 rad | 267–273 |
| Estender a mão | 0,85 s em pé; 1,15 s com um joelho no chão, e o joelho desce em 1,05 s | 290–291 |
| Manter | o tempo do ato, 2,2 s por padrão; ao levantar alguém, até a pessoa estar firme, no máximo 7 s | 37, 297–306 |
| Soltar | o braço volta em 0,8 s, o joelho em cerca de 1 s | 308–309 |

O analógico cancela na aproximação. Depois do toque, a mão volta primeiro, e só a partir de 0,8 s (208–210). Um joelho no chão continua com as costas retas. Uma luz quente nas mãos e nos rostos cresce enquanto o ato dura; ensinar e olhar não têm luz (314). Conduzindo alguém pela mão, ele anda a 1,15 m/s e o braço fica baixo, ao lado do corpo.

Durante uma fala de missão, com o corpo parado, ele vira para quem ouve a uma taxa de 7/s ([`Game/Movement.swift:107–110`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/Movement.swift#L107-L110)).

---

## 8. O que ele pega, lança, abre e opera

### 8.1 Quem recebe o botão de ação (`Interactions.swift`)

| Regra | Valor |
|---|---|
| Alcance de uma coisa | 1,5 m |
| Alcance de uma conversa | 2,5 m |
| Diferença de altura | ≤ 0,5 m |
| Ângulo da frente dele | ≤ 100° para cada lado |
| Linha livre | nada pode estar entre os dois |

**Desempate**: coisa a fazer vem antes de conversa; depois, o que está mais de frente; depois, o mais perto; e o que custa algo vem por último no mesmo lugar (linhas 36–40). "Trocar ação" anda por essa lista.

**Prioridade entre sistemas** ([`Game/Actions.swift:146–248`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/Actions.swift#L146-L248)):

1. Segurar alguém que ele cuida.
2. O primeiro passo da cena da missão.
3. O sistema que o tem agora: corda, cama, animal, telhado.
4. O gesto dele que está aberto.
5. "Recolher cesto" do pescador.
6. Barco, se está a bordo.
7. Se carrega algo: só pousar ou arremessar.
8. Fora disso, em pé: tudo o que está em volta, na ordem abaixo.

Em pé, a lista reúne: o "Chamar" da missão (exclusivo, no raio do passo), ensinar, encher o cantil na praia (água até 0,82 m), quicar pedrinha, levantar, cama, casa, mercado, oficina, pesca, barco, guincho, animais, objetos soltos, vizinhos. No fim, a entrega em andamento e a escada do telhado passam à frente.

### 8.2 Objetos soltos ([`Objects/ObjectKind.swift:24–40`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/ObjectKind.swift#L24-L40))

| Objeto | Massa (kg) | Atrito | Quique | Pega na mão (≤ 5 kg) |
|---|---|---|---|---|
| Cesto | 1,25 | 0,61 | 0,19 | sim |
| Rolo de corda | 2,35 | 0,73 | 0,13 | sim |
| Jarro | 4,1 | 0,48 | 0,24 | sim |
| Jarro de barro | 2,7 | 0,54 | 0,22 | sim |
| Cesto de pães | 1,8 | 0,62 | 0,12 | sim |
| Cesto de frutas | 4,9 | 0,59 | 0,10 | sim |
| Cesto de grãos | 4,7 | 0,64 | 0,10 | sim |
| Bandeja de peixe | 3,2 | 0,47 | 0,13 | sim |
| Saco de grãos | 4,9 | 0,86 | 0,02 | sim |
| Pedra | 0,26 | 0,51 | 0,35 | sim |
| Banco | 14 | 0,52 | 0,12 | não, só empurra |
| Ânfora cheia | 32 | 0,70 | 0,17 | não, só empurra |
| Banca | 94 | 0,80 | 0,11 | não |

O limite de carga é 5,0 kg (`carryLimit`, linha 59).

| Mão | Valor | Fonte |
|---|---|---|
| Pega a até | 1,5 m, 100° para cada lado, de 0,47 m abaixo a 1,52 m acima dos pés | [`Objects/ObjectHands.swift:13–19`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/ObjectHands.swift#L13-L19), [`:69`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/ObjectHands.swift#L69) |
| Não pega se o objeto anda a mais de | 1,5 m/s | 72 |
| Levantar, pousar | 0,335 s, 0,28 s | 13–19 |
| Segura para arremessar | 0,38 s | 13–19 |
| Lugar na mão | 0,43 m à frente, 1,045 m acima do chão | — |
| Velocidade da pedra | 11,8 m/s, com 0,98 para cima | 144–145 |
| Velocidade dos outros | `6,4 − 0,43·massa` m/s, com `2,85 − 0,16·massa` para cima | 144–145 |
| Pousa | 0,57 m + raio à frente, ou a 0,5, 1 ou 1,5 rad para os lados | 121–139 |

Botões: "Pegar …", "Pousar", "Arremessar", "Segure para lançar", "Solte para lançar". O barro quebra na oficina: "Pôr na mesa", "Pôr no chão", "Soltar …", "Lançar …", "Lançar · frágil", "Recolher cacos" ([`Crafts/Workshop.swift:200–230`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Crafts/Workshop.swift#L200-L230)). Pousar com cuidado vem primeiro na lista, para que um toque comum nunca derrube nada.

Os objetos usam uma biblioteca de física real, com corpos simulados só a até 12 m e desligados a mais de 20 m ([`Objects/ObjectPhysics.swift:91`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/ObjectPhysics.swift#L91)). No Unreal, corpos do Chaos com `sleep` e distância de ativação fazem o mesmo papel (sugestão).

### 8.3 Portas

A porta abre em 0,69 s (`doorSeconds`, `VillagePhysics.swift`). Ela não gira contra o corpo dele: o jogo responde "Dê um passo para o lado e deixe a porta girar." ([`Household.swift:219–222`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Household.swift#L219-L222)). Botões "Abrir porta" e "Fechar porta". Alcance próprio: a até 2,2 m da fachada e 2 m do vão, com o ponto de alcance na folha ou no vão, para não ser possível abrir através da parede.

### 8.4 Outras coisas que ele opera

| Coisa | Botão | Observação | Fonte |
|---|---|---|---|
| Água, forno, moinho, grãos, lamparina e esteira da casa | "Encher cantil", "Assar pão", "Moer grãos", "Pegar grãos", "Acender luz" ou "Apagar luz"; na esteira "Descansar", "Amanhecer" à noite e "Partir o pão" na casa dele | dentro da casa, a 1,5 m + raio da coisa | [`Household.swift:178–187`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Household.swift#L178-L187), [`:208–217`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Household.swift#L208-L217) |
| Poço | "Tirar água"; na corda, "Puxar com força", "Soltar a corda" ou "Cancelar" | 6,4 s; a água corre de 3,50 a 4,46 s e o cantil conta como cheio aos 4,64 s; analógico ou pulo interrompem | [`Well/WellDraw.swift:70–76`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Well/WellDraw.swift#L70-L76), [`:156–160`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Well/WellDraw.swift#L156-L160), [`Well/Winch.swift:8–9`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Well/Winch.swift#L8-L9) |
| Mercado | "Vender grãos", "Pegar grãos", "Descansar", entre outros | fecha à noite; poço e bancos continuam | [`MarketPlay.swift:45–58`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/MarketPlay.swift#L45-L58), [`Game/Actions.swift:206–209`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/Actions.swift#L206-L209) |
| Rede de pesca | "Lançar a rede", "Aguarde o peixe", "Puxar a rede", "Puxar agora!", "Tentar de novo" | lança em 0,31 + 0,91 s; o peixe vem em 2,35 s; bônus de 1,1 s; escapa em 3,63 s | [`Crafts/Fishing.swift:7–11`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Crafts/Fishing.swift#L7-L11) |
| Pedra quicada | "Quicar pedrinha" | até 5 quiques; o arremesso solta em 0,48 s e termina em 0,93 s; o melhor ângulo é a câmera a 0,14 rad | [`Shore/StoneSkipping.swift:8–10`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Shore/StoneSkipping.swift#L8-L10), [`:80–82`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Shore/StoneSkipping.swift#L80-L82) |
| Guincho do cais | "Içar …", "Baixar …" | mãos livres | [`Galilee/LakeQuay.swift:282–293`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/LakeQuay.swift#L282-L293) |
| Animais | "Soltar galinha", "Oferecer grãos", "Dar água ao jumento", "Acalmar", "Chamar galinha", "Conduzir jumento", "Montar jumento" | depois de comer, a galinha fica satisfeita por 32 s (`foodDelay`); a voz dele alcança 15 m | [`Fauna/AnimalCare.swift:152–164`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/AnimalCare.swift#L152-L164) |
| Conversas | nome da pessoa; "Oferecer figos · nome" se há figos | na passagem estreita, pede licença | [`Game/Actions.swift:222–231`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/Actions.swift#L222-L231) |
| Encher o cantil na praia | "Encher cantil" | água até 0,82 m | [`Game/Actions.swift:199`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/Actions.swift#L199) |

---

## 9. A câmera

A câmera fica atrás dele, a pequena distância, com a cabeça dele perto do centro. O código principal é `Game/Framing.swift`.

O desenho com as medidas da câmera está na [seção 5.1](#51-medidas-do-corpo).

### 9.1 Olhar

| Grandeza | Valor | Fonte |
|---|---|---|
| Inclinação de repouso | 0,28 rad (16,0°), vista de cima | `restingPitch`, linha 6 |
| Limites | −0,25 a 0,85 rad (−14,3° a 48,7°) | 26 |
| No Unreal | `Pitch` de +14,3° a −48,7° | — |
| Giro sozinho para quem se reuniu | uma vez, até 1,15 rad/s | 15–18 |

O jogador nunca é puxado enquanto olha em volta. O tempo sem mexer (`lookIdle`) decide quando a câmera pode ajudar: 0,62 s nas câmeras especiais, 0,85 s no caminho automático.

### 9.2 O braço

| Situação | Comprimento | Lente vertical | Fonte |
|---|---|---|---|
| Tela deitada | 2,55 m | 52° | 57–58 |
| Tela em pé | 2,46 m | 62° | 57–58 |
| Recuo ao correr | +0,5 m, de 2,2 a 5 m/s | — | 24 |
| Recuo por seguidor | +0,12 m cada | — | 24 |
| Recuo por pessoa que o ouve ou anda com ele | +0,09 m cada, no máximo 0,75 m | — | 23 |
| Dentro de casa | no máximo 2,48 m, inclinação ≤ 0,39 rad | — | 65–66 |
| Primeira página (`phase == .intro`) | 7 m, inclinação 0,24. Com espaço livre em toda a volta, gira a 0,12 rad/s; com uma parede no caminho, balança dentro do vão livre mais largo (`OpenArc`, `Game/CameraDetour.swift`) | — | 65–66, 95–103 |
| Nadando | ×0,82, inclinação +0,075 rad | — | 65–66 |
| Parado em gesto | ×0,83, inclinação −0,15 rad | — | 65–66 |
| No barco | 11,75 m deitada, 13,6 m em pé; metade numa cena sentada | — | 63 |
| Montado | +1,65 × elevação da montaria (0,23 + 0,17 × escala do jumento, [`Fauna/RidingTrip.swift:79`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/RidingTrip.swift#L79)) | — | 65 |

O recuo muda a 1,6/s. O **pivô** é a cabeça: 1,55 m acima dos pés, menos o quanto ele se abaixou (banco, cama, gesto, barco), nunca abaixo de 0,54 m (linha 70). **O pivô não tem atraso**: segue o corpo no mesmo quadro. `CamSpring.pivot` (14) e `pivotReduced` (40) existem em [`CameraSprings.swift:5–6`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/CameraSprings.swift#L5-L6), mas nenhum lugar do aplicativo os usa. O que tem mola é só o braço ao voltar a crescer, ω = 14 rad/s, amortecimento crítico (`outward`, linha 7). Ao encontrar uma parede, o braço encurta no mesmo quadro (`boom`, 37–42).

**No Unreal.** Um `SpringArmComponent` comum não faz isso: ou encurta e cresce de imediato, ou suaviza os dois lados. Sugestão: calcular o olho em C++, em `APlayerCameraManager::UpdateViewTarget` ou num componente próprio, e manter o braço do Unreal desligado.

### 9.3 Colisão

| Regra | Valor | Fonte |
|---|---|---|
| Raio da esfera que testa o caminho | 0,16 m | 84 |
| Para antes da parede | 0,055 m | 85 |
| Mais perto que chega | 0,095 m | 85 |
| Altura mínima do olho | 0,4 m acima do chão e da água | 83 |
| Postes e estacas finas (lado ≤ 0,13 m) | não param a câmera | [`WorldLayout.swift:52`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/WorldLayout.swift#L52), [`VillagePhysics.swift:326`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/VillagePhysics.swift#L326) |
| Tronco, pilar, pano de toldo, tábua pequena | só um pouco: o braço encurta com `e^(−7·dt)` em vez de cortar | [`WorldLayout.swift:54`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/WorldLayout.swift#L54), [`Game/Framing.swift:113–118`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/Framing.swift#L113-L118) |
| Folhagem | a câmera para antes das folhas, a 0,16 m, se restar mais de 1 m | 76, 88 |

**Toldos.** Se a cabeça dele encosta num pano, o braço começa mais abaixo, em passos de 0,11 m, até 0,55 m (72–74). O pano só existe para a câmera; o corpo passa por baixo.

**Cantos e parede às costas** (`Game/CameraDetour.swift`): quando o braço fica menor que 1,0 m, a câmera procura outro lugar em volta dele.

| Ordem | O que tenta |
|---|---|
| 1 | descer, em passos de 0,1 rad, o que ninguém percebe |
| 2 | ir para o lado, até 0,5 rad |
| 3 | ir longe, até 1,66 rad, se há uma parede a menos de 3 m à frente e não há nada para ver ali |
| 4 | dar a volta inteira, até meia volta para cada lado, se ele está fora da imagem há 0,7 s |

Um lugar serve de vez se o braço ali tem 1,35 m; sem nenhum assim, vale o mais longo, desde que passe de 0,7 m (73–96). Os passos 3 e 4 só acontecem se o braço mais longo encontrado antes for menor que 1,1 m, com o jogador parado e sem girar a câmera.

Descer usa ω = 11, voltar 5. Ir para o lado usa `min(9, 15/ângulo)`, até 28 se há uma parede bem na frente, e 6 na volta. Só volta ao lugar normal depois de 0,35 s com espaço. Ela não começa a ir longe com o jogador andando porque o analógico segue a imagem e ele andaria em círculos. Se o desvio passou de 0,5 rad e o jogador anda ou gira, a imagem desviada vira a imagem dele (`yield`, 31–36).

**Quando ele aparece.** Com o braço menor que 0,62 m, o corpo dele some; entre 0,62 e 0,92 m, aparece aos poucos (`heroSeen`, linha 45). Uma câmera de cena nunca esconde ninguém.

### 9.4 Câmeras especiais

A ordem de quem vence é: chegada do céu; olhos de alguém numa cena; plano da cena; cama; câmera do cuidado, do poço ou do jumento; braço comum ([`Game/Framing.swift:38–47`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/Framing.swift#L38-L47), [`:132–181`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/Framing.swift#L132-L181)).

| Câmera | Quando | O que mostra | Fonte |
|---|---|---|---|
| Subida ao telhado | na escada | vira para a parede, inclinação `0,275 − 0,157·subida`, depois de 0,56 s sem olhar, até 2,16 rad/s | [`Roofs/RoofVisit.swift:67–78`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Roofs/RoofVisit.swift#L67-L78) |
| Travessia de telhado | correndo | vira para a frente, inclinação 0,34, até 2,45 rad/s | idem |
| Montado | sentado no jumento | mira até 0,21 m para o lado e um pouco mais baixa; o olho sobe com a sela | [`Game/Framing.swift:126–127`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/Framing.swift#L126-L127), [`Fauna/RidingTrip.swift:79–84`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/RidingTrip.swift#L79-L84) |
| Cama | deitado | olho parado em `(1,6; 1,32; −0,84)` da casa, lente 50° | [`Home/BedPlay.swift:51–63`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/BedPlay.swift#L51-L63) |
| Noite | dormindo | por cima dos telhados, lente 58° | idem |
| Mãos e cuidado | ajuda alguém, abençoa, ora | plano de lado, a 1,25–4,2 m, entra em 0,95 s e sai em 1,05 s (0,4 s se o jogador girar); escolhe entre vários ângulos um livre | `Episodes/Stage/CareCamera.swift` |
| Poço | na corda | uma de oito vistas, 1,25 a 2,12 m; o olho anda a no máximo 5,35 m/s | [`Well/WellCamera.swift:37–42`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Well/WellCamera.swift#L37-L42) |
| Mão no jumento | mão no pescoço ou assobio | vistas pelo lado da mão; olho ≥ 0,4 m do chão | [`Fauna/PatCamera.swift:9–13`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/PatCamera.swift#L9-L13) |
| Olhos do cego | missão do homem de Betsaida | os olhos dele, lente 58°, com névoa que se abre em cerca de 3,4 s | [`Episodes/ManOfBethsaida.swift:166–180`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/ManOfBethsaida.swift#L166-L180) |
| Olhar para o lago | "Andar sobre o lago", passo `ver` | voa dos olhos dele até a 12,5 m do barco e volta: 3,4 s, 7 s, 3,4 s; lente de 34° para 32° | [`Episodes/WalkingOnTheLake.swift:430–440`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/WalkingOnTheLake.swift#L430-L440) |
| Plano de cena | quando a missão pede | parado, lente 46° por padrão; em tela em pé abre até 1,75×, no máximo 84°; termina no tempo ou quando o jogador gira a câmera, depois de 0,35 s | [`Episodes/EpisodePlay.swift:60–81`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodePlay.swift#L60-L81) |

Planos encontrados: "Os doze" (lente 50°, 6 s) e "Pelo telhado" (44° por 15 s, 46° por 7,5 s e 5 s, 58° por 5 s) ([`Episodes/TheTwelve.swift:264`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/TheTwelve.swift#L264), [`Episodes/ThroughTheRoof.swift:225–475`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/ThroughTheRoof.swift#L225-L475)).

A câmera do poço e a do jumento só entram quando o herói está fora de casa, com as mãos livres, em pé, em terra (`isOutside`, [`Game/Framing.swift:50–53`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/Framing.swift#L50-L53)). A do cuidado vale também dentro de casa: ela é a única que continua quando `isOutside` é falso (`showing`, 132–141). As três só entram se o jogador não mexeu na câmera nos últimos 0,62 s.

### 9.5 Primeira imagem

A câmera nasce olhando para o primeiro ponto do caminho a mais de 12 m na direção do primeiro objetivo, ou para o objetivo (`firstLook`, [`GameSimulation.swift:530–533`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/GameSimulation.swift#L530-L533)).

---

## 10. O filme de abertura e a descida do céu

### 10.1 O filme

| Dado | Valor | Fonte |
|---|---|---|
| Arquivo | `abertura.mp4`, 19.079.832 bytes; não está no Git | [`ios/Dados/abertura.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/Dados/abertura.json) |
| Duração | 55,7 s | idem |
| Legenda | mostrada de `de` a `ate` | [`Prologue.swift:16`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Prologue.swift#L16) |
| Quase no fim | 2,5 s antes, o jogo começa a rodar por baixo | [`App/PrologueView.swift:66`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/PrologueView.swift#L66) |
| Travado | três conferências de 2 s; depois segue sem ele | 47–60 |
| Saída | some em 1 s; em tela em pé aumenta também até 1,7×. Com movimento reduzido, só some, em 0,6 s | 116, 126 |
| Botão | "Pular" | 152–167 |
| Tela deitada | o filme é em pé, à esquerda, com largura `altura·9/16` | — |

As legendas são citações literais e levam o rótulo "Bíblia Livre · referência" ([`App/PrologueView.swift:139`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/PrologueView.swift#L139)).

| De–até (s) | Passagem |
|---|---|
| 2,0–7,3 | Isaías 9:2 |
| 8,4–14,2 | Lucas 2:7 |
| 15,2–21,5 | Lucas 2:52 |
| 22,3–26,9 | Marcos 1:9 |
| 27,3–31,1 | Marcos 1:10 |
| 32,2–38,8 | Marcos 1:13 |
| 40,5–44,7 | Marcos 1:14 |
| 45,3–49,1 | Marcos 1:15 |
| 50,1–54,1 | Marcos 1:16 |

O texto de cada uma deve sair do JSON e nunca ser redigitado. Com movimento reduzido, o jogo começa sem a descida. No Unreal, o vídeo entra por Media Player com a legenda em UMG (sugestão). O arquivo é privado: não pode ir para um pacote público sem ordem da direção do projeto.

### 10.2 A descida (`Game/SkyArrival.swift`)

O filme termina dentro de uma nuvem branca, e o jogo começa dentro de uma.

| Grandeza | Valor | Linha |
|---|---|---|
| Duração | 11,6 s | 5 |
| Dentro da nuvem | 1,1 s | 7 |
| Distância no começo | 380 m | 9 |
| Nuvem some | entre 0,7 e 2,7 s | 20 |
| "Pular a chegada" | acelera 8 vezes, sem corte | 25, 29; [`App/GrandTestamentApp.swift:60`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/GrandTestamentApp.swift#L60) |
| Ritmo | parte em 14% do tempo, para nos últimos 50% | 34–41 |

Cada quadro calcula a pose a partir da câmera comum:

- **Distância**: `380^(1−e)·perto^e`, com `e` a parte já feita. A distância cai na mesma proporção por segundo.
- **Altura**: começa a 0,72 rad, vai para `fall`, e nos últimos 30% desce ao ângulo do ombro.
- **Lado**: `side·(1−e)^1,2`, com uma pequena correção no fim.
- **Mira**: à frente dele por `0,62·distância·(1−e)^0,7`, perto do chão, para mostrar a cidade e o lago em vez de um ponto.
- **Lente**: 4° mais fechada no céu, até a lente comum.

O caminho é escolhido uma vez: `fall` 0,9, 1,05, 1,2 ou 1,35 com `side` ±0,5, ±0,25 ou 0; vence o que tem mais dos 14 pontos dos últimos 30 m livres, testados com raio de 0,35 m (58–70). O jogador não anda enquanto ela desce.

No Unreal, a fórmula deve rodar por quadro, e não ser uma sequência gravada, porque o ponto final depende de onde o herói está. Sugestão: um modo próprio da mesma câmera da [seção 9](#9-a-câmera).

---

## 11. A fase do Templo

O Templo é outra simulação, `Temple/TempleSimulation.swift`, com o mesmo analógico, o mesmo olhar e o mesmo peso. O que muda:

| Grandeza | Valor | Linha |
|---|---|---|
| Raio do corpo | 0,32 m | 14 |
| Andar e correr sem peso | 2,3 e 4,4 m/s | 15 |
| Quadro máximo | 0,05 s | 122 |
| Braço da câmera | 4,5 m; volta a crescer a 5/s | 311, [`Temple/TempleCourt.swift:176–182`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TempleCourt.swift#L176-L182) |
| Inclinação | 0,2; limites −0,12 a 0,95 rad | 49, 161 |
| Lente | 52° deitada, 62° em pé | 339 |
| Câmera pelos olhos dele | quando o braço fica menor que 0,45 m | [`Temple/TempleCourt.swift:181`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TempleCourt.swift#L181) |
| Mira | 1,42 m, desce com a mesa | 321 |

Não há pulo nem escalada. O corpo anda sobre o pátio plano, contornando círculos em volta de colunas, mesas e pessoas (`advance`, 203–216). As ações são virar as mesas dos cambistas e os assentos dos que vendiam pombas; cada uma tem 0,62 s de preparo e 1 s de volta, com as mãos na mesa, no encosto ou no assento (`Temple/TempleHero.swift`, [`Temple/TemplePlay.swift:53`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TemplePlay.swift#L53)). O jogador pode olhar Jerusalém do parapeito e sair pelo portão. Uma mesa que cai balança a câmera um pouco, desligável com movimento reduzido.

---

## 12. O que o projeto Unreal já tem e o que falta

Isto é um retrato da cópia do projeto lida na manhã de 28/12/2026; hoje ele pode ter mais ([P00 §8](00-planta.md#8-o-que-o-unreal-já-tem)).

**Já existe** no projeto Unreal de teste, ainda não publicado:

- `GTAExport` escreve o corpo do herói (`Figures.swift`, `body`) e três clipes dele. Todos passaram nas provas da ponte, conforme `ponte-json/movimento.json`, gravado em 28/12/2026 às 6h43 com o motor de hoje:

| Clipe | Duração | Velocidade | Quadros | Deslize do pé (limite) | Passos/min |
|---|---|---|---|---|---|
| `heroi_parado` | 13,17 s | 0 | 395 a 30/s | — | — |
| `heroi_andar` | 16,35 s | 1,45 m/s | 981 a 60/s | 0,0109 m (0,015) | 117,4 |
| `heroi_correr` | 15,33 s | 4,6 m/s | 920 a 60/s | 0,0158 m (0,025) | 180 |

  Cuidado com a versão antiga: uma gravação anterior, das 1h14 do mesmo dia, tem um `heroi_andar` de 18,43 s, 1106 quadros, deslize 0,0140 m. Conferir a duração antes de importar.
- Os seis gestos dele estão gravados na pasta de trabalho `gestos/` (`heroi_orar`, `heroi_abencoar`, `heroi_sentar`, `heroi_ensinar`, `heroi_repartir`, `heroi_chamar`; 627 ossos, 30 quadros/s), com `gestos.json` e a tabela `DT_Gestos`. Vêm de um gravador que roda o jogo (`GesturesForUnrealTests.swift`), não de `GTAExport`, e não trazem o pano calculado ([P00 §2.3 E](00-planta.md#e-roupa)).

- O esqueleto do herói tem 627 ossos, incluindo roupa e rosto. Os nomes começam com o número do osso, `j000_…` (`Figures.swift`, `boneName`).
- `importar-movimento.py` traz os clipes para `/Game/GTA/Figuras/<figura>/Movimento`.
- `filme.py` filma o herói andando numa rua, para comparar com o vídeo de referência.
- `tools/unreal/tabelas.mjs` escreve 23 tabelas de dados (missões, lugares, falas, pessoas, bancas, portas, objetos, obstáculos, gestos e outras; [P00 §5](00-planta.md#5-as-tabelas-de-dados)), e `Tabelas.h` traz as estruturas das linhas. O importador ainda não rodou no editor.
- O projeto C++ `GrandTestament` compila, segundo o registro dele. Ele só contém o ator que coloca as peças repetidas do cenário (`Placings`).
- **`unreal/ferramentas/jogar.py` abre Cafarnaum para andar, sem C++.** É um substituto declarado: usa o personagem em terceira pessoa que vem com o motor, dentro de outro projeto de prévia, com o corpo, os três clipes e a gente do jogo. O registro do projeto informa uma prova automática: anda a 1,65 m/s, corre a 4,6 m/s, para, segue o chão e é contido por paredes.

O substituto serve para olhar, e não segue as regras do jogo. Estas são as diferenças a corrigir:

| Grandeza | `jogar.py` | Jogo de hoje |
|---|---|---|
| Andar | 165 cm/s fixos | 145 cm/s calmo, 190 cm/s com o analógico todo |
| Correr | 460 cm/s | 460 cm/s |
| Aceleração | 700 cm/s² | 440 andando, 620 correndo, e cai com a velocidade |
| Freio | 900 cm/s² | 540 cm/s², 367 para quem só anda |
| Giro | 420°/s | 252°/s parado, 183°/s correndo |
| Degrau | 40 cm | 26 cm |
| Cápsula | raio 30, meia altura 92 | raio 30, meia altura 89 |
| Braço da câmera | 360 cm, com deslocamento de 25 cm para o lado e 45 cm para cima | 255 cm, centrado, a partir da cabeça a 155 cm |
| Atraso do pivô | 12 | nenhum |
| Lente | 72° horizontais | 52° verticais, 81,9° horizontais em 16:9 |
| Passos | mistura de três clipes por velocidade | escolha contínua entre onze gravações |

**Falta para esta parte:**

- `GTABridge` tem só `gta_ready()`: a DLL das regras não existe.
- O projeto `GrandTestament` não tem personagem, controle do jogador, câmera, mapa de entradas nem tela do jogo. O que se joga hoje está no projeto de prévia e vem do modelo do motor.
- Só existem os três clipes e os seis gestos acima. Faltam partida, parada, saída, chegada, esquina, giro, andar ligeiro, trote, pulo, pouso, nado, escalada, banco, cama, sela e cuidado. A régua de aceitação do projeto (`CRITERIOS.md`, ainda não publicada) pede começar, parar e virar como clipes separados e com nome.

---

## 13. Montagem proposta no Unreal

Toda esta seção é **sugestão**. O único pedaço já experimentado é a mistura de três clipes do `jogar.py`.

### 13.1 Dois caminhos para o movimento

> **A escolha já foi feita.** Em 28/12/2026 a direção do projeto decidiu que o motor do Unreal move o corpo e a câmera ([P00 §2](00-planta.md#2-a-decisão-de-que-tudo-depende)). Vale o caminho B. O caminho A fica aqui como registro do que foi pensado antes.

| Caminho | Como | Ganha | Perde |
|---|---|---|---|
| A. DLL das regras | `GTACore` compilado para Windows; a DLL recebe `GameInput` e devolve posição, rumo, estado e câmera; o Unreal desenha | o comportamento é o mesmo, com os mesmos testes | é preciso compilar Swift no Windows e levar as colisões da vila; o Chaos vira só enfeite |
| B. C++ próprio | um `UCharacterMovementComponent` com modos próprios, com os números das [seções 5](#5-o-corpo-do-herói-e-o-movimento-com-peso) e 7 | colisão, navegação e animação nativas | cada regra precisa de prova contra a original |

Recomendação escrita antes dessa decisão: começar pelo B só para andar, correr, parar, pular e cair, porque é o que a direção do projeto avalia em filme, e comparar com números tirados do `GTACore`. Migrar para A se a DLL compilar cedo. Não misturar os dois no mesmo estado.

### 13.2 Peças

Os nomes de classe desta seção são os da primeira proposta. Para construir, use os da planta geral ([P00 §3.3](00-planta.md#33-herói-controle-câmera)): `AHeroCharacter` no lugar de `AGTAHeroi`, `UHeroMovementComponent` no de `UGTAMovimento`, `UHeroStateComponent` no de `UGTAEstado`, `UHeroCameraArm` no de `UGTACamera` e `UInteractionComponent` no de `UGTAAlvos`. As contas continuam valendo.

- **`AGTAHeroi`**: cápsula de 30 cm de raio e 89 cm de meia altura; malha do herói deslocada −89 cm em Z. A frente de um `Pawn` é +X: o giro do ator é o rumo − 90°, e a malha leva +90° por dentro, como em `jogar.py`. A mola da [seção 5.4](#54-o-corpo-desenhado) se soma ao giro da malha, não ao do ator.
- **`UGTAMovimento`**: modos chão, vadear, nadar, pular, cair, escalar, e um modo "conduzido" para telhado, banco, cama, cuidado e montaria. Passo fixo de 1/120 s com `MaxSimulationTimeStep`. A aceleração com peso substitui `CalcVelocity`.
- **`UGTAEstado`**: a lista de prioridades da [seção 6.2](#62-quem-move-o-corpo-a-ordem-de-prioridade-gamemovementswift5595), com uma única regra de interrupção pelo analógico.
- **`UGTACamera`**: a conta da [seção 9](#9-a-câmera), com a ordem de vencedores.
- **`UGTAAlvos`**: a seleção da [seção 8.1](#81-quem-recebe-o-botão-de-ação-interactionsswift), uma vez por quadro, depois do movimento.
- **Enhanced Input**: `IA_Andar` (2D), `IA_Olhar` (2D), `IA_Correr`, `IA_Pular`, `IA_Agir`, `IA_TrocarAcao`, `IA_Gestos`, `IA_Menu`, `IA_Ritmo`. O toque e o controle têm mapas separados. `IA_Agir` precisa de `Started` e `Completed` separados, porque segurar é arremessar.

### 13.3 Animação

- Motion Matching com um Pose Search Database feito das gravações da [seção 5.4](#54-o-corpo-desenhado), com três horizontes: 0,2, 0,4 e 0,7 s. Antes disso, serve a mistura de três clipes que `jogar.py` já cria (`heroi_passos`).
- Colocação dos pés por Control Rig ou Foot Placement, com folga de 0,015 m, a mesma prova da ponte.
- A postura de comando é a última camada do tronco, depois da mistura dos clipes.
- Pulo, escada, sela e banco são poses por fórmula no jogo de hoje (`Hero/LedgePose.swift`, `Hero/RoofLayer.swift`, `Hero/RidingPose.swift`); no Unreal podem virar Control Rig ou clipes novos.

---

## 14. Provas de aceitação

Uma prova por linha, com o número esperado. Os números vêm das seções anteriores; as tolerâncias (±, 1 cm em 10 s, 0,7 s fora da imagem) são sugestão.

| Prova | Esperado |
|---|---|
| Analógico a 80% em chão plano | 1,45 m/s ± 0,02 |
| Analógico todo, sem correr | 1,9 m/s |
| Correr reto | 4,6 m/s |
| Pulo parado e correndo | 0,50 m e 0,58 m ± 0,02 |
| Mesmo movimento a 30, 60 e 120 quadros/s | diferença < 1 cm em 10 s |
| Rumo 0, 90, 180, 270 | a malha olha para −Y, +X, +Y, −X |
| Pé no chão, andando e correndo | desliza < 1,5 cm e < 2,5 cm |
| Postura de lado, andando, correndo, carregando e sentado | sem curvar o tronco |
| Câmera com parede atrás | encurta no mesmo quadro, volta com ω = 14 |
| Câmera sob toldo e num beco | ele nunca fica fora da imagem por mais de 0,7 s |
| Mureta de 0,51 a 0,825 m, correndo | passa; muro mais alto: pulo comum |
| Queda de qualquer altura | sem dano, sem tela de morte |
| Todas as sequências | o analógico as interrompe |
| Filme de cerca de 20 s ao lado do vídeo de referência | aprovação da direção do projeto |

---

## 15. Lacunas

1. O teclado e o controle não existem no aplicativo; as tabelas da [seção 4.4](#44-teclado-e-controle) vêm da versão web.
2. O "voltar" do menu move o herói de imediato. Isso toca numa regra do projeto e espera decisão ([P00 §10.1](00-planta.md#101-o-que-só-a-direção-do-projeto-decide)). A borda do mundo não é um caso destes: com a terra em volta carregada o corpo não encontra limite ([seção 7.1](#71-chão-paredes-e-gente)).
3. `CamSpring.pivot` existe no código e não é usado: o pivô da câmera hoje não tem atraso. Se ele foi abandonado de propósito, o código não diz.
4. Além de parado, andar, correr e dos seis gestos, nenhum clipe do herói foi gravado.
5. A DLL das regras não existe. O que se joga no Unreal é o personagem do modelo do motor, com outros números (tabela da [seção 12](#12-o-que-o-projeto-unreal-já-tem-e-o-que-falta)).
6. Não encontrado: dano ou morte por queda; mergulho, modo foto, roda rápida e tela da bolsa no aplicativo (a bolsa aparece só como texto no alto da tela).
7. Não lidos por inteiro: as poses do corpo (`Hero/*Pose.swift`), `Well/WellCamera.swift`, `Fauna/PatCamera.swift`, `Roofs/RoofPose.swift` e as regras dos barcos. As tabelas acima citam só o que foi lido; o plano de corte próximo da câmera não foi procurado.
8. As velocidades do barco e as alturas do pulo e da queda são contas feitas aqui, a partir das forças do código, não medições.

---

[← Planta geral](00-planta.md) · [Próxima: 02 · O mundo →](02-mundo.md)
