# Planta para Unreal Engine 5.9

![Capa: Jesus, de costas, em pé sobre um terraço, olha as casas de pedra, a rua com gente e os barcos no lago, sob um céu rosado de fim de tarde. No céu está escrito Grand Testament Adventure e, abaixo, Planta para Unreal Engine 5.9.](imagens/capa.jpg)

**Grand Testament Adventure** é um jogo em terceira pessoa na Galileia do primeiro século. Você guia Jesus por Cafarnaum, conversa com os vizinhos, rema no lago e vive dezoito missões: dezessete de Marcos e uma de Mateus. Esta planta explica como refazer esse jogo no Unreal Engine 5.9: o que construir, com que peça do motor, em que ordem e com que prova.

> **Situação hoje, 28/12/2026: isto é um plano.**
>
> - Nenhuma das onze etapas foi cumprida no Unreal.
> - Ninguém sabe ainda quanto ela custa num iPhone.
> - O jogo que ela descreve existe, em Swift, e roda no simulador. Ele nunca rodou num iPhone físico.
> - À parte, há um projeto de teste no Unreal, ainda não publicado. Ele começou antes desta planta e muda depressa. A [seção 8 da planta geral](planta/00-planta.md#8-o-que-o-unreal-já-tem) diz o que ele tinha quando ela foi escrita.

**São duas versões do mesmo jogo.** A do navegador e do Windows já se joga: veja o [início do repositório](../../README.md). A do iPhone, em Swift, é a base desta planta; o código dela está no ramo [`claude/ios-nativo-swift-250a68`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/tree/claude/ios-nativo-swift-250a68/ios).

**Nesta página:** [Comece por aqui](#comece-por-aqui) · [A ideia](#a-ideia-em-uma-figura) · [Cafarnaum](#cafarnaum-vista-de-cima) · [Fotografias](#o-jogo-como-ele-é-hoje) · [O herói e a câmera](#o-herói-e-a-câmera) · [Sistemas](#os-19-sistemas) · [Missões](#as-18-missões) · [Etapas](#as-onze-etapas) · [Em aberto](#o-que-ainda-está-em-aberto) · [As sete partes](#as-sete-partes) · [Conferência](#como-foi-conferido) · [Contribuir](#como-contribuir) · [Licenças](#licenças-e-créditos) · [English](#in-english)

---

## Comece por aqui

**Tenho curiosidade.** Fique nesta página e olhe as figuras; toque numa delas para ver grande. Depois leia [o jogo em uma página](planta/00-planta.md#1-o-jogo-em-uma-página) e [a decisão de que tudo depende](planta/00-planta.md#2-a-decisão-de-que-tudo-depende). Se uma palavra for estranha, o [glossário](glossario.md) explica.

**Conheço o Unreal.** Leia [o que levar do jogo](o-que-levar.md), que é curto. Siga para a [planta geral](planta/00-planta.md): sistemas, classes, tabelas e etapas. O [gerador das 23 tabelas](../../tools/unreal/LEIA-ME.md) vem com exemplos de todas elas.

**Quero ajudar com história, arte ou testes.** Escolha um assunto:

- **História:** confira casas, ofícios e lugares na [parte 02](planta/02-mundo.md) e na [parte 03](planta/03-gente.md). Traga a fonte.
- **Arte:** luz, roupa e materiais estão na [parte 06](planta/06-imagem.md).
- **Testes:** as provas de cada etapa estão na [ordem de construção](planta/00-planta.md#7-a-ordem-de-construção). Diga qual é fraca ou falta.

Depois veja [como contribuir](#como-contribuir).

## A ideia em uma figura

```mermaid
%%{init: {"flowchart": {"wrappingWidth": 420}}}%%
flowchart LR
    J["<b>O jogo de hoje traz</b><br/>os textos e os versículos<br/>as missões, passo a passo<br/>os lugares, as rotas, as portas<br/>a hora em que cada um sai de casa<br/>velocidades, massas e tempos"]
    U["<b>O Unreal move</b><br/>Jesus, as pessoas, os animais<br/>a roupa, o cabelo, os gestos<br/>os objetos, inteiros ou quebrados<br/>a água, os barcos, o jumento<br/>a luz e a câmera"]
    J -->|"dados e regras"| U
    classDef jogo fill:#FBF7EC,stroke:#A67C1F,stroke-width:2px,color:#2B2320
    classDef motor fill:#6B1F2E,stroke:#6B1F2E,color:#FBF7EC
    class J jogo
    class U motor
```

Se a coisa tem corpo, quem a move é o Unreal. Se é uma decisão, um texto ou um número, ela vem do jogo.

Algumas regras não mudam. Jesus está sempre ereto. Deus nunca é personagem. A Bíblia é citada ao pé da letra, com a referência na tela; o resto leva a etiqueta "Narrativa do jogo". E a Bíblia orienta, mas nunca tranca o caminho. A lista toda está nas [regras fixas do projeto](planta/00-planta.md#0-regras-fixas-do-projeto).

## Cafarnaum vista de cima

![Planta de Cafarnaum vista de cima. As casas ficam em fileiras dos dois lados da Rua do lago, que desce do norte até a praia. No sul há três cais e barcos no Mar da Galileia. Onze círculos numerados marcam os lugares das missões e seis letras marcam praças e pátios.](imagens/pranchas/mapa-cafarnaum.png)

*Cafarnaum no jogo: casas, bancas, árvores, cais e os lugares das missões. É uma composição sobre o relevo de hoje, não uma reconstrução histórica.*

São 434 casas na vila e 1.361 moradores, cada um com o seu horário. Há outros dois mapas para abrir: [a região em volta do lago](imagens/pranchas/mapa-regiao.png), com doze vilas, e [um dia dos moradores](imagens/pranchas/mapa-dia-moradores.png), de manhã até a noite.

![A rua vista do alto: Jesus anda entre vizinhos, no meio de casas de pedra com telhado de barro, pátios, toldos e palmeiras. O lago aparece ao fundo.](imagens/jogo/11-rua-vista-do-alto.jpg)

*A mesma rua dentro do jogo, vista do alto: telhados, pátios e o lago.*

## O jogo como ele é hoje

As fotografias são do jogo do iPhone, desenhadas por uma prévia no PC. Nenhuma foi tirada num iPhone, e nenhuma é do Unreal.

| ![Jesus, de costas, em pé no começo de uma rua de terra entre casas de pedra escura. À esquerda há uma banca de pães com fregueses; ao fundo, gente andando e o lago.](imagens/jogo/01-rua-de-cafarnaum.jpg) | ![Jesus, de costas, diante de um poço de pedra numa feira à beira do lago. Há bancas com jarros e pães, toldos listrados, uma mulher com um cesto e barcos na água.](imagens/jogo/02-feira-dos-pescadores.jpg) |
|:---:|:---:|
| A rua de Cafarnaum, com a câmera atrás dele. | A Feira dos pescadores, na beira do lago. |
| ![Jesus, de costas, em pé numa rua molhada sob a chuva. Há poças que refletem o céu, bancas com jarros, panos no varal e um homem idoso curvado sobre o cajado.](imagens/jogo/10-rua-na-chuva.jpg) | ![Jesus, de frente e em pé, reparte o pão numa praça. Um homem recebe um pedaço e uma mulher de turbante estende a mão. Outros vizinhos olham.](imagens/jogo/12-repartir-o-pao.jpg) |
| A mesma cidade na chuva, com poças no chão. | O gesto de repartir o pão, e as pessoas que respondem a ele. |
| ![Interior da sinagoga, com pouca luz. Jesus, de perfil e em pé, olha para homens e mulheres sentados em bancos de pedra. Atrás dele há uma coluna pintada de vermelho embaixo, uma lamparina e uma janela pequena.](imagens/jogo/05-sinagoga.jpg) | ![Dentro de uma casa cheia de gente, Jesus, de costas, olha para o teto aberto, por onde descem com cordas uma cama com um homem deitado.](imagens/jogo/14-missao-pelo-telhado.jpg) |
| Dentro da sinagoga, na missão "O sábado na sinagoga" (Marcos 1:21-28). | A missão "Pelo telhado" (Marcos 2:1-12), dentro da casa. |
| ![Fim de tarde num campo com flores. Jesus e os discípulos estão em pé em volta de cestos de pães e peixes. Mais longe, grupos de pessoas esperam sentados na grama.](imagens/jogo/13-missao-os-paes.jpg) | ![Jesus, de costas, no átrio do Templo. No pátio de pedra clara há mesas com moedas, cambistas sentados, compradores e uma fileira de colunas.](imagens/jogo/06-atrio-do-templo.jpg) |
| A missão "Grama verde" (Marcos 6:30-44). | O átrio do Templo, com as mesas dos cambistas. |

O mesmo cais, em três horas do dia:

| De manhã | Ao pôr do sol | À noite |
|:---:|:---:|:---:|
| ![Jesus, de costas, num píer de pedra pela manhã. A água é clara, com pedras no fundo, e há barcos à vela e montes ao longe.](imagens/jogo/07-cais-de-manha.jpg) | ![O mesmo píer ao pôr do sol: céu laranja e rosa, velas refletidas na água e Jesus, de costas, olhando o lago.](imagens/jogo/08-cais-ao-por-do-sol.jpg) | ![O mesmo píer à noite: céu com estrelas, velas claras pela luz da lua, pequenas lamparinas acesas e Jesus sozinho, de costas.](imagens/jogo/09-cais-a-noite.jpg) |

As quatorze fotografias estão na pasta [`imagens/jogo`](imagens/jogo).

## O herói e a câmera

![Desenho técnico visto de lado. Jesus em pé, ereto, dentro de um contorno de 1,78 m de altura e 0,30 m de raio. A câmera fica 2,45 m atrás dele, a 2,25 m do chão, inclinada 16 graus para baixo, com campo de visão de 52 graus.](imagens/pranchas/tec-heroi-camera.png)

*O corpo dele e a câmera, com as medidas do jogo de hoje. A silhueta serve só para dar a escala.*

O andar dele vem antes de tudo. Se não convencer, nada mais começa. Outra prancha mostra [como ele sai do lugar, anda, corre e para](imagens/pranchas/tec-andar-correr.png), em metros e segundos. A [parte 01](planta/01-heroi.md) traz o resto.

## Os 19 sistemas

![Mapa com dezenove sistemas, de A a S, em grupos: o corpo dele, as coisas, o lago, animais e gente, o olhar, a vila e o céu, a história. À esquerda, o que vem do jogo. À direita, o que o motor do Unreal faz.](imagens/pranchas/tec-sistemas.png)

*Os 19 sistemas. Cada letra tem um texto próprio na [seção 2.3 da planta geral](planta/00-planta.md#23-sistema-por-sistema).*

## As 18 missões

![Tabela com as dezoito missões do jogo, de Pescadores de gente a Casa de oração. Cada linha traz a passagem bíblica, a hora do dia, o lugar e o número de passos.](imagens/pranchas/tec-missoes.png)

*As dezoito missões. Os títulos são narrativa do jogo; as passagens são de Marcos, e a última é de Mateus. O passo a passo está na [parte 04](planta/04-missoes.md#6-as-16-missões-em-dados-passo-a-passo).*

## As onze etapas

![Onze etapas em ordem, ligadas por uma linha. Cada uma diz o que se joga no fim e o que precisa ser verdade para passar. A etapa 1, uma rua de Cafarnaum, está destacada porque decide se o projeto segue.](imagens/pranchas/tec-etapas.png)

*As onze etapas da construção. É um plano: nenhuma foi cumprida ainda.*

Tudo começa numa rua só, com o herói, a câmera e dez pessoas. Veja [o mapa dessa rua](imagens/pranchas/mapa-rua-etapa-1.png) e [a etapa 1 por inteiro](planta/00-planta.md#etapa-1-uma-rua-de-cafarnaum-o-herói-a-câmera-e-dez-pessoas).

## O que ainda está em aberto

Sete pontos esperam uma decisão da direção do projeto:

1. O que existe depois do fim da região exportada.
2. O botão "Voltar a lugar seguro" e as outras voltas imediatas.
3. Jogar uma missão pela lista, que leva Jesus direto ao lugar dela.
4. Ondas mais rápidas que as de hoje.
5. As sombras no corpo dos atormentados, diante da regra de não haver efeito mágico.
6. O cabelo novo, que ainda não foi avaliado dentro do jogo.
7. Caixote e cesto que quebram. Hoje só o barro quebra.

Os detalhes estão na [seção 10.1](planta/00-planta.md#101-o-que-só-a-direção-do-projeto-decide). O que não pôde ser conferido está na [seção 10.2](planta/00-planta.md#102-o-que-não-pôde-ser-conferido), e os riscos, na [seção 9](planta/00-planta.md#9-riscos).

## As sete partes

| Parte | O que há nela |
|---|---|
| [00 · Planta geral](planta/00-planta.md) | a decisão, os 19 sistemas, as classes, as tabelas e a ordem de construção |
| [01 · O herói, os controles e a câmera](planta/01-heroi.md) | como ele anda, corre, pula, nada e monta; os botões; a câmera |
| [02 · O mundo](planta/02-mundo.md) | relevo, vilas, casas, lago, barcos, Templo, objetos, tempo e horas |
| [03 · Gente e animais](planta/03-gente.md) | moradores, gestos, curas, discípulos, jumento e galinhas |
| [04 · As missões e a história](planta/04-missoes.md) | as 18 missões, a máquina que as move e o jogo salvo |
| [05 · Telas, textos e som](planta/05-interface-som.md) | mapa, menu, legendas, avisos, passos, vento e bichos |
| [06 · Imagem, materiais e orçamentos](planta/06-imagem.md) | luz de cada hora, céu, água, pele, linho e níveis de qualidade |

E mais três coisas:

- [**O que levar do jogo**](o-que-levar.md): o guia curto, com o que serve e o que é melhor não copiar.
- [**Glossário**](glossario.md): as palavras do Unreal e do jogo, em português simples.
- [**Ferramentas**](../../tools/unreal/LEIA-ME.md): o gerador das tabelas, os exemplos e os programas que desenham as pranchas.

## Como foi conferido

- Dois conferentes compararam a planta com o código do jogo e corrigiram **67 pontos**.
- Os números vêm do código, no commit público [`b6f3773`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/tree/b6f3773). Onde um documento e o código discordam, vale o código.
- Cerca de **1.500 citações** são links para o arquivo e a linha. Um programa conferiu que cada linha existe nesse commit; o que ela diz, só gente confere.
- Os mapas e as pranchas são desenhados por [programas](../../tools/unreal/pranchas), a partir dos dados do jogo.
- O gerador das tabelas foi rodado de novo, e as 23 saíram idênticas às que já existiam.

Achou um erro? [Abra uma issue](https://github.com/alexpiraginet-bot/-grand-testament-adventure/issues) com a parte e a seção. Isso ajuda muito.

## Como contribuir

1. Leia o [guia de contribuição](../../CONTRIBUTING.md). Ele é curto e diz as regras do projeto.
2. Veja as [issues abertas](https://github.com/alexpiraginet-bot/-grand-testament-adventure/issues) ou [abra uma nova](https://github.com/alexpiraginet-bot/-grand-testament-adventure/issues/new/choose) antes de começar.
3. Quer participar com frequência? Leia a página dos [voluntários](../VOLUNTARIOS.md).

Não é preciso programar. Indicar uma fonte sobre os barcos do lago ou apontar uma frase confusa já ajuda.

## Licenças e créditos

- **Código** das ferramentas: MIT ([`LICENSE`](../../LICENSE)).
- **Textos e pranchas** desta planta: CC BY 4.0, com o crédito "Grand Testament Adventure" ([`LICENSE-DATA.md`](../../LICENSE-DATA.md)).
- **Texto bíblico:** Bíblia Livre, CC BY 4.0 Brasil.
- **Lugares:** OpenBible.info, CC BY 4.0. **Relevo:** AWS Terrain Tiles.
- **Movimento gravado:** 100STYLE, CC BY 4.0, e Carnegie Mellon University.
- **Fotografias do jogo:** os personagens que aparecem nelas têm licença à parte. Os modelos não estão neste repositório.

Os avisos completos estão em [`ATTRIBUTION.md`](../../ATTRIBUTION.md). Unreal Engine é uma marca da Epic Games.

---

## In English

**Grand Testament Adventure** is a third-person game set in first-century Galilee. This folder is a building plan for remaking it in Unreal Engine 5.9: what to build, with which part of the engine, in which order, and how to prove each step.

It is a plan. As of 28 December 2026, none of its eleven stages has been completed in Unreal, and its cost on an iPhone is unknown. A separate Unreal test project exists and has not been published yet. The game it describes exists in Swift and runs in the simulator; it has never run on a physical iPhone. The town is a composition over modern terrain, not a historical reconstruction.

The documents are in Brazilian Portuguese; the code comments are in English. Good places to start are the [general plan](planta/00-planta.md), the [data table generator with samples](../../tools/unreal/LEIA-ME.md) and the [contribution guide](../../CONTRIBUTING.md).
