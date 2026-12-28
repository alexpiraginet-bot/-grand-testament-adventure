[← Planta para Unreal](../README.md)

# 06 · Imagem, materiais e orçamentos

Esta parte explica como o jogo de hoje faz a imagem: a luz de cada hora, a chuva, o lago, a pele, o linho, a poeira. Ao lado de cada coisa, ela diz o que faz o mesmo trabalho no Unreal Engine 5.9, o que o motor já entrega pronto e o que precisa ficar igual. Serve a quem vai cuidar de luz, materiais, efeitos e desempenho. Os orçamentos da [seção 11](#11-orçamentos-e-uso-medido) separam meta, contagem e sugestão: não existe medida feita em aparelho. As palavras que você não conhecer estão no [glossário](../glossario.md).

> **Isto é um plano.** Nenhuma etapa dele foi cumprida no Unreal ainda. Os números desta parte vêm do jogo em Swift, que existe e roda no simulador; ele ainda não rodou num iPhone físico. Ninguém sabe quanto isto custa num iPhone.

**De onde vêm os números.** Foram lidos do código do jogo em Swift no commit público `b6f3773`, do ramo `claude/ios-nativo-swift-250a68`. Quando um documento e o código discordam, vale o código, e a diferença está escrita aqui.

<details>
<summary><b>Conteúdo desta parte</b> (toque para abrir)</summary>

- [0. Como ler](#0-como-ler)
  - [Regras do projeto que tocam a imagem](#regras-do-projeto-que-tocam-a-imagem)
- [1. Conversão para o Unreal](#1-conversão-para-o-unreal)
- [2. Ordem dos passes de hoje](#2-ordem-dos-passes-de-hoje)
  - [Ordem dentro da cena](#ordem-dentro-da-cena)
  - [O pátio do Templo](#o-pátio-do-templo)
- [3. Luz do sol, do céu e das horas](#3-luz-do-sol-do-céu-e-das-horas)
  - [3.1 Conta da luz](#31-conta-da-luz)
  - [3.2 As horas](#32-as-horas)
  - [3.3 O tempo](#33-o-tempo)
  - [3.4 Superfícies molhadas](#34-superfícies-molhadas)
  - [3.5 Fogo, lamparinas e porta](#35-fogo-lamparinas-e-porta)
- [4. Sombras](#4-sombras)
- [5. Céu e nuvens](#5-céu-e-nuvens)
- [6. Ar: névoa, poeira e feixes de sol](#6-ar-névoa-poeira-e-feixes-de-sol)
- [7. Olho, sombra de contato e cores de filme](#7-olho-sombra-de-contato-e-cores-de-filme)
  - [7.1 Sombra de contato (não copiar o método)](#71-sombra-de-contato-não-copiar-o-método)
  - [7.2 O olho](#72-o-olho)
  - [7.3 As cores de filme](#73-as-cores-de-filme)
- [8. Texturas](#8-texturas)
  - [8.1 Doze matérias (`ios/Materiais/`)](#81-doze-matérias-iosmateriais)
  - [8.2 Chão, céu, água, folhas](#82-chão-céu-água-folhas)
  - [8.3 Figuras](#83-figuras)
  - [8.4 Imagens feitas por conta](#84-imagens-feitas-por-conta)
- [9. Materiais](#9-materiais)
  - [9.1 Chão](#91-chão)
  - [9.2 Casas, muros e cascos](#92-casas-muros-e-cascos)
  - [9.3 Cenário](#93-cenário)
  - [9.4 Vento](#94-vento)
  - [9.5 Herói, discípulos e animais](#95-herói-discípulos-e-animais)
  - [9.6 Moradores](#96-moradores)
  - [9.7 Lago](#97-lago)
  - [9.8 Capim, plantas e cobertura do chão](#98-capim-plantas-e-cobertura-do-chão)
  - [9.9 Pegadas](#99-pegadas)
  - [9.10 Poeira, ciscos, chuva, respingos, espuma](#910-poeira-ciscos-chuva-respingos-espuma)
  - [9.11 Panos soltos, redes, cordas e vela](#911-panos-soltos-redes-cordas-e-vela)
- [10. Os quatro níveis de qualidade](#10-os-quatro-níveis-de-qualidade)
- [11. Orçamentos e uso medido](#11-orçamentos-e-uso-medido)
  - [11.1 Metas e contagem no iPhone](#111-metas-e-contagem-no-iphone)
  - [11.2 Limites da prévia](#112-limites-da-prévia)
  - [11.3 O que há para desenhar](#113-o-que-há-para-desenhar)
  - [11.4 Orçamento no Unreal](#114-orçamento-no-unreal)
- [12. Roupa: ClothSheet e Weave como ponto de partida para o Chaos Cloth](#12-roupa-clothsheet-e-weave-como-ponto-de-partida-para-o-chaos-cloth)
  - [12.1 Como o pano do jogo funciona](#121-como-o-pano-do-jogo-funciona)
  - [12.2 Constantes comuns (`Wool`, linhas 60-91)](#122-constantes-comuns-wool-linhas-60-91)
  - [12.3 `Weave`: lã e linho (linhas 94-140)](#123-weave-lã-e-linho-linhas-94-140)
  - [12.4 O corpo sob o pano (linhas 245-257)](#124-o-corpo-sob-o-pano-linhas-245-257)
  - [12.5 Mangas e cabelo](#125-mangas-e-cabelo)
  - [12.6 Passagem para o Chaos Cloth (sugestão inteira)](#126-passagem-para-o-chaos-cloth-sugestão-inteira)
- [13. O que faz cada trabalho no Unreal](#13-o-que-faz-cada-trabalho-no-unreal)
  - [13.1 Não copiar, porque o Unreal já faz](#131-não-copiar-porque-o-unreal-já-faz)
  - [13.2 Tem de ficar igual](#132-tem-de-ficar-igual)
- [14. Ordem de trabalho (sugestão)](#14-ordem-de-trabalho-sugestão)
- [15. Lacunas e diferenças conhecidas](#15-lacunas-e-diferenças-conhecidas)
- [16. Licenças que tocam a imagem](#16-licenças-que-tocam-a-imagem)
- [Anexo A. Materiais do cenário](#anexo-a-materiais-do-cenário)
  - [A.1 Vila: `cenario.bin`](#a1-vila-cenariobin)
  - [A.2 Região: `galileia.bin`](#a2-região-galileiabin)
  - [A.3 Templo: `templo.bin`](#a3-templo-templobin)

</details>

---

## 0. Como ler

| Abreviação | Pasta ou arquivo |
| --- | --- |
| `Shaders:n` | [`ios/App/Shaders.metal`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal), linha n |
| `App/X:n` | `ios/App/X.swift`, linha n |
| `Core/X:n` | `ios/GTACore/Sources/GTACore/X.swift`, linha n |
| `importar.py`, `mapa.py`, `filme.py`, `jogar.py`, `chao.hlsl` | `unreal/ferramentas/`, no projeto Unreal, ainda não publicado |

- **sugestão** marca uma ideia para o Unreal que ninguém experimentou.
- **existe** marca o que o projeto Unreal, ainda não publicado, já tinha na cópia lida na manhã de 28/12/2026; hoje ele pode ter mais. O mesmo vale para `Placings.cpp`, para a ferramenta `GTAExport` e para tudo o que começa por `unreal/`: a citação diz de onde a informação veio, mas o arquivo ainda não pode ser aberto.
- **não encontrado** marca o que foi procurado e não está no código.
- "Suave a→b" quer dizer `smoothstep(a, b, x)`: 0 até a, 1 a partir de b.
- Cores escritas com três números são lineares. Cores em hexadecimal são sRGB e passam por `linearColor` antes da conta.

### Regras do projeto que tocam a imagem

1. Jesus está sempre ereto, em postura de comando, com rosto original. Nenhuma luz, câmera, pano ou nível de detalhe pode curvá-lo ou trocar o rosto.
2. Deus nunca é personagem: não recebe corpo, rosto, voz visível nem figura de luz.
3. Só há pessoas adultas.
4. Citações da Bíblia são literais e levam o rótulo "Bíblia Livre · referência". Falas do projeto levam "Narrativa do jogo".
5. A Bíblia orienta e nunca tranca o mundo. Nenhum efeito visual (névoa, escuridão, parede de poeira) serve de barreira.
6. Não há barreira invisível nem teleporte para resgatar o jogador.
7. Nenhum humano feito de formas simples entra como substituto. Quem não tem arquivo revisado fica fora da cena. No app: "No file means no hero, never another body" ([`App/SceneAssets:221`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/SceneAssets.swift#L221)); as malhas só entram se o hash bater com [`ios/Dados/corpos.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/Dados/corpos.json), `discipulos.json` e `animais.json`.

## 1. Conversão para o Unreal

O jogo usa x para leste, y para cima, z para sul, em metros. O rumo 0 é o norte (z negativo) e cresce no sentido do relógio.

| No jogo | No Unreal | Onde está |
| --- | --- | --- |
| Lugar (x, y, z), m | X = x·100, Y = z·100, Z = y·100, cm | `mapa.py:21-23`, `jogar.py:25-26`, `filme.py:28-29` |
| Giro (qx, qy, qz, qw) | `Quat(-qx, -qz, -qy, qw)` | `mapa.py:134`, `Placings.cpp:18-21` |
| Escala (sx, sy, sz) | (sx, sz, sy) | `mapa.py:135` |
| Rumo de uma figura, rad | yaw = graus(rumo) + `frente` do clipe | `filme.py:236`, `jogar.py:120` |
| Rumo de algo cuja frente é +X (câmera, seta, ator jogável) | yaw = graus(rumo) − 90 | `tools/unreal/tabelas.mjs`, comentário do topo; `jogar.py:268` faz a mesma conta com `atan2(dz, dx)` |
| Direção até o sol (x, y, z), unitária | luz com pitch = −asin(y), yaw = atan2(−z, −x) | conta derivada; não há função pronta |
| Sol pelo rumo e altura em graus | pitch = −altura, yaw = rumo + 90 | conta derivada |
| Normal ou vetor (x, y, z) | (x, z, y) | `chao.hlsl:16` e `:95` |
| Distância, m | ·100, cm | `mapa.py:129` |
| Coeficiente por metro (névoa, água) | ÷100, por cm | conta derivada |

`importar.py` não gira eixos por conta própria. As malhas chegam em GLB (metros, y para cima) e o Interchange faz a troca. Os dois pontos onde ele lida com metros do jogo são o chão, que recupera `xz = uv0 · (768, −768)` (`importar.py:200`), e `chao.hlsl`, que usa `P.z * 0.01` como altura e `N.xzy` como normal.

**Mapas de relevo.** O verde aponta para cima na imagem, menos nos das pessoas. O importador liga `flip_green_channel` em todos os `relevo` que não são de `pessoa…` (`importar.py:65-69`). 

> **Corrigir no Unreal.** Sete materiais do cenário têm o verde para baixo, porque a sua força em y é positiva e o shader a inverte ([`Shaders:1150`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L1150)): `v10`, `v15`, `v27`, `v53`, `r0`, `r5` e `r14`, com as imagens `v_18`, `v_22`, `v_24`, `v_34`, `r_1`, `r_11` e `r_19` (piso das casas, bancas e objetos do mercado). O importador vira o verde de todos, portanto nesses sete o relevo entra de cabeça para baixo: juntas saltam em vez de afundar. A regra certa é virar só quando `forca[1]` é negativo; o número já está em `vila.json` e `regiao.json`. Isto foi lido no código e nos dados, não visto em imagem.

Mapas de relevo empacotados com aspereza no alfa (terra e areia) não passam por essa opção: `chao.hlsl:34-35` resolve no código.

## 2. Ordem dos passes de hoje

`Renderer.draw` ([`App/Renderer:207-243`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Renderer.swift#L207-L243)) prepara os dados e chama os passes nesta ordem. `Screen.finish` ([`App/Screen:441-467`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Screen.swift#L441-L467)) faz a parte final.

| # | Passe | O que faz | Alvo | Onde |
| --- | --- | --- | --- | --- |
| 1 | Sombra 0 | Mapa do sol de perto, 48 × 48 m | profundidade 32 bits, camada 0 | [`App/Renderer:532-569`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Renderer.swift#L532-L569) |
| 2 | Sombra 1 | Mapa do sol de longe, 220 × 220 m | camada 1 | idem |
| 3 | Reflexo da água | Mundo virado, só quando há água ou poça à vista | tamanho da imagem × `mirrorScale` | [`App/Renderer:572-650`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Renderer.swift#L572-L650) |
| 4 | Cena | Todo o mundo, com luz direta | HDR `rgba16Float`, 4 amostras, profundidade invertida | [`App/Renderer:662-791`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Renderer.swift#L662-L791), [`App/Screen:470-492`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Screen.swift#L470-L492) |
| 5 | Olho | Mede a claridade do lugar | 1 × 1, `r16Float` | [`App/Screen:445`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Screen.swift#L445), [`Shaders:2955`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L2955) |
| 6 | Profundidade | Só no simulador | — | [`App/Screen:448`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Screen.swift#L448) |
| 7 | Contato | Sombra de contato e sol no ar, meia resolução | `rgba16Float` | [`App/Screen:449`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Screen.swift#L449), [`Shaders:2858`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L2858) |
| 8 | Contato suave | Junta 4 × 4 vizinhos | `rgba16Float` | [`App/Screen:450`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Screen.swift#L450) |
| 9 | Tons | Contato, feixes, exposição, curva de filme, cópia final das cores | 8 bits | [`App/Screen:451-453`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Screen.swift#L451-L453), [`Shaders:2984`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L2984) |
| 10 | Ampliação | MetalFX espacial, se a imagem é menor que a tela | tamanho da tela | [`App/Screen:457-460`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Screen.swift#L457-L460) |
| 11 | Tela | Cópia | tela | [`App/Screen:463`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Screen.swift#L463) |

No nível essencial os passes 3, 7 e 8 não existem (`mirrorScale` 0, `contactShade` falso).

### Ordem dentro da cena

A ordem abaixo importa no jogo de hoje porque ele desenha direto na imagem. No Unreal só a parte transparente precisa dela; a parte opaca é ordenada pelo motor.

1. Opacos: herói, discípulos e animais; cenário da vila; portas; peças movidas; cordas do poço; cenário da região, vela e bosques; casas; cascos; panos e redes; pessoas; cordas; cobertura do chão; capim; plantas; chão; morros distantes.
2. Céu.
3. Transparentes: lago; manchas de contato; manchas e brilhos do cenário; água do poço; espuma da esteira, redemoinhos, traços e renda; respingos; anéis; véu escuro (`gloom`); halos aditivos; chuva ou poeira do vento; poeira dos passos; ciscos aditivos.

A sombra larga (cascata 1) deixa de fora o que mede menos de 0,5 m, as pessoas, os corpos vivos, a cobertura do chão e as cordas ([`App/Renderer:539-565`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Renderer.swift#L539-L565)). O reflexo só recebe peças do cenário com mais de 0,6 m e até 144 m ([`App/Renderer:594-604`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Renderer.swift#L594-L604), [`Core/Lake:68`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Lake.swift#L68)).

### O pátio do Templo

O Templo tem desenhista próprio (`App/TempleRenderer.swift`): dois mapas de sombra, sem espelho, uma cena, céu fotografado que também brilha na pedra e no metal.

| Valor | Número | Nome | Onde |
| --- | --- | --- | --- |
| Direção até o sol | (0,52; 0,82; 0,56) normalizada | `toSun` | [`Core/Temple/TempleLight:6`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TempleLight.swift#L6) |
| No Unreal | pitch −47,0°, yaw −132,9° | conta da [seção 1](#1-conversão-para-o-unreal) | — |
| Cor e força do sol | `0xfff0d4` × 2,9 | `sun` | [`Core/Temple/TempleLight:7`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TempleLight.swift#L7) |
| Giro da fotografia | 0,38 rad | `turn` | [`Core/Temple/TempleLight:9`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TempleLight.swift#L9) |
| Parte da luz da fotografia que conta | 0,6 | `share` | [`Core/Temple/TempleLight:9`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TempleLight.swift#L9) |
| Luz de cima | `0xcfe0f5` × 1,15 + média da fotografia × 0,6 | `sky` | [`Core/Temple/TempleLight:16`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TempleLight.swift#L16) |
| Luz de baixo | `0x9c8a66` × 1,15 + média × 0,6 | `ground` | [`Core/Temple/TempleLight:17`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TempleLight.swift#L17) |
| Névoa | `0xbfc9d2` | — | [`App/TempleRenderer:106`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/TempleRenderer.swift#L106) |
| Parte da cópia de dia | 0,45 | `film` | [`App/TempleRenderer:94`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/TempleRenderer.swift#L94) |
| Texturas | `clouds-background` 4096×2048 (2048×1024 abaixo de ultra), `clouds-environment` 1024×512 lida em 512×256 | — | `public/textures/sky/` |

No Unreal (**sugestão**): um SkyLight com a fotografia `clouds-environment` como cubemap, girado 0,38 rad (21,8°), no lugar do céu físico, só nesse mapa.

## 3. Luz do sol, do céu e das horas

### 3.1 Conta da luz

Toda superfície opaca usa a mesma conta ([`Shaders:180-224`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L180-L224)):

- Luz difusa = cor/π × (sol × cosseno × sombra + hemisfério × abertura). O hemisfério é a mistura de duas cores, a de baixo e a do céu, pela altura da normal.
- Brilho do sol: GGX com reflexo frontal 0,04 e aspereza mínima α 0,03 ([`Shaders:184`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L184)).
- Não há luz refletida entre superfícies. Um toque de luz do chão no lado escuro dos corpos imita isso: (1; 0,86; 0,68) × 0,17 × altura do sol ([`Shaders:227-229`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L227-L229)).

| Valor | Número | Onde |
| --- | --- | --- |
| Cor do céu | `0xcfe0f5` × zênite da hora ÷ zênite de referência × 1,36 × preenchimento | [`App/Renderer:283`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Renderer.swift#L283) |
| Cor do chão | `0x7d6c4f` × reflexo da hora ÷ reflexo de referência × 1,36 × preenchimento | [`App/Renderer:284`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Renderer.swift#L284) |
| Cor da névoa | `0x9daab9` × névoa da hora ÷ névoa de referência | [`App/Renderer:285`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Renderer.swift#L285) |
| Preenchimento | (`ambient` + `environment`) ÷ 2,10 | [`App/Renderer:278`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Renderer.swift#L278) |
| Referência | zênite `0xdce8ff`, reflexo `0x968061`, névoa `0xbbbdbe` | [`Core/DayLight:16`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/DayLight.swift#L16) |

### 3.2 As horas

O relógio do jogo (`Core/Home/DayClock.swift`): amanhecer 5,0 h, anoitecer 19,0 h, hora filmada 16,12 h (linha 11). Uma hora do jogo dura 90 s de dia e 45 s à noite (linha 15). O dia do sol vai de 4,93 h a 19,07 h ([`Core/Home/DayCourse:70`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/DayCourse.swift#L70)).

| ![Jesus, de costas, num píer de pedra pela manhã. A água é clara, com pedras no fundo, e há barcos à vela e montes ao longe.](../imagens/jogo/07-cais-de-manha.jpg) | ![O mesmo píer ao pôr do sol: céu laranja e rosa, velas refletidas na água e Jesus, de costas, olhando o lago.](../imagens/jogo/08-cais-ao-por-do-sol.jpg) | ![O mesmo píer à noite: céu com estrelas, velas claras pela luz da lua, pequenas lamparinas acesas e Jesus sozinho, de costas.](../imagens/jogo/09-cais-a-noite.jpg) |
|:---:|:---:|:---:|
| O cais de manhã. | O mesmo cais ao pôr do sol. | O mesmo cais à noite, com as lamparinas acesas. |

*O mesmo lugar em três horas. Jogo do iPhone, desenhado na prévia do PC.*

Sol: rumo = 188 + 190,3·t − 72,3·t³ graus, com t = (hora − 12)/7; altura = 58,4·sen(π·(hora − 5)/14) graus ([`DayCourse:8-11`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/DayCourse.swift#L8-L11)). Lua: rumo = 95 + 16,5·t, altura = 8 + 34·sen(π·t/10), com t em horas depois das 19 ([`DayCourse:14-17`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/DayCourse.swift#L14-L17)). A direção anda em passos de 0,25° e nunca desce de 7° ([`DayCourse:58`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/DayCourse.swift#L58), [`:83-87`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/DayCourse.swift#L83-L87)).

Entre duas horas da tabela os valores são misturados em linha reta ([`DayCourse:38-55`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/DayCourse.swift#L38-L55)). A força do sol ainda é multiplicada pela parte visível dele: suave −0,4°→4,5°. A da lua também some e volta: suave de 1 a 0 entre 4,2 e 4,9 h e de 0 a 1 entre 19,1 e 20,1 h ([`DayCourse:72`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/DayCourse.swift#L72)). Por isso as linhas de 4,9 h e de 19,3 h da tabela, que têm luz de lua, chegam à cena multiplicadas por 0 e por cerca de 0,10.

| Hora | Luz | Força | `ambient` | `environment` | Zênite | Reflexo | Névoa | Água | Céus manhã/tarde/noite | Unreal pitch, yaw |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| até 4,0 | lua `0xa9c4ff` | 2,3 | 1,30 | 0,44 | `0x8ea8ea` | `0x5a6387` | `0x263a5e` | `0x2a4060` | 0/0/1 | −18,5; −26,5 (às 4,0) |
| 4,9 | `0xb9c6f2` | 1,2 | 1,12 | 0,40 | `0x9aa9e2` | `0x676a86` | `0x56618c` | `0x4b5c7c` | 0/0,38/0,62 | −9,0; −11,75 |
| 5,6 | sol `0xffb27e` | 3,2 | 1,15 | 0,50 | `0xc2c6ee` | `0x9a705c` | `0xc99c94` | `0x857f8c` | 0,06/0,94/0 | −7,75; 159,25 |
| 6,8 | `0xffd09a` | 4,7 | 1,62 | 0,78 | `0xd2dbf3` | `0xae8a60` | `0xd0bda6` | `0x758896` | 0,78/0,22/0 | −23,0; 166,25 |
| 8,4 | `0xffdfb4` | 5,5 | 1,96 | 0,96 | `0xd9e2f4` | `0xb8915d` | `0xd0c8b8` | `0x6d8b9f` | 1/0/0 | −40,25; −170,0 |
| 12 | `0xfff0d9` | 6,1 | 2,15 | 1,00 | `0xd8e4f7` | `0xbf9d6c` | `0xcdcec6` | `0x6a8ea5` | 1/0/0 | −58,5; −82,0 |
| **16,12 filmada** | `0xffcf96` | 5,7 | 2,05 | 1,00 | `0xdbe0f0` | `0xbd9058` | `0xdcc8aa` | `0x6d8b9c` | 1/0/0 | **−35,25; 15,25** |
| 17,95 pôr do sol | `0xffbd82` | 3,96 | 1,07 | 0,48 | `0xd1c8ef` | `0xaf6d4c` | `0xe69d79` | `0x9a8071` | 0/1/0 | −13,75; 35,25 |
| 18,7 | `0xff935c` | 3,0 | 0,90 | 0,40 | `0xaaa5dc` | `0x85605a` | `0xb67c74` | `0x75687a` | 0/0,88/0,12 | −7,0; 36,75 |
| 19,3 | lua `0xb9c6f2` | 1,2 | 1,05 | 0,38 | `0x929fdc` | `0x64637f` | `0x525a86` | `0x475372` | 0/0,40/0,60 | −11,25; −170,0 |
| 20,2 em diante | lua `0xa9c4ff` | 2,3 | 1,30 | 0,44 | `0x8ea8ea` | `0x5a6387` | `0x263a5e` | `0x2a4060` | 0/0/1 | −20,5; −155,25 (às 20,2) |

Quando o relógio não corre e uma cena pede só "manhã", "pôr do sol" ou "noite", a direção vem de [`Core/DayLight:8-17`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/DayLight.swift#L8-L17): manhã (−0,760; 0,560; −0,204), pitch −35,4° e yaw 15,0°; pôr do sol (−0,88; 0,231; 0,33), pitch −13,8° e yaw −20,6°; noite (0,55; 0,47; 0,67), pitch −28,5° e yaw −129,4°. O pôr do sol fixo e o do relógio têm rumos diferentes; o código tem os dois. A passagem de uma cena fixa a outra leva 2,1 s com `1 − exp(−3,15·dt)` ([`Core/DayLight:51-54`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/DayLight.swift#L51-L54)).

> **Corrigir no Unreal.** `mapa.py:146` põe o sol com pitch −34 e yaw −128. O sol da hora filmada pede pitch −35,25 e yaw 15,25. O yaw de hoje é quase o da lua fixa (−129,4). Com isso as sombras e o lado claro das ruas estão trocados em relação ao jogo.

**No Unreal.** Existe: DirectionalLight móvel de 75.000 lux, ângulo 0,53°, SkyAtmosphere, SkyLight em tempo real, VolumetricCloud, névoa por altura (`mapa.py:145-160`). **Sugestão:** uma Blueprint ou subsistema de C++ lê a hora da regra e aplica a tabela: cor da luz, intensidade = 75.000 × força ÷ 5,7, giro da tabela. A cor da luz do jogo já inclui a cor do ar; com SkyAtmosphere ligado o sol seria amarelado duas vezes. Escolher um dos dois: (a) céu físico e luz branca, com a tabela como régua para conferir a imagem; ou (b) luz com as cores da tabela e `atmosphere_sun_light` desligado para o disco, com céu desenhado pela [seção 5](#5-céu-e-nuvens).

`jogar.py:264-267` multiplica o SkyLight por 2,2 "para que rostos e ruas à sombra sejam vistos". É um remendo da exposição fixa, não um valor do jogo. A [seção 7](#7-olho-sombra-de-contato-e-cores-de-filme) tira a necessidade dele.

### 3.3 O tempo

![Jesus, de costas, em pé numa rua molhada sob a chuva. Há poças que refletem o céu, bancas com jarros, panos no varal e um homem idoso curvado sobre o cajado.](../imagens/jogo/10-rua-na-chuva.jpg)

*A mesma cidade na chuva, com poças no chão. Jogo do iPhone, desenhado na prévia do PC.*

Vento em m/s, nuvem e chuva de 0 a 1 ([`Core/Weather/Climate:18-36`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Weather/Climate.swift#L18-L36)):

| Estado | Vento | Nuvem | Chuva | Dura, s |
| --- | --- | --- | --- | --- |
| `fair` | 3,5 | 0 | 0 | 260–430 |
| `windy` | 8,5 | 0,22 | 0 | 120–210 |
| `overcast` | 5 | 0,86 | 0 | 70–130 |
| `rain` | 6 | 1 | 0,55 | 100–170 |
| `squall` | 14 | 1 | 1 | 70–115 |

O vento sobe em 9 s e desce em 14 s, a nuvem muda em 13 s e a chuva em 6 s, só com nuvem entre 0,62 e 0,95 ou mais. O chão molha a chuva/24 por segundo e seca (1,2 − nuvem)/170 por segundo ([`Climate:79-86`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Weather/Climate.swift#L79-L86)). Relâmpago: 0,45–0,85 de força, cai 4,2 por segundo, um a cada 16–38 s ([`Climate:110-120`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Weather/Climate.swift#L110-L120)).

Efeito na luz ([`Core/DayLight:75-93`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/DayLight.swift#L75-L93)), com c = nuvem, r = chuva, n = noite, f = relâmpago:

| Valor | Conta |
| --- | --- |
| Sol | × (1 − 0,93c) |
| `ambient` | × (1 + (0,62 + 0,75n)c − 0,26r) × (1 + 1,1f) |
| `environment` | × (1 − 0,1c) |
| Zênite | vai a cinza (0,95; 1; 1,07) em 0,75c |
| Reflexo do chão | vai a cinza em 0,6c |
| Névoa | vai a cinza em 0,9c, × (1 − 0,2c − 0,2r) × (1 + 0,8f) |
| Água | vai a cinza (0,9; 1,02; 1,05) em 0,6c, × (1 − 0,3c) |

Vento para as formas ([`Core/Weather/Air:23-53`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Weather/Air.swift#L23-L53)): brisa 3,5 m/s; sopra para (0,894; 0,447), rumo 116,6°, isto é, X 0,894 e Y 0,447 no Unreal; curva das plantas = min(2,8; (v/3,5)^0,72); altura das ondas = v/3,5 entre 0,35 e 4,2; rajada entre 0,64 e 1,36; perto do chão metade da força, três quartos a 1 m e toda a 2 m.

No Unreal (**sugestão**): uma Material Parameter Collection `MPC_Tempo` com vento, curva, ondas, nuvem, chuva, molhado, relâmpago e o relógio do vento, escrita uma vez por quadro com os números da regra. Todos os materiais e sistemas Niagara leem dela.

### 3.4 Superfícies molhadas

[`Shaders:213-219`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L213-L219). Molhado = `wet` × saturado(1,3·ny + 0,22) × suave 0,28→0,72 da abertura; debaixo de teto é zero (`underRoof`, [`Shaders:208`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L208)).

| Efeito | Conta |
| --- | --- |
| Cor | × (1 − 0,44·molhado) |
| Aspereza | vai a max(0,14; 0,45·aspereza) |
| Película que mostra o céu | rasante⁵ × molhado × 0,42, menor onde a aspereza passa de 0,35 |

No Unreal (**sugestão**): uma Material Function `MF_Molhado` com cor e aspereza. A película não se copia: o Lumen já reflete o céu numa superfície lisa.

### 3.5 Fogo, lamparinas e porta

Cor do fogo (1; 0,3712; 0,0823), queda d^−1,83 e corte suave no alcance ([`Shaders:241-246`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L241-L246)). Cor da chama perto do halo: (1; 0,4678; 0,0976) na sala, (1; 0,4452; 0,1356) no cais.

| Luz | Força | Alcance, m | Altura | Onde |
| --- | --- | --- | --- | --- |
| Lamparina | 3,4 × chama × tremor | 4,6 | chama a 0,797 m; luz 0,14 m acima do halo | [`Core/Hearths:80`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Hearths.swift#L80), [`:144-149`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Hearths.swift#L144-L149) |
| Forno | 1,8 × tremor | 4,6 | 0,48 m para fora, 0,21 + 0,08 m de altura | [`Core/Hearths:82`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Hearths.swift#L82), [`:145-149`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Hearths.swift#L145-L149) |
| Fogueira | 7,6 × tremor | 13 | halo a 0,42 m, luz a 0,72 m; vale até 30 m e some de 18 a 30 m | [`Core/Hearths:126-133`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Hearths.swift#L126-L133) |
| Luz do gesto de cuidado (`grace`) | 1,15 | 4,6 | 0,78 m acima | [`Shaders:249`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L249) |
| Luz do dia pela porta | 1,9 × (1 + 1,3 × parte da tarde, só antes do meio-dia) | queda d^−1,4, só dentro da casa | centro da porta | [`App/Renderer:327`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Renderer.swift#L327), [`Shaders:232-237`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L232-L237) |

Tremor = 0,96 + 0,055·sen(13t) + 0,063·sen(24,63t); nunca abaixo de 0,18 quando o vento a agita ([`Core/Hearths:49-55`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Hearths.swift#L49-L55)). Chama da fogueira: quadrado de 1,5 m, vista até 160 m ([`:114-122`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Hearths.swift#L114-L122)). Halos do cais: 0,99 m, até 178 m de (23, 351) ([`:163-166`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Hearths.swift#L163-L166)). Luz de longe, como um barco no lago: aparece de 16 a 40 m, some de 420 a 620 m, tamanho 0,6 + 0,017·distância ([`:169-176`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Hearths.swift#L169-L176)). Pavios das portas 1,46 × parte da noite; luz nas fachadas 0,21 ao pôr do sol e 0,35 à noite; cais 0,5 ([`:153-161`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Hearths.swift#L153-L161)).

A luz da casa nunca atravessa a parede de outra ([`:135`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Hearths.swift#L135)). No jogo isso é regra porque a lamparina não faz sombra.

No Unreal (**sugestão**): PointLight com sombra VSM, raio 460 cm (lamparina e forno) ou 1300 cm (fogueira), cor acima, `inverse squared falloff`, tremor pela conta. A sombra resolve a parede; a regra "só a mais próxima" deixa de ser necessária, mas o número de luzes com sombra ao mesmo tempo precisa ser medido. A luz da porta não se copia: sol, céu e Lumen entram pela abertura real. A luz `grace` é narrativa e precisa ficar: ela ilumina o rosto e a mão num gesto de cuidado, sem forma, sem raio que desce e sem figura.

As peças noturnas (`Pavios ao entardecer`, `Reflexo nas fachadas`, `Lamparinas a óleo`, tipos 1, 2 e 3) já são exportadas com a marca "só de noite", e `mapa.py:89` e `Placings.cpp` as pulam. Falta ligá-las. `Reflexo nas fachadas` não deve ser ligado: é uma mancha aditiva que imita o que a luz de verdade fará.

## 4. Sombras

| Valor | Número | Nome | Onde |
| --- | --- | --- | --- |
| Meio lado das cascatas | 24 e 110 m | `halves` | [`App/Screen:26`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Screen.swift#L26), [`Shaders:137`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L137) |
| Profundidade do mapa | 1 a 300 m | — | [`App/Screen:62`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Screen.swift#L62) |
| Tamanho | 1024 a 4096 | `shadowMapSize` | [`Core/Quality:80-86`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Quality.swift#L80-L86) |
| Desvio | 1,2; inclinação 1,8; máximo 0,01 | `setDepthBias` | [`App/Screen:506`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Screen.swift#L506) |
| Alargamento da borda (raio do disco) | 0,02 m por metro até o que faz a sombra | `edge.z` | [`App/Screen:35`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Screen.swift#L35), [`Shaders:118`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L118) |
| Borda mais larga | 0,25 m | `edge.w` | idem |
| Fim da cascata longa | some de 0,82 a 0,97 do lado | — | [`Shaders:151`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L151) |
| Sombra das nuvens | ruído 0,0115 e 0,031 por m, corre 5,5 m por unidade do relógio do vento, escurece 0,78·4c(1−c) | — | [`Shaders:157-164`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L157-L164) |

A borda é nítida no pé e macia sob palmeiras e toldos. É o resultado que precisa ficar, não o método. O código diz que a borda se alarga muito mais que sob o sol real de propósito, para ser vista num telefone ([`App/Screen:33-34`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Screen.swift#L33-L34)).

**No Unreal.** Existe: Virtual Shadow Maps ligados e ângulo do sol 0,53° (`DefaultEngine.ini`, `mapa.py:151`). No jogo 0,02 é o raio do disco que procura a sombra ([`Shaders:118-122`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L118-L122)), portanto a borda inteira mede 0,04 m por metro; o ângulo real do sol dá 0,0093. **Sugestão:** fotografar as mesmas ruas com 0,53° (o sol real) e com 2,29° (2·atan(0,02), o valor do jogo) e escolher pela imagem; numa tela grande o valor real pode bastar. O motor não limita a borda a 0,25 m como o jogo: sob palmeiras altas ela sairá mais larga. As sombras das nuvens podem vir das sombras do VolumetricCloud ou de uma Light Function com o ruído acima; usar só uma.

## 5. Céu e nuvens

O céu é uma imagem única de 4096 × 3072 com três panoramas empilhados: manhã em cima, pôr do sol no meio, noite embaixo (`public/harbor/sky/galilee-desktop.webp`; 2048 × 1536 em `galilee-mobile.webp`). Cada um é girado para que seu ponto claro fique onde a luz está ([`Shaders:338-371`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L338-L371)).

| Céu | Correção | Brilho |
| --- | --- | --- |
| Manhã | saturação 0,62; perto do horizonte × (1,06; 0,99; 0,88); mistura 0,14 + 0,62·borda com (0,56; 0,64; 0,72)→(0,87; 0,77; 0,64) | sol: (0,17; 0,11; 0,05)·cos⁷ + (0,13; 0,10; 0,06)·cos⁸⁶ |
| Tarde | horizonte × (1,22; 0,62; 0,41), alto × (0,77; 0,55; 0,81); na aurora (1,14; 0,78; 0,62) e (0,70; 0,70; 0,98) | (1; 0,365; 0,085)·(0,24·cos⁸ + 0,36·cos¹⁰⁵), disco nítido |
| Noite | × (0,063; 0,092; 0,155) | lua: 0,108·cos³⁷⁶ + 0,052·cos²¹⁸⁰ + disco 0,86; estrelas tiradas da própria imagem, só acima de 0,11 de altura |

Borda = (1 − altura)⁷. Nuvens ([`Shaders:310-322`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L310-L322)): quatro ruídos 0,8/1,9/4,3/9,7 com pesos 0,48/0,27/0,16/0,09, correm 0,013 por unidade do relógio do vento; tons de dia (0,62; 0,655; 0,70), tarde (0,53; 0,44; 0,44), noite (0,045; 0,060; 0,095); com chuva 32% mais escuras. O céu se junta à névoa de −0,012 a 0,03 de altura ([`Shaders:2520`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L2520)).

`beforeFilm` ([`Shaders:328-334`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L328-L334)) desfaz a curva de filme para que a fotografia saia na tela como foi tirada.

**No Unreal.** Existe: céu físico e nuvens volumétricas. `texturas.mjs` já grava a imagem como `ceu.png`, e nenhum material a usa. **Sugestão:** manter o céu físico e comparar com o jogo às 16,12, 17,95 e 22 h; usar a fotografia numa cúpula sem luz só se o céu físico não der a mesma cor. Nesse caso `beforeFilm` só se copia se a curva da [seção 7](#7-olho-sombra-de-contato-e-cores-de-filme) também for copiada; com o tonemapper do motor, a inversa é outra. Parâmetros para as nuvens volumétricas: cobertura = `cloud`, direção e velocidade do vento da regra. As estrelas e a lua faltam no projeto Unreal.

## 6. Ar: névoa, poeira e feixes de sol

| Valor | Número | Onde |
| --- | --- | --- |
| Poeira das ruas, de dia | 0,3·(1 − exp(−0,0034·m))·(0,55 + 0,45·rumo ao sol) | [`Shaders:256`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L256) |
| Névoa distante | suave 400→16.000 m | [`Shaders:263`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L263) |
| Chuva | 0,0005·nuvem² + 0,0034·chuva, por m | [`Shaders:259`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L259) |
| Ar dos morros | (0,075; 0,124; 0,168) × 0,72, suave 1100→10.800 m | [`Shaders:959-960`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L959-L960) |
| Alcance dos feixes | 38 m | `airReach`, [`Shaders:2819`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L2819) |
| Meia força do feixe | a 8 m | `airFade`, [`Shaders:2819`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L2819) |
| Espessura com a altura | exp(−0,2·h) × (0,5 + ruído 0,55 por m) | [`Shaders:2838`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L2838) |
| Luz por metro | cor do sol × força × 0,0045 × `dust` (0,008 até a `b6f3773`: lavava as sombras do entardecer) | [`App/Screen:29`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Screen.swift#L29), [`App/Renderer:242`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Renderer.swift#L242) |
| Dentro de casa | × 4 | `roomDust`, [`App/Screen:31`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Screen.swift#L31) |
| Passos por raio | 0/10/14/20 | `airLooks`, [`Core/Quality:72`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Quality.swift#L72) |

`dust` depende da altura do sol: mistura 1→0,1 de 0,2 a 0,95 e 0,1→1 de 0,02 a 0,32, × (1 − nuvem)(1 − 4·chuva)(1 − 0,8·molhado); com a lua é zero ([`Core/DayLight:97-107`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/DayLight.swift#L97-L107)). O ar que está no sol de ponta a ponta perde 70%: feixe precisa de sombra em volta ([`Shaders:2849`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L2849)).

**No Unreal.** Existe: ExponentialHeightFog com densidade 0,0025 e queda 0,05, sem névoa volumétrica. **Sugestão:** ligar Volumetric Fog, distância de visão 3800 cm para começar, espalhamento para a frente (g perto de 0,6), densidade maior dentro das casas com um Local Fog Volume ou material de volume, e a força guiada por `dust`. Os coeficientes por metro da tabela viram por centímetro dividindo por 100. O laço `litAir` não se copia.

## 7. Olho, sombra de contato e cores de filme

### 7.1 Sombra de contato (não copiar o método)

GTAO em meia resolução: alcance 0,95 m, 2 direções × 3 passos, no máximo 9% da altura da imagem, some de 45 a 90 m ([`Shaders:2858-2893`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L2858-L2893)). A cor resultante é `abertura` elevada a (1,22; 1,30; 1,36), o que deixa a sombra levemente quente, e o que é claro guarda até 42% da sua luz ([`Shaders:2997`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L2997)). No Unreal o Lumen e as sombras virtuais fazem isso. Se o pé das pessoas parecer solto, **sugestão:** `Contact Shadow Length` da luz do sol e ajuste do AO de tela do Lumen, antes de pensar em código próprio.

### 7.2 O olho

`meterFragment` ([`Shaders:2955-2968`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L2955-L2968)) mede 96 pontos num disco de raio 0,48 da imagem, com peso 1 − 0,6·raio, em log₂ da luminância limitada a 0,0005–4096. O olho abre com tempo 0,8 s e fecha com 0,35 s; o primeiro quadro já o encontra pronto ([`App/Screen:443`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Screen.swift#L443)).

Ganho = 2^clamp((−3,0 − lugar)·0,68; 0; máximo). O máximo é 1,35 de dia e 0,95 com lua ([`Shaders:3004`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L3004)). O ganho nunca é menor que 1: a claridade não escurece a imagem. Lugares medidos, escritos no código ([`Shaders:3001`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L3001)): rua de dia −2,5; lago em temporal −3,8; sinagoga −4,4; sala à noite −5,9.

| Lugar | log₂ | Ganho |
| --- | --- | --- |
| Rua de dia | −2,5 | 1,00 |
| Lago em temporal | −3,8 | 1,46 |
| Sinagoga | −4,4 | 1,93 |
| Sala à noite, com lua | −5,9 | 1,93 (limite 0,95) |

**No Unreal.** Existe exposição manual: ISO 100, 1/125 s, f/11, compensação 0, mais exposição local 0,65/0,8 (`mapa.py:164-167`). Ela não abre em salas; `jogar.py` compensa com o SkyLight. **Sugestão:** `AEM_Histogram` com uma Exposure Compensation Curve que reproduza a conta (inclinação 0,68, só abre, teto de 1,35 EV de dia e 0,95 EV à noite), medida em torno do meio da imagem com Exposure Metering Mask. Os tempos 0,8 s e 0,35 s são constantes de uma exponencial; `Speed Up` e `Speed Down` do motor são em EV por segundo e precisam de ajuste por filmagem. A exposição local não existe no jogo: manter só se os pares de fotografia melhorarem.

### 7.3 As cores de filme

Tudo em `toneFragment`, nesta ordem ([`Shaders:2984-3026`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L2984-L3026)):

| # | Passo | Conta |
| --- | --- | --- |
| 1 | Véu de quem quase não enxerga (Mc 8) | 84 pontos, alcance 0,017 de largura e 0,05 de altura, 35% menos cor, brilho pálido (0,055; 0,053; 0,05) ([`:2936-2951`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L2936-L2951)) |
| 2 | Contato e poeira ao sol | seções 6 e 7.1; poeira = o/(1 + 0,2·o) |
| 3 | Exposição do olho | [seção 7.2](#72-o-olho) |
| 4 | Curva ACES do three.js | matrizes de [`:2988-2989`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L2988-L2989); entrada × 1,16/0,6; (c(c + 0,0245786) − 0,000090537) / (c(0,983729c + 0,4329510) + 0,238081) |
| 5 | sRGB | curva exata |
| 6 | Curva em S | 14% de c²(3 − 2c) |
| 7 | Tom dividido | sombras + (−0,002; 0; 0,004), luzes + (0,016; 0,006; −0,014), suave 0,12→0,78 |
| 8 | Cópia do dia | × max(tom; 0,13)^0,27, na proporção `deep` |
| 9 | Cor | saturação 0,72 nos escuros a 0,90 nos claros, suave 0,08→0,5, também na proporção `deep` |
| 10 | Sombras frias | + (−0,007; 0; 0,010), some de 0,04 a 0,4, também na proporção `deep` |
| 11 | Lua | tom × (0,86; 0,99; 1,24) a 52% × parte da noite, menos onde vermelho − azul passa de 0,02→0,2 (chamas guardam a cor) |
| 12 | Vinheta | até 20% mais escuro: 1 − 0,2·suave(0,2→0,9; 1,7·r²), com r = distância do meio da imagem, que mede 1 × 1 |
| 13 | Nuvem da abertura | a câmera cai através dela ([`:2973-2981`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L2973-L2981)) |
| 14 | Grão contra faixas | ±0,5/255 |

`deep` = parte da manhã + 0,55 × parte da tarde; a lua usa a parte da noite ([`App/Renderer:241`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Renderer.swift#L241)).

**No Unreal (sugestão).** Um Post Process Material no lugar do tonemapper (`Blendable Location: Replacing the Tonemapper`) com os passos 4 a 12 copiados em HLSL e `deep`, `lua`, `véu` e `nuvem` vindos da `MPC_Tempo`. É a forma de ter exatamente as mesmas cores. Os passos 1 e 13 são materiais separados. Enquanto o Lumen e o céu físico não estiverem próximos da luz do jogo, a mesma curva sobre outra luz dará outra imagem: primeiro a luz, depois a cópia. Alternativa mais barata: o tonemapper do motor com uma LUT feita da diferença; dá uma aproximação.

## 8. Texturas

Todos os tamanhos foram lidos dos arquivos. "Alto" é o que o nível usa.

### 8.1 Doze matérias (`ios/Materiais/`)

Cada matéria tem três imagens WebP RGB: `-cor` (sRGB), `-relevo` (normal tangente, verde para cima) e `-massa` (linear: R = cavidade, G = aspereza, B = altura). Todas têm 1024 × 1024, menos `basalto-cor`, de 2048 × 2048. Somam 14,7 MB; cada arquivo tem de 128 KB a 1,53 MB. O app as reduz ao carregar: 512 × 512 em essencial e alto, 1024 × 1024 em ultra e máximo ([`App/SceneAssets:151`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/SceneAssets.swift#L151)).

A repetição (`matterSpan`) e a força do relevo (`matterRelief`) estão em [`Shaders:583-584`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L583-L584) e, com os mesmos números, em `importar.py:11-13` (`VAO`, `FORCA`).

| nº | Matéria | Repete a cada, m | Força do relevo | Usada em |
| --- | --- | --- | --- | --- |
| 0 | basalto | 2,0 | 1,25 | paredes |
| 1 | reboco | 2,4 | 0,8 | reboco por cima da pedra |
| 2 | terra | 3,0 | 1,0 | ruas |
| 3 | telhado | 3,0 | 1,1 | lajes de barro |
| 4 | patio | 2,4 | 1,15 | pátios |
| 5 | junco | 1,2 | 1,0 | cobertas |
| 6 | praia | 2,4 | 1,0 | cascalho e entulho solto |
| 7 | casco | 2,0 | 1,0 | barcos |
| 8 | calcada | 3,0 | 1,0 | ruas pavimentadas |
| 9 | la | 0,6 | 0,8 | manta, lã |
| 10 | cantaria | 1,2 | 1,3 | pedra lavrada |
| 11 | madeira | 1,2 | 1,0 | portas, vigas |

O app empacota em duas matrizes: cor + altura no alfa; e relevo xy, aspereza em z, cavidade em w ([`App/SceneAssets:423-443`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/SceneAssets.swift#L423-L443)). No Unreal os três arquivos seguem separados: `materia_n_cor`, `_relevo`, `_massa` (**existe**).

### 8.2 Chão, céu, água, folhas

| Arquivo em `public/` | Tamanho | Canais | Uso |
| --- | --- | --- | --- |
| `textures/ground/rocky-gravel-{albedo,normal,roughness}.webp` | 2048² (aspereza lida em 1024) | RGB, normal, cinza | cascalho, ultra e máximo |
| `textures/ground/mobile/rocky-gravel-…` | 1024/1024/512 | idem | essencial e alto |
| `textures/ground/r13/{dirt,sand}-{512,1024}-albedo.webp` | 512 ou 1024 | RGB | barro e areia |
| `textures/ground/r13/{dirt,sand}-…-normal-roughness.webp` | 512 ou 1024 | normal + aspereza no alfa, sem perda | barro e areia |
| `harbor/sky/galilee-{desktop,mobile}.webp` | 4096×3072, 2048×1536 | RGB | céu |
| `textures/sky/clouds-{background,environment}.webp` | 4096×2048, 1024×512 | RGB | Templo |
| `textures/dwellings/{earth,paving,reed,stone}-{map,normalMap,roughnessMap}` | 1024/1024/512 (512/512/256 no essencial) | RGB | cenário |
| `textures/facade-r13/rough-wood-{map,normalMap,roughnessMap}` | 1024 (512) | RGB | madeira do cenário |
| `textures/templo/{limestone,paving}-…` | 1024/1024/512 | RGB | Templo |
| `grove/leaf-{1024,2048}` | 1024², 2048² | RGBA com recorte | folhas |
| `grove/olive-{colour,normal}` | 1024 (512) | RGB | oliveira |
| `grove/palm-{colour,normal}` | 512×1024 (256×512) | RGB | palmeira |
| `textures/water/galilee-caustics.webp` | 1280×960 | RGB | versão da web; uso no iOS não encontrado |

Cenário assado (`cenario.bin`, `galileia.bin`, `templo.bin`) traz ainda 18, 13 e 1 imagens internas de 32² a 1024×256. O anexo A lista cada material e suas imagens.

Mapa do solo da vila (dentro de `cenario.bin`): 1824 × 2304 pontos, 3 por metro, 608 × 768 m, canto noroeste em x −432, z −176. R = quanto o chão é pisado, G = abrigo junto a paredes. Existe no Unreal como `solo_massa.png` com os limites em `mundo/solo.json`.

### 8.3 Figuras

| Figura | Cor | Relevo | Aspereza/massa | Onde |
| --- | --- | --- | --- | --- |
| Herói e discípulos, dentro do GLB | 2048² em `jesus.glb`; 4096² em `jesus-4096.glb` | 2048² | 2048² (R oclusão, G aspereza, B metal; metal 0) | privado |
| Herói, uso por nível | 1024/2048/2048/4096 | idem | metade | [`App/SceneAssets:173-184`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/SceneAssets.swift#L173-L184) |
| Discípulos, por nível | 512/1024/2048/2048 | idem | metade | [`App/SceneAssets:246`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/SceneAssets.swift#L246) |
| Animais | 512 ou 1024 | idem | idem | [`App/SceneAssets:231`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/SceneAssets.swift#L231) |
| Dez moradores em `public/residents-hd/` | corpo 1024/2048/4096, rosto 512/1024 | 2048 | 1024 | [`App/People:45-52`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/People.swift#L45-L52) |
| Oito pessoas privadas | corpo 1024/2048, rosto 512/1024 | 2048 | 1024 | idem |

Os tamanhos dos moradores são os dos arquivos. O app nunca lê o corpo acima de 2048 e usa menos que o arquivo no resto: em ultra e máximo, corpo 2048, rosto 1024, relevo 1024 (2048 no máximo) e massa 512 (1024 no máximo); em essencial e alto, corpo e rosto menores, sem relevo nem massa ([`App/People:45-52`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/People.swift#L45-L52)).

As malhas das figuras são privadas. Não entram na licença do código nem em repositório público ([`ios/TERCEIROS.md`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/TERCEIROS.md)).

### 8.4 Imagens feitas por conta

| Imagem | Tamanho | Conteúdo | Onde |
| --- | --- | --- | --- |
| Ondas | 256², RGBA | normal de 15 cossenos em rgb, turbulência de 4 escalas em a | [`Core/Lake:4-48`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Lake.swift#L4-L48) |
| Pedras da praia | 512 ou 1024, lado 2,6 m, alto 0,1 m | cor + altura; relevo; número da pedra | [`Core/Shore/PebbleTile:7`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Shore/PebbleTile.swift#L7) |
| Esteira, redemoinho, traços, renda | 128², 160², 64×128, 256² | máscaras de espuma | [`App/SceneAssets:161-164`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/SceneAssets.swift#L161-L164) |

Pedras: três tamanhos (0,062–0,118; 0,03–0,06; 0,012–0,028 m), semente 20261222, 13 cores a partir de `0x8d8a85` ([`PebbleTile:10-13`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Shore/PebbleTile.swift#L10-L13)). As ondas e as pedras não são exportadas hoje; `GTAExport` pode gravá-las com as mesmas funções (**sugestão**).

Compressão no Unreal: BC7 para cor, BC5 para relevo, `TC_MASKS` para massa (**existe** em `importar.py:65-76`). Ligar streaming no jogo final; `mapa.py:182` e `jogar.py:305` o desligam só para fotografar.

## 9. Materiais

### 9.1 Chão

A conta inteira está em `landFragment` ([`Shaders:776-1003`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L776-L1003)). O Unreal tem uma cópia em `chao.hlsl`, usada por `M_Chao` num nó Custom (`importar.py:196-251`). A mistura, na ordem:

| # | Camada | Conta principal | Shaders | `chao.hlsl` |
| --- | --- | --- | --- | --- |
| 1 | Variação larga | luminância do cascalho a cada 27 m × 2,2; ondulação 0,16 e 0,095 | 791-792 | 20-21 |
| 2 | Caminho e solo pisado | R do mapa: borda 3,6 − 4,8·R, suave −0,7→0,25 | 793 | 23 |
| 3 | Faixa de areia | 8 a 19 m da água; altura 0,15 a 1,25 m | 803-804 | 24-25 |
| 4 | Cascalho | repete a cada 3,6 m, 38% da cor original | 807-812 | 28 |
| 5 | Barro | repete a cada 2 m; cor puxada para (0,124; 0,084; 0,047); × (2,5; 2,24; 1,92) | 816-819 | 29 |
| 6 | Seco | mistura 0,5 + 0,34·poeira | 820 | 30 |
| 7 | Molhado da praia | × 0,72; aspereza 0,5 | 823-829 | 32-38 |
| 8 | Rua | matéria 2 em duas camadas giradas; cor 0,86–1,1 | 835-841 | 41-46 |
| 9 | Entulho junto às paredes | matéria 6, pela altura da pedra | 842-852 | 48-53 |
| 10 | Rua pavimentada | matéria 8 em (−5744,5; 6014,1) raio 420 m e (−2692,5; 11.959,6) raio 620 m | 853-863, 637 | falta |
| 11 | Pedras da praia | 2,6 × 2,6 m, alto 0,1 m; paralaxe de 7 passos até 18 m, sombra própria até 26 m | 872-889, 533-578 | aproximado com a matéria 6 |
| 12 | Debaixo d'água | exp(−d·(2,1; 0,45; 0,4)); linhas de luz de duas ondas, 2,9 e 2,1 m, somem de 16 a 60 m | 890-900 | falta |
| 13 | Campos e morros | 34, 227 e 1480 m; fértil × (2,75; 2,6; 2,35); longe 152→390 m; remoto 480→2700 m × 0,72 | 903-921 | 74-84 |
| 14 | Verde da primavera | ruído 0,0137/0,057/0,26 por m; de 13 a 34 m da água; não onde se pisa | 691-701, 923-932 | 87-93 |
| 15 | Estradas | terra × (2,5; 2,4; 2,22); somem de 450 a 990 m | 933-935 | falta |
| 16 | Pegadas | [seção 9.9](#99-pegadas) | 936-957 | falta |
| 17 | Ar dos morros | [seção 6](#6-ar-névoa-poeira-e-feixes-de-sol) | 959-961 | falta (cabe à névoa) |
| 18 | Poças | molhado acima de 0,3, até 70 m, terreno quase plano, aspereza 0,09, cor −30% | 963-974 | falta |
| 19 | Brilho da areia molhada e reflexo nas poças | película que mostra céu e espelho | 978-1001 | não copiar: Lumen |

Tons de capim ([`Shaders:698-701`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L698-L701)): (0,058; 0,092; 0,020), (0,128; 0,152; 0,040), seco (0,292; 0,248; 0,104).

Dados por vértice do chão no Unreal (**existe**, `unreal/Ponte/Sources/GTAExport/Land.swift`): UV0 = (x/768, −z/768); UV1 = tinta vermelha e verde; UV2 = tinta azul e metros até a água; cor do vértice = cor do morro, elevada a 2,2 no material (`importar.py:210`). Ladrilhos de 1536 m, malha a cada 12 m, 20 × 20 menos quatro.

Relevo da região: lado 30.720 m, com terra maior de 61.440 m, quadrados de 12 m ([`Shaders:646`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L646)). Altura = parte alta · 0,025 − 60 m; metros até a água = parte baixa · 1,6 ([`Shaders:649-652`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L649-L652)).

Dois cuidados. (a) `chao.hlsl:22` lê o mapa de solo pisado só a menos de 1500 m do centro; as outras cidades ficam sem rua batida. Falta exportar as páginas de estrada ([`App/SceneAssets:138-139`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/SceneAssets.swift#L138-L139)). (b) O material é um nó Custom com 22 leituras de textura. Se o custo passar do limite, **sugestão:** Runtime Virtual Texture para as camadas 1 a 15, deixando pegadas, poças e molhado por cima.

### 9.2 Casas, muros e cascos

`houseFragment` ([`Shaders:1314-1364`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L1314-L1364)). Cada vértice diz a matéria de baixo, a de cima, quanto da de cima cobre, quanto céu vê e a tinta. No Unreal: UV0 em metros, UV1 = (céu, cobertura), UV2 e UV3.x = tinta, material `casa_baixo_cima` (**existe**: 144 instâncias, `importar.py:276-279`).

| Efeito | Conta | No `M_Casa` |
| --- | --- | --- |
| Manchas largas | cor × (0,8 + 0,4·ruído 0,43 por m) | falta |
| Reboco sobre pedra | cai primeiro no pé da parede, até 0,8 m; ruídos 0,95 e 3,1 por m; segue a altura das pedras | mistura simples por altura, 0,35→0,65 (`importar.py:268`) |
| Borda do reboco | ressalto de 0,014 m (outros 0,006 m), sombra de 45% na beira, até 40 m | falta |
| Tinta do reboco | 35% da tinta da parede | falta |
| Poeira da rua | (0,36; 0,255; 0,165), até 62%, do chão a 0,62 m | falta |
| Casco molhado | até 0,06–0,2 m da água: cor −42%, aspereza −62% | falta |
| Cavidades | AO × 0,85 no céu, 0,35 no sol | AO 0,35→1 pelo céu do vértice (`:274`) |

A poeira no pé e o reboco gasto são o que tira das casas o ar de novas. São a primeira coisa a acrescentar em `M_Casa`.

Níveis de detalhe das casas (não copiar): `fine`/`plain`/fim 24/84/520 m e 56 malhas no perfil móvel; 36/130/900 m e 90 malhas no completo ([`Core/Homes/HouseSectors:28`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Homes/HouseSectors.swift#L28)). O Nanite já faz isso.

### 9.3 Cenário

`sceneryFragment` ([`Shaders:1123-1168`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L1123-L1168)) com 74 materiais na vila, 53 na região e 14 no Templo. O anexo A lista todos com imagens, tinta, aspereza, metal, relevo, recorte e mistura.

- Cor = textura × cor do vértice × cor da cópia × tinta do material. No Unreal: UV2/UV3.x e três `PerInstanceCustomData` (**existe**, `importar.py:180-183`).
- Folha: metade do verde vai a cinza. Frente = mistura(cinza·(1,03; 1; 0,84), cor, 0,58) × 0,9; verso = mistura(cinza·(1; 1; 0,93), cor, 0,4) × 1,12 (`:1143`). Luz por trás com tinta (1,25; 1,2; 0,5) (`:1163`). Hoje `M_Folha` só usa cor × (0,62; 0,7; 0,3) como luz de dentro: falta o cinza da frente e do verso.
- Panos finos deixam passar o sol com a tinta mais funda (`sunThrough`, `:1117-1121`). São os de nome `Pano de sombra`, `Panos no varal`, `Toldo de pesca`, `Mercado/canopy`, `Mercado/cloth`, `Feira/toldo`, `Feira/tenda`, `Panos tingidos` e as velas. No Unreal (**sugestão**): instância com `Two Sided Foliage`, luz de dentro = 0,4·cor + 0,6·cor²/luminância.
- Manchas de contato pintadas no chão ficam à frente da superfície por um truque de profundidade (`:1107`). No Unreal elas estão nas malhas `_claro_`. Não devem ser usadas: Lumen e sombras virtuais já escurecem ali, e a mancha escureceria duas vezes.

### 9.4 Vento

| O que | Conta | Onde |
| --- | --- | --- |
| Árvore e arbusto | 0,55·sen(0,27x + 0,31z + 1,34t) + 0,29·sen(1,44x − 2,82z + 3,32t) + 0,11·sen(5,46x + 8,51z − 6,58t) + 0,48, × peso do vértice × curva do vento | [`Shaders:1068-1074`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L1068-L1074) |
| Pano pendurado | 250 g/m²; velocidade 1,26 m/s × vento × respiração; inclina atan(0,25·v²·frente); ondula até 0,11 m por metro solto | [`Shaders:1075-1085`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L1075-L1085) |
| Saia dos moradores | empurra até 0,11 m (0,0042 × v², v = velocidade do ar em m/s), mais no lado oposto ao vento | [`Shaders:1968-1987`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L1968-L1987) |

No Unreal: UV1 já traz (peso × vento, se está pendurado) (**existe**, `GTAExport/Scenery.swift`), e nenhum material lê. **Sugestão:** `World Position Offset` com as duas contas, na mesma ordem, com `Max World Position Offset Displacement` e distância de desligamento, porque WPO em Nanite custa nas sombras virtuais.

### 9.5 Herói, discípulos e animais

`heroFragment` ([`Shaders:1756-1789`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L1756-L1789)).

| Valor | Número | Onde |
| --- | --- | --- |
| Aspereza mínima | 0,35 | 1781 |
| Luz que passa pelo pano | 0,32, perguntada 0,8 m para o lado do sol | 1783-1784 |
| Pele | parte do vermelho 0,48–0,52 até 0,64–0,70 e luminância acima de 0,05–0,10 | 1786 |
| Luz por dentro da pele | **não copiar.** Até a `b6f3773` a espessura vinha do mapa de sombras, com um ponto a cada 2 cm, e o rosto ficava com manchas laranja. Saiu do jogo em 28/12/2026 | 167-178 |
| Dobras da saia | 9 e 14 ondas ao redor, 0,6 e 0,4; céu −42% entre elas | 419-437, 1777 |
| Some perto da câmera | grão, sem ficar transparente | 1761-1765 |
| Manta e arreio do jumento | aspereza 0,91 | `padFragment` |

Contagens lidas dos arquivos:

| Figura | Triângulos cheios | Médio | Ossos |
| --- | --- | --- | --- |
| Herói `jesus.glb` | 64.370 (41.681 vértices) | 18.994 | 627 |
| Simão | 49.503 | 16.594 | 199 |
| André | 47.194 | 15.849 | 199 |
| Tiago | 48.782 | 16.164 | 199 |
| João | 46.283 | 15.484 | 249 |
| Jumento | 17.688 | — | 23 |
| Galinha | 7.886 | — | 22 |
| Morador, retrato | 41.000–45.000 (tintureira 60.598) | — | 31 |
| Morador de rua | cerca de 31.000 / 8.300 / 2.050 | — | 31 + 4 de bainha |

**No Unreal.** Existe `M_Corpo`: cor, relevo, aspereza mínima 0,35 (`importar.py:300-314`). Falta a pele. **Sugestão:** `Subsurface Profile` com a máscara de pele calculada pela conta da linha 1786 (ou pintada uma vez, melhor), raio de espalhamento de poucos milímetros, a acertar olhando o rosto de perto com sol baixo; nunca tirar a espessura do mapa de sombras; perfil próprio por figura; `Two Sided` só no pano; o interior da túnica não precisa da conta "0,8 m para o lado", o Lumen e a transmissão dão conta.

**Cabelo e barba.** No jogo são parte da malha do corpo, com a mesma textura; não há material de cabelo (não encontrado). Movem-se só as mechas `hair_lock` (5 colunas × 2). A régua de aceitação pede cabelo "intencional, não triângulos soltos" (`unreal/CRITERIOS.md`). **Sugestão:** primeiro manter a malha com o modelo de luz `Hair` só na área do cabelo; cabelo em fios (Groom) apenas se o rosto continuar sendo o mesmo de frente, de lado, de costas e em três quartos.

**Importante para as dobras.** O jogo guarda na última linha da matriz de cada osso a altura da bainha e a fundura das dobras ([`Shaders:400-413`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L400-L413)). O exportador tira esses dois números (`.withoutCloth`, `GTAExport/Motion.swift:235`). Para o herói não se perde nada, porque o linho tem `deep` 0 e `ripple` 0 e as dobras estão na malha. **Nos quatro discípulos a lã perde as dobras finas.**

### 9.6 Moradores

`personFragment` e as funções `own`, `dressed`, `worn`, `isTornAway` ([`Shaders:1862-2027`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L1862-L2027)), com as cores de `Core/Fair/Cloth.swift`.

| Efeito | Números |
| --- | --- |
| Tom de pele próprio | cor × tom^(0,86; 1; 1,14); tom 0,7–1,2 |
| Cabelo grisalho | (1,0; 0,95; 0,88), quando a idade passa de 0,72: 0,3–0,85 |
| Roupa tingida | troca a cor do pano pela razão entre a luz e a média da textura; barra em ±0,047 alturas do corpo; 62% dos homens e 40% das mulheres têm barra, só entre os dez corpos medidos no código: quem traz `tones` no arquivo (as pessoas privadas) nunca tem ([`Cloth:62-63`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Cloth.swift#L62-L63)) |
| Uso | brilho 0,84–1,10 ([`Cloth:59`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Cloth.swift#L59)) |
| Marcas de sofrimento | poeira (0,205; 0,148; 0,095); manchas de pele (0,62; 0,47; 0,38) com beira vermelha; sombra fria |
| Pano rasgado | tiras a partir de 0,2–0,35 da altura |
| Relevo | força 0,34 |
| Oclusão | 42% do mapa |

As cinco paletas ([`Core/Fair/Cloth:40-47`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Cloth.swift#L40-L47)), em sRGB:

| Paleta | Cores |
| --- | --- |
| Homens (8) | `B9AC93 70675C 7B7C6A 7A464B 51677A 9D917B 5E5748 8E7D58` |
| Mulheres (8) | `8A5358 6F8592 A28C5E 786F62 7E8770 BBAE93 7F6A72 77775E` |
| Lã crua, só o pastor (8) | `DDD0B4 A98F6E 8A7660 CDBF9F B9A58A E0D2B4 9A8468 C7B48F` |
| Lenços (6) | `CDC2A8 7B473B 6B755B 647A8D BDAC8B 78614E` |
| Barras (3) | `6E2F2A 34465E 4E3524` |

A escolha usa uma semente tirada do número da pessoa (`id × 2654435761`, [`Cloth:56`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Cloth.swift#L56)), por isso a mesma pessoa tem sempre a mesma roupa. A cor média do pano e da pele de cada um dos dez corpos está medida em [`Cloth:27-36`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Cloth.swift#L27-L36); os outros a trazem no próprio arquivo (`tones`). Quem não foi medido fica com a roupa da textura ([`Cloth:73`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fair/Cloth.swift#L73)). Sem essas cores todos os moradores com o mesmo corpo têm a mesma roupa. `M_Corpo` não tem nada disso: é a maior falta de material nas pessoas. **Sugestão:** as quatro funções (`own`, `dressed`, `worn`, `isTornAway`) em HLSL num material `M_Pessoa`, com os 24 números de cada pessoa (os seis `float4` de [`Shaders:1868-1873`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L1868-L1873): `gain`, `band`, `mean`, `veil`, `body`, `marks`) em `Custom Primitive Data` e a faixa de pano já exportada em UV1 (tinta, cobertura).

As marcas de doença e tormento pertencem à narrativa e só a quem ela diz; não são variação de rua.

### 9.7 Lago

A altura da água é uma regra do jogo: quem nada e os barcos usam a mesma função. Ela precisa ser idêntica no material, na DLL e na física.

![Vista do alto: casas de pedra com telhado de barro, uma palmeira, a praia, os píeres e vários barcos à vela no lago, com montes ao fundo.](../imagens/jogo/03-lago-e-pieres.jpg)

*O lago, os píeres e os barcos, vistos por cima das casas. Jogo do iPhone, desenhado na prévia do PC.*

`lakeSurface(p, t, fundo, ondas)` ([`Shaders:2383-2388`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L2383-L2388)), em metros:

```
s = ondas·(0,028·sen(0,54x + 0,21z − 1,1t) + 0,017·sen(−0,29x + 0,41z − 0,77t))
s = s·(0,39 + 0,61·suave((fundo + 0,08)/0,163))
se ondas > 4,2:  s = s + (ondas − 4,2)·mar_curto(p, t)
altura = s·(0,3 + 0,7·suave(0,03→1,1; fundo))
```

`mar_curto` ([`Shaders:2375-2380`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L2375-L2380)): ondas de 0,98 rad/m, 2,1 rad/s, 0,019 m, correndo para (0,894; 0,447). A conta inteira:

```
ao_longo = 0,894x + 0,447z      através = 0,894z − 0,447x
arco  = 0,23·através + 0,11t
fase  = 0,98·ao_longo + 0,9·sen(arco) − 2,1t
crista = 0,72 + 0,28·sen(0,37·através − 0,16·ao_longo + 0,3t)
mar_curto = 0,019·(sen(fase) + 0,4·sen²(fase) − 0,2)·crista
```

| Valor | Número | Shaders |
| --- | --- | --- |
| Cor rasa, média, funda | (0,150; 0,372; 0,352), (0,058; 0,222; 0,262), (0,021; 0,086; 0,130) | 2466 |
| Fundos da mistura | 0,2–1,9 m e 1,9–7,0 m | 2467 |
| Ondulação fina | mapa a cada 18, 31,3, 4,6, 7,9 e 3,4 m, em sentidos diferentes | 2418-2424, 2470 |
| Força | 0,59 e 0,40; −86% de 38 a 210 m | 2463 |
| Reflexo frontal | 0,02 + 0,98·(1 − ângulo)⁵ | 2465 |
| Aspereza | 0,11 a 0,255; + 0,46·espuma + 0,07·vento + 0,08·chuva | 2484 |
| Luz que se perde | 1 − 2^(−2·fundo/…) , no máximo 1,51 × o fundo | 2486 |
| Opacidade | 0,03 na beira a 0,97 | 2487 |
| Espuma da beira | cor (0,6867; 0,7682; 0,6795); de 0 a 0,087 m de fundo | 2473-2479 |
| Cristas quebradas | vento acima de 0,3 da escala e fundo acima de 0,5–1,6 m | 2446 |
| Riscos de temporal | ondas de 4,2 a 8,2 | 2448-2455 |
| Anel de toque | 1,29 m/s, 1,16 s, 0,46 m de largura, os quatro últimos | 2428-2434, [`Core/Lake:50-64`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Lake.swift#L50-L64) |
| Reflexo | (0,78·frontal + 0,087) × (0,53; 0,65; 0,76); vira a cor da hora de 47 a 144 m | 2489-2499 |

**No Unreal.** Existe `M_Lago` (`mapa.py:26-67`): Single Layer Water, nove ondas só na normal, aspereza 0,06, espalhamento (0,0011; 0,0018; 0,0016)/cm e absorção (0,0085; 0,0030; 0,0042)/cm, num plano de 30.720 m. Ela não tem a onda da regra, não desloca a superfície, não tem espuma nem anéis. **Sugestão:** malha com passo de cerca de 1 m perto da câmera (ou Water Mesh do motor com onda própria), `World Position Offset` = altura acima × 100 em Z, tempo vindo da regra e não do nó Time; profundidade pela altura do chão exportada; espuma e anéis como acima; reflexo do Lumen. O espelho plano não se copia. Se o reflexo das casas e dos barcos na água parada não chegar, um Planar Reflection só na beira de Cafarnaum é o segundo teste.

O fundo visto pela água perde vermelho primeiro: exp(−d·(2,1; 0,45; 0,4)) por metro ([`Shaders:890-900`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L890-L900)). Em centímetros: absorção (0,021; 0,0045; 0,0040).

### 9.8 Capim, plantas e cobertura do chão

Nada disso existe no projeto Unreal. As plantas são geradas no próprio shader a partir de números; não há malha para importar.

**Capim da primavera** ([`App/MeadowView:22-31`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/MeadowView.swift#L22-L31)), com R = `plantRange`; não existe no essencial:

| Camada | Um tufo a cada | De / até | Lâminas | Largura da base | Altura |
| --- | --- | --- | --- | --- | --- |
| Fino | 0,26 m | 0 / 0,56·R | 6 (4 abaixo de ultra) | 0,0052 m | 0,08 a 0,35 m |
| Largo | 0,52 m | 0,45·R / 2,3·R | 4 (3) | 0,011 m | 0,12 a 0,37 m |
| Flores | 0,42 m | 0 / 1,7·R | 1 | — | 0,16 a 0,34 m |

Flores vermelhas (0,56; 0,017; 0,010), amarelas (0,74; 0,47; 0,030) e brancas (0,66; 0,62; 0,54), pétala de 0,026 m. Aspereza 0,86; luz por trás × 0,32. O herói deita o capim entre 0,16 e 0,62 m dele.

**Plantas de cultivo e do mato** ([`App/PlantView:39-48`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/PlantView.swift#L39-L48), [`:108`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/PlantView.swift#L108)), distância final × `detail`:

| Planta | Folhas | Altura mínima + variação, m | Meia largura, m | Vista até, m |
| --- | --- | --- | --- | --- |
| Caniço | 13 | 1,00 + 1,35 | 0,0125 | 170 |
| Trigo | 8 | 0,50 + 0,42 | 0,0045 | 120 |
| Alho-poró | 10 | 0,24 + 0,27 | 0,0105 | 62 |
| Fava | 18 | 0,095 + 0,085 | 0,043 | 62 |
| Videira | 34 | 0,09 + 0,09 | 0,062 | 105 |
| Espinheiro | 70 | 0,10 + 0,12 | 0,0056 | 150 |
| Mostarda | 92 | 0,44 + 0,52 | 0,0034 | 170 |
| Junco | 30 | 0,42 + 0,46 | 0,0040 | 130 |

Com a distância (13 e 38 m × `detail`) sobram 100%, 62% e 42% das folhas, com largura × 1, 1,45 e 2,3, e no último passo só 60% dos pés ([`:64-65`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/PlantView.swift#L64-L65), [`:94-99`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/PlantView.swift#L94-L99)). O espinheiro tem 14 frutos vermelhos e a mostarda 52 flores amarelas (0,70; 0,52; 0,03).

**Cobertura** (pedra, palha, folha, capim, erva): ladrilhos de 4 m, espalhamento 0,4 ([`Core/GroundCover:4`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/GroundCover.swift#L4), [`:27`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/GroundCover.swift#L27)); vista até `plantRange` (plantas) ou `dryRange` (secas); aspereza 0,898 e 0,976; manchas de contato (0,0176; 0,0080; 0,0012) × 0,47.

**No Unreal (sugestão).** Exportar uma malha por planta com a mesma conta, em três sementes; capim em tufos por Landscape Grass não serve (o chão é malha, não Landscape), então PCG ou instâncias com Nanite Foliage, colocadas pela função `meadowAt` e pelas listas de canteiros da regra; o herói deita o capim por um render target pequeno em volta dele ou pela posição na `MPC_Tempo`. As distâncias da tabela eram limite de telefone; num PC podem crescer.

### 9.9 Pegadas

Regra e desenho estão em `Core/Shore/Footprints.swift` e [`Shaders:703-772`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L703-L772), [`:936-957`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L936-L957).

| Valor | Número | Onde |
| --- | --- | --- |
| Sandália | 0,28 m; meia largura 0,034 + 0,015 m | [`Footprints:19`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Shore/Footprints.swift#L19) |
| Casco | raio 0,037 m | [`Shaders:725-772`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L725-L772) |
| Passo novo | mais de 0,12 m do último | [`:44`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Shore/Footprints.swift#L44) |
| Guarda | 100 dele, 150 dos outros | [`:64`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Shore/Footprints.swift#L64) |
| Dura | areia (chão abaixo de 0,9 m) 170 s, poeira 75 s; esmaece a partir de 45% do tempo | [`:66`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Shore/Footprints.swift#L66), [`:99-104`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Shore/Footprints.swift#L99-L104) |
| Fundura | 0,72 + 0,09·velocidade | [`:76`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Shore/Footprints.swift#L76) |
| Chuva apaga | 14 s | [`:88`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Shore/Footprints.swift#L88) |
| Onda apaga | 0,8 s, abaixo de 0,09 m | [`:90`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Shore/Footprints.swift#L90) |
| Vista até | 10 a 14 m | [`:113`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Shore/Footprints.swift#L113) |
| Afunda | poeira 0,014 m, areia seca 0,018 m, úmida 0,012 m | [`Shaders:945`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L945) |
| Escurece | 21% a 46%; borda clareia 13% | [`Shaders:949-951`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L949-L951) |
| Mais novas à vista | 0/96/160/240 | [`Core/Quality:73`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Quality.swift#L73) |

Só nasce onde a sola tocou, nunca abaixo de −0,03 m, nem em pedra, capim ou calçada. A regra devolve lugar, rumo, lado e fundura de cada pegada.

**No Unreal (sugestão):** um render target de 28 × 28 m que segue a câmera, em que cada pegada é carimbada uma vez com a sua forma, lido pelo `M_Chao` para normal, cor, aspereza e, na areia, um pouco de deslocamento. Decals também servem para testar: 250 no máximo. A regra de quando nasce e de quando some fica na DLL.

### 9.10 Poeira, ciscos, chuva, respingos, espuma

| Efeito | Números | Onde |
| --- | --- | --- |
| Poeira do passo | nasce acima de 0,25 m/s; 1 nuvem ao andar, 3 ao correr (suave 1,9→3,4 m/s), 5 ao frear acima de 2,4 m/s; bichos a cada 0,5 m; sobe 0,06–0,20 m; dura 1,6–2,4 s; meia largura 0,09 → 0,24–0,44 m; vento × 0,1; cor (0,60; 0,49; 0,36) | [`Core/Shore/StepDust:18-61`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Shore/StepDust.swift#L18-L61), [`Shaders:2647-2686`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L2647-L2686) |
| Onde levanta | solo pisado 0,24→0,45, seco, fora do teto e das cidades pavimentadas; visto de 0,7 a 14 m | [`Shaders:2654-2661`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L2654-L2661) |
| Ciscos ao sol | caixa 4,4 × 2,6 × 4,4 m, 2,3 m à frente; meia largura 1,3–3,5 mm; só onde há sol com sombra em volta; × 3 na sala | [`Shaders:2690-2720`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L2690-L2720) |
| Chuva | cada gota numa caixa de 15 × 10 × 15 m × (0,45 a 1,6), em volta do olho; cai 7,6–9,2 m/s e anda 3,1 m/s para (0,894; 0,447); risco 0,17–0,26 m; opacidade 0,27; número = `raindrops` × chuva | [`Shaders:2543-2561`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L2543-L2561), [`App/Renderer:821-830`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Renderer.swift#L821-L830) |
| Coroa da gota | quadrado de 17 m, 0,24 s; número = 16% das gotas | [`Shaders:2569`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L2569), [`App/Renderer:827`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Renderer.swift#L827) |
| Poeira do vento | vento acima de 1,35 × a brisa e chão seco; 90 véus (45 abaixo de 2000 gotas); quadrado de 30 m; cor (0,47; 0,37; 0,26); opacidade 0,55 | [`Shaders:2593-2611`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L2593-L2611) |
| Respingo dos pés | 120 gotas, 12 rendas de 14 cantos, 1,7–2,6 s | [`Core/Shore/FootSplash:15`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Shore/FootSplash.swift#L15), [`:49`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Shore/FootSplash.swift#L49) |
| Anel | cor (0,7157; 0,8388; 0,8308) | [`Shaders:1404-1578`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L1404-L1578) |
| Respingo de remo | (0,93; 0,97; 0,97) | idem |
| Véu escuro de tormento | raio 1,75 m, 16 voltas, no máximo 8 pessoas | [`Shaders:2746-2798`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L2746-L2798), [`App/GloomView:8`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/GloomView.swift#L8) |

**No Unreal (sugestão):** um sistema Niagara para cada linha, em GPU, que recebe o contato (lugar, rumo, velocidade, sola) da regra e nasce no mesmo instante do som. O efeito não segue o corpo depois de nascer; a régua de aceitação pede isso. Os ciscos podem ler a sombra pela névoa volumétrica; a chuva não pode entrar debaixo de teto.

### 9.11 Panos soltos, redes, cordas e vela

| Coisa | Como é hoje | Onde |
| --- | --- | --- |
| Toldos | três clipes de vento (brisa, vento, rajada) misturados por 0,25/0,6/1,0; vento médio 0,42 × curva | [`Core/Soft/SoftWind:8`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Soft/SoftWind.swift#L8), [`Awnings:9`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Soft/Awnings.swift#L9) |
| Peça mole | esqueleto de até 64 ossos | `Core/Soft/SoftBody` |
| Rede de arremesso | clipes reunida, lançar, cair, puxar, monte; malha fina até 26 m | `Core/Soft/SoftCast`, `App/SoftView` |
| Corda do poço | 16 pontos, 1/120 s, 40 voltas, 3 m, raio 0,013 m | [`Core/Soft/RopeChain:5-17`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Soft/RopeChain.swift#L5-L17) |
| Vela | malha 24 × 15 (12 × 8 no móvel); mastro 1,91 m; altura 5,33 m; panos `0xffecd0`, barra `0x903e2a`, faixa `0xc68c52`; vista até 286 m (185 m no móvel) | [`Core/Galilee/VoyageSail:14`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/VoyageSail.swift#L14), [`:33`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/VoyageSail.swift#L33), [`:75`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/VoyageSail.swift#L75), [`:115`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/VoyageSail.swift#L115) |
| Manta da cama | células de 0,025 m, 68 × 34; dobrada a 1,40 m, aberta a 2,69 m; pende 0,21 m | [`Core/Home/BedCover:12-14`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/BedCover.swift#L12-L14) |

No Unreal (**sugestão**): importar os clipes como esqueletos animados primeiro; Chaos Cloth só onde alguém toca no pano; Cable Component para cordas de varal; a corda do poço pela DLL, porque faz parte da ação.

## 10. Os quatro níveis de qualidade

O nível vem da família do processador gráfico do iPhone ([`Core/Quality:17-24`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Quality.swift#L17-L24)): abaixo de 7, essencial (A12, A13); 7–8, alto (A14 a A16); 9, ultra (A17 Pro, A18); 10 ou mais, máximo (A19). A primeira linha do arquivo avisa: os números são pontos de partida, e só um iPhone físico pode confirmá-los.

| Campo | Unidade | Essencial | Alto | Ultra | Máximo | Linha |
| --- | --- | --- | --- | --- | --- | --- |
| `detail` | × distâncias | 0,6 | 0,8 | 1 | 1,25 | 65 |
| `plantRange` | m | 8,5 | 13,5 | 17 | 24 | 66 |
| `dryRange` | m | 6,5 | 10 | 12,5 | 18 | 67 |
| `mirrorScale` | × imagem | 0 | 0,35 | 0,45 | 0,5 | 68 |
| `contactShade` | — | não | sim | sim | sim | 69 |
| `edgeLooks` | leituras | 0 | 6 | 8 | 12 | 70 |
| `edgeSamples` | leituras | 0 | 8 | 12 | 16 | 71 |
| `airLooks` | passos | 0 | 10 | 14 | 20 | 72 |
| `footprints` | pegadas | 0 | 96 | 160 | 240 | 73 |
| `lightThrough` | — | não | sim | sim | sim | 74 |
| `stepDust` | nuvens | 0 | 30 | 48 | 64 | 75 |
| `motes` | ciscos | 0 | 300 | 500 | 900 | 76 |
| `raindrops` | gotas | 1100 | 2200 | 3400 | 5200 | 77 |
| `renderScale` | × tela | 0,6 | 0,67 | 0,77 | 0,85 | 80-86 |
| `shadowMapSize` | pontos | 1024 | 2048 | 3072 | 4096 | 80-86 |
| `shadowSamples` | leituras | 4 | 9 | 9 | 16 | 80-86 |
| `textureSize` | pontos | 512 | 1024 | 1024 | 1024 | 80-86 |
| `framesPerSecond` | quadros/s | 30 | 60 | 60 | 60 | 80-86 |
| `msaaSamples` | amostras | 4 | 4 | 4 | 4 | 80-86 |
| `maxPixels` | milhões | 1,1 | 1,6 | 2,3 | 3,0 | 80-86 |

Tamanho da imagem = tela × min(1; `renderScale`; raiz(`maxPixels`/pontos da tela)), nunca menor que 16 ([`:91-95`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Quality.swift#L91-L95)).

**Recuo sob calor** (`QualityPace`, [`Core/Quality:99-154`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Quality.swift#L99-L154)): morno, imagem × 0,92; quente ou em Pouca Energia, vale o nível de baixo; o essencial tem um degrau próprio (escala 0,5; 0,75 milhão de pontos; `detail` 0,48); crítico ou Pouca Energia, 30 quadros ([`:123`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Quality.swift#L123)). Três segundos lentos (menos de 93% da meta e a placa ocupada) encolhem a imagem 10%, até 70%.

**Pessoas** ([`Core/StreetCrowd:6-11`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetCrowd.swift#L6-L11)): alcance 38/70/90/118 m; no máximo 40/100/156/240 pessoas. Retrato até 10 m e entre as 12 mais próximas; médio até 23 m e entre as 40; depois a malha de longe ([`:159`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetCrowd.swift#L159)). [`ios/ARQUITETURA.md`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/ARQUITETURA.md) diz 60/100/160 para alto, ultra e máximo: o código decide outra coisa.

**No Unreal (sugestão).** Os quatro níveis existem por causa do telefone. Num PC, começar pelo nível máximo como piso e usar os grupos de escalabilidade do motor:

| Campo do jogo | No Unreal |
| --- | --- |
| `detail` | `r.ViewDistanceScale`; o resto cabe ao Nanite |
| `plantRange`, `dryRange` | distância de corte das instâncias, `foliage.DensityScale` |
| `mirrorScale` | qualidade do reflexo do Lumen |
| `contactShade` | nada: Lumen |
| `edgeLooks`, `edgeSamples`, `shadowSamples`, `shadowMapSize` | raios por ponto do SMRT e `r.Shadow.Virtual.ResolutionLodBiasDirectional` |
| `airLooks` | tamanho da grade da névoa volumétrica |
| `renderScale`, `maxPixels`, `msaaSamples` | `r.ScreenPercentage` com TSR |
| `footprints`, `stepDust`, `motes`, `raindrops` | os mesmos números, como limite dos sistemas |
| `textureSize` | tamanho da reserva de streaming |

## 11. Orçamentos e uso medido

### 11.1 Metas e contagem no iPhone

Metas de projeto, sem medição em aparelho ([`ios/ARQUITETURA.md`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/ARQUITETURA.md), seção 6):

| | Alto | Ultra | Máximo |
| --- | --- | --- | --- |
| Triângulos à vista | 0,8 milhão | 1,4 milhão | 2,2 milhões |
| Chamadas de desenho | 700 | 1000 | 1400 |
| Pessoas com corpo | 60 | 100 | 160 |
| Memória do cenário | 250 MB | 350 MB | 450 MB |

Contado em 27/12/2026 pela prévia no processador, pior de 16 direções, aparelho deitado. **Negrito** passa da meta. A meta não conta reflexo nem sombras.

| Lugar | Cena, alto | Reflexo, alto | Chamadas, alto | Cena, ultra | Reflexo, ultra | Chamadas, ultra |
| --- | --- | --- | --- | --- | --- | --- |
| Magdala, rua | **885 mil** | 0 | 517 | 1,37 mi | 0 | 556 |
| Cafarnaum, aguaceiro | 798 mil | 626 mil | **825** | 1,03 mi | 749 mil | 895 |
| Terraço | **860 mil** | 0 | 592 | 1,10 mi | 0 | 655 |
| Sala de teto aberto (Mc 2) | 556 mil | 0 | 497 | 1,31 mi | 0 | 522 |
| Praia da primeira missão | **1,19 mi** | 1,09 mi | **920** | 1,40 mi | 1,21 mi | 991 |

Na praia, cena e reflexo somam 2,27 milhões no alto e 2,60 no ultra. O nível máximo não foi contado. Quadros por segundo, calor e memória real em aparelho: sem medição.

### 11.2 Limites da prévia

[`ios/tools/previa/orcamento.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/tools/previa/orcamento.json) guarda o custo de 27/12/2026 mais 8%. Serve para impedir que piore; não é meta. O número no nome é o nível (0 essencial, 1 alto, 2 ultra); "volta" são 16 direções.

| Vista | Cena | Sombras | Reflexo | Cena + reflexo | Chamadas | Placa, MB |
| --- | --- | --- | --- | --- | --- | --- |
| rua-1 | 530 mil | 670 mil | 0 | não limitado | 480 | 425 |
| casa-1 | 590 mil | 910 mil | 0 | não limitado | 540 | 425 |
| tarde-1 | 730 mil | 630 mil | 0 | não limitado | 470 | 425 |
| magdala-1 | 800 mil | 740 mil | 0 | não limitado | 540 | 430 |
| margem-1 | 550 mil | 570 mil | 0 | não limitado | 430 | 425 |
| noite-1 | 360 mil | 470 mil | 0 | não limitado | 350 | 425 |
| praia-1 | 290 mil | 330 mil | 150 mil | não limitado | 240 | 410 |
| chuva-1 | 530 mil | 710 mil | 340 mil | não limitado | 670 | 425 |
| paes-1 | 500 mil | 230 mil | 0 | não limitado | 180 | 405 |
| sinagoga-1 | 640 mil | 280 mil | 0 | não limitado | 170 | 420 |
| rua-0 | 400 mil | 520 mil | 0 | não limitado | 410 | 335 |
| chuva-0 | 400 mil | 520 mil | 0 | não limitado | 410 | 335 |
| rua-2 | 690 mil | 790 mil | 0 | não limitado | 520 | 810 |
| chuva-2 | 690 mil | 840 mil | 400 mil | não limitado | 730 | 810 |
| magdala-volta-1 | 960 mil | 760 mil | 0 | 960 mil | 560 | 430 |
| magdala-volta-0 | 810 mil | 590 mil | 0 | 810 mil | 470 | 335 |
| magdala-volta-2 | 1,49 mi | 960 mil | 0 | 1,49 mi | 610 | 810 |
| chuva-volta-1 | 870 mil | 1,11 mi | 680 mil | 1,48 mi | 900 | 430 |
| chuva-volta-0 | 730 mil | 860 mil | 0 | 730 mil | 540 | 335 |
| chuva-volta-2 | 1,12 mi | 1,30 mi | 810 mil | 1,84 mi | 970 | 810 |
| terraco-volta-1 | 930 mil | 1,01 mi | 0 | 930 mil | 640 | 430 |
| terraco-volta-2 | 1,19 mi | 1,25 mi | 0 | 1,19 mi | 710 | 810 |
| sala-volta-1 | 610 mil | 1,53 mi | 0 | 610 mil | 540 | 430 |
| sala-volta-2 | 1,42 mi | 1,98 mi | 0 | 1,42 mi | 570 | 810 |
| praia-volta-1 | 1,29 mi | 1,51 mi | 1,18 mi | 2,46 mi | 1000 | 430 |
| praia-volta-2 | 1,52 mi | 1,68 mi | 1,31 mi | 2,82 mi | 1080 | 810 |

"Cena + reflexo" é o pior par na mesma direção; só as voltas o limitam. "Placa" é a memória da placa gráfica pedida pela prévia, não a de um aparelho.

### 11.3 O que há para desenhar

| Arquivo | Triângulos próprios | Vértices | Peças | Cópias | Materiais | Imagens |
| --- | --- | --- | --- | --- | --- | --- |
| `cenario.bin` (vila) | 498.242 | 437.603 | 12.915 | 73.325 | 74 | 38 |
| `galileia.bin` (região) | 911.011 | 958.703 | 25.184 | 86.101 | 53 | 33 |
| `templo.bin` | 68.996 | 92.911 | 42 | 298 | 14 | 11 |

Limites de memória do desenhista ([`App/Renderer:70-79`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Renderer.swift#L70-L79), [`App/Screen:237`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Screen.swift#L237)), que não se copiam: 96 portas, 8192 pedaços de cobertura, 1024 peças movidas, 4096 cordas, 3 quadros em andamento.

### 11.4 Orçamento no Unreal

Medições de custo da imagem no Unreal: **não encontradas** nos arquivos lidos. `jogar.py` com `GTA_TESTE` mede o tempo mediano e o de 95% dos quadros durante 16 s; é a ferramenta que existe para isso.

**Sugestão** de metas para começar, a confirmar no PC de destino com `stat unit`, `stat gpu` e `ProfileGPU`, imagem final de 1080p:

| Item | Ponto de partida |
| --- | --- |
| Quadro | 16,6 ms |
| Nanite e base | 4 ms |
| Sombras virtuais | 3 ms |
| Lumen, luz e reflexo | 5 ms |
| Névoa, água, partículas | 2 ms |
| TSR e filme | 1,5 ms |
| Pessoas com corpo | 100, como o ultra |
| Memória de texturas | 2 GB de reserva |

Com Nanite a conta de triângulos à vista deixa de ser o limite. O que passa a pesar: vegetação com recorte, deslocamento por vento, corpos com esqueleto (627 ossos no herói), número de luzes com sombra e camadas transparentes.

## 12. Roupa: ClothSheet e Weave como ponto de partida para o Chaos Cloth

### 12.1 Como o pano do jogo funciona

`Core/Hero/ClothSheet.swift` simula grades de ossos, não os vértices. Cada fio é uma restrição com complacência (metros por newton): 0 seria rígido. A conta anda em passos de 1/60 s, cada um em 8 partes ([`:143`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Hero/ClothSheet.swift#L143)), no máximo 6 passos por quadro ([`:440`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Hero/ClothSheet.swift#L440)). Ao nascer, o pano assenta em 48 passos ([`:551`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Hero/ClothSheet.swift#L551)); um salto de mais de 0,9 m ou uma virada brusca o assenta de novo ([`:433-435`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Hero/ClothSheet.swift#L433-L435)).

Grades do herói: túnica 40 colunas × 9 linhas; manto atrás 9 × 7; manto à frente 4 × 5; mangas 10 × 5 cada; mechas 5 × 2. Discípulos: túnica 20 × 6 e uma manga; João também tem manto 5 × 6 e 4 × 5. Nomes `cloth_tunic_CC_R`, com a linha 0 presa ao corpo ([`:206`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Hero/ClothSheet.swift#L206)).

O tecido é linho quando a túnica tem mais de 24 colunas; senão, lã ([`:231`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Hero/ClothSheet.swift#L231)). A escala do corpo é o comprimento da coxa dividido por 0,40 m ([`:234`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Hero/ClothSheet.swift#L234)).

### 12.2 Constantes comuns (`Wool`, linhas 60-91)

| Nome | Valor | Unidade | O que é |
| --- | --- | --- | --- |
| `area` | 0,35 | kg/m² | peso do pano |
| `air` | 1,2 | kg/m³ | densidade do ar |
| `windward` / `lee` | 0,40 / 0,14 | — | empurrão do lado do vento e do outro |
| `bow` / `wake` | 0,76 / 0,36 | — | ar à frente e atrás do corpo |
| `own` | 1,1 | — | quanto do vento da própria marcha sente |
| `grip` | 0,20 | — | atrito com o corpo |
| `warp` / `weft` | 2e-6 / 2e-5 | m/N | fio ao longo e em volta |
| `squeeze` / `shear` / `drape` | 1e-2 / 1e-2 / 2e-1 | m/N | compressão, viés da túnica, viés do manto |
| `bend` / `round` | 0,3 / 0,15 | m/N | dobra ao longo e em volta |
| `fold` / `flute` | 0,02 / 0,03 | m/N | prega que se fecha; prega como viga |
| `crease` | 0,12 | m | quanto a prega dobra antes de ceder |
| `loss` | 4,4 | por s | velocidade que se perde |
| `margin` | 0,012 | m | folga até o corpo e o chão |
| `tether` | 1,03 | × | mais longe que o fio pode ir do preso |
| `pleatTop` / `pleat` | 0,06 / 0,60 | — | quanto abre no cinto e embaixo |
| `deep`, `proud`, `crimp` | 0,034 m; 0,35; 0,02 m/N | | fundura das pregas, parte para fora, viga em volta |
| `wave`, `ease`, `ripple`, `ironed` | 0,11 m; 0,50; 0,022 m; 0,70 | | dobras finas só da imagem |
| `half`, `back`, `passed`, `press` | 0,6; 0,003 m; 0,05 m; 0,012 m | | contato da perna e do manto |
| `under`, `brim`, `burst` | 0,045; 0,04; 0,18 m | | manto sobre a túnica |
| `toss` | 0,8 | m/s | subida máxima da ponta do manto |
| `tailPush` / `tailLate` / `tailSpin` | 2,0 m/s²; 0,5 m/s; 1,0 rad/s | | o que o manto sente dos trancos |
| `brush` / `shove` | 0,003 / 0,006 | m por parte | quanto o braço empurra |
| `tail` / `buckle` | linha 5 / 1,0 | | começo da ponta solta; arrasto contra o ar |

**Trancos** (`Carriage`, [`:12-39`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Hero/ClothSheet.swift#L12-L39)): o pano só sente até 10 m/s² e 4,5 rad/s do corpo, e guarda até 2,0 m/s do que não sentiu. É o que impede a túnica de voar quando ele bate numa parede ou o jogador vira de repente.

### 12.3 `Weave`: lã e linho (linhas 94-140)

| Nome | Lã (discípulos) | Linho (Jesus) | O que muda |
| --- | --- | --- | --- |
| `pleatTop` | 0,06 | 0,30 | abre no cinto |
| `pleat` | 0,60 | 0 | abre embaixo |
| `open` | 3 | 4 | linha em que começa a abrir |
| `fold` | 0,02 | 0,015 | fecha a prega |
| `squeeze` | 1e-2 | 1e-2 | compressão |
| `shear` | 1e-2 | 0,01 | viés |
| `flute` | 0,03 | 0,07 | viga da prega: mais mole |
| `crimp` | 0,02 | 0,30 | dobra em volta: mais mole |
| `loss` | 4,4 | 4 | por s |
| `own` | 1,1 | 1,1 | vento próprio |
| `grip` | 0,20 | 0,5 | atrito |
| `late` | 2,0 | 1 | m/s |
| `fall` | 1e9 | 12 | m/s²: queda máxima do corpo sob o pano |
| `deep` | 0,034 | 0 | dobras da conta (as do linho estão na malha) |
| `ripple` | 0,022 | 0 | dobras da imagem |
| `belly` | 3 | 4 | linhas encostadas na barriga |
| `heel` / `toe` / `fast` | −1 / 0 / 0 | 4 / 1 / 4 | linhas em que o calcanhar é sentido |
| `rise` | 1,5 | 1,5 | m/s, subida do quadril que liga `fast` |
| `astride` | 0 | 0,6 | folga ao montar |
| `limp` | 0 | 40 | prega mole ao deitar |
| `brace` | 0 | 0,7 | prega firme ao sentar no chão |
| `sail` | 1 | 0,3 | vento no manto |
| `sleeve` | 0 | 0,040 m | braço mais grosso sob o manto |
| `apron` | 4,4 | 15 | perda por s da ponta da frente |
| `cling` | sem limite | 0,045 m | distância em que a ponta volta a colar |
| `lie` / `close` | 0,03 / 0,03 m | 0,09 / 0,05 m | altura do manto sobre a túnica |
| `turn` | sem limite | 0,04 m | impede a túnica de virar do avesso |
| `windward` | 0,40 | 1 | vento da marcha |
| `broad` | 1 | 2 | colunas sentidas pelo manto |
| `yields` | 0,5 | 0,15 | quanto a túnica cede ao manto |
| `held` / `slip` | 0,03 / 0,20 | 0,007 / 0,2 | prega e atrito na corrida |

Pregas: cristas em 0, 4, 9, 13, 16 e 20 de vinte; funduras 1,0/0,8/1,1/0,75/0,9 ([`:142`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Hero/ClothSheet.swift#L142)). De propósito não são iguais.

### 12.4 O corpo sob o pano (linhas 245-257)

Cápsulas com raio em metros, da ponta de cima à de baixo, × a escala do corpo:

| Parte | Raio cima → baixo, m | cm |
| --- | --- | --- |
| Coxa | 0,086 → 0,068 | 8,6 → 6,8 |
| Canela | 0,068 → 0,056 | 6,8 → 5,6 |
| Calcanhar (0,045 atrás, 0,050 abaixo) | 0,054 → 0,042 | 5,4 → 4,2 |
| Ponta do pé (0,105 à frente, 0,060 abaixo) | 0,036 → 0,034 | 3,6 → 3,4 |
| Quadril | 0,100 | 10,0 |
| Tronco | 0,105 → 0,115 | 10,5 → 11,5 |
| Braço (+ `sleeve`) | 0,052 → 0,046 | 5,2 → 4,6 |
| Antebraço (+ `sleeve`) | 0,046 → 0,040 | 4,6 → 4,0 |
| Mão | 0,038 → 0,028 | 3,8 → 2,8 |

Outras medidas: gravidade 9,81 m/s² ([`:768`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Hero/ClothSheet.swift#L768)); vento perto do chão 0,25 + 0,35·(h/1,5) ([`:748`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Hero/ClothSheet.swift#L748)); força do ar 0,5·1,2·área·v² ([`:751-757`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Hero/ClothSheet.swift#L751-L757)); chão = piso + 0,012 m ([`:723`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Hero/ClothSheet.swift#L723)); corrida reconhecida de 2,2 a 4,0 m/s ([`:689`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Hero/ClothSheet.swift#L689)); abertura ao montar com os joelhos a 0,30–0,55 m ([`:510-514`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Hero/ClothSheet.swift#L510-L514)).

### 12.5 Mangas e cabelo

| Peça | Rigidez | Arrasto | Peso | Espessura, m |
| --- | --- | --- | --- | --- |
| `cloth_tunic` (corrente simples) | 26 | 1,5 | 1 | 0,028 |
| `cloth_mantle` | 34 | 1,2 | 1 | 0,05 |
| `cloth_sleeve` | 90 | 5 | 0,35 | 0 |
| `hair_lock` | 120 | 0,55 (calma 14) | 0,3 | 0 |
| `hair_` | 190 | 7 | 0,12 | 0 |

([`Core/Hero/ClothChains:37-44`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Hero/ClothChains.swift#L37-L44).) O cabelo é afastado de esferas: pescoço 0,062 m, peito 0,105 m, ombros 0,080 m ([`:130`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Hero/ClothChains.swift#L130)). Mangas (`Core/Hero/SleeveCloth.swift`): dobra 0,06 m, vale 0,065 m, ar 1,5 por s, atrito 3,5 por s, escorrega até 0,105 m, no máximo 9 m/s.

### 12.6 Passagem para o Chaos Cloth (sugestão inteira)

Ninguém experimentou estes números no Unreal. Os nomes dos campos devem ser conferidos na versão 5.9.

| No jogo | No Chaos Cloth | Valor inicial |
| --- | --- | --- |
| `area` | densidade | 0,35 kg/m² |
| 8 partes de 1/60 s | subdivisões, iterações | 8 e 1 |
| `warp`, `weft` | rigidez de esticar, anisotrópica | 1/complacência: 500.000 e 50.000 N/m; usar o máximo que a versão aceitar |
| `squeeze` | resistência à compressão (buckling) | 100 N/m, muito menor que esticar |
| `shear` / `drape` | rigidez no viés | 100 N/m túnica, 5 N/m manto |
| `flute`, `held`, `crimp` | rigidez de dobra, ao longo e em volta | 14, 143 (correndo) e 3,3 |
| `loss`, `apron` | amortecimento | 1 − exp(−4/60) = 0,064 por 1/60 s; ponta da frente 0,22 |
| `grip` | atrito | 0,5 linho, 0,2 lã |
| `margin` | espessura de colisão | 1,2 cm |
| `tether` | limite de longa distância | 1,03 |
| `air`, `windward`, `lee` | densidade do ar, arrasto e sustentação | 1,2 kg/m³; arrasto 1,0 no linho; o motor não separa os dois lados |
| `Carriage` | escala da velocidade e do giro do corpo, com limites | sentir no máximo 1000 cm/s² e 258°/s |
| Vento | vento da `MPC_Tempo`, não o do nível | [seção 3.3](#33-o-tempo) |
| Cápsulas | Physics Asset só para o pano | tabela 12.4 |
| Linha 0 da grade | distância máxima 0 no cinto e no ombro, crescendo até a bainha | pintar |
| Manto sobre a túnica | duas camadas com colisão entre elas | espessura 1,2 cm; é a parte mais arriscada |

O que não passa sozinho: a prega como viga que cai do joelho (`flute` com `crease`), o manto que volta a colar (`cling`), a mudança de firmeza ao sentar, montar e deitar (`brace`, `astride`, `limp`) e o empurrão do braço (`brush`, `shove`). Se o Chaos Cloth não fizer isso, há dois caminhos.

1. **Existe:** os clipes exportados já trazem o pano calculado pelo jogo, porque `GTAExport` filma o corpo com `HeroBody.pose` e grava os 627 ossos (`Motion.swift:215-245`). Parado, andar e correr têm a roupa certa sem simulação nenhuma, com chão plano e sem vento da cena.
2. **Sugestão:** a DLL das regras calcula as grades em tempo real e um nó de animação põe os ossos `cloth_*` no lugar. É a única forma de ter o mesmo pano em gestos, degraus, bancos, no jumento e no barco. Mede-se o custo antes: hoje ele não foi medido em aparelho.

**Sugestão** de ordem: primeiro o caminho 1; depois o 2 só para o herói; Chaos Cloth como experiência lado a lado, julgada em filme. A roupa nunca pode puxar o tronco: Jesus continua ereto com qualquer vento.

## 13. O que faz cada trabalho no Unreal

| Trabalho | No jogo de hoje | No Unreal 5.9 | Estado |
| --- | --- | --- | --- |
| Geometria do mundo | casas em três níveis, crivo de peças | Nanite | existe |
| Cópias | 159 mil instâncias | ISM/HISM ou `APlacings` com 3 números de cor | existe |
| Sombra do sol | duas cascatas com borda variável | Virtual Shadow Maps e ângulo da luz | existe; ângulo a ajustar |
| Luz entre superfícies | hemisfério e truques | Lumen GI | existe |
| Reflexos | espelho plano | Lumen, com luz no ponto atingido | existe |
| Sombra de contato | GTAO | Lumen | existe |
| Feixes de sol | marcha no mapa de sombra | Volumetric Fog | falta |
| Céu | fotografia de três horas | SkyAtmosphere e VolumetricCloud | existe; lua e estrelas faltam |
| Hora e tempo | `DayCourse`, `Climate` | dados da regra → luz, névoa e `MPC_Tempo` | falta |
| Bordas e escala | MSAA e MetalFX | TSR | existe |
| Exposição | olho de 96 pontos | exposição automática com curva | falta (hoje manual) |
| Cores | ACES e cópia do dia | material no lugar do tonemapper | falta |
| Chão | `landFragment` | `M_Chao` | existe em parte |
| Casas | `houseFragment` | `M_Casa` | existe em parte |
| Cenário e folhas | `sceneryFragment` | `M_Cenario`, `M_Folha` | existe em parte |
| Corpos | `heroFragment`, `personFragment` | `M_Corpo` | existe em parte |
| Água | `lakeFragment` | Single Layer Water | existe em parte |
| Capim e plantas | gerados no shader | malhas exportadas + PCG | falta |
| Partículas | quadrados na cena | Niagara | falta |
| Pegadas | tabela lida pelo chão | render target ou decals | falta |
| Pano | grade própria em ossos | clipes assados; depois DLL ou Chaos Cloth | clipes existem |

### 13.1 Não copiar, porque o Unreal já faz

1. As duas cascatas, o filtro da borda, a média de quatro vizinhos e o desvio de profundidade.
2. O GTAO, sua junção 4 × 4 e a cor elevada a (1,22; 1,30; 1,36).
3. O laço dos feixes (`litAir`).
4. O espelho plano, o critério de quando desenhá-lo e a escala `mirrorScale`.
5. O brilho GGX e o hemisfério de duas cores.
6. A luz da porta e a luz do chão nos corpos (`throughDoor`, `bounced`).
7. As manchas de contato pintadas, `Contato de soleiras, pés e jarros`, `Interior / contact`, `Casa / shade` e os cascos sobre a água.
8. A mancha `Reflexo nas fachadas`.
9. MSAA, MetalFX, a escala de imagem e o recuo por calor do iPhone.
10. Os véus de paredes (oclusão), o crivo de peças, os setores de casas e as três malhas de capim por distância.
11. O deslocamento da origem a cada 256 m ([`App/Screen:42-43`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Screen.swift#L42-L43)): o motor tem coordenadas grandes.
12. O empacotamento ASTC, as matrizes de textura e o meio tamanho do essencial.
13. A curva inversa `beforeFilm`, a menos que o céu fotografado e a curva do jogo voltem juntos.
14. A película de água da chuva, feita à mão.
15. O grão de 1/255, se o tonemapper do motor continuar em uso.

### 13.2 Tem de ficar igual

1. A altura da água, em material, regra e física.
2. O mapa de solo pisado e de abrigo, porque pegadas e poeira dependem dele.
3. O tamanho em metros das doze matérias.
4. A direção do sol e da lua em cada hora e a cor de cada hora.
5. As cores finais: curva, tom dividido, cópia do dia, lua que guarda a cor das chamas.
6. Pegada, poeira, anel e respingo só com contato real, no mesmo instante do som.
7. A chuva não entra debaixo de teto; a poeira não levanta em chão molhado.
8. As cores próprias de cada morador, que vêm da regra e não do acaso do motor.
9. O corpo e o rosto revisados de cada pessoa. Quem não passou na revisão não aparece.

## 14. Ordem de trabalho (sugestão)

| # | Entrega | Pronto quando |
| --- | --- | --- |
| 1 | Sol da hora filmada corrigido; relevo dos sete materiais; tabela das horas ligada | a sombra da mesma rua cai para o mesmo lado que na prévia do iPhone |
| 2 | Exposição e curva de filme | pares de fotografia às 16,12 h, pôr do sol, lua e sala |
| 3 | `M_Casa`: poeira no pé, reboco gasto, manchas, casco molhado | fachada a 3 m, lado a lado |
| 4 | `M_Pessoa`: pele, cabelo, roupa, barras, marcas | 30 pessoas numa rua sem roupa repetida à vista |
| 5 | `M_Chao`: estradas, calçadas, pedras da praia, poças, luz sob a água | rua, praia e estrada |
| 6 | Lago com a onda da regra, espuma e anéis | barco e nadador assentam na água desenhada |
| 7 | Pele, pano fino e cabelo do herói | frente, lado, costas e três quartos, em movimento |
| 8 | Capim, plantas, cobertura | as mesmas manchas verdes que na prévia |
| 9 | Pegadas e Niagara | cada efeito nasce do contato, com o som |
| 10 | Feixes, noite, lamparinas, tempo | sinagoga, sala à noite e aguaceiro |
| 11 | Pano em tempo real | filme ao lado do filme de referência do projeto, que não é público; Jesus ereto |

Como provar cada etapa: mesma câmera, mesma hora e mesmo lugar no jogo e no Unreal, antes e depois lado a lado. Os quinze lugares fixos da prévia ([`ios/ARQUITETURA.md`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/ARQUITETURA.md), seção 7) servem de lista. As câmeras de `mapa.py:204` usam campo de visão de 75° e as de `jogar.py:164`, 72°; para comparar é preciso usar o campo de visão do jogo, que a parte da câmera deste plano informa. Escrever não é estar pronto: só a fotografia e o filme contam.

## 15. Lacunas e diferenças conhecidas

**Sem medição**
- Nenhum número de quadros, calor ou memória foi medido em iPhone. O nível máximo nunca foi contado.
- Custo da imagem no Unreal: não encontrado.

**Diferenças entre documento e código**
- Pessoas: documento 60/100/160, código 100/156/240 (alto, ultra, máximo).
- Sol do `mapa.py` com o rumo errado ([seção 3.2](#32-as-horas)).
- Relevo de sete materiais do cenário de cabeça para baixo ([seção 1](#1-conversão-para-o-unreal)).
- O pôr do sol fixo e o do relógio têm rumos diferentes.

**Faltava no projeto Unreal, na cópia lida**
- Hora, tempo, noite, lua, estrelas, lamparinas, fogueira.
- Exposição do olho e cores de filme.
- Estradas, calçadas, pedras da praia, poças, luz sob a água, pegadas.
- Onda da regra, espuma, anéis e esteira.
- Capim, plantas e cobertura.
- Vento em qualquer material, embora os pesos já venham em UV1.
- Poeira e reboco gasto nas casas; casco molhado.
- Cores próprias, pele, idade e marcas dos moradores.
- Pele e transmissão do pano no herói; material de cabelo.
- Dobras finas da lã dos quatro discípulos, tiradas na exportação.
- Todas as partículas e a névoa volumétrica.

**Não encontrado no código**
- Material próprio de cabelo e barba.
- Uso no iOS de `galilee-caustics.webp`.
- Valores de luz em unidades físicas (lux, candela). O jogo usa números sem unidade; a relação 75.000 lux = força 5,7 é sugestão.

**Vários materiais do cenário aparecem com 0 triângulos no anexo.** São usados por formas colocadas uma a uma (barcos, animais, portas, objetos) ou não têm uso; esta leitura não separou os dois casos.

## 16. Licenças que tocam a imagem

Rocky Gravel é da Poly Haven, CC0. As doze matérias e os moradores vêm de imagens geradas para o projeto. As malhas das figuras são privadas e não são MIT nem CC0. O texto bíblico é da Bíblia Livre, CC BY 4.0 BR. Fonte: [`ios/TERCEIROS.md`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/TERCEIROS.md).

## Anexo A. Materiais do cenário

Lidos dos três arquivos assados. "Tinta" é linear e multiplica a textura. "Relevo, força" traz x e y. O shader usa (x, −y) sobre a imagem ([`Shaders:1150`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/Shaders.metal#L1150)): y negativo quer dizer verde para cima, y positivo com relevo quer dizer verde para baixo (sete materiais, [seção 1](#1-conversão-para-o-unreal)). "Interna n" é uma imagem guardada dentro do próprio arquivo, listada depois da tabela. "Triângulos" soma as formas guardadas, cada uma uma só vez, sem as cópias; a soma da coluna é a da [seção 11.3](#113-o-que-há-para-desenhar). Todos os materiais dos três arquivos são usados. "Peças com nome" traz até quatro nomes, dos que têm mais triângulos aos que têm menos; — quer dizer que as peças do material não têm nome. "add" é mistura aditiva, "alpha" é transparência, "corte" é recorte por alfa.

### A.1 Vila: `cenario.bin`

| nº | Cor | Relevo | Aspereza | Tinta | Aspereza × | Metal | Relevo, força | Marcas | Triângulos | Peças com nome |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 0 | rough-wood-map-1024 | rough-wood-normalMap-1024 | rough-wood-roughnessMap-1024 | 1 1 1 | 1 | 0 | 0,64/-0,64 | — | 1.260 | Voltas de sisal; Cordas estendidas; Estacas das coberturas; Folhas móveis |
| 1 | earth-map-1024 | earth-normalMap-1024 | earth-roughnessMap-512 | 0,61 0,648 0,69 | 1 | 0 | 0,31/-0,31 | — | 1.360 | — |
| 2 | rough-wood-map-1024 | rough-wood-normalMap-1024 | rough-wood-roughnessMap-1024 | 0,672 0,451 0,271 | 0,92 | 0 | 1/-1 | — | 12 | — |
| 3 | interna 6 (128×128) | — | — | 1 1 1 | 1 | 0 | 1/1 | duas faces | 428 | — |
| 4 | stone-map-1024 | stone-normalMap-1024 | stone-roughnessMap-512 | 1 1 1 | 0,95 | 0 | 1/-1 | — | 3.120 | — |
| 5 | rough-wood-map-1024 | rough-wood-normalMap-1024 | rough-wood-roughnessMap-1024 | 1 1 1 | 0,91 | 0 | 0,52/-0,52 | duas faces | 88.260 | Pontaletes, travessas e amarras; Rede e cordões; Cavaletes; Barco / 0 mastro; e mais 42 |
| 6 | paving-map-1024 | paving-normalMap-1024 | paving-roughnessMap-512 | 1 1 1 | 0,91 | 0 | 0,78/-0,78 | duas faces | 3.256 | Rampa e alvenaria de basalto; Blocos da margem; Feira / muro 1 longe; Feira / muro 2 longe; e mais 3 |
| 7 | interna 13 (256×256) | — | — | 1 1 1 | 0,84 | 0 | 1/1 | duas faces | 71.553 | Juncos da enseada; Barco / 2 vela; Barco / 3 vela; Barco / 6 vela; e mais 29 |
| 8 | reed-map-1024 | reed-normalMap-1024 | reed-roughnessMap-512 | 1 1 1 | 0,91 | 0 | 0,56/-0,56 | duas faces | 5.168 | Barco / cesto; Feira / gaiola; Feira / cesto; Barco / cesto ao longe; e mais 3 |
| 9 | — | — | — | 1 1 1 | 1 | 0 | 1/1 | sem luz add duas faces | 2.282 | Lamparinas a óleo |
| 10 | interna 17 (256×256) | interna 18 (256×256) | — | 1 1 1 | 0,93 | 0 | 0,68/0,68 | — | 140 | Interior / floor |
| 11 | earth-map-1024 | earth-normalMap-1024 | earth-roughnessMap-512 | 1 1 1 | 1 | 0 | 0,38/-0,38 | — | 2.336 | Interior / wash; Talhas no terraço |
| 12 | interna 19 (256×256) | — | — | 1 1 1 | 1 | 0 | 1/1 | duas faces | 20.310 | Interior / tray; Interior / herbs; Interior / bedding; Interior / flax; e mais 9 |
| 13 | rough-wood-map-1024 | rough-wood-normalMap-1024 | rough-wood-roughnessMap-1024 | 1 1 1 | 1 | 0 | 0,55/-0,55 | — | 300 | Interior / shelf; Interior / rail |
| 14 | interna 20 (64×64) | — | — | 0,0176 0,0075 0,0021 | 1 | 0 | 1/1 | sem luz opacidade 0,63 alpha | 2 | Interior / contact |
| 15 | interna 21 (256×256) | interna 22 (256×256) | — | 1 1 1 | 0,87 | 0 | 1/1 | duas faces | 17.322 | Interior / potter; Interior / grains; Interior / fruit; Interior / bakery |
| 16 | earth-map-1024 | earth-normalMap-1024 | earth-roughnessMap-512 | 1 1 1 | 1 | 0 | 0,26/-0,26 | — | 5.048 | Casa / grain; Casa / oven; Casa / water; Casa / lamp |
| 17 | stone-map-1024 | stone-normalMap-1024 | stone-roughnessMap-512 | 1 1 1 | 1 | 0 | 0,95/-0,95 | — | 1.032 | Casa / mill; Casa / rotor |
| 18 | reed-map-1024 | reed-normalMap-1024 | reed-roughnessMap-512 | 1 1 1 | 1 | 0 | 0,47/-0,47 | — | 212 | Casa / mat |
| 19 | interna 20 (64×64) | — | — | 0,0116 0,0056 0,003 | 1 | 0 | 1/1 | sem luz opacidade 0,64 alpha | 2 | Casa / shade |
| 20 | rough-wood-map-1024 | rough-wood-normalMap-1024 | rough-wood-roughnessMap-1024 | 1 1 1 | 1 | 0 | 0,78/-0,78 | — | 460 | Casa / lever |
| 21 | — | — | — | 3,1 1,4 0,35 | 1 | 0 | 1/1 | sem luz | 42 | Casa / flame |
| 22 | — | — | — | 1 1 1 | 1 | 0 | 1/1 | sem luz | 714 | Casa / embers |
| 23 | — | — | — | 1 1 1 | 1 | 0 | 0,75/0,75 | — | 864 | Casa / kernels |
| 24 | rough-wood-map-1024 | rough-wood-normalMap-1024 | rough-wood-roughnessMap-1024 | 1 1 1 | 1 | 0 | 0,62/-0,62 | — | 5.792 | Mercado / table; Mercado / frame; Mercado / waiting; Mercado / seat; e mais 6 |
| 25 | stone-map-1024 | stone-normalMap-1024 | stone-roughnessMap-512 | 1 1 1 | 1 | 0 | 0,79/-0,79 | — | 1.504 | Mercado / well; Poço / pedra |
| 26 | — | — | — | 1 1 1 | 0,12 | 0,16 | 1/1 | — | 144 | Mercado / water |
| 27 | interna 23 (512×512) | interna 24 (512×512) | — | 1 1 1 | 0,87 | 0 | 1/1 | duas faces | 32.742 | Banca de frutas · 1; Banca de frutas · 2; Banca de frutas · 3; Mesa do pão · 3; e mais 11 |
| 28 | interna 20 (64×64) | — | — | 1 1 1 | 1 | 0 | 1/1 | sem luz alpha duas faces | 6.876 | Contato de soleiras, pés e jarros |
| 29 | paving-map-1024 | paving-normalMap-1024 | paving-roughnessMap-512 | 2,53 2,53 2,53 | 1 | 0 | 0,6/-0,6 | — | 340 | Lascas de basalto; Seixos de soleira |
| 30 | earth-map-1024 | earth-normalMap-1024 | earth-roughnessMap-512 | 2,43 2,43 2,43 | 1 | 0 | 0,14/-0,14 | duas faces | 40 | Palha e folhas secas |
| 31 | earth-map-1024 | earth-normalMap-1024 | earth-roughnessMap-512 | 1 1 1 | 1 | 0 | 0,45/-0,45 | emissivo 0,0404 0,0114 0,0021 | 456 | Nicho com lucerna |
| 32 | — | — | — | 1 0,905 0,611 | 1 | 0 | 1/1 | sem luz | 48 | Pavios ao entardecer |
| 33 | interna 20 (64×64) | — | — | 1 0,292 0,063 | 1 | 0 | 1/1 | sem luz add | 2 | Reflexo nas fachadas |
| 34 | rough-wood-map-1024 | rough-wood-normalMap-1024 | rough-wood-roughnessMap-1024 | 1 1 1 | 1 | 0 | 0,74/-0,74 | — | 2.732 | Parreiras / ramos e espaldeiras |
| 35 | interna 25 (128×128) | — | — | 1 1 1 | 0,82 | 0 | 1/1 | corte 0,48 duas faces | 1.024 | Parreiras / folhas |
| 36 | interna 26 (64×64) | — | — | 1 1 1 | 0,95 | 0 | 1/1 | alpha duas faces | 420 | Redes / linho |
| 37 | rough-wood-map-1024 | rough-wood-normalMap-1024 | rough-wood-roughnessMap-1024 | 1 1 1 | 1 | 0 | 0,4/-0,4 | — | 1.400 | Redes / boias e pesos |
| 38 | rough-wood-map-1024 | rough-wood-normalMap-1024 | rough-wood-roughnessMap-1024 | 1 1 1 | 1 | 0 | 0,54/-0,54 | — | 3.776 | Madeiramento; Apoio no parapeito; Degraus e amarras; Estacas do varal; e mais 1 |
| 39 | reed-map-1024 | reed-normalMap-1024 | reed-roughnessMap-512 | 1 1 1 | 1 | 0 | 0,64/-0,64 | duas faces | 1.282 | Coberta de caniço; Esteira de secagem |
| 40 | — | — | — | 1 1 1 | 1 | 0 | 1/1 | duas faces | 240 | Terraços distantes / jars; Terraços distantes / mat; Terraços distantes / linen; Terraços distantes / line; e mais 1 |
| 41 | — | — | — | 1 1 1 | 1 | 0 | 1/1 | — | 10 | Escadas distantes |
| 42 | olive-colour-1024 | olive-normal-1024 | — | 1 1 1 | 0,924 | 0 | 0,72/-0,72 | — | 10.034 | olive-wood-detail; olive-wood-lane; olive-wood-ridge |
| 43 | leaf-2048 | — | — | 1 1 1 | 0,82 | 0 | 1/-1 | corte 0,36 duas faces folha | 3.848 | olive-buds-detail; palm-fronds-detail; bush-detail; grass-detail; e mais 2 |
| 44 | leaf-2048 | — | — | 1 1 1 | 0,82 | 0 | 1/-1 | corte 0,235 duas faces folha | 832 | olive-buds-lane; palm-fronds-lane; olive-buds-ridge; herb-lane; e mais 4 |
| 45 | palm-colour-512 | palm-normal-512 | — | 1 1 1 | 0,924 | 0 | 0,72/-0,72 | — | 3.808 | palm-wood-detail; palm-wood-lane; palm-wood-ridge |
| 46 | — | — | — | 1 1 1 | 0,95 | 0 | 1/1 | — | 36 | — |
| 47 | — | — | — | 1 1 1 | 0,9 | 0 | 1/1 | duas faces | 48.662 | Juncos e espigas |
| 48 | paving-map-1024 | paving-normalMap-1024 | paving-roughnessMap-512 | 1 1 1 | 0,83 | 0 | 0,72/-0,72 | duas faces | 14.592 | Lajes da praia |
| 49 | rough-wood-map-1024 | rough-wood-normalMap-1024 | rough-wood-roughnessMap-1024 | 1 1 1 | 0,94 | 0 | 0,46/-0,46 | duas faces | 26.634 | Conserto da rede; Cestos e cordame; Canas trazidas pelo lago |
| 50 | interna 32 (64×192) | — | — | 0,0152 0,008 0,0033 | 1 | 0 | 1/1 | sem luz alpha | 6.852 | Areia úmida |
| 51 | — | — | — | 0,753 0,597 0,397 | 0,76 | 0 | 1/1 | — | 160 | Seixos da margem; Praia / Seixo |
| 52 | rough-wood-map-1024 | rough-wood-normalMap-1024 | rough-wood-roughnessMap-1024 | 1 1 1 | 1 | 0 | 0,56/-0,56 | — | 1.674 | trestle próximo; trestle distante |
| 53 | interna 33 (384×384) | interna 34 (384×384) | — | 1,73 1,67 1,49 | 0,69 | 0 | 0,53/0,57 | — | 9.924 | Ofício / jar próximo; Ofício / bowl próximo; Ofício / jar distante; Ofício / bowl distante; e mais 53 |
| 54 | — | — | — | 1,04 0,915 0,839 | 0,92 | 0 | 1/1 | — | 49.002 | Ofício / basket próximo; Ofício / yarn próximo; Ofício / yarn distante; Ofício / basket distante |
| 55 | interna 20 (64×64) | — | — | 0,0194 0,0075 0,0027 | 1 | 0 | 1/1 | sem luz opacidade 0,58 alpha | 2 | Ofício / Contato |
| 56 | — | — | — | 0,552 0,309 0,119 | 0,86 | 0 | 1/1 | — | 64 | Pesca / Flutuadores de cortiça |
| 57 | — | — | — | 1 1 1 | 0,24 | 0 | 1/1 | duas faces | 568 | Pesca / Captura da rede |
| 58 | interna 35 (256×112) | — | — | 1 1 1 | 1 | 0 | 1/1 | sem luz opacidade 0,68 alpha | 2 | Barco / água |
| 59 | — | — | — | 0,473 0,283 0,0953 | 0,93 | 0 | 1/1 | duas faces | 16 | Barco / alças |
| 60 | — | — | — | 0,584 0,768 0,76 | 0,16 | 0,08 | 1/1 | opacidade 0,67 alpha | 8 | Praia / Gota |
| 61 | earth-map-1024 | earth-normalMap-1024 | earth-roughnessMap-512 | 1 1 1 | 1 | 0 | 0,74/-0,74 | — | 768 | Poço / borda |
| 62 | — | — | — | 1 1 1 | 0,48 | 0,36 | 1/1 | — | 1.596 | Poço / ferragens; Poço / alça; Poço / argola |
| 63 | earth-map-1024 | earth-normalMap-1024 | earth-roughnessMap-512 | 1 1 1 | 1 | 0 | 0,27/-0,27 | — | 1.848 | Poço / cantil |
| 64 | reed-map-1024 | reed-normalMap-1024 | reed-roughnessMap-512 | 1 1 1 | 1 | 0 | 0,39/-0,39 | — | 1.447 | Poço / volta |
| 65 | — | — | — | 0,451 0,658 0,665 | 0,117 | 0,14 | 1/1 | opacidade 0,8 alpha | 20 | Poço / gota |
| 66 | — | — | — | 0,913 0,539 0,178 | 0,82 | 0 | 1/1 | — | 36 | Bicho / Trigo |
| 67 | — | — | — | 1 1 1 | 0,83 | 0 | 1/1 | — | 2.496 | Bicho / Vasilha |
| 68 | — | — | — | 0,063 0,254 0,323 | 0,095 | 0,16 | 1/1 | — | 32 | Bicho / Água |
| 69 | interna 36 (128×128) | — | — | 1 1 1 | 0,93 | 0 | 1/1 | duas faces | 11.753 | Feira / pilha de sacos; Feira / monte de rede; Feira / saco 2; Feira / saco; e mais 2 |
| 70 | interna 37 (256×256) | — | — | 1 1 1 | 0,93 | 0 | 1/1 | corte 0,5 duas faces | 7.530 | Feira / rede no barco; Feira / malha do monte |
| 71 | earth-map-1024 | earth-normalMap-1024 | earth-roughnessMap-512 | 1 1 1 | 0,93 | 0 | 0,9/-0,9 | — | 9.473 | Feira / afloramento 2; Feira / prensa; Feira / afloramento 1; Feira / muro 3; e mais 13 |
| 72 | — | — | — | 1 1 1 | 0,976 | 0 | 1/1 | duas faces | 63 | ground-cover-stone; ground-cover-straw; ground-cover-leaf |
| 73 | — | — | — | 1 1 1 | 0,898 | 0 | 1/1 | duas faces | 151 | ground-cover-grass; ground-cover-herb |

| Imagem interna | Tamanho | Repete | Espaço | Bytes |
| --- | --- | --- | --- | --- |
| 6 | 128 × 128 | sim | sRGB | 23504 |
| 13 | 256 × 256 | sim | sRGB | 64162 |
| 17 | 256 × 256 | sim | sRGB | 91410 |
| 18 | 256 × 256 | sim | linear | 144718 |
| 19 | 256 × 256 | sim | sRGB | 89720 |
| 20 | 64 × 64 | não | linear | 1941 |
| 21 | 256 × 256 | não | sRGB | 93956 |
| 22 | 256 × 256 | não | linear | 127490 |
| 23 | 512 × 512 | não | sRGB | 361201 |
| 24 | 512 × 512 | não | linear | 562142 |
| 25 | 128 × 128 | não | sRGB | 29515 |
| 26 | 64 × 64 | sim | sRGB | 8522 |
| 32 | 64 × 192 | não | linear | 8321 |
| 33 | 384 × 384 | sim | sRGB | 137087 |
| 34 | 384 × 384 | sim | linear | 172061 |
| 35 | 256 × 112 | não | sRGB | 22384 |
| 36 | 128 × 128 | sim | sRGB | 18115 |
| 37 | 256 × 256 | sim | sRGB | 94303 |

### A.2 Região: `galileia.bin`

| nº | Cor | Relevo | Aspereza | Tinta | Aspereza × | Metal | Relevo, força | Marcas | Triângulos | Peças com nome |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 0 | interna 0 (256×256) | interna 1 (256×256) | — | 1 1 1 | 0,93 | 0 | 0,68/0,68 | — | 140 | Interior / floor |
| 1 | earth-map-1024 | earth-normalMap-1024 | earth-roughnessMap-512 | 1 1 1 | 1 | 0 | 0,38/-0,38 | — | 512 | Interior / wash |
| 2 | interna 5 (256×256) | — | — | 1 1 1 | 1 | 0 | 1/1 | duas faces | 12.162 | Interior / tray; Interior / herbs; Interior / bedding; Interior / flax; e mais 2 |
| 3 | rough-wood-map-1024 | rough-wood-normalMap-1024 | rough-wood-roughnessMap-1024 | 1 1 1 | 1 | 0 | 0,55/-0,55 | — | 300 | Interior / shelf; Interior / rail |
| 4 | interna 9 (64×64) | — | — | 0,0176 0,0075 0,0021 | 1 | 0 | 1/1 | sem luz opacidade 0,63 alpha | 2 | Interior / contact |
| 5 | interna 10 (256×256) | interna 11 (256×256) | — | 1 1 1 | 0,87 | 0 | 1/1 | duas faces | 17.322 | Interior / potter; Interior / grains; Interior / fruit; Interior / bakery |
| 6 | earth-map-1024 | earth-normalMap-1024 | earth-roughnessMap-512 | 1 1 1 | 1 | 0 | 0,26/-0,26 | — | 5.048 | Casa / grain; Casa / oven; Casa / water; Casa / lamp |
| 7 | stone-map-1024 | stone-normalMap-1024 | stone-roughnessMap-512 | 1 1 1 | 1 | 0 | 0,95/-0,95 | — | 512 | Casa / mill |
| 8 | reed-map-1024 | reed-normalMap-1024 | reed-roughnessMap-512 | 1 1 1 | 1 | 0 | 0,47/-0,47 | — | 212 | Casa / mat |
| 9 | interna 9 (64×64) | — | — | 0,0116 0,0056 0,003 | 1 | 0 | 1/1 | sem luz opacidade 0,64 alpha | 2 | Casa / shade |
| 10 | rough-wood-map-1024 | rough-wood-normalMap-1024 | rough-wood-roughnessMap-1024 | 1 1 1 | 1 | 0 | 0,62/-0,62 | — | 2.340 | Mercado / table; Mercado / frame; Mercado / stand; Mercado / seat; e mais 2 |
| 11 | interna 5 (256×256) | — | — | 1 1 1 | 1 | 0 | 1/1 | duas faces | 3.362 | Mercado / canopy; Mercado / cloth; Mercado / trays; Mercado / shade |
| 12 | stone-map-1024 | stone-normalMap-1024 | stone-roughnessMap-512 | 1 1 1 | 1 | 0 | 0,79/-0,79 | — | 736 | Mercado / well |
| 13 | — | — | — | 1 1 1 | 0,12 | 0,16 | 1/1 | — | 144 | Mercado / water |
| 14 | interna 18 (512×512) | interna 19 (512×512) | — | 1 1 1 | 0,87 | 0 | 1/1 | duas faces | 32.742 | Mercado / fruit; Mercado / bakery; Mercado / grains; Mercado / fish; e mais 1 |
| 15 | interna 9 (64×64) | — | — | 0,0118 0,0078 0,0039 | 1 | 0 | 1/1 | sem luz opacidade 0,6275 alpha duas faces | 154.080 | Contato de soleiras, pés e jarros |
| 16 | interna 9 (64×64) | — | — | 0,0118 0,0078 0,0039 | 1 | 0 | 1/1 | sem luz opacidade 0,6667 alpha duas faces | 153.264 | Contato de soleiras, pés e jarros |
| 17 | interna 9 (64×64) | — | — | 0,0118 0,0078 0,0039 | 1 | 0 | 1/1 | sem luz opacidade 0,7725 alpha duas faces | 984 | Contato de soleiras, pés e jarros |
| 18 | interna 9 (64×64) | — | — | 0,0118 0,0078 0,0039 | 1 | 0 | 1/1 | sem luz opacidade 0,851 alpha duas faces | 2.310 | Contato de soleiras, pés e jarros |
| 19 | interna 9 (64×64) | — | — | 0,0118 0,0078 0,0039 | 1 | 0 | 1/1 | sem luz opacidade 0,8902 alpha duas faces | 448 | Contato de soleiras, pés e jarros |
| 20 | paving-map-1024 | paving-normalMap-1024 | paving-roughnessMap-512 | 2,53 2,53 2,53 | 1 | 0 | 0,6/-0,6 | — | 340 | Lascas de basalto; Seixos de soleira |
| 21 | earth-map-1024 | earth-normalMap-1024 | earth-roughnessMap-512 | 2,43 2,43 2,43 | 1 | 0 | 0,14/-0,14 | duas faces | 40 | Palha e folhas secas |
| 22 | stone-map-1024 | stone-normalMap-1024 | stone-roughnessMap-512 | 1 1 1 | 1 | 0 | 0,52/-0,52 | — | 1.146 | Cantos de basalto avivado; Umbreiras talhadas; Embasamento de pedra |
| 23 | rough-wood-map-1024 | rough-wood-normalMap-1024 | rough-wood-roughnessMap-1024 | 1 1 1 | 1 | 0 | 0,52/-0,52 | — | 172 | Postigos abertos |
| 24 | earth-map-1024 | earth-normalMap-1024 | earth-roughnessMap-512 | 1 1 1 | 1 | 0 | 0,45/-0,45 | emissivo 0,0404 0,0114 0,0021 | 456 | Nicho com lucerna |
| 25 | — | — | — | 1,51 1,37 0,924 | 1 | 0 | 1/1 | sem luz | 48 | Pavios ao entardecer |
| 26 | interna 9 (64×64) | — | — | 1 0,292 0,063 | 1 | 0 | 1/1 | sem luz opacidade 0,2178 add | 2 | Reflexo nas fachadas |
| 27 | rough-wood-map-1024 | rough-wood-normalMap-1024 | rough-wood-roughnessMap-1024 | 1 1 1 | 1 | 0 | 0,74/-0,74 | — | 2.732 | Parreiras / ramos e espaldeiras |
| 28 | interna 23 (128×128) | — | — | 1 1 1 | 0,82 | 0 | 1/1 | corte 0,48 duas faces | 1.024 | Parreiras / folhas |
| 29 | rough-wood-map-1024 | rough-wood-normalMap-1024 | rough-wood-roughnessMap-1024 | 1 1 1 | 1 | 0 | 0,64/-0,64 | — | 564 | Estacas das coberturas; Cordas estendidas; Voltas de sisal |
| 30 | interna 5 (256×256) | — | — | 1 1 1 | 1 | 0 | 1/1 | duas faces | 3.420 | Panos tingidos 3; Panos tingidos 1; Panos tingidos 2 |
| 31 | interna 24 (64×64) | — | — | 1 1 1 | 0,95 | 0 | 1/1 | alpha duas faces | 420 | Redes / linho |
| 32 | rough-wood-map-1024 | rough-wood-normalMap-1024 | rough-wood-roughnessMap-1024 | 1 1 1 | 1 | 0 | 0,4/-0,4 | — | 1.400 | Redes / boias e pesos |
| 33 | rough-wood-map-1024 | rough-wood-normalMap-1024 | rough-wood-roughnessMap-1024 | 1 1 1 | 1 | 0 | 0,54/-0,54 | — | 892 | Madeiramento; Estacas do varal |
| 34 | reed-map-1024 | reed-normalMap-1024 | reed-roughnessMap-512 | 1 1 1 | 1 | 0 | 0,64/-0,64 | duas faces | 1.282 | Coberta de caniço; Esteira de secagem |
| 35 | interna 5 (256×256) | — | — | 1 1 1 | 1 | 0 | 1/1 | duas faces | 1.800 | Panos no varal; Pano de sombra |
| 36 | earth-map-1024 | earth-normalMap-1024 | earth-roughnessMap-512 | 1 1 1 | 1 | 0 | 0,38/-0,38 | — | 1.824 | Talhas no terraço |
| 37 | — | — | — | 1 1 1 | 1 | 0 | 1/1 | duas faces | 240 | Terraços distantes / jars; Terraços distantes / mat; Terraços distantes / linen; Terraços distantes / line; e mais 1 |
| 38 | — | — | — | 1 1 1 | 1 | 0 | 1/1 | — | 10 | Escadas distantes |
| 39 | rough-wood-map-1024 | rough-wood-normalMap-1024 | rough-wood-roughnessMap-1024 | 1 1 1 | 1 | 0 | 0,54/-0,54 | — | 2.884 | Apoio no parapeito; Degraus e amarras; Montantes |
| 40 | stone-map-1024 | stone-normalMap-1024 | stone-roughnessMap-512 | 1 1 1 | 1 | 0 | 0,86/-0,86 | duas faces | 61.488 | Cais / Cantaria e pedriscos |
| 41 | earth-map-1024 | earth-normalMap-1024 | earth-roughnessMap-512 | 1 1 1 | 1 | 0 | 0,47/-0,47 | duas faces | 19.460 | Cais / Caiação e frisos |
| 42 | rough-wood-map-1024 | rough-wood-normalMap-1024 | rough-wood-roughnessMap-1024 | 1 1 1 | 0,91 | 0 | 0,52/-0,52 | duas faces | 148.168 | Cais / Carpintaria de margem; Cais / Estacas, cordas e tábuas; Cais / barca 41 perto mastro; Cais / barca 42 perto mastro; e mais 14 |
| 43 | reed-map-1024 | reed-normalMap-1024 | reed-roughnessMap-512 | 1 1 1 | 0,91 | 0 | 0,56/-0,56 | duas faces | 25.248 | Cais / Cestaria e coberturas; Cais / carga 0 cesto; Cais / carga 1 cesto; Cais / carga 2 cesto; e mais 1 |
| 44 | interna 25 (256×256) | — | — | 1 1 1 | 0,84 | 0 | 1/1 | duas faces | 230.380 | Cais / Ânforas e provisões; Cais / Tamareiras e gramíneas; Cais / Linho, redes e mercadorias; Cais / carga 0 figos; e mais 13 |
| 45 | paving-map-1024 | paving-normalMap-1024 | paving-roughnessMap-512 | 1 1 1 | 0,91 | 0 | 0,78/-0,78 | duas faces | 4.968 | Cais / Lajes das oficinas |
| 46 | interna 26 (1024×256) | — | — | 1 1 1 | 0,92 | 0 | 1/1 | corte 0,235 duas faces folha | 348 | Bosque / grain 0; Bosque / grain 1; Bosque / grain 2 |
| 47 | leaf-2048 | — | — | 1 1 1 | 0,82 | 0 | 1/-1 | corte 0,36 duas faces folha | 2.842 | Bosque / palm 0 copa; Bosque / olive 0 copa; Bosque / brush 0; Bosque / oats 0; e mais 2 |
| 48 | interna 28 (128×128) | — | — | 1 1 1 | 0,93 | 0 | 1/1 | — | 937 | Bosque / basalt 0; Bosque / course 0; Bosque / shingle 0; Bosque / basalt 1 |
| 49 | olive-colour-1024 | olive-normal-1024 | — | 1 1 1 | 0,924 | 0 | 0,72/-0,72 | — | 5.348 | Bosque / olive 0; Bosque / olive 1; Bosque / olive 2; Bosque / olive 3 |
| 50 | leaf-2048 | — | — | 1 1 1 | 0,82 | 0 | 1/-1 | corte 0,235 duas faces folha | 688 | Bosque / palm 1 copa; Bosque / olive 1 copa; Bosque / palm 2 copa; Bosque / brush 1; e mais 3 |
| 51 | palm-colour-512 | palm-normal-512 | — | 1 1 1 | 0,924 | 0 | 0,72/-0,72 | — | 3.816 | Bosque / palm 0; Bosque / palm 1; Bosque / palm 2; Bosque / palm 3 |
| 52 | interna 9 (64×64) | — | — | 0,0152 0,0086 0,0044 | 1 | 0 | 1/1 | sem luz opacidade 0,62 alpha | 2 | Bosque / contact 0 |

| Imagem interna | Tamanho | Repete | Espaço | Bytes |
| --- | --- | --- | --- | --- |
| 0 | 256 × 256 | sim | sRGB | 91410 |
| 1 | 256 × 256 | sim | linear | 144718 |
| 5 | 256 × 256 | sim | sRGB | 89720 |
| 9 | 64 × 64 | não | linear | 1941 |
| 10 | 256 × 256 | não | sRGB | 93956 |
| 11 | 256 × 256 | não | linear | 127490 |
| 18 | 512 × 512 | não | sRGB | 361201 |
| 19 | 512 × 512 | não | linear | 562142 |
| 23 | 128 × 128 | não | sRGB | 29515 |
| 24 | 64 × 64 | sim | sRGB | 8522 |
| 25 | 256 × 256 | sim | sRGB | 64162 |
| 26 | 1024 × 256 | sim | linear | 75713 |
| 28 | 128 × 128 | sim | linear | 21573 |

### A.3 Templo: `templo.bin`

| nº | Cor | Relevo | Aspereza | Tinta | Aspereza × | Metal | Relevo, força | Marcas | Triângulos | Peças com nome |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 0 | paving-map-1024 | paving-normalMap-1024 | paving-roughnessMap-512 | 1 1 1 | 1 | 0 | 1,14/-1,14 | — | 6.828 | Chão |
| 1 | limestone-map-1024 | limestone-normalMap-1024 | limestone-roughnessMap-512 | 1 1 1 | 1 | 0 | 1,75/-1,75 | — | 32.782 | Muros |
| 2 | limestone-map-1024 | limestone-normalMap-1024 | limestone-roughnessMap-512 | 1 1 1 | 0,96 | 0 | 0,95/-0,95 | — | 4.382 | Casa ao fundo; Cantaria da entrada; Parapeitos da esplanada; Terraços do sul; e mais 5 |
| 3 | rough-wood-map-1024 | rough-wood-normalMap-1024 | rough-wood-roughnessMap-1024 | 0,205 0,102 0,0423 | 0,92 | 0 | 1/-1 | — | 2.396 | Caibros; Madeiramento dos terraços; Folhas abertas; Templo / folha norte Travessas e pranchas; e mais 3 |
| 4 | — | — | — | 0,366 0,195 0,0545 | 0,58 | 0,58 | 1/1 | — | 3.312 | Ferragens do portão; Templo / folha norte Ferragens e argola; Templo / folha sul Ferragens e argola; Gonzos de bronze |
| 5 | limestone-map-1024 | limestone-normalMap-1024 | limestone-roughnessMap-512 | 1 1 1 | 0,89 | 0 | 0,73/-0,73 | — | 1.284 | Colunas; Pórticos do sul |
| 6 | limestone-map-1024 | — | — | 1 1 1 | 1 | 0 | 1/-1 | emissivo 0,0086 0,0152 0,0232 | 3.330 | Muros de arrimo; Rua dos terraços; Açoteias do bairro; Casas altas; e mais 4 |
| 7 | rough-wood-map-1024 | — | — | 0,611 0,429 0,283 | 0,94 | 0 | 1/-1 | — | 570 | Oliveiras do bairro; Oliveiras da encosta |
| 8 | leaf-1024 | — | — | 1 1 1 | 0,84 | 0 | 1/-1 | emissivo 0,0075 0,0123 0,0052 corte 0,235 duas faces folha | 230 | Copas do bairro; Copas da encosta |
| 9 | limestone-map-1024 | — | — | 1 1 1 | 1 | 0 | 1/1 | sem luz | 11.040 | Colinas da Judeia |
| 10 | rough-wood-map-1024 | rough-wood-normalMap-1024 | rough-wood-roughnessMap-1024 | 0,584 0,361 0,175 | 0,9 | 0 | 1/-1 | — | 288 | Templo / mesa; Templo / cadeira |
| 11 | — | — | — | 0,456 0,275 0,0976 | 0,92 | 0 | 1/1 | — | 2.496 | Templo / gaiola |
| 12 | — | — | — | 1 1 1 | 0,3 | 0,62 | 1/1 | emissivo 0,0423 0,0343 0,0176 | 56 | Templo / moeda |
| 13 | interna 10 (32×32) | — | — | 0,0185 0,0123 0,008 | 1 | 0 | 1/1 | sem luz opacidade 0,245 alpha | 2 | Templo / contato |

| Imagem interna | Tamanho | Repete | Espaço | Bytes |
| --- | --- | --- | --- | --- |
| 10 | 32 × 32 | não | linear | 635 |
