[← Planta para Unreal](../README.md)

# 00 · Planta geral: Grand Testament Adventure no Unreal Engine 5.9

O jogo de hoje é um aplicativo em Swift para iPhone. Esta planta diz como refazê-lo no Unreal Engine 5.9: o que construir, com que peça do motor, em que ordem e com que prova. Esta página junta as seis partes e guarda a decisão de que todas dependem. Serve a quem quer entender o projeto e a quem vai escrever a primeira classe; não é preciso conhecer o código de hoje. As palavras que você não conhecer estão no [glossário](../glossario.md).

> **Isto é um plano.** Em 28/12/2026, nenhuma das onze etapas foi cumprida no Unreal, e ninguém sabe quanto o jogo custa lá num iPhone. O jogo em Swift existe e roda no simulador; ainda não rodou num iPhone físico. Dois conferentes compararam a planta com o código e corrigiram 67 pontos. À parte, há um projeto de teste no Unreal, ainda não publicado. Ele começou antes desta planta e muda depressa; a [seção 8](#8-o-que-o-unreal-já-tem) diz o que ele tinha quando ela foi escrita.

## A planta em poucas palavras

**A decisão.** O motor move tudo o que tem corpo. O jogo de hoje traz o que não tem corpo: textos, missões, lugares, horas e números.

| O Unreal move | O jogo de hoje traz |
|---|---|
| Jesus, as pessoas e os animais | os textos e os versículos |
| a roupa, o cabelo e os gestos | as missões, passo a passo |
| os objetos, inteiros ou quebrados | os lugares, as rotas e as portas |
| a água, os barcos e o jumento | a hora em que cada um sai de casa |
| | os números: velocidades, massas, tempos |

O motivo e o meio de cada coisa estão na [seção 2](#2-a-decisão-de-que-tudo-depende).

**A ordem.** São onze etapas. Cada uma termina com algo que se pode jogar, e a seguinte só começa quando a anterior foi aceita. A etapa 1 decide o projeto: se o andar dele não convencer, nada mais começa.

| Etapa | No fim se joga | A prova que mais pesa |
|---|---|---|
| [0](#etapa-0-o-chão-firme) | a vila de hoje, com paredes, muros e bancas que seguram | caixas, portas e bancas no lugar, com erro menor que 2 cm |
| [1](#etapa-1-uma-rua-de-cafarnaum-o-herói-a-câmera-e-dez-pessoas) | andar, correr, parar, virar e pular numa rua, entre dez pessoas | filme de 20 s ao lado do vídeo de referência, aprovado pela direção do projeto |
| [1b](#etapa-1b-a-mesma-rua-num-iphone) | a mesma rua num iPhone | quadro, memória e calor medidos em 10 min |
| [2](#etapa-2-coisas-que-se-pegam-rolam-e-quebram) | a feira: pegar um pão, chutar um cesto, arremessar uma pedra, quebrar um jarro | 3.600 arremessos sem nenhum atravessar o chão |
| [3](#etapa-3-os-seis-gestos-e-a-rua-que-responde) | ensinar, abençoar, repartir o pão, chamar alguém | ele fica ereto nos seis gestos, visto de lado |
| [4](#etapa-4-o-dia-o-tempo-e-a-vila-cheia) | um dia inteiro em Cafarnaum, com chuva | ninguém aparece nem some à vista |
| [5](#etapa-5-o-lago) | nadar, subir num barco, remar, içar vela, atracar | a imagem, o barco e quem nada seguem a mesma onda |
| [6](#etapa-6-interface-save-e-a-primeira-missão) | a primeira missão em dados, do começo ao fim | sair e voltar em cada um dos 10 passos dá a mesma cena |
| [7](#etapa-7-as-outras-missões-as-curas-a-primeira-jornada) | o Evangelho de Marcos do jogo de hoje, por inteiro | 17 missões jogadas à mão, de ponta a ponta |
| [8](#etapa-8-a-região-o-jumento-as-outras-cidades) | ir de Cafarnaum a Magdala a pé, a jumento ou de barco | a terra carrega enquanto se anda, sem engasgo |
| [9](#etapa-9-abertura-templo-menu-inteiro-acabamento) | o jogo de hoje, inteiro | a régua de aceitação toda marcada |

Os números de cada prova estão na [seção 7](#7-a-ordem-de-construção).

**O que está em aberto.** Sete pontos esperam a direção do projeto. Os detalhes estão na [seção 10.1](#101-o-que-só-a-direção-do-projeto-decide).

1. O que vem depois do fim da região exportada.
2. O botão "Voltar a lugar seguro" e as outras voltas imediatas.
3. Jogar uma missão pela lista, que leva Jesus direto ao lugar dela.
4. Ondas mais rápidas que as de hoje.
5. As sombras no corpo dos atormentados.
6. O cabelo novo.
7. Caixote e cesto que quebram.

**Por onde ler.** Para entender o projeto, leia nesta ordem: as [regras fixas](#0-regras-fixas-do-projeto), [o jogo em uma página](#1-o-jogo-em-uma-página), [a decisão](#2-a-decisão-de-que-tudo-depende) e [a ordem de construção](#7-a-ordem-de-construção). Para construir, leia tudo, com a parte do seu assunto aberta ao lado.

---

**Conteúdo, para todos**

- [Como ler](#como-ler)
- [0. Regras fixas do projeto](#0-regras-fixas-do-projeto)
- [1. O jogo em uma página](#1-o-jogo-em-uma-página)
- [2. A decisão de que tudo depende](#2-a-decisão-de-que-tudo-depende)
  - [2.1 O que vem do jogo de hoje, e como](#21-o-que-vem-do-jogo-de-hoje-e-como)
- [7. A ordem de construção](#7-a-ordem-de-construção)
  - [Etapa 0. O chão firme](#etapa-0-o-chão-firme)
  - [Etapa 1. Uma rua de Cafarnaum: o herói, a câmera e dez pessoas](#etapa-1-uma-rua-de-cafarnaum-o-herói-a-câmera-e-dez-pessoas)
  - [Etapa 1b. A mesma rua num iPhone](#etapa-1b-a-mesma-rua-num-iphone)
  - [Etapa 2. Coisas que se pegam, rolam e quebram](#etapa-2-coisas-que-se-pegam-rolam-e-quebram)
  - [Etapa 3. Os seis gestos e a rua que responde](#etapa-3-os-seis-gestos-e-a-rua-que-responde)
  - [Etapa 4. O dia, o tempo e a vila cheia](#etapa-4-o-dia-o-tempo-e-a-vila-cheia)
  - [Etapa 5. O lago](#etapa-5-o-lago)
  - [Etapa 6. Interface, save e a primeira missão](#etapa-6-interface-save-e-a-primeira-missão)
  - [Etapa 7. As outras missões, as curas, a primeira jornada](#etapa-7-as-outras-missões-as-curas-a-primeira-jornada)
  - [Etapa 8. A região, o jumento, as outras cidades](#etapa-8-a-região-o-jumento-as-outras-cidades)
  - [Etapa 9. Abertura, Templo, menu inteiro, acabamento](#etapa-9-abertura-templo-menu-inteiro-acabamento)
- [9. Riscos](#9-riscos)
  - [9.1 iPhone](#91-iphone)
  - [9.2 Licenças](#92-licenças)
  - [9.3 Modelos privados](#93-modelos-privados)
  - [9.4 Construção](#94-construção)
- [10. Decisões em aberto e lacunas](#10-decisões-em-aberto-e-lacunas)
  - [10.1 O que só a direção do projeto decide](#101-o-que-só-a-direção-do-projeto-decide)

<details>
<summary><b>Para quem constrói</b> (toque para abrir)</summary>

- [2.2 Estado dos meios no 5.9.0 instalado](#22-estado-dos-meios-no-590-instalado)
- [2.3 Sistema por sistema](#23-sistema-por-sistema)
- [2.4 `GTABridge`: o que ainda vale a pena](#24-gtabridge-o-que-ainda-vale-a-pena)
- [2.5 Eixos e unidades](#25-eixos-e-unidades)
- [3. As classes](#3-as-classes)
  - [3.1 Convenções](#31-convenções)
  - [3.2 Base do jogo](#32-base-do-jogo)
  - [3.3 Herói, controle, câmera](#33-herói-controle-câmera)
  - [3.4 Missões](#34-missões)
  - [3.5 Gente](#35-gente)
  - [3.6 Gestos](#36-gestos)
  - [3.7 Animais, barco, coisas](#37-animais-barco-coisas)
  - [3.8 Dia, tempo, som](#38-dia-tempo-som)
  - [3.9 Telas](#39-telas)
- [4. Máquinas de estados e fluxos](#4-máquinas-de-estados-e-fluxos)
  - [4.1 Herói](#41-herói)
  - [4.2 Missão](#42-missão)
  - [4.3 Gesto](#43-gesto)
  - [4.4 O dia de um morador](#44-o-dia-de-um-morador)
  - [4.5 Salvar](#45-salvar)
- [5. As tabelas de dados](#5-as-tabelas-de-dados)
  - [5.1 Dados das missões e do mapa (14)](#51-dados-das-missões-e-do-mapa-14)
  - [5.2 O jogo rodando (9)](#52-o-jogo-rodando-9)
  - [5.3 Tabelas a criar (sugestão)](#53-tabelas-a-criar-sugestão)
  - [5.4 O save (`UGrandSave`)](#54-o-save-ugrandsave)
- [6. Entrada (Enhanced Input)](#6-entrada-enhanced-input)
- [8. O que o Unreal já tem](#8-o-que-o-unreal-já-tem)
  - [8.1 Estado do projeto Unreal, ainda não publicado](#81-estado-do-projeto-unreal-ainda-não-publicado)
  - [8.2 O que vem a seguir, para quem escreve o C++](#82-o-que-vem-a-seguir-para-quem-escreve-o-c)
  - [8.3 A corrigir no que existe](#83-a-corrigir-no-que-existe)
  - [8.4 Ruim no jogo de hoje: não copiar](#84-ruim-no-jogo-de-hoje-não-copiar)
- [10.2 O que não pôde ser conferido](#102-o-que-não-pôde-ser-conferido)
- [10.3 O que o código não diz ou está inacabado](#103-o-que-o-código-não-diz-ou-está-inacabado)
- [10.4 Arquivos do motor que nenhuma parte citava](#104-arquivos-do-motor-que-nenhuma-parte-citava)

</details>

---

## Como ler

| Parte | Assunto |
|---|---|
| [`01-heroi.md`](01-heroi.md) | corpo, movimento, botões, câmera, abertura |
| [`02-mundo.md`](02-mundo.md) | chão, casas, colisão, objetos, água, barcos, tempo, dia |
| [`03-gente.md`](03-gente.md) | moradores, multidão, gestos, curas, discípulos, animais |
| [`04-missoes.md`](04-missoes.md) | as 18 missões, a máquina que as executa, o save |
| [`05-interface-som.md`](05-interface-som.md) | telas, textos, legendas, som |
| [`06-imagem.md`](06-imagem.md) | luz, materiais, orçamento, roupa |

**De onde vêm os números.** Do código do jogo em Swift, no commit público `b6f3773`, do ramo `claude/ios-nativo-swift-250a68`. Quando um documento e o código discordam, vale o código. Nas sete partes, as citações de arquivo e linha são links para esse commit. O guia [`o-que-levar.md`](../o-que-levar.md) diz, em poucas páginas, o que levar do jogo do iPhone e o que não copiar.

**O que ainda não pode ser aberto.** Existe um projeto Unreal de teste, ainda não publicado. São dele os arquivos que começam por `unreal/`, os scripts `importar.py`, `importar-movimento.py`, `mapa.py`, `filme.py` e `jogar.py`, o arquivo `Placings.cpp`, a ponte `GTAExport`, a biblioteca `GTABridge` e a régua de aceitação `CRITERIOS.md`, com listas de personagem, movimento, efeitos, mundo e missão. A citação diz de onde a informação veio. As pastas `gestos/`, `mundo/`, `ponte-json/` e `tabelas/` são de trabalho e também não estão aqui: trazem modelos privados ou arquivos muito grandes.

**As marcas deste texto**

- **sugestão**: ideia para o Unreal que ninguém experimentou.
- **conta feita aqui**: número calculado a partir das constantes do código, não medido no jogo.
- **não encontrado**: procurado e não achado.
- **não conferido**: não pôde ser verificado; a razão está ao lado.
- **`P01 §5.3`**: parte 01, item 5.3. Quase todas essas chamadas são links. Caminhos como [`Game/Weight.swift:9`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/Weight.swift#L9) são de `ios/GTACore/Sources/GTACore`.
- **meio**: a peça do motor que faz o trabalho, por exemplo um componente ou um plugin. **reserva**: o que se usa se o meio falhar.

**O que foi conferido no motor.** O estado dos plugins (experimental, beta) foi lido nos arquivos `.uplugin` do Unreal 5.9.0 instalado no computador do projeto, e os nomes de funções e propriedades citados foram lidos nos cabeçalhos dele. Nada foi compilado, aberto ou medido no Unreal para escrever esta planta. Ela não traz nenhuma medida de quadro, de memória ou de aparelho feita lá.

---

## 0. Regras fixas do projeto

Valem em todas as etapas. Uma entrega que quebre uma delas é recusada, mesmo que o resto esteja pronto.

| Regra | O que muda na construção |
|---|---|
| Jesus sempre ereto, em postura de comando, com rosto original | A última etapa da pose dele limita a inclinação do quadril e do tronco ([seção 2.3](#23-sistema-por-sistema)). Nenhum sistema de física move o tronco dele. Todo clipe novo é olhado de lado. |
| Deus nunca é personagem | Nenhum ator, voz ou figura. |
| Só adultos | Nenhuma escala de figura abaixo da faixa atual, 1,54 a 1,83 m. |
| Citação literal, com a etiqueta "Bíblia Livre · referência" | O texto vem de `DT_Versiculos`; nunca é digitado num Blueprint. |
| Fala de autoria do jogo, com a etiqueta "Narrativa do jogo" | O campo `bBiblia` de `DT_Falas` decide a etiqueta. |
| A Bíblia orienta e nunca tranca o mundo | Nenhum passo de missão fecha rua, porta ou mapa. Ler nunca é condição para agir. |
| Nenhuma barreira invisível | Nada de `Blocking Volume` sem coisa visível no lugar. |
| Nenhum teleporte para salvar o jogador | Sem `KillZ`, sem "destravar" automático. Quem fica preso sai andando. |
| Nenhum humano feito de formas simples | Se a figura não carregou, o lugar fica vazio. Não usar o manequim do motor como morador ou herói em nenhuma entrega. |

---

## 1. O jogo em uma página

![Jesus, de costas, em pé no começo de uma rua de terra entre casas de pedra escura. À esquerda há uma banca de pães com fregueses; ao fundo, gente andando e o lago.](../imagens/jogo/01-rua-de-cafarnaum.jpg)

*A rua de Cafarnaum de dia, com a câmera atrás dele. Jogo do iPhone, desenhado na prévia do PC.*

**O que é.** Um mundo aberto em terceira pessoa na Galileia do século I. O jogador conduz Jesus por Cafarnaum e pela região: 434 casas na vila e 2.599 portas em doze cidades (`DT_Portas`), um lago com 19 barcos que se conduzem, estradas, feira, poço, sinagoga. São 18 missões: a primeira jornada (`mc-pescadores`), 16 em dados tiradas do Evangelho de Marcos, com 148 passos, e a visita ao Templo, num mapa próprio.

**Como corre um minuto de jogo.** Ele sai de casa de manhã e anda pela rua do lago a 1,45 m/s. A câmera fica cerca de 2,5 m atrás dele. Moradores vão ao trabalho, conversam, abrem bancas; quem está no caminho dá passagem. Um cesto na beira da rua rola quando a perna toca nele. O jogador para perto de alguém: um só botão mostra o que dá para fazer ("Conversar", "Abrir a porta", "Pegar o jarro"). Ele abre o leque de gestos e escolhe ensinar: a mão sobe em 0,85 s, as pessoas em volta param, vêm, sentam-se à frente, e a parábola aparece na legenda com a referência. Uma faixa no alto diz onde começa a próxima missão; ele pode ir, ou descer à praia e remar.

**O que precisa parecer certo primeiro, nesta ordem.**

1. **O corpo dele andando.** Peso no arranque e na parada, pé que não desliza, tronco ereto. Foi o ponto recusado pela direção do projeto em 23 e 24/12/2026 no jogo de hoje; a régua é um vídeo de referência de 22 segundos.
2. **A câmera.** Ele nunca some da imagem, nem sob toldo, nem encostado em parede.
3. **A rua que responde.** Gente que dá passagem, para, olha e segue a vida. Ninguém aparece nem some à vista.
4. **A roupa.** Túnica que cai como linho e nunca deixa a perna atravessar.
5. **As coisas.** Um cesto não é parede; um jarro cai, quebra, e os cacos ficam.

Missões, mapa e menu vêm depois: usam tudo isso e não consertam nada disso.

---

## 2. A decisão de que tudo depende

A direção do projeto decidiu em 28/12/2026: a versão Unreal usa a física, os gestos e os outros sistemas do próprio motor. Não basta compilar o jogo de hoje para ele.

Portanto, no Unreal, o corpo e o movimento, o tecido, o cabelo, os gestos, os objetos soltos e os que quebram, a água, os barcos e o jumento pertencem aos sistemas do motor. Do jogo em Swift vêm **dados e regras**.

As partes 01, 02, 04, 05 e 06 foram escritas com outra possibilidade em vista: uma biblioteca com as regras em Swift, a DLL `GTABridge`, movendo o corpo, a câmera, o pano ou a física. Onde elas recomendam isso, vale esta seção.

### 2.1 O que vem do jogo de hoje, e como

| Vem como | O que é | Onde está |
|---|---|---|
| **Dado** | missões, falas, versículos, lugares, rotas e horários das pessoas, bancas, portas, objetos com massa, obstáculos, toldos, copas | 23 tabelas, [seção 5](#5-as-tabelas-de-dados) |
| **Dado** | malhas, texturas, lugares das cópias, relevo | `unreal/Ponte` (`GTAExport`) e `unreal/ferramentas/importar.py`, do projeto Unreal, ainda não publicado |
| **Dado** | clipes: 51 de andar e parar, 6 gestos do herói | `movimento.json` e a pasta `gestos/`, ainda não publicados |
| **Regra** | quem pode vir a um gesto, quantos, onde param, o que lembram; quando um passo de missão acaba; hora em que cada um sai de casa; o que cabe na mão | partes 03 e 04 |
| **Referência** | velocidades, acelerações, raio da curva, braço da câmera, caimento da roupa, onda | partes 01, 02, 06. **Mede-se contra elas. Não se copia o código.** |

A regra prática para quem constrói: se a coisa tem corpo, quem a move é o motor; se a coisa é uma decisão, um texto ou um número, ela vem das tabelas.

> **Daqui até a [seção 6](#6-entrada-enhanced-input), o texto é para quem constrói.** Se você só quer entender o projeto, vá para a [ordem de construção](#7-a-ordem-de-construção) e para as [decisões em aberto](#101-o-que-só-a-direção-do-projeto-decide).

### 2.2 Estado dos meios no 5.9.0 instalado

Lido nos `.uplugin`. "Sem marca" quer dizer que o arquivo não o declara experimental nem beta.

| Meio | Estado | iPhone | Decisão |
|---|---|---|---|
| `UCharacterMovementComponent` | parte do motor | sem restrição encontrada | **usar** para herói, moradores, discípulos, animais |
| Mover, ChaosMover | experimental | não conferido | não usar agora |
| Pose Search (Motion Matching) | sem marca | nenhum módulo excluído; custo não conferido | **usar** depois dos clipes que faltam |
| Control Rig, IK Rig, Full Body IK | sem marca | custo não conferido | **usar** |
| Motion Warping | beta | não conferido | usar para mureta, borda, sela |
| Animation Warping | sem marca | não conferido | usar só o acerto de passo; **nada que incline o tronco** |
| Physics Control | sem marca | não conferido | usar nos braços, nunca no tronco de Jesus |
| Chaos Cloth (`ChaosCloth`) | sem marca, ligado de fábrica | custo não conferido | **usar no PC** |
| Chaos Cloth Asset | sem marca | módulos do jogo sem exclusão; ferramentas de edição só em PC, Mac e Linux | **usar** para montar túnica e manto |
| Groom (HairStrands) | sem marca | o módulo `HairStrandsDeformer` exclui iOS e Android | não usar para o cabelo dele |
| Corpos rígidos do Chaos | parte do motor | custo não conferido | **usar** |
| Geometry Collection | o motor traz o módulo de jogo; o plugin de edição é beta | custo não conferido | **usar** |
| Water, Water Advanced, Buoyancy | experimentais | não conferido | usar Water no PC, com reserva própria pronta |
| State Tree, Smart Objects | sem marca | sem restrição encontrada | **usar** |
| MassAI, MassGameplay, MassCrowd, ZoneGraph | experimentais | não conferido | não usar no começo |
| Gameplay Cameras | experimental | não conferido | não usar |
| Niagara, MetaSounds, PCG, Enhanced Input | sem marca, ligados de fábrica | não conferido | **usar** |
| Common UI | sem marca | não conferido | **usar** |
| Model View ViewModel | beta | não conferido | não precisa |

Do lado do iPhone, o próprio motor informa (`Config/IOS/DataDrivenPlatformInfo.ini`, `IOSRuntimeSettings.h:226-232`):

- Há três caminhos de desenho: móvel comum, SM5 e **SM6, marcado "Experimental", que pede A17 Pro ou mais novo**.
- **Nanite e iluminação Lumen só estão declarados para o SM6.** Num iPhone sem A17 Pro, ou no caminho móvel comum, é preciso ter malhas com LOD comum e luz sem Lumen.
- O iOS mínimo é o 17.

### 2.3 Sistema por sistema

Cada linha diz o meio, o motivo, o que precisa de nós, o número que prova e a reserva.

![Mapa com dezenove sistemas, de A a S, em grupos: o corpo dele, as coisas, o lago, animais e gente, o olhar, a vila e o céu, a história. À esquerda, o que vem do jogo. À direita, o que o motor do Unreal faz.](../imagens/pranchas/tec-sistemas.png)

*Os 19 sistemas. Se a coisa tem corpo, quem a move é o motor. Se é uma decisão, um texto ou um número, vem do jogo.*

#### A. Corpo do herói e chão

- **Meio:** `ACharacter` com `UHeroMovementComponent`, filho de `UCharacterMovementComponent`. O cálculo do movimento, do deslize e do degrau é o do motor. A classe filha só responde `GetMaxSpeed`, `GetMaxAcceleration`, `GetMaxBrakingDeceleration` e `IsInWater` (as quatro são virtuais no 5.9).
- **Por quê:** é o único dos dois que não é experimental, tem navegação, plataforma móvel (convés) e rede de provas do próprio motor. O Mover fica para uma troca futura; por isso nenhuma outra classe deve ler variáveis do CharacterMovement direto, e sim pelas funções do herói.
- **Precisa de nós:** `DT_Obstaculos` como colisão (sem ela não há parede para segurar ninguém) e os números abaixo.

| Propriedade do motor | Valor | De onde |
|---|---|---|
| Raio e meia altura da cápsula | 30 e 89 cm | raio 0,30 m, altura 1,78 m, [`VillagePhysics.swift:5-6`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/VillagePhysics.swift#L5-L6) |
| `MaxStepHeight` | 26 cm | `bodyStep` 0,26 m |
| `MaxWalkSpeed` | 145 até 80% do analógico; 190 no fim; 460 correndo | `calm`, `walk`, `run`, [`Game/Weight.swift:7`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/Weight.swift#L7) |
| Analógico abaixo de 80% | `145·sen(90°·empurrão/0,8)` | [`Weight.swift:16-18`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/Weight.swift#L16-L18) |
| Aceleração | `440·(1 − 0,72·v/190)` andando, `620·(1 − 0,72·v/460)` correndo, nunca abaixo de 110 cm/s² | [`Weight.swift:24-28`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/Weight.swift#L24-L28) |
| Freio | 367 até 190 cm/s, sobe a 540 a partir de 360 cm/s | 68% a 100% de `brake` 5,4 |
| `bUseSeparateBrakingFriction` / `BrakingFriction` | verdadeiro / 0 | para o freio ser só a desaceleração acima (sugestão) |
| `GroundFriction` | 3,0 andando, 1,2 correndo, como ponto de partida | força lateral 5,6 m/s² dividida pela velocidade (conta feita aqui; a fórmula do motor é outra, ajustar pela prova) |
| `RotationRate` (Yaw) | 252°/s parado a 183°/s correndo | `turn` 4,4 e `runningTurn` 3,2 rad/s |
| `JumpZVelocity` | 313 parado a 338 correndo | [`Traversal.swift:43`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Traversal.swift#L43) |
| `GravityScale` | 1,0 | 9,81 m/s² |
| No ar | acelera 630 cm/s² com o analógico, 190 sem | [`Traversal.swift:470`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Traversal.swift#L470) |
| `MaxSwimSpeed` | 162; 248 com correr | `swimSpeed`, `swimFast` |

- **Número que prova:** a tabela seguinte. Os tempos e as distâncias são conta feita aqui, em chão plano e já virado para o lado certo.

| Prova | Tempo | Distância |
|---|---|---|
| Parado até 1,45 m/s | 0,48 s | 0,39 m |
| Parado até 1,9 m/s | 0,76 s | 0,87 m |
| Parado até 4,6 m/s | 1,31 s | 3,64 m |
| 1,45 m/s até parar | 0,39 s | 0,29 m |
| 1,9 m/s até parar | 0,52 s | 0,49 m |
| 4,6 m/s até parar | 1,08 s | 2,27 m |

  Aceitar com desvio de 10% (sugestão). Pulo: 0,50 m parado e 0,58 m correndo, ± 2 cm.
- **Água funda:** `IsInWater` responde pela profundidade: nada a partir de 96 cm, volta a andar abaixo de 83 cm. O modo Swimming do CharacterMovement depende de um volume de água; se os corpos de água do plugin Water ligam esse modo sozinhos não foi conferido.
- **Mureta, borda e escada:** o trajeto é um `AnimMontage` com movimento de raiz e Motion Warping até o ponto de pouso; a cápsula vai com ele. Mureta de 0,51 a 0,825 m, correndo de 3,4 a 5,25 m/s; borda em 1,02 s; escada de 8,0 a 9,9 s ([P01 §7.3](01-heroi.md#73-saltar-uma-mureta-stonevaultswift74118), 7.4, 7.7). Muro mais alto recebe um pulo comum.
- **Reserva:** nenhuma necessária.

#### B. Animação do corpo

- **Meio:** `ABP_Heroi` com Motion Matching (Pose Search) para andar, correr, sair, parar, virar; montagens para o resto.
- **Por quê:** o jogo de hoje já escolhe entre gravações de gente andando, então o material combina com o meio. Em 5.9 o plugin não tem marca de experimental.
- **Precisa de nós:** **clipes que ainda não existem fora do Swift.** Hoje saem só `heroi_parado` (13,17 s), `heroi_andar` (16,35 s a 1,45 m/s) e `heroi_correr` (15,33 s a 4,6 m/s). Uma base de Motion Matching com três voltas não tem o que escolher. Faltam: sair andando, chegar, partir correndo, frear, curva, andar a 0,9 e a 1,9 m/s, trote, e giro no lugar de 45, 90, 135 e 180° para os dois lados. Todos existem dentro do motor ([`Hero/RecordedGait.swift:474-479`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Hero/RecordedGait.swift#L474-L479)) e precisam ser gravados pela ponte como os três de hoje.
- **Atenção:** os arquivos originais das gravações mostram pessoas que saem e viram curvadas. A correção que mantém Jesus ereto é feita no Swift, por cima. Só servem clipes gravados **depois** dela, isto é, saídos da ponte.
- **Número que prova:** o pé apoiado desliza menos de 1,5 cm andando e 2,5 cm correndo (a ponte mediu 1,09 e 1,58 nos clipes de hoje, `ponte-json/movimento.json`); 117,4 passos por minuto a 1,45 m/s e 180 a 4,6; 90° no lugar em cerca de 1,35 s, no máximo 120°/s; filme de 20 s ao lado do vídeo de referência, com aprovação da direção do projeto.
- **Reserva, e ponto de partida da etapa 1:** o Blend Space `heroi_passos`, que `jogar.py` já cria, com sincronismo de passada. Se o Motion Matching pesar demais no iPhone, fica a máquina de estados com clipes separados de sair, andar, parar e virar.

#### C. Pés, mãos e postura

- **Meio:** um Control Rig, `CR_Heroi`, no fim do `ABP_Heroi`, com três trabalhos em ordem: pés no chão, mãos no alvo (Full Body IK), e por último **o limite da postura**.
- **Limites da postura de Jesus** ([`Hero/RecordedGait.swift:320-333`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Hero/RecordedGait.swift#L320-L333)), em graus para a frente: quadril 0,8 andando e 2,5 correndo; tronco 1,9 andando e 3,6 correndo; para trás 0,4. Para os lados: quadril 1,4 e tronco 0,8 nas curvas. O limite deve ser macio, não um corte.
- **Desligar no herói:** inclinação por aceleração, inclinação por curva, camadas aditivas de tronco, e o acerto do quadril para baixo do nó Foot Placement. O clipe `heroi_correr` já traz uma queda do quadril de até 5 cm num quadro ao pousar; uma segunda queda por cima piora.
- **Número que prova:** filme de lado de cada clipe; ninguém deve conseguir ver o tronco curvado, também sentado, carregando, abençoando e montado. Cotovelo de 10 a 25° ao andar.
- **Reserva no iPhone:** Two Bone IK para pés e mãos, em C++, sem Control Rig; o limite da postura fica como `ModifyBone` em C++.

#### D. Contato do corpo com gente e coisas

- **Meio:** Physics Control nos braços e ombros dos moradores quando ele esbarra; `PushForceFactor` do CharacterMovement para o empurrão nas coisas.
- **Limites:** Jesus não tem boneco de trapo em nenhum caso. O tronco dele é sempre animado. Também não há queda de morador por esbarrão: a pessoa cede um passo curto e responde ([P03 §8.3](03-gente.md#83-esbarrão)).
- **Número que prova:** só conta esbarrão acima de 0,32 m/s, com aproximação acima de 0,18 m/s; a mesma pessoa não responde de novo por 6 s; quem é encostado por 1,6 s abre espaço sozinho.
- **Reserva:** clipe aditivo curto de ombro.

#### E. Roupa

- **Meio no PC:** Chaos Cloth, com Chaos Cloth Asset, em duas camadas: túnica por dentro, manto por fora. O vento vem do mesmo vento do mundo.
- **Precisa de nós:** (1) **uma malha separável.** O GLB do herói tem uma só peça de 64.369 triângulos e um material; a túnica não vem separada. Dos 627 ossos, 543 são da roupa (`cloth_tunic` 360, `cloth_mantle_back` 63, `cloth_mantle_front` 20, `cloth_sleeve` 100). O peso desses ossos diz quais triângulos são pano: serve para separar (sugestão). (2) As cápsulas do corpo sob o pano ([P06 §12.4](06-imagem.md#124-o-corpo-sob-o-pano-linhas-245-257)). (3) Os valores iniciais ([P06 §12.6](06-imagem.md#126-passagem-para-o-chaos-cloth-sugestão-inteira)): 0,35 kg/m², 8 subdivisões, distância de colisão 1,2 cm, limite de 1,03.
- **Erros que o jogo de hoje já pagou:** o pano não deve sentir todo o movimento dele (escala bem menor que 1, a menor na vertical); o pano só se refaz num salto de lugar acima de 0,9 m, como no jogo de hoje ([`Hero/ClothSheet.swift:433`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Hero/ClothSheet.swift#L433)), senão é refeito no meio do pulo; colisão só de pontos deixa a perna sair entre dois deles, primeiro na bainha, então usar colisão de faces ou malha mais fina ali; última fileira mais pesada e mais dura, para a bainha.
- **Número que prova:** área de perna **fora** da saia vista pela câmera: zero, em 20 inícios diferentes de cada movimento (andar, correr, parar, virar, mureta, sentar, montar, nadar). Um filme bom só é sorte. A medida de pontos dentro da perna não serve, porque dá nota boa a uma perna inteira do lado de fora.
- **Reserva, e ponto de partida da etapa 1:** os clipes da ponte já trazem o pano calculado, gravado nos 543 ossos: parado, andar e correr ficam vestidos sem simulação. Os seis gestos **não** trazem o pano; neles a roupa precisa do Chaos Cloth.
- **iPhone:** custo não conferido. Reserva: os clipes gravados mais um nó Rigid Body com poucas correntes de ossos na barra da túnica.
- **Rejeitado pela direção do projeto em 27/12/2026:** a túnica movida só por juntas como solução final. Vale só como reserva declarada.

#### F. Cabelo

- **Meio:** cartões de cabelo com recorte por transparência, sobre uma touca escura, com as 10 juntas `hair_lock` movidas por um nó Rigid Body. A malha nova existe em arquivos privados e ainda não foi avaliada dentro do jogo.
- **Por quê não Groom:** o módulo de deformação dele exclui iOS, e a silhueta tem de ser a mesma nos dois aparelhos.
- **Número que prova:** a régua de aceitação (`unreal/CRITERIOS.md`, ainda não publicada), no item "Cabelo e barba parecem intencionais": olhar de frente, de lado, de costas e em três quartos, em movimento. O importador de hoje faria as folhas opacas; o material precisa ser mascarado.

#### G. Gestos

- **Meio:** um `AnimMontage` por gesto, com três partes (entra, fica, sai), mão levada ao alvo pelo Full Body IK, e as pessoas pelos sistemas de H a K. Smart Objects guardam os lugares da roda de ouvintes.
- **Precisa de nós:** os seis clipes de `gestos/` (627 ossos, 30 quadros/s), os tempos e as regras da rua ([P03 §10](03-gente.md#10-os-seis-gestos) a 12).

| Gesto | Entra | Fica | Sai | Alcance | Resposta da rua |
|---|---|---|---|---|---|
| Orar | 1,3 s | até outra ação | 0,9 s | 7 m | quem está perto para e se aquieta; versículo aos 3,6 s |
| Abençoar | 0,75 s | 2,9 s | 0,9 s | 4,4 m | a pessoa inclina a cabeça e responde a 1,9 s |
| Sentar | 1,5 s | até levantar | 1,2 s | — | nenhuma própria; sentado ele pode orar, abençoar, ensinar e chamar |
| Ensinar | 0,85 s | até o último versículo | 0,9 s | `min(26; 9 + 0,8·s)` m | até 6, 9, 12 ou 16 ouvintes |
| Repartir o pão | 0,85 s | até todos receberem | 0,9 s | 9 m | até 4 pessoas; um pão gasto na primeira entrega |
| Chamar | 0,7 s | 1,9 s | 0,8 s | 6,5 m | até 3 acompanham, por até 95 s e 75 m |

  Fonte: [`Game/FreeGestures.swift:34-41`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/FreeGestures.swift#L34-L41). Os tempos de `DT_Gestos` são de **uma** gravação: quanto ele ficou sentado ou orando ali foi escolha do gravador, não regra.
- **Número que prova:** os tempos acima com ± 1 quadro; o analógico interrompe qualquer gesto, sempre passando pela saída.
- **Reserva:** nenhuma necessária. O que não copiar dos clipes está na [seção 8.4](#84-ruim-no-jogo-de-hoje-não-copiar).

#### H. Objetos soltos

- **Meio:** corpos rígidos do Chaos (`UStaticMeshComponent` com simulação), um Physical Material por espécie, casco convexo simples. Carregar é prender ao soquete da mão com IK nas duas mãos; arremessar é soltar com velocidade.
- **Precisa de nós:** `DT_Objetos` (6.584 linhas: massa, atrito, quique, densidade, se cabe na mão) e `DT_PecasSoltas` (8.012 peças com malha, lugar e distância).

| Regra | Valor | Fonte |
|---|---|---|
| Peso máximo na mão | 5,0 kg | [`Objects/ObjectKind.swift:24-45`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/ObjectKind.swift#L24-L45) |
| Simula perto, dorme longe | menos de 12 m; mais de 20 m | [P02 §15.2](02-mundo.md#152-o-mundo-da-física) |
| Corpos acordados | 32 no telefone, 96 no PC | [P02 §15.2](02-mundo.md#152-o-mundo-da-física) |
| Altura máxima em que ele pisa numa coisa solta | 12 cm (nas firmes, 26) | [`VillagePhysics.swift:9`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/VillagePhysics.swift#L9) |
| Cesto e bandeja | não param quem anda | [`WorldLayout.swift:41-44`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/WorldLayout.swift#L41-L44) |
| Arremesso, após segurar 0,38 s | `640 − 43·massa` cm/s à frente, `285 − 16·massa` para cima | [P02 §15.3](02-mundo.md#153-empurrar-pegar-e-lançar) |

- **Número que prova:** um jarro chutado no terreno da vila corre 2,9 m; 3.600 arremessos sem nenhum atravessar o chão; ninguém fica preso num cesto.
- **Cuidado:** um cilindro perfeito nunca para de rolar; usar anel de 12 lados. Triângulos de chão de 12 m deixavam objetos passar no motor de física de hoje; se o Chaos tem a mesma falha não foi medido, então jogar muitas coisas no chão da região logo no começo.
- **Reserva no iPhone:** o limite de 32 corpos e o congelamento a 20 m.

#### I. Objetos que quebram

- **Meio:** Geometry Collection. A régua de aceitação (`unreal/CRITERIOS.md`) pede interior: jarro, caixote e cesto em pedaços grandes que contêm os menores.
- **Regra de hoje:** só o barro quebra. Jarro e cântaro a 3,5 m/s, ânfora a 1,9. Cacos ficam 75 s. O objeto volta inteiro depois de 110 s e só quando ele está a mais de 30 m ([`Objects/ObjectBreaks.swift:7-23`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Objects/ObjectBreaks.swift#L7-L23)). Caixote e cesto que quebram são novidade pedida pelos critérios; não há número deles no jogo: não encontrado.
- **Precisa de nós:** malha fechada com espessura. As malhas exportadas são cascas; o corte com interior é feito no editor.
- **Número que prova:** solto de 0,60 m não quebra e de 0,65 m quebra (3,5 m/s equivale a 0,62 m de queda, conta feita aqui).
- **Reserva:** trocar a malha inteira por 6 a 10 pedaços já cortados, como corpos rígidos comuns.

#### J. Água do lago

- **Meio no PC:** plugin Water, com um corpo de água na altura Z = 0 e ondas próprias dadas por um filho de `UGerstnerWaterWaveGeneratorBase` (existe no 5.9 e aceita uma lista de ondas em C++ ou Blueprint).
- **Precisa de nós:** o relevo do fundo (`mundo/solo.bin`) para a profundidade, e as ondas abaixo, tiradas da fórmula de hoje ([P02 §17.1](02-mundo.md#171-a-superfície)).

| Onda | Comprimento | Amplitude com brisa | Direção (Yaw) | Velocidade no jogo de hoje | Velocidade que o motor dará |
|---|---|---|---|---|---|
| 1 | 10,84 m | 2,8 cm | 21° | 1,9 m/s | 4,1 m/s |
| 2 | 12,51 m | 1,7 cm | 125° | 1,5 m/s | 4,4 m/s |
| 3, só em tempestade de missão | 6,41 m | 1,9 cm | 27° | 2,1 m/s | 3,2 m/s |

  Os comprimentos, direções e velocidades são conta feita aqui. O motor calcula a velocidade pela gravidade (`GerstnerWaterWaves.cpp:17-20`); a onda de hoje é mais lenta que a natural. **Isso é uma diferença visível e deve ser mostrada em filme à direção do projeto, não escondida.**
- As duas primeiras amplitudes se multiplicam pela agitação `clamp(vento/3,5; 0,35; 4,2)` e, no raso, pelo fator de profundidade.
- **Número que prova:** superfície em Z 0 ± 4,5 cm com brisa de 3,5 m/s, ± 10,9 cm a 8,5 m/s, ± 18 cm a 14 m/s; um barco parado nunca mostra água por dentro do casco.
- **Regra que não muda, qualquer que seja o meio:** imagem, barco e nadador leem **a mesma** onda.
- **Reserva, provável no iPhone:** malha própria com deslocamento no material e a mesma soma de ondas num arquivo `.ush` e numa função C++. O plano parado de hoje (`M_Lago`, 9 ondas só na normal) não serve para boiar nada.

#### K. Barcos

- **Meio:** `ABoat` com corpo rígido do Chaos e o componente de flutuação do plugin Water, com quatro flutuadores a ± 261 cm no comprimento e ± 97 cm na largura (`Boats/Hull.swift`). Remo e vela são forças; o leme é torque. O plugin Chaos Vehicles é experimental e não é para isso.
- **Precisa de nós:** casco `casas/casco_working` e `casco_skiff`, 1.689 kg, 8,3 × 2,3 m, calado 36,5 cm, os 19 lugares.
- **Número que prova:** calado de 36,5 cm ± 2; cruzeiro 2,9 m/s, forte 3,7, ré 2,2; giro `(1,17 − 0,138·v)·leme` rad/s; o peso dele andando inclina o casco; entra e sai pelo costado baixo sem teleporte.
- **Reserva:** a mesma força de flutuação escrita em C++ sobre a função de onda da reserva J, com quatro pontos.

#### L. Jumento e galinha

- **Meio:** `ADonkey`, um `ACharacter` com CharacterMovement próprio; montado, o controle do jogador passa para o jumento, e o herói fica preso à sela por soquete, com IK de mãos e pernas.
- **Por quê:** o jumento anda em rua estreita, para em degrau e usa a navegação da rua. Um veículo de física não faz isso.
- **Precisa de nós:** clipes que não existem: trote, montar, descer, freada, carinho, e o herói na sela. Hoje só há `donkey_parado` e `donkey_andar`, a 0,38 m/s.
- **Número que prova:** passo 1,8 m/s, trote 4,0, ré 0,85; acelera 3,2 e freia 4,8 m/s²; gira 2,7 rad/s devagar e 1,3 rápido; montar e descer em 2,16 s; só desce com saída livre, e se não houver, diz por quê.
- **Reserva:** até haver trote, o jumento só anda ao passo e não se monta. Nenhum clipe falso.

#### M. Gente da rua

- **Meio:** `AResident` como `ACharacter`, conduzido por `AResidentController` com State Tree; bancas, bancos, poço e soleiras como Smart Objects; desvio pelo Detour Crowd do motor (`UCrowdFollowingComponent`).
- **Por quê não Mass:** MassAI, MassCrowd e ZoneGraph são experimentais, e a graça da rua está em cada pessoa responder ao herói de perto. Com até 240 pessoas ativas, atores bastam para começar (sugestão; custo não medido).
- **Precisa de nós:** `DT_Moradores` (17.261 pessoas com rota, ofício, passo e horário), `DT_Bancas`, `DT_Portas`, e navegação feita a partir de `DT_Obstaculos`.
- **Só existem atores para quem está perto.** As outras pessoas são linhas de dados cuja posição se calcula pela hora.

| Nível | Alcance | Pessoas ativas | Detalhe |
|---|---|---|---|
| Essencial | 38 m | 40 | corpo completo até 10 m para as 12 mais próximas; médio até 23 m para as 40 mais próximas |
| Alto | 70 m | 100 | igual |
| Ultra | 90 m | 156 | igual |
| Máximo | 118 m | 240 | igual |

  Fonte: [`StreetCrowd.swift:8-9`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetCrowd.swift#L8-L9), [`:159`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/StreetCrowd.swift#L159). [`ios/ARQUITETURA.md`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/ARQUITETURA.md) fala em 60, 100 e 160; o código manda.
- **Número que prova:** 10 pessoas na etapa 1 e 100 na etapa 4 dentro do quadro; nenhuma aparece ou some a menos de 9 m ou com linha livre até a câmera; atravessar a feira sem ficar preso; um corredor de 1,1 m com companheiro em até 3,7 s.
- **Reserva e crescimento:** se atores não derem conta, as pessoas além de 23 m viram uma multidão só de desenho, por cópias com animação em textura (AnimToTexture é experimental) ou pelo Mass quando ele deixar de ser experimental.

#### N. Câmera

- **Meio:** `UHeroCameraArm`, filho de `USpringArmComponent`, com varredura de esfera do motor num canal próprio. A posição de repouso é a mola do motor; a escolha do ângulo quando não há espaço é uma regra nossa por cima, na função virtual `UpdateDesiredArmLocation`.
- **Por quê:** a mola comum só encurta o braço. No jogo de hoje foi isso que fez o herói sumir sob toldos e em cantos. O plugin Gameplay Cameras é experimental.
- **Valores de partida:**

| Propriedade | Valor | No jogo |
|---|---|---|
| Pivô | 66 cm acima do centro da cápsula | 1,55 m acima dos pés |
| `TargetArmLength` | 255 deitado, 246 em pé | `Game/Framing.swift` |
| Ao correr | +50, entre 2,2 e 5 m/s | |
| Com discípulos / com ouvintes | +12 por pessoa / até +75 | |
| `ProbeSize` / folga | 16 / 5,5; braço nunca abaixo de 9,5 | |
| Campo de visão | 81,9° horizontal em 16:9, com `AspectRatio_MaintainYFOV` | 52° na vertical; 62° com a tela em pé |
| Inclinação | repouso −16°, limites +14,3° a −48,7° (Pitch do Unreal) | 0,28; −0,25 a 0,85 rad |
| Atraso da mola (`bEnableCameraLag`) | falso | encurta no mesmo quadro, volta com ω = 14 |
| Corpo desbota | entre 92 e 62 cm de distância | sombra continua |

- **Regra de desvio, em ordem:** primeiro mais baixo, depois um pouco de lado; muito de lado só se ele está fora da vista há 0,7 s; copas e panos também contam para a câmera (`Game/CameraDetour.swift`, [P01 §9.3](01-heroi.md#93-colisão)).
- **Número que prova:** ele nunca fica fora da imagem por mais de 0,7 s em volta das 23 bancas a até 40 m do começo, nos becos e sob os toldos; nenhum corte maior que 2,6 m num quadro.
- **Reserva:** nenhuma necessária.

#### O. Portas

- **Meio:** `ADoorLeaf`, folha cinemática girada por linha de tempo, com Nav Link para os moradores. Uma dobradiça de física pode vir depois; o vento não bate portas no jogo de hoje.
- **Precisa de nós:** `DT_Portas` (lugar e giro aberta e fechada de 2.599 folhas). A folha da casa mede 149,5 × 8,5 cm.
- **Número que prova:** 90° em 0,69 s; a folha para se há um corpo no caminho e nunca empurra ninguém para dentro da parede.

#### P. Sol, céu, vento, chuva

- **Meio:** `ADayCycle` move a luz direcional, com Sky Atmosphere e Volumetric Cloud; `AWeatherDirector` escreve um Material Parameter Collection, `MPC_Tempo`, com vento, nuvem, chuva e molhado; Niagara faz chuva, poeira, respingo e ciscos.
- **Número que prova:** às 16,12 h o sol está em **Pitch −35,25, Yaw 15,25** ([P06 §3.2](06-imagem.md#32-as-horas)); dia completo em 28,5 min (90 s por hora de dia, 45 por hora de noite); primeiros 300 s de jogo sempre com tempo firme; molha em 24 s no temporal e em cerca de 44 s em chuva comum; seca em cerca de 142 s com céu limpo e mais devagar com nuvem ([`Weather/Climate.swift:86`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Weather/Climate.swift#L86)).
- **Efeito nasce do contato:** poeira no pé que pisa, anel na água, respingo no remo; o efeito não segue o corpo depois de nascer (`unreal/CRITERIOS.md`, "Efeitos").
- **Reserva no iPhone:** céu pintado por tabela de cores ([P06 §3.2](06-imagem.md#32-as-horas)) e nuvens sem volume.

#### Q. Som

- **Meio:** MetaSounds para juntar tomadas e variar volume e altura; Sound Attenuation; Sound Concurrency. Passo, linho e barro são disparados por Anim Notify ou pelo evento de contato.
- **Precisa de nós:** os arquivos do jogo de hoje. Vento, chuva, trovão, poço e sinais são calculados em Swift; gravar em WAV pela ponte é mais seguro do que refazer a conta (sugestão).
- **Número que prova:** som no mesmo quadro do contato; até 8 vozes na vila; um som de fundo só começa se houver menos de 4 vozes de qualquer tipo ([`TownSound.swift:230`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Sound/TownSound.swift#L230)); durante uma fala o mundo cai a 34% ([P05 §20](05-interface-som.md#20-som-estrutura) a 22).

#### R. Plantas e chão

- **Meio:** as árvores e cópias da ponte como `UInstancedStaticMeshComponent` (já feito por `APlacings`); capim e cobertura por PCG, com vento no material.
- **Número que prova:** capim até 8,5, 13,5, 17 e 24 m nos quatro níveis; copas param a câmera e mais nada.

#### S. Missões, textos, save, interface

- **Meio:** classes próprias em C++ sem corpo ([seção 3](#3-as-classes)), tabelas do motor, `USaveGame`, UMG com Common UI. Aqui não há sistema pronto do motor que dê a regra; State Tree serviria para passos de missão, mas os 148 passos já são dados e a máquina tem só três estados.
- **Número que prova:** [P04 §11.5](04-missoes.md#115-provas-de-que-está-igual): continuar no meio de cada um dos 148 passos monta a mesma cena que chegar a ele jogando.

### 2.4 `GTABridge`: o que ainda vale a pena

`GTABridge` hoje exporta uma função, `gta_ready`. O plano antigo era fazer dela a DLL que move tudo. Com a decisão de 28/12 ela não deve mover corpo, câmera, pano, objeto, barco ou gente.

| Uso | Vale? | Por quê |
|---|---|---|
| Ponte de exportação (`GTAExport`) | **sim, é a peça mais útil** | já entrega malhas, lugares e clipes; faltam os clipes da seção B |
| Gravadores que rodam o jogo (`WorldForUnrealTests`, `GesturesForUnrealTests`) | **sim** | deram as 9 tabelas do jogo rodando; servem também para gravar trajetórias de referência |
| Oráculo de provas: rodar o Swift em separado e comparar números | **sim** | dá o valor esperado sem ligar o Swift ao jogo |
| DLL só com regras sem corpo: máquina das missões, memória das pessoas, plano das horas, validade do save | talvez, mais tarde | evita reescrever cerca de 43 passos `cena`; mas eles mexem em atores a cada quadro, e a fronteira ficaria larga |
| DLL no iPhone | não planejar | seria outra biblioteca, com outro modo de montar; não conferido |
| DLL movendo o corpo, a câmera ou o pano | **não** | contraria a decisão de 28/12/2026 |

Recomendação: não ampliar a DLL agora. Deixar `gta_ready` como está, gastar o esforço da ponte nos clipes que faltam, e reabrir a pergunta só se a reescrita das cenas das missões (etapa 7) se mostrar mais cara que a DLL. A montagem da ponte no Windows falhou no computador do projeto porque o `swift` não foi achado; ela roda em Linux.

### 2.5 Eixos e unidades

O script `importar.py`, do projeto Unreal, não tem função de conversão: entrega o GLB (metros, Y para cima) ao Interchange, que troca os eixos. A mesma troca está escrita em `mapa.py:21-23, 133-135`, `filme.py:28-29`, `jogar.py:25`, `Placings.cpp:17-21` e no cabeçalho de `tabelas.mjs`. O jogo usa x leste, z sul, y para cima, metros; rumo 0 é o norte (−z) e cresce no sentido do relógio.

| Do jogo | Para o Unreal |
|---|---|
| lugar (x, y, z) em m | X = x·100, Y = z·100, Z = y·100 em cm |
| giro (qx, qy, qz, qw) | (−qx, −qz, −qy, qw) |
| escala (sx, sy, sz) | (sx, sz, sy) |
| normal ou direção (x, y, z) | (x, z, y) |
| velocidade em m/s | × 100, cm/s |
| rumo de malha com frente para −Y (herói, discípulos, animais) | Yaw = rumo |
| rumo de morador (as 18 figuras, `frente` 180) | Yaw = rumo + 180 |
| rumo de um `Pawn`, seta ou câmera, que olham para +X | **Yaw = rumo − 90** |
| inclinação da câmera em graus, para baixo positiva | Pitch = −inclinação |
| `rot` de casa ou caixa, `yaw` de barco, em radianos | Yaw = −graus |
| campo de visão vertical f | horizontal = 2·atan(tan(f/2)·largura/altura) |

Nas tabelas, os lugares e o `Yaw` **já estão convertidos**; `Rumo` não está, e `Raio`, `Passo` e `Limite` continuam em metros, m/s e segundos. Exemplo: o começo do jogo (−9,1; 35,1) é X −910, Y 3510.

O ator do herói aponta para +X: Yaw do ator = rumo − 90, e a malha leva +90 por dentro. O rumo da cápsula e o do corpo desenhado são coisas separadas: o corpo segue a cápsula com atraso e, parado, só começa a virar depois de 24° ([P01 §5.4](01-heroi.md#54-o-corpo-desenhado)).

---

## 3. As classes

### 3.1 Convenções

- O módulo é `GrandTestament`, com a marca `GRANDTESTAMENT_API`, tabulação e `Category = "GTA"`, como em `Placings.h`. Classes em C++ têm nome em inglês, sem prefixo do jogo, como a `APlacings` que já existe. Os arquivos do editor ficam em português dentro de `/Game/GTA`, como as pastas atuais (`Mapas`, `Figuras`, `Cenario`, `Materiais`, `Mundo`, `Lugares`, `Jogar`, `Dados`).
- Cada classe de C++ tem um Blueprint filho onde se ligam malha, som e animação. A regra e o número ficam em C++ ou em tabela; o Blueprint não faz conta.
- Prefixos: `BP_` Blueprint, `ABP_` animação, `AM_` montagem, `BS_` mistura, `PSD_` base de poses, `CR_` Control Rig, `WBP_` tela, `DA_` dado, `DT_` tabela, `BPI_` interface, `E_` enumeração em Blueprint (em C++, `E...`), `ST_` State Tree, `SOD_` Smart Object, `IA_`/`IMC_` entrada, `MPC_` parâmetros de material, `NS_` Niagara, `MS_` MetaSound, `GC_` Geometry Collection, `PHYS_` corpo físico, `PM_` material físico.
- Os nomes abaixo são proposta. O projeto Unreal, ainda não publicado, já começou a ter módulos em C++: se ele já tiver uma classe para a mesma coisa, **vale o nome que está lá** e esta tabela serve para conferir o conteúdo.
- `GrandTestament.Build.cs` precisará de mais módulos: `EnhancedInput`, `GameplayTags`, `UMG`, `AIModule`, `NavigationSystem`, `StateTreeModule`, `SmartObjectsModule`, `PhysicsCore`, `GeometryCollectionEngine`, `Niagara`. O `.uproject` precisará ligar os plugins da [seção 2.2](#22-estado-dos-meios-no-590-instalado), um por etapa, não todos de uma vez.

### 3.2 Base do jogo

| Classe (C++ → Blueprint) | Pai | Componentes | Variáveis (tipo = padrão) | Funções e eventos | Quem chama quem |
|---|---|---|---|---|---|
| `AGalileeGameMode` → `BP_ModoDeJogo` | `AGameModeBase` | — | `HeroClass`, `ControllerClass`, `StateClass`; `FVector StartPlace` = (−910, 3510, chão); `bool bRestoreSave` = true | `ChoosePlayerStart` (lugar do save ou o começo), `BeginStreet()` | Cria herói e controle; pede o save a `USaveSubsystem`; avisa `UMissionSubsystem` quando o mundo está pronto. |
| `AGalileeGameState` → `BP_EstadoDoJogo` | `AGameStateBase` | `UHouseholdComponent` (casa, bolsa, pães) | `EGameQuality Quality` = High; `bool bWaiting` = true (a tela inicial está na frente: o mundo vive, a missão espera) | `SetWaiting(bool)`; evento `OnQualityChanged` | Lido por todos; escrito só pelo modo e pelos Ajustes. |
| `UWorldTables` | `UGameInstanceSubsystem` | — | ponteiros para as 23 `DT_`; índice por grade de 32 m para pessoas, objetos e obstáculos | `ResidentsNear(P, R)`, `ObjectsNear`, `StallOf(Id)`, `Verse(Name)`, `StepsOf(Mission)` | Consultado por multidão, missões, objetos e telas. Ninguém mais abre tabela. |
| `USaveSubsystem` | `UGameInstanceSubsystem` | — | `float AutoSaveSeconds` = 10; `bool bMaySave` = true; `bool bSavingWorks` = true; `int32 Slot` alterna 0 e 1 | `Load()`, `RequestSave(Reason)`, `Write()`; eventos `OnSaveFailed`, `OnLoaded` | Recebe pedidos de missão, menu, dia e saída; pergunta a cada sistema o seu pedaço por `ISaveable`. |
| `UGrandSave` | `USaveGame` | — | [seção 5.4](#54-o-save-ugrandsave) | — | Escrito só por `USaveSubsystem`. |
| `ISaveable` (`BPI_Guardavel`) | `UInterface` | — | — | `Collect(UGrandSave&)`, `Restore(const UGrandSave&)` | Herói, missões, gestos, curas, casa, dia. |
| `AObstacleField` → `BP_Obstaculos` | `AActor` | um `UInstancedStaticMeshComponent` de cubo **invisível só na imagem** por combinação de respostas | `FName Town`; `float TileMeters` = 128 | `Build()` a partir de `DT_Obstaculos` e `DT_Copas` | Montado em construção, como `APlacings`. Usa sempre a caixa de uma coisa que se vê. |
| `APlacings` | `AActor` | ISM por forma | já existe | `OnConstruction` | Já existe; falta trocar as cópias de móveis soltos por `ALooseObject` ([seção 8.2](#82-o-que-vem-a-seguir-para-quem-escreve-o-c)). |

Canais de colisão a criar no projeto: `Corpo` (herói), `Gente` (moradores), `Camera`, `Solto` (objetos), `Visao`. Respostas:

| Caixa de `DT_Obstaculos` | Corpo | Gente | Camera | Solto |
|---|---|---|---|---|
| `bCorpo` | bloqueia | — | bloqueia | bloqueia |
| `bPes` | — | bloqueia | — | — |
| `bPano` (toldo) | ignora | ignora | bloqueia, como coisa leve | ignora |
| `bPoste` | bloqueia | bloqueia | coisa leve: não corta o braço | bloqueia |
| esfera de `DT_Copas` | ignora | ignora | bloqueia | ignora |

### 3.3 Herói, controle, câmera

| Classe | Pai | Componentes | Variáveis | Funções e eventos | Quem chama quem |
|---|---|---|---|---|---|
| `AHeroCharacter` → `BP_Heroi` | `ACharacter` | `UHeroMovementComponent`; malha `heroi` a Z −89 e Yaw +90; `UHeroCameraArm` + `UCameraComponent`; `UHeroStateComponent`; `UInteractionComponent`; `UCarryComponent`; `UGestureComponent`; `UFootContactComponent`; `UChaosClothComponent` para túnica e manto; `UMotionWarpingComponent`; `UPhysicsControlComponent` | `bool bHoldingSomeone` = false; `float LeadSpeed` = 115; `TObjectPtr<AActor> Vehicle` | `SetMoveIntent(FVector2D, bool bRun)`, `RequestJump()`, `Mount/Board(AActor*)`, `Release()`; eventos `OnLanded(Force)`, `OnStateChanged` | Recebe intenção do controle; não lê teclado nem toque. |
| `UHeroMovementComponent` | `UCharacterMovementComponent` | — | tabela da [seção 2.3 A](#a-corpo-do-herói-e-chão); `UCurveFloat* PushCurve`; `float CarryFactor` = 0,86; `float WaterFactor` até −49%; `float SlopeFactor` 0,42 a 1,06; `float SwimStart` = 96, `SwimEnd` = 83; `float CoyoteTime` = 0,104; `float JumpBuffer` = 0,145 | `GetMaxSpeed`, `GetMaxAcceleration`, `GetMaxBrakingDeceleration`, `IsInWater`, `CanAttemptJump` (substituídas); `TryVault()`, `TryLedge()`; evento `OnStumble` | Lido por `UHeroAnimInstance` e pelo som. |
| `UHeroStateComponent` | `UActorComponent` | — | `EHeroState State` = OnFoot; lista de quem pode comandar o corpo, na ordem da [seção 4.1](#41-herói); `float StickBreaks` = 0,08 (zona morta) | `bool Request(EHeroState, UObject* Owner)`, `Release(Owner)`, `InterruptByStick()`; evento `OnStateChanged(Old, New)` | Único lugar que decide quem move o corpo. Gesto, barco, jumento, cama e missão pedem aqui. |
| `UInteractionComponent` | `UActorComponent` | — | `float ThingRange` = 150; `float TalkRange` = 250; `float MaxHeight` = 50; `float MaxAngle` = 100; `TArray<FActionOffer> Offers`; `int32 Chosen` | `Refresh()` uma vez por quadro, depois do movimento; `Press()`, `Release()`, `Next()`; evento `OnOfferChanged(Text, Icon, Count)` | Pergunta a atores com `IInteractable`; a missão põe ofertas na frente. |
| `IInteractable` (`BPI_Interagivel`) | `UInterface` | — | — | `GetOffers(Hero, Out)`, `BeginOffer(Id)`, `EndOffer(Id)` | Morador, objeto, porta, banco, barco, jumento, poço, forno, cama. |
| `UCarryComponent` | `UActorComponent` | — | `float MaxMass` = 5,0; `float HoldForward` = 43; `float HoldHeight` = 104,5; `float ThrowDelay` = 0,38; `float PickTime` = 0,335; `float PutTime` = 0,28 | `Pick(ALooseObject*)`, `Put()`, `Throw()`; evento `OnHandsChanged` | Chamado por `UInteractionComponent`; os gestos perguntam `AreHandsFree()`. |
| `AHeroController` → `BP_ControleDoHeroi` | `APlayerController` | — | `UInputMappingContext*` × 6 ([seção 6](#6-entrada-enhanced-input)); `float Sensitivity` = 1,0 (0,4 a 2,0) | liga as ações; `PushContext(Tag)`, `PopContext(Tag)`; `SetAudioListenerOverride` no herói a 155 cm | Traduz entrada em intenção para herói, barco, jumento ou tela. |
| `UHeroCameraArm` | `USpringArmComponent` | — | tabela da [seção 2.3 N](#n-câmera); `float HiddenPatience` = 0,7; `float MaxAside` = 1,66 rad; `float Step` = 0,15 rad | `UpdateDesiredArmLocation` (substituída), `SwingTo(Yaw)` (1 vez por gesto, cancelada se o jogador olha em volta), `SetExtra(Reason, cm)` | O herói pede; gestos e cenas pedem `SwingTo`. |
| `UHeroAnimInstance` → `ABP_Heroi` | `UAnimInstance` | — | `float Speed`, `Turn`, `Lean` = 0 sempre; `EHeroState State`; `FVector HandTargets[2]`; `float PostureLimit*` da [seção 2.3 C](#c-pés-mãos-e-postura) | `NativeThreadSafeUpdateAnimation`; notifies `Pe_E`, `Pe_D`, `Linho`, `Toque` | Lê o movimento; `CR_Heroi` é o último nó. |
| `UFootContactComponent` | `UActorComponent` | — | soquetes dos pés; `float TraceUp` = 20, `TraceDown` = 10 | `Contact(Foot, Speed)`; evento `OnFootstep(Surface, Speed, Place)` | Notify chama; som, poeira e pegada ouvem o mesmo evento, no mesmo quadro. |

### 3.4 Missões

| Classe | Pai | Componentes | Variáveis | Funções e eventos | Quem chama quem |
|---|---|---|---|---|---|
| `UMissionSubsystem` | `UWorldSubsystem` | — | `TMap<FName, FMissionState> Open`; `TSet<FName> Lived`; `UMissionRunner* Current`; `float StartRadius` = 320 | `Offer()`, `Start(Name, bReplay)`, `Leave()`, `Remains()`; eventos `OnMissionOpened`, `OnMissionClosed` | Põe as ofertas "Começar: título" e "Continuar: título"; cria o corredor e a cena; mostra quem ficou (`DT_Permanece`), a menos de 78 m, e some além de 105 m, fora da vista. |
| `UMissionRunner` | `UObject` com tick próprio | — | `EMissionPhase Phase` = Play; `int32 Step`; `float Clock`; `TSet<FName> Done`; `TMap<FName, FString> Facts`; `TArray<FSpokenLine> Lines`; `UMissionStep* Active` | `Open()`, `ReplayMarks()`, `BeginStep()`, `Complete()`, `Fail()`, `Advance()`, `Finish()`; eventos `OnObjective`, `OnLine`, `OnStepDone` | A máquina da [seção 4.2](#42-missão). Chama a cena por ganchos; pede fala à tela; pede save. |
| `UMissionStep` (abstrata) | `UObject` | — | `FLinhaPassos Row` | `Begin()`, `Tick(dt)`, `IsDone()`, `Offers()`, `Goal()`, `CanStillBeDone()` | Uma filha por tipo de passo, abaixo. |
| `UStep_Ir`, `_Acompanhar`, `_Procurar`, `_Conduzir`, `_Escutar`, `_Escolher`, `_Cuidar`, `_Levantar`, `_Levar`, `_Abrir`, `_Gesto`, `_Esperar`, `_Navegar`, `_Cada`, `_Subir`, `_Cena` | `UMissionStep` | — | raio padrão em m: ir, conduzir, abrir, gesto, esperar 2,4; acompanhar 3; procurar 9; levar 1,8; escutar 7; escolher 6; navegar 14; subir 4 | — | Quantidade nos 148 passos: cena 43, ir 15, escutar 13, cuidar 12, gesto 11, levar 10, acompanhar 9, levantar 7, procurar 6, conduzir 6, abrir 4, esperar 4, escolher 3, navegar 3, cada 2, subir 0. |
| `AMissionScene` → `BP_Cena_Sinagoga`, `BP_Cena_Sogra`, … (16) e `BP_Cena_Pescadores` | `AActor` | os adereços da cena | fatos próprios | `Began`, `Update`, `SceneIsDone` (sim, não, não sei), `Offers`, `Took`, `Touched`, `Ended`, `Failed`, `Chose`, `Goal`, `Hint`, `Senses`, `DarkHour`, `Closed`, `Remains`, `Welcome` | Só `UMissionRunner` chama. A cena responde primeiro à pergunta "acabou?". |
| `AStagedPerson` → `BP_PessoaDeCena` | `AResident` | — | `FLinhaElenco Row`; `EPosture Posture`; `EArms Arms`; `float Tremor` | `ApplyMark(Row)`, `Leave()` | Criada pela cena; ao sair da vista volta a ser dado. 12 posturas e 28 modos de braço ([P03 §15](03-gente.md#15-as-pessoas-de-cena)) ainda não têm clipe. |
| `UCareComponent` | `UActorComponent` no herói | — | `float Reach` = 190; ordem 330; convite 320 | `Begin(Target, Gesture, Part)`, `Cancel()`; eventos `OnTouched`, `OnEnded` | Usada por missão, cura e gesto: as mãos obedecem a um só sistema de cada vez. |

A linha de fala dura `2,4 + 0,055 × caracteres` segundos; "Continuar" aparece depois de 1,1 s; o título fica 4,6 s.

### 3.5 Gente

| Classe | Pai | Componentes | Variáveis | Funções e eventos | Quem chama quem |
|---|---|---|---|---|---|
| `UCrowdSubsystem` | `UTickableWorldSubsystem` | — | `float Range` e `int32 Limit` pela qualidade; `float Refresh` = 280 cm; `float BehindCamera` = 6; `TMap<int32, AResident*> Active`; reserva de atores já criados | `RefreshCandidates()`, `Wake(Id)`, `Sleep(Id)`, `PlaceAt(Id, Hour)`, `Suspend(Id, Reason)`, `Resume(Id)`; `IsSeen(Point)` | Cria e guarda `AResident`; pergunta a hora a `ADayCycle`. Nunca acorda nem adormece alguém à vista. |
| `AResident` → `BP_Morador` | `ACharacter` | malha da figura; `UCharacterMovementComponent`; `UFootContactComponent`; `UPhysicsControlComponent`; soquetes de ferramenta e carga | `FLinhaMoradores Row`; raio 33,5; giro 143°/s; acelera 170, freia 320 cm/s²; escala = (largura, largura, altura) da linha; `float ClipRate`, recusado fora de 0,75 a 1,3 | `Greet()`, `MakeRoom()`, `Bumped(Force)`, `LookAt(Actor)`, `Say(Line)` | Dirigido pelo controlador; responde ao herói por `IInteractable` e `IGestureWitness`. |
| `AResidentController` → `BP_ControleDeMorador` | `AAIController` | `UStateTreeAIComponent` (`ST_DiaDoMorador`); `UCrowdFollowingComponent` | `float DecideNear` = 0,21; `Mid` = 0,33; `Far` = 0,49 s | tarefas: seguir rota, usar Smart Object, conversar, ir para casa, sair de casa, abrir espaço, assistir | A árvore da [seção 4.4](#44-o-dia-de-um-morador). Um gesto a **suspende**, não corre ao lado dela. |
| `IGestureWitness` (`BPI_Testemunha`) | `UInterface` | — | — | `IsFree()`, `Invite(Reason, Spot)`, `Witness(Gesture)`, `Release(Farewell)` | Chamada por `UGestureComponent` e `AListenerCircle`. |
| `ACompanion` → `BP_Discipulo` (Simão, André, Tiago, João) | `AResident` | — | lugar ao lado (cm, direita; atrás): Simão −120/−10 (um pouco à frente), André 125/25, Tiago −98/160, João 102/185; `float MaxSpeed` = 560; `float Keep` = 92 | `Follow(Hero)`, `Stay()`, `FallBehind(Factor)` | Escolhidos pela lista `Discipulos` de cada passo. Podem ser recolocados 9 m atrás, fora da vista; o herói nunca. |
| `UMercySubsystem` | `UWorldSubsystem` | — | `float MinRing` = 4000; `MaxRing` = 11600; `Apart` = 5500; `int32 MaxNear` = 2 (1 na estrada); esperas 9, 14 e 35 s | `ChooseLife()`, `Place()`, `Forget()`; no máximo 6 esperando no mundo; o save guarda até 12 à espera e 120 curados | Cria `AAfflicted`; para tudo durante uma missão. |
| `AAfflicted` → `BP_Aflito` | `AResident` | — | `EAilment Ailment`; `FLinhaVidas Life` (tabela a criar); `float Progress`; tempo de segurar por aflição: 2,6 a 3,2 s, atormentado 6,6 s | `Call()`, `Listen()`, `Hold(dt)`, `Healed()`; evento `OnHealed` | Cura pelo `UCareComponent` do herói. O atormentado é curado por ordem, sem toque. |
| `UMemorySubsystem` | `UGameInstanceSubsystem` | — | `TArray<FGestureMemory>` até 48; o total de pessoas do plano, para recusar lembrança velha | `Remember(Id, Deed)`, `LineFor(Id, Day)`, `Collect`/`Restore` | Escrito quando o feito acontece, não no fim do gesto. |

O "curador" é a soma de `UCareComponent` (a mão), `UMercySubsystem` (quem aparece) e `AAfflicted` (a pessoa). O herói não tem uma classe de curador à parte.

### 3.6 Gestos

| Classe | Pai | Variáveis | Funções e eventos | Quem chama quem |
|---|---|---|---|---|
| `UGestureData` → `DA_Gesto_Orar`, `_Abencoar`, `_Sentar`, `_Ensinar`, `_Repartir`, `_Chamar` | `UPrimaryDataAsset` | `FText Button`; `UAnimMontage* Montage`; `float In`, `Hold` (−1 = até outra ação), `Out`; `float Reach`; `float CameraAside` rad: ensinar 0,62, pão 1,3, chamar 0,5; `float CameraCloser` = 0,17 em orar; `TSubclassOf<UGestureRule> Rule` | — | Lido por `UGestureComponent`. |
| `UGestureComponent` | `UActorComponent` no herói | `UGestureData* Active`; `EGesturePhase Phase`; `float Cooldown` = 0,6; `float QuickOut` = 0,35 | `FText WhyNot(Gesture)` (vazio = pode), `Begin(Gesture)`, `Stop()`, `OnStick()`; eventos `OnPhase`, `OnRefused(Text)` | A tela pergunta `WhyNot` só com o leque aberto. Pede o corpo a `UHeroStateComponent`. |
| `UGestureRule` e filhas `UPrayRule`, `UBlessRule`, `USitRule`, `UTeachRule`, `UBreadRule`, `UCallRule` | `UObject` | os números da [seção 2.3 G](#g-gestos) | `CanBegin`, `OnFull`, `Tick`, `OnEnd` | Chamam o círculo, a memória e a legenda. |
| `AListenerCircle` → `BP_Roda` | `AActor` | fileiras a 235, 335, 435 e 530 cm; um lugar a cada 108 cm de arco, nunca a menos de 92 cm do vizinho; meia abertura 1,28 rad; quem anda ao lado dele fica a 115 cm; `int32 MaxListeners` = 6, 9, 12 ou 16; `MaxCompanions` = 3; 95 s; 7.500 cm; 1.700 cm | `FindSpots()`, `Invite()`, `Sit(Id)`, `Farewell(Id)` | Criada pelo gesto; os lugares são Smart Objects temporários; suspende a árvore de cada convidado. |

### 3.7 Animais, barco, coisas

| Classe | Pai | Componentes | Variáveis | Funções e eventos | Quem chama quem |
|---|---|---|---|---|---|
| `AAnimal` → `BP_Galinha` | `ACharacter` | malha, passos | passeio, susto e volta ao quintal ([P03 §18.3](03-gente.md#183-comportamento)); no máximo 24 vivos | `Startle(From)`, `Care(Action)` | Criada pela multidão. Só galinha e jumento têm malha; ovelha, cabra, peixe e pássaro: não criar substituto. |
| `ADonkey` → `BP_Jumento` | `AAnimal` | soquetes de sela e rédea; seta de saída dos dois lados | `float Walk` = 180; `Trot` = 400; `Back` = 85; acelera 320; freia 480; giro 155 a 74°/s; `MountRange` = 180; `MountTime` = 2,16; `WhistleRange` 255 a 1.500 | `CanMount`, `Mount`, `Dismount` (procura saída livre), `Whistle` | O controle passa a mandar nele; o herói fica preso ao soquete. |
| `ABoat` → `BP_Barco` | `APawn` | casco com simulação; `UBuoyancyComponent` com 4 flutuadores; convés com colisão; vela e corda | massa 1.689; remo 2,3/3,55; ré 1,46; freio 1,65; `float SailUp` = 0,53/s; `SailDown` = 0,81/s | `Board`, `Leave`, `Row(FVector2D, bRun)`, `RaiseSail`; evento `OnOarInWater` | O respingo e o som nascem de `OnOarInWater`. O herói pode andar no convés (103 e 158 cm/s). |
| `ALooseObject` → `BP_Cesto`, `BP_Jarro`, `BP_Pao`, … (13 espécies) | `AActor` | malha com simulação | `FLinhaObjetos Row`; `bool bLight` (cesto, bandeja); `float SleepAt` = 2.000 | `Wake()`, `Freeze()`, `OnHit`; devolve à origem quando longe e fora da vista | Criado por `UObjectSubsystem` perto do herói; as cópias paradas continuam em ISM até serem tocadas (sugestão). |
| `UObjectSubsystem` | `UTickableWorldSubsystem` | — | `int32 MaxAwake` = 96 (32 no telefone); `WakeAt` = 1.200 | `Promote(Instance)`, `Demote(Object)` | Troca cópia por ator e ator por cópia. |
| `ABreakableObject` → `BP_JarroQuebravel` | `ALooseObject` | `UGeometryCollectionComponent` | `float BreakSpeed` = 350 (ânfora 190); `ShardLife` = 75; `Renew` = 110; `RenewDistance` = 3.000; no máximo 5 quebrados ao mesmo tempo | `Break(Impulse)`; evento `OnBroken` | O som e o pó saem do evento. |
| `ADoorLeaf` → `BP_Porta` | `AActor` | folha cinemática; Nav Link | `FLinhaPortas Row`; `float Seconds` = 0,69; `bool bOpen` | `Toggle(By)`, `IsBlocked()` | Herói pelo botão; morador pela árvore do dia. |
| `ASoftPiece` → `BP_Toldo`, `BP_Rede` | `AActor` | malha com ossos | `EWindBand` pelos limites 0,25, 0,6 e 1,0 | `SetWind(float)` | `moveis.bin` traz rede e toldo com brisa, vento e rajada; tocar os três, misturados pelo vento. |
| `ALake` → `BP_Lago` | corpo do plugin Water | — | Z 0; `UGalileeWaves` (filho de `UGerstnerWaterWaveGeneratorBase`) | `float HeightAt(Point, Time)` | **Única** fonte de altura da água para barco, nado, som e imagem. |
| `ARoofLadder` → `BP_Escada` | `AActor` | Smart Object embaixo e em cima | 15 lugares; degraus de 28,5 a 31 cm | `Climb(bUp)` | — |

### 3.8 Dia, tempo, som

| Classe | Pai | Variáveis | Funções e eventos | Quem chama quem |
|---|---|---|---|---|
| `ADayCycle` → `BP_Dia` | `AActor` (sol, céu, luz do céu) | `float Hour` = 7,5 num jogo novo (`DayClock.hour(of: .morning)`, [`Home/DayClock.swift:13`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/DayClock.swift#L13)), 5,7 ao acordar; `DaySeconds` = 90 por hora; `NightSeconds` = 45; amanhece 5, anoitece 19; `UCurveLinearColor* Light` | `SetHour(h, Seconds)`, `Hold(Reason)`, `Sleep()`; evento `OnHour` | A missão segura o relógio. Ouvem: multidão, lâmpadas, portas, som. |
| `AWeatherDirector` → `BP_Tempo` | `AActor` (vento, nuvem) | `EWeather Now` = Fair; tabela de [P02 §18.2](02-mundo.md#182-tempo) (tempo firme 3,5 m/s, ventoso 8,5, nublado 5, chuva 6, temporal 14); `float FirstFair` = 300 s | `Set(EWeather, bNow)`, `Hold(Reason)`; eventos `OnThunder`, `OnWetness` | Escreve `MPC_Tempo`; `ALake`, panos, plantas e som leem dali. |
| `AEveningLamp` → `BP_Lamparina` | `AActor` | alcance 460; fogueira 1.300 | `Light()`, `Put()` | Acesa por `OnHour`. |
| `USoundDirector` | `UTickableWorldSubsystem` | `float World` = 0,7; `Interface` = 0,7; `Muffle` = 260 Hz em 0,35 s; `SpeechDuck` = 0,34; `Indoor` = 0,17; `Night` = 0,46; `MaxVillage` = 8 | `Cue(Name, Place, Level)`, `SetHush(0..1)`, `Speech(bool)` | Ouve eventos; nunca adivinha pelo relógio. |

### 3.9 Telas

Todas filhas de `UCommonUserWidget` ou `UCommonActivatableWidget`. As cores fora do jogo são marfim, bordô e dourado ([P05 §4.1](05-interface-som.md#41-fora-do-jogo-marfim-bordô-e-dourado-appthemeswift5-8)); durante o jogo, fundo escuro e dourado ([P05 §4.2](05-interface-som.md#42-durante-o-jogo-appthemeswift10)). Usar como nome de cada elemento os identificadores do Anexo D da parte 05.

| Tela | O que mostra | De onde vem | Chama |
|---|---|---|---|
| `WBP_Raiz` | pilha: jogo, começo, fim, menu, filme | `AHeroController` | — |
| `WBP_NoJogo` | monta as peças abaixo na ordem de [P05 §7](05-interface-som.md#7-interface-durante-o-jogo-apphudviewswift) | — | — |
| `WBP_FaixaDaMissao` | "MISSÃO N DE M", objetivo, discípulos, distância, dica | `OnObjective` | — |
| `WBP_NomeDaPassagem` | título e referência por 4,6 s | `OnMissionOpened` | — |
| `WBP_Legenda` | versículo (aspas e "Bíblia Livre · referência"), fala (nome) e narrativa ("Narrativa do jogo") | `OnLine`, regras de gesto, `Say` | `Continue()` |
| `WBP_BotaoDeAcao` | uma ação e "Trocar ação" | `OnOfferChanged` | `Press`, `Release`, `Next` |
| `WBP_LequeDeGestos` | seis gestos, cinco enquanto a túnica não cobrir o sentado (§10.3); o que não dá fica pálido e diz por quê | `WhyNot` | `Begin` |
| `WBP_Escolhas` | até as opções do passo | `UMissionRunner` | `Chose` |
| `WBP_Toque` | manche, pular, correr no fim do manche | só no telefone | injeta em Enhanced Input |
| `WBP_Radar`, `WBP_Mapa` | relevo, vilas, marcos, trilhas, missão | `DT_Vilas`, `DT_Marcos`, `DT_Trilhas` | marca de destino |
| `WBP_CasaEBolsa` | lugar, hora, moedas, grãos, água, farinha, pão | `UHouseholdComponent` | — |
| `WBP_Aviso` | aviso de 3,8 s; "O progresso não está sendo salvo neste aparelho." | vários | — |
| `WBP_Menu` | seis abas: Jornada, Missões, Mapa, Bíblia, Ofícios, Ajustes | — | `Start`, ajustes |
| `WBP_Comeco`, `WBP_FimDaMissao`, `WBP_Noite`, `WBP_Filme`, `WBP_Templo` | [P05 §14](05-interface-som.md#14-abertura-chegada-noite-e-fim) e 15 | — | — |

---

## 4. Máquinas de estados e fluxos

### 4.1 Herói

Dois níveis: quem comanda o corpo, e o que o corpo faz quando quem comanda é o jogador. A ordem de prioridade de cima para baixo é a de [`Game/Movement.swift:55-95`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/Movement.swift#L55-L95).

| Ordem | Quem comanda | Solta quando |
|---|---|---|
| 1 | jumento | desce, com saída livre |
| 2 | barco | sai ou cai na água |
| 3 | telhado (escada, travessia) | chega, ou o jogador assume |
| 4 | gesto que prende os pés | analógico, pelo caminho da saída |
| 5 | poço | analógico |
| 6 | encontro com o jumento | analógico |
| 7 | cuidado (mão em alguém) | analógico |
| 8 | andar sozinho até um destino | analógico |
| 9 | cama | levantar |
| 10 | visita guiada | analógico |
| 11 | livre: o jogador | — |

```mermaid
stateDiagram-v2
    direction TB
    [*] --> NoChao
    NoChao --> NoAr: pulo (tolerância 0,104 s, memória 0,145 s) ou degrau de mais de 15,8 cm
    NoAr --> NoChao: pousa, recupera em até 0,516 s
    NoChao --> Mureta: correndo 3,4 a 5,25 m/s, muro 0,51 a 0,825 m
    Mureta --> NoAr: caminho fechou
    Mureta --> NoChao: chega
    NoChao --> Nadando: fundo a partir de 0,96 m
    NoAr --> Nadando: cai em água funda
    Nadando --> NoChao: fundo abaixo de 0,83 m
    NoAr --> Borda: borda ao alcance
    Nadando --> Borda: costado baixo ou cais
    Borda --> NoChao: 1,02 s
```

[Abrir este diagrama como imagem](../imagens/pranchas/diagrama-01-heroi-estados.png)

Esses cinco são os estados em que o jogador comanda o corpo; juntos, chamam-se **Livre**. Os outros tomam o corpo por um tempo e sempre devolvem a Livre:

```mermaid
flowchart LR
    L([Livre]) <-->|"pedido do UGestureComponent · volta com analógico, fim ou missão, sempre pela saída"| Gesto
    L <-->|"mão em alguém · volta no fim ou com o analógico"| Cuidado
    L <-->|"montar em 2,16 s · volta ao descer, com saída livre"| Montado
    L <-->|"embarcar de mãos livres · volta ao sair para cais, praia ou água"| NoBarco
    L <-->|"subir ao terraço · volta ao chegar ou desistir"| Escada
    L <-->|"banco, esteira ou chão · volta ao levantar"| Sentado
    L <-->|"cama, a partir de 17,2 h · volta de manhã"| Dormindo
```

[Abrir este diagrama como imagem](../imagens/pranchas/diagrama-02-quem-move-o-corpo.png)

Não há estado de morte nem de recolocação. Queda alta é só um pouso pesado.

### 4.2 Missão

```mermaid
stateDiagram-v2
    [*] --> Oferecida: herói a até 3,2 m do começo, mãos livres
    Oferecida --> Jogando: Open (nova) — título 4,6 s, falas da abertura
    Oferecida --> Repetindo: ReplayMarks (continuar)
    Repetindo --> Jogando: marcas dos passos anteriores refeitas em silêncio
    Jogando --> Depois: Complete()
    Jogando --> Jogando: Fail()
    Depois --> Jogando: Advance()
    Depois --> Vivida: era o último passo — Finish()
    Jogando --> Guardada: sair
    Depois --> Guardada: sair, já no próximo passo
    Guardada --> Oferecida
    Vivida --> [*]: DT_Permanece fica no mundo
```

[Abrir este diagrama como imagem](../imagens/pranchas/diagrama-03-missao.png)

`Complete()` vem quando `IsDone` responde sim. `Advance()` espera as falas terminarem e as mãos ficarem livres. `Fail()` vem quando o `Limite` do passo vence, e o passo recomeça.

Só dois passos têm limite: `mc-sinagoga/alcancar`, 38 s, e `mc-telhado/espaco`, 55 s. Falhar recomeça o passo, com a fala de `Falhou`.

```mermaid
sequenceDiagram
    participant R as UMissionRunner
    participant C as AMissionScene
    participant S as UMissionStep
    participant T as WBP_Legenda
    participant G as USaveSubsystem
    R->>S: BeginStep (linha de DT_Passos)
    R->>S: CanStillBeDone? repara o que faltar
    R->>C: aplica DT_Elenco do passo, depois Began
    R->>T: falas do momento "falas"
    loop cada quadro
        R->>C: Update
        R->>C: SceneIsDone?
        alt não sei
            R->>S: IsDone?
        end
    end
    S-->>R: feito
    R->>T: falas do momento "depois"
    R->>C: Ended
    R->>G: RequestSave(passo)
    R->>R: Advance quando não há fala e as mãos estão livres
```

[Abrir este diagrama como imagem](../imagens/pranchas/diagrama-04-passo-de-missao.png)

### 4.3 Gesto

```mermaid
stateDiagram-v2
    [*] --> Parado
    Parado --> Recusado: não pode agora
    Recusado --> Parado
    Parado --> Virando: pessoa a mais de 0,3 rad da frente
    Parado --> Entrando
    Virando --> Entrando: de frente, ou depois de 1,3 s
    Entrando --> Pleno: 0,7 a 1,5 s
    Pleno --> Saindo: tempo, fim da lição, mesmo botão, analógico
    Entrando --> Recolhendo: mãos necessárias em outra coisa
    Pleno --> Recolhendo: missão pede as mãos
    Recolhendo --> Parado: 0,35 s
    Saindo --> Parado: 0,8 a 1,2 s, ou 0,6 s se outro gesto espera
```

[Abrir este diagrama como imagem](../imagens/pranchas/diagrama-05-gesto.png)

Quando `WhyNot` devolve um texto, o gesto é recusado e o motivo fica na tela por 2,6 s ou 0,8 × o tempo de leitura, o que for maior.

```mermaid
sequenceDiagram
    participant J as Jogador
    participant G as UGestureComponent
    participant H as UHeroStateComponent
    participant R as UTeachRule
    participant C as AListenerCircle
    participant P as AResidentController
    participant L as WBP_Legenda
    J->>G: Ensinar
    G->>H: Request(Gesto)
    G->>R: OnFull (0,85 s)
    R->>C: FindSpots, vira para o lado com mais lugar
    loop a cada 1,7 a 2,2 s, raio 9 m + 0,8 m por segundo, até 26 m
        C->>P: Invite (suspende o dia da pessoa)
        P-->>C: chega, senta se a menos de 2,75 m
    end
    loop versículos Mc 4:3 a 4:9, ou 4:14 a 4:20
        R->>L: versículo com referência
        Note over R,L: se uma fala de missão estiver na tela, a lição espera
    end
    J->>G: analógico
    G->>C: Farewell
    C->>P: Release (retoma o dia)
    R->>R: a lição só conta se o último versículo apareceu
```

[Abrir este diagrama como imagem](../imagens/pranchas/diagrama-06-ensinar.png)

### 4.4 O dia de um morador

```mermaid
stateDiagram-v2
    state "Fora da vista: só dado" as Dado
    state "Ator perto do herói" as Ator {
        [*] --> Escolher
        Escolher --> NaBanca: vende (vendor)
        Escolher --> Comprando: compra (shopper)
        Escolher --> Trabalhando: trabalha (labour)
        Escolher --> Conversando: conversa (conversation)
        Escolher --> AndandoRota: anda na rua (neighbour)
        NaBanca --> Escolher
        Comprando --> Escolher
        Trabalhando --> Escolher
        Conversando --> Escolher
        AndandoRota --> Escolher
        Escolher --> IndoParaCasa: hora de voltar
        IndoParaCasa --> Dentro: porta a até 34 m, some em 0,6 s atrás da folha
        Dentro --> SaindoDeCasa: chegou a hora dele na rua
        SaindoDeCasa --> Escolher
    }
    Dado --> Ator: entra no alcance, sem ser visto
    Ator --> Dado: sai do alcance, sem ser visto
    state "Suspenso" as Susp
    Ator --> Susp: convidado, testemunha, esbarrão, conversa, passagem pedida
    Susp --> Ator: volta ao que fazia (Resume)
```

[Abrir este diagrama como imagem](../imagens/pranchas/diagrama-07-dia-do-morador.png)

A banca abre das 6,1 às 18,3 h, mais 0,4 × a parte da pessoa. `labour` vale também para `shore`, e `neighbour` para `traveller`, que volta a escolher no fim da rota. Quem conversa espera o par. Cada pessoa tem uma parte, um número de 0 a 1. Ela sai de casa quando a parte é menor que a curva da hora, e volta quando é maior ou igual.

A curva da hora: 0 h 0,05; 4,4 h 0,05; 5,5 h 0,30; 6,5 h 0,78; 7,2 h 1; 17,6 h 1; 19 h 0,60; 20,5 h 0,25; 22 h 0,10; 24 h 0,05 ([`Home/StreetHours.swift:7-9`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/StreetHours.swift#L7-L9)). A parte de cada pessoa é a fração de `número × 0,61803398875`. O campo `NaRua` de `DT_Moradores` já traz as horas prontas. No máximo 9 pessoas vão para casa ao mesmo tempo, a 1,24 m/s.

### 4.5 Salvar

```mermaid
flowchart TD
    A[passo de missão terminou, 10 s, menu, missão escolhida, antes e depois do Templo, aplicativo sai da frente, página do fim, feito de um gesto ou cura] --> B{bMaySave?}
    B -- não --> X[joga sem salvar]
    B -- sim --> C[Collect em cada ISaveable]
    C --> D{tudo é número, tamanho e lugar válidos?}
    D -- não --> E[não escreve e registra a causa]
    D -- sim --> F[escreve no slot que NÃO é o último bom]
    F --> G{escreveu?}
    G -- sim --> H[este vira o último bom]
    G -- não --> I[aviso na tela, tenta de novo no próximo pedido]
```

[Abrir este diagrama como imagem](../imagens/pranchas/diagrama-08-salvar.png)

```mermaid
flowchart TD
    L[abrir] --> M{versão do slot}
    M -- mais nova que a minha --> N[não apaga, não escreve por cima, joga sem salvar]
    M -- ilegível --> O[guarda cópia à parte e tenta o outro slot]
    O --> P{o outro serve?}
    P -- não --> Q[jogo novo]
    P -- sim --> R
    M -- boa --> R[Restore]
    R --> S{o lugar guardado ainda dá para ficar em pé?}
    S -- sim --> T[começa ali]
    S -- não --> U[começa no começo da missão ou do jogo, e o progresso fica]
```

[Abrir este diagrama como imagem](../imagens/pranchas/diagrama-09-abrir-o-jogo.png)

---

## 5. As tabelas de dados

O gerador é [`tools/unreal/tabelas.mjs`](../../../tools/unreal/tabelas.mjs); as estruturas estão em [`tools/unreal/Tabelas.h`](../../../tools/unreal/Tabelas.h) (todas `FTableRowBase`, nome `FLinha...`); o importador é [`tools/unreal/importar-tabelas.py`](../../../tools/unreal/importar-tabelas.py), que leva `DT_*.json` para `/Game/GTA/Dados` e **nunca rodou no editor**. Os 23 arquivos já foram escritos, na pasta de trabalho `tabelas/`. Eles não estão no repositório, porque são grandes; o gerador os escreve de novo. Antes de importar, `Tabelas.h` precisa entrar no módulo `GrandTestament`, porque o importador procura `/Script/GrandTestament.Linha<Nome>`.

As tabelas são geradas, nunca editadas à mão no Unreal. Quem quer mudar uma fala muda o JSON de origem e gera de novo.

### 5.1 Dados das missões e do mapa (14)

| Tabela, linhas | Estrutura e campos | Origem | O que falta |
|---|---|---|---|
| `DT_Missoes`, 16 | `FLinhaMissoes`: `float Ordem`; `int32 Passos`; `FText Titulo, Passagem, Lugar, Resumo, FimTexto, FimTrecho`; `bool bCura`; `FName Hora, Tempo, FimVersiculo`; `FVector Inicio`; `float Rumo` | `ios/Dados/missoes/*.json` | **`mc-monte` tem ordem 7,5; por isso o campo é `float`**. Num `int32` a metade se perderia e ela empataria com `mc-mao` (7). Faltam `mc-pescadores` e o Templo. |
| `DT_Lugares`, 423 | `FLinhaLugares`: `FName Missao, Lugar`; `FVector Local`; `bool bTemAltura` | idem | Z 0 sem `bTemAltura`: traçar até o chão. |
| `DT_Passos`, 148 | `FLinhaPassos`: `FName Missao, Id, Tipo, Quem, Ate, Gesto, Parte, Coisa, De, Hora, Tempo, FicaPostura, FicaBracos, FicaOlha`; `int32 Ordem`; `FText Objetivo, Detalhe, Botao, Falhou`; `float Raio, Passo, Segundos, Limite, FicaTremor`; `TArray<FName> Discipulos`; `bool bTrocaDiscipulos, bFicaCajado` | idem | 0 quer dizer "padrão do tipo". Os 43 passos `cena` só dizem o objetivo; o que fazem está em [P04 §6](04-missoes.md#6-as-16-missões-em-dados-passo-a-passo). |
| `DT_Falas`, 276 | `FLinhaFalas`: `FName Missao, Passo, Momento, De, Voz, Versiculo`; `int32 Ordem`; `FText Texto, Rotulo`; `bool bBiblia` | idem e `missoes/textos` | Falas e versículos ditos pelo código das cenas. |
| `DT_Elenco`, 333 | `FLinhaElenco`: `FName Missao, Passo, Nome, Em, De, Olha, Bracos, Grupo, Ordenado, Lampada, Maca, Doente`; `FText Rotulo`; `TArray<FName> Figura`; `FString Postura`; `int32 Ordem, Cor, Quantos, Elenco`; `float Rumo, Altura, Raio, Aberto, Andar, Tremor`; `bool bTemRumo, bSai, bCajado` | idem | Só as marcas em dados; as que o código cria, não. |
| `DT_Opcoes`, 8 | `FLinhaOpcoes`: `FName Missao, Passo, Id`; `int32 Ordem`; `FText Botao`; `bool bSegue` | idem | — |
| `DT_Alvos`, 19 | `FLinhaAlvos`: `FName Missao, Passo, Quem, Gesto, Parte, FicaEm, FicaPostura, FicaBracos, FicaOlha`; `int32 Ordem`; `FText Botao`; `float Segundos, FicaPasso, FicaTremor`; `bool bFicaSai, bFicaCajado` | idem | — |
| `DT_Permanece`, 50 | `FLinhaPermanece`: `FName Missao, Nome, Em, Olha, Bracos, Lampada`; `FText Rotulo, Fala`; `TArray<FName> Figura`; `FString Postura`; `int32 Ordem, Cor`; `float Rumo, Altura`; `bool bTemRumo, bNoite, bCajado` | idem | — |
| `DT_Versiculos`, 154 | `FLinhaVersiculos`: `FText Passagem, Rotulo, Texto`; `FName Livro`; `int32 Capitulo, Versiculo` | `ios/Dados/missoes/textos/*.json` | Versículos das curas, da oração, do Templo e da primeira jornada. |
| `DT_Abertura`, 9 | `FLinhaAbertura`: `float De, Ate`; `FText Texto, Referencia` | [`ios/Dados/abertura.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/Dados/abertura.json) | — |
| `DT_Pessoas`, 8 | `FLinhaPessoas`: `float Altura`; `bool bHomem`; `int32 Ossos` | [`ios/Dados/pessoas.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/Dados/pessoas.json) | Só 8 das 18 figuras; as outras medidas estão em `figuras.json` da ponte. |
| `DT_Vilas`, 6 | `FLinhaVilas`: `FText Titulo`; `FVector Local, Praca`; `int32 Casas, Ruas` | [`ios/Dados/mundo.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/Dados/mundo.json) | Só Nazaré, Caná, Naim, Daberate, Gadara e Gergesa. Faltam Cafarnaum, Betsaida, Tiberíades, Corazim, Magdala e Genesaré. |
| `DT_Marcos`, 10 | `FLinhaMarcos`: `FText Titulo`; `FVector Local` | idem | — |
| `DT_Trilhas`, 30 | `FLinhaTrilhas`: `FName De, Para`; `float Largura`; `TArray<FVector> Pontos` | idem | Z 0. As 33 estradas da região não estão aqui. |

### 5.2 O jogo rodando (9)

Escritas a partir de `mundo/*.json`, da pasta de trabalho, que dois gravadores tiram do próprio jogo (`WorldForUnrealTests.swift`, `GesturesForUnrealTests.swift`). Nada disto está em `ios/Dados`.

| Tabela, linhas | Estrutura e campos | O que falta ou exige cuidado |
|---|---|---|
| `DT_Obstaculos`, 92.633 | `FLinhaObstaculos`: `FName Vila`; `FVector Local, Meio` (metade do tamanho); `float Yaw`; `bool bPes, bCorpo, bPano, bPoste, bSemLimite` | 1.988 a até 60 m do começo. Falta a marca de "coisa leve" que não corta a câmera (metade do lado até 36 cm, [`WorldLayout.swift:52-54`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/WorldLayout.swift#L52-L54)): calcular ao montar. |
| `DT_Copas`, 1.377 | `FLinhaCopas`: `FName Vila`; `FVector Local`; `float Raio` em metros | Só param a câmera. |
| `DT_Portas`, 2.599 | `FLinhaPortas`: `int32 Casa`; `FText Nome`; `bool bDele, bComecaAberta`; `FVector Fechada, Aberta, Meio`; `float YawFechada, YawAberta` | 200 começam abertas. |
| `DT_Objetos`, 6.584 | `FLinhaObjetos`: `FName Id, Tipo`; `FText Nome`; `FVector Local, Meio`; `float Yaw, Massa, Atrito, Quique, Densidade, Empurrao`; `bool bPreso, bCarrega, bCaixa` | 13 espécies. A velocidade de quebra está em código ([seção 2.3 I](#i-objetos-que-quebram)). |
| `DT_PecasSoltas`, 8.012 | `FLinhaPecasSoltas`: `int32 Trecho`; `FString Forma`; `FName Objeto`; `FVector Local, Escala`; `FQuat Giro`; `float De, Ate` | `Trecho` é a chave de `pecas` em `vila.json`. 946 linhas têm `Forma` vazia. |
| `DT_Toldos`, 1.486 | `FLinhaToldos`: `FString Forma`; `FVector Local, Escala`; `FQuat Giro`; `float Ate` | — |
| `DT_Bancas`, 1.460 | `FLinhaBancas`: `int32 Id`; `FName Servico, Bairro`; `FVector Local, Vendedor, Fregues`; `float Yaw`; `bool bTemVendedor, bToldo` | Serviços: padaria 234, grãos 224, oleiro 236, fruta 273, peixe 236, poço 139, assento 118. |
| `DT_Moradores`, 17.261 | `FLinhaMoradores`: `int32 Id, Cor, Oficio, Banca, ConversaCom, ViajaCom`; `FText Rotulo`; `FName Figura, Maneira, Motivo, Ferramenta, Carga`; `float Altura, Corpulencia, Passo, MaisDepressa, Rumo`; `bool bSemTingir, bIdoso, bMulher, bPier, bVolta, bOlha`; `FVector Local, OlhaPara`; `TArray<FVector> Rota`; `TArray<float> NaRua` | O JSON tem 157 MB: não carregar inteiro no jogo. **Sugestão:** partir por cidade, ou converter para um `UPrimaryDataAsset` por quadrado de 128 m. `Rota` tem Z 0. A figura e o `Rumo` são do instante gravado. |
| `DT_Gestos`, 6 | `FLinhaGestos`: `FText Botao`; `FString Clipe`; `int32 Quadros`; `float Comeca, Pleno, Solta, Fim` | Faltam as falas, a curva por quadro (peso, giro, pão, entrega) e as respostas da rua, que estão em `gestos.json`. Os tempos são de uma gravação, não a regra. |

### 5.3 Tabelas a criar (sugestão)

Os textos e números abaixo estão em código Swift e nenhuma ferramenta os tira hoje.

| Tabela proposta | Conteúdo | Fonte |
|---|---|---|
| `DT_PrimeiraJornada` (ou linhas novas nas existentes) | os três passos de `mc-pescadores` | [`src/data/mc-pescadores.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/src/data/mc-pescadores.json) e [P04 §7.2](04-missoes.md#72-mc-pescadores--pescadores-de-gente-marcos-11620) |
| `DT_Templo` | quatro passos e as pessoas do pátio | [`src/data/templo.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/src/data/templo.json) e [P04 §8](04-missoes.md#8-o-templo) |
| `DT_FalasDaRua` | conversa, esbarrão, passagem, bancas | [P03 §8](03-gente.md#8-andar-desviar-esbarrar-pedir-passagem) e 9 |
| `DT_FalasDosGestos` | recusas, respostas, lembranças, despedidas | [P03 §10](03-gente.md#10-os-seis-gestos) a 12 |
| `DT_Vidas` | 34 histórias de cura | [`Healing/LifeStory.swift:35-154`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/LifeStory.swift#L35-L154) |
| `DT_Aflicoes` | oito aflições, tempos, marcas, versículo | [`Healing/Ailment.swift:20-81`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/Ailment.swift#L20-L81) |
| `DT_Animais`, `DT_Barcos` | lugares e medidas | [P03 §18](03-gente.md#18-animais), [P02 §12](02-mundo.md#12-barcos) |
| `DT_Tempo`, `DT_Luz` | cinco tempos; cor e força por hora | [P02 §18.2](02-mundo.md#182-tempo), [P06 §3.2](06-imagem.md#32-as-horas) |
| `DT_Sons` | nome, arquivo, trecho, alcance, nível | [P05 §21](05-interface-som.md#21-som-arquivos) e Anexo A |
| `ST_Interface` (String Table) | todos os textos de tela | P05, Anexo B |

### 5.4 O save (`UGrandSave`)

Guardar os números do jogo (metros, rumo em radianos) e converter só ao pôr o ator: assim um save pode ser comparado com o do iPhone.

| Campo | Tipo | Observação |
|---|---|---|
| `Version` | `int32` = 1 | mais novo que o meu: não escrever por cima |
| `Id` | `FString` | identidade do jogo |
| `CreatedAt`, `UpdatedAt` | `int64` | milissegundos desde 1970 |
| `PlaySeconds` | `double` | não negativo |
| `Episodes` | `TMap<FName, FEpisodeProgress>` | feitas, vezes, primeira e última data |
| `Current` | `FPlace` (missão, x, z, rumo) | recusar além de 1.000.000 m do centro |
| `Missions` | `FMissionBook` | aberta, abertas, vividas, estado `{id, passo, done, facts, lugar}` |
| `Memory` | `TArray<FGestureMemory>` até 48, mais o total de pessoas do plano | recusar se o plano mudou |
| `Mercy` | até 12 à espera, até 120 curados | |
| `Home` | dia, hora, azeite, bolsa, portas, lâmpadas, trabalho em curso | |
| `Places` | lugares achados | hoje é o único registro sem o id do jogo |
| `World` | encontros e ensino em etapas (`accepted`, `returned`, `completed`), ofícios, peças das oficinas, rota de comércio, última visita (lugar, câmera, porto, marca no mapa) | hoje em cinco chaves separadas: `gta:world-state`, `gta.oficios`, `gta.workshop`, `gta.journey`, `gta.visit` ([P04 §10.5](04-missoes.md#105-os-outros-registros)) |

**Correção em relação ao jogo de hoje (sugestão):** guardar o **nome** do passo ao lado do número. Hoje só o número é guardado, e mudar a ordem dos passos muda o sentido de um save.

---

## 6. Entrada (Enhanced Input)

O aplicativo do iPhone só tem toque. Teclado e controle vêm da versão web ([P01 §4.4](01-heroi.md#44-teclado-e-controle)). Os nomes em português seguem os arquivos do editor.

| Ação | Tipo | Teclado e mouse | Controle | Toque | Gatilho |
|---|---|---|---|---|---|
| `IA_Andar` | `Axis2D` | W A S D | manche esquerdo, zona morta 0,17 | manche, raio 56 pt; zona morta 0,08 | contínuo |
| `IA_Correr` | `bool` | Shift | RB ou L3 | manche além de 95% do raio | enquanto segura |
| `IA_Olhar` | `Axis2D` | mouse: 0,120° e 0,086° por ponto | manche direito: 166°/s e 81°/s, zona morta 0,19 | arrastar: 0,385° e 0,275° por ponto | contínuo |
| `IA_Pular` | `bool` | Espaço | botão leste | botão 82 pt | `Started` |
| `IA_Agir` | `bool` | E ou Enter | botão sul | botão 82 pt | `Started` faz; `Completed` solta; segurar 0,38 s com algo na mão arremessa |
| `IA_TrocarAcao` | `bool` | Q | direcional para os lados ou oeste | botão 118 × 44 pt | `Started` |
| `IA_Gestos` | `bool` | G, segurar (sugestão) | LB | botão 60 pt | abre o leque |
| `IA_EscolherGesto` | `Axis2D` | mouse | manche direito | toque no gesto | ao soltar |
| `IA_Objetivo` | `bool` | O (sugestão) | direcional para cima | tocar na faixa | `Started` |
| `IA_Mapa` | `bool` | M (sugestão) | View | tocar no radar | `Started` |
| `IA_Menu` | `bool` | Esc | Menu | botão 44 pt | `Started` |
| `IA_Ritmo` | `bool` | R (sugestão) | não encontrado | botão 4×/1× | alterna, só em viagem longa |
| `IA_Continuar` | `bool` | E ou Espaço | sul | "Continuar" | `Started`, depois de 1,1 s de fala |

Na versão web o controle também abre a bolsa (norte) e a foto (direcional para baixo). O aplicativo não tem essas telas; não criar sem pedido.

| Contexto | Prioridade | Quando | Diferença |
|---|---|---|---|
| `IMC_APe` | 0 | sempre no chão | todas as ações |
| `IMC_Agua` | 1 | nadando | `IA_Pular` vira "Nadar": +178 cm/s por 0,59 s, um a cada 1,02 s |
| `IMC_Barco` | 1 | no leme | `IA_Andar` rema e governa; manche para o lado mais `IA_Pular` salta para a água |
| `IMC_Jumento` | 1 | montado | `IA_Pular` vira "Frear" |
| `IMC_Leque` | 5 | leque aberto | só escolher e fechar |
| `IMC_Tela` | 10 | menu, mapa, fim, começo | navegação; o herói não recebe nada |

Regras que valem para todos:

- O analógico interrompe qualquer comando do corpo que o permita ([seção 4.1](#41-herói)), sempre por uma saída animada.
- **Gesto com o manche fora do zero:** no jogo de hoje, um gesto escolhido com 10% de manche não faz nada e não diz nada. No Unreal, guardar a escolha e começar quando o manche soltar, por até 1 s (sugestão). Num controle isso acontece sempre, porque o manche raramente repousa em zero.
- Depois que o leque ou o menu fecha, ignorar toques em outros botões por 0,5 s (sugestão): um segundo toque rápido hoje abre o mapa.

---

## 7. A ordem de construção

![Onze etapas em ordem, ligadas por uma linha. Cada uma diz o que se joga no fim e o que precisa ser verdade para passar. A etapa 1, uma rua de Cafarnaum, está destacada porque decide se o projeto segue.](../imagens/pranchas/tec-etapas.png)

*As onze etapas da construção. É um plano: nenhuma foi cumprida ainda.*

Regra geral: uma etapa só começa quando a anterior foi aceita. "Aceita" é: os números da tabela medidos, as fotos e o filme feitos **no jogo**, e os quadros da régua de aceitação (`unreal/CRITERIOS.md`, do projeto Unreal, ainda não publicada) marcados. A aprovação de aparência e de movimento é da direção do projeto; um teste automático não a substitui.

Quatro medidas acompanham todas as etapas: tempo de quadro mediano e de 95% (`GTA_TESTE` em `jogar.py` já mede), memória de textura, número de atores acordados, e um filme do mesmo percurso para comparar com a etapa anterior.

### Etapa 0. O chão firme

Trabalho: pôr `Tabelas.h` no módulo e rodar `importar-tabelas.py` pela primeira vez; montar `AObstacleField`; criar os canais; corrigir o sol e as normais ([seção 8.3](#83-a-corrigir-no-que-existe)); trocar as medidas do personagem de teste.

**No fim se joga:** a vila de hoje, com paredes, muros e bancas que seguram.

| Aceite | Número |
|---|---|
| Tabelas importadas | 23, com as quantidades da [seção 5](#5-as-tabelas-de-dados) |
| Conferência de lugares | caixas, portas e bancas sobre as malhas, em fotos de 10 lugares, erro menor que 2 cm |
| Começo do jogo | X −910, Y 3510, em pé sobre o chão |
| Degrau | sobe 26 cm, não sobe 27 |
| Sol às 16,12 h | Pitch −35,25, Yaw 15,25 |

### Etapa 1. Uma rua de Cafarnaum: o herói, a câmera e dez pessoas

É a etapa que decide o projeto. Lugar: 60 m em volta do começo, na Rua do lago. Ali há 43 bancas, 48 portas, 226 objetos, 22 toldos e 1.988 caixas de obstáculo.

![Planta ampliada da rua da etapa 1. O herói está no centro, com a câmera atrás dele, olhando para o sul. Dez moradores aparecem com seus números, entre casas, bancas de pão e peixe e árvores. Ao lado, a lista dos dez com a distância de cada um.](../imagens/pranchas/mapa-rua-etapa-1.png)

*A rua da etapa 1: onde ficam o herói, a câmera e os dez moradores.*

Dez pessoas de `DT_Moradores`, todas a menos de 11 m do começo (as distâncias são conta feita aqui):

| Linha | Figura | Motivo | Distância | O que prova |
|---|---|---|---|---|
| `morador_0` | forneira | vendedora, banca 0 | 7,2 m | banca e olhar |
| `morador_169` | estivador | vendedor, banca 333 | 6,2 m | banca |
| `morador_6196` | tecela | compradora | 3,3 m | parada, olha a banca |
| `morador_1191` | anciao | comprador | 3,9 m | andar de idoso |
| `morador_6198` | hortela | compradora, com figos | 7,6 m | carga na cabeça ou no braço, rota de 2 pontos |
| `morador_6199` | pastor | conversa com 6200 | 4,2 m | par |
| `morador_6200` | estivador | conversa com 6199 | 5,1 m | par; mesma figura do 169 com outra cor |
| `morador_2315` | matriarca | vizinha | 6,5 m | rota de 4 pontos |
| `morador_2257` | viajante | vizinho | 8,8 m | rota de 3 pontos |
| `morador_2132` | oleiro | viajante, com pão | 10,1 m | rota longa, carga |

Trabalho: `AHeroCharacter`, `UHeroMovementComponent`, `UHeroCameraArm`, `AHeroController`, `UHeroStateComponent` com um só comando de cada vez, `ABP_Heroi` com o Blend Space, `CR_Heroi` com pés e limite da postura, `AResident` com State Tree mínima (rota, parar, olhar, dar passagem), passos com som e poeira. A roupa é a dos clipes. Em paralelo, na ponte: gravar os clipes que faltam ([seção 2.3 B](#b-animação-do-corpo)). Quando chegarem, entra o Motion Matching; quando a malha da túnica estiver separada, entra o Chaos Cloth.

**No fim se joga:** andar, correr, parar, virar e pular nessa rua, contornar bancas, abrir uma porta, passar entre as pessoas. Sem missão, sem menu.

| Aceite | Número | Critério de `CRITERIOS.md` |
|---|---|---|
| Velocidades | 1,45 ± 0,02 com 80% do manche; 1,9; 4,6 m/s | Movimento |
| Arranque e parada | tabela da [seção 2.3 A](#a-corpo-do-herói-e-chão), ± 10% | Movimento |
| Pé apoiado | desliza menos de 1,5 cm andando e 2,5 cm correndo | Movimento |
| Mesmo movimento a 30, 60 e 120 quadros/s | diferença menor que 1 cm em 10 s | Movimento |
| Rumo 0, 90, 180, 270 | a malha olha para −Y, +X, +Y, −X | — |
| Parado, andar, correr, começar, parar, virar | seis clipes separados e com nome | Movimento |
| Postura | de lado, em todos os clipes, sem tronco curvado | Movimento |
| Rosto, cabelo, dobras, costuras | frente, lado, costas e três quartos, em movimento, no jogo | Personagem |
| Câmera | nunca fora da imagem por mais de 0,7 s, nas 23 bancas a até 40 m e sob os toldos | — |
| Pessoas | nenhuma atravessa outra, banca ou parede em 10 min; ele nunca fica preso | — |
| Poeira e som do passo | no mesmo quadro do contato; o efeito fica onde nasceu | Efeitos |
| Quadro no PC, 1080p | mediana até 16,6 ms, 95% até 20 ms (sugestão) | — |
| **Filme de 20 s ao lado do vídeo de referência, de 22 s** | **aprovação da direção do projeto** | Movimento |

Se o filme for recusado, a etapa 2 não começa.

### Etapa 1b. A mesma rua num iPhone

Fazer cedo, porque muda decisões. Só um Mac monta o pacote do iPhone; não contar com serviço pago de montagem.

| Aceite | Número |
|---|---|
| Abre e anda no aparelho | sim ou não, com o modelo escrito |
| Quadro, memória e calor em 10 min | medidos e anotados; a meta é 60 quadros/s no nível Alto e 30 no Essencial |
| Caminho de desenho escolhido | móvel comum, SM5 ou SM6, com a razão |
| Roupa | Chaos Cloth ou a reserva, com o custo de cada um |

### Etapa 2. Coisas que se pegam, rolam e quebram

`ALooseObject`, `UObjectSubsystem`, `UCarryComponent`, `ABreakableObject`, `UInteractionComponent` completo.

**No fim se joga:** a feira: pegar um pão, chutar um cesto, arremessar uma pedra, quebrar um jarro.

| Aceite | Número |
|---|---|
| Mão | até 5,0 kg; ânfora e banca só balançam |
| Jarro chutado | corre cerca de 2,9 m |
| Jarro solto de 0,60 m / 0,65 m | inteiro / quebrado |
| 3.600 arremessos | nenhum objeto atravessa o chão |
| Cesto entre as pernas | ele sempre sai andando |
| Quebra | pedaços grandes com menores dentro; interior visível (`CRITERIOS.md`, Mundo e missão) |
| 96 corpos acordados | dentro do quadro |

### Etapa 3. Os seis gestos e a rua que responde

`UGestureComponent`, as seis regras, `AListenerCircle`, `UMemorySubsystem`, legenda com as duas etiquetas, `DT_FalasDosGestos`.

**No fim se joga:** ensinar na feira, em X −360, Y 7700, abençoar alguém, repartir o pão, chamar uma pessoa e andar com ela.

| Aceite | Número |
|---|---|
| Tempos | tabela da [seção 2.3 G](#g-gestos), ± 1 quadro |
| Ouvintes | até 16 no nível Máximo; primeira fila, a menos de 2,75 m, sentada |
| Acompanhantes | até 3, soltos aos 95 s, a 75 m ou a 17 m dele |
| Corredor de 1,1 m com companheiro | até 3,7 s |
| Recusas | cada uma provocada e lida |
| Versículos | iguais a `DT_Versiculos`, todos mostrados, mesmo com fala de missão no meio |
| Postura | ereto, de lado, nos seis |
| Pão | preso à mão de cada figura, sem flutuar |

### Etapa 4. O dia, o tempo e a vila cheia

`ADayCycle`, `AWeatherDirector`, `UCrowdSubsystem` completo, `ST_DiaDoMorador`, portas, lâmpadas, som da vila.

**No fim se joga:** um dia inteiro em Cafarnaum, da madrugada à noite, com chuva.

| Aceite | Número |
|---|---|
| Dia completo | 28,5 min |
| Pessoas | 100 ativas em 70 m dentro do quadro no PC; depois 240 em 118 m |
| Ninguém aparece nem some à vista | filme das 17 às 21 h: cada pessoa vista entra por uma porta |
| Vento, chuva, molhado | firme nos primeiros 300 s; molha em 24 s de temporal ou 44 s de chuva comum; seca em 142 s com céu limpo e mais devagar com nuvem ([`Weather/Climate.swift:86`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Weather/Climate.swift#L86)) |
| Som | 8 vozes; fala baixa o mundo a 34% |

### Etapa 5. O lago

`ALake`, `UGalileeWaves`, `ABoat`, nado, borda, cais.

**No fim se joga:** entrar na água, nadar, subir num barco, remar, içar vela, atracar.

| Aceite | Número |
|---|---|
| Superfície | Z 0 ± 4,5 cm com brisa; ± 18 cm no temporal |
| Nada / anda | a partir de 96 cm / abaixo de 83 cm |
| Barco | calado 36,5 ± 2 cm; 2,9, 3,7 e −2,2 m/s |
| Sair da água | o jogo de hoje testa 407 partidas da água, com 353 chegadas em terra e 54 num barco, nenhuma presa; aqui, repetir ao menos 40 (sugestão) |
| Ondas | filme ao lado do jogo de hoje, com a diferença de velocidade explicada à direção do projeto |

### Etapa 6. Interface, save e a primeira missão

Telas da [seção 3.9](#39-telas), `USaveSubsystem`, `UMissionSubsystem`, `UMissionRunner`, os tipos de passo, e `mc-sinagoga` (começa em X −2750, Y 18950, rumo 282).

**No fim se joga:** a primeira missão em dados, do começo ao fim, com sair no meio e voltar.

| Aceite | Número |
|---|---|
| Passos | os 10 de `mc-sinagoga` terminam pelo mesmo motivo e número de [P04 §6.1](04-missoes.md#61-mc-sinagoga--o-sábado-na-sinagoga) |
| Sair e voltar | em cada um dos 10, a mesma cena |
| Limite | `alcancar` falha aos 38 s e recomeça |
| Hora | uma missão começada às 16 h termina com a mesma luz |
| Etiquetas | nenhuma fala sem uma das duas |
| Save | desligar no meio da escrita não perde o jogo |
| Letra | contraste de pelo menos 4,5:1; nenhum texto cortado em 16:9, 2,17:1 e em pé |

### Etapa 7. As outras missões, as curas, a primeira jornada

`mc-pescadores`, depois as 15 restantes na ordem dos dados, `UMercySubsystem`, os quatro discípulos, as 12 posturas de cena e os clipes de cura.

**No fim se joga:** o Evangelho de Marcos do jogo de hoje, por inteiro.

| Aceite | Número |
|---|---|
| Missões | 17 de ponta a ponta, jogadas à mão, cada uma com filme |
| Passos | 148 com "sair e voltar" automático |
| Curas | um encontro de cada uma das 8 aflições, do chamado à vida depois |
| Discípulos | dez minutos de rua sem nenhum preso ou atravessado |

Antes de começar, reabrir a pergunta da [seção 2.4](#24-gtabridge-o-que-ainda-vale-a-pena) sobre a DLL só de regras, com o custo real da primeira cena na mão.

### Etapa 8. A região, o jumento, as outras cidades

World Partition da região (30.720 m), as cópias `r` da região, estradas, onze cidades, quatro portos, `ADonkey`, viagem 4×.

**No fim se joga:** ir de Cafarnaum a Magdala a pé, a jumento ou de barco.

| Aceite | Número |
|---|---|
| Carregar enquanto anda | nenhum quadro acima de 50 ms a 4,6 m/s (sugestão) |
| Jumento | 1,8 e 4,0 m/s; montar em 2,16 s; descer dos dois lados e no lugar apertado |
| Fim da região exportada | resolvido pela direção do projeto ([seção 10.1](#101-o-que-só-a-direção-do-projeto-decide)); nenhuma parede sem forma, como no jogo de hoje |

### Etapa 9. Abertura, Templo, menu inteiro, acabamento

Filme de abertura (55,7 s, arquivo privado), descida do céu (11,6 s, de 380 m), Templo como mapa à parte, seis abas do menu, créditos.

**No fim se joga:** o jogo de hoje, inteiro. Aceite: a lista de `CRITERIOS.md` toda marcada, os créditos da [seção 9.2](#92-licenças) na tela, e a aprovação da direção do projeto.

---

## 8. O que o Unreal já tem

Existe um projeto Unreal de teste, ainda não publicado. Ele começou antes desta planta e serve para olhar a vila e o andar dentro do motor. **Esta seção é um retrato da cópia lida na manhã de 28/12/2026.** O projeto muda depressa: hoje ele pode ter mais do que está aqui. Naquela cópia, das classes da [seção 3](#3-as-classes), só `APlacings` já existia.

### 8.1 Estado do projeto Unreal, ainda não publicado

Quem escreve esse projeto já o compilou e abriu; quem escreveu esta planta só leu o código. "Roda", neste quadro, é o que o registro do projeto diz.

| Peça | O que faz | Estado |
|---|---|---|
| `GrandTestament.uproject` | 5.9, dois módulos (`GrandTestament`, `GrandTestamentShaders`), plugins de edição | compila, segundo o registro do projeto |
| `APlacings` | lê `v-lugares.bin` e põe as cópias em ISM, sem colisão | pronto para a vila; `r` (região) não posto |
| `importar.py` | texturas, materiais, malhas, figuras | roda |
| `importar-movimento.py` | 51 clipes, com conferência de 0,1 cm por osso | roda |
| `mapa.py` | monta `Cafarnaum`: chão, casas, cópias, água, céu | roda |
| `filme.py`, `jogar.py`, `jogar.cmd` | filme e passeio com o personagem do modelo do motor | roda; o mapa muda só na memória |
| Materiais | `M_Chao`, `M_Casa`, `M_Cenario`, `M_Folha`, `M_Corpo`, `M_Lago` | faltam tintas das pessoas, molhado, panos, noite |
| `GTAExport` | conta, figuras, movimento, chão, casas, cenário, região | rodou inteiro com o motor de `b6f3773`: 51 clipes passam |
| `GTABridge` | `gta_ready` | esboço |
| Tabelas | 23 arquivos e `Tabelas.h` | escritas; nunca importadas como Data Tables |
| `mundo/`, `gestos/` | obstáculos, copas, portas, objetos, peças, toldos, bancas, moradores; seis gestos | gravados; fora do projeto na cópia lida |

### 8.2 O que vem a seguir, para quem escreve o C++

1. `Tabelas.h` no módulo, `importar-tabelas.py` rodado, `AObstacleField` com `DT_Obstaculos`: andar, câmera, navegação e objetos dependem disto.
2. `AHeroCharacter` com `UHeroMovementComponent`, no lugar do Blueprint do modelo do motor.
3. `UHeroCameraArm`.
4. Na ponte: os clipes de sair, parar, frear, virar, curva e pulo.
5. Dez `AResident` com State Tree, no lugar das pessoas movidas por script.
6. **As cópias de móveis soltos aparecem duas vezes** se `APlacings` continuar pondo cestos e jarros que `DT_PecasSoltas` também põe: tirar de `APlacings` o que está em `DT_PecasSoltas`.

### 8.3 A corrigir no que existe

| Onde | Hoje | Certo | Fonte |
|---|---|---|---|
| `mapa.py:146`, sol | Pitch −34, Yaw −128 | Pitch −35,25, Yaw 15,25 para a hora filmada, 16,12 | [P06 §3.2](06-imagem.md#32-as-horas) |
| `importar.py:65-69`, normais | sete materiais de cenário virados errado (v10, v15, v27, v53, r0, r5, r14) | virar só quando `forca[1]` é negativo | P06 |
| `jogar.py`, luz do céu × 2,2 | remendo para exposição fixa | olho que se adapta ([P06 §7.2](06-imagem.md#72-o-olho)) | P06 |
| `jogar.py`, andar 165 | — | 145 e 190 | [P01 §5.3](01-heroi.md#53-velocidades-e-forças-com-peso-gameweightswift) |
| `jogar.py`, meia altura 92, degrau 40 | — | 89 e 26 | [P01 §5.1](01-heroi.md#51-medidas-do-corpo) |
| `jogar.py`, braço 360, atraso 12, campo 72° | — | 255, sem atraso, 81,9° em 16:9 | [P01 §9](01-heroi.md#9-a-câmera) |
| `jogar.py`, acelera 700, freia 900, gira 420°/s | — | 440/620, 367 a 540, 252 a 183°/s | [P01 §5.3](01-heroi.md#53-velocidades-e-forças-com-peso-gameweightswift) |
| Lago | plano parado, 9 ondas na normal | superfície que se move, a mesma para barco e nado | [P02 §17](02-mundo.md#17-água-e-lago) |
| `importar.py:331`, `mapa.py:126` | sem colisão | `DT_Obstaculos` | [P02 §14](02-mundo.md#14-colisão) |

### 8.4 Ruim no jogo de hoje: não copiar

| O quê | Por quê | No Unreal |
|---|---|---|
| Queda do quadril ao pousar na corrida, até 5 cm num quadro | [`Hero/FootPlacement.swift:744-750`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Hero/FootPlacement.swift#L744-L750); está gravada em `heroi_correr` | suavizar só o quadril e refazer as pernas; não somar outra queda |
| Sumir com pés e canelas de quem está sentado | a túnica fica com um buraco por onde se vê o chão | túnica fechada na pose sentada |
| Descida e subida de `heroi_sentar` | desliza como elevador, sem mão nem joelho no chão | usar só a pose sentada; clipe novo para descer e subir |
| Pão com deslocamento fixo | flutua ao lado da mão de algumas figuras | soquete por figura |
| Versículo que some quando entra fala de missão | a lição segue e conta como dita; de sete versículos o jogador viu um | a lição espera |
| Lição que conta como dada ao começar | parar aos 0,1 s já troca a parábola pela explicação | contar no último versículo |
| Ouvintes dispensados no cais após 14 s | pergunta em que piso ele está | perguntar se podem chegar e vê-lo |
| Lembrança gravada só no fim do gesto | fechar o jogo gasta o pão e ninguém lembra | gravar no primeiro pedaço entregue |
| Mola de câmera que só encurta | ele some | regra de desvio |
| Túnica só por juntas | recusada pela direção do projeto | Chaos Cloth |
| Recuperação que muda Jesus de lugar: "Voltar a lugar seguro" ([`App/MenuView.swift:138`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/MenuView.swift#L138)) e "O caminho mudou. Você voltou à praça" ([`Game/Wayfaring.swift:234`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/Wayfaring.swift#L234)) | contraria "nenhum teleporte" | não refazer antes da decisão da direção do projeto |
| Sombra de contato desenhada e reflexo pintado nas fachadas | truques do desenhista de hoje | Lumen e sombras do motor |
| Ícones e letras da Apple | licença só para aparelhos dela | três famílias livres e ícones próprios |
| Pessoas que giram no lugar sem levantar os pés | 90° em 0,6 s | clipe de virar |

---

## 9. Riscos

### 9.1 iPhone

Nada foi medido em aparelho, nem no jogo de hoje. Estes são os limites conhecidos e o que fazer com cada um.

| Risco | Fato | Resposta |
|---|---|---|
| Nanite e Lumen não chegam à maioria dos aparelhos | só declarados para SM6, "Experimental", A17 Pro ou mais novo | malhas com LOD e luz do caminho móvel como **base**; SM6 como extra |
| Triângulos | metas de hoje: 0,8, 1,4 e 2,2 milhões à vista; a praia já passa, com 1,19 milhão sem reflexo no Alto | LOD desde a etapa 1b; reflexo por quadro só no nível Máximo |
| Chamadas de desenho | metas 700, 1.000 e 1.400 | ISM e malhas unidas por quadrado |
| Memória do cenário | 250, 350 e 450 MB | texturas de 512 no Essencial e 1.024 nos outros |
| Pessoas | 40, 100, 156 e 240 ativas; 31 a 35 ossos por corpo | corpo médio além de 10 m |
| Herói | 627 ossos | medir cedo; com Chaos Cloth, os 543 ossos de roupa podem sair |
| Roupa, física, água | custo desconhecido | reservas da [seção 2.3 E](#e-roupa), H e J prontas antes de precisar |
| Tamanho | o pacote de teste de hoje tem 250 MB com os modelos | não encontrado para o Unreal; medir na etapa 1b |
| Montagem | só um Mac monta para iPhone | reservar essa máquina antes da etapa 1b |

### 9.2 Licenças

| Coisa | Licença | Obrigação |
|---|---|---|
| Texto bíblico, Bíblia Livre | CC BY 4.0 BR | crédito no jogo e no cartão inicial |
| Gravações de andar, 100STYLE | CC BY 4.0 | crédito |
| 81 gravações curtas da Carnegie Mellon University | uso livre, com o agradecimento pedido por ela ([`ios/TERCEIROS.md:26-30`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/TERCEIROS.md#L26-L30)) | o texto do agradecimento, em inglês, na tela de créditos |
| Relevo (SRTM/GMTED2010, ETOPO1) e lugares | blocos públicos; lugares CC BY 4.0 | a atribuição de `cafarnaum.json`, `sources`, segue com o jogo |
| Chão da Poly Haven, fauna e passos | CC0 | nenhuma; citar por cortesia |
| Vozes sintéticas | modelo MIT, dados CC0 | **não aparecem nos créditos de hoje**; citar |
| Jolt Physics | MIT ([`ios/TERCEIROS.md:7`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/TERCEIROS.md#L7)) | sai dos créditos quando o jogo não o usa mais; no Unreal a física é o Chaos |
| Unreal Engine | contrato da Epic | ler o contrato vigente antes de publicar: participação na receita, marca na abertura, conteúdo dos modelos. Não conferido aqui |
| Conteúdo do modelo em terceira pessoa e manequins | da Epic | só para teste no PC; fora do jogo e do repositório |
| Letras e ícones | a escolher | famílias livres com todos os acentos do português |

### 9.3 Modelos privados

- As malhas das pessoas, do herói e o cabelo novo, e o filme `abertura.mp4`, são privados. **Não são MIT nem CC0 e nunca entram no repositório público**, nem como `.glb`, nem como `.uasset`, nem dentro de um `.pak` ou de uma imagem de teste.
- O `unreal/.gitignore` do projeto Unreal já exclui `Content/`, `Binaries/`, `Saved/`, `Intermediate/` e `DerivedDataCache/`. Conferir a lista de arquivos antes de cada envio.
- Os clipes de `gestos/` e as gravações de `mundo/` ficam fora do repositório, na pasta de trabalho.
- Não copiar trechos do código do motor para o repositório público; o contrato limita a distribuição dele (conferir o texto vigente).
- Quem recebe o projeto sem os modelos vê lugares vazios, nunca bonecos de formas simples.

### 9.4 Construção

| Risco | Resposta |
|---|---|
| Plugin experimental muda entre versões | ficar no 5.9.0 até a etapa 6; Water atrás de `ALake`, para poder trocar |
| Duas pessoas mexendo no mesmo módulo | cada classe tem um só responsável; avisar antes de tocar em `unreal/` |
| Tabelas geradas divergirem do jogo do iPhone | gerar de novo a cada junção de ramo; comparar quantidades da [seção 5](#5-as-tabelas-de-dados) |
| `DT_Moradores` de 157 MB em JSON | partir por cidade ou quadrado |
| Relógio e quadro: resultado muda com a taxa de quadros | provar a 30, 60 e 120 desde a etapa 1 |
| O editor pesa no computador do projeto | uma janela por vez; montar mapas por script |
| "Parece pronto" sem prova | nada é marcado em `CRITERIOS.md` sem filme ou número ao lado |

---

## 10. Decisões em aberto e lacunas

### 10.1 O que só a direção do projeto decide

1. **Fim do mundo no Unreal.** No jogo de hoje não há borda: o aplicativo carrega `mundo.bin` ([`App/SceneAssets.swift:204`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/SceneAssets.swift#L204)), o relevo continua como espelho de si mesmo e o corpo só é recusado além de 1.000.000 m ([`Terrain.swift:119-130`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Terrain.swift#L119-L130)). O limite de 60 m (`margin`) só vale num mapa sem essa terra em volta. A exportação da região tem 30.720 m; falta decidir o que vem depois dela: continuar o terreno espelhado, relevo que sobe, ou caminho que faz a volta. Uma parede sem forma não é opção.
2. **"Voltar a lugar seguro"**, o retorno à praça quando o lugar guardado deixou de existir, e a primeira passagem, que abre no começo quando o lugar guardado não serve mais ([`GameSimulation.swift:354-361`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/GameSimulation.swift#L354-L361)).
3. **Jogar uma missão pela lista** leva Jesus ao lugar dela. É escolha do jogador, não socorro; ainda assim é deslocamento imediato.
4. **Velocidade das ondas** do plugin Water, mais rápidas que as de hoje.
5. **As sombras nos atormentados** (fios escuros no corpo, que somem na cura), diante da regra de não haver efeito mágico (P04).
6. **Cabelo novo**, que ainda não foi avaliado dentro do jogo.
7. **Caixote e cesto que quebram:** a régua de aceitação pede; o jogo de hoje só quebra barro.

### 10.2 O que não pôde ser conferido

- Custo de quadro, memória e calor de qualquer sistema do Unreal, no PC e no iPhone.
- Se Chaos Cloth, Water, Motion Matching, Control Rig e Geometry Collection rodam bem no iPhone. Os arquivos dos plugins não os excluem (exceto o deformador do Groom), e isso é tudo o que se sabe.
- Se as sombras virtuais e o TSR valem no caminho móvel escolhido.
- Se os corpos do plugin Water ligam sozinhos o modo Swimming do CharacterMovement.
- Se o Chaos deixa objetos atravessarem os triângulos de 12 m do chão.
- Se `importar-tabelas.py` funciona no editor e se o Unreal mantém a ordem dos triângulos do herói.
- Os termos atuais do contrato do motor.

### 10.3 O que o código não diz ou está inacabado

- Os clipes de sair, parar, frear, virar, curva, pulo, nado, sela, banco, cama, escada, carregar e das curas não foram exportados. Também não: 12 posturas e 28 modos de braço das pessoas de cena, trote do jumento, moradores sentados.
- A malha do herói é uma só peça: túnica e manto precisam ser separados para o Chaos Cloth.
- Os gestos gravados não trazem o pano da roupa.
- A primeira jornada, o Templo, as falas da rua, dos gestos e das 34 curas não estão em tabela.
- Só galinha e jumento têm malha. Peixe, ovelha, cabra e pássaro: não encontrados como corpo.
- A boca de Jesus só se move em Marcos 1:17 e no Templo; nas outras falas e no gesto de ensinar, não ([P01 §5.4](01-heroi.md#54-o-corpo-desenhado)).
- Voz gravada das missões, música durante o jogo, som próprio da noite e vibração do aparelho: não encontrados.
- Dano ou morte por queda: não encontrados, e não devem ser criados.
- Texto: só português do Brasil. Há um erro de escrita em Marcos 1:22 no arquivo de textos ("temautoridade", P04): a falha já vem do arquivo da Bíblia Livre, e o jogo de hoje decidiu não corrigir a fonte e citar só até antes dela ([`ios/tools/gerar-missoes.py:12`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/tools/gerar-missoes.py#L12)). No Unreal, o mesmo: nunca mostrar 1:22 inteiro.
- Contagem de pessoas: 17.174 no diário do jogo, 17.261 no gravador. Usar a do gravador, que é a das tabelas.
- Dois limites parecidos: os ouvintes são 6, 9, 12 e 16 por nível ([`Game/StreetCircle.swift:8`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/StreetCircle.swift#L8)); as testemunhas de uma oração são 5, 7, 9 e 12 ([`Game/FreeGestures.swift:46`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/FreeGestures.swift#L46)).
- **Depois da base desta planta, no ramo `claude/ios-nativo-swift-250a68`, até `5d18535`:** Sentar-se saiu do leque, que ficou com cinco gestos (`FreeGesture.offered`), porque a túnica abre buracos sobre as canelas; as legendas passaram para cima do leque aberto, com letras menores para versículo longo, e a fonte ("Bíblia Livre · referência") nunca some. Fazer o leque do Unreal já assim: cinco gestos até a túnica fechar, seis depois.

### 10.4 Arquivos do motor que nenhuma parte citava

Esta lista é só para quem constrói. "Motor", aqui, é o do jogo de hoje. Dos 399 arquivos Swift e Metal do motor e do app, 86 não apareciam pelo nome em nenhuma das sete partes. Quatro sistemas estavam mesmo ausentes e foram descritos: peso do corpo e rosto ([P01 §5.4](01-heroi.md#54-o-corpo-desenhado)), cesto de junco e leme emprestado ([P03 §17](03-gente.md#17-outros-grupos-pescadores-nos-barcos-portos-e-o-pátio-do-templo)). Os outros são partes de sistemas já descritos. A coluna da direita é **sugestão**.

| Arquivos | O que fazem no jogo | No Unreal |
|---|---|---|
| `Hero/DomesticPose`, `HandworkPose`, `HeavePose`, `MotionPose`, `PettingPose`, `PolitePose`, `SkippingPose`, `SleepPose`, `StoopPose`, `WaterPose`, `WellPose` | poses calculadas do corpo: casa, ofício e remos, virar mesa, pulo e mureta, carinho, cortesia na rua, pedra quicada, cama, curvado na rede, nado, poço | cada uma vira um clipe ou um Control Rig; nenhuma existe como clipe |
| `Hero/GoalBody`, `StandingFigure`, `Well/WellHands`, `Fauna/Frame3` | contas que levam a mão a um ponto | IK do motor |
| `Fauna/ApproachWalk`, `Well/WellApproach`, `WellPath`, `WalkInStep` | os últimos passos até o jumento ou o poço, e andar atrás de um vizinho nas pegadas dele; desistem em 8 s, ou preso por 0,4 s ([`ApproachWalk.swift:26`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/ApproachWalk.swift#L26), [`:40`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Fauna/ApproachWalk.swift#L40)) | navegação com alvo, sem levar o herói pelo ar |
| `Galilee/PassingPath`, `PlainMove` | o andar automático dá a volta em quem está parado na estrada | desvio da navegação |
| `Walk/Seam`, `WalkFit`, `Gait` | passagem de uma gravação para outra sem mistura; ajuste da gravação a outro corpo; cadência | Inertialization e IK Retargeter |
| `Boats/SkiffGuard` | o barco do jogador, quando navega sozinho, afasta barcos soltos; nunca através de um cais e nunca um barco com gente trabalhando | regra do piloto automático |
| `Boats/LakeChart` | por onde um casco pode ir: fundo mínimo de 0,74 m, marcas em `(21,4; 775)` e `(−2300; 4420)` ([`:21`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Boats/LakeChart.swift#L21)) | malha de navegação da água |
| `Boats/PierTools`, `HelmRig` | varejão de 3,37 m que empurra os barcos 0, 1 e 2 para fora do cais; remos, cana do leme e escota | peças com soquete na mão |
| `Boats/BoatScene`, `Shipwright`, `App/HullView` | barcos, amarras e a corda do cais que baixa até 0,665 m para deixar embarcar; a forma do casco de tábuas | malhas exportadas; cordas com Cable |
| `Calling/CallingStage`, `Episodes/Stage/Errand`, `Seating`, `BreadInHands`, `BodyMarks` | lugar do chamado; mandar um discípulo a um ponto; sentar em banco e levantar para a frente; pão de raio 0,094 m que se parte em dois; marcas da doença no material | ajudantes do ator de cena |
| `Episodes/FieldOfTheSower`, `TombsOfTheEast` | o campo de quatro terras e os três sepulcros em `(6504,5; 7227 a 7252)` ficam no mundo para todos, antes e depois da missão; depois da missão a semente brota de modo diferente em cada terra | sempre no mapa, não só durante a missão |
| `Homes/RoofHatch` | o buraco no telhado do paralítico: luz entra por ele; depois fica remendado, com barro novo | três malhas do mesmo telhado: inteiro, aberto, remendado |
| `Homes/Mason`, `Works`, `HouseWalls`, `NearThings`, `Fair/Households`, `Plantings`, `ShoreWalk` | pedra, barro e madeira das casas; cais e torre de Magdala, muro inacabado de Tiberíades; o que cada família deixa na porta; culturas; as coisas do caminho da praia até o barco de Zebedeu | vêm em `vila.json` e nas malhas da ponte; só as plantas precisam de desenho novo |
| `Shore/Inland`, `TroddenGround`, `Galilee/ReliefTexels`, `GalileeScenery` | distância até a água, chão gasto pelos pés, altura para os materiais, leitura da região | máscaras do material do chão |
| `Shore/ShoreScene`, `Game/Steps`, `Well/WellPicture`, `WellWater`, `App/WellView`, `App/BedView` | espuma e gotas em volta dele, pegadas de quem pisa a até 13 m, água e cordas do poço, cobertor da cama | Niagara, decalques, Cable, malha por etapa |
| `Fauna/AnimalLife`, `AnimalGround`, `AnimalFigures`, `AnimalFoodShapes` | ordem do quadro dos animais, onde podem pisar, grão no chão e bacia de água | ator do animal |
| `Crafts/Debris`, `BasketMesh`, `Temple/TempleScene` | cacos que caem e ficam; cesto de pão ou figos de quem carrega; peças móveis do Templo | Geometry Collection; malhas |
| `Hero/RobeLining`, `SurfaceNormals`, `SkinnedModel` | consertos da malha ao abrir: forro da túnica preso à túnica, normais que faltam, leitura do arquivo | as malhas da ponte saem de `SkinnedModel`, já consertadas |
| `View/Veil`, `Bulk`, `MeshParts`, `ShadowMesh`, `Pictures/BlockPacker`, `App/Sieve`, `SceneryPainter`, `Village`, `HouseView`, `RegionView` | economia de desenho e de memória | não refazer: Nanite, corte por oclusão e streaming |
| `Gunzip`, `Matrix`, `Uptime`, `FirstResult`, `App/Phone`, `Thumbs` | base do programa; medidas do aparelho; o que os dois polegares movem, igual na Galileia e no Templo | não refazer |

Nesta tabela, os números foram lidos no código; o destino no Unreal não foi experimentado.

---

[← Planta para Unreal](../README.md) · [Próxima: 01 · O herói, os controles e a câmera →](01-heroi.md)
