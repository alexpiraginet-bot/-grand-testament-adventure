[← Planta para Unreal](../README.md)

# 05 · Interface, textos e som

Esta parte descreve tudo o que o jogador lê, toca e ouve no jogo de hoje: a tela, o mapa, o menu, as legendas, os avisos, os passos na areia e o vento. Ela decide o que precisa ficar igual no Unreal e o que pode ser refeito com as peças do motor. Serve a quem vai desenhar as telas, a quem vai cuidar do som e a quem vai revisar textos. Os anexos guardam as listas longas, para consulta. As palavras que você não conhecer estão no [glossário](../glossario.md).

> **Isto é um plano.** Nenhuma etapa dele foi cumprida no Unreal ainda. Os números desta parte vêm do jogo em Swift, que existe e roda no simulador; ele ainda não rodou num iPhone físico. Ninguém sabe quanto isto custa num iPhone.

**De onde vêm os números.** O jogo de referência é o app em Swift no commit público `b6f3773`, do ramo `claude/ios-nativo-swift-250a68`. O motor de destino é o Unreal Engine 5.9. Quando um documento e o código discordam, vale o código.

**Como ler os caminhos.** `App/` é `ios/App/`. `G/` é `ios/GTACore/Sources/GTACore/`. `arquivo:linha` aponta para a linha do commit acima; um número de linha sozinho é do arquivo citado no título da seção ou logo antes. O que começa por `unreal/`, e os arquivos `mapa.py`, `filme.py`, `jogar.py`, `importar.py` e `Placings.cpp`, são do projeto Unreal, ainda não publicado, assim como a ponte `GTABridge` e a ferramenta `GTAExport`: a citação diz de onde a informação veio, mas o arquivo ainda não pode ser aberto.

**Como ler as marcas.** "não encontrado" quer dizer que o código não tem a informação. "sugestão" quer dizer que é uma ideia para o Unreal que ninguém testou. "calculado" quer dizer que a conta foi feita aqui, com as fórmulas do código.

<details>
<summary><b>Conteúdo desta parte</b> (toque para abrir)</summary>

- **Antes de começar**
  - [1. Estado no Unreal hoje](#1-estado-no-unreal-hoje)
  - [2. Regras fixas que valem nesta parte](#2-regras-fixas-que-valem-nesta-parte)
  - [3. Conversão de medidas](#3-conversão-de-medidas)
- **A tela**
  - [4. Cores, letras e peças](#4-cores-letras-e-peças)
  - [5. Posições na tela](#5-posições-na-tela-panellayout-ggamereliefmapswift186-260)
  - [6. Telas e ordem das camadas](#6-telas-e-ordem-das-camadas-appgrandtestamentappswift52-79)
  - [7. Interface durante o jogo](#7-interface-durante-o-jogo-apphudviewswift)
  - [8. Botão de ação](#8-botão-de-ação)
  - [9. Gestos](#9-gestos-ggamefreegesturesswift12-41-hudviewswift134-158)
  - [10. Radar](#10-radar-appminimapswift)
  - [11. Mapa grande](#11-mapa-grande-appmapviewswift)
  - [12. Menu](#12-menu-appmenuviewswift)
  - [13. Ajustes e padrões](#13-ajustes-e-padrões-menuviewswift311-404-gamemodelswift160-186)
  - [14. Abertura, chegada, noite e fim](#14-abertura-chegada-noite-e-fim)
  - [15. Templo](#15-templo-apptempleviewswift)
- **Palavras e acesso**
  - [16. Legendas e tempo de leitura](#16-legendas-e-tempo-de-leitura)
  - [17. Avisos](#17-avisos)
  - [18. Acessibilidade](#18-acessibilidade)
  - [19. Idiomas](#19-idiomas)
- **O som**
  - [20. Som: estrutura](#20-som-estrutura)
  - [21. Som: arquivos](#21-som-arquivos)
  - [22. Som: gatilhos](#22-som-gatilhos)
  - [23. Som: lugar, hora e tempo](#23-som-lugar-hora-e-tempo)
  - [24. Vozes da rua](#24-vozes-da-rua-gsoundstreetvoicesswift)
  - [25. Natureza e animais](#25-natureza-e-animais)
  - [26. Poço e Templo](#26-poço-e-templo)
  - [27. Música](#27-música)
  - [28. Vibração](#28-vibração)
- **Loja, faltas e construção**
  - [29. O que a loja precisa, até onde o jogo mostra](#29-o-que-a-loja-precisa-até-onde-o-jogo-mostra)
  - [30. Conflitos e faltas](#30-conflitos-e-faltas)
  - [31. Ordem de construção e provas (sugestão)](#31-ordem-de-construção-e-provas-sugestão)
- **Anexos**
  - [Anexo A — Trechos de som](#anexo-a--trechos-de-som)
  - [Anexo B — Textos do código, com arquivo e linha](#anexo-b--textos-do-código-com-arquivo-e-linha)
  - [Anexo C — Missões: o que a faixa e o botão dizem](#anexo-c--missões-o-que-a-faixa-e-o-botão-dizem)
  - [Anexo D — Identificadores usados nos testes de tela](#anexo-d--identificadores-usados-nos-testes-de-tela)

</details>

---

## 1. Estado no Unreal hoje

Isto é um retrato da cópia do projeto lida na manhã de 28/12/2026; hoje ele pode ter mais ([P00 §8](00-planta.md#8-o-que-o-unreal-já-tem)).

| Assunto | O que existe em `unreal/`, no projeto Unreal, ainda não publicado | O que falta |
| --- | --- | --- |
| Interface | Nada. O módulo C++ `GrandTestament` já depende de Slate e SlateCore, mas não tem nenhuma tela. | Tudo o que está nas seções 4 a 19. |
| Som | Nada. | Tudo o que está nas seções 20 a 27. |
| Regras | `unreal/Ponte` tem a biblioteca `GTABridge`, que exporta só `gta_ready`. | Uma chamada por quadro que entregue o estado da interface e a lista de sons ([seção 31](#31-ordem-de-construção-e-provas-sugestão)). |
| Textos das missões | `tools/unreal/tabelas.mjs` escreve missões, passos, falas, opções, versículos e palavras da abertura como tabelas de dados, e `Tabelas.h` traz as estruturas em C++. Cada fala já vem com `Texto`, `bBiblia` e `Rotulo`, que é a etiqueta a mostrar ao lado. O importador `importar-tabelas.py` ainda não rodou no editor. | Importar e ler essas tabelas nas telas. Os textos que estão no código Swift ([Anexo B](#anexo-b--textos-do-código-com-arquivo-e-linha)) não entram nelas, só os de `ios/Dados`. |
| Jogar | `unreal/ferramentas/jogar.py` abre Cafarnaum com o personagem de exemplo do motor, sem interface e sem som do jogo. | Trocar pelas regras do jogo. |
| Arquivos | `unreal/ferramentas/juntar-dados.mjs` junta em uma pasta todos os recursos do app, com os mesmos nomes, inclusive os áudios. A lista vem de [`ios/tools/gerar-projeto.mjs`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/tools/gerar-projeto.mjs). | Importar os áudios e as seis imagens da bolsa. |

As decisões de interface e de som já estão separadas do desenho. [`App/GameModel.swift:592`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/GameModel.swift#L592) monta um `HUDState` por quadro, e [`G/Sound/Soundscape.swift:73`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Sound/Soundscape.swift#L73) devolve os sons do quadro. O caminho mais curto é usar essas mesmas decisões pela ponte e refazer só o desenho e a reprodução. (sugestão)

## 2. Regras fixas que valem nesta parte

1. Toda citação é literal e leva a etiqueta **"Bíblia Livre · referência"**. [`G/Episodes/Passage.swift:15-16`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/Passage.swift#L15-L16) recusa um trecho que não esteja, letra por letra, no versículo guardado. A mesma verificação deve rodar na importação para o Unreal.
2. Toda fala ou texto criado leva a etiqueta **"Narrativa do jogo"**. Isso vale também para as vozes curtas da rua.
3. A Bíblia orienta e nunca tranca o mundo. Nenhuma tela exige leitura para continuar, e todas as missões ficam abertas desde o primeiro dia ([`App/MissionsView.swift:4`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/MissionsView.swift#L4)).
4. Deus nunca é personagem. Nenhum texto tem Deus como falante, e nenhum som representa a voz de Deus.
5. Não há parede invisível. Quando o lugar não pode ser alcançado, o jogo diz por quê em um texto.
6. Não há teleporte para socorrer o jogador. **O app de hoje ainda tem um botão que contraria esta regra** ([seção 30](#30-conflitos-e-faltas), item 1).
7. Não há gente feita de formas simples. A interface usa ícones, nunca bonecos, no lugar de alguém que falta.
8. Jesus aparece ereto e em postura de comando em toda imagem da interface, com rosto original. Só há adultos.
9. Fora do jogo as cores são marfim, bordô e dourado. Durante o jogo vale a paleta própria da [seção 4.2](#42-durante-o-jogo-appthemeswift10).

## 3. Conversão de medidas

### 3.1 Mundo

O jogo usa metros, com x para o leste, z para o sul e y para cima. O rumo 0 é o norte (menos z) e cresce no sentido do relógio.

| Do jogo | Para o Unreal | Onde está |
| --- | --- | --- |
| ponto (x, y, z) em metros | X = x·100, Y = z·100, Z = y·100, em centímetros | `unreal/ferramentas/mapa.py:23` (`lugar`), `filme.py:236`, `Placings.cpp:20` |
| rotação (x, y, z, w) | (−x, −z, −y, w) | `Placings.cpp` |
| escala (sx, sy, sz) | (sx, sz, sy) | `Placings.cpp` |
| rumo h, em graus | yaw = h + `frente` do modelo; `frente` é 180 para malha que olha para +z e 0 para malha que olha para −z | `filme.py:236` |
| rumo h para um ator cuja frente é o eixo +X | yaw = h − 90 | calculado a partir das linhas acima |
| distância ou raio em metros | ·100 | `Placings.cpp:80`, `mapa.py:129` |

`importar.py` entrega os GLB (metros, y para cima) ao Interchange, que chega ao mesmo resultado. As fórmulas explícitas são as dos arquivos citados.

Exemplos desta parte (calculados): o nome "Mar da Galileia" fica em (1405,4; 8150) no plano x, z ([`G/Game/ReliefMap.swift:160`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/ReliefMap.swift#L160)), que vira X = 140.540, Y = 815.000. O raio de um grupo de pássaros, 48 m, vira 4.800. O ouvido, 1,55 m acima dos pés, vira Z dos pés + 155.

### 3.2 Direção na interface e no som

* Uma seta da interface usa o ângulo relativo à câmera, em passos de 5 graus ([`App/GameModel.swift:735`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/GameModel.swift#L735)).
* No radar e no mapa o norte fica sempre para cima. A seta do herói gira pelo rumo dele.
* O lado do som sai de `pan = (dx·cos(yaw) + dz·sin(yaw)) / max(1, distância)`, com o yaw da câmera do jogo. No Unreal, com `R` o vetor à direita da câmera, o mesmo valor é `dot(alvo − ouvido, R) / max(100 cm, distância)`. (calculado)

### 3.3 Pontos da tela

As medidas de interface estão em pontos do iPhone. O jogo foi conferido em 390 × 844 em pé e com o aparelho deitado. No UMG, 1 ponto pode ser 1 unidade Slate quando a menor dimensão da tela tem 390. Uma curva de DPI faz isso: escala = menor dimensão em pixels ÷ 390. (sugestão)

Todas as posições são medidas dentro da **área segura**. No Unreal ela vem do `SafeZone`. O radar, os botões e as faixas ficam dentro dela; o véu preto, o mundo e o filme ocupam a tela inteira.

## 4. Cores, letras e peças

### 4.1 Fora do jogo: marfim, bordô e dourado ([`App/Theme.swift:5-8`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Theme.swift#L5-L8))

| Nome no código | Cor (sRGB) | Uso |
| --- | --- | --- |
| `ground` | #F7F0E5 | fundo de toda página |
| `surface` | #FFFBF3 | cartões e painéis |
| `raised` | #EEE3D5 | botão secundário, barra de abas, fundo do mapa |
| `line` | #D9C3B7 | contorno de painel |
| `ink` | #361B28 | títulos |
| `secondary` | #513836 | texto corrido |
| `muted` | #674B42 | notas |
| `action` | #4B1E31 | bordô: botão principal, aba escolhida, rota |
| `onAction` | #F8E6BC | texto sobre o bordô |
| `accent` | #784B25 | olho de painel, casas do mapa |
| `gold` | #C3A36A | linhas e contornos dourados |
| `danger` | #8E2A22 | erro e aviso de gravação |

### 4.2 Durante o jogo ([`App/Theme.swift:10`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Theme.swift#L10))

| Nome | Cor | Uso |
| --- | --- | --- |
| `playGold` | #FFCF73 | número da missão, distância, referência, contornos |
| `playBox` | #14100D com 82 % | caixa do objetivo e das escolhas |
| branco | #FFFFFF | texto corrente |
| preto | 45 a 55 % conforme a peça | fundo de aviso e de legenda |

As cores estão em sRGB. No Unreal, converta com `FColor` para `FLinearColor`; não copie os números hexadecimais como valores lineares.

### 4.3 Efeitos de leitura sobre o mundo

| Efeito | Valor | Onde |
| --- | --- | --- |
| `outlined` | duas sombras pretas: 95 % com raio 0,7; 85 % com raio 2,2 e 1 ponto abaixo | [`Theme.swift:19-21`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Theme.swift#L19-L21) |
| `veiled` | mancha elíptica preta atrás do texto: força no centro, 0,62 da força a 55 % do raio, zero na borda; passa 26 pontos além do texto; força padrão 0,5 | [`Theme.swift:24-29`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Theme.swift#L24-L29) |

O contraste medido nas fotos dos testes é de pelo menos 4,5 : 1 ([`ios/TESTFLIGHT.md`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/TESTFLIGHT.md)). A versão do Unreal deve ser medida do mesmo jeito, ao meio-dia sobre areia e sobre água, que são os casos mais claros.

### 4.4 Letras

O código pede estilos do sistema, não nomes de fonte: serifa para títulos e textos bíblicos de página, sem serifa para comandos, largura fixa para números, referências e coordenadas. Os tamanhos abaixo são os do iOS na letra padrão; eles não estão escritos no código.

| Estilo | Pontos | Uso principal |
| --- | --- | --- |
| largeTitle | 34 | nome da passagem na abertura da missão |
| title | 28 | título de cartão, de página e hora da noite |
| title2 / title3 | 22 / 20 | objetivo na Jornada / versículo sobre o mundo |
| headline / body | 17 | objetivo da missão, botão principal / legenda |
| callout / subheadline | 16 / 15 | texto de página / botão secundário |
| footnote / caption / caption2 | 13 / 12 / 11 | dica, aviso / etiqueta / texto de botão redondo |

As fontes e os ícones do sistema da Apple têm licença só para aparelhos dela. Para o Unreal em PC são necessárias três famílias livres (serifa, sem serifa, largura fixa) com todos os acentos do português, e um conjunto próprio de ícones para os símbolos citados nas seções 8, 9 e 12. (sugestão)

### 4.5 Peças que se repetem

| Peça | Medidas | Onde |
| --- | --- | --- |
| Botão principal | largura toda, altura mínima 50, canto 12, headline, `onAction` sobre `action`; pressionado 82 % | [`Theme.swift:37-45`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Theme.swift#L37-L45) |
| Botão secundário | altura mínima 44, canto 12, subheadline seminegrito, `action` sobre `raised`; pressionado 60 % | [`Theme.swift:47-55`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Theme.swift#L47-L55) |
| Cartão | largura até 420, canto 20, contorno dourado 60 %, margem externa 20, interna 24, espaço 14; rola só quando é mais alto que a tela | [`Theme.swift:58-85`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Theme.swift#L58-L85) |
| Painel do menu | canto 16, contorno `line`, interno 16, espaço 8, alinhado à esquerda | [`App/MenuView.swift:83-92`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/MenuView.swift#L83-L92) |
| Olho de painel | caption2 negrito, maiúsculas, espaço entre letras 0,8, `accent` | [`MenuView.swift:94-98`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/MenuView.swift#L94-L98) |
| Botão redondo | 82 × 82, bordô 78 %, contorno dourado 80 %, ícone e até 2 linhas que encolhem até 70 % | [`App/HUDView.swift:206-225`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/HUDView.swift#L206-L225) |
| Botão de menu | círculo de 44, três traços | [`HUDView.swift:254-261`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/HUDView.swift#L254-L261) |

## 5. Posições na tela (`PanelLayout`, [`G/Game/ReliefMap.swift:186-260`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/ReliefMap.swift#L186-L260))

A tela e o teste leem os mesmos números. No Unreal, mantenha uma única função que devolva as caixas, em vez de âncoras soltas em cada widget. (sugestão)

### 5.1 Constantes

| Valor | Pontos | Nome | Linha |
| --- | --- | --- | --- |
| margem | 16 | `margin` | 191 |
| botão redondo | 82 | `button` | 191 |
| espaço entre botões | 14 | `gap` | 191 |
| botão pequeno | 44 | `small` | 191 |
| elevação dos botões | 40 | `lift` | 191 |
| centro do analógico, desde o canto inferior esquerdo | 88 à direita, 96 acima | `stick` | 193 |
| barra de progresso | 6 de espaço, 5 de altura | `bar` | 195 |
| botão do ritmo | 52 de largura | `haste` | 196 |
| espaço curto | 8 | `near` | 196 |
| palavras ao lado do radar | 134 × 52 | `wordsWidth`, `wordsHeight` | 197 |
| lado do radar | deitado 104; em pé `largura − 32 − 82 − 10 − 134 − 3`, entre 96 e 132, arredondado para baixo | `side` | 206 |
| base do radar, em pé | 96 + 56 + 8 = 160 acima do pé | `below` | 210 |
| recuo do radar, deitado | 16 + 44 + 8 + 52 + 8 = 128 da borda direita | `beside` | 212 |
| largura da faixa da missão | em pé `largura − 32 − 44 − 8`, menos 60 quando há botão de ritmo; deitado até 330 | `bannerWidth` | 217 |
| botão de gestos | 60, à esquerda do botão de pular | `gesture` | 243 |
| leque de gestos | 6 caixas, 3 × 2, até 76 cada uma, espaço 8 | `fan` | 248 |

### 5.2 Resultado em duas telas (calculado)

Área segura usada na conta: 390 × 763 em pé e 750 × 369 deitado. Cada caixa é x, y, largura, altura, a partir do canto superior esquerdo da área segura.

| Peça | Em pé | Deitado |
| --- | --- | --- |
| Radar | 16, 463, 129, 129 | 518, 16, 104, 104 |
| Barra de progresso | 16, 598, 129, 5 | 518, 126, 104, 5 |
| Lugar e coordenadas | 155, 512, 134, 52 | 374, 68, 134, 52 |
| Anel do analógico | 32, 611, 112, 112 | 32, 217, 112, 112 |
| Pular | 292, 625, 82, 82 | 652, 231, 82, 82 |
| Trocar ação | 256, 567, 118, 44 | 616, 173, 118, 44 |
| Ação | 292, 471, 82, 82 | 652, 77, 82, 82 |
| Menu | 330, 16, 44, 44 | 690, 16, 44, 44 |
| Ritmo da viagem | 270, 16, 52, 44 | 630, 16, 52, 44 |
| Gestos | 218, 647, 60, 60 | 578, 253, 60, 60 |
| Leque, primeira linha | 16, 531; caixas de 72 | 326, 237; caixas de 76 |
| Leque, segunda linha | 16, 451 | 326, 153 |
| Faixa da missão | 306 de largura | 330 de largura |

Em pé, o leque ocupa o lugar do radar, que some enquanto o leque está aberto. Deitado, o radar vai para o alto, ao lado do menu, e as legendas ficam entre o analógico e os botões: recuo 134 à esquerda e `speechEnd` à direita ([`HUDView.swift:51`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/HUDView.swift#L51)).

### 5.3 Toque

| Regra | Valor | Onde |
| --- | --- | --- |
| Área de andar | toque com x < 45 % da largura e y > 35 % da altura | [`App/GameView.swift:60`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/GameView.swift#L60) |
| Área de olhar | qualquer outro toque; um dedo por vez | [`GameView.swift:65`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/GameView.swift#L65) |
| Analógico | raio 56; o centro vai ao dedo se ele cair além de 1,6 × raio = 89,6; corre a partir de 95 % do raio | [`G/Joystick.swift:20-35`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Joystick.swift#L20-L35) |
| Câmera | 0,0042 rad por ponto para os lados, 0,003 para cima e para baixo, × 1,6 × sensibilidade ÷ 100; inclinação de −0,25 a 0,85 rad | [`G/Game/Framing.swift:12-26`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/Framing.swift#L12-L26) |
| Tocar no mundo | fecha o leque de gestos | [`GameView.swift:57`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/GameView.swift#L57) |

Desenho do analógico ([`HUDView.swift:279-295`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/HUDView.swift#L279-L295)): anel de 2 pontos, branco 35 % em repouso e 70 % em uso; botão de 48, branco 25 % e 60 %.

Teclado, mouse e controle de jogo: não encontrado no código do app. [`ios/MAPA-MODULOS.md:69`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/MAPA-MODULOS.md#L69) cita um arquivo de controle, mas ele não existe.

## 6. Telas e ordem das camadas ([`App/GrandTestamentApp.swift:52-79`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/GrandTestamentApp.swift#L52-L79))

De baixo para cima: mundo → analógico e interface do jogo → cartão inicial → fim do episódio → fim da missão → menu → filme de abertura. O Templo substitui tudo quando está aberto.

| Estado | O que aparece | Texto |
| --- | --- | --- |
| Carregando | giro e texto sobre marfim | "Preparando Cafarnaum…" |
| Falha | cartão | título "O jogo não abriu", subtítulo "Nada foi perdido.", mensagem em `danger`, botão "Tentar novamente" |
| Início | cartão sobre o mundo | ver abaixo |
| Jogando | analógico e interface; somem com o menu, a abertura ou a chegada | [seção 7](#7-interface-durante-o-jogo-apphudviewswift) |
| Chegando do céu | só o botão "Pular" | [seção 14](#14-abertura-chegada-noite-e-fim) |
| Menu aberto | página cheia; o mundo para | [seção 12](#12-menu-appmenuviewswift) |

**Cartão inicial** ([`GrandTestamentApp.swift:81-95`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/GrandTestamentApp.swift#L81-L95)). Título e subtítulo são o nome e a referência do primeiro episódio.

| Peça | Primeira vez | Com jogo salvo | Episódio já vivido |
| --- | --- | --- | --- |
| Texto | "Desça até o lago, em Cafarnaum. O lado esquerdo da tela anda; o direito olha em volta." | igual | "Você já viveu este episódio. A vila, os ofícios e os lugares da região continuam abertos." |
| Botão principal | "Começar" | "Continuar" | "Explorar a região" |
| Segundo botão | não há | "Começar do zero" | "Jogar de novo" |
| Exploração | "Explorar a Galileia" (ou "Explorar Cafarnaum" sem a região) | se há visita salva: "Retomar exploração" e "Explorar a partir da praça" | igual |
| Missões | "Escolher uma missão" | igual | igual |
| Rodapé | "Texto bíblico: Bíblia Livre (BLIVRE), CC BY 4.0 BR." | igual | igual |

"Desça até o lago, em Cafarnaum. O lado esquerdo…" descreve toque. Com teclado ou controle, a segunda frase precisa mudar; o texto novo depende de aprovação da direção do projeto.

Comportamento do app ([`GrandTestamentApp.swift:14-23`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/GrandTestamentApp.swift#L14-L23)): sem barra de status, gestos do sistema adiados nas bordas, tela sempre acesa enquanto se joga. Ao voltar depois de mais de 5 s fora, o menu abre ([`GameModel.swift:948`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/GameModel.swift#L948)). O jogo grava a cada 10 s e ao concluir uma missão ([`GameModel.swift:538`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/GameModel.swift#L538)).

## 7. Interface durante o jogo (`App/HUDView.swift`)

A coluna do alto tem margem 16 e espaço 8. A ordem é fixa; cada peça só existe quando tem texto.

| Ordem | Peça | Conteúdo e aparência | Linha |
| --- | --- | --- | --- |
| 1 | Faixa da missão | ver 7.1; sem objetivo, fica um vão de 44 para o menu | 23-29 |
| 2 | Nome da passagem | ver 7.2 | 30 |
| 3 | Lugar encontrado | "Lugar encontrado" e o nome em serifa; bordô 90 %, canto 14, contorno dourado; fica 6 s ([`G/Story/Story.swift:75`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Story/Story.swift#L75)) | 82-91 |
| 4 | Narrativa | legenda com a etiqueta "Narrativa do jogo" | 32 |
| 5 | Casa e bolsa | ver 7.3 | 113-131 |
| 6 | Aviso | cápsula preta 45 %, footnote | 34-38 |
| 7 | Gravação falhou | "O progresso não está sendo salvo neste aparelho." em cápsula `danger` 90 %; fica enquanto durar a falha | 39-43 |
| 8 | vão que cresce | separa o alto do pé | 49 |
| 9 | Fala | versículo ou fala de alguém ([seção 16](#16-legendas-e-tempo-de-leitura)) | 67-70 |
| 10 | Medidas | só em versão de teste | 53 |

A coluna não recebe toques. Em pé, ela termina acima do radar (`reserve`, linha 216 de `ReliefMap.swift`).

### 7.1 Faixa da missão ([`App/MissionBanner.swift:55-123`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/MissionBanner.swift#L55-L123))

| Linha | Texto | Aparência |
| --- | --- | --- |
| Número | "MISSÃO N DE M" ou "TÍTULO · N DE M"; em outra atividade, o nome dela | largura fixa, caption negrito, maiúsculas, espaço 1, `playGold` |
| Objetivo | o objetivo do passo em maiúsculas | headline, até 3 linhas, encolhe até 80 %; barra dourada de 3 à esquerda; `playBox`, canto 5; losango, ou marca de feito com contorno `playGold` de 1,5 |
| Discípulos | "DISCÍPULOS" e um círculo de 10 por pessoa; cheio quando ela o acompanha | muda em 0,35 s |
| Distância | seta e "N m" | largura fixa, footnote negrito, `playGold` |
| Dica | texto de ajuda do passo | footnote média |
| Marca do mapa | "nome · N m" com alfinete e seta | caption seminegrito |

O progresso da missão é `número da missão + 0,96 × (1 − distância ÷ maior distância)`, e chega a 1 na fala final (linhas 33-36). Sem fala final, a marca de feito fica 1,8 s (linha 30).

### 7.2 Nome da passagem ([`MissionBanner.swift:126-142`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/MissionBanner.swift#L126-L142))

Aparece por 4,6 s ao começar ou retomar (linha 10). Título em largeTitle pesado e maiúsculas, traço dourado de 48 × 3 e referência em largura fixa. Enquanto está na tela, a narrativa e as falas esperam. Entra e sai em 0,5 s.

### 7.3 Casa e bolsa ([`GameModel.swift:746-766`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/GameModel.swift#L746-L766))

Aparece dentro de uma casa, durante um trabalho, perto de algo da vila ou com um jarro para entregar.

* Linha 1: "lugar · hora do dia · N moeda(s)". Sem casa, o lugar é "Cafarnaum".
* Linha 2: "Grãos N   Água N   Farinha N   Pão N", e "Figos N" quando há figos.
* Linha 3, com entrega: seta e "Entrega do jarro · N m".
* Barra de 180, dourada: "Moendo os grãos" (1,9 s) ou "Assando o pão" (3,8 s) ([`G/Household.swift:26`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Household.swift#L26)).

Nomes da hora ([`G/Home/DayClock.swift:42-52`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/DayClock.swift#L42-L52)): Madrugada até 4,8 h; Amanhecer até 6,8; Manhã até 11,5; Meio-dia até 13; Tarde até 17,2; Entardecer até 19,2; Noite depois.

### 7.4 Canto superior direito

Botão de menu, sempre. Botão "4×" ou "1×" quando a viagem longa pode ser acelerada: cápsula 52 × 44, bordô 85 % no passo normal e dourada 85 % quando acelerada ([`HUDView.swift:96-103`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/HUDView.swift#L96-L103)).

### 7.5 Pé da tela, à direita ([`HUDView.swift:160-185`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/HUDView.swift#L160-L185))

De cima para baixo: lista de escolhas, botão de ação, "Trocar ação", botão de pular.

* **Escolhas** ([`App/MissionsView.swift:85-103`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/MissionsView.swift#L85-L103)): coluna de até 260, altura mínima 46, `playBox`, canto 12, contorno `playGold` 90 %. Enquanto há escolhas, o botão de gestos some.
* **Ação**: age quando o dedo encosta, não quando sai, porque segurar serve para arremessar o que ele carrega (linhas 263-276). Pressionado fica com 75 %.
* **Pular**: o texto é "Pular", "Nadar" ou "Subir"; sentado no chão pelo gesto é "Levantar", montado no jumento é "Frear". No barco é "Nadar" ao lado de uma borda livre e "Pular" no resto do convés. Sem texto, o botão some: na introdução, com as mãos ocupadas, escalando, subindo a um telhado, montando e no barco em que não pode saltar ([`G/Game/Movement.swift:304-314`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/Movement.swift#L304-L314)).

### 7.6 Quem manda na faixa

Várias coisas querem escrever a mesma faixa. A última da lista vence ([`GameModel.swift:592-664`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/GameModel.swift#L592-L664)): missão do episódio → história e exploração → frase solta de episódio → barco → favor no lago → o que ele faz com as mãos (poço, jumento, guia, telhado). Para o versículo, a ordem é: fala da missão, depois fala da história, depois versículo de um gesto.

## 8. Botão de ação

Existe um só botão. O jogo escolhe o que ele faz e mostra o nome da ação. "Trocar ação" passa para a próxima possibilidade ([`G/Game/Actions.swift:129-135`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/Actions.swift#L129-L135)). A ordem das possibilidades é: cena da missão, passos do próprio gesto, o que está em volta, cena final, despedida ([`Actions.swift:146-153`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/Actions.swift#L146-L153)). No poço, na cama, com um animal e no telhado só valem as ações dessa atividade.

Símbolos ([`GameModel.swift:667-723`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/GameModel.swift#L667-L723)). O nome é o do conjunto da Apple; a coluna do meio diz o que desenhar.

| Ação | Desenho | Símbolo |
| --- | --- | --- |
| chamar, pedir passagem, cumprimentar, despedir | mão que acena | hand.wave.fill |
| conversar, pedir ou agradecer no poço | balão de fala | bubble.left.fill |
| porta | porta com mão | door.left.hand.open |
| presente | caixa com laço | gift.fill |
| água | gota | drop.fill |
| forno, lamparina | chama | flame.fill |
| grão, moinho, pegar, varrer | mão que toca | hand.tap.fill |
| banca, rota, cesto | cesto | basket.fill |
| ensinar | balão com texto | text.bubble.fill |
| próximo versículo, seguir viagem | avançar | forward.fill |
| encerrar | quadrado | stop.fill |
| rede | peixe | fish.fill |
| favor do pescador: pegar o cesto / o resto | cesto / balão de fala | basket.fill / bubble.left.fill |
| guincho do porto: içar ou baixar a carga | setas para cima e para baixo | arrow.up.arrow.down |
| pedra na água | círculo pontilhado | circle.dotted |
| sentar / deitar / levantar | cadeira / cama / pessoa em pé | chair.fill / bed.double.fill / figure.stand |
| esteira | lua | moon.fill |
| pôr na mesa ou no chão / soltar / arremessar | seta para a base / mão / seta para o alto | arrow.down.to.line / hand.raised.fill / arrow.up.forward |
| falta espaço, esperar | exclamação | exclamationmark |
| barco: subir, pedir ou devolver / voltar ou desistir / parar / concluir a manobra / nadar / convés | barco / seta de volta / pausa / avançar / nadador / pessoa que anda | sailboat.fill / arrow.uturn.backward / pause.fill / forward.fill / figure.pool.swim / figure.walk |
| cancelar, soltar a corda | xis | xmark |
| poço: chegar e trabalhar / puxar a corda | pessoa que anda / seta para cima | figure.walk / arrow.up |
| telhado: subir / descer / virar / atravessar | setas | arrow.up.to.line / arrow.down.to.line / arrow.uturn.backward / arrow.right |
| animal: grão / água / chamar / descer / carinho, montar e o resto | folha / gota / som / seta para a base / mão | leaf.fill / drop.fill / speaker.wave.2.fill / arrow.down.to.line / hand.raised.fill |
| objeto na mão, ou nada | mão que toca | hand.tap.fill |
| cena de missão | o símbolo vem do passo; sem ele, mão erguida | hand.raised.fill |

Todos os nomes de ação, com arquivo e linha, estão no [Anexo B](#anexo-b--textos-do-código-com-arquivo-e-linha).

## 9. Gestos ([`G/Game/FreeGestures.swift:12-41`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/FreeGestures.swift#L12-L41), [`HUDView.swift:134-158`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/HUDView.swift#L134-L158))

O botão mostra "Gestos" (figura de braços abertos) ou "Fechar" (xis). O leque tem seis caixas; as três primeiras ficam na linha mais perto do polegar.

![Linha do tempo de seis gestos: orar, abençoar, sentar-se, ensinar, repartir o pão e chamar. Cada um mostra quantos segundos leva para entrar, quanto fica, quanto leva para sair e o que as pessoas da rua fazem.](../imagens/pranchas/tec-gestos.png)

*Os seis gestos, segundo a segundo, e o que a rua faz.*

| Ordem | Nome | Símbolo | Entrar, manter, sair (s) |
| --- | --- | --- | --- |
| 1 | Orar | hands.sparkles.fill | 1,3 / até o jogador parar / 0,9 |
| 2 | Abençoar | hand.raised.fill | 0,75 / 2,9 / 0,9 |
| 3 | Sentar-se | chair.fill | 1,5 / até o jogador pedir de novo, tocar "Levantar" ou andar / 1,2 ([`:116`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/FreeGestures.swift#L116), [`:263-277`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/FreeGestures.swift#L263-L277)) |
| 4 | Ensinar | text.bubble.fill | 0,85 / até o último versículo / 0,9 |
| 5 | Repartir o pão | takeoutbag.and.cup.and.straw.fill | 0,85 / até todos receberem / 0,9 |
| 6 | Chamar | hand.wave.fill | 0,7 / 1,9 / 0,8 |

Os tempos estão nas linhas 34-41, menos os de sentar, que estão na linha 116. Se o último passo dele não termina em 1,6 s, ele desiste de sentar ([`:266-269`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/FreeGestures.swift#L266-L269)). A oração dura até ele fazer outra coisa, o ensino até o último versículo e o pão até todos receberem.

Aparência da caixa: canto 18, bordô 88 %, contorno dourado 90 %. Quando o gesto não pode ser feito agora, a caixa fica pálida (conteúdo 55 %, fundo 42 %, contorno 35 %), **continua tocável** e o toque mostra o motivo como aviso por `max(2,6; 0,8 × tempo de leitura)` segundos ([`FreeGestures.swift:205`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/FreeGestures.swift#L205)). Um gesto em curso troca o símbolo por um xis.

O botão some na introdução, dormindo, no fim do episódio e enquanto há escolhas ([`GameModel.swift:725`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/GameModel.swift#L725)).

Os motivos de recusa ([`FreeGestures.swift:153-196`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/FreeGestures.swift#L153-L196) e [`StreetGestures.swift:57-65`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/StreetGestures.swift#L57-L65)) e as respostas das pessoas estão no [Anexo B](#anexo-b--textos-do-código-com-arquivo-e-linha).

**Depois do commit de referência.** No commit `5d18535`, do mesmo ramo, Sentar-se já não está no leque (`FreeGesture.offered`), porque de frente a túnica mostra buracos sobre as canelas: o jogador encontra cinco gestos. Nele as legendas também acabam acima do leque aberto, e os nomes só quebram entre palavras. Faça o leque do Unreal com cinco gestos até a túnica fechar ali.

## 10. Radar (`App/MiniMap.swift`)

Quadrado de canto 5 com contorno preto 80 % de 2 pontos. O norte fica para cima, com uma placa "N" de 13 × 13 no canto superior direito. Tocar nele abre a página Mapa. As letras têm tamanho fixo.

| Item | Desenho | Linha |
| --- | --- | --- |
| Área mostrada | janela de 18.000 m; o centro fica parado até o herói estar a mais de 5.400 m dele (0,3 da janela) e então muda, em múltiplos de 240 m | [`ReliefMap.swift:7-33`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/ReliefMap.swift#L7-L33) |
| Rota | pontilhado 1-3, 1,6 de espessura, bordô; só acima de 1.200 m | 49-53 |
| Área de procura | círculo `playGold` 35 %, raio mínimo 6 | 54-58 |
| Alguém precisa de ajuda | losango de 4 `onAction`, só dentro da imagem | 59-67 |
| Marca do jogador / objetivo | anel branco / anel `playGold`, raio 3,6; a menos de 9 pontos do herói vira anel de 9,5 em volta dele | 68-75 |
| Herói | seta branca de contorno preto | 76-81 |
| Fora da imagem | a marca fica presa a 6 pontos da borda | 106 |
| Cidade / terra ou água | serifa itálica 8 com quadrado de 3 / maiúsculas 6,5 | 132-147 |

Ao lado, sem fundo e com contorno de leitura: lugar em maiúsculas (14, negrito), coordenadas "≈ 32,88° N · 35,58° L" (11, `playGold`) e referência da passagem (11). O lugar é o nome do lago perto de Cafarnaum ou sobre a água; senão a cidade a menos de 900 m; senão o nome da terra ([`MissionBanner.swift:47-51`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/MissionBanner.swift#L47-L51)).

Coordenadas ([`ReliefMap.swift:167-183`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/ReliefMap.swift#L167-L183)): projeção de Mercator com origem em 32,881111° N, 35,575° L e raio 6.378.137 m.

Abaixo, a barra de progresso: um pedaço por passo, espaço 3, altura 5, preto 60 % e `playGold`.

### 10.1 Imagem do relevo (`ReliefMap.swift`)

Imagem quadrada de 768 pixels, ou 1.280 com a terra mais larga (linha 18). Sol do noroeste, relevo exagerado 3,2 vezes, seno do sol 0,66 (linha 116). Só entram estradas de 3 m ou mais.

| Cor | RGB |
| --- | --- |
| terra baixa / alta | 206, 187, 147 / 182, 159, 116 |
| estrada | 116, 74, 46 |
| água funda / rasa | 108, 139, 153 / 124, 155, 166 |
| linha da margem | 50, 66, 73 |

No Unreal, gere essa imagem uma vez no preparo e importe como textura. (sugestão)

## 11. Mapa grande (`App/MapView.swift`)

Em pé, o mapa fica em cima e os comandos embaixo. Deitado, os comandos vão para uma coluna de 270 à direita. O quadro tem canto 16 e contorno dourado 70 %. O mundo está parado.

### 11.1 Uso

| Gesto | Efeito | Valor |
| --- | --- | --- |
| arrastar um dedo | move | começa com 6 pontos |
| pinça | aproxima no ponto tocado | de 1 vez até max(8, tamanho ÷ 12) |
| tocar | marca um destino | toda casa e banca a partir de 1 ponto por metro; barco com raio 22 pontos ([`GameModel.swift:858`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/GameModel.swift#L858)) |

Ao abrir, o mapa enquadra o herói e a marca. Sem marca, mostra 117 m de rua em volta dele ([`G/Story/VillageMap.swift:108`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Story/VillageMap.swift#L108)).

### 11.2 Camadas (ppm = pontos por metro)

| Ordem | Camada | Regra |
| --- | --- | --- |
| 1 | relevo ou imagem fina da vila (`public/world/radar.png`) | a imagem fina só quando toda a vista está dentro da vila (linha 76) |
| 2 | estradas | borda `ink` 45 %, miolo `onAction`; abaixo de 0,14 ppm só as de 3 m ou mais |
| 3 | caminhos da vila | ppm > 0,3 |
| 4 | casas | `accent`; contorno a partir de 1 ppm |
| 5 | bancas | `gold`, a partir de 1 ppm |
| 6 | lugares encontrados | círculo bordô de 8, ppm > 0,3 |
| 7 | barcos, portos, missões, cidades | formas da tabela seguinte |
| 8 | nomes em placas | bordô 92 %, canto 9, texto `onAction`; casa e missão ppm > 0,3, cidades < 0,55, terras < 0,2 |
| 9 | caminho a pé | `onAction` de 6 sob bordô de 3,4 |
| 10 | rota, área, objetivo, marca, herói | como no radar, 1,2 vez maior |

| Marca | Forma | Cor |
| --- | --- | --- |
| barco que ele pode guiar | casco com vela, 18 de largura | `onAction` |
| embarque, cais, porto | quadrado de 12, canto 3 | `onAction` |
| missão | losango de raio 8 | `gold` |
| alguém precisa de ajuda | losango de raio 6,5 | `onAction` |
| pescador | círculo de 12 | `gold` |
| montaria, cidade | círculo de 12 | `onAction` |
| casa dele | casa de 18 × 18 | `gold` |

Todas têm contorno bordô de 1,5. As placas procuram lugar livre em oito posições, a 9 e a 24 pontos da marca, e pagam 40 mais a área coberta quando cobrem outra (`G/Game/MapTags.swift`).

### 11.3 Textos

| Situação | Texto | Linha |
| --- | --- | --- |
| sem marca | "Toque numa casa, numa banca ou em terra firme para marcar um destino." | 258 |
| procurando caminho | "nome · distância em linha reta. Procurando o caminho a pé…" | 254 |
| caminho achado | "nome · distância a pé. nota" | 255 |
| nota comum | "A seta do jogo aponta para lá." | 252 |
| lugar recusado | "Sem acesso aqui. Toque em terra firme ou em uma entrada." | 302 |
| nota de missão vivida | "referência · vivida. Vá até lá e comece, ou escolha em Missões." | [`G/Episodes/MissionList.swift:55`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/MissionList.swift#L55) |
| alguém precisa de ajuda | "Alguém precisa de cuidado ali." | [`MissionList.swift:56`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/MissionList.swift#L56) |

Distâncias abaixo de 1.000 m aparecem como "N m"; acima, como "N,N km".

Botões: "Onde estou", "Região", "Remover marca" (com marca), "Seguir" (principal, quando há caminho; ele anda sozinho até a marca e para quando o jogador move o analógico), "Viajar a Jerusalém" e "objetivo do favor · marcar rumo".

O mapa não impede lugar nenhum: recusar uma marca só quer dizer que não há chão onde pisar ali.

## 12. Menu (`App/MenuView.swift`)

Página cheia sobre `ground`, com o mundo parado. Cabeçalho com o nome da página em serifa e o botão "Voltar ao jogo" (bordô, canto 22). Traço dourado de 1 ponto. Conteúdo de até 620 de largura, margem 20. Barra de seis abas embaixo: `raised`, canto 16, aba escolhida em bordô com canto 12, altura mínima 50.

| Aba | Símbolo | Conteúdo |
| --- | --- | --- |
| Jornada | figure.walk | 12.1 |
| Missões | flag.fill | 12.2 |
| Mapa | map.fill | [seção 11](#11-mapa-grande-appmapviewswift) |
| Bíblia | book.fill | 12.3 |
| Ofícios | basket.fill | 12.4 |
| Ajustes | gearshape.fill | [seção 13](#13-ajustes-e-padrões-menuviewswift311-404-gamemodelswift160-186) |

O botão de menu do jogo abre sempre em Jornada. O radar abre em Mapa.

### 12.1 Jornada (linhas 100-175)

1. **Agora**: objetivo, orientação, "Abrir mapa", "Ler a passagem".
2. **Rota** (quando há): "Rota · etapa X de Y" ou "Rota entre as cidades", título, história com "Narrativa do jogo", "de → para · mercadoria · N moeda(s)", e "Começar a rota", "Pausar a rota" ou "Retomar a rota".
3. **Missões**: "N de M passagens vividas", "Ainda por viver: título · referência", "Ver todas as missões".
4. Três fatos: "N de M" lugares encontrados, jarros entregues, hora do dia em Cafarnaum.
5. **Lugares da região**: nome, origem e referência de cada lugar encontrado.
6. **Ficou preso?**: ver [seção 30](#30-conflitos-e-faltas), item 1.
7. "O progresso fica salvo neste aparelho." ou o aviso de falha.

### 12.2 Missões (`App/MissionsView.swift`)

* "X de Y vividas" e "Jogue na ordem que quiser. No mapa, cada losango dourado é o começo de uma delas."
* Missão em curso, em bordô: "AGORA", título, objetivo, "Continuar", "Deixar para depois".
* Um cartão por missão: título, "lugar · referência", estado ("Vivida" ou "N de M"), resumo e botões "Continuar", "Do começo", "Viver de novo" ou "Jogar". Contorno dourado quando vivida.
* Rodapé: "O jogo é inspirado nas passagens. O texto bíblico aparece com a etiqueta “Bíblia Livre” e a referência; o resto é “Narrativa do jogo”."

São 18 missões: Pescadores de gente (Marcos 1:16–20; o título vem de [`src/data/mc-pescadores.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/src/data/mc-pescadores.json)), as 16 de `ios/Dados/missoes/*.json` ([Anexo C](#anexo-c--missões-o-que-a-faixa-e-o-botão-dizem)) e o Templo (Mateus 21:12-13).

### 12.3 Bíblia (linhas 177-261)

Mostra a passagem do momento ("Próximo passo" ou "Passagem vivida"), os versículos, "No jogo: …", a ordem de leitura com "Você está aqui", "Vivida", "Antes desta passagem" e "Para ler", e os paralelos com "Também em: …". Declara que a ordem é editorial: "Roteiro de leitura do Bíblia Conectada: uma ordem editorial ampla, não uma cronologia histórica harmonizada." O episódio de Jerusalém tem o botão "Jogar episódio". Nada nesta página é obrigatório.

### 12.4 Ofícios (linhas 263-309)

**Bolsa** em três colunas, com as imagens `public/inventory/{coin,wheat,water,flour,bread,figs}.webp`, altura 58, 50 % quando a quantidade é zero. **Ofícios da vila**: "X de Y" e um cartão para cada um com progresso, dica ou resultado, "Marcar no mapa: …" e "Concluído". Os seis são: Do grão ao pão, Bichos do quintal, Da olaria à feira, Mãos de artesão, Pesca no cais, Luz na janela ([`G/Story/VillageTasks.swift:10-15`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Story/VillageTasks.swift#L10-L15)).

Limite da bolsa: 6 de grão, água, farinha e pão. Início: 2 grãos, 1 água, 1 moeda ([`G/Household.swift:12-18`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Household.swift#L12-L18)).

## 13. Ajustes e padrões ([`MenuView.swift:311-404`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/MenuView.swift#L311-L404), [`GameModel.swift:160-186`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/GameModel.swift#L160-L186))

| Ajuste | Valores | Padrão | Chave gravada |
| --- | --- | --- | --- |
| Som do jogo | ligado, desligado | ligado | `gta:ios:som` |
| Sensibilidade da câmera | 40 a 200 %, passo 5 | 100 | `gta:ios:camera` |
| O dia passa enquanto você joga | ligado, desligado | ligado | `gta:ios:dia` |
| Tempo em Cafarnaum | Muda sozinho, Tempo bom, Vento, Nublado, Chuva, Temporal | Muda sozinho (`""`) | `gta:ios:tempo` |
| Qualidade gráfica | Automática, Essencial, Alta, Ultra, Máxima | Automática (−1) | `gta:ios:qualidade` |
| Mostrar medidas | só em versão de teste | desligado | `gta:ios:medidas` |

Há ainda "Ver a abertura", "Ajuda e contato", "Privacidade" com "Política de privacidade", e "Créditos e licenças". Os textos de apoio estão no [Anexo B](#anexo-b--textos-do-código-com-arquivo-e-linha). O endereço de contato e o da política vêm das constantes `Support.mail` e `Support.privacyPolicy` ([`App/Credits.swift:5`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Credits.swift#L5), [`:7`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Credits.swift#L7)).

Não encontrado: volumes separados (som, vozes, natureza), tamanho de legenda, inversão da câmera, tamanho do analógico, modo canhoto, ajuste próprio de tremor da câmera, troca de teclas.

Os textos que falam de iPhone ("a chave de silêncio do iPhone", "backup do iPhone") precisam de versão própria em outro aparelho.

**Créditos** ([`App/Credits.swift:17-53`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Credits.swift#L17-L53)): oito blocos — Texto bíblico, Narrativa do jogo, Lugares e relevo, Moradores e vegetação, Movimento, Materiais e céus, Sons, O que é recriação — e a licença do Jolt Physics ([`ios/Dados/LICENSE-Jolt.txt`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/Dados/LICENSE-Jolt.txt)). No Unreal, a licença do Jolt só continua se o Jolt continuar; as de movimento, sons e texto bíblico continuam.

## 14. Abertura, chegada, noite e fim

### 14.1 Filme de abertura (`App/PrologueView.swift`, [`ios/Dados/abertura.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/Dados/abertura.json))

Arquivo `PrivateAssets/abertura.mp4`, 19.079.832 bytes, 55,7 s, vertical 9 : 16. Ele não está no Git. Em pé, ocupa a tela. Deitado, fica à esquerda com 62 de margem e a passagem ao lado. O filme toca sem som quando o som está desligado.

| De-até (s) | Texto | Referência |
| --- | --- | --- |
| 2,0-7,3 | "O povo que andava em trevas viu uma grande luz;" | Isaías 9:2 |
| 8,4-14,2 | "E deu à luz seu filho primogênito, e o envolveu em panos, e o deitou numa manjedoura;" | Lucas 2:7 |
| 15,2-21,5 | "Jesus crescia em sabedoria, em estatura, e em graça para com Deus e as pessoas." | Lucas 2:52 |
| 22,3-26,9 | "Jesus de Nazaré da Galileia veio, e foi batizado por João no Jordão." | Marcos 1:9 |
| 27,3-31,1 | "E assim que saiu da água, viu os céus se abrirem," | Marcos 1:10 |
| 32,2-38,8 | "Ele esteve ali no deserto quarenta dias, tentado por Satanás." | Marcos 1:13 |
| 40,5-44,7 | "Jesus veio para a Galileia, pregando o Evangelho do Reino de Deus," | Marcos 1:14 |
| 45,3-49,1 | "O tempo se cumpriu, e o Reino de Deus está perto;" | Marcos 1:15 |
| 50,1-54,1 | "E enquanto andava junto ao mar da Galileia," | Marcos 1:16 |

Passagem: serifa title3 branca, traço dourado de 34 × 1,5, "Bíblia Livre · referência" em `playGold`; em pé fica 118 acima do pé; troca em 0,6 s. Botão "Pular" no canto superior direito: cápsula preta 42 %, altura 44, recuo 8 do alto e 14 da direita.

Saída: 1 s, com o filme crescendo até 1,7 vez, só com o aparelho em pé, como quem cai pela nuvem ([`PrologueView.swift:116`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/PrologueView.swift#L116)); com movimento reduzido, só 0,6 s de transparência. Um filme parado por 6 s termina sozinho. Qualquer falha começa o jogo.

### 14.2 Chegada do céu ([`G/Game/SkyArrival.swift:5-9`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/SkyArrival.swift#L5-L9))

Dura 11,6 s e desce de 380 m (38.000 cm). No primeiro 1,1 s a câmera está dentro de uma nuvem branca e só afunda; a nuvem se abre de 0,7 a 2,7 s ([`:7`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/SkyArrival.swift#L7), [`:20`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/SkyArrival.swift#L20)). O filme acaba numa nuvem igual, e a emenda não se vê. "Pular" acelera oito vezes ([`:29`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/SkyArrival.swift#L29)). Com movimento reduzido ela não acontece. No fim, a interface e o analógico aparecem em 0,6 s ([`App/GrandTestamentApp.swift:59-69`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/GrandTestamentApp.swift#L59-L69)).

### 14.3 Noite (`App/NightView.swift`)

Enquanto ele dorme, só ficam a hora em serifa, um traço dourado de 40 × 2 e "Nº dia em Cafarnaum", a 34 do pé. Um véu preto cobre a passagem entre o quarto e o céu. Ao acordar: "Nº dia em Cafarnaum. A vila acordou.", por 7 s ([`G/Home/HomeDays.swift:62`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/HomeDays.swift#L62)).

### 14.4 Fim

| Tela | Conteúdo | Onde |
| --- | --- | --- |
| Fim do primeiro episódio | véu preto 50 %, marca de feito em círculo de 72, "MISSÃO CONCLUÍDA", título e referência, "Simão, André, Tiago e João deixaram as redes.", "Narrativa do jogo", "Continuar explorando", "Jogar de novo" | [`MissionBanner.swift:163-199`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/MissionBanner.swift#L163-L199) |
| Fim de missão | círculo de 62, título e referência, versículo, texto do fim com "Narrativa do jogo", "Próxima: título", "Continuar explorando", "Ver todas as missões" | [`MissionsView.swift:106-149`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/MissionsView.swift#L106-L149) |

## 15. Templo (`App/TempleView.swift`)

É uma região à parte, com interface mais simples: painel do objetivo no alto (até 270 de largura, preto 45 %, canto 14), menu, legenda, um botão de ação e "Recriação histórica · arte conceitual" no pé. Não há radar, gestos nem pular.

| Tela | Textos |
| --- | --- |
| Carregando | "Preparando o pátio…" |
| Início | título e referência; "Jerusalém · lugar"; "Ande à esquerda e arraste à direita para olhar. Toque na seta para localizar o objetivo."; "Passe pelo portão sul para entrar no pátio. A saída para a Galileia fica no portão leste."; "Entrar no Templo"; "Episódios" |
| Portão ou menu | "Você chegou à saída do Templo. A viagem leva de Jerusalém de volta à Galileia." ou "Você está em Jerusalém, na Judeia. A viagem de volta começa no portão leste."; "Ficar no Templo" ou "Continuar"; "Voltar à Galileia"; "Ver episódios"; "Ao sair antes da conclusão, você recomeça esta passagem na próxima visita." |
| Fim | Mateus 21:12 e 21:13; "Bíblia Livre (BLIVRE), CC BY 4.0 BR"; "O mesmo momento em …"; "Passagem concluída e salva neste aparelho." ou "Este aparelho não pôde salvar a conclusão."; "Voltar à Galileia"; "Jogar de novo"; "Episódios" |
| Falha | "O Templo não abriu", "Nada foi perdido.", "Voltar à Galileia" |

A seta do painel é um botão: tocar nela vira a câmera para o objetivo (linha 130). A câmera treme com o impacto das mesas, e não treme com movimento reduzido ([`App/TempleModel.swift:70`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/TempleModel.swift#L70)).

## 16. Legendas e tempo de leitura

### 16.1 Os três formatos

| Formato | Quando | Aparência |
| --- | --- | --- |
| Versículo (`Verse`, [`MissionBanner.swift:145-160`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/MissionBanner.swift#L145-L160)) | palavra literal da Bíblia | entre aspas curvas, title3 média branca, sem caixa, com contorno de leitura; embaixo "Bíblia Livre · referência" em largura fixa `playGold`; até 520 |
| Fala (`Caption`, [`HUDView.swift:189-204`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/HUDView.swift#L189-L204)) | alguém fala palavras criadas | "nome: texto" em serifa, caixa preta 55 %, canto 14; embaixo "Narrativa do jogo" em `onAction`; até 520 |
| Narrativa | o jogo conta | igual à fala, sem nome, na coluna do alto |

Um versículo tem prioridade sobre uma fala. As legendas aparecem sempre, também com o som desligado, e não há ajuste para escondê-las.

### 16.2 Tempo

`readingTime = 2,4 s + 0,055 s × número de caracteres UTF-16` ([`G/Missions.swift:53`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Missions.swift#L53)).

| Uso | Tempo | Onde |
| --- | --- | --- |
| fala da missão, de episódio, da rua, do ensino, do Templo | 1 × | [`Missions.swift:121`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Missions.swift#L121), [`Episodes/Passage.swift:55`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/Passage.swift#L55), [`Story/Teaching.swift:87`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Story/Teaching.swift#L87), [`Temple/TemplePlay.swift:121`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TemplePlay.swift#L121) |
| versículo dentro de um gesto | 1,15 × | [`Game/FreeGestures.swift:400`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/FreeGestures.swift#L400), [`Game/StreetGestures.swift:219`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/StreetGestures.swift#L219) |
| motivo de recusa | max(2,6; 0,8 ×) | [`FreeGestures.swift:205`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/FreeGestures.swift#L205) |
| agradecimento pelos figos | 4,1 s | [`Game/Actions.swift:118`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/Actions.swift#L118) |

### 16.3 Falas de um passo ([`G/Episodes/EpisodePlay.swift:225-271`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodePlay.swift#L225-L271))

1. As falas saem uma depois da outra.
2. A primeira começa quando faltam 1,4 s ou menos para o título sair.
3. Só num passo do tipo `escutar` o tempo da fala depende da distância: ele para quando o jogador está a mais de `raio` do lugar `ate` (padrão 7 m, 700 cm), e a dica diz "Volte para perto para ouvir." Nos outros tipos de passo as falas correm a qualquer distância ([`:222`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodePlay.swift#L222), [`:261`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodePlay.swift#L261), [`:265`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodePlay.swift#L265)).
4. Quem fala mexe a boca durante 80 % do tempo.
5. Dicas do passo: "detalhe Faltam N s.", "detalhe N de M.", "Quem vai com você está esperando. Volte para perto."

A troca de textos antigos por textos assentados está em [`G/PlayerText.swift:7-21`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/PlayerText.swift#L7-L21) ([Anexo B](#anexo-b--textos-do-código-com-arquivo-e-linha)).

**Depois do commit de referência.** No commit `5d18535`, do mesmo ramo, a legenda acaba acima do leque aberto e usa letras menores quando o versículo não cabe: title3, depois callout, depois footnote (fala: body, depois footnote). A linha da fonte nunca some nem encolhe. Com o aparelho deitado e o leque aberto, o painel do objetivo some. Faça assim no Unreal.

## 17. Avisos

Um aviso é uma cápsula curta sem etiqueta. Fica 3,8 s por padrão ([`G/Household.swift:130`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Household.swift#L130)). Só existe um por vez: o novo toma o lugar do anterior. Avisos cobrem trocas na feira, bolsa cheia, porta, pesca, barco, ofício concluído, gesto recusado e o começo do dia. A lista completa está no [Anexo B](#anexo-b--textos-do-código-com-arquivo-e-linha).

Regra de redação que o código segue: o aviso diz o que aconteceu ou o que falta fazer, em uma frase, sem culpar o jogador. Exemplos: "Espere tocar o chão.", "Suas mãos estão ocupadas."

## 18. Acessibilidade

| Assunto | O que o app faz | Para o Unreal |
| --- | --- | --- |
| Tamanho da letra | segue o sistema; jogo até xxLarge, abas até xLarge, fins até xxxLarge, botões e abertura até accessibility2; radar fixo | não há letra do sistema; falta um ajuste próprio, com pelo menos quatro tamanhos (sugestão) |
| Páginas com letra enorme | o que ficava lado a lado passa a ficar em coluna ([`MissionsView.swift:40-42`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/MissionsView.swift#L40-L42)) | repetir |
| Movimento reduzido | sem chegada do céu, sem zoom na abertura, sem tremor no Templo, discípulos sem animação | falta um ajuste próprio (sugestão) |
| Leitor de tela | cada botão tem nome; o mundo e a interface somem para o leitor atrás de uma página; a abertura anuncia cada versículo; o objetivo feito é lido "…, feito"; gesto recusado é lido "Agora não. motivo" | `UAccessible` do UMG, com os mesmos nomes (sugestão) |
| Alvo de toque | mínimo 44; botões principais 82 | manter em tela de toque |
| Cor | nada depende só da cor: feito tem marca, objetivo tem losango, recusado tem texto | manter |
| Som | tudo o que é dito tem legenda; sons sem fala, como o chamado de um animal, não têm legenda | legenda de sons: não encontrado |

Os identificadores usados nos testes estão no [Anexo D](#anexo-d--identificadores-usados-nos-testes-de-tela). Dê os mesmos nomes aos widgets, para poder reaproveitar os roteiros de teste. (sugestão)

## 19. Idiomas

Só existe português do Brasil, escrito direto no código e nos arquivos JSON. Não há tabela de tradução. Escolher outro idioma: não encontrado.

No Unreal, use as tabelas que `tools/unreal/` escreve para os textos das missões, que já saem como `FText`. Guarde os demais textos em uma `StringTable` ou em `FText` com chave desde o começo, com `pt-BR` como cultura nativa. A chave pode ser o arquivo e a linha do [Anexo B](#anexo-b--textos-do-código-com-arquivo-e-linha). (sugestão) Os versículos não se traduzem: cada idioma precisa de uma Bíblia com licença própria, e a etiqueta muda com ela.

Formatos: vírgula decimal ("1,4 km"), plural "1 moeda" e "2 moedas", dia "3º dia".

---

## 20. Som: estrutura

O app tem um misturador próprio de 48 kHz, estéreo ([`App/SoundOutput.swift:14`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/SoundOutput.swift#L14), `G/Sound/SoundMixer.swift`). As classes de decisão só dizem o que tocar.

```
GameSimulation ──► Soundscape.update ──► TownSound, NatureSound, StreetVoices, WeatherSound, WellSound, YardSound
                                         │
                                         └──► SoundMixer: barramento mundo ┐
                          sinais de missão ─► barramento interface ────────┴──► saída
```

| Regra do misturador | Valor | Onde |
| --- | --- | --- |
| barramentos | mundo, interface | [`SoundMixer.swift:23`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Sound/SoundMixer.swift#L23) |
| volume de cada barramento ligado | 0,7 | 89 |
| mudança de volume | 0,025 s | 107 |
| calar o mundo | 0,02 s | 137 |
| parar um som | 0,03 s, se não houver outro valor | 83 |
| lado | potência constante | 56-60 |
| abafamento | passa-baixa de 260 Hz e volume × 0,6, em 0,35 s | 115-122 |
| falta de arquivo | silêncio, nunca erro | [`Soundscape.swift:6`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Sound/Soundscape.swift#L6) |

**Pausa.** O menu e a saída do app calam o mundo e esquecem os sons em curso; os sinais da interface continuam ([`Soundscape.swift:33-50`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Sound/Soundscape.swift#L33-L50)). Desligar o som cala os dois.

**Ouvido.** Fica no herói, 1,55 m acima dos pés ([`Soundscape.swift:123`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Sound/Soundscape.swift#L123)), e olha para onde a câmera olha. No Unreal, o ouvinte padrão é a câmera; use `SetAudioListenerOverride` preso ao herói, com a rotação da câmera. (sugestão)

**Convivência com o aparelho.** A sessão é do tipo ambiente: respeita a chave de silêncio e não interrompe a música do jogador ([`SoundOutput.swift:34`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/SoundOutput.swift#L34)). Em PC não há equivalente.

**Abafamento.** Vem de `game.senses.hush`: cenas como a do surdo e a dos sepulcros, e 0,75 × quietude enquanto ele ora. A quietude cresce em 2,2 s e volta em 1,3 s ([`FreeGestures.swift:253`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/FreeGestures.swift#L253), [`Framing.swift:30-35`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/Framing.swift#L30-L35)).

Montagem proposta (sugestão): duas `SoundClass` (Mundo, Interface) com volume 0,7; um submix para o Mundo com filtro de 260 Hz controlado por um parâmetro; `SoundConcurrency` com 8 vozes para a vila; um som do que está em volta só começa se menos de 4 vozes, de qualquer tipo, estão tocando ([`TownSound.swift:230`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Sound/TownSound.swift#L230)). As curvas de distância das seções 22 a 25 entram como curva própria no `SoundAttenuation`, porque não são as curvas prontas do motor. Se o volume já vier calculado pela ponte, deixe a atenuação do motor desligada, para não contar a distância duas vezes.

## 21. Som: arquivos

| Arquivo no app | Origem no repositório | Conteúdo | Licença |
| --- | --- | --- | --- |
| `audio/vila/passos-1f57d39b0503.wav` | `public/audio/vila` | 36 trechos de 16 materiais, mono, 24 kHz, 757.474 bytes | CC0, sete fontes |
| `audio/vila/rua-e2ba5b7fcb.mp3` | `public/audio/vila` | 45 falas curtas, 844.460 bytes | voz sintética feita no computador; ver nota |
| `efeitos.wav` | `ios/Dados` | 16 efeitos calculados, 319.342 bytes | do projeto |
| `sons.wav` e `sons.json` | `ios/Dados/oficina` | 76 tomadas calculadas de 15 materiais, 1.517.580 bytes | do projeto |
| `audio/fauna/birds.mp3`, `lake.mp3`, `chicken.mp3`, `donkey.mp3`, `sheep.mp3` | `public/audio/fauna` | cinco gravações, mono, 24 kHz | CC0 |
| vento, chuva, telhado, trovão | [`G/Sound/WeatherSound.swift:11-61`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Sound/WeatherSound.swift#L11-L61) | calculados ao abrir | do projeto |
| poço, mão no pelo, assobio | `G/Well/WellSound.swift`, `G/Fauna/AnimalSound.swift` | calculados ao abrir | do projeto |
| sinais de missão | [`G/Sound/Chimes.swift:32-40`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Sound/Chimes.swift#L32-L40) | calculados ao abrir | do projeto |
| pátio do Templo | [`G/Temple/TempleSound.swift:46-87`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TempleSound.swift#L46-L87) | calculados ao entrar | do projeto |

Nota sobre as vozes: [`public/AVISOS.txt:407-420`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/public/AVISOS.txt#L407-L420) registra que as falas foram feitas com três vozes sintéticas em português do Brasil, com dados CC0 e um modelo sob licença MIT. Os créditos do app ([`App/Credits.swift:44-46`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Credits.swift#L44-L46)) e [`ios/TERCEIROS.md`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/TERCEIROS.md) **não as citam**. A versão do Unreal deve citá-las.

Os sons calculados devem ser gerados uma vez pela ferramenta `GTAExport` e gravados em WAV, para o Unreal importar. Refazer a síntese em MetaSounds daria outro som. (sugestão)

**Escolha da tomada.** Se a oficina tem tomadas do material, ela decide; a tomada nunca se repete duas vezes seguidas, e nos materiais gravados as tomadas da fita da vila também entram no sorteio (`G/Sound/WorkshopTakes.swift`). Senão, a fita gira em uma ordem que muda devagar ([`TownSound.swift:206-223`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Sound/TownSound.swift#L206-L223)). As posições dos trechos estão no [Anexo A](#anexo-a--trechos-de-som).

## 22. Som: gatilhos

### 22.1 Sinais de missão (barramento interface, volume 1)

Estes sinais tocam só em `mc-pescadores` ([`Soundscape.swift:76-84`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Sound/Soundscape.swift#L76-L84)) e na volta a Cafarnaum e no ensino que vêm depois dela ([`:85-91`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Sound/Soundscape.swift#L85-L91), só "fala" e "feito"). **As 16 missões do mundo aberto não têm sinal nenhum**: `G/Episodes/EpisodePlay.swift` não emite `MissionEvent`. O Templo tem sons próprios ([seção 26](#26-poço-e-templo)).

| Sinal | Quando | Como é feito |
| --- | --- | --- |
| início | primeira etapa de `mc-pescadores` | baque grave, nível 0,55 |
| missão | cada etapa seguinte | baque, 0,28 |
| fala | começa um versículo de `mc-pescadores`, da volta ou do ensino | 660 Hz, nível 0,06, 0,09 s |
| feito | etapa concluída, menos a última; volta ou ensino concluídos | 880 Hz e, 0,1 s depois, 1.318,5 Hz; nível 0,17 |
| final | episódio concluído | baque 0,5 e acorde de 293,66, 440, 587,33 e 739,99 Hz, separados por 0,05 s, 2,6 s |

Baque: de 90 a 46 Hz em 0,2 s, some com constante de 0,16 s, dura 0,8 s. Encontrar um lugar não tem som ([`Soundscape.swift:76-91`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Sound/Soundscape.swift#L76-L91)). Tocar um botão do menu não tem som.

### 22.2 Regra geral da vila ([`TownSound.swift:227-237`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Sound/TownSound.swift#L227-L237))

`volume = min(0,3; 1,48 × nível) × (0,91 a 1)` e `velocidade = valor × (0,969 a 1,031)`. Níveis até 0,0025 são ignorados. No máximo 8 vozes; o que está em volta não usa as 4 últimas. Todos os níveis das tabelas seguintes são antes dessa conta.

### 22.3 Chão sob o herói ([`TownSound.swift:56-61`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Sound/TownSound.swift#L56-L61))

| Primeira condição verdadeira | Material |
| --- | --- |
| no cais ou convés | deck (madeira) |
| em telhado | stone (pedra) |
| dentro de casa | straw (palha) sobre a esteira, senão stone |
| molhado ou no lago | wade (água rasa) |
| altura < 0,2 m (Z < 20 cm) | mud (lama) |
| altura < 0,8 m (Z < 80 cm) | shore (areia) |
| resto | dirt (terra); vira relva quando a grama ali passa de 0,3 ([`Soundscape.swift:109`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Sound/Soundscape.swift#L109)) |

A altura é o y do mundo, em metros; a água do lago fica perto de y = 0 (a leitura não achou uma constante que diga isso, só o uso). Se o Unreal mudar a origem do Z, some a diferença.

### 22.4 Passos do herói (288-303)

O ciclo de caminhada tem 7/3 s. Os pés tocam o chão em 0,31, 0,91, 1,46 e 2,055 s; em água, em 0,256 s e a cada 0,583 s. Nível: `0,071 + 0,021 × velocidade`, entre 0,073 e 0,182, menos 22 % na água funda. Velocidade do som: `0,93 + 0,036 × velocidade`, até 1,12, menos 0,16 × profundidade (0 a 1) na água. Durante uma fala, × 0,68. Lado ± 0,135.

No Unreal, ligue o som a uma marca (`AnimNotify`) no contato real do pé na animação, não ao relógio. O critério do projeto exige que o som entre no instante do contato (`unreal/CRITERIOS.md:24`). (sugestão)

### 22.5 Corpo em movimento (311-375)

| Momento | Sons (nível) |
| --- | --- |
| degrau de escada | wood 0,081 |
| agarrar a borda | stone ou wood 0,066 aos 0,125 s; linen 0,052 (ou pull, molhado) aos 0,24 s |
| cair na água | plunge ou pull 0,052 + 0,114 × força; wade ou pour 0,027 + 0,061 × força aos 0,048 s |
| saltar | material do chão 0,101; linen 0,045 aos 0,043 s |
| pousar | material 0,067 + 0,128 × força; settle proporcional à força |
| voltar à tona depois de queda funda | inhale 0,046, aos 0,69 s; não toca durante uma fala |
| esbarrar | brush 0,036 + 0,062 × lado; linen 0,033 |
| braçada | puxada: pull (0,039 + 0,062 × ritmo) × 1,41 × nado e pour (0,019 + 0,021 × ritmo) × nado aos 0,052 s; volta: pull (0,021 + 0,033 × ritmo) × nado. Ritmo = velocidade ÷ 2,4, até 1; nado = quanto o corpo já nada, 0 a 1 ([`:360-372`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Sound/TownSound.swift#L360-L372)) |

Durante uma fala, tudo × 0,64.

### 22.6 O que ele faz (`deedCues`, 88-162)

| Feito | Sons: material, nível, atraso em s, velocidade |
| --- | --- |
| banca ou rota | mercadoria 0,105; no poço pour 0,089 aos 0,26 e wood 0,092 |
| porta | latch 0,235 |
| pegar água em casa | clay 0,073; pour 0,081 aos 0,09 |
| encher na margem | pull 0,041 ×1,26; pour 0,074 aos 0,124 ×0,93 |
| cesto de peixe: pegar / dar | handle 0,091 e pour 0,054 aos 0,082 ×1,29 / basket 0,073 e corks 0,061 aos 0,143 ×0,88 |
| grão / esteira / presente | grain 0,138 / straw 0,088 / linen 0,084 |
| moinho | grind 0,112; grind 0,08 aos 0,74 ×0,945 |
| forno / lamparina | wood 0,112 e ember 0,074 aos 0,17 / ember 0,064 |
| telhado: passos em cima | wood 0,112 ×0,72; dirt 0,094 aos 0,31 ×0,78 |
| telhado: torrão | dirt 0,131 ×0,82; stone 0,052 aos 0,05 ×1,3; grain 0,071 aos 0,12 ×0,9 |
| telhado: juncos / corda | straw 0,118 ×0,86 e 0,081 aos 0,28 ×1,12 / pull 0,047 ×0,8 |
| cuidar de alguém | linen 0,071 ×0,88; linen 0,045 aos 0,34 ×1,12 |
| gesto | linen 0,062 ×0,92; ao sentar também linen 0,055 aos 0,5 ×0,84 e settle 0,075 aos 1,05 ×0,9 |
| sepulcros: respiração | inhale 0,15 ×0,63; inhale 0,085 aos 0,74 ×0,5 |
| sepulcros: ferro | coin 0,05 ×0,55; stone 0,05 aos 0,03 ×1,2; coin 0,036 aos 0,16 ×0,47 |
| sepulcros: rajada | brush 0,13 ×0,62; linen 0,09 aos 0,3 ×0,6; brush 0,08 aos 0,8 ×0,55 |
| pedir passagem | linen 0,058 ×0,94; dirt 0,052 aos 0,2 ×1,05 |
| animal: dar grão ou água / tocar | basket 0,059 / linen 0,065 ×1,08 (soltar ×0,91) |
| recuperar um tropeço | dirt 0,121 ×1,14; settle 0,102 aos 0,072 ×0,94 |
| barco bate / bate no cais | wood 0,138 ×0,84, wood 0,062 aos 0,072 ×1,16 / wood 0,176 ×0,77, settle 0,091 aos 0,072 ×0,8; nos dois net 0,051 aos 0,098 ×0,91 |
| remo na água | net 0,064 ×1,32; wood 0,025 entre 0,055 e 0,119 ×0,83; velocidade × (0,89 a 1,09) |
| pegar objeto / soltar ou arremessar | basket 0,104 / linen 0,062 ×1,13 |
| objeto cai | clay 0,11 (jarro ×0,87, tigela ×1,14), basket 0,097 ou straw 0,097; e dirt 0,089 ×0,86 |
| jarro ou tigela quebra | stone 0,128 ×0,96; clay 0,158 (×0,91 ou ×1,14); clay 0,103 aos 0,067 ×1,61; clay 0,047 aos 0,175 ×1,37 |
| varrer cacos | grain 0,112 aos 0,02 ×0,86 |
| pousar no chão / na mesa | dirt / wood 0,154 aos 0,29 ×0,92 |
| moedas | coin 0,102 aos 0,15 (ganhar ×1,02, gastar ×0,95); com 2 ou mais, coin 0,063 aos 0,245 ×0,88 |

Mercadoria por banca (76-85): oleiro clay, poço pour, peixe wood, grãos grain, banco linen, outras basket.

Rede de pesca (269-284): lançar linen 0,066 aos 0,22 s; cair net 0,104; fisgar pour 0,054 ×1,52; cheia pour 0,071 ×1,18; puxar linen 0,062 ×0,79 e net 0,083 aos 0,23 ×1,12. Pedra na água (254-258): skip 0,074 × √força, velocidade 1,28 − 0,42 × força.

## 23. Som: lugar, hora e tempo

### 23.1 A rua ([`TownSound.swift:379-427`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Sound/TownSound.swift#L379-L427))

Nível geral da rua: × 0,17 dentro de casa, × 0,46 à noite, × 0,34 durante uma fala. Os três se multiplicam.

| Som | Alcance | Nível por distância d | Ritmo |
| --- | --- | --- | --- |
| passos de morador | 8 m | 0,072 × (1 − d/8)^1,5; só o mais perto | no mínimo 0,23 s |
| banca | 14 m | 0,078 × (1 − d/14)^1,45; 63 % mercadoria, senão linen ou wood | 2,7 a 5,95 s |
| foice / enxada / malho | 11 / 13 / 26 m | 0,1 / 0,2 / 0,3 × (1 − d/alcance)² | a cada golpe |
| fogo | 14 m | ember 0,062 × (1 − d/14)²; × 0,2 dentro de casa; × 0,6 durante fala; **a noite não abaixa** | 0,45 a 1,55 s; 42 % das vezes um estalo wood 0,034 |

Em centímetros, os alcances são 800, 1.400, 1.100, 1.300 e 2.600. As pessoas contam até 14 m, ou 26 m com ferramenta ([`Soundscape.swift:203`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Sound/Soundscape.swift#L203)).

### 23.2 Vento, chuva e trovão ([`WeatherSound.swift:72-85`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Sound/WeatherSound.swift#L72-L85))

| Som | Volume | Dentro de casa |
| --- | --- | --- |
| vento | 0,34 × ((sopro − 1,5) ÷ 15)^1,25; velocidade 0,82 + 0,3 × sopro ÷ 16 | × 0,3 |
| chuva | 0,3 × chuva^0,7 | × 0,16 |
| chuva no telhado | 0,34 × chuva^0,7 | só dentro |
| trovão | 0,24 + 0,4 × força; velocidade 0,86 + 0,2 × força | × 0,6 |

`sopro` é o vento em m/s vezes a rajada naquele ponto. As voltas de 9 s se cruzam por 1 s. Abaixo de 0,004 o som sai em 0,8 s; mudanças levam 0,35 s ([`Soundscape.swift:137-159`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Sound/Soundscape.swift#L137-L159)). O trovão vem depois do clarão.

| Tempo | Vento (m/s) | Nuvem | Chuva | Duração (s) |
| --- | --- | --- | --- | --- |
| Tempo bom | 3,5 | 0 | 0 | 260 a 430 |
| Vento | 8,5 | 0,22 | 0 | 120 a 210 |
| Nublado | 5 | 0,86 | 0 | 70 a 130 |
| Chuva | 6 | 1 | 0,55 | 100 a 170 |
| Temporal | 14 | 1 | 1 | 70 a 115 |

Fonte: [`G/Weather/Climate.swift:18-48`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Weather/Climate.swift#L18-L48); brisa em [`G/Weather/Air.swift:23`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Weather/Air.swift#L23).

### 23.3 Ambiente por lugar e hora

| Lugar | O que se ouve |
| --- | --- |
| Vila de dia | passos, bancas, ferramentas, vozes, galinhas e burros, vento |
| Vila de noite | o mesmo a 46 %, com fogo no volume inteiro |
| Dentro de casa | rua a 17 %, vento a 30 %, chuva no telhado |
| Margem e bosque | água e pássaros nos pontos da [seção 25](#25-natureza-e-animais) |
| No lago | remo, batidas do barco, vento |
| Pátio do Templo | só os sons da [seção 26.2](#262-pátio-do-templo-gtempletemplesoundswift) |

Som próprio da noite, como grilos: não encontrado. Os pássaros não dependem da hora no código, então podem cantar à noite; confirme com a direção do projeto antes de repetir isso. Zonas de reverberação: não encontrado.

## 24. Vozes da rua (`G/Sound/StreetVoices.swift`)

São 45 gravações: 7 do herói, 19 de homem e 19 de mulher, para 26 frases curtas ([Anexo A](#anexo-a--trechos-de-som)). Todas são "Narrativa do jogo", nunca citação, e a legenda aparece junto.

| Regra | Valor |
| --- | --- |
| quantas ao mesmo tempo | uma |
| espera máxima | 0,72 s; depois a fala é esquecida |
| prioridade | uma fala mais importante corta a atual se ainda faltam mais de 0,18 s, com saída de 0,036 s |
| distância | silêncio a partir de 12 m (1.200 cm); queda suave a partir de 6 m |
| corpo do volume | 1 ÷ √(1 + (0,36 × max(0, d − 1,4))²) |
| lado | até ± 0,84 |
| nível da gravação | 0,96 |

As falas das missões **não têm voz**: são só legenda. O sinal de 660 Hz só acompanha as falas de `mc-pescadores`, da volta e do ensino ([seção 22.1](#221-sinais-de-missão-barramento-interface-volume-1)). Versículos também não têm voz gravada.

## 25. Natureza e animais

### 25.1 Chamados (`G/Sound/NatureSound.swift`, [`SoundTables.swift:128-134`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Sound/SoundTables.swift#L128-L134))

| Fonte | Volume | Raio (m → cm) | Espera por fonte (s) | Mínimo entre dois inícios (s) |
| --- | --- | --- | --- | --- |
| pássaros | 0,24 | 48 → 4.800 | 36 | 0,7 |
| lago | 0,20 | 40 → 4.000 | 3 | 0,7 |
| galinha | 0,16 | 22 → 2.200 | 14 | 4,2 |
| burro | 0,10 | 55 → 5.500 | 55 | 21 |
| ovelha | 0,12 | 32 → 3.200 | 32 | não há |
| cabra | sem gravação | | 34 | |

Volume com a distância em três dimensões: `min(ganho; 0,25) × (1 − d/raio)²`, e × 0,055 enquanto o animal come. No máximo três ao mesmo tempo. O primeiro chamado vem entre 2 e 7 s; os outros, na espera × (0,8 a 1,5). Entram em até 0,08 s e saem em até 0,22 s. São sons soltos, não voltas contínuas.

**Onde ficam** ([`ios/tools/cenario/montar.mjs:229-243`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/tools/cenario/montar.mjs#L229-L243)): pássaros em árvores a até 65 m dos caminhos, 2 m acima do pé, a 55 m umas das outras. Lago na margem, a até 45 m dos caminhos, 0,1 m de altura, a cada 45 m. No máximo 24 de cada. As posições exatas estão no arquivo binário do cenário (`quay.habitats`: tipo, x, y, z) e não foram extraídas aqui; `GTAExport` pode escrevê-las com as peças do cenário. (sugestão)

### 25.2 Corpo dos animais ([`G/Fauna/AnimalSound.swift:23-62`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/AnimalSound.swift#L23-L62))

| Som | Nível |
| --- | --- |
| casco do burro montado | hoof 0,105 + 0,025 × trote; em pedra também stone 0,037; velocidade 1,02 nos cascos 0 e 1 e 0,91 nos cascos 2 e 3 da ordem do código |
| casco de outro burro | hoof 0,099, a cada 0,36 a 1,12 s |
| galinha come | grain 0,117 aos 0,59 s; peck 0,135 aos 1,22, 1,74 e 2,27 s |
| outro animal come ou bebe | clay 0,077 aos 0,64 s; pour 0,061 aos 1,12 e 2,05 s |
| mão no pelo / assobio | gravação de 3,11 s, volume 0,82 / 1,04 s, volume 0,84 |

Alcance de 9 m (900 cm): × (1 − d/9)^1,6, × 0,17 dentro de casa e × 0,56 durante uma fala.

## 26. Poço e Templo

### 26.1 Poço ([`G/Well/WellSound.swift:12-49`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Well/WellSound.swift#L12-L49))

Volume 0,88, entrada 0,012 s, saída 0,065 s. A gravação acompanha quatro partes do movimento: 0,52-1,86 s, 1,90-3,13 s, 3,62-4,91 s e de 5,20 s ao fim. Puxar com mais força acelera para 1,15. Quando ele solta a corda, o balde cai com um som próprio de 0,56 s. O relógio do movimento manda no som, nunca o contrário.

### 26.2 Pátio do Templo (`G/Temple/TempleSound.swift`)

| Som | Quando | Como é feito |
| --- | --- | --- |
| ar do pátio | sempre; volta de 8 s cruzada em 0,5 s | ruído grave abaixo de 520 Hz, 0,05 |
| mesa | impacto de mesa com força ≥ 0,06 | ruído em 190 Hz e corpo de 82 a 44 Hz; volume = força |
| madeira | outro impacto ≥ 0,06 | ruído em 620 Hz |
| moeda | 55 por segundo × dinheiro em movimento (0 a 1) | 5.200 Hz, velocidade de 0,6 a 1,4 |
| fala | começa um versículo | sino de 587,3 Hz |
| a palavra | Mateus 21:13 | sinos de 392, 587,3 e 784 Hz |

Todos saem iguais nos dois ouvidos. Os sons da vila param ao entrar.

## 27. Música

Só o filme de abertura tem música, feita por [`ios/tools/abertura/trilha.py`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/tools/abertura/trilha.py) e embutida no vídeo. Música durante o jogo, por lugar, por hora ou por missão: **não encontrado**. O acorde do fim de episódio ([seção 22.1](#221-sinais-de-missão-barramento-interface-volume-1)) é o único som musical do jogo. Não acrescente trilha sem pedido da direção do projeto.

## 28. Vibração

**Não encontrado.** Nenhum arquivo de `ios/App` ou de `G/` aciona vibração. Vibração de controle no Unreal seria novidade e precisa de aprovação.

## 29. O que a loja precisa, até onde o jogo mostra

| Assunto | O que o jogo mostra ou declara |
| --- | --- |
| Privacidade | em Ajustes: "O jogo não coleta dados, não usa a internet e não tem anúncios nem rastreadores. …" (texto inteiro no [Anexo B](#anexo-b--textos-do-código-com-arquivo-e-linha)). `PrivacyInfo.xcprivacy` declara o mesmo: sem rastreio, sem domínios, sem dados coletados; o único acesso declarado é o das preferências locais |
| Compra | o jogo não mostra preço nenhum e não tem código de compra |
| Versão de loja e de teste | duas montagens; só a de teste tem "Mostrar medidas" |
| Contato | "Ajuda e contato" e "Política de privacidade", em Ajustes |
| Textos de revisão | dizem que a Bíblia Livre aparece com a referência e que as falas criadas aparecem como "Narrativa do jogo" |
| Licenças | Créditos e licenças, em Ajustes; a do texto bíblico também no cartão inicial, no menu Bíblia e no fim do Templo |
| Classificação etária | não encontrado |

O Unreal pode enviar dados de uso e relatórios de falha conforme os plugins ligados. Para manter verdadeira a frase de privacidade, desligue-os na montagem final e confira a rede com o jogo aberto. (sugestão)

## 30. Conflitos e faltas

1. **"Voltar a lugar seguro" contraria a regra "sem teleporte".** A Jornada tem "Ficou preso?", com "Você volta ao último ponto em terra firme sem perder o progresso." ([`MenuView.swift:135-139`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/MenuView.swift#L135-L139), [`GameModel.swift:916`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/GameModel.swift#L916), [`G/Game/Wayfaring.swift:309-319`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/Wayfaring.swift#L309-L319)). Há também "O caminho mudou. Você voltou à praça de Cafarnaum." ao abrir um jogo salvo cujo lugar não existe mais ([`Wayfaring.swift:234`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/Wayfaring.swift#L234)). `MAPA-MODULOS.md` diz que o botão não existe, mas o código tem. **Não refaça o botão no Unreal antes de a direção do projeto decidir.** O segundo caso é de arquivo salvo e precisa de alguma resposta, porque o ponto deixou de existir.
2. As vozes sintéticas não aparecem nos créditos do app.
3. O som nunca foi ouvido em um iPhone real ([`ios/TESTFLIGHT.md`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/TESTFLIGHT.md)), e [`public/audio/fauna/README.md`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/public/audio/fauna/README.md) pede validação de ouvido. Os níveis são de cálculo e de teste, não de escuta aprovada.
4. Faltam: música no jogo, som da noite, voz da cabra, vibração, legenda de sons, controle de jogo, volumes separados, segundo idioma.
5. [`ios/README.md`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/README.md) lista como fora do app: mergulho livre, diário, modo foto, controle e viagens regionais.

## 31. Ordem de construção e provas (sugestão)

### 31.1 O que a ponte deve entregar

| Função proposta | Conteúdo | Origem |
| --- | --- | --- |
| estado da interface | os campos de `HUDState` ([`GameModel.swift:7-55`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/GameModel.swift#L7-L55)), só quando mudam | hoje no app; precisa ir para uma parte sem SwiftUI |
| estado do radar | posição, rumo, objetivo, marca, rota, área, quem precisa | `RadarState`, [`MapView.swift:127-137`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/MapView.swift#L127-L137) |
| páginas do menu | os campos de `Journal` | [`GameModel.swift:58`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/GameModel.swift#L58) |
| sons do quadro | arquivo, começo, duração, volume, velocidade, lado, atraso, entrada, saída, barramento | `SoundCue`, `NatureSound`, `StreetVoices`, `WeatherSound`, `TempleCue` |
| comandos | analógico, olhar, ação (encostar, segurar, soltar), trocar, pular, gesto, escolha, ritmo, marca, seguir, missão, ajuste | métodos de `GameModel` |

### 31.2 Passos

1. Paleta, três famílias de letra, ícones e as peças da [seção 4.5](#45-peças-que-se-repetem).
2. A função de posições da [seção 5](#5-posições-na-tela-panellayout-ggamereliefmapswift186-260), com um teste que repita a tabela 5.2 e verifique que nenhuma caixa cobre outra.
3. Faixa da missão, legendas e aviso, com as duas etiquetas.
4. Botão de ação, trocar, pular, escolhas, gestos.
5. Radar e mapa.
6. Menu, ajustes gravados, créditos.
7. Som: passos e feitos; depois rua, natureza, tempo; por fim vozes, poço e Templo.
8. Abertura, chegada, noite e fins.

### 31.3 Provas

| Prova | Como saber que está certo |
| --- | --- |
| Etiquetas | toda legenda na tela tem "Bíblia Livre · referência" ou "Narrativa do jogo" |
| Citação | todo trecho citado existe, letra por letra, no versículo do arquivo |
| Leitura | contraste de 4,5 : 1 ou mais ao meio-dia, sobre areia, água e céu |
| Posição | captura em 390 × 844, 844 × 390 e 1.920 × 1.080, com a letra maior, sem texto cortado |
| Tempo | uma fala de 60 caracteres fica 5,7 s na tela (2,4 + 0,055 × 60) |
| Som no contato | filme com som: o passo toca no quadro em que o pé encosta |
| Distância | uma voz some aos 12 m, uma banca aos 14 m, um malho aos 26 m |
| Casa e noite | a mesma banca toca a 17 % de dentro de casa e a 46 % à noite |
| Pausa | abrir o menu cala o mundo em 0,02 s e não deixa som preso ao voltar |

---

## Anexo A — Trechos de som

Cópia mecânica de [`G/Sound/SoundTables.swift:14-127`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Sound/SoundTables.swift#L14-L127) e de [`ios/Dados/oficina/sons.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/Dados/oficina/sons.json). Posição e tamanho em amostras a 24.000 Hz; dividir por 24.000 dá segundos.

### A.1 Fita da vila, `passos-1f57d39b0503.wav`

| Material | Trechos (início, tamanho) |
| --- | --- |
| dirt | 0, 9408; 9408, 8016; 17424, 8112; 25536, 8496 |
| deck | 34032, 9888; 43920, 9888; 53808, 9888; 63696, 9888 |
| stone | 73584, 9213; 82797, 9213; 92010, 9213; 101223, 9213 |
| mud | 110436, 10248; 120684, 10248; 130932, 10248 |
| shore | 141180, 9738; 150918, 10621; 161539, 8165; 169704, 7670 |
| straw | 177374, 9414; 186788, 8559 |
| wade | 195347, 10582; 205929, 10582; 216511, 10582 |
| pour | 227093, 19597; 246690, 20632 |
| net | 267322, 20973 |
| coin | 288295, 7086; 295381, 14818 |
| page | 310199, 10286; 320485, 9062 |
| linen | 329547, 8809 |
| basket | 338356, 6610 |
| latch | 344966, 21655 |
| hoof | 366621, 7311 |
| wood | 373932, 4783 |

### A.2 Efeitos calculados, `efeitos.wav`

| Material | Início, tamanho |
| --- | --- |
| peck | 0, 2400 |
| grain | 2400, 10800 |
| clay | 13200, 8880 |
| grind | 22080, 19680 |
| ember | 41760, 9120 |
| brush | 50880, 8161 |
| settle | 59041, 6000 |
| plunge | 65041, 18960 |
| pull | 84001, 11760 |
| skip | 95761, 3072 |
| inhale | 98833, 9552 |
| warp | 108385, 13920 |
| corks | 122305, 7656 |
| handle | 129961, 9192 |
| gangway | 139153, 10464 |
| hitch | 149617, 10032 |

### A.3 Oficina, `sons.wav`

| Material | Tomadas | Trechos (início, tamanho) |
| --- | --- | --- |
| relva | 8 | 0, 3414; 3414, 3402; 6816, 3403; 10219, 3398; 13617, 3403; 17020, 14112; 31132, 3403; 34535, 3411 |
| clay | 5 | 37946, 13320; 51266, 13320; 64586, 13320; 77906, 13320; 91226, 13320 |
| brush | 5 | 104546, 8368; 112914, 12241; 125155, 12241; 137396, 8268; 145664, 12241 |
| linen (divide com a fita) | 5 | 157905, 11533; 169438, 11837; 181275, 7377; 188652, 11499; 200151, 11497 |
| settle | 4 | 211648, 3811; 215459, 3630; 219089, 3680; 222769, 3737 |
| plunge | 5 | 226506, 20037; 246543, 19081; 265624, 20086; 285710, 19093; 304803, 20192 |
| pull | 6 | 324995, 17640; 342635, 17640; 360275, 17640; 377915, 17640; 395555, 17640; 413195, 17640 |
| skip | 5 | 430835, 6709; 437544, 6935; 444479, 4453; 448932, 6761; 455693, 6903 |
| warp | 5 | 462596, 11545; 474141, 20880; 495021, 16358; 511379, 11627; 523006, 20880 |
| gangway | 5 | 543886, 7767; 551653, 10433; 562086, 6264; 568350, 9026; 577376, 9188 |
| hitch | 4 | 586564, 10727; 597291, 11757; 609048, 11376; 620424, 9512 |
| wood (divide com a fita) | 5 | 629936, 4943; 634879, 4858; 639737, 4871; 644608, 4993; 649601, 4933 |
| hoof (divide com a fita) | 5 | 654534, 6484; 661018, 6502; 667520, 6665; 674185, 6585; 680770, 6623 |
| basket (divide com a fita) | 5 | 687393, 6641; 694034, 4919; 698953, 9915; 708868, 6671; 715539, 3697 |
| net (divide com a fita) | 4 | 719236, 9830; 729066, 9923; 738989, 9892; 748881, 9887 |

### A.4 Vozes da rua, `rua-e2ba5b7fcb.mp3`

Tempos em segundos no som já decodificado, com o atraso do MP3. Todas com nível 0,96. "—" quer dizer que não há gravação dessa voz.

| Chave | Frase | Jesus (início, duração) | Homem | Mulher |
| --- | --- | --- | --- | --- |
| oops | Desculpe o esbarrão. | 0,26704; 1,14458 | — | — |
| ok | Perdão, tudo bem? | 1,56962; 1,08071 | — | — |
| beg | Ah, me desculpe! | 2,80833; 1,21642 | — | — |
| lost | Perdão, eu me distraí. | 4,18275; 1,32817 | — | — |
| pass | Com licença, posso passar? | 5,66892; 1,392 | — | — |
| well | Onde fica o poço? | 7,21892; 1,02483 | — | — |
| thank | Muito obrigado. | 8,40175; 0,91308 | — | — |
| nod | Não foi nada. Pode passar. | — | 9,47283; 1,79429 | 40,35821; 1,72979 |
| peace | Tudo bem, sim. Vá em paz. | — | 11,42512; 1,85496 | 42,246; 1,795 |
| quiet | Não se preocupe. | — | 13,43808; 1,15254 | 44,199; 1,02412 |
| trip | Acontece. Boa viagem! | — | 14,74862; 1,82304 | 45,38112; 1,80079 |
| pier | Tudo bem. Cuidado com o cais. | — | 16,72966; 1,87892 | 47,33991; 1,83346 |
| fair | Tudo bem. A feira está cheia. | — | 18,76658; 1,76717 | 49,33137; 1,831 |
| road | Não foi nada. Boa viagem! | — | 20,69175; 1,85017 | 51,32037; 1,82483 |
| yes | Claro, pode passar. | — | 22,69991; 1,392 | 53,30321; 1,41667 |
| fine | Pois não. Vá em paz. | — | 24,24992; 1,55963 | 54,87787; 1,44162 |
| free | Fique à vontade. | — | 25,96754; 1,24033 | 56,4775; 1,16054 |
| come | Venha comigo. | — | 27,36587; 0,87321 | 57,79604; 0,85071 |
| here | Olhe, é bem ali. | — | 28,39708; 1,42392 | 58,80475; 1,23529 |
| wait | Espero aqui. | — | 29,979; 0,94504 | 60,19804; 0,84925 |
| space | Só um instante. | — | 31,08204; 1,12862 | 61,20529; 1,23237 |
| goodbye | Vá em paz. | — | 32,36866; 0,94504 | 62,59566; 0,834 |
| sorry | Perdão, a rua está cheia. | — | 33,47171; 1,87892 | 63,58766; 1,6155 |
| recognise | Que bom ver você de novo! | — | 35,50862; 1,44788 | 65,36117; 1,58358 |
| greet | A paz esteja com você. | — | 37,1145; 1,52771 | 67,10275; 1,63146 |
| figs | Agradeço os figos. | — | 38,80021; 1,4 | 68,89221; 1,27517 |

## Anexo B — Textos do código, com arquivo e linha

Extração mecânica das frases em português do commit `b6f3773`. `\(…)` é um valor que entra na frase. Nomes de peças do cenário, de ossos e mensagens para programadores ficaram fora. O sinal ` ¦ ` separa frases da mesma linha. Uma frase que o código junta em partes aparece em pedaços: confira a linha antes de copiar.

Atenção às etiquetas: os arquivos de `G/Episodes/` misturam pedaços literais de versículo com falas criadas. São da Bíblia, por exemplo, [`AmongTheTombs.swift:158`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/AmongTheTombs.swift#L158), [`WitheredHand.swift:119`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/WitheredHand.swift#L119), [`WalkingOnTheLake.swift:316`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/WalkingOnTheLake.swift#L316), [`:363`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/WalkingOnTheLake.swift#L363), [`:375`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/WalkingOnTheLake.swift#L375), [`ThroughTheRoof.swift:193`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/ThroughTheRoof.swift#L193) e os nomes em [`TheTwelve.swift:26-33`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/TheTwelve.swift#L26-L33). Use o campo de referência que acompanha a frase no código, nunca a aparência do texto.

Ficaram fora por tamanho, e devem ser lidos direto do arquivo: as histórias dos doentes (`G/Healing/LifeStory.swift`), os créditos ([`App/Credits.swift:17-53`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Credits.swift#L17-L53)) e as mensagens de falha de arquivo (`App/SceneAssets.swift`, `App/Screen.swift`).

**G/Districts.swift**

```text
10: Mercado das oliveiras
11: Praça do poço
12: Pátio dos oleiros
13: Pátio do trigo
14: Feira dos pescadores
```

**G/Dwelling.swift**

```text
46: Casa \(id + 1)
```

**G/GameSimulation.swift**

```text
370: O jarro quebrou. Recolha os cacos. ¦ A tigela quebrou. Recolha os cacos.
```

**G/Household.swift**

```text
7: Manhã ¦ Entardecer ¦ Noite
146:  na Galileia ¦  em Cafarnaum
168: Pão pronto. Leve-o até uma esteira para a refeição.
171: Farinha pronta. Com água e um forno, já dá para assar pão.
180: Pegar grãos
181: Encher cantil
182: Moer grãos
183: Assar pão
184: Apagar luz ¦ Acender luz
185: Partir o pão ¦ Amanhecer ¦ Descansar
203: Fechar porta ¦ Abrir porta
224: Dê um passo para o lado e deixe a porta girar.
235: O saco de grãos está cheio.
237: Grãos guardados. Use o moinho ou alimente as galinhas.
240: O cantil está cheio.
242: Cantil cheio. Você pode dar água ao jumento.
244: Espere o preparo terminar.
246: Recolha grãos em um cesto.
247: O saco de farinha está cheio.
250: Para assar pão, use farinha do moinho e água do jarro.
251: Leve o pão até uma esteira para a refeição.
261: Lamparina acesa. ¦ Lamparina apagada.
264: A mesa está sem pão. Asse um no forno do pátio ou traga da banca do padeiro.
266: Você partiu o pão à mesa.
271: Refeição e descanso.  ¦ Depois do descanso. 
```

**G/Journey.swift**

```text
6: Cena em desenvolvimento · personagens em preparação.
20: A trilha desce até o lago. Na praia, um encontro está por começar.
21: Entre as redes, Simão e André trabalham. Aproxime-se para chamá-los.
22: Mais adiante, Tiago e João estão junto ao barco. O chamado continua.
32: Continue até a areia junto à água. ¦ Siga a trilha até a margem do lago.
34: Toque em Chamar para convidá-los.
35: Aproxime-se do ponto marcado junto às redes. ¦ Siga até o encontro de Simão e André junto às redes.
37: Toque em Chamar; pode ficar na margem.
38: Aproxime-se do barco pela margem. ¦ Siga pela margem até o barco de Tiago e João.
```

**G/Market.swift**

```text
27: Mesa do pão
28: Banca de grãos
29: Oficina de cerâmica
30: Banca de frutas
31: Mesa de pescados
32: Poço
33: Banco
93: Rua do lago
114: Rua do lago
123: Viela de Cafarnaum
```

**G/MarketPlay.swift**

```text
34: O jarro da encomenda voltou para a oficina e espera por você lá.
45: Banca fechada
46: Entregar jarro
48: Levar jarro ¦ Ver entrega
49: Vender pão · 1 moeda ¦ Comprar pão · 1 moeda
50: Comprar figos · 1 moeda
51: Vender grãos
52: Pegar grãos
53: Descansar
54: Tirar água
82: Agradeço os figos. Que a paz esteja na sua casa.
88: O cantil está cheio.
96: A banca abre depois do amanhecer.
101: Jarro entregue. Você recebeu duas moedas.
114: O saco já está cheio.
116: Grãos para levar ao moinho ou à banca de peixes.
118: Entregue o jarro na banca indicada no mapa.
119: O jarro ocupa as duas mãos. Volte quando a missão terminar.
123: Todas as encomendas foram entregues.
126: Leve o jarro até \(goal.name.lowercased()). O mapa indica o destino.
132: Pão vendido por uma moeda.
136: Pão comprado. Leve-o à esteira para a refeição.
137: Traga pão do forno ou faça uma entrega para ganhar moedas.
140: Uma moeda pelos figos. Ganhe moedas com uma entrega.
143: Figos guardados. Você pode oferecê-los a um morador.
145: Traga dois punhados de grãos para a troca.
148: Troca concluída. Você recebeu uma moeda.
```

**G/PlayerText.swift**

```text
7:  Você pode viver essa visita na página Missões do menu: “A cidade à porta”.
10:  está na página Missões do menu: “O sábado na sinagoga”.
12:  Esta cena ainda está em preparação.
13:  A cena de lá ainda está em preparação.
14:  A cena ainda está em preparação.
15: A continuação da história ainda está em preparação. ¦ Caminhe livremente pela cidade e pela Galileia.
16:  não é encenado nesta versão.
17: Este pátio representa o lugar de reunião da cidade. A posição é uma escolha do jogo. ¦ Esta é a sinagoga do jogo, de pedra preta como as casas. A posição exata é uma escolha do jogo.
18: O lugar fica logo adiante, no pátio aberto. ¦ A sinagoga fica logo adiante. A porta está aberta.
19: Siga pela rua, entre as casas, até o pátio. ¦ Siga pela rua, entre as casas, até a sinagoga de pedra preta.
20: Vá ao pátio para começar a ensinar. ¦ Vá à sinagoga para começar a ensinar.
21: Alguns personagens não abriram neste aparelho.
```

**G/StreetContact.swift**

```text
21: Desculpe o esbarrão. ¦ Não foi nada. Pode passar.
22: Perdão, tudo bem? ¦ Tudo bem, sim. Vá em paz.
23: Ah, me desculpe! ¦ Não se preocupe.
24: Perdão, eu me distraí. ¦ Acontece. Boa viagem!
136: Com licença, posso passar?
137: Claro, pode passar. ¦ Pois não. Vá em paz. ¦ Fique à vontade.
185: Tudo bem. Cuidado com o cais.
186: Tudo bem. A feira está cheia.
187: Não foi nada. Boa viagem!
```

**G/StreetCrowd.swift**

```text
237: Padeira ¦ Padeiro
238: Feirante
239: Mercadora ¦ Mercador
240: Oleira ¦ Oleiro
241: Pescadora ¦ Pescador
242: Moradora ¦ Morador
245: Tecelão ¦ Tecelã ¦ Lavrador ¦ Lavradora ¦ Morador ¦ Moradora ¦ Artesão ¦ Artesã
246: Pastor ¦ Pastora ¦ Viajante ¦ Pescador ¦ Pescadora ¦ Vizinho ¦ Vizinha
253: Falar · 
292: Pedir passagem · 
```

**G/StreetTalk.swift**

```text
12: Leve os grãos ao moinho. Guarde um pouco para as galinhas.
13: Leve um jarro meu para outra banca e receba duas moedas.
14: Com uma moeda você compra figos para a viagem.
15: Posso trocar dois punhados de grãos por uma moeda.
16: Compro o pão do seu forno. Se precisar de um, eu vendo também.
17: O poço tem água fresca.
18: Descanse à sombra.
22: O forno fica no pátio. Use farinha e água para fazer o pão.
23: As galinhas se aproximam quando você traz grãos.
24: Entre nas casas e procure os cestos. O moinho fica perto.
25: Na olaria sempre há um jarro para levar a outra banca.
26: Na rua do lago, os burros aceitam água do cantil.
27: Ao cair da noite, procure uma lamparina nos quartos.
28: Se seguir a trilha, você chega à margem do lago.
29: Para ver a vila ao pôr do sol, descanse sobre uma esteira.
89: A paz esteja com você.  ¦ Que bom ver você de novo! 
115: Você
123: Você
```

**G/WalkPath.swift**

```text
347: Feche a porta ¦ Abra a porta
```

**G/Boats/BoatPlay.swift**

```text
26: Suba a bordo ¦ Suba pela borda ¦ A nado
27: Toque em Subir para se apoiar e subir.
28: Corra para nadar mais rápido. Perto do cais, olhe para a beirada para subir.
32: Explore Cafarnaum ¦ Explore a Galileia
37: Embarque indisponível ¦ Deixe a carga em terra antes de embarcar.
38: Barco de pesca ¦ Embarcação livre ¦ Encoste no barco e use Subir para assumir o leme.
40: Barco amarrado ¦ Embarque pelo primeiro cais para soltar as amarras.
41: Pescadores a bordo ¦ A tripulação está trabalhando. Dê passagem à embarcação.
48: Nade até a lateral e use Subir para assumir o leme.
50: Entre devagar no canal para atracar. ¦ Embarque pela prancha do primeiro cais.
54: Aproxime-se a nado e peça o leme emprestado. ¦ Ele está na popa do barco que você conduz. ¦ Devolva o leme quando terminar.
55: Pescador · 
```

**G/Boats/BoatRide.swift**

```text
47: Caminhe de um bordo ao outro. Salte para o lado livre para mergulhar.
48: Voltando ao leme.
181: Barco de pesca
183: Barco de pesca
184: Canal de saída
193: O barco ficou no lago. Nade até ele, encoste e toque em Subir.
194: O barco ficou no \($0.site.label). Embarque lá.
274: Navegar para  ¦ Porto de 
277: Voltar a Cafarnaum ¦ Voltar ao cais
287: Recolher vela ¦ Içar vela
293: Assumir o leme ¦ Retomar remos
305: Embarcar
308: Embarcar
309: Desembarcar
313: Voltar ao leme ¦ Andar no convés
324: Volte ao leme para manobrar.
326: Saia do barco para usar o cais.
330: Deixe a carga em terra antes de embarcar.
335: Embarcando. Ao sair do cais, use o controle de movimento para remar.
338: Deixe a carga em terra antes de embarcar.
343: Embarcando. Ao soltar as amarras, escolha o próximo porto.
347: Voltando a Cafarnaum pelo canal livre. ¦ Voltando ao cais pelo canal livre.
350: Vela içada. Use o leme para virar. ¦ Vela recolhida.
354: Rumo ao 
355: Você está de volta aos remos.
356: Atravessando para o cais.
537: Voltando ao leme ¦ No convés
538: Use o analógico para andar. Toque em Voltar ao leme para pilotar.
543: Passagem de barcos
544: Águas rasas ¦ Limite da região
545: Embarcando
546: Saindo do cais
547: Voltando a Cafarnaum ¦ De volta ao cais
548: Embarcando
549: Chegada ao 
550: Atracando
551: Barco atracado
552: Desembarcando
553: Navegando à vela ¦ Remando no lago
562: Pule no convés ou incline o analógico para o lado e toque em Nadar.
565: Travessia acelerada 4×.  ¦ O piloto conduz até o cais. Assuma o leme para mudar de rumo.
567: Explore a margem. Volte a este cais para embarcar. ¦ Caminhando até a embarcação.
568: O fundo está raso. Vire para o lago ou reme de ré. ¦ Volte para o centro do lago ou escolha um porto.
570: Vire com o analógico. Puxe para trás para frear. ¦ Toque em Trocar ação para escolher outro porto ou voltar a Cafarnaum.
574: O barco refaz a rota segura. Retome os remos para mudar de rumo.
575: O barco está entrando de ré no canal de atracação.
576: Escolha Desembarcar para voltar à vila.
579: Vire para o lago ou reme de ré. ¦ Dê passagem aos barcos. Vire ou reme de ré.
580: Mova o analógico para remar e vire para os lados. A distância indica o cais.
590: Barco de pesca fundeado
```

**G/Boats/CreelFavour.swift**

```text
35: Pescador do cais ¦ Encontre o pescador
36: Aproxime-se a nado ou de barco. Use Trocar ação para oferecer ajuda.
40: Cesto de junco ¦ Recolha o cesto
41: Aproxime-se a nado ou encoste a lateral do barco no cesto.
42: Pescador ¦ Devolva o cesto ao pescador
43: Você está com o cesto. Volte à popa do barco de vela recolhida, perto da margem.
47: Pescador do cais ¦ Cesto de junco ¦ Pescador
62: Recolher cesto
66: Ajudar o pescador
67: Devolver cesto
75: Pescador ¦ Meu cesto de junco caiu na água. Está boiando ali ao sul, a uns trinta metros.
76: Você ¦ Peguei o cesto pela alça! Vou devolver ao pescador.
77: Pescador ¦ É esse mesmo! Obrigado por trazer meu cesto de volta.
83: Toque em “Trocar ação” até aparecer “\(o.label)”.
84: buscar o cesto perdido ¦ segurar o cesto pela alça ¦ entregar o cesto ao pescador
85: Toque em “\(o.label)” para \(what).
```

**G/Boats/FisherLoan.swift**

```text
10: Devolver o leme ¦ Pedir o leme
32: Obrigado! Vou pescar por aqui. ¦ Pode subir pela lateral. Eu fico na popa.
42: Toque em “\($0.label)” para confirmar. ¦ Toque em “Trocar ação” para selecionar “\($0.label)”.
```

**G/Boats/FishingCrew.swift**

```text
16: Paz pra você! Boa travessia. ¦ Olá! Cuidado com a linha de pesca. ¦ Bom te ver por aqui! Vá com calma. ¦ Que o vento sopre a seu favor!
```

**G/Boats/FreeBoats.swift**

```text
6: Poente ¦ Enseada ¦ Madrugada ¦ Garça ¦ Junco ¦ Barlavento ¦ Brisa ¦ Cedro ¦ Duna ¦ Figueira
7: Lírio ¦ Oliveira ¦ Andorinha ¦ Canela ¦ Orvalho ¦ Amanhecer ¦ Estrela ¦ Zéfiro
11: Barco de pesca
12: Barco
13: Veleiro ¦ Veleiro de pesca ¦ Barco a remo
261: Limite da região
262: Águas rasas
263: Outra embarcação
264: Junto ao cais
265: Pedras à vista
268: Dê ré e vire em direção à água livre. ¦ Use o analógico para pilotar. Para sair, toque em Desembarcar ou Saltar na água.
270: GALILEIA · \(speed) km/h
```

**G/Boats/LakeNeighbours.swift**

```text
46: Pescador
54: Pescador
100: O cesto do pescador
```

**G/Boats/PierChannel.swift**

```text
6: Poente ¦ Enseada ¦ Madrugada
```

**G/Boats/PierGangway.swift**

```text
118: Deixe a carga ou o animal em segurança antes de embarcar.
119: Aproxime-se do barco amarrado pelo lado do cais.
121: Aguarde a passagem ficar livre.
123: Passarela baixando. As amarras só serão soltas a bordo.
```

**G/Boats/PierHelm.swift**

```text
22: Embarcar · 
25: Parar manobra ¦ Concluir atracação ¦ Concluir saída
26: Manter no lago ¦ Descer no cais
29: Saltar na água ¦ Desembarcar
30: Atracar no cais
40: Leme livre. ¦ Amarras presas. Voltando ao cais.
43: Manobra em pausa. Use o movimento para continuar.
46: Remando pelo canal. Mova-se para assumir o leme.
52: Aproxime-se da entrada do canal e reduza a velocidade.
54: Canal de entrada. A manobra pode ser interrompida ou invertida.
77: Aguardando espaço livre na passarela. ¦ Aguarde o fim da travessia para seguir a pé. ¦ A prancha acompanha o movimento do barco.
78: Voltando ao cais ¦ Embarcando
83: Aguarde ou cancele a manobra. ¦ Inverta o movimento para voltar pelo canal.
84: Use o movimento para assumir ou pare a manobra.
85: Segure o analógico para  ¦ cima para avançar. ¦ baixo para dar ré. ¦  Solte para parar.
86: Canal ocupado ¦ Atracando ¦ Saindo do cais
91: Entrada do canal ¦ Reduza para atracar
92: Escolha Atracar no cais para retornar à passarela. ¦ Solte o movimento até o casco perder o embalo.
96: Leme livre ¦ Aproxime-se devagar da marca do canal para atracar. Para nadar, salte para a lateral livre.
103: Canal · 
104: Embarque · 
```

**G/Crafts/Fishing.swift**

```text
10: Lançar a rede ¦ Lançando… ¦ Aguarde o peixe ¦ Puxar a rede
11: Puxar agora! ¦ Tentar de novo
58: Vá até a ponta do cais.
67: Espere os peixes. Puxe a rede quando a água mexer.
69: A rede já está voltando.
70: Ainda não. Observe as ondulações.
76: Três peixes na rede! Você recebeu duas moedas. ¦ Você pescou um peixe e recebeu uma moeda.
```

**G/Crafts/Handwork.swift**

```text
70: Apoie o objeto antes de pegar o jarro da encomenda.
```

**G/Crafts/Workshop.swift**

```text
211: Pegar 
215: Recolher cacos
221: Pôr na mesa
226: Pôr no chão
227: Soltar 
228: Lançar  ¦ Lançar · frágil
229: Espere a passagem
230: Procure espaço
239: Aproxime-se e vire-se para o objeto.
241: Espere a passagem ou escolha um espaço livre.
242: Deixe um espaço livre à sua frente para apoiar o objeto.
247: Cacos recolhidos. A olaria vai repor a peça.
254: Leve até uma mesa ou coloque no chão. ¦ Apoie com cuidado. Se lançar, a peça pode quebrar.
257: Pegue um objeto primeiro.
260: Chegue mais perto de um lugar livre na mesa.
265: Procure um espaço livre à sua frente.
283: Objeto apoiado no chão. ¦ Objeto sobre a mesa.
```

**G/Episodes/AmongTheTombs.swift**

```text
129: Olhar os ferros ¦ Olhar o jarro ¦ Olhar o pano
133: Ordenar que saia ¦ Perguntar o nome ¦ Permitir
158: Então perguntou-lhe: Qual é o teu nome? ¦ E respondeu: Legião é o meu nome, porque somos muitos.
163: De trás do morro vem um barulho que cresce, desce e acaba na água. Depois, nada. Só vento, e depois nem vento.
181: Água fresca, e uma trouxa amarrada à asa. A roupa dentro está dobrada. Alguém ainda sobe até aqui. Alguém ainda espera.
246: Ele foge para outra sepultura. De gente correndo ele já apanhou bastante. Pare longe dele, e espere.
365: \(seen.count) de 3. Alguém se mexe lá em cima, entre as sepulturas.
367: Fique onde está. Ele está vindo.
369: Ele fugiu. Pare, e deixe que ele o veja. ¦ Não se mexa. Ele está olhando. ¦ Aqui está bom. Fique parado.
```

**G/Episodes/BeforeDawn.swift**

```text
8: Simão? É você? Ainda é noite, filho. ¦ Quem está aí? ¦ Já amanheceu? Não... ainda não.
9: Cuidado com o meu pé... ¦ Hã? Pensei que era o galo. ¦ Fale baixo. Tem gente dormindo.
108: Alguém acordou. Fique parado até que volte a dormir.
109: Mais devagar. Alguém se mexeu na esteira.
110: Eles viram você. Estão chegando.
111: Corazim fica para o norte, por cima do monte. ¦ Betsaida fica para o leste, depois do rio. ¦ Magdala fica para o oeste, na beira do lago.
132: Dois pescadores descem para os barcos e o cumprimentam em voz baixa, para não acordar a rua.
152: Erguer a mão
165: Ali! Lá em cima, perto das pedras! É ele!
```

**G/Episodes/CrossingAtEvening.swift**

```text
202: O barco afunda de lado! Larguem tudo e tirem água, todos!
255: Entregar os remos
256: Tirar água
257: Acordar o Mestre
259: Repreender o vento e o mar
260: Falar aos seus
341: Embarque outra vez no segundo cais.
343: Eles sobem pela prancha, um de cada vez.
347: Água no barco: \(full)%.  ¦ De lado, a onda entra. Vire a proa contra o vento. ¦ A proa corta as ondas. Segure assim.
```

**G/Episodes/DeafManOfDecapolis.swift**

```text
93: Ele perdeu você de vista. Volte para diante dele e acene.
105: A multidão veio atrás. Peça que esperem.
111: Acenar para ele
112: Pedir que esperem
126: Ele não viu. Dê a volta e fique diante dos olhos dele.
139: A gente para no meio do capim. Ninguém pergunta por quê.
```

**G/Episodes/Episode.swift**

```text
45: Simão ¦ André ¦ Tiago ¦ João
```

**G/Episodes/EpisodeDirector.swift**

```text
223: Conversar
229: Começar: \(e.title)
255: Alguém
365: Chegue um pouco mais perto.
375: Entregue antes o jarro da encomenda. ¦ Deixe antes o que leva nas mãos.
```

**G/Episodes/EpisodePlay.swift**

```text
228: \(p.detalhe) Faltam \(Int(left.rounded(.up))) s.
230: Quem vai com você está esperando. Volte para perto.
231: \(p.detalhe) \(state.done.count) de \(p.alvos.count).
232: Volte para perto para ouvir.
411: Tomar pela mão
416: Falar com esta pessoa
422: Pedir passagem
424: Entregar
428: Continuar
441: Ordenar que saia
442: Chamar
443: Abençoar
444: Partir o pão
445: Orar
446: Ensinar
447: Tomar pela mão
448: Tomar pela mão ¦ Impor as mãos
```

**G/Episodes/GarmentInTheCrowd.swift**

```text
109: Alguém segurou a sua roupa.
110: Alguém ficou para trás na multidão. Espere um pouco.
```

**G/Episodes/LoavesOnTheGrass.swift**

```text
196: O cesto escapou na corrida. Pegue de novo e vá andando.
232: Aqui em cima! Para nós ainda não chegou nada.
247: Mostrar a grama a eles
251: Pôr o cesto no meio deles
255: Dar um cesto a ele
260: Pôr na fileira
332: Vá até as pessoas e mostre a elas a grama. \(seated.count) de \(Self.rounds) grupos.
334: Leve o cesto até a roda que ainda não recebeu. Vá andando.
335: Duas rodas ainda esperam. Pegue você mesmo um cesto da esteira.
337: \(gathered) de \(Self.baskets) cestos.  ¦ Ponha este na fileira. ¦ Busque os das rodas mais altas.
```

**G/Episodes/ManOfBethsaida.swift**

```text
24: Ele espera a sua mão.
98: Depressa demais: a mão dele escapou.
99: Espere… perdi a sua mão.
106: Ele tropeçou. Dê a ele a sua mão.
108: Havia alguma coisa no chão. Não foi nada. Só me dê a mão outra vez.
114: Aqui é a casa do oleiro. Cheira a barro molhado. ¦ Ouço galinhas. Então já passamos do poço. ¦ O chão mudou. É terra solta: estamos saindo da aldeia.
124: Tomar pela mão
```

**G/Episodes/MissionList.swift**

```text
32: Jesus anda pela praia e chama Simão, André, Tiago e João.
39: Jerusalém
40: No pátio do Templo, entre bancas e cambistas.
55:  · vivida ¦ . Vá até lá e comece, ou escolha em Missões.
56: Alguém precisa de cuidado ali.
```

**G/Episodes/OutsideTheTown.swift**

```text
74: Impuro! Impuro! Não cheguem perto!
126: Não corra! Por favor! Eu não consigo sair do caminho depressa.
163: Fique onde está. Ele está vindo.
164: Ele se assustou e recuou. Ande devagar.
165: Agora pare. Espere que ele venha.
178: Ele encostou a mão no homem. Na pele dele! E olhem agora...
```

**G/Episodes/Passage.swift**

```text
22: Marcos ¦ Mateus
```

**G/Episodes/SabbathInTheHall.swift**

```text
9: Ensinar os da frente ¦ Os mestres que eu conheço repetem outros mestres. Este fala de outro jeito.
10: Ensinar perto do ancião ¦ Ouvi cada palavra. Faz anos que eu venho aqui e só finjo que ouço.
11: Ensinar os que estão de pé ¦ Meu filho está pior hoje. Fique longe dele, por favor. Ele não faz por mal.
106: os da frente, junto da mesa ¦ o ancião ao lado da coluna ¦ os que ficaram de pé, perto da porta
107: Ainda não ouviram: 
```

**G/Episodes/SowerOnTheShore.swift**

```text
17: Começar a parábola ¦ Falar do caminho
18: Falar das pedras ¦ Falar dos espinhos
19: Falar da terra boa
23: Mostrar o caminho pisado ¦ Aqui passa todo mundo. Nem o arado entra.
24: Mostrar as pedras ¦ Meu irmão foi assim. Chorou de alegria numa semana, e na outra não quis mais ouvir falar.
25: Mostrar os espinhos ¦ Destes eu sei o nome. Um é dívida, outro é medo de faltar, e o maior é querer a casa do vizinho.
26: Mostrar a terra boa ¦ Esta já foi pedra e espinho também. Revolvi três vezes, e tirei o resto com a mão.
30: Os pardais descem antes que alguém cubra a semente. O semeador ri e abre o saco outra vez.
31: Os grãos batem na laje e rolam. Não têm por onde entrar. No saco ainda há outros.
32: A semente some entre os espinhos, e a luz não chega lá embaixo. O semeador já abriu o saco de novo.
252: Receber um punhado
253: Semear aqui
352: Embarque outra vez no segundo cais.
354: Embarque outra vez no segundo cais.
355: O barco volta à água funda.
356: Todos olham para o barco.
357: ao caminho ¦ às pedras ¦ aos espinhos ¦ à terra boa
358: Atrás do povo, o semeador chegou \(name). ¦ Espere. O semeador está indo \(name).
359: Escolha \($0.homeward).
360: Pare em cada terra e conte o que ela significa. \(seen.count) de 4.
361: Escolha a terra.
```

**G/Episodes/TheTwelve.swift**

```text
10: Filipe ¦ Eu? Espere, deixe eu acabar este nó. Pronto. Vamos.
11: Bartolomeu ¦ Eu estava só descansando a perna. Já estou de pé.
12: Mateus ¦ Eu estava contando o pão de amanhã. Nunca dá. Vou assim mesmo.
13: Tomé ¦ Lá em cima? Com esse vento? E o que é que tem lá? Está bem. Eu quero ver.
14: Tiago, filho de Alfeu ¦ Já vou. Só me deixe levar esta lenha até o fogo. A noite deles vai ser fria.
17: Tadeu ¦ Já vou! Pastor, depois o senhor me conta o resto.
18: Simão, o zelote ¦ Eu já segui outros homens monte acima. Nenhum deles sabia o meu nome.
19: Judas Iscariotes ¦ Eu trouxe água e o que sobrou do pão. Alguém tem de pensar nisso.
24: Dar o nome a Simão
25: Dar o nome aos filhos de Zebedeu
26: e André, ¦ Abençoar André
27: Pôr a mão em Filipe
28: Pôr a mão em Bartolomeu
29: Pôr a mão em Mateus
30: Tomé; ¦ Pôr a mão em Tomé
31: Tiago filho de Alfeu; ¦ Pôr a mão em Tiago, filho de Alfeu
32: Pôr a mão em Tadeu
33: Simão o zelote; ¦ Pôr a mão em Simão, o zelote
34: Pôr a mão em Judas Iscariotes
114: Chamar 
163: Falta chamar \(Self.row(left)).
167: Você passou sem chamar \(Self.row(left)). Volte até lá.
168: \(named.count) de \(present.count). O seu olhar para em cada rosto.
260: e André,
```

**G/Episodes/ThroughTheRoof.swift**

```text
10: Entrou terra no meu olho. Que barulho é esse? ¦ Tem gente lá em cima! Estou vendo uma mão!
11: Eu saio, mas daqui eu ainda ouço. ¦ É o telhado da minha vizinha. Ela vai gritar.
154: Lá fora, quatro homens procuram um jeito de entrar.
155: Alguém anda no telhado.
156: Todos escutam.
159: Eles puxam o leito de volta para cima.
160: Uma corda corre depressa demais. Vá até aquele canto e erga a mão.
161: Ele enrola o leito.
172: Ensinar
173: Continuar a ensinar
175: Fazer sinal para que saia
180: Erguer a mão: devagar
193: e ele lhes falava a palavra.
205: O homem da corda firma o pé e segura. ¦ Assim. Agora os quatro no mesmo passo. ¦ Falta pouco. Devagar.
226: Abram, por favor! Ele não anda! ¦ Aqui não passa nem um cesto. Voltem à tarde.
227: À tarde, não. E o telhado?
236: Puxem do lado dele! Mais um pouco! ¦ Se eu cair, que seja para dentro.
249: O barro está seco. Aqui, entre as duas vigas.
431: Para, para! Está virando! Puxem de volta!
```

**G/Episodes/TollByTheRoad.swift**

```text
113: Chamar para a mesa
115: Partir o pão
118: Sentar-se à mesa
138: Eu? Devo mais do que ganho num ano inteiro. Ninguém me chama para comer.
139: Se eu entrar, vão falar do senhor também.
140: Eu durmo ao lado dos jumentos e cheiro a estrada. Tem certeza?
173: Dê um passo para o lado: é ali que eles vão se sentar. ¦ \(step.detalhe) \(called.count) de \(Self.shy.count).
```

**G/Episodes/WalkingOnTheLake.swift**

```text
316: Então, perto da quarta vigília da noite, veio a eles andando sobre o mar, e queria passar por eles.
327: Tem alguém ali fora! Remem, remem!
328: Eles se assustaram e remaram para longe. Vá devagar, sem correr.
353: Mandar que subam no barco
354: Olhar para o lago
356: Falar com eles
363: E viu que se cansavam muito remando, porque o vento lhes era contrário.
375: Então logo falou com eles, dizendo: Tende coragem! Sou eu, não tenhais medo.
424: Volte para o barco, encoste nele e toque em Subir.
```

**G/Episodes/WitheredHand.swift**

```text
14: Ele abre a boca para responder. Não responde.
15: Este sabe a Lei de cor. Baixa os olhos para as próprias mãos.
16: Ele ajeita a franja do manto, uma vez, e outra, e não diz nada.
93: Chamar para o meio
97: Perguntar a todos
99: Olhar nos olhos dele
119: E disse-lhes: É lícito no sábado fazer o bem, ou o mal? Salvar uma pessoa, ou matá-la?
156: Sozinho no meio da sala ele perde a coragem e volta para a coluna. Ele não está bravo. Está com vergonha.
189: Vá com ele até o meio da sala, devagar.
190: Olhe nos olhos dos três que observam. \(looked.count) de 3.
```

**G/Fauna/Animal.swift**

```text
14: Galinha ¦ Jumento
```

**G/Fauna/AnimalCare.swift**

```text
152: Soltar galinha ¦ Soltar jumento
161: Oferecer grãos ¦ Dar água ao jumento
163: Acalmar galinha ¦ Acalmar jumento
164: Chamar galinha ¦ Conduzir jumento
183: A galinha está comendo os grãos. ¦ O jumento está bebendo água.
186: A galinha se acalmou. ¦ A galinha se acalmou. Procure grãos nos cestos.
187: O jumento se acalmou. ¦ O jumento se acalmou. Pegue água no jarro.
193: A galinha vai seguir você. Caminhe devagar. ¦ O jumento vai seguir você. Use as ruas largas.
196: A galinha ficou por aqui. ¦ O jumento ficou por aqui.
226: O jumento ficou esperando. Tente chegar mais perto pela rua.
230: O jumento reconheceu o assobio.
243: O jumento ficou esperando. Volte pela rua. ¦ A galinha ficou para trás.
```

**G/Fauna/DonkeyBond.swift**

```text
65: Cancelar carinho
67: Parar de chamar
72: Fazer carinho
76: Assobiar para o jumento
83: Aproxime-se pela lateral, com espaço para se mover.
91: O jumento vai esperar aqui perto.
98: O jumento ouviu o assobio.
162: Ele já conhece você. Afaste-se um pouco e assobie para chamá-lo.
```

**G/Fauna/RidingTrip.swift**

```text
19: A passagem está ocupada. Procure um trecho mais largo.
88: RÉ
91: Voltando ao apoio
92: Aproximando pela lateral
93: Subindo na manta
94: Procurando apoio
95: Descendo para a rua
96: Passagem ocupada ¦ Solte o direcional ¦ Freando ¦ Siga pelas ruas largas
98: Puxe para trás para recuar. ¦ Espere o movimento terminar ou cancele.
99: Arraste até a borda para trotar. Use Frear para parar.
128: Montar jumento
134: Cancelar
135: Continuar montado ¦ Descer do jumento ¦ Parar e descer
142: Aproxime-se pela outra lateral do jumento.
143: Espere a rua liberar ou conduza o jumento para um lugar aberto.
202: Sem espaço para descer. Afaste-se um pouco.
205: Solte o direcional e puxe para trás para recuar.
277: Voltar ao jumento ¦ Último animal montado nesta visita
278: Voltar ao jumento ¦ Ponto em que você desceu nesta visita
281: Montar jumento ¦ Chegue pela lateral e escolha Montar jumento.
283: Pátio de Cafarnaum ¦ Procure o jumento nas ruas próximas.
```

**G/Galilee/GalileeJourney.swift**

```text
26: pão ¦ Pão entregue
27: água ¦ Água entregue
28: Figos entregues
29: grãos ¦ Grãos entregues
32: A primeira fornada ¦ Quem debulha o trigo em Corazim vai trabalhar até tarde. Na Rua do lago, o pão acaba de sair do forno.
33: Água para o barro ¦ Na oficina de Betsaida, a argila secou ao sol. A água do poço de Corazim vai amolecer o barro para a próxima leva de jarros.
34: A volta dos barcos ¦ Na margem de Genesaré, uma tripulação vai dividir os figos de Betsaida depois de puxar as redes.
35: O trigo do vale ¦ Em Magdala, já há lenha junto ao forno. Só falta chegar o trigo de Genesaré para começar a moagem.
36: Do forno ao lago ¦ A feira de Tibérias espera o pão de Magdala. Siga pela margem ou embarque no porto para levar a fornada.
37: De volta à mesa ¦ Na mesa de Cafarnaum onde a viagem começou, a próxima fornada vai levar figos de Tibérias.
41: Pausa na debulha ¦ O trabalho em {to} vai até tarde. Quem debulha o trigo espera o pão de {from} para a pausa.
42: À sombra da banca ¦ Os carregadores de {to} já empilharam os sacos de grãos. Vão dividir à sombra o pão de {from}.
43: A mesa comprida ¦ A feira de {to} termina com uma ceia. A banca de grãos ficou de levar o pão de {from}.
46: A alça da ânfora ¦ Em {to}, a alça de uma ânfora rachou antes da queima. A oficina pediu água de {from} para amassar mais argila.
47: A marca no barro ¦ A oficina de {to} vai marcar os jarros da feira. Falta água do poço de {from} para umedecer o barro.
48: Jarros novos ¦ Os jarros de {to} estão quase prontos. Uma porção de água de {from} basta para alisar as bordas.
51: Depois da salga ¦ Quem salga o pescado em {to} espera uma encomenda doce. Há figos frescos na feira de {from}.
52: O cesto emprestado ¦ A banca de pescados de {to} emprestou um cesto à feira de {from}. Ele volta cheio de figos.
53: Para a estrada ¦ Os viajantes vão buscar peixe em {to}. Pediram também figos de {from} para comer na volta.
56: Peneira nova ¦ Na mesa do pão de {to}, vão experimentar uma peneira nova com o trigo de {from}.
57: O forno da rua ¦ Em {to}, várias casas dividem um forno. A banca do pão recebe os grãos de {from} para a próxima fornada.
58: A pedra do moinho ¦ Em {to}, a pedra do moinho foi trocada. A primeira farinha vai sair do trigo de {from}.
101: Cafarnaum
104: Praça de 
207: Não foi possível salvar a rota. Verifique o espaço do aparelho.
222: Leve \(item.name) a \(to.name)
223: \(order.recipient.name) em \(to.name). A encomenda viaja separada das suas provisões.
228: Grãos para a troca ¦ Pegue grãos em 
229: Na banca de grãos, pegue dois punhados para trocar por uma moeda.
231: Trocar grãos por moeda ¦ Troque grãos em 
232: Na mesa de pescados, troque dois punhados de grãos por uma moeda para a compra.
234: \(station.name) em \(from.name). 
236: Separe \(item.name) em \(from.name)
237: Use uma porção da sua bolsa para a encomenda.
240: Compre \(item.name) em \(from.name)
241: Compre para a viagem ou leve da sua bolsa.
243: Tire água ¦ Pegue grãos
244: Separe uma porção para a viagem e guarde o restante na bolsa.
253: \(s.station.name) · \((p.packed ? order.to : order.from).name)
298: A bolsa não pôde ser salva. Tente a entrega outra vez.
318: Não foi possível salvar a troca. Tente outra vez.
324: . A encomenda está guardada.
328: \(order.item.received) em \(view.to)\(paid).\(view.leg == view.total ? " Volta concluída!" : "") \(next()).
```

**G/Galilee/GalileeRoads.swift**

```text
79: Betsaida
80: Tibérias
81: Corazim
82: Magdala
83: Genesaré
87: Nazaré
88: Caná
89: Naim
90: Daberate
91: Gadara
92: Gergesa
```

**G/Galilee/LakeQuay.swift**

```text
68: pescado salgado
284: Içar 
289: Aproxime-se do guincho.
290: Libere as mãos para girar o guincho.
291: Aguarde a parada do guincho.
293: A carga sobe pela roldana. ¦ Baixando a carga até o estrado.
```

**G/Galilee/RegionalGuide.swift**

```text
68: Feche a porta ¦ Abra a porta
```

**G/Galilee/RegionalPorts.swift**

```text
11: Porto de Genesaré
12: Porto de Magdala
13: Porto de Tibérias
14: Porto de Betsaida
```

**G/Galilee/RoadCruise.swift**

```text
6: Disponível na exploração livre
7: Desembarque para seguir
8: Entregue o jarro para seguir
9: Apoie o objeto para seguir
10: Conclua a conversa para seguir
11: Solte o animal para seguir
```

**G/Galilee/Waypoint.swift**

```text
9: Galileia
10: Mar da Galileia
11: Caminho da praia ¦ Cafarnaum
18: Galileia ¦ Gaulanítide ¦ Decápole
23: As bancas de \(town.name) recebem quem vem pela estrada.
24: A estrada segue entre campos, poços e aldeias.
25: As bancas de Cafarnaum recebem viajantes de toda a região.
58: Entrega · 
71: Aguarde
83: \(Int((d + 0.5).rounded(.down))) m
```

**G/Game/Actions.swift**

```text
36: Pare junto à borda com as mãos livres.
73: Cantil cheio. Guarde a água para a caminhada.
79: Deixe sua carga antes de lançar a rede.
90: A lateral ficou ocupada. Vire para um trecho livre.
102: O progresso da busca só vale nesta visita.
162: Cumprimentar
196: Chamar
199: Encher cantil
227: Oferecer figos · 
```

**G/Game/FreeGestures.swift**

```text
14: Orar
15: Abençoar
16: Sentar-se
17: Ensinar
18: Repartir o pão
19: Chamar
95: Paz para você também, e para quem o espera em casa. ¦ Eu precisava disso hoje. ¦ Vou levar esta paz para dentro de casa.
96: Ninguém tinha feito isso por mim nesta rua. ¦ Amém. Que a paz volte para você.
97: Foi você quem me abençoou! Já contei aos vizinhos. ¦ Ainda penso na bênção que você me deu. ¦ A sua bênção me acompanhou pela rua toda.
98: Eu me lembro da sua bênção. Naquela noite dormi em paz. ¦ Desde a sua bênção, a minha casa anda mais calma.
99: Em casa perguntaram quem me abençoou. Eu falei de você.
100: Eu vi você orando. Baixei a voz sem perceber. ¦ Quando você orou, a rua inteira ficou quieta.
153: Você já está sentado.
160: Espere a chegada.
161: Levante-se da cama primeiro.
162: No barco, as mãos ficam no remo.
163: Desça do jumento primeiro.
164: Saia da água primeiro.
165: Termine a subida primeiro.
166: Suas mãos estão ocupadas.
167: O animal precisa das suas mãos.
168: Você leva alguém pela mão.
169: Agora esta cena precisa de você.
170: Alguém está falando com você.
171: Espere tocar o chão.
189: O chão aqui está molhado.
192: O chão aqui não é plano.
193: Aqui não há espaço para se sentar.
195: Aqui não há espaço para se sentar.
```

**G/Game/Movement.swift**

```text
224: Você está a bordo. ¦ Você assumiu o leme. Use o movimento para pilotar.
271: Passagem bloqueada. Escolha um lado livre.
306: Frear
307: Levantar
308: Nadar ¦ Pular
310: Pular
311: Nadar
312: Subir
```

**G/Game/OpenRegion.swift**

```text
80: Rota em pausa. Retome em Jornada quando quiser.
114: Praça de Cafarnaum ¦ Siga a pé pelas ruas da vila.
115: Praça de  ¦ Siga a pé pela estrada.
116: A pé pela estrada ou de barco pelo lago.
```

**G/Game/ReliefMap.swift**

```text
160: Mar da Galileia
161: Cafarnaum
```

**G/Game/Stance.swift**

```text
45: Marcos 1:17
48: Marcos 1:17
```

**G/Game/StreetGestures.swift**

```text
28: O meu campo tem caminho, pedra e terra boa. Acho que eu também. ¦ Quanta semente minha já ficou para os pássaros!
29: Conheço bem esses espinhos. Tenho alguns para arrancar. ¦ Quero que a minha terra seja boa.
30: Vou contar em casa o que ouvi aqui. ¦ Ninguém me falou assim antes, no meio da rua. ¦ Parei só um instante e acabei ficando.
32: Posso ir com você um pouco? ¦ Vou na mesma direção. Posso acompanhar você?
33: Eu iria, mas as minhas pernas já não acompanham você. ¦ Vá na paz. Eu ando devagar demais para ir junto.
34: Vou com você. ¦ Vou, sim. Hoje não me esperam cedo. ¦ Eu acompanho você até ali.
35: Daqui eu volto. A paz esteja com você. ¦ Foi bom andar com você. O meu caminho é por ali. ¦ Preciso voltar. Até outro dia!
36: Está escurecendo. Vou para casa. A paz esteja com você.
37: Eu ainda não tinha comido hoje. A paz esteja com você. ¦ Você me serviu primeiro. Não vou esquecer.
38: Que pão bom! A paz esteja com a sua casa. ¦ Um pedaço para mim e um pouco para quem ficou em casa. ¦ Pão repartido tem outro gosto.
39: Ainda penso no que você ensinou. ¦ Contei em casa o que ouvi de você na rua. ¦ Quando você ensinar outra vez, eu paro para ouvir.
40: Você repartiu o seu pão comigo. Eu me lembro. ¦ Desde aquele pão, também reparto o meu.
41: Foi bom andar com você naquele dia. ¦ Se precisar de companhia no caminho, me chame.
57: Você não tem pão. Asse um no forno de casa ou compre na banca do padeiro.
58: Levante-se para repartir o pão.
59: Não há ninguém por perto para receber o pão.
62: Já há gente bastante caminhando com você.
65: Os seus discípulos já caminham com você. Para chamar mais alguém, fique de frente para a pessoa. ¦ Fique de frente para alguém que esteja livre.
111: A rua aqui é estreita. Num lugar aberto, mais gente se junta.
384: Encerrar o ensino
385: Próximo versículo
388: Seguir seu caminho
```

**G/Game/Telling.swift**

```text
13: Poço ¦ Mova o analógico para soltar.
15: Jumento ¦ Chegue pela lateral ¦ Carinho no pescoço
16: Para parar, mova-se ou escolha Cancelar carinho.
30: Rota · etapa \($0.leg) de \($0.total)
31: Entregue o jarro
32: Aproxime-se de uma banca para negociar.
34: Use Subir para apoiar as mãos na pedra e passar para o outro lado.
35: Siga a marca de entrega no mapa. ¦ Visite uma casa ou converse com um morador. ¦ Abra Jornada no menu para começar uma rota.
```

**G/Game/Wayfaring.swift**

```text
98: Solte a corda antes de seguir a pé
99: Termine o carinho para seguir a pé
100: Desça do jumento para seguir a pé
103: Volte a pisar em terra firme para seguir
118: Toque em 4× para acelerar. Mova o analógico para parar. ¦ Mova o personagem para assumir o controle.
124: Viagem acelerada. O passo volta ao normal perto do destino. ¦ Velocidade normal.
134: Caminhada manual. O destino continua no mapa.
164: Passagem ocupada. Contorne o obstáculo ou atualize a rota no mapa.
182: Fim do percurso.
234: O caminho mudou. Você voltou à praça de Cafarnaum.
240: A posição desta visita não pôde ser salva neste aparelho.
309: Não há terra firme por perto. Nade até a margem ou até um barco.
310: O ponto de volta está ocupado. Espere a passagem liberar e tente de novo.
319: Você voltou a um ponto seguro. A jornada continua.
```

**G/Healing/Ailment.swift**

```text
22: Tocar os olhos
23: Tomar pela mão ¦ Impor a mão
24: Pôr a mão na testa ¦ Tomar pela mão
25: Tomar a mão ferida
26: Impor as mãos
27: Estender a mão e tocar
28: Tocar o ouvido
29: Ordenar com autoridade
58: Os cegos veem
59: os mancos andam
60: os leprosos são limpos
61: os surdos ouvem
62: Ele tomou sobre si as nossas enfermidades, e levou as nossas doenças.
63: curando toda enfermidade e toda doença no povo.
64: todos os que o tocavam ficavam sarados.
65: Ele expulsou-lhes os espíritos com a palavra, e curou todos os que estavam doentes
72: A luz entra devagar. Ela olha as próprias mãos, depois o rosto que tem à frente. ¦ A luz entra devagar. Ele olha as próprias mãos, depois o rosto que tem à frente.
73: Os pés encontram o chão e o chão sustenta. Ela dá um passo, e mais um. ¦ Os pés encontram o chão e o chão sustenta. Ele dá um passo, e mais um.
74: A febre cede. A respiração se acalma e a cor volta ao rosto.
75: Os dedos se abrem um por um, como se acordassem.
76: As costas se endireitam. Ela vê de novo o alto das casas e o céu. ¦ As costas se endireitam. Ele vê de novo o alto das casas e o céu.
77: A pele fica limpa. A mão que cobria a boca desce, sem medo.
78: Primeiro o vento. Depois as vozes da rua, uma a uma.
79: O tormento a deixou. O tremor passa, e ela fica de pé, em paz. ¦ O tormento o deixou. O tremor passa, e ele fica de pé, em paz.
```

**G/Healing/Encounter.swift**

```text
27: Mãe
180: Devagar, senhor. Quem corre para ele só o assusta.
238: Ouvir · \(own)
277: Chegue com calma. Pare diante dele.
301: Uma palavra, dita sem erguer a voz.
318: Com calma. Mantenha o dedo no botão enquanto a mão repousa.
335: A sombra resiste. Ela se encolhe, e o pó gira aos seus pés. ¦ A sombra resiste. Ele se encolhe, e o pó gira aos seus pés.
341: Ainda não. Permaneça firme, sem pressa.
344: Permaneça firme diante dele. Mantenha o dedo no botão.
364: Permaneça firme ¦ Mantenha a mão
574: para ele ¦ para ela ¦ só o assusta ¦ só a assusta ¦ diante dele ¦ diante dela
```

**G/Healing/HealedLife.swift**

```text
8: A paz esteja com você! ¦ É ele! Venha ver, é ele! ¦ Que alegria ver você por aqui! ¦ Bom dia! Hoje eu acordei e agradeci. ¦ Olhe para mim. De pé, no meio da rua!
50: Deixe-me ir um pouco com você.
60: Daqui eu volto. Vão querer ouvir de mim o que aconteceu.
186: Conversar · \(one.name)
187: Receber o pão · \(one.name)
213: Você recebeu um pão.
214: Leve este pão. Foi feito com as minhas mãos, para o seu caminho.
```

**G/Healing/RoadOfMercy.swift**

```text
140: Vocês viram? Eu vi, com estes olhos. ¦ Passo por aqui todo dia. Nunca vi uma coisa dessas. ¦ Corra, vá contar em casa! ¦ Quem é ele, que faz isso no meio da rua?
141: Eu trazia água para essa pessoa. Todo dia, água. ¦ Deus se lembrou da nossa rua.
186: ao norte ¦ a nordeste ¦ a leste ¦ a sudeste ¦ ao sul ¦ a sudoeste ¦ a oeste ¦ a noroeste
193: Fica a uns \(steps) passos daqui, \(Self.winds[((i % 8) + 8) % 8]).
195: Se é você quem cura, procure \(s.seen). \(place)
196: Você já viu \(s.seen)? \(place) Ninguém mais sabe o que fazer.
197: Eu pensava agora em \(s.seen). \(place)
207: Todos falam disso. Quando o sol se puser, vão levar os doentes à porta da casa de Simão.
218: À porta da casa de Simão
```

**G/Healing/SunsetCrowd.swift**

```text
46: Ele curou muitos que se achavam mal de diversas enfermidades, e expulsou muitos demônios.
```

**G/Home/BedPlay.swift**

```text
19: Deitar-se
22: Sentar-se e descansar
30: Chegue mais perto da cama, com as mãos livres.
```

**G/Home/BedRest.swift**

```text
92: Parar
93: Levantar
```

**G/Home/DayClock.swift**

```text
44: Madrugada
45: Amanhecer
46: Manhã
47: Meio-dia
48: Tarde
49: Entardecer
50: Noite
```

**G/Home/HomeDays.swift**

```text
41: As horas passam até a manhã seguinte. ¦ As horas passam até o entardecer. ¦ As horas passam até a noite.
62: \(home.clock.day)º dia em Cafarnaum. A vila acordou.
102: O azeite da lamparina acabou. Pela manhã ela é abastecida.
```

**G/Home/HomeHouse.swift**

```text
7: Casa de Jesus
```

**G/Home/HomeTale.swift**

```text
6: Mateus 4:13 conta que ele foi morar em Cafarnaum. Qual era a casa, ninguém sabe: esta é uma escolha do jogo.
22: Ali há pão, água, fogo e uma cama. À noite, deite-se para chegar ao dia seguinte.
```

**G/Objects/ObjectHands.swift**

```text
17: Toque para pousar. Segure e solte para arremessar.
61: Segure para lançar ¦ Solte para lançar ¦ Pousar
63: Arremessar
81: Pegar 
```

**G/Objects/ObjectKind.swift**

```text
27: rolo de corda
29: jarro de barro
30: cesto de pães
31: cesto de frutas
32: cesto de grãos
33: bandeja de peixe
36: ânfora cheia
37: saco de grãos
155: \(f.ids.count) ids, \(f.poses.count) poses
157: pose of \(id)
```

**G/Roofs/RoofVisit.swift**

```text
99: Assumir controle ¦ Parar corrida
100: Interromper ¦ Voltar ao chão ¦ Voltar ao alto
102: Cruzar o vão
114: Subir ao terraço ¦ Descer a escada
135: TERRAÇOS DE CAFARNAUM
138: Recuando da borda ¦ Rumo à casa \(to.home + 1)
139: Espere a passagem ficar livre antes de tentar outra vez. ¦ Mova-se ou pule para assumir o controle.
142: Aguarde a passagem ¦ Você pode esperar ou voltar pela escada.
143: Subindo ao terraço ¦ Voltando à rua
144: A subida e a descida são automáticas. Use a ação para voltar.
147: Casa \(terrace.home + 1)
148: Para saltar até a casa em frente, corra e pule da beirada ou escolha Cruzar o vão.
149: Aproxime-se do alto da escada para descer. Você também pode pular da borda.
```

**G/Shore/BenchRest.swift**

```text
37: Levantar ¦ Parar
```

**G/Shore/StoneSkipping.swift**

```text
7: Quicar pedrinha
96: Erga um pouco a câmera. ¦ Abaixe um pouco a câmera.
97: 1 quique ¦ Novo recorde pessoal! ¦ Seu recorde é \(record).
```

**G/Story/Bible.swift**

```text
25: Vivido ¦ Agora ¦ A seguir
27: Luke ¦ John
39: Volte a \($0)
43: Vá ao pátio para começar a ensinar.
44: Conheça o destino seguinte. Esta cena ainda está em preparação.
```

**G/Story/Places.swift**

```text
9: Lugar com fonte
10: Posição escolhida pelo jogo
11: Nome do jogo sobre o relevo real
33: Margem do \(ep.lugar)
34: Redes de \(simao.nome) e \(andre.nome)
35: Barco de \(zebedeu.nome)
37: Mirante do \(ep.lugar)
```

**G/Story/Story.swift**

```text
93: Lugares encontrados: \(region.found.count) de \(region.places.count).
94: Todos os \(region.places.count) lugares desta região foram encontrados.
95: \(count) O mais próximo por encontrar fica a \(Region.wind($0.place.at.x - pos.x, $0.place.at.z - pos.z)).
104: Explore a região ¦ Encontre os lugares da região
107: O episódio termina aqui. A região continua aberta para caminhar.
110: Volte a \(home ?? "onde a caminhada começou")
114: Os que foram chamados agora caminham com ele. A trilha sobe de volta à vila.
115: Suba pela trilha até as casas.
```

**G/Story/Teaching.swift**

```text
23: vieram à casa de [^,.;]+
24: vieram à 
41: Ensinar
128: Siga para a \(name!) ¦ Explore a cidade
130: O que ainda se passa na sinagoga (\(d.a_seguir.ref_pt)) não é encenado nesta versão.
131: Esta é a casa que o jogo escolheu para o versículo. A cena ainda está em preparação.
132: O radar aponta a casa que o jogo escolheu para o versículo. A cena de lá ainda está em preparação.
133: A continuação da história ainda está em preparação.
139: Vá ao lugar onde a cidade se reúne ¦ Comece a ensinar
142: Chegou o sábado. O caminho agora leva ao lugar onde a cidade se reúne.
143: O lugar fica logo adiante, no pátio aberto. ¦ Siga pela rua, entre as casas, até o pátio.
148: Este pátio representa o lugar de reunião da cidade. A posição é uma escolha do jogo.
149: Toque em \(Self.action) para começar.
```

**G/Story/VillageMap.swift**

```text
12: Cesto de grãos
13: Jarro de água
14: Moinho
15: Forno
16: Lamparina
17: Esteira
24: Entrega · 
40: Meu destino
60: Mesa de artesanato
61: Cais
```

**G/Story/VillageTasks.swift**

```text
10: Do grão ao pão ¦ Você moeu os grãos e assou seu próprio pão.
11: Bichos do quintal ¦ A galinha recebeu grãos e o jumento bebeu água.
12: Da olaria à feira ¦ Você entregou o jarro, comprou figos e deu um presente.
13: Mãos de artesão ¦ Você pegou uma peça e a acomodou na mesa.
14: Pesca no cais ¦ Você recolheu a rede no melhor momento.
15: Luz na janela ¦ Você iluminou uma casa depois de anoitecer.
22: Banca de grãos
23: Poço
24: Moinho
25: Forno
26: Galinha
27: Jumento
28: Entrega
29: Olaria
30: Banca de frutas
31: Padaria
32: Mesa de artesanato
33: Cais
34: Esteira
35: Lamparina
93: Ofício concluído · 
136: Leve o jarro até a banca indicada no mapa. ¦ Apoie a peça em um lugar livre da mesa.
137: Busque grãos na banca da feira. ¦ Encha o cantil no poço da vila.
140: Volte ao jogo e espere o pão assar. ¦ Volte ao jogo e espere o moinho parar.
141: Coma um pão na esteira para abrir espaço.
142: Use parte da farinha antes de moer mais.
143: Moa os grãos e guarde a farinha para o forno.
144: Use água e farinha para assar o pão.
146: Ofereça grãos a uma galinha do quintal.
147: Dê água do cantil ao jumento.
150: Ofereça os figos à padeira ou a outro morador.
151: Compre figos na feira para dar de presente.
152: Aceite uma entrega para ganhar moedas.
155: Pegue uma peça e coloque-a de volta na mesa.
159: Para uma pesca farta, espere “Puxar agora!” na tela. ¦ Lance a rede e puxe quando a água se agitar.
161: Descanse na esteira até anoitecer.
162: Acenda a lamparina. Se já estiver acesa, apague e reacenda.
```

**G/Temple/TemplePlay.swift**

```text
9: Bíblia Livre · \(ref)
```

**G/Temple/TempleSimulation.swift**

```text
360: Viajar à Galileia
361: Olhar o portão ¦ Ver Jerusalém
369: Pátio
370: Pátio
372: Mesa ¦ Cadeira
377: \(name) · \(max(1, Int(distance(at, hero.pos).rounded()))) m
```

**G/Weather/Climate.swift**

```text
9: Tempo bom
10: Vento
11: Nublado
12: Chuva
13: Temporal
```

**G/Well/WellDraw.swift**

```text
63: Chegue à borda
64: Cantil cheio ¦ Puxe o balde ¦ Encha o cantil
71: Puxar com força ¦ Soltar a corda ¦ Cancelar
95: Falta espaço na borda. Dê a volta ou espere a passagem liberar.
105: Você interrompeu a coleta.
```

**G/Well/WellVisit.swift**

```text
73: Pedir o caminho do poço
88: Agradecer · 
90: Encerrar a caminhada
93: Dispensar guia
94: Seguir por conta própria
95: Acompanhar · 
102: A passagem até o poço está ocupada. Tente outra pessoa ou marque um poço no mapa.
118: Aproxime-se para retomar a caminhada juntos.
127: A caminhada terminou.
151: A rua ficou cheia. Procure o poço no mapa.
152: O guia voltou para a praça.
201: Dê um passo para o lado. Depois, escolha Acompanhar.
213: Poço do bairro
215: Dê um passo para o lado ¦ Agradeça a quem ajudou ¦ Aproxime-se e tire água
216: Seu guia está esperando ¦ Aguarde a passagem ¦ A caminho do poço ¦ Acompanhe o guia
217: Dê espaço ao guia e volte a acompanhá-lo. ¦ O poço fica ao lado do guia. Use a ação Tirar água.
218: Aproxime-se para continuar. ¦ Contorne o obstáculo e escolha Acompanhar.
219: Mova-se para assumir o controle. ¦ Dê alguns passos na direção do guia.
```

**App/GameModel.swift**

```text
31: Pular
320: Este aparelho não oferece Metal.
343: O esqueleto do herói não é o que o jogo conhece.
643: \(game.home.clock.day)º dia em Cafarnaum
758: Cafarnaum
760: Grãos \(life.bag.grain)   Água \(life.bag.water)   Farinha \(life.bag.flour)   Pão \(life.bag.bread)
761:    Figos \(life.trade.figs)
763: Moendo os grãos ¦ Assando o pão
769: Cafarnaum ainda não abriu.
773:  · abriu em %.0f s
838: \(game.home.clock.day)º dia · \(game.hourLabel)
839: Moedas ¦ Grãos ¦ Água
840: Farinha ¦ Pão ¦ Figos
```

**App/GrandTestamentApp.swift**

```text
42: Preparando Cafarnaum…
54: Cafarnaum
60: Pular a chegada
83: Você já viveu este episódio. A vila, os ofícios e os lugares da região continuam abertos.
84: Desça até o lago, em Cafarnaum. O lado esquerdo da tela anda; o direito olha em volta.
86: Explorar a região ¦ Continuar ¦ Começar
87: Jogar de novo ¦ Começar do zero
88: Retomar exploração
89: Explorar a partir da praça ¦ Explorar a Galileia ¦ Explorar Cafarnaum
91: Escolher uma missão
92: Texto bíblico: Bíblia Livre (BLIVRE), CC BY 4.0 BR.
98: O jogo não abriu ¦ Nada foi perdido.
100: Tentar novamente
```

**App/HUDView.swift**

```text
32: Narrativa do jogo
40: O progresso não está sendo salvo neste aparelho.
45: Diagnóstico · mundo sem o herói
69: Narrativa do jogo
84: Lugar encontrado
102: Voltar ao passo normal ¦ Acelerar a viagem
108: Menu
120: Entrega do jarro · \(metres) m
147: Fechar ¦ Gestos
154: Fechar os gestos ¦ Gestos
172: Trocar ação
180: Nadar
244: Terminar: \(gesture.id.label)
245: Agora não. \(gesture.refusal)
```

**App/MapView.swift**

```text
208: Mapa da região. Toque para marcar um destino.
232: Onde estou
233: Região
234: Remover marca
237: Seguir
238: Ele anda sozinho até a marca. Mova o analógico para parar.
240: Viajar a Jerusalém
241: Outra região: Casa de oração, Mateus 21:12–13
243: \(favour.objective) · marcar rumo
252: A seta do jogo aponta para lá.
254: \(pin.label) · \(length(straight)) em linha reta. Procurando o caminho a pé…
255: \(pin.label) · \(length(metres)) a pé. 
258: Toque numa casa, numa banca ou em terra firme para marcar um destino.
302: Sem acesso aqui. Toque em terra firme ou em uma entrada.
353: Praça de 
```

**App/MenuView.swift**

```text
5: Jornada ¦ Missões ¦ Mapa ¦ Bíblia ¦ Ofícios ¦ Ajustes
28: Voltar ao jogo
108: Agora
112: Abrir mapa
113: Ler a passagem
118: Missões
119: \(model.missions.filter(\.isLived).count) de \(model.missions.count) passagens vividas
120: Ainda por viver: \(next.title) · \(next.reference)
121: Ver todas as missões
126: Lugares da região
136: Ficou preso?
137: Você volta ao último ponto em terra firme sem perder o progresso.
138: Voltar a lugar seguro
140: O progresso fica salvo neste aparelho.
141: O progresso não está sendo salvo neste aparelho.
148: Rota · etapa \(r.leg) de \(r.total) ¦ Rota entre as cidades
151: Narrativa do jogo
153: Pausar a rota
154: Retomar a rota ¦ Começar a rota
159: Lugares encontrados
160: Jarro entregue ¦ Jarros entregues
161: Cafarnaum
185: Próximo passo ¦ Passagem vivida
190: No jogo: \(PlayerText.settled(step.objective))
192: Esta passagem foi vivida até o fim.
194: Bíblia Livre
196: A história em ordem
202: Você está aqui ¦ Vivida
218: Também em: \(m.others.joined(separator: " · ")).
223: Antes desta passagem ¦ Para ler
242: Episódio jogável
244: Jerusalém · \(passage.ref_pt)
246: Bíblia Livre · \(passage.ref_pt)
247: Esta passagem foi vivida até o fim.
248: Jogar episódio
253:  Esta passagem aparece depois de “\(after)” pela ordem de \($0); a relação exata com os relatos dos outros evangelhos não é fixada.
254: Roteiro de leitura do Bíblia Conectada: uma ordem editorial ampla, não uma cronologia histórica harmonizada.
270: Bolsa
286: Ofícios da vila
301: Marcar no mapa: \(place.label)
303: Concluído
318: Som do jogo
319: O jogo respeita a chave de silêncio do iPhone e não interrompe a sua música.
323: Ver a abertura
324: Do nascimento até a manhã junto ao lago, pelas passagens. Dura menos de um minuto.
328: Sensibilidade da câmera: \(Int(model.sensitivity))%
332: O dia passa enquanto você joga
333: Manhã, tarde e noite se sucedem, e a vila acompanha a hora. Desligado, a luz fica parada e só muda quando você descansa.
336: Tempo em Cafarnaum
337: Tempo em Cafarnaum
338: Muda sozinho
342: O vento move os panos, as árvores e o lago. No temporal há clarões suaves dentro das nuvens.
345: Qualidade gráfica
346: Qualidade gráfica
347: Automática
351: A nitidez e a fluidez mudam na hora; as texturas, na próxima vez que o jogo abrir. A automática escolhe pelo processador do aparelho. Com o aparelho quente ou em Pouca Energia, o jogo desenha menos.
355: Mostrar medidas
356: Para testes: quadros por segundo, tempo da placa, memória livre e calor, no pé da tela do jogo.
360: Ajuda e contato
361: Dúvida, problema ou sugestão? Escreva para a gente.
364: Escrever para a equipe do jogo
368: Privacidade
369: O jogo não coleta dados, não usa a internet e não tem anúncios nem rastreadores. O progresso e os ajustes ficam neste aparelho e, se você faz backup do iPhone, também na sua cópia de segurança. Se você apagar o jogo, eles saem do aparelho junto.
372: Política de privacidade
373: Abre a página no navegador
376: Fechar créditos ¦ Créditos e licenças
382: Texto bíblico
387: Jolt Physics
398: Essencial
399: Alta
400: Ultra
401: Máxima
```

**App/MiniMap.swift**

```text
22: Abrir o mapa
```

**App/MissionBanner.swift**

```text
61: Missão \(hud.step) de \(hud.steps) ¦ \(hud.title) · \(hud.step) de \(hud.steps)
102: \(hud.objective), feito
107: DISCÍPULOS
151: Bíblia Livre · \(line.ref)
186: MISSÃO CONCLUÍDA
190: Simão, André, Tiago e João deixaram as redes.
191: Narrativa do jogo
192: Continuar explorando
193: Jogar de novo
```

**App/MissionsView.swift**

```text
14: \(lived) de \(list.count) vividas
15: Jogue na ordem que quiser. No mapa, cada losango dourado é o começo de uma delas.
19: O jogo é inspirado nas passagens. O texto bíblico aparece com a etiqueta “Bíblia Livre” e a referência; o resto é “Narrativa do jogo”.
31: Continuar
32: Deixar para depois
52: Vivida
71: Continuar
72: Viver de novo ¦ Do começo ¦ Jogar
130: MISSÃO CONCLUÍDA
136: Narrativa do jogo
138: Próxima: \(next.title)
139: Continuar explorando
141: Continuar explorando
143: Ver todas as missões
```

**App/PrologueView.swift**

```text
127: Pular a abertura
139: Bíblia Livre · \(line.reference)
159: Pular
```

**App/TempleModel.swift**

```text
63: O esqueleto do herói não é o que o jogo conhece.
115: Viajar à Galileia
116: Ver Jerusalém ¦ Olhar o portão
162: O pátio do Templo ainda não abriu.
```

**App/TempleView.swift**

```text
17: Preparando o pátio…
28: Templo de Deus, em Jerusalém
40: Jerusalém · \(data.lugar)
41: Ande à esquerda e arraste à direita para olhar. Toque na seta para localizar o objetivo.
42: Passe pelo portão sul para entrar no pátio. A saída para a Galileia fica no portão leste.
43: Entrar no Templo
44: Episódios
45: Recriação histórica · arte conceitual
50: Portão leste ¦ Jerusalém · \(data.ref_pt)
51: Você chegou à saída do Templo. A viagem leva de Jerusalém de volta à Galileia.
52: Você está em Jerusalém, na Judeia. A viagem de volta começa no portão leste.
53: Ao voltar à Galileia, você retoma \(model.isVisiting ? "a exploração" : "a jornada") no último ponto seguro.
54: Ficar no Templo ¦ Continuar
55: Voltar à Galileia
56: Ver episódios
57: Ao sair antes da conclusão, você recomeça esta passagem na próxima visita.
62: Missão concluída
63: Mateus 21:12
64: Mateus 21:13
65: Bíblia Livre (BLIVRE), CC BY 4.0 BR
66: O mesmo momento em \(data.paralelos.joined(separator: " · ")).
68: Passagem concluída e salva neste aparelho. ¦ Este aparelho não pôde salvar a conclusão.
70: Voltar à Galileia
71: Jogar de novo
72: Episódios
86: O Templo não abriu ¦ Nada foi perdido.
88: Voltar à Galileia
104: Menu do Templo
109: Recriação histórica · arte conceitual
139: Olhar para o objetivo: \(hud.guide)
```

## Anexo C — Missões: o que a faixa e o botão dizem

Cópia mecânica de `ios/Dados/missoes/*.json`. A dica de cada passo está no campo `detalhe`, e as falas no campo `falas` (a coluna conta só as do passo, não as ligadas a um alvo ou a uma escolha); os versículos ficam em `ios/Dados/missoes/textos/`. "padrão" quer dizer que o passo não traz texto de botão e vale o do tipo ([`G/Episodes/EpisodePlay.swift:411-448`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodePlay.swift#L411-L448)).

### 1 · O sábado na sinagoga — Marcos 1:21-28 (`mc-sinagoga.json`)

Lugar: Cafarnaum. Hora e tempo: morning, fair. Resumo no cartão: A cidade se reúne para ouvir. No canto mais escuro da sala, um homem não consegue ficar quieto.

| Passo | Tipo | Objetivo | Botão | Falas |
| --- | --- | --- | --- | --- |
| 1 | ir | Vá até a sinagoga | padrão | 1 |
| 2 | ir | Entre na sinagoga | padrão | 1 |
| 3 | cena | Ensine as três partes da sala | padrão | 0 |
| 4 | escutar | Veja quem gritou | padrão | 2, 2 da Bíblia |
| 5 | abrir | Chegue até o homem | padrão | 1 |
| 6 | cuidar | Livre o homem | padrão | 0 |
| 7 | levantar | Tome o homem pela mão | padrão | 1 |
| 8 | conduzir | Leve o homem até o pai dele | padrão | 0 |
| 9 | escutar | Ouça o povo | padrão | 1, 1 da Bíblia |
| 10 | ir | Saia para o largo | padrão | 1 |

Fim: O homem do canto voltou a ter lugar entre os vizinhos. Aos sábados é ele quem abre a porta da sinagoga.

### 2 · A cidade à porta — Marcos 1:29-34 (`mc-sogra.json`)

Lugar: Cafarnaum. Hora e tempo: morning, fair. Resumo no cartão: Uma mulher arde em febre na casa de Simão. No fim da tarde, quem está doente vem bater à mesma porta.

| Passo | Tipo | Objetivo | Botão | Falas |
| --- | --- | --- | --- | --- |
| 1 | acompanhar | Vá com Simão até a casa dele | padrão | 2 |
| 2 | escutar | Ouça a família | padrão | 2, 1 da Bíblia |
| 3 | levar | Leve água até o quarto | padrão | 1 |
| 4 | levantar | Tome a mulher pela mão | padrão | 0 |
| 5 | esperar | Fique com a família | Ficar com a família | 1 |
| 6 | ir | Vá até a porta | padrão | 1, 1 da Bíblia |
| 7 | abrir | Alcance quem ficou atrás da multidão | padrão | 1 |
| 8 | conduzir | Traga a maca até a porta | padrão | 1 |
| 9 | cada | Cure os que esperam à porta | padrão | 0 |
| 10 | ir | Entre na casa de Simão | padrão | 1 |

Fim: A mulher que estava de cama voltou a servir a casa. À porta dela ficaram vizinhos que chegaram doentes e agora contam o que viveram.

### 3 · Ainda escuro — Marcos 1:35-39 (`mc-deserto.json`)

Lugar: Cafarnaum e o monte acima do lago. Hora e tempo: night, fair. Resumo no cartão: A casa dorme. Antes que alguém acorde, ele sai para um lugar onde não há ninguém.

| Passo | Tipo | Objetivo | Botão | Falas |
| --- | --- | --- | --- | --- |
| 1 | cena | Saia sem acordar ninguém | padrão | 0 |
| 2 | ir | Suba até a última casa | padrão | 0 |
| 3 | levar | Leve o pão ao vigia | Entregar o cesto | 0 |
| 4 | ir | Suba até o lugar deserto | padrão | 1 |
| 5 | gesto | Ore | padrão | 0 |
| 6 | cena | Deixe que o encontrem | padrão | 2 |
| 7 | escutar | Ouça Simão | padrão | 2, 2 da Bíblia |
| 8 | escolher | Escolha para onde olhar | padrão | 1 |
| 9 | ir | Tome o caminho das aldeias | padrão | 1 |

Fim: Ele não voltou para onde já o esperavam. Foi para onde ainda não o conheciam.

### 4 · Se quiseres — Marcos 1:40-45 (`mc-leproso.json`)

Lugar: Estrada ao norte de Cafarnaum. Hora e tempo: morning, rain. Resumo no cartão: Chove na estrada das aldeias. Fora da cidade vive um homem de quem ninguém pode chegar perto.

| Passo | Tipo | Objetivo | Botão | Falas |
| --- | --- | --- | --- | --- |
| 1 | levar | Leve o cesto até o lugar combinado | padrão | 3 |
| 2 | escolher | Decida o que fazer com os que vieram | padrão | 1 |
| 3 | cena | Chegue perto do homem | padrão | 0 |
| 4 | cuidar | Responda ao homem | Estender a mão e tocá-lo | 0 |
| 5 | levar | Entregue o cesto na mão dele | Entregar nas mãos dele | 1 |
| 6 | escutar | Despeça o homem | padrão | 2, 2 da Bíblia |
| 7 | abrir | Saia para um lugar deserto | padrão | 1, 1 da Bíblia |
| 8 | gesto | Receba os que vieram | Receber os que vieram | 0 |

Fim: O homem que vivia fora voltou para casa. Quem o tocou é que ficou do lado de fora da cidade.

### 5 · Pelo telhado — Marcos 2:1-12 (`mc-telhado.json`)

Lugar: Uma casa de Cafarnaum perto da praia. Hora e tempo: morning, fair. Resumo no cartão: A casa está tão cheia que ninguém mais entra. Quatro homens trazem um amigo que não anda.

| Passo | Tipo | Objetivo | Botão | Falas |
| --- | --- | --- | --- | --- |
| 1 | ir | Suba até a casa onde o esperam | padrão | 1 |
| 2 | abrir | Entre na casa | padrão | 0 |
| 3 | cena | Ensine os que vieram | padrão | 0 |
| 4 | cena | Tire dali quem está embaixo do buraco | padrão | 2 |
| 5 | cena | Ajude o leito a descer sem virar | padrão | 1 |
| 6 | gesto | Fale ao homem do leito | Falar ao homem do leito | 1 |
| 7 | procurar | Veja quem ficou calado | Olhar para ele | 0 |
| 8 | gesto | Responda ao que eles não disseram | Perguntar aos escribas | 0 |
| 9 | cuidar | Mande que ele se levante | Mandar que se levante | 1, 1 da Bíblia |
| 10 | acompanhar | Saia com ele | padrão | 1, 1 da Bíblia |

Fim: Naquela tarde ele desceu a rua com o leito nas costas, e quem estava na porta de casa se levantou para ver. O Evangelho não diz de quem era a casa cheia: esta, perto da praia, é uma escolha do jogo.

### 6 · A mesa de Levi — Marcos 2:13-17 (`mc-levi.json`)

Lugar: Cafarnaum. Hora e tempo: morning, fair. Resumo no cartão: No caminho do cais, todos passam longe do homem que cobra os impostos. Hoje alguém para diante da mesa dele.

| Passo | Tipo | Objetivo | Botão | Falas |
| --- | --- | --- | --- | --- |
| 1 | ir | Vá até a beira do lago | padrão | 0 |
| 2 | esperar | Ensine quem veio até o lago | Ensinar a multidão | 1 |
| 3 | levar | Leve o cesto do pescador ao posto de impostos | padrão | 1 |
| 4 | cuidar | Pare diante da mesa de Levi | Chamar Levi | 0 |
| 5 | acompanhar | Vá com Levi até a casa dele | padrão | 3 |
| 6 | cena | Chame para dentro quem ficou na rua | padrão | 0 |
| 7 | cena | Sente-se à mesa e parta o pão | padrão | 0 |
| 8 | escutar | Ouça o que dizem à porta | padrão | 1, 1 da Bíblia |
| 9 | procurar | Responda a quem ficou à porta | Responder aos escribas | 0 |
| 10 | levantar | Encontre quem saiu da mesa | padrão | 0 |
| 11 | conduzir | Volte com ele para a casa de Levi | padrão | 0 |

Fim: Levi deixou a mesa dos impostos e abriu a mesa de casa. Gente que ninguém convidava tem agora um lugar nela. O Evangelho não diz onde ficavam o posto e a casa: esses lugares são do jogo.

### 7 · A mão que ele escondia — Marcos 3:1-6 (`mc-mao.json`)

Lugar: Cafarnaum. Hora e tempo: morning, rain. Resumo no cartão: Sábado de chuva na sinagoga. No banco da parede, um pedreiro cobre a mão direita com a esquerda para que ninguém pergunte.

| Passo | Tipo | Objetivo | Botão | Falas |
| --- | --- | --- | --- | --- |
| 1 | acompanhar | Acompanhe o velho construtor até a sinagoga | padrão | 2 |
| 2 | cuidar | Ampare o velho construtor nos degraus | Amparar o velho construtor | 1 |
| 3 | conduzir | Leve o velho construtor ao lugar dele | padrão | 0 |
| 4 | procurar | Encontre o homem da mão definhada | Falar com ele | 0 |
| 5 | cena | Chame o pedreiro para o meio | padrão | 0 |
| 6 | cena | Pergunte a quem observa | padrão | 0 |
| 7 | cuidar | Volte ao homem que espera no meio | Estende a tua mão | 0 |
| 8 | escutar | Fique com ele | padrão | 2, 1 da Bíblia |
| 9 | esperar | Saia da sinagoga e espere o dia nascer | Esperar o dia nascer | 0 |
| 10 | levar | Leve água para a massa do muro | Entregar a água | 1 |

Fim: O pedreiro voltou ao muro do pátio, e o velho construtor voltou a reclamar do prumo dele. O Evangelho não conta o ofício do homem: isso é do jogo.

### 7,5 · Os doze — Marcos 3:13-19 (`mc-monte.json`)

Lugar: Um monte acima de Cafarnaum. Hora e tempo: sunset, windy. Resumo no cartão: Muita gente o segue. No fim da tarde ele sobe o monte e chama alguns pelo nome.

| Passo | Tipo | Objetivo | Botão | Falas |
| --- | --- | --- | --- | --- |
| 1 | cena | Chame os que você quer com você | padrão | 0 |
| 2 | escolher | Responda ao homem que se levantou | padrão | 1 |
| 3 | cena | Suba o monte e chame quem falta | padrão | 0 |
| 4 | levantar | Volte e procure Tadeu | Tomar Tadeu pela mão | 1 |
| 5 | acompanhar | Suba com Tadeu | padrão | 0 |
| 6 | cena | Ponha a mão no ombro de cada um | padrão | 2, 2 da Bíblia |
| 7 | gesto | Fique com eles | Partir o pão com eles | 1 |

Fim: Ele podia ter mandado os doze para longe naquela mesma noite. Primeiro quis que ficassem com ele.

### 8 · O semeador na praia — Marcos 4:1-20 (`mc-semeador.json`)

Lugar: Cafarnaum. Hora e tempo: morning, fair. Resumo no cartão: A praia fica pequena para tanta gente. De um barco, com um campo semeado à vista de todos, uma história fala de quatro terras.

| Passo | Tipo | Objetivo | Botão | Falas |
| --- | --- | --- | --- | --- |
| 1 | levar | Leve o saco de sementes até o campo | padrão | 1 |
| 2 | ir | Vá até a beira do lago | padrão | 0 |
| 3 | cena | Embarque no segundo cais | padrão | 2 |
| 4 | navegar | Reme até ficar diante da multidão | padrão | 0 |
| 5 | cena | Ensine do barco | padrão | 0 |
| 6 | cena | Volte para a terra | padrão | 1 |
| 7 | cena | Mostre as quatro terras | padrão | 1 |
| 8 | cena | Semeie um punhado | padrão | 0 |

Fim: O punhado ficou na terra boa. Volte daqui a uns dias e veja o que nasceu. O Evangelho diz apenas que foi junto ao mar: este campo e esta praia são escolhas do jogo.

### 9 · A travessia da tarde — Marcos 4:35-41 (`mc-tempestade.json`)

Lugar: Mar da Galileia. Hora e tempo: sunset, fair. Resumo no cartão: No fim de um dia inteiro ensinando, um barco sai para a outra margem. O vento desce das colinas, e ele dorme na popa.

| Passo | Tipo | Objetivo | Botão | Falas |
| --- | --- | --- | --- | --- |
| 1 | gesto | Chame os seus para atravessar o lago | Chamar para a outra margem | 0 |
| 2 | levar | Leve o jarro vazio até o barco | padrão | 1 |
| 3 | cena | Embarque no segundo cais | padrão | 0 |
| 4 | navegar | Reme para o lago aberto | padrão | 0 |
| 5 | cena | Entregue os remos e descanse na popa | padrão | 1 |
| 6 | cena | Mantenha a proa contra as ondas e tire a água | padrão | 1 |
| 7 | cena | Acorde o Mestre | padrão | 0 |
| 8 | cena | De pé, fale ao vento e ao mar | padrão | 0 |
| 9 | cena | Fale aos que estão no barco | padrão | 0 |

Fim: O barco é seu: reme, ou volte ao cais. O Evangelho não diz de que praia saíram nem onde o vento os alcançou. O barco do jogo tem quase o tamanho do que foi achado na lama do lago, em Ginosar, em 1986.

### 10 · O homem que ninguém segurava — Marcos 5:1-20 (`mc-sepulcros.json`)

Lugar: Margem leste do lago. Hora e tempo: morning, windy. Resumo no cartão: Do outro lado do mar, um homem vive entre sepulturas. Já tentaram prendê-lo com ferro. Ninguém tentou parar e esperar por ele.

| Passo | Tipo | Objetivo | Botão | Falas |
| --- | --- | --- | --- | --- |
| 1 | procurar | Fale com o homem que faz sinal na trilha | Falar com ele | 0 |
| 2 | cena | Suba e olhe o que ficou pelo caminho | padrão | 1, 1 da Bíblia |
| 3 | cena | Vá até a clareira, diante das sepulturas | padrão | 0 |
| 4 | cena | Fique diante dele | padrão | 1, 1 da Bíblia |
| 5 | levantar | Dê a mão a ele | padrão | 0 |
| 6 | levar | Traga para ele o jarro que deixaram no caminho | Dar de beber | 0 |
| 7 | cuidar | Vista-o com a túnica da trouxa | Vestir a túnica nele | 0 |
| 8 | escutar | Fique ao lado dele | padrão | 4, 3 da Bíblia |
| 9 | conduzir | Volte para o barco | padrão | 2 |
| 10 | cuidar | Responda a ele | Enviá-lo para casa | 0 |
| 11 | escutar | Espere mais um instante | padrão | 2 |

Fim: Ele quis entrar no barco e foi mandado para casa, com o que contar. A irmã é do jogo. O lugar também é uma escolha: os manuscritos dizem Gadarenos, Gerasenos ou Gergesenos, e o jogo segue a tradição antiga de Kursi.

### 11 · A mão na roupa — Marcos 5:24-34 (`mc-manto.json`)

Lugar: Cafarnaum. Hora e tempo: morning, windy. Resumo no cartão: Uma multidão aperta Jesus na rua estreita. Alguém toca a roupa dele sem dizer nada, e só ele percebe.

| Passo | Tipo | Objetivo | Botão | Falas |
| --- | --- | --- | --- | --- |
| 1 | conduzir | Suba a rua com a multidão | padrão | 2 |
| 2 | levar | Pegue o cesto do homem idoso | Devolver o cesto | 2 |
| 3 | cena | Siga até o largo | padrão | 2, 2 da Bíblia |
| 4 | procurar | Procure quem tocou a sua roupa | padrão | 2, 2 da Bíblia |
| 5 | escutar | Ouça toda a verdade | padrão | 3, 1 da Bíblia |
| 6 | levantar | Levante a mulher | padrão | 0 |
| 7 | acompanhar | Vá com ela até a porta de casa | padrão | 2 |

Fim: No meio de tanta gente, ele parou por uma só pessoa e a chamou de filha. Ela voltou para casa pela rua cheia, sem se esconder de ninguém.

### 12 · Grama verde — Marcos 6:30-44 (`mc-paes.json`)

Lugar: Encosta de Tabgha. Hora e tempo: morning, fair. Resumo no cartão: Eles procuravam descanso e acharam uma multidão com fome. A tradição guarda a memória dos pães em Tabgha desde o século IV; Lucas fala de Betsaida. O jogo mostra só algumas das rodas de gente.

| Passo | Tipo | Objetivo | Botão | Falas |
| --- | --- | --- | --- | --- |
| 1 | ir | Suba até a multidão | padrão | 2 |
| 2 | esperar | Ensine a multidão | Ensinar | 1, 1 da Bíblia |
| 3 | escutar | Responda aos discípulos | padrão | 3, 2 da Bíblia |
| 4 | procurar | Veja o que os discípulos acharam | Ouvir o que ele achou | 0 |
| 5 | cena | Faça sentar a todos em grupos | padrão | 1, 1 da Bíblia |
| 6 | gesto | Tome os pães e abençoe | Levantar os olhos e abençoar | 0 |
| 7 | gesto | Parta os pães | Partir os pães | 0 |
| 8 | cena | Dê os cestos aos discípulos | padrão | 0 |
| 9 | cena | Recolham os pedaços que sobraram | padrão | 1, 1 da Bíblia |

Fim: A encosta demora a esvaziar. Quem veio correndo volta devagar, e doze cestos ficam na grama para contar o que houve.

### 13 · Contra o vento — Marcos 6:45-52 (`mc-sobre-o-mar.json`)

Lugar: Lago da Galileia. Hora e tempo: sunset, fair. Resumo no cartão: Despeça a multidão, suba ao monte para orar e vá até os discípulos, que remam contra o vento. Marcos fala de Betsaida e não diz de onde o vento soprava: no jogo ele vem do oeste, e a praia da chegada é escolha do jogo.

| Passo | Tipo | Objetivo | Botão | Falas |
| --- | --- | --- | --- | --- |
| 1 | cena | Mande os discípulos subirem no barco | padrão | 1 |
| 2 | cada | Despeça a multidão | padrão | 1 |
| 3 | ir | Suba ao monte | padrão | 0 |
| 4 | gesto | Ore, sozinho no monte | Orar | 0 |
| 5 | cena | Procure o barco no lago | padrão | 1, 1 da Bíblia |
| 6 | cena | Vá até eles | padrão | 0 |
| 7 | cena | Fale com eles | padrão | 2, 2 da Bíblia |
| 8 | cena | Suba no barco com eles | padrão | 0 |
| 9 | navegar | Leve o barco até a praia | padrão | 3, 2 da Bíblia |
| 10 | ir | Desça à praia | padrão | 1 |

Fim: Eles remaram a noite inteira contra o vento, e ele foi até eles andando. O barco ficou na praia do oeste: você pode voltar a usá-lo quando quiser.

### 14 · Abre-te — Marcos 7:31-37 (`mc-decapolis.json`)

Lugar: Margem de Decápolis. Hora e tempo: morning, rain. Resumo no cartão: Do outro lado do lago, um homem que não ouve espera no meio de gente que fala por ele. O Evangelho não diz em que ponto da margem foi; o jogo o põe abaixo de Hipos.

| Passo | Tipo | Objetivo | Botão | Falas |
| --- | --- | --- | --- | --- |
| 1 | ir | Desça até a margem do lago | padrão | 2 |
| 2 | escutar | Ouça o que eles pedem | padrão | 3, 1 da Bíblia |
| 3 | cena | Chame o homem sem palavras | padrão | 0 |
| 4 | cena | Leve-o à parte, até a árvore | padrão | 0 |
| 5 | cuidar | Toque os ouvidos dele | Tocar os ouvidos dele | 0 |
| 6 | cuidar | Toque a língua dele | Tocar a língua dele | 0 |
| 7 | gesto | Levante os olhos ao céu | Levantar os olhos ao céu | 0 |
| 8 | cena | Fique com ele | padrão | 2, 1 da Bíblia |
| 9 | acompanhar | Volte com ele até o povo | padrão | 2 |
| 10 | gesto | Peça que não contem a ninguém | Pedir que não contem a ninguém | 1 |

Fim: Ele pediu silêncio, e a notícia correu a margem inteira. Quem passar por ali vai ouvir aquele homem de longe.

### 15 · Pela mão, para fora da aldeia — Marcos 8:22-26 (`mc-betsaida.json`)

Lugar: Betsaida. Hora e tempo: morning, fair. Resumo no cartão: Um cego espera sentado junto ao muro. Leve-o pela mão até o campo: a vista dele volta em dois tempos. O lugar exato de Betsaida ainda é discutido; o jogo a põe no monte acima do lago.

| Passo | Tipo | Objetivo | Botão | Falas |
| --- | --- | --- | --- | --- |
| 1 | acompanhar | Siga o homem que veio chamar você | padrão | 2 |
| 2 | escutar | Ouça o que eles pedem | padrão | 2, 1 da Bíblia |
| 3 | levantar | Tome o homem pela mão | padrão | 0 |
| 4 | cena | Leve-o pela mão para fora da aldeia | padrão | 0 |
| 5 | cuidar | Ponha as mãos sobre ele | Pôr as mãos sobre os olhos dele | 0 |
| 6 | cena | Veja com os olhos dele | padrão | 1, 1 da Bíblia |
| 7 | cuidar | Ponha de novo as mãos sobre os olhos dele | Pôr as mãos de novo | 0 |
| 8 | cena | Veja com os olhos dele | padrão | 1, 1 da Bíblia |
| 9 | acompanhar | Ande com ele até o caminho de casa | padrão | 3, 1 da Bíblia |

Fim: Ele foi para casa pelo campo, sem entrar na aldeia. Quando você passar por ali, vai encontrá-lo trabalhando, de olhos bem abertos.

## Anexo D — Identificadores usados nos testes de tela

| Peça | Identificador | Onde |
| --- | --- | --- |
| mundo (área de toque) | mundo | [App/GameView.swift:43](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/GameView.swift#L43) |
| explorar, missões, retomar | explorar, missoes, retomar-visita | [App/GrandTestamentApp.swift:88-91](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/GrandTestamentApp.swift#L88-L91) |
| ritmo, menu, bolsa | ritmo, menu, bolsa | [App/HUDView.swift:103-116](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/HUDView.swift#L103-L116) |
| ação e pular | acao, pular | [App/HUDView.swift:165](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/HUDView.swift#L165), 180 |
| trocar ação | trocar | [App/HUDView.swift:177](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/HUDView.swift#L177) |
| gestos e cada gesto | gestos, gesto-… | [App/HUDView.swift:155](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/HUDView.swift#L155), 246 |
| radar | radar | [App/MiniMap.swift:22](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/MiniMap.swift#L22) |
| distância | distancia | [App/MissionBanner.swift:67](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/MissionBanner.swift#L67) |
| escolha | escolha-… | [App/MissionsView.swift:98](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/MissionsView.swift#L98) |
| mapa, seguir, viajar | mapa, seguir, viajar-templo | [App/MapView.swift:209-241](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/MapView.swift#L209-L241) |
| fechar menu e abas | fechar, aba-… | [App/MenuView.swift:32](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/MenuView.swift#L32), 70 |
| jornada | ver-missoes, comecar-rota, pausar-rota, lugar-seguro | [App/MenuView.swift:121-154](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/MenuView.swift#L121-L154) |
| ajustes | som, ver-abertura, dia, tempo, medidas, contato, privacidade, politica, creditos | [App/MenuView.swift:318-377](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/MenuView.swift#L318-L377) |
| missões | continuar-missao, deixar-missao, continuar-…, jogar-…, proxima-missao, explorar-depois | [App/MissionsView.swift:31-143](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/MissionsView.swift#L31-L143) |
| abertura | abertura, saltar-abertura | [App/PrologueView.swift:129](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/PrologueView.swift#L129), 165 |
| Templo | entrar-templo, ficar-templo, voltar-galileia, menu, guia, acao | [App/TempleView.swift:43-139](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/TempleView.swift#L43-L139) |
