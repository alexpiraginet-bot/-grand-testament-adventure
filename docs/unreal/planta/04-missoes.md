[← Planta para Unreal](../README.md)

# 04 · As missões e a história

O jogo tem 18 missões: 17 seguem o Evangelho de Marcos, e a última é a cena do Templo, em Mateus. Esta parte decide como levá-las ao Unreal: em que formato elas estão escritas, que regras as fazem andar, o que cada uma deixa no mundo e o que fica salvo. Ela serve a quem vai programar as regras e a quem vai montar as cenas. Se você só quer saber o que acontece em cada missão, vá direto à [seção 6](#6-as-16-missões-em-dados-passo-a-passo). As palavras que você não conhecer estão no [glossário](../glossario.md).

> **Isto é um plano.** Nenhuma etapa dele foi cumprida no Unreal ainda. Os números desta parte vêm do jogo em Swift, que existe e roda no simulador; ele ainda não rodou num iPhone físico. Ninguém sabe quanto isto custa num iPhone.

**De onde vêm os números.** Esta parte foi escrita lendo o código do jogo em Swift no commit público `b6f3773`, do ramo `claude/ios-nativo-swift-250a68`. Quando um documento e o código discordam, vale o código.

**Como ler as fontes.** Um caminho sem pasta inicial parte de `ios/GTACore/Sources/GTACore/`. `App/` é `ios/App/`. `src/` e `public/` são da versão web, na raiz do repositório, e o jogo de hoje ainda lê dados dali. `arquivo:linha` é o lugar no commit acima; `:linha` sozinho é outra linha do arquivo citado antes. O que começa por `unreal/`, e os arquivos `mapa.py`, `jogar.py`, `importar.py` e `Placings.cpp`, são do projeto Unreal, ainda não publicado: a citação diz de onde a informação veio, mas o arquivo ainda não pode ser aberto. "Não encontrado" quer dizer que a leitura do código não achou a informação. "Sugestão" marca uma ideia para o Unreal que ninguém testou.

<details>
<summary><b>Conteúdo desta parte</b> (toque para abrir)</summary>

1. [Regras fixas e conversão para o Unreal](#1-regras-fixas-e-conversão-para-o-unreal)
   - [1.1 Regras do projeto que valem nesta parte](#11-regras-do-projeto-que-valem-nesta-parte)
   - [1.2 Conversão de lugares e ângulos](#12-conversão-de-lugares-e-ângulos)
2. [A lista das 18 missões](#2-a-lista-das-18-missões)
3. [O formato dos arquivos em `ios/Dados/missoes`](#3-o-formato-dos-arquivos-em-iosdadosmissoes)
   - [3.1 O roteiro](#31-o-roteiro)
   - [3.2 Um passo](#32-um-passo)
   - [3.3 Os tipos de passo](#33-os-tipos-de-passo)
   - [3.4 Uma marca](#34-uma-marca)
   - [3.5 Gestos, alcances e partes do corpo](#35-gestos-alcances-e-partes-do-corpo)
   - [3.6 Uma fala e o arquivo de textos](#36-uma-fala-e-o-arquivo-de-textos)
   - [3.7 O que torna um roteiro inválido](#37-o-que-torna-um-roteiro-inválido)
4. [A máquina que executa as missões](#4-a-máquina-que-executa-as-missões)
   - [4.1 As peças](#41-as-peças)
   - [4.2 Estados](#42-estados)
   - [4.3 Abrir, começar um passo, encerrar](#43-abrir-começar-um-passo-encerrar)
   - [4.4 Falas](#44-falas)
   - [4.5 Os ganchos do código da cena](#45-os-ganchos-do-código-da-cena)
   - [4.6 Como uma missão começa](#46-como-uma-missão-começa)
5. [Interrupção, noite, fim da luz, limite de tempo e salvar no meio](#5-interrupção-noite-fim-da-luz-limite-de-tempo-e-salvar-no-meio)
   - [5.1 Interrupção](#51-interrupção)
   - [5.2 Limite de tempo](#52-limite-de-tempo)
   - [5.3 A hora do dia](#53-a-hora-do-dia)
   - [5.4 Dormir no meio de uma missão](#54-dormir-no-meio-de-uma-missão)
   - [5.5 Quem fica, de noite](#55-quem-fica-de-noite)
   - [5.6 Salvar no meio](#56-salvar-no-meio)
6. [As 16 missões em dados, passo a passo](#6-as-16-missões-em-dados-passo-a-passo)
   - [6.1 `mc-sinagoga` — O sábado na sinagoga](#61-mc-sinagoga--o-sábado-na-sinagoga)
   - [6.2 `mc-sogra` — A cidade à porta](#62-mc-sogra--a-cidade-à-porta)
   - [6.3 `mc-deserto` — Ainda escuro](#63-mc-deserto--ainda-escuro)
   - [6.4 `mc-leproso` — Se quiseres](#64-mc-leproso--se-quiseres)
   - [6.5 `mc-telhado` — Pelo telhado](#65-mc-telhado--pelo-telhado)
   - [6.6 `mc-levi` — A mesa de Levi](#66-mc-levi--a-mesa-de-levi)
   - [6.7 `mc-mao` — A mão que ele escondia](#67-mc-mao--a-mão-que-ele-escondia)
   - [6.8 `mc-monte` — Os doze](#68-mc-monte--os-doze)
   - [6.9 `mc-semeador` — O semeador na praia](#69-mc-semeador--o-semeador-na-praia)
   - [6.10 `mc-tempestade` — A travessia da tarde](#610-mc-tempestade--a-travessia-da-tarde)
   - [6.11 `mc-sepulcros` — O homem que ninguém segurava](#611-mc-sepulcros--o-homem-que-ninguém-segurava)
   - [6.12 `mc-manto` — A mão na roupa](#612-mc-manto--a-mão-na-roupa)
   - [6.13 `mc-paes` — Grama verde](#613-mc-paes--grama-verde)
   - [6.14 `mc-sobre-o-mar` — Contra o vento](#614-mc-sobre-o-mar--contra-o-vento)
   - [6.15 `mc-decapolis` — Abre-te](#615-mc-decapolis--abre-te)
   - [6.16 `mc-betsaida` — Pela mão, para fora da aldeia](#616-mc-betsaida--pela-mão-para-fora-da-aldeia)
7. [A abertura, a primeira passagem e o que vem logo depois](#7-a-abertura-a-primeira-passagem-e-o-que-vem-logo-depois)
   - [7.1 O filme e a descida do céu](#71-o-filme-e-a-descida-do-céu)
   - [7.2 `mc-pescadores` — Pescadores de gente, Marcos 1:16–20](#72-mc-pescadores--pescadores-de-gente-marcos-11620)
   - [7.3 Logo depois: a volta, o ensino e a região](#73-logo-depois-a-volta-o-ensino-e-a-região)
8. [O Templo](#8-o-templo)
   - [8.1 O que é](#81-o-que-é)
   - [8.2 Passos](#82-passos)
   - [8.3 O pátio e as pessoas](#83-o-pátio-e-as-pessoas)
   - [8.4 Fim e saída](#84-fim-e-saída)
9. [Diário, cronologia, recompensas e progresso](#9-diário-cronologia-recompensas-e-progresso)
   - [9.1 O diário](#91-o-diário)
   - [9.2 A página das missões](#92-a-página-das-missões)
   - [9.3 O painel durante o jogo](#93-o-painel-durante-o-jogo)
   - [9.4 A cronologia](#94-a-cronologia)
   - [9.5 Recompensas](#95-recompensas)
   - [9.6 Os ofícios](#96-os-ofícios)
   - [9.7 O que conta como progresso](#97-o-que-conta-como-progresso)
10. [O save e os outros registros](#10-o-save-e-os-outros-registros)
    - [10.1 O save principal](#101-o-save-principal)
    - [10.2 Quando se escreve](#102-quando-se-escreve)
    - [10.3 O que torna um save inválido](#103-o-que-torna-um-save-inválido)
    - [10.4 O registro das missões](#104-o-registro-das-missões)
    - [10.5 Os outros registros](#105-os-outros-registros)
    - [10.6 Começar de novo](#106-começar-de-novo)
11. [O que já existe para o Unreal e o que falta](#11-o-que-já-existe-para-o-unreal-e-o-que-falta)
    - [11.1 As tabelas](#111-as-tabelas)
    - [11.2 O que as tabelas não cobrem](#112-o-que-as-tabelas-não-cobrem)
    - [11.3 Dois caminhos para a máquina](#113-dois-caminhos-para-a-máquina)
    - [11.4 Ordem de construção (sugestão)](#114-ordem-de-construção-sugestão)
    - [11.5 Provas de que está igual](#115-provas-de-que-está-igual)
12. [Lacunas e incertezas](#12-lacunas-e-incertezas)

</details>

---

## 1. Regras fixas e conversão para o Unreal

### 1.1 Regras do projeto que valem nesta parte

| Regra | Como o jogo de hoje a cumpre |
|---|---|
| Jesus fica sempre ereto, em postura de comando, com um rosto original. | Nenhuma `postura` do roteiro se aplica a ele: os quadros de cena só nomeiam outras pessoas. As mãos dele são os gestos da [seção 3.5](#35-gestos-alcances-e-partes-do-corpo). Nas cenas em que ele senta, ora ou dorme, o tronco continua regido pela parte do herói (`01-heroi.md`). |
| Deus nunca é personagem. | Não há ator, voz nem rótulo para Deus. O leitor de missões recusa uma fala inventada cuja voz seja `jesus`, `ele`, `cristo`, `mestre`, `senhor` ou `deus` ([`Episodes/Episode.swift:47`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/Episode.swift#L47) e [`:72`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/Episode.swift#L72)). |
| Só adultos. | Nenhuma chave de figura dos roteiros é de criança. [`ios/MISSOES.md:42`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/MISSOES.md#L42) manda contar pelo versículo, sem figura, uma passagem que cita crianças. |
| O doente é gente, não susto. | [`ios/MISSOES.md:43`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/MISSOES.md#L43): quem é libertado treme e se encolhe; não há sangue, monstro nem efeito mágico. |
| Citação é literal e leva a etiqueta "Bíblia Livre · referência". | Uma fala com `versiculo` busca o texto no arquivo de textos; um `trecho` precisa estar, letra por letra, dentro do versículo, ou a missão inteira é recusada. |
| Fala de autor leva a etiqueta "Narrativa do jogo". | Uma fala com `narrativa` não tem referência, e a tela mostra essa etiqueta. |
| A Bíblia guia e nunca tranca o mundo. | Nenhuma missão exige outra. A lista diz "Jogue na ordem que quiser" ([`App/MissionsView.swift:14-15`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/MissionsView.swift#L14-L15)), e `missionCards` tem o comentário "None is locked" ([`Episodes/MissionList.swift:27`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/MissionList.swift#L27)). |
| Nenhuma barreira invisível. | Nenhum passo cerca o jogador. Sair do lugar da missão não a encerra: ela espera. |
| Nenhum teleporte para resgatar o jogador. | Nenhum passo move o jogador à força. Quatro mudanças de lugar existem fora dos passos: começar ou continuar uma missão pela lista leva Jesus ao lugar dela ([`Episodes/EpisodeDirector.swift:65-71`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodeDirector.swift#L65-L71)); "Voltar a lugar seguro", no menu ([`App/MenuView.swift:135-139`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/MenuView.swift#L135-L139)), leva ao último ponto em terra firme; uma visita cujo lugar guardado não serve mais abre na praça, com "O caminho mudou. Você voltou à praça de Cafarnaum." ([`Game/Wayfaring.swift:228-235`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/Wayfaring.swift#L228-L235)); e a primeira passagem, no mesmo caso, abre no ponto `start` ([`GameSimulation.swift:354-361`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/GameSimulation.swift#L354-L361)). As três últimas contrariam a regra lida ao pé da letra; a decisão é da direção do projeto ([seção 12](#12-lacunas-e-incertezas)). |
| Nenhum humano feito de formas simples como substituto. | Um discípulo sem malha própria não aparece, e ninguém toma o lugar dele. A mesma regra vale para o Unreal: sem a figura certa, a pessoa não entra. |

### 1.2 Conversão de lugares e ângulos

O jogo usa x para leste, z para sul e y para cima, em metros. O rumo 0 aponta para o norte (menos z) e cresce no sentido horário, em graus nos roteiros e em radianos no código.

No projeto Unreal, ainda não publicado, `unreal/ferramentas/importar.py` não faz contas com coordenadas: ele importa os GLB pelo importador do motor, que lê metros com y para cima e grava centímetros com z para cima. A mesma troca de eixos está escrita por extenso em `unreal/ferramentas/mapa.py:21-23` e em `unreal/GrandTestament/Source/GrandTestament/Placings.cpp:17-21`, e é a que vale para os números desta parte:

| Valor do jogo | Valor no Unreal | Fonte |
|---|---|---|
| lugar (x, y, z) em metros | X = x × 100, Y = z × 100, Z = y × 100, em centímetros | `mapa.py:21-23`; `jogar.py:25-26` |
| giro (qx, qy, qz, qw) | quaternion (−qx, −qz, −qy, qw) | `mapa.py:133-135`; `Placings.cpp:17-21` |
| escala (sx, sy, sz) | (sx, sz, sy) | os mesmos lugares |
| rumo em graus, de uma malha cuja frente é −Y | Yaw = rumo | comentário de abertura de `tools/unreal/tabelas.mjs` |
| rumo em graus, de uma seta ou de um personagem cuja frente é +X | Yaw = rumo − 90 | comentário de abertura de `tools/unreal/tabelas.mjs` |
| distância, raio, alcance em metros | × 100 | — |
| velocidade em m/s | × 100, em cm/s | — |
| lugar com dois números | Z vem do terreno naquele ponto | [`Episodes/Episode.swift:41-42`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/Episode.swift#L41-L42) |
| lugar com três números | o terceiro é y, isto é, Z = y × 100 (telhado, cama, banco) | [`Episodes/Episode.swift:41-42`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/Episode.swift#L41-L42) |

Exemplo: o começo de `mc-sinagoga` é x −27,5, z 189,5, rumo 282. No Unreal: X −2750, Y 18950, Z do terreno, Yaw 282 para uma malha com frente em −Y e 192 para um personagem com frente em +X.

Todas as 16 missões usam o mesmo sistema de coordenadas, o do mapa grande da Galileia, com Cafarnaum perto da origem. O começo mais distante é o de `mc-decapolis`, em X 569400, Y 1089800: cerca de 12,3 km da origem.

---

## 2. A lista das 18 missões

A lista do jogo é montada em [`Episodes/MissionList.swift:28-43`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/MissionList.swift#L28-L43): primeiro a passagem dos pescadores, depois as 16 missões de `ios/Dados/missoes` pela ordem do campo `ordem`, por último o Templo. São três tipos com três códigos diferentes.

![Tabela com as dezoito missões do jogo, de Pescadores de gente a Casa de oração. Cada linha traz a passagem bíblica, a hora do dia, o lugar e o número de passos.](../imagens/pranchas/tec-missoes.png)

*As dezoito missões. Os títulos são narrativa do jogo; as passagens são de Marcos, e a última é de Mateus.*

| Tipo | Quantas | Dados | Código |
|---|---|---|---|
| Primeira passagem (`first`) | 1 | [`src/data/mc-pescadores.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/src/data/mc-pescadores.json) e pontos em [`public/world/cafarnaum.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/public/world/cafarnaum.json) | `Missions.swift`, `Calling/` |
| Missão do mundo aberto (`episode`) | 16 | `ios/Dados/missoes/<id>.json` e `ios/Dados/missoes/textos/<id>.json` | `Episodes/` |
| Templo (`temple`) | 1 | [`src/data/templo.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/src/data/templo.json) | `Temple/`, `App/TempleModel.swift` |

| N.º na lista | id | Título | Passagem | Lugar | Hora de abertura | Tempo | Passos | Cura |
|---|---|---|---|---|---|---|---|---|
| 1 | `mc-pescadores` | Pescadores de gente | Marcos 1:16–20 | mar da Galileia | sem hora própria: de dia, espera às 16,12 h perto do lugar | sem tempo próprio | 3 | não |
| 2 | `mc-sinagoga` | O sábado na sinagoga | Marcos 1:21-28 | Cafarnaum | manhã (`morning`) | bom (`fair`) | 10 | sim |
| 3 | `mc-sogra` | A cidade à porta | Marcos 1:29-34 | Cafarnaum | manhã (`morning`) | bom (`fair`) | 10 | sim |
| 4 | `mc-deserto` | Ainda escuro | Marcos 1:35-39 | Cafarnaum e o monte acima do lago | noite (`night`) | bom (`fair`) | 9 | não |
| 5 | `mc-leproso` | Se quiseres | Marcos 1:40-45 | Estrada ao norte de Cafarnaum | manhã (`morning`) | chuva (`rain`) | 8 | sim |
| 6 | `mc-telhado` | Pelo telhado | Marcos 2:1-12 | Uma casa de Cafarnaum perto da praia | manhã (`morning`) | bom (`fair`) | 10 | sim |
| 7 | `mc-levi` | A mesa de Levi | Marcos 2:13-17 | Cafarnaum | manhã (`morning`) | bom (`fair`) | 11 | não |
| 8 | `mc-mao` | A mão que ele escondia | Marcos 3:1-6 | Cafarnaum | manhã (`morning`) | chuva (`rain`) | 10 | sim |
| 9 | `mc-monte` | Os doze | Marcos 3:13-19 | Um monte acima de Cafarnaum | entardecer (`sunset`) | vento (`windy`) | 7 | não |
| 10 | `mc-semeador` | O semeador na praia | Marcos 4:1-20 | Cafarnaum | manhã (`morning`) | bom (`fair`) | 8 | não |
| 11 | `mc-tempestade` | A travessia da tarde | Marcos 4:35-41 | Mar da Galileia | entardecer (`sunset`) | bom (`fair`) | 9 | não |
| 12 | `mc-sepulcros` | O homem que ninguém segurava | Marcos 5:1-20 | Margem leste do lago | manhã (`morning`) | vento (`windy`) | 11 | sim |
| 13 | `mc-manto` | A mão na roupa | Marcos 5:24-34 | Cafarnaum | manhã (`morning`) | vento (`windy`) | 7 | sim |
| 14 | `mc-paes` | Grama verde | Marcos 6:30-44 | Encosta de Tabgha | manhã (`morning`) | bom (`fair`) | 9 | não |
| 15 | `mc-sobre-o-mar` | Contra o vento | Marcos 6:45-52 | Lago da Galileia | entardecer (`sunset`) | bom (`fair`) | 10 | não |
| 16 | `mc-decapolis` | Abre-te | Marcos 7:31-37 | Margem de Decápolis | manhã (`morning`) | chuva (`rain`) | 10 | sim |
| 17 | `mc-betsaida` | Pela mão, para fora da aldeia | Marcos 8:22-26 | Betsaida | manhã (`morning`) | bom (`fair`) | 9 | sim |
| 18 | `mt-templo` | Casa de oração | Mateus 21:12–13 | Jerusalém (na lista); “Templo de Deus” no dado | luz própria do pátio | próprio | 4 | não |

As 16 missões do mundo aberto somam 148 passos: `cena` 43, `ir` 15, `escutar` 13, `cuidar` 12, `gesto` 11, `levar` 10, `acompanhar` 9, `levantar` 7, `procurar` 6, `conduzir` 6, `abrir` 4, `esperar` 4, `escolher` 3, `navegar` 3, `cada` 2. O tipo `subir` existe no código e nenhum roteiro o usa. Os passos têm 105 falas de versículo e 153 falas de autor. Os roteiros nomeiam 423 lugares e deixam 50 marcas de quem fica. Com as 18 falas de abertura e sem as 16 da página do fim, são as 276 linhas de `DT_Falas`.

---

## 3. O formato dos arquivos em `ios/Dados/missoes`

Cada missão são dois arquivos com o mesmo nome: `ios/Dados/missoes/<id>.json`, o roteiro, e `ios/Dados/missoes/textos/<id>.json`, os versículos. São 16 roteiros e 17 arquivos de textos: o décimo sétimo, `textos/ruas.json`, tem os versículos das cenas de rua (Mateus 4:23–24, 8:16–17 e 11:5; Marcos 1:32–34 e 6:56). O guia de quem escreve missões é [`ios/MISSOES.md`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/MISSOES.md), e os versículos são copiados por [`ios/tools/gerar-missoes.py`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/tools/gerar-missoes.py), nunca à mão. O nome do arquivo tem de ser igual ao `id` dos dois ([`Episodes/Episode.swift:33`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/Episode.swift#L33)). As chaves são em português. Uma chave desconhecida é ignorada pelo leitor do jogo; o gerador das tabelas do Unreal, ao contrário, para com erro.

### 3.1 O roteiro

Tipos em [`Episodes/EpisodeScript.swift:5-53`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodeScript.swift#L5-L53).

| Campo | Tipo | Obrigatório | Sentido e valores |
|---|---|---|---|
| `id` | texto | sim | Nome da missão, igual ao do arquivo. |
| `titulo` | texto | sim | Título na lista e na abertura. |
| `ref` | texto | sim | Passagem para mostrar, por exemplo "Marcos 1:21-28". |
| `lugar` | texto | sim | Cidade ou lugar, só para a lista. |
| `resumo` | texto | sim | Duas linhas do jogo para a lista. |
| `ordem` | número com vírgula | sim | Posição na lista, na ordem do Evangelho. `mc-monte` usa 7,5. O valor arredondado também decide a que horas as pessoas da missão se recolhem. |
| `cura` | sim/não | não (não) | A missão conta como cura para a cidade ([seção 9.5](#95-recompensas)). |
| `inicio` | objeto `{x, z, rumo}` | sim | Onde ela começa: metros e graus. |
| `hora` | `morning`, `sunset`, `night` | não | Hora do dia da abertura. Sem o campo, a hora fica como está. |
| `tempo` | `fair`, `windy`, `rain`, `squall` | não | Tempo da abertura. O código aceita também `overcast`, que nenhum roteiro usa. |
| `lugares` | objeto nome → `[x, z]` ou `[x, z, y]` | não (vazio) | Nomes de lugares, em metros. |
| `abertura` | lista de falas | não (vazia) | Ditas uma vez, quando a missão começa do início. |
| `passos` | lista de passos | sim, ao menos um | [Seção 3.2](#32-um-passo). |
| `fim` | objeto `{texto, versiculo?, trecho?}` | sim | Página do fim: `texto` do jogo e, se houver, um versículo. |
| `permanece` | lista de marcas | não (vazia) | Quem fica no mundo depois da missão, e como. |

### 3.2 Um passo

Tipos em [`Episodes/EpisodeScript.swift:55-164`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodeScript.swift#L55-L164).

| Campo | Tipo | Sentido e valores |
|---|---|---|
| `id` | texto, obrigatório | Único dentro da missão. Os fatos salvos usam este nome. |
| `tipo` | texto, obrigatório | Um dos 16 tipos da [seção 3.3](#33-os-tipos-de-passo). |
| `objetivo` | texto, obrigatório | A linha do painel. |
| `detalhe` | texto (vazio) | A dica embaixo do objetivo. |
| `quem` | texto | Pessoa, grupo ou maca da cena, ou `simao`, `andre`, `tiago`, `joao`. |
| `ate`, `de` | texto | Nomes de `lugares`. `de` é onde a coisa de `levar` espera. |
| `raio` | número, m | Quão perto basta. O padrão depende do tipo. |
| `falas` | lista de falas | Ditas quando o passo abre. |
| `depois` | lista de falas | Ditas quando o passo termina; em `cuidar` e `levantar`, no toque. |
| `hora`, `tempo` | como no roteiro | Mudam ao abrir o passo e valem até outro passo mudar. |
| `botao` | texto | Verbo do botão, quando não é o do tipo. |
| `coisa` | `cesto`, `jarro`, `pao`, `peixe`, `frutas`, `graos`, `corda`, `saco` | O que se leva ([`Episodes/Episode.swift:130-136`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/Episode.swift#L130-L136)). |
| `gesto` | [seção 3.5](#35-gestos-alcances-e-partes-do-corpo) | A mão de Jesus. |
| `parte` | [seção 3.5](#35-gestos-alcances-e-partes-do-corpo) | Onde a mão pousa. |
| `segundos` | número, s | Duração do gesto, da escuta ou da espera. |
| `limite` | número, s | Tempo máximo. Só dois passos o usam: `mc-sinagoga/alcancar` (38 s) e `mc-telhado/espaco` (55 s). |
| `passo` | número, m/s | Ritmo de quem é acompanhado. |
| `falhou` | texto | Fala do jogo quando o limite acaba. |
| `fica` | marca | Como `quem` fica depois do passo. |
| `alvos` | lista de `{quem, botao?, gesto?, parte?, segundos?, fica?, depois?}` | Pessoas de `cada` e de `procurar`. |
| `opcoes` | lista de `{id, botao, falas?, segue?}` | De `escolher`. `segue: false` dá a resposta e não encerra o passo. |
| `quadro` | lista de marcas | Quem está ali a partir deste passo e o que faz. |
| `discipulos` | lista com nomes dos quatro | Quais dos quatro andam com ele daqui em diante. Sem o campo, nada muda. Lista vazia: nenhum. |

### 3.3 Os tipos de passo

Fim do passo em [`Episodes/EpisodePlay.swift:295-322`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodePlay.swift#L295-L322); campos exigidos em [`Episodes/Episode.swift:117-125`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/Episode.swift#L117-L125).

| `tipo` | Exige | O que o jogador faz | O que encerra | Raio padrão |
|---|---|---|---|---|
| `ir` | `ate` ou `quem` | Anda até o lugar ou a pessoa. | Está dentro do raio; se o lugar tem altura, também a ±1,2 m dela ([`:192-196`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodePlay.swift#L192-L196)). | 2,4 m |
| `acompanhar` | `quem`, `ate` | Anda ao lado de alguém. Se fica mais longe que raio + 5 m, a pessoa espera; ela segue quando ele volta a menos de raio + 1,6 m ([`:277-280`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodePlay.swift#L277-L280)). | A pessoa a menos de 0,9 m do lugar e Jesus a até raio + 1 m. | 3 m |
| `conduzir` | `quem`, `ate` | Vai na frente, e uma pessoa, um grupo ou uma maca o segue. A maca anda para um ponto 2,2 m atrás dele, a `passo` ou 0,95 m/s ([`Episodes/EpisodePlay.swift:581`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodePlay.swift#L581)), refaz o caminho a cada 0,8 s e para quando está a menos de 2,6 m ([`:574-583`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodePlay.swift#L574-L583)). | Jesus dentro do raio e a pessoa, ou 70% do grupo, a menos de raio + 4 m do lugar ([`:584-589`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodePlay.swift#L584-L589)). | 2,4 m |
| `procurar` | `quem`, `ate` | Procura uma pessoa num círculo; a marca do mapa mostra só o círculo. Os outros `alvos` respondem e não encerram. | Falar com a pessoa certa. | 9 m |
| `abrir` | `quem`, `ate` | Atravessa um grupo. O botão "Pedir passagem" aparece quando alguém está a menos de 2,3 m; abre um corredor de 1,5 m de largura e 3,8 m de comprimento por 7,5 s ([`:548-554`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodePlay.swift#L548-L554)). | Está dentro do raio. | 2,4 m |
| `cuidar` | `quem` | Aperta o botão perto da pessoa: o gesto toca `parte`. | O toque aconteceu e a mão voltou. | alcance da [seção 3.5](#35-gestos-alcances-e-partes-do-corpo) |
| `levantar` | `quem` | Toma a pessoa pela mão e a ergue. | O mesmo. | 1,9 m |
| `gesto` | — | Faz um gesto próprio, num lugar ou onde está. | O mesmo. | 2,4 m |
| `levar` | `coisa`, `de` e `ate` ou `quem` | Pega a coisa e a põe no lugar ou a entrega. | A entrega, ou a coisa inteira no chão dentro do raio. | 1,8 m |
| `escutar` | — | Fica perto e ouve. | Tudo foi dito e ele ouviu 98% do tempo pedido. O tempo só corre enquanto ele está perto. | 7 m |
| `escolher` | uma opção que segue | Escolhe um botão. | Uma opção sem `segue: false`. | 6 m, se há `ate` |
| `navegar` | `ate` ou `quem` | Leva um barco a um lugar do lago. | O barco dentro do raio. | 14 m |
| `subir` | `ate` ou `quem` | Chega a um telhado. | Está dentro do raio e acima da rua. | 4 m |
| `cada` | `alvos` | Cuida de cada pessoa, em qualquer ordem. | Todas cuidadas. | alcance da [seção 3.5](#35-gestos-alcances-e-partes-do-corpo) |
| `esperar` | — | Deixa o tempo passar, depois de um botão se houver `botao`. | Passaram `segundos` (padrão 5). | 2,4 m |
| `cena` | — | O que o código da cena oferece. | O código da cena decide. | — |

O raio padrão de `ir`, `conduzir`, `abrir` e `gesto` está em [`Episodes/EpisodePlay.swift:187`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodePlay.swift#L187), o de `escolher` em [`:214-217`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodePlay.swift#L214-L217) e o de `escutar` em [`:222`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodePlay.swift#L222).

### 3.4 Uma marca

Uma marca diz o que uma pessoa, um grupo, uma maca ou uma lamparina faz a partir de um momento. O que a marca não diz continua como estava. Tipos em [`Episodes/EpisodeScript.swift:167-205`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodeScript.swift#L167-L205).

| Campo | Tipo | Sentido e valores |
|---|---|---|
| `nome`, `grupo`, `maca`, `lampada` | texto | De quem é a marca; ao menos um. Uma `lampada` cujo nome começa por `fogo` é um fogo no chão; as outras têm pé. |
| `doente` | texto | Quem está deitado na maca. Ele precisa de uma marca própria antes. |
| `figura` | lista de textos | Chaves das figuras, a melhor primeiro. Valores usados nos roteiros: `viajante`, `anciao`, `matriarca`, `feirante`, `cordoeiro`, `estivador`, `pescador`, `oleiro`, `escriba`, `moca`, `tecela`, `pastor`, `hortela`, `forneira`, `padeira`, `mercador`, `mestre`, `tintureira`. |
| `cor` | inteiro | Número da paleta de roupa. |
| `altura` | número, m | Altura do corpo. |
| `quantos` | inteiro (6) | Pessoas do grupo. |
| `elenco` | inteiro | Primeiro número de rostos e cores do grupo, para dois grupos não serem as mesmas pessoas. |
| `em`, `de` | texto | Onde está; de onde vem andando na primeira vez. |
| `rumo` | número, graus | Para onde olha. |
| `olha` | texto | `ele` é Jesus; senão, o nome de uma pessoa ou de um lugar. |
| `postura` | texto | `de-pe`, `curvado`, `agachado`, `um-joelho`, `de-joelhos`, `sobre-calcanhares`, `prostrado`, `sentado`, `deitado`, `recostado`, `banco` (assento de 0,42 m) ou `banco:0.5` (outra altura). |
| `bracos` | texto | `soltos`, `braco-doente`, `cobre-rosto`, `cobre-ouvido`, `dor`, `suplica`, `gratidao`, `louvor`, `encolhido`, `cajado`, `aponta`, `oferece`, `cruzados`, `esconde-mao`, `estende-mao`, `mostra-maos`, `assenta`, `baixa-olhos`. |
| `tremor` | número de 0 a 1 | Quanto treme. |
| `cajado` | sim/não | Leva um cajado. |
| `passo` | número, m/s | Ritmo ao andar. Padrão 1,15; discípulos 1,3; maca 0,95 ([`Episodes/EpisodeCast.swift:67`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodeCast.swift#L67), [`:200`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodeCast.swift#L200), [`:175`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodeCast.swift#L175)). |
| `ordem` | texto | Do grupo: `roda`, `segue`, `fila`, `livre`. Da maca, `livre` a põe no chão. |
| `raio` | número, m | Raio da roda, padrão 1,9; numa `fila`, a distância entre duas pessoas, padrão 0,95 ([`Episodes/EpisodeCast.swift:149`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodeCast.swift#L149), [`:155`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodeCast.swift#L155)). |
| `aberto` | número, graus | Rumo em que a roda fica aberta. |
| `sai` | sim/não | Vai embora, para `em` se houver, e sai do mundo. |
| `fala`, `rotulo` | texto | O que diz quando é saudado depois, e como o jogo o chama. `fala` só em `permanece`. |
| `noite` | sim/não | Continua ali no escuro. Só em `permanece`. |

Um grupo solto se espalha numa espiral: ângulo 2,4 · i radianos e raio 0,75 · √i + 0,8 m para a pessoa i; quando o grupo vem andando de um lugar (`de`), a espiral da partida não tem os 0,8 m ([`Episodes/EpisodeCast.swift:119`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodeCast.swift#L119)). Uma maca tem quatro carregadores (`Episodes/EpisodeCast.swift`).

### 3.5 Gestos, alcances e partes do corpo

| `gesto` | Verbo padrão do botão | Alcance |
|---|---|---|
| `mao`, `maos` | "Impor as mãos"; "Tomar pela mão" quando a parte é uma mão | 1,9 m |
| `erguer` | "Tomar pela mão" | 1,9 m |
| `ordem` | "Ordenar que saia" | 3,3 m |
| `convite` | "Chamar" | 3,2 m |
| `bencao` | "Abençoar" | 1,9 m |
| `partir` | "Partir o pão" | 1,9 m |
| `orar` | "Orar" | 1,9 m |
| `ensinar` | "Ensinar" | 1,9 m |

Alcances em [`Episodes/EpisodePlay.swift:437`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodePlay.swift#L437), verbos em [`:439-449`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodePlay.swift#L439-L449). O alcance conta para uma pessoa; um `gesto` com lugar usa o raio do passo. A duração padrão é 2,4 s ao cuidar de alguém ([`:503`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodePlay.swift#L503)) e 3,2 s num gesto próprio ([`:532-539`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodePlay.swift#L532-L539)).

`parte` é uma de `cabeca`, `testa`, `ombro`, `olhos`, `ouvido`, `boca`, `mao-esquerda`, `mao-direita`, `peito` ([`Episodes/EpisodeScript.swift:232-238`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodeScript.swift#L232-L238)).

### 3.6 Uma fala e o arquivo de textos

Uma fala é um destes dois objetos ([`Episodes/Passage.swift:36-47`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/Passage.swift#L36-L47)):

| Forma | Campos | Na tela |
|---|---|---|
| Versículo | `versiculo` (chave como `Mark.1.21`), `trecho` opcional | Texto entre aspas e "Bíblia Livre · Marcos 1:21". |
| Autor | `narrativa`, `voz` opcional (nome de uma pessoa da cena ou dos quatro) | Texto, com o rótulo da pessoa antes de dois-pontos se há voz, e "Narrativa do jogo". |

O arquivo de textos tem `id`, `ref_pt`, `versiculos` (chave → texto literal), `fonte_texto`, `texto_sha256` e `alteracao`. `alteracao` diz que os colchetes da Bíblia Livre foram retirados, que os espaços junto da pontuação foram acertados e que as palavras ficaram. A licença da Bíblia Livre é CC BY 4.0 BR e pede crédito.

Tempo na tela, em segundos: **2,4 + 0,055 × número de caracteres UTF-16** ([`Missions.swift:53`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Missions.swift#L53)). [`ios/MISSOES.md:44`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/MISSOES.md#L44) pede no máximo 260 letras por fala; o código não verifica isso.

### 3.7 O que torna um roteiro inválido

O leitor recusa a missão inteira, e só ela, quando ([`Episodes/Episode.swift:27-38`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/Episode.swift#L27-L38) e [`:67-127`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/Episode.swift#L67-L127)):

- o nome do arquivo e os dois `id` não são iguais;
- um versículo não está no arquivo de textos, ou o trecho não é literal;
- uma fala de autor tem uma das vozes proibidas da [seção 1.1](#11-regras-do-projeto-que-valem-nesta-parte);
- um lugar, uma postura, uns braços, uma ordem, um tempo, uma parte ou uma coisa não existe;
- uma marca não tem nome, ou uma lamparina não tem lugar;
- não há passos, ou dois passos têm o mesmo `id`;
- um passo usa alguém que nenhuma marca trouxe antes;
- falta um campo que o tipo exige.

---

## 4. A máquina que executa as missões

### 4.1 As peças

| Peça | Arquivo | O que faz |
|---|---|---|
| `Episode` | `Episodes/Episode.swift` | Roteiro e textos lidos e verificados. |
| `EpisodeDirector` | `Episodes/EpisodeDirector.swift` | Abre, fecha e lembra missões; mostra os começos; cuida de quem fica; chama as cenas de rua. |
| `EpisodePlay` | `Episodes/EpisodePlay.swift` | A máquina de estados de uma missão. |
| `EpisodeScene` | `Episodes/EpisodeScene.swift` e uma subclasse por missão | O que um passo não sabe dizer: ganchos chamados pela máquina. |
| `EpisodeRecord` | `Episodes/EpisodeRecord.swift` | O que é guardado. |
| `Stage`, `StagedPerson`, `Gathering`, `Congregation` | `Episodes/Stage/` | As pessoas, os grupos, as macas e as coisas da cena. |
| `Care` | `Episodes/Stage/Care.swift` | As mãos de Jesus: ordem, ensino, bênção, convite, olhar, toque numa parte, erguer, partir o pão, orar. Avisa no toque e no fim. |
| `StreetScene` | `Episodes/Ruas.swift` | Cenas entre as missões: `RoadOfMercy` (doentes nas ruas) e `BoatCrew` (os quatro no barco). |

A ligação entre missão e código da cena está em três tabelas: [`Episodes/GrupoA.swift:7-9`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/GrupoA.swift#L7-L9), [`GrupoB.swift:7-12`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/GrupoB.swift#L7-L12), [`GrupoC.swift:7-8`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/GrupoC.swift#L7-L8). Uma missão sem entrada usa a cena vazia e vive só do roteiro.

### 4.2 Estados

```mermaid
stateDiagram-v2
    [*] --> play: open (nova) ou replay (continuar)
    play --> after: isDone — complete()
    play --> play: limite acabou — fail()
    after --> play: falas ditas e mãos livres — advance(), próximo passo
    after --> done: era o último — finish()
    done --> [*]: página do fim fechada
    play --> guardada: leave()
    after --> guardada: leave(), já com o próximo passo
    guardada --> play: continuar
```

[Abrir este diagrama como imagem](../imagens/pranchas/diagrama-10-maquina-das-missoes.png)

| Estado | O que acontece em cada quadro | Saída |
|---|---|---|
| `play` | As falas correm uma a uma; o relógio do passo anda; o código do tipo age; o botão é oferecido. | `complete()` quando o passo acabou; `fail()` quando o relógio passa de `limite`. |
| `after` | Só as falas de `depois` e o fim do gesto. O jogador anda à vontade. | `advance()` quando não há mais fala e as mãos estão livres. |
| `done` | Nada. A página do fim está na tela. | "Continuar explorando", a próxima missão ou a lista. |

A ordem num quadro ([`Episodes/EpisodePlay.swift:240-255`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodePlay.swift#L240-L255)): título, câmera da cena, falas, gancho `update` da cena, relógio, ação do tipo, teste do fim, teste do limite. A cena responde primeiro à pergunta "acabou?"; se responde "não sei", vale a regra do tipo ([`:250`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodePlay.swift#L250)). Se o passo acaba no mesmo quadro em que o limite vence, ele conta como feito.

### 4.3 Abrir, começar um passo, encerrar

1. **Abrir** ([`:92-104`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodePlay.swift#L92-L104)). O tempo pedido entra de uma vez; a hora pedida entra de uma vez se Jesus foi levado ao lugar ou se a missão continua do meio, e corre em 2,6 s numa missão nova começada no próprio lugar ([`:97`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodePlay.swift#L97)). Numa missão nova, o título fica 4,6 s e as falas da abertura são ditas.
2. **Continuar no meio** ([`:106-123`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodePlay.swift#L106-L123)). A máquina repete, sem falas e sem movimento, todas as marcas dos passos anteriores, na ordem, com `fica`, `discipulos`, `hora` e `tempo`. Depois começa o passo guardado. Por isso a cena inteira precisa sair do número do passo, da lista `done` e dos fatos.
3. **Começar um passo** ([`:125-146`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodePlay.swift#L125-L146)). Relógio a zero; marcas do `quadro` aplicadas; hora e tempo; discípulos; falas; gancho `began`; marca no mapa se o alvo está a mais de 9 m e o tipo não é `acompanhar`, `navegar` nem `procurar` ([`:158-164`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodePlay.swift#L158-L164)).
4. **Encerrar** ([`:334-344`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodePlay.swift#L334-L344)). Estado `after`; o corredor de `abrir` fecha; o grupo de `conduzir` se reúne num raio de 2,1 m; `depois` é dito, salvo em `cuidar` e `levantar`, que já o disseram no toque; `fica` é aplicado; gancho `ended`; a marca do mapa some; o estado é guardado.
5. **Próximo** ([`:346-351`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodePlay.swift#L346-L351)). `done` esvazia e o passo seguinte começa. Depois do último, `finish()`.

### 4.4 Falas

Uma fala nova espera enquanto o título ainda tem mais de 1,4 s de tela ([`:259`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodePlay.swift#L259)). Num passo `escutar`, uma fala só gasta tempo enquanto Jesus está perto; se ele se afasta, a fala espera ([`:261`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodePlay.swift#L261)). O botão "Continuar" aparece 1,1 s depois que a fala começou, só quando a missão não oferece outro botão, e a encerra ([`:428`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodePlay.swift#L428)). O relógio do passo, e com ele o `limite`, só anda quando faltam menos de 2,4 s do título ([`:248`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodePlay.swift#L248)). A boca de quem fala se move por 80% do tempo da fala ([`:270`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodePlay.swift#L270)).

Não há voz gravada. As falas são texto.

### 4.5 Os ganchos do código da cena

`began`, `update`, `isDone`, `offers` (botões próprios), `took`, `touched` (o instante do toque), `ended`, `failed`, `chose`, `goal` e `hint` (marca e dica próprias), `senses` (som e atmosfera), `darkHour` (hora exata da noite), `closed`, e os de classe `remains` (o que muda no mundo para sempre) e `welcome` (como alguém que ficou é encontrado depois). Todos em `Episodes/EpisodeScene.swift`.

### 4.6 Como uma missão começa

| Número | Valor | Constante | Fonte |
|---|---|---|---|
| Raio do lugar onde aparece "Começar: título" ou "Continuar: título" | 3,2 m | raio do começo | [`Episodes/EpisodeDirector.swift:8`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodeDirector.swift#L8) |
| Pé do herói acima ou abaixo do lugar, no máximo | 1,4 m | — | [`:194-206`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodeDirector.swift#L194-L206) |
| Alcance de "Conversar" com quem ficou | 2,2 m | — | [`:223`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodeDirector.swift#L223) |
| Tempo de tolerância para pôr no chão o que levava e apertar de novo | 2,5 s | — | [`:242`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodeDirector.swift#L242) |

O botão só aparece quando nenhuma missão está aberta, as mãos estão livres e Jesus está em pé ([`:227-231`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodeDirector.swift#L227-L231)). Uma missão já vivida não se oferece no lugar; ela é repetida pela lista. Se ele leva algo, o jogo diz "Entregue antes o jarro da encomenda." ou "Deixe antes o que leva nas mãos." ([`:372-381`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodeDirector.swift#L372-L381)).

Pela lista ([`App/GameModel.swift:439-454`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/GameModel.swift#L439-L454)), "Jogar", "Continuar", "Viver de novo" e "Do começo" levam Jesus ao lugar da missão; os quatro discípulos se reagrupam com ele. O começo procura o ponto livre mais próximo do lugar escrito ([`EpisodeDirector.swift:68`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodeDirector.swift#L68)).

---

## 5. Interrupção, noite, fim da luz, limite de tempo e salvar no meio

### 5.1 Interrupção

| O que acontece | Resultado | Fonte |
|---|---|---|
| Ele se afasta do lugar | Nada se perde. A missão espera, e o mapa mostra a marca. | — |
| "Deixar para depois", na lista | O passo é guardado; as pessoas, grupos, macas, lamparinas e coisas da cena saem; o tempo volta ao que era; os quatro voltam a andar com ele. | [`EpisodeDirector.swift:87-101`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodeDirector.swift#L87-L101) |
| Ele começa outra missão | A primeira é guardada do mesmo modo. Várias podem ficar abertas ao mesmo tempo, cada uma no seu passo. | [`EpisodeRecord.swift:42-48`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodeRecord.swift#L42-L48) |
| Ele começa a mesma do começo | O estado antigo é trocado por um novo. | [`EpisodeDirector.swift:60-62`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodeDirector.swift#L60-L62) |
| Ele larga no meio um gesto de `cuidar` | O toque não conta, e o botão volta. | [`EpisodePlay.swift:288-292`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodePlay.swift#L288-L292) |
| A coisa de `levar` quebra, cai no lago ou some | A máquina a repõe em `de`. | [`EpisodePlay.swift:592-605`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodePlay.swift#L592-L605) |
| Ele deixa o aplicativo | O jogo salva e para. Com menos de 5 s de ausência ele continua; com mais, volta atrás do menu. | [`App/GameModel.swift:930-949`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/GameModel.swift#L930-L949) |

Nenhuma missão tem morte, perda ou penalidade.

### 5.2 Limite de tempo

Só dois passos têm `limite`. Quando ele acaba ([`EpisodePlay.swift:324-332`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodePlay.swift#L324-L332)), o relógio volta a zero, os feitos do passo são esvaziados, a fala `falhou` é dita e a cena põe as pessoas de volta. Jesus fica onde está, e o passo recomeça ali.

### 5.3 A hora do dia

O dia tem um relógio (`Home/DayClock.swift`).

| Número | Valor | Constante | Fonte |
|---|---|---|---|
| Uma hora do dia | 90 s de jogo | `slow` | [`:15`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/DayClock.swift#L15) |
| Uma hora da noite | 45 s de jogo | `quick` | [`:15`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/DayClock.swift#L15) |
| Um dia inteiro | 28,5 min | 14 h × 90 s + 10 h × 45 s | conta desta planta |
| Começo do dia, fim do dia | 5 h; 19 h | `dawn`, `dusk` | [`:7`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/DayClock.swift#L7) |
| Hora em que ele se levanta | 5,7 h | `rising` | [`:7`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/DayClock.swift#L7) |
| Hora de cada período quando uma cena o pede | manhã 7,5; entardecer 17,9; noite 21 | `hour(of:)` | [`:13`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/DayClock.swift#L13) |
| Horas que servem a cada período | manhã 6,8 a 16,4; entardecer 17,2 a 19; noite a partir de 19,7 ou antes de 4,4 | `suits` | [`:40`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/DayClock.swift#L40) |
| Tempo da passagem de horas pedida por uma cena | 2,6 s | — | [`Home/HomeDays.swift:29`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/HomeDays.swift#L29) |
| Última hora de escuro, usada por `mc-deserto` | 4,0 h | `dark` | [`:9`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/DayClock.swift#L9) |

Regras ([`Home/HomeDays.swift:10-19`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/HomeDays.swift#L10-L19)):

- **Com uma missão aberta, o relógio para** enquanto a hora serve ao período pedido, onde quer que Jesus esteja. A luz não morre no meio de uma cena. [`ios/MISSOES.md`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/MISSOES.md) diz que longe do objetivo o dia anda; o código não faz essa diferença.
- Se a hora não serve mais, por causa de um sono ou de um descanso, o relógio anda.
- Um passo com `hora` faz as horas correrem até ela em 2,6 s. `mc-sogra` vai da manhã ao entardecer e à noite dentro da mesma missão; `mc-deserto` vai da noite à manhã.
- Na primeira passagem, que não pede hora, o dia espera às 16,12 h quando Jesus está a menos de 90 m do alvo. Quem chega ali de noite encontra a noite.
- Com o ajuste "O dia passa" desligado, a luz fica no período atual; ela ainda muda quando uma cena pede.

### 5.4 Dormir no meio de uma missão

Ele pode deitar na cama de casa com a missão aberta. O sono vai até 5,7 h ([`Home/BedPlay.swift:44`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/BedPlay.swift#L44)). De manhã as coisas da vila voltam ao lugar, e a cena é montada de novo a partir do que foi guardado ([`EpisodeDirector.swift:80-84`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodeDirector.swift#L80-L84), [`Home/NewDay.swift:7-19`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/NewDay.swift#L7-L19)). Quando ele volta a menos de 40 m do alvo, ou a missão não tem alvo no mapa, as horas correm até o período da cena, com o aviso "As horas passam até a manhã seguinte.", "As horas passam até o entardecer." ou "As horas passam até a noite." ([`Home/HomeDays.swift:37-42`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/HomeDays.swift#L37-L42)).

### 5.5 Quem fica, de noite

Quem uma missão deixa no mundo segue as horas dos moradores: recolhe-se à noite e volta de manhã. Uma marca com `noite` fica. No dia da própria missão todos ficam até tarde: a regra só começa quando Jesus se afasta mais de 40 m ou o dia muda ([`EpisodeDirector.swift:138-158`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodeDirector.swift#L138-L158)). Ninguém some nem aparece à vista: a pessoa anda para longe, e volta só num lugar que ele não está vendo.

| Distância de Jesus | O que acontece com quem ficou | Fonte |
|---|---|---|
| menos de 78 m | a cena que ficou é montada, andando até o lugar se ele está a menos de 20 m | [`EpisodeDirector.swift:188`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodeDirector.swift#L188) |
| mais de 105 m | é retirada | [`:188`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodeDirector.swift#L188) |

Isto é verificado a cada 0,6 s ([`:185`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodeDirector.swift#L185)).

### 5.6 Salvar no meio

O que se guarda de uma missão aberta é: o número do passo, os nomes de quem já foi cuidado nele, os fatos (escolhas e lembranças da cena) e o lugar de Jesus. Não se guardam posições de outras pessoas, falas nem o relógio do passo. Ao continuar, o passo recomeça do início dele.

Guarda-se quando um passo termina, quando alguém de `cada` é cuidado, quando uma escolha é feita, quando a missão é deixada e em todo salvamento do jogo durante uma visita ([`GameSimulation.swift:650`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/GameSimulation.swift#L650)). Se o passo já terminou e só faltam as falas, o guardado é o passo seguinte ([`EpisodePlay.swift:391-398`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodePlay.swift#L391-L398)).

---

## 6. As 16 missões em dados, passo a passo

Esta seção foi gerada dos arquivos de `ios/Dados/missoes`, com notas escritas à mão a partir do código das cenas. Como ler:

- **Narrativa do jogo** é fala de autor; o nome entre parênteses é a voz. **Bíblia Livre** é versículo. Só as primeiras palavras estão aqui; o texto inteiro está no JSON.
- "ao abrir" são as falas do começo do passo; "no toque" e "no fim", as de `depois`.
- `hora` e `tempo` aparecem no passo em que mudam.
- A dica embaixo do objetivo é o campo `detalhe`, que não está copiado aqui.
- Uma figura é a chave da malha. "cor" é o número da paleta.

### 6.1 `mc-sinagoga` — O sábado na sinagoga

![Interior da sinagoga, com pouca luz. Jesus, de perfil e em pé, olha para homens e mulheres sentados em bancos de pedra. Atrás dele há uma coluna pintada de vermelho embaixo, uma lamparina e uma janela pequena.](../imagens/jogo/05-sinagoga.jpg)

*Dentro da sinagoga, na missão "O sábado na sinagoga" (Marcos 1:21-28). Jogo do iPhone, desenhado na prévia do PC.*

| Campo | Valor |
|---|---|
| Passagem | Marcos 1:21-28 |
| Lugar (texto da lista) | Cafarnaum |
| Ordem na lista | 1 |
| Resumo na lista | “A cidade se reúne para ouvir. No canto mais escuro da sala, um homem não consegue ficar quieto.” (Narrativa do jogo) |
| Hora e tempo do começo | manhã (`morning`); bom (`fair`) |
| Conta como cura (`cura`) | sim |
| Começo no jogo | x -27,5; z 189,5; rumo 282° |
| Começo no Unreal | X -2750; Y 18950; Z do terreno; Yaw 282 para malha com frente em −Y (192 para seta em +X) |
| Abertura | Narrativa do jogo: “O sábado amanheceu sobre Cafarnaum. As redes ficaram dobradas…” |
| Dados e código | [`ios/Dados/missoes/mc-sinagoga.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/Dados/missoes/mc-sinagoga.json), [`ios/Dados/missoes/textos/mc-sinagoga.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/Dados/missoes/textos/mc-sinagoga.json), `Episodes/SabbathInTheHall.swift` |

Pessoas, na ordem em que entram. Os quatro discípulos (`simao`, `andre`, `tiago`, `joao`) andam com Jesus e não estão nesta tabela.

| Nome | Rótulo na tela | Figura, em ordem de preferência | Entra no passo | Onde | Corpo |
|---|---|---|---|---|---|
| `chefe` | Chefe da sinagoga | `mestre`, `anciao`; cor 5 | `rua` | `chefe` | `cruzados` |
| `homem` | Homem do canto | `viajante`; cor 6 | `rua` | `canto` | `sentado`, `encolhido` |
| `pai` | Pai dele | `anciao`; cor 2; 1,62 m | `rua` | `pai` | `banco` |
| `anciao` | Ancião | `anciao`; cor 5; 1,64 m | `rua` | `anciao` | `banco` |
| `escriba-1` | Escriba | `escriba`; cor 7 | `rua` | `escriba-1` | `banco` |
| `escriba-2` | Escriba | `escriba`; cor 1; 1,7 m | `rua` | `escriba-2` | `banco` |
| `povo` | — | grupo de 9 (`elenco` 4) | `rua` | vem de `rua-leste` | — |
| `guarda-1` | Homem da porta | `estivador`, `cordoeiro`; cor 1 | `alcancar` | vem de `porta` para `guarda-1` | — |
| `guarda-2` | Homem da porta | `pescador`; cor 4 | `alcancar` | vem de `porta` para `guarda-2` | — |

| N.º | Passo (linha no JSON) | Tipo | Objetivo na tela | O que o jogador faz | O que encerra | O que se diz |
|---|---|---|---|---|---|---|
| 1 | `rua` (54) | `ir` | Vá até a sinagoga | Andar até `largo`. Vão com ele: os quatro. | Jesus a até 4,5 m de `largo`. | ao abrir — Narrativa do jogo (`andre`): “É aquela casa grande, de pedra preta. Aos sábados…” |
| 2 | `entrar` (79) | `ir` | Entre na sinagoga | Andar até `diante-da-mesa`. | Jesus a até 1,5 m de `diante-da-mesa`. | ao abrir — Narrativa do jogo (`chefe`): “Entre. Hoje os bancos encheram cedo.”<br>no fim — Narrativa do jogo (`chefe`): “Se o senhor tem uma palavra para o povo…”<br>no fim — Bíblia Livre · Marcos 1:21: “Eles entraram em Cafarnaum; e assim que chegou o…” |
| 3 | `ensinar` (94) | `cena` | Ensine as três partes da sala | Ver a nota da cena. | A cena decide (nota). | no fim — Bíblia Livre · Marcos 1:22 (trecho): “E ficavam admirados com o seu ensinamento” |
| 4 | `grito` (109) | `escutar` | Veja quem gritou | Ouvir. | Tudo dito e ouvido, no mínimo 9 s. | ao abrir — Bíblia Livre · Marcos 1:23: “E havia na sinagoga deles um homem com um…”<br>ao abrir — Bíblia Livre · Marcos 1:24: “dizendo: Ah, que temos contigo, Jesus Nazareno? Vieste para…” |
| 5 | `alcancar` (120) | `abrir` | Chegue até o homem | Atravessar `povo` até `diante-do-canto`. Botão “Pedir passagem” quando alguém fecha a passagem a menos de 2,3 m. | A cena decide (nota). | ao abrir — Narrativa do jogo (`guarda-1`): “Tirem este homem daqui! Em pleno sábado!”<br>se o tempo acaba — Narrativa do jogo: “Eles o puxaram até a porta, mas ele se…” |
| 6 | `ordem` (138) | `cuidar` | Livre o homem | Botão “Ordenar que saia” em `homem` (alcance 3,3 m): gesto `ordem`, 4,2 s. | O toque aconteceu e a mão voltou. | no toque — Bíblia Livre · Marcos 1:25: “Jesus o repreendeu, dizendo: Cala-te, e sai dele.”<br>no toque — Bíblia Livre · Marcos 1:26: “E o espírito imundo, provocando convulsão nele, e gritando…” |
| 7 | `levantar` (151) | `levantar` | Tome o homem pela mão | Botão “Tomar pela mão” em `homem` (alcance 1,9 m): toma a mão e ergue, 2,4 s. | O toque aconteceu e a mão voltou. | ao abrir — Narrativa do jogo: “O silêncio volta à sala. O homem respira fundo…”<br>no toque — Narrativa do jogo (`homem`): “Faz tempo que eu não ouvia a minha própria…” |
| 8 | `pai` (165) | `conduzir` | Leve o homem até o pai dele | Levar `homem` até `banco-do-pai`; quem é levado vem atrás de Jesus. | Jesus a até 1,7 m do lugar e `homem` a menos de 5,7 m. | no fim — Narrativa do jogo (`pai`): “Senta aqui do meu lado, meu filho. Este lugar…” |
| 9 | `pergunta` (187) | `escutar` | Ouça o povo | Ouvir. | Tudo dito e ouvido, no mínimo 9 s. | ao abrir — Bíblia Livre · Marcos 1:27: “Assim todos ficaram admirados, e perguntavam entre si: Que…” |
| 10 | `fama` (197) | `ir` | Saia para o largo | Andar até `largo`. Vão com ele: os quatro. | Jesus a até 3,2 m de `largo`. | ao abrir — Narrativa do jogo: “Os que saem primeiro não vão para casa. Param…”<br>no fim — Bíblia Livre · Marcos 1:28: “E logo sua fama se espalhou por toda a…” |

Notas da cena. Os números entre parênteses são linhas de `Episodes/SabbathInTheHall.swift`.

- `ensinar`: Três partes da sala, em qualquer ordem: "Ensinar os da frente" (lugar `diante-da-mesa`), "Ensinar perto do ancião" (`coluna-do-anciao`), "Ensinar os que estão de pé" (`perto-da-porta`). O botão aparece a menos de 1,7 m do lugar (95); o gesto de ensinar dura 5,2 s (112). No fim de cada gesto alguém daquela parte responde uma fala autoral (8-12, 113-118). Fato gravado: `ouviram` (115). O homem do canto treme mais a cada parte: 0,45 + 0,14 por parte (124). Termina com as três partes ouvidas, sem gesto em curso e sem fala em curso (132).
- `alcancar`: Dois homens (`guarda-1`, `guarda-2`) vão a 1,25 m/s até ele e, depois de 5 s, puxam-no para a porta a 0,2 m/s (149-156). O povo recuou e fica no caminho (81-87). Termina a menos de 1,9 m do homem, onde quer que ele esteja (campo `raio`), e com mais de 1,5 s de passo (133). Se o limite de 38 s acaba, ele se solta e corre de volta ao canto a 1,7 m/s (160-166), e o passo recomeça.
- `ordem`: No toque: tremor máximo por 2,6 s, ele anda 0,8 m/s, em 1,5 s para, em 2,3 s ajoelha com o rosto coberto, em 3,6 s deita (188-198). A sombra do corpo (`gloom` 0,8) some com constante 0,9 por segundo; a roupa rasgada continua (54, 142).
- `pai`: No fim pai e filho se abraçam (176, 212-216).

Lugares usados pelos passos (os outros 32 nomes estão no campo `lugares` do JSON):

| Lugar | x | z | y | X no Unreal (cm) | Y no Unreal (cm) | Z no Unreal (cm) |
|---|---|---|---|---|---|---|
| `largo` | -64,05 | 188,43 | — | -6405 | 18843 | terreno |
| `diante-da-mesa` | -62,39 | 171,91 | — | -6239 | 17191 | terreno |
| `diante-do-canto` | -67,43 | 179,04 | — | -6743 | 17904 | terreno |
| `banco-do-pai` | -66,47 | 173,51 | — | -6647 | 17351 | terreno |

Página do fim: “O homem do canto voltou a ter lugar entre os vizinhos. Aos sábados é ele quem abre a porta da sinagoga.” (Narrativa do jogo); Bíblia Livre · Marcos 1:28 (trecho): “E logo sua fama se espalhou por toda a…”.

Quem fica no mundo: `homem` em `degrau`, diz “Eu me escondia naquele canto. Agora sou eu quem…”; `pai` em `degrau-2`, diz “Meu filho dormiu a noite inteira. Eu é que…”.

### 6.2 `mc-sogra` — A cidade à porta

| Campo | Valor |
|---|---|
| Passagem | Marcos 1:29-34 |
| Lugar (texto da lista) | Cafarnaum |
| Ordem na lista | 2 |
| Resumo na lista | “Uma mulher arde em febre na casa de Simão. No fim da tarde, quem está doente vem bater à mesma porta.” (Narrativa do jogo) |
| Hora e tempo do começo | manhã (`morning`); bom (`fair`) |
| Conta como cura (`cura`) | sim |
| Começo no jogo | x -9; z 184,5; rumo 170° |
| Começo no Unreal | X -900; Y 18450; Z do terreno; Yaw 170 para malha com frente em −Y (80 para seta em +X) |
| Abertura | Bíblia Livre · Marcos 1:29: “Logo depois de saírem da sinagoga, vieram à casa…” |
| Dados e código | [`ios/Dados/missoes/mc-sogra.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/Dados/missoes/mc-sogra.json), [`ios/Dados/missoes/textos/mc-sogra.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/Dados/missoes/textos/mc-sogra.json), `Episodes/HouseOfSimon.swift` |

Pessoas, na ordem em que entram. Os quatro discípulos (`simao`, `andre`, `tiago`, `joao`) andam com Jesus e não estão nesta tabela.

| Nome | Rótulo na tela | Figura, em ordem de preferência | Entra no passo | Onde | Corpo |
|---|---|---|---|---|---|
| `sogra` | Sogra de Simão | `matriarca`, `feirante`; cor 3; 1,56 m | `caminho` | `esteira` | `deitado` |
| `filha` | Mulher da casa | `tecela`; cor 5 | `caminho` | `junto-da-mae` | `cruzados` |
| `cidade` | Vizinho | grupo de 16 (`elenco` 3) | `porta` | vem de `rua-norte` para `praca` | — |
| `idosa` | Idosa | `matriarca`, `feirante`; cor 6; 1,52 m | `porta` | vem de `rua-sul` para `parede-1` | `curvado` |
| `carregador` | Homem do braço ferido | `estivador`, `cordoeiro`; cor 2 | `porta` | vem de `rua-norte` para `parede-2` | `braco-doente` |
| `moca` | Moça | `moca`, `padeira`; cor 4 | `porta` | vem de `rua-norte` para `parede-3` | `cobre-rosto` |
| `atormentado` | Homem atormentado | `viajante`; cor 1 | `porta` | vem de `rua-sul` para `roda-1` | `encolhido` |
| `irmao` | Irmão dele | `pescador`; cor 7 | `porta` | vem de `rua-sul` para `roda-2` | — |
| `enfermo` | Homem na maca | `oleiro`; cor 6 | `porta` | `fundo` | `deitado` |
| `padiola` | Vizinho que carrega a maca | maca com quatro carregadores (`elenco` 11), leva `enfermo` | `porta` | `fundo` | — |

| N.º | Passo (linha no JSON) | Tipo | Objetivo na tela | O que o jogador faz | O que encerra | O que se diz |
|---|---|---|---|---|---|---|
| 1 | `caminho` (47) | `acompanhar` | Vá com Simão até a casa dele | Andar com `simao`, que vai a 1,35 m/s até `porta`. Vão com ele: os quatro. | `simao` a menos de 0,9 m do lugar e Jesus a até 4,2 m. | ao abrir — Narrativa do jogo (`simao`): “É aqui perto. André e eu moramos na mesma…”<br>ao abrir — Narrativa do jogo (`andre`): “Hoje ninguém veio nos esperar na rua. Isso não…” |
| 2 | `ouvir` (67) | `escutar` | Ouça a família | Ficar a até 5 m de `porta` e ouvir. | Tudo dito e ouvido, no mínimo o tempo de leitura das falas. | ao abrir — Bíblia Livre · Marcos 1:30: “A sogra de Simão estava deitada com febre, e…”<br>ao abrir — Narrativa do jogo (`filha`): “Ela caiu de cama ontem. A febre não baixa…” |
| 3 | `agua` (81) | `levar` | Leve água até o quarto | Pegar `jarro` em `jarros` e pôr em `cabeceira`. | A coisa no chão, inteira, a até 1,3 m de `cabeceira`. | ao abrir — Narrativa do jogo (`filha`): “Ela pede água. O jarro está ali no pátio…” |
| 4 | `levantar` (101) | `levantar` | Tome a mulher pela mão | Botão “Tomar pela mão” em `sogra` (alcance 1,9 m): toma a mão e ergue, 2,4 s. | O toque aconteceu e a mão voltou. | no toque — Bíblia Livre · Marcos 1:31: “Então ele aproximou-se dela, tomou-a pela mão, e a…” |
| 5 | `mesa` (112) | `esperar`<br>hora: entardecer (`sunset`) | Fique com a família | Botão “Ficar com a família” em `patio` (raio 4,5 m); depois o tempo passa. | 5 s depois do início. | ao abrir — Narrativa do jogo (`sogra`): “Sentem. Há pão, e a água ainda está fresca.” |
| 6 | `porta` (131) | `ir`<br>hora: entardecer (`sunset`) | Vá até a porta | Andar até `porta`. | A cena decide (nota). | ao abrir — Bíblia Livre · Marcos 1:32: “Ao entardecer, quando o sol já se punha, trouxeram-lhe…”<br>no fim — Bíblia Livre · Marcos 1:33: “e toda a cidade se juntou à porta.” |
| 7 | `multidao` (160) | `abrir` | Alcance quem ficou atrás da multidão | Atravessar `cidade` até `fundo`. Botão “Pedir passagem” quando alguém fecha a passagem a menos de 2,3 m. | Jesus a até 2,6 m de `fundo`. | ao abrir — Narrativa do jogo (`padiola#1`): “Deixem passar! Ele não tem força nem para se…” |
| 8 | `maca` (172) | `conduzir` | Traga a maca até a porta | Levar `padiola` até `diante`; quem é levado vem atrás de Jesus. | Jesus a até 1,8 m do lugar e `padiola` a menos de 5,8 m. | ao abrir — Narrativa do jogo (`padiola#2`): “Vamos atrás do senhor. Devagar, para ele não cair.” |
| 9 | `doentes` (188) | `cada` | Cure os que esperam à porta | Cuidar de cada um, em qualquer ordem: `enfermo` “Tomar pela mão” (gesto `erguer`, 2,4 s); `idosa` “Pôr as mãos sobre ela” (gesto `maos`, `ombro`, 2,4 s); `carregador` “Tocar o ombro dele” (gesto `mao`, `ombro`, 2,4 s); `moca` “Pôr a mão sobre ela” (gesto `mao`, `cabeca`, 2,4 s); `atormentado` “Ordenar que saia” (gesto `ordem`, 3,2 s). | Os 5 cuidados. | com `enfermo` — Narrativa do jogo: “O homem fica de pé. Os quatro que o…”<br>com `idosa` — Narrativa do jogo: “A idosa endireita as costas e deixa o cajado…”<br>com `carregador` — Narrativa do jogo: “Ele ergue o braço que havia dias não passava…”<br>com `moca` — Narrativa do jogo: “A moça baixa as mãos. A dor que não…”<br>com `atormentado` — Narrativa do jogo: “O homem para de tremer. O irmão o abraça…”<br>no fim — Bíblia Livre · Marcos 1:34: “Ele curou muitos que se achavam mal de diversas…” |
| 10 | `noite` (240) | `ir`<br>hora: noite (`night`) | Entre na casa de Simão | Andar até `patio`. | Jesus a até 1,8 m de `patio`. | ao abrir — Narrativa do jogo: “A rua se esvazia devagar. Quem chegou apoiado em…”<br>no fim — Narrativa do jogo (`sogra`): “Coma um pouco. A cidade inteira passou por esta…” |

Notas da cena. Os números entre parênteses são linhas de `Episodes/HouseOfSimon.swift`.

- `caminho`: A porta `esteira` da casa fica fechada até alguém da casa ouvir; abre a partir do passo seguinte (15).
- `mesa`: A sogra serve, em roda, Simão, João, André e Tiago: 0,95 m/s, pausas de 1,7 s com o convidado e 1,3 s no forno (7, 24-38).
- `porta`: Termina com Jesus a menos de 1,7 m da porta E dois terços da cidade a menos de 6,5 m da praça, ou depois de 50 s (42-46). Lâmpada da casa acesa (16).
- `doentes`: Depois de tocar o atormentado, o irmão dele o abraça em 1,9 s (48-56); marca do corpo passa de sombra 0,6/poeira 0,5/roupa 0,55 para poeira 0,3/roupa 0,55 (10).

Lugares usados pelos passos (os outros 23 nomes estão no campo `lugares` do JSON):

| Lugar | x | z | y | X no Unreal (cm) | Y no Unreal (cm) | Z no Unreal (cm) |
|---|---|---|---|---|---|---|
| `porta` | -11,6 | 242,57 | — | -1160 | 24257 | terreno |
| `jarros` | -14,86 | 240,72 | — | -1486 | 24072 | terreno |
| `cabeceira` | -15,86 | 244,71 | — | -1586 | 24471 | terreno |
| `patio` | -13,93 | 242,78 | — | -1393 | 24278 | terreno |
| `fundo` | -11,4 | 232,6 | — | -1140 | 23260 | terreno |
| `diante` | -10,83 | 243,03 | — | -1083 | 24303 | terreno |

Página do fim: “A mulher que estava de cama voltou a servir a casa. À porta dela ficaram vizinhos que chegaram doentes e agora contam o que viveram.” (Narrativa do jogo); Bíblia Livre · Marcos 1:34 (trecho): “Ele curou muitos que se achavam mal de diversas…”.

Quem fica no mundo: `sogra` em `soleira`, diz “Entre quando quiser. Há pão no forno e água…”; `enfermo` em `banco`, diz “Vieram quatro para me trazer. Para voltar, não precisei…”; `atormentado` em `roda-1`, diz “Fazia muito tempo que eu não dormia uma noite…”; `irmao` em `roda-2`, diz “Trouxe meu irmão pelo braço. Agora é ele que…”; a lamparina `cama` em `luz-da-cama`; a lamparina `patio` em `luz-do-patio`. Pelo código: A porta da casa de Simão fica aberta e a lâmpada acesa ([HouseOfSimon.swift:58-62](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/HouseOfSimon.swift#L58-L62)).

### 6.3 `mc-deserto` — Ainda escuro

| Campo | Valor |
|---|---|
| Passagem | Marcos 1:35-39 |
| Lugar (texto da lista) | Cafarnaum e o monte acima do lago |
| Ordem na lista | 3 |
| Resumo na lista | “A casa dorme. Antes que alguém acorde, ele sai para um lugar onde não há ninguém.” (Narrativa do jogo) |
| Hora e tempo do começo | noite (`night`); bom (`fair`) |
| Conta como cura (`cura`) | não |
| Começo no jogo | x -16,35; z 244,3; rumo 32° |
| Começo no Unreal | X -1635; Y 24430; Z do terreno; Yaw 32 para malha com frente em −Y (-58 para seta em +X) |
| Abertura | Narrativa do jogo: “A cidade só foi para casa tarde da noite…” |
| Dados e código | [`ios/Dados/missoes/mc-deserto.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/Dados/missoes/mc-deserto.json), [`ios/Dados/missoes/textos/mc-deserto.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/Dados/missoes/textos/mc-deserto.json), `Episodes/BeforeDawn.swift` |

Pessoas, na ordem em que entram. Os quatro discípulos (`simao`, `andre`, `tiago`, `joao`) andam com Jesus e não estão nesta tabela.

| Nome | Rótulo na tela | Figura, em ordem de preferência | Entra no passo | Onde | Corpo |
|---|---|---|---|---|---|
| `sogra` | Sogra de Simão | `matriarca`, `feirante`; cor 3; 1,56 m | `sair` | `esteira` | `deitado` |
| `dorme-1` | Homem no pátio | `estivador`, `cordoeiro`; cor 2 | `sair` | `patio-norte` | `deitado` |
| `dorme-2` | Mulher no pátio | `moca`, `tecela`; cor 6; 1,6 m | `sair` | `patio-sul` | `deitado` |
| `dorme-3` | Viajante | `viajante`; cor 4 | `sair` | `parede-da-rua` | `deitado` |
| `dorme-4` | Velho de Magdala | `anciao`; cor 1; 1,64 m | `sair` | `meio-da-rua` | `deitado` |
| `dorme-5` | Mulher de Genesaré | `hortela`; cor 5 | `sair` | `esquina-da-rua` | `deitado` |
| `filha` | Mulher da última casa | `forneira`, `padeira`; cor 2 | `padeira` | `forno-da-filha` | — |
| `vigia` | Vigia do campo | `pastor`, `anciao`; cor 6; 1,66 m | `padeira` | `vigia` | `sentado`, `encolhido` |

| N.º | Passo (linha no JSON) | Tipo | Objetivo na tela | O que o jogador faz | O que encerra | O que se diz |
|---|---|---|---|---|---|---|
| 1 | `sair` (51) | `cena` | Saia sem acordar ninguém | Ver a nota da cena. | A cena decide (nota). | — |
| 2 | `padeira` (71) | `ir` | Suba até a última casa | Andar até `forno-da-filha`. | Jesus a até 3 m de `forno-da-filha`. | no fim — Narrativa do jogo (`filha`): “O senhor também não dorme? Eu asso o pão…”<br>no fim — Narrativa do jogo (`filha`): “Ele passa a noite lá em cima, vigiando o…” |
| 3 | `cesto` (89) | `levar` | Leve o pão ao vigia | Pegar `pao` em `cesto` e entregar a `vigia` com “Entregar o cesto” (alcance 1,8 m). | A entrega. | no fim — Narrativa do jogo (`vigia`): “Ainda está quente! Minha filha nunca se esquece do…”<br>no fim — Narrativa do jogo (`vigia`): “Lá para cima não mora ninguém. Só capim, pedra…” |
| 4 | `subir` (104) | `ir` | Suba até o lugar deserto | Andar até `deserto`. | Jesus a até 4 m de `deserto`. | ao abrir — Narrativa do jogo: “A cidade vai ficando pequena atrás dele. Daqui se…” |
| 5 | `orar` (124) | `gesto` | Ore | Botão “Orar” em `deserto` (raio 7 m): gesto `orar`, 17 s. | O toque aconteceu e a mão voltou. | — |
| 6 | `procuram` (137) | `cena`<br>hora: manhã (`morning`) | Deixe que o encontrem | Ver a nota da cena. | A cena decide (nota). | ao abrir — Narrativa do jogo (`andre`): “A esteira dele está fria. Ele saiu faz tempo.”<br>ao abrir — Narrativa do jogo (`simao`): “O vigia disse que alguém subiu por aqui, ainda…” |
| 7 | `acharam` (159) | `escutar` | Ouça Simão | Ficar a até 120 m de `deserto` e ouvir. | Tudo dito e ouvido, no mínimo 8 s. | ao abrir — Bíblia Livre · Marcos 1:36: “Simão e os que estavam com ele o seguiram.”<br>ao abrir — Bíblia Livre · Marcos 1:37: “Quando o acharam, disseram-lhe: Todos estão te procurando.” |
| 8 | `resposta` (172) | `escolher` | Escolha para onde olhar | Escolher: “Olhar para Corazim” (`corazim`); “Olhar para Betsaida” (`betsaida`); “Olhar para Magdala” (`magdala`). | Uma opção que segue. | ao abrir — Narrativa do jogo (`simao`): “A cidade inteira está na rua, perguntando por você…”<br>opção `corazim` — Narrativa do jogo (`andre`): “Corazim fica logo acima, atrás deste monte. Numa hora…”<br>opção `betsaida` — Narrativa do jogo (`simao`): “Betsaida é a minha terra e a de André…”<br>opção `magdala` — Narrativa do jogo (`tiago`): “Magdala fica na beira do lago, para aquele lado…”<br>no fim — Bíblia Livre · Marcos 1:38: “Jesus lhes respondeu: Vamos para as aldeias vizinhas, para…” |
| 9 | `caminho` (207) | `ir` | Tome o caminho das aldeias | Andar até `deserto`. Vão com ele: os quatro. | A cena decide (nota). | ao abrir — Narrativa do jogo (`tiago`): “Então não voltamos para a cidade. Está bem. A…”<br>no fim — Bíblia Livre · Marcos 1:39: “Ele pregava em suas sinagogas por toda a Galileia…” |

Notas da cena. Os números entre parênteses são linhas de `Episodes/BeforeDawn.swift`.

- `sair`: Sair da casa sem acordar os seis que dormem. Ruído = ((velocidade − 0,9)/1,6)² para velocidade acima de 0,9 m/s, alcance 2,7 m; inquietação sobe 0,55·ruído·proximidade por segundo e desce 0,13 por segundo (72-87). Em 0,5 a pessoa se mexe; em 1 acorda, senta e murmura uma fala autoral (7-9, 98-104). Ficar parado (menos de 0,35 m/s) por 2,6 s, ou afastar-se mais de 5 m, faz a pessoa dormir outra vez (90-96). Termina na `esquina`, raio 2,6 m, com ninguém acordado (185-187). Nada se perde.
- `padeira`: Dois pescadores descem para os barcos a 1,25 m/s; a menos de 5 m eles cumprimentam, uma vez, fato `saudou` (118-133).
- `orar`: No toque diz Mc 1:35 inteiro (139). A noite fica 7 s (`darkness`) e então o céu pede manhã; o dia corre a 0,2 do passo normal neste passo e no seguinte (18, 28, 142-146).
- `procuram`: Os quatro procuram do lado errado do morro. Depois de 4 s aparece "Erguer a mão" (gesto de bênção 2,6 s) (150-161). Eles também o veem a menos de 13 m ou sozinhos depois de 45 s (168-172). Sobem a 3,1 m/s. Termina com um deles a menos de 3,4 m, ou 40 s depois de visto (188-191).
- `resposta`: A escolha fica no fato `escolha:resposta`; decide o destino do passo seguinte (`para-corazim`, `para-betsaida`, `para-magdala`) (111, 196).
- `caminho`: Termina a 6 m do lugar escolhido (192).

Versículos que o código da cena manda dizer, com a etiqueta Bíblia Livre: Marcos 1:35 “De madrugada, ainda escuro, ele se…” (linha 139).

Lugares usados pelos passos (os outros 29 nomes estão no campo `lugares` do JSON):

| Lugar | x | z | y | X no Unreal (cm) | Y no Unreal (cm) | Z no Unreal (cm) |
|---|---|---|---|---|---|---|
| `esquina` | -14,2 | 227,5 | — | -1420 | 22750 | terreno |
| `forno-da-filha` | -107,6 | 72,7 | — | -10760 | 7270 | terreno |
| `cesto` | -106,7 | 73,7 | — | -10670 | 7370 | terreno |
| `deserto` | -205 | -32 | — | -20500 | -3200 | terreno |

Página do fim: “Ele não voltou para onde já o esperavam. Foi para onde ainda não o conheciam.” (Narrativa do jogo); Bíblia Livre · Marcos 1:38 (trecho): “Vamos para as aldeias vizinhas, para que eu também…”.

Quem fica no mundo: `vigia` em `vigia`, também à noite, diz “Eu o vi subir quando ainda era noite, e…”; `filha` em `forno-da-filha`, diz “Meu pai desceu contando que o senhor levou o…”.

### 6.4 `mc-leproso` — Se quiseres

| Campo | Valor |
|---|---|
| Passagem | Marcos 1:40-45 |
| Lugar (texto da lista) | Estrada ao norte de Cafarnaum |
| Ordem na lista | 4 |
| Resumo na lista | “Chove na estrada das aldeias. Fora da cidade vive um homem de quem ninguém pode chegar perto.” (Narrativa do jogo) |
| Hora e tempo do começo | manhã (`morning`); chuva (`rain`) |
| Conta como cura (`cura`) | sim |
| Começo no jogo | x -16,2; z -141,5; rumo 20° |
| Começo no Unreal | X -1620; Y -14150; Z do terreno; Yaw 20 para malha com frente em −Y (-70 para seta em +X) |
| Abertura | Narrativa do jogo: “Eles voltam das aldeias. Quando a última subida termina…” |
| Dados e código | [`ios/Dados/missoes/mc-leproso.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/Dados/missoes/mc-leproso.json), [`ios/Dados/missoes/textos/mc-leproso.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/Dados/missoes/textos/mc-leproso.json), `Episodes/OutsideTheTown.swift` |

Pessoas, na ordem em que entram. Os quatro discípulos (`simao`, `andre`, `tiago`, `joao`) andam com Jesus e não estão nesta tabela.

| Nome | Rótulo na tela | Figura, em ordem de preferência | Entra no passo | Onde | Corpo |
|---|---|---|---|---|---|
| `mulher` | Mulher da última casa | `moca`, `tecela`; cor 6; 1,6 m | `cesto` | `mulher` | `encolhido` |
| `homem` | Homem do abrigo | `viajante`; cor 7 | `cesto` | `abrigo` | `sentado`, `encolhido` |
| `caminhantes` | Um dos que vieram | grupo de 5 (`elenco` 9) | `cesto` | vem de `casas` | — |
| `povo` | — | grupo de 15 (`elenco` 21) | `fama` | vem de `encosta-1` | — |
| `de-longe` | — | grupo de 6 (`elenco` 40) | `deserto` | vem de `encosta-3` para `roda` | — |

| N.º | Passo (linha no JSON) | Tipo | Objetivo na tela | O que o jogador faz | O que encerra | O que se diz |
|---|---|---|---|---|---|---|
| 1 | `cesto` (35) | `levar` | Leve o cesto até o lugar combinado | Pegar `frutas` em `cesto` e pôr em `pedra`. Vão com ele: os quatro. | A coisa no chão, inteira, a até 2,2 m de `pedra`. | ao abrir — Narrativa do jogo (`mulher`): “O senhor vai para o norte? Então me ajude…”<br>ao abrir — Narrativa do jogo (`mulher`): “São figos, e um manto seco por baixo. Eu…”<br>ao abrir — Narrativa do jogo (`mulher`): “Só não chegue perto dele. Ninguém pode. Faz sete…”<br>no fim — Narrativa do jogo (`caminhantes#1`): “É aqui. Daqui para a frente ninguém vai.” |
| 2 | `medo` (59) | `escolher` | Decida o que fazer com os que vieram | Escolher: “Ir com todos até ele” (`todos`, o passo continua); “Chamar o homem para descer” (`chamar`, o passo continua); “Pedir que esperem aqui” (`sozinho`). | Uma opção que segue. | ao abrir — Narrativa do jogo (`caminhantes#2`): “Ele tem lepra. A lei manda que viva fora…”<br>opção `todos` — Narrativa do jogo (`homem`): “Não! Fiquem longe! Não quero que ninguém adoeça por…”<br>opção `todos` — Narrativa do jogo: “Tanta gente junta o assustou. Ele recuou para mais…”<br>opção `chamar` — Narrativa do jogo (`homem`): “Eu não posso descer até aí! Ainda tem gente…”<br>opção `sozinho` — Narrativa do jogo (`caminhantes#1`): “Sozinho, na chuva, até um leproso? Está bem. A…” |
| 3 | `perto` (94) | `cena` | Chegue perto do homem | Ver a nota da cena. | A cena decide (nota). | — |
| 4 | `tocar` (107) | `cuidar` | Responda ao homem | Botão “Estender a mão e tocá-lo” em `homem` (alcance 1,9 m): gesto `mao`, parte `testa`, 4,4 s. | O toque aconteceu e a mão voltou. | no toque — Bíblia Livre · Marcos 1:41: “E Jesus, movido de compaixão, estendeu a mão, tocou-o…”<br>no toque — Bíblia Livre · Marcos 1:42: “Quando disse isso, logo a lepra saiu dele, e…” |
| 5 | `manto` (122) | `levar` | Entregue o cesto na mão dele | Pegar `frutas` em `pedra` e entregar a `homem` com “Entregar nas mãos dele” (alcance 1,8 m). | A entrega. | ao abrir — Narrativa do jogo (`homem`): “Olhe a minha mão. Olhe! É a mão que…”<br>no fim — Narrativa do jogo (`homem`): “Faz sete anos que eu pego tudo do chão…” |
| 6 | `aviso` (139) | `escutar`<br>tempo: vento (`windy`) | Despeça o homem | Ouvir. | Tudo dito e ouvido, no mínimo 12 s. | ao abrir — Bíblia Livre · Marcos 1:43: “Jesus advertiu-o, e logo o despediu,”<br>ao abrir — Bíblia Livre · Marcos 1:44: “dizendo-lhe: Cuidado, não digas nada a ninguém. Mas vai…” |
| 7 | `fama` (151) | `abrir` | Saia para um lugar deserto | Atravessar `povo` até `retiro`. Botão “Pedir passagem” quando alguém fecha a passagem a menos de 2,3 m. Vão com ele: nenhum dos quatro. | Jesus a até 3,5 m de `retiro`. | ao abrir — Bíblia Livre · Marcos 1:45 (trecho): “Porém, quando ele saiu, começou a anunciar muitas coisas…” |
| 8 | `deserto` (169) | `gesto`<br>hora: entardecer (`sunset`)<br>tempo: bom (`fair`) | Receba os que vieram | Botão “Receber os que vieram” em `retiro` (raio 5 m): gesto `ensinar`, 6 s. Vão com ele: os quatro. | O toque aconteceu e a mão voltou. | no fim — Bíblia Livre · Marcos 1:45 (trecho): “Jesus já não podia entrar publicamente na cidade; em…” |

Notas da cena. Os números entre parênteses são linhas de `Episodes/OutsideTheTown.swift`.

- `cesto`: Sentado, ele se levanta quando Jesus está a menos de 48 m; quando Jesus chega a menos de 13 m da pedra grita "Impuro! Impuro! Não cheguem perto!" e os companheiros param (69-78).
- `medo`: `todos`: o grupo avança até 9 m dele, ele foge a 1,7 m/s e o grupo volta depois de 7 s (82-102). `chamar`: ele cobre o rosto 4 s (89). As duas opções não seguem adiante (`segue: false`); só `sozinho` encerra o passo.
- `perto`: Correr perto dele (acima de 2,6 m/s a menos de 24 m) soma medo 0,8 por segundo; medo cai 0,3 por segundo; em 1 ele recua 11 m a 2,3 m/s (122-129). Andar para ele a menos de 4,6 m o faz recuar 2,6 m (131). Parado (menos de 0,3 m/s) a menos de 12 m por 1,7 s, ele vem sozinho a 0,9 m/s (132-137). A menos de 1,6 m ele ajoelha e diz Mc 1:40 (113, 148-154). Termina com ele ajoelhado e a fala acabada (156-159).
- `tocar`: 2,2 s depois do toque as feridas somem com constante 0,75 por segundo; a sujeira 0,4 e a roupa rasgada 0,8 ficam até o manto (53, 174-175). Um companheiro diz a fala autoral "Ele encostou a mão no homem..." (178).
- `fama`: O povo fecha a estrada em volta dele a cada 2,4 s, raio 1,5 m (191-196).

Versículos que o código da cena manda dizer, com a etiqueta Bíblia Livre: Marcos 1:40 “Um leproso aproximou-se dele, rogando-lhe, pondo-se…” (linha 153).

Lugares usados pelos passos (os outros 14 nomes estão no campo `lugares` do JSON):

| Lugar | x | z | y | X no Unreal (cm) | Y no Unreal (cm) | Z no Unreal (cm) |
|---|---|---|---|---|---|---|
| `cesto` | -15,3 | -145,3 | — | -1530 | -14530 | terreno |
| `pedra` | -22 | -190 | — | -2200 | -19000 | terreno |
| `retiro` | -72 | -236 | — | -7200 | -23600 | terreno |

Página do fim: “O homem que vivia fora voltou para casa. Quem o tocou é que ficou do lado de fora da cidade.” (Narrativa do jogo); Bíblia Livre · Marcos 1:41: “E Jesus, movido de compaixão, estendeu a mão, tocou-o…”.

Quem fica no mundo: `homem` em `casa-dele`, diz “Fui ao sacerdote, como ele mandou. Olharam as minhas…”; `mulher` em `mulher`, diz “Hoje eu mesma pus o pão na mão dele…”. Pelo código: Ao ser reencontrado ele trabalha ao lado da própria porta ([OutsideTheTown.swift:199](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/OutsideTheTown.swift#L199)).

### 6.5 `mc-telhado` — Pelo telhado

![Dentro de uma casa cheia de gente, Jesus, de costas, olha para o teto aberto, por onde descem com cordas uma cama com um homem deitado.](../imagens/jogo/14-missao-pelo-telhado.jpg)

*A missão "Pelo telhado" (Marcos 2:1-12), dentro da casa. Jogo do iPhone, desenhado na prévia do PC.*

| Campo | Valor |
|---|---|
| Passagem | Marcos 2:1-12 |
| Lugar (texto da lista) | Uma casa de Cafarnaum perto da praia |
| Ordem na lista | 5 |
| Resumo na lista | “A casa está tão cheia que ninguém mais entra. Quatro homens trazem um amigo que não anda.” (Narrativa do jogo) |
| Hora e tempo do começo | manhã (`morning`); bom (`fair`) |
| Conta como cura (`cura`) | sim |
| Começo no jogo | x 24,3; z 353; rumo 0° |
| Começo no Unreal | X 2430; Y 35300; Z do terreno; Yaw 0 para malha com frente em −Y (-90 para seta em +X) |
| Abertura | Bíblia Livre · Marcos 2:1 (trecho): “Dias depois, Jesus entrou outra vez em Cafarnaum,” |
| Dados e código | [`ios/Dados/missoes/mc-telhado.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/Dados/missoes/mc-telhado.json), [`ios/Dados/missoes/textos/mc-telhado.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/Dados/missoes/textos/mc-telhado.json), `Episodes/ThroughTheRoof.swift` |

Pessoas, na ordem em que entram. Os quatro discípulos (`simao`, `andre`, `tiago`, `joao`) andam com Jesus e não estão nesta tabela.

| Nome | Rótulo na tela | Figura, em ordem de preferência | Entra no passo | Onde | Corpo |
|---|---|---|---|---|---|
| `pescador` | Pescador do cais | `estivador`, `pescador`; cor 3 | `chegar` | `cais-lado` | — |
| `vindos` | Um do cais | grupo de 6 (`elenco` 21) | `chegar` | `praia` | — |
| `corte` | Homem da porta | grupo de 8 (`elenco` 3) | `chegar` | vem de `vila-1` para `patio` | — |
| `rua` | Vizinho | grupo de 7 (`elenco` 11) | `chegar` | vem de `vila-2` para `fora` | — |
| `sob-1` | Velho pescador | `anciao`; cor 2; 1,64 m | `entrar` | `sob-1` | `sentado` |
| `sob-2` | Moço de Corazim | `estivador`, `cordoeiro`; cor 4; 1,72 m | `entrar` | `sob-2` | `sentado` |
| `sob-3` | Mulher de Betsaida | `matriarca`, `hortela`; cor 1; 1,58 m | `entrar` | `sob-3` | `sentado` |
| `sob-4` | Vizinha | `moca`, `tecela`; cor 6; 1,6 m | `entrar` | `sob-4` | `sentado` |
| `esq-1` | Pescador de Magdala | `pescador`; cor 5; 1,71 m | `entrar` | `esq-1` | `sentado` |
| `esq-2` | Oleiro | `oleiro`; cor 2; 1,7 m | `entrar` | `esq-2` | `sentado` |
| `esq-3` | Mulher de Genesaré | `matriarca`, `feirante`; cor 3; 1,57 m | `entrar` | `esq-3` | `sentado` |
| `escriba-1` | Escriba | `escriba`; cor 1 | `entrar` | `escriba-1` | `sentado` |
| `escriba-2` | Escriba mais velho | `anciao`; cor 4; 1,67 m | `entrar` | `escriba-2` | `sentado` |
| `escriba-3` | Escriba de Jerusalém | `viajante`, `escriba`; cor 2 | `entrar` | `escriba-3` | `sentado` |
| `dona` | Dona da casa | `feirante`; cor 4; 1,6 m | `entrar` | `dela` | — |
| `soleira-1` | Homem na porta | `pescador`; cor 2; 1,76 m | `ensinar` | vem de `fora` para `soleira-1` | — |
| `soleira-2` | Mulher na porta | `hortela`; cor 5; 1,6 m | `ensinar` | vem de `rua` para `soleira-2` | — |
| `paralitico` | Homem do leito | `cordoeiro`; cor 5; 1,7 m | `ensinar` | `de-longe` | `deitado` |
| `leito` | Um dos quatro | maca com quatro carregadores (`elenco` 2), leva `paralitico` | `ensinar` | `de-longe` | — |

| N.º | Passo (linha no JSON) | Tipo | Objetivo na tela | O que o jogador faz | O que encerra | O que se diz |
|---|---|---|---|---|---|---|
| 1 | `chegar` (63) | `ir` | Suba até a casa onde o esperam | Andar até `rua`. Vão com ele: os quatro. | Jesus a até 3,2 m de `rua`. | ao abrir — Narrativa do jogo (`pescador`): “Olhem quem voltou! Corram, avisem a rua de cima!”<br>no fim — Bíblia Livre · Marcos 2:1 (trecho): “e ouviu-se que estava em casa.” |
| 2 | `entrar` (88) | `abrir` | Entre na casa | Atravessar `corte` até `lugar-dele`. Botão “Pedir passagem” quando alguém fecha a passagem a menos de 2,3 m. | Jesus a até 1,3 m de `lugar-dele`. | no fim — Narrativa do jogo (`dona`): “Entre, entre! Onde cabem trinta, cabem trinta e um.”<br>no fim — Bíblia Livre · Marcos 2:2 (trecho): “Logo juntaram-se tantos, que nem mesmo perto da porta…” |
| 3 | `ensinar` (122) | `cena` | Ensine os que vieram | Ver a nota da cena. | A cena decide (nota). | — |
| 4 | `espaco` (136) | `cena` | Tire dali quem está embaixo do buraco | Ver a nota da cena. | A cena decide (nota). | ao abrir — Narrativa do jogo (`dona`): “Meu telhado!”<br>ao abrir — Narrativa do jogo (`leito#1`): “Perdão, dona! Amanhã a gente conserta!”<br>no fim — Bíblia Livre · Marcos 2:4 (trecho): “Como não podiam se aproximar dele por causa da…”<br>se o tempo acaba — Narrativa do jogo: “Um torrão grande caiu no meio da sala e…” |
| 5 | `cordas` (153) | `cena` | Ajude o leito a descer sem virar | Ver a nota da cena. | A cena decide (nota). | ao abrir — Narrativa do jogo (`leito#2`): “Devagar agora. Todos juntos. Ele não pode se segurar.”<br>no fim — Bíblia Livre · Marcos 2:4 (trecho): “e baixaram por ele o leito em que jazia…” |
| 6 | `perdao` (167) | `gesto` | Fale ao homem do leito | Botão “Falar ao homem do leito” em `leito` (raio 2,6 m): gesto `ensinar`, 4,2 s. | O toque aconteceu e a mão voltou. | ao abrir — Narrativa do jogo: “Quatro rostos aparecem no buraco, sujos de barro. Nenhum…”<br>no fim — Bíblia Livre · Marcos 2:5: “Quando Jesus viu a fé deles, disse ao paralítico…” |
| 7 | `rostos` (185) | `procurar` | Veja quem ficou calado | Procurar `escriba-2` no círculo de 4,5 m em volta de `leito`. Botão “Olhar para ele”, alcance 2,2 m. Outros que respondem: `sob-1`, `esq-3`. | Falar com `escriba-2`. | com `sob-1` — Narrativa do jogo (`sob-1`): “Perdoados? Ele disse perdoados?”<br>com `esq-3` — Narrativa do jogo (`esq-3`): “Eu queria que ele dissesse isso para mim também.”<br>no fim — Bíblia Livre · Marcos 2:6: “E estavam ali sentados alguns escribas, que pensavam em…”<br>no fim — Bíblia Livre · Marcos 2:7: “Por que este homem fala essas blasfêmias? Quem pode…”<br>no fim — Narrativa do jogo: “Nenhum dos três disse isso em voz alta.” |
| 8 | `pergunta` (216) | `gesto` | Responda ao que eles não disseram | Botão “Perguntar aos escribas” em `leito` (raio 4,5 m): gesto `ensinar`, 4,2 s. | O toque aconteceu e a mão voltou. | no fim — Bíblia Livre · Marcos 2:8: “Imediatamente Jesus percebeu em seu espírito que assim pensavam…”<br>no fim — Bíblia Livre · Marcos 2:9: “O que é mais fácil? Dizer ao paralítico: “Os…” |
| 9 | `levanta` (232) | `cuidar` | Mande que ele se levante | Botão “Mandar que se levante” em `paralitico` (alcance 3,3 m): gesto `ordem`, 2,6 s. | A cena decide (nota). | ao abrir — Bíblia Livre · Marcos 2:10: “Mas para que saibais que o Filho do homem…”<br>no toque — Bíblia Livre · Marcos 2:11: “A ti eu digo: levanta-te, toma o teu leito…” |
| 10 | `saida` (249) | `acompanhar` | Saia com ele | Andar com `paralitico`, que vai a 1,05 m/s até `fim-dele`. | `paralitico` a menos de 0,9 m do lugar e Jesus a até 4,6 m. | ao abrir — Bíblia Livre · Marcos 2:12 (trecho): “E logo ele se levantou, tomou o leito, e…”<br>no fim — Bíblia Livre · Marcos 2:12 (trecho): “de tal maneira, que todos ficaram admirados, e glorificaram…”<br>no fim — Narrativa do jogo (`paralitico`): “Vocês carregaram o leito até aqui. Para casa, quem…”<br>no fim — Narrativa do jogo (`leito#1`): “E amanhã a gente volta. Tem um telhado para…” |

Notas da cena. Os números entre parênteses são linhas de `Episodes/ThroughTheRoof.swift`.

- `ensinar`: Encadeamento: "Ensinar" (4,6 s; no toque Mc 2:2 parte "e ele lhes falava a palavra."), quadro de 15 s na porta com Mc 2:3 e três falas autorais, "Continuar a ensinar", quadro de 7,5 s da escada enquanto o leito sobe em 6,6 s, quadro de 5 s no telhado, primeiros torrões caem (185-258). Termina no último estado e sem fala (124).
- `espaco`: Quatro pessoas sentadas embaixo do buraco (`sob-1` a `sob-4`): "Fazer sinal para que saia", alcance 2,1 m, gesto 0,5 s; cada uma vai a 1,05 m/s para seu lugar e diz uma fala autoral (9-11, 174-175, 341-350). Termina com as quatro fora (125). Limite 55 s: cai mais barro (385-389) e o passo recomeça.
- `cordas`: O leito desce 0,21 m/s. Em três alturas (2,55; 1,75; 1,05 m) uma corda corre num canto (13, 437-440): Jesus vai até o canto (alcance 1,6 m) e ergue a mão 0,9 s, "Erguer a mão: devagar" (176-207). A folga cresce 0,062 m/s; acima de 0,4 m eles puxam o leito de volta por 2,2 s a 0,3 m/s e o canto recomeça (415-443). Não há limite de tempo. Termina com o leito no chão (126, 442).
- `levanta`: Sequência depois do toque: em 3 s ele está de pé, 2,2 s olha as mãos, agacha e enrola o leito 2,4 s, põe no ombro (486-509). Termina com o leito no ombro (127).
- `saida`: O povo abre um corredor de 1,35 m no pátio e 1,6 m na rua (92-94); os quatro descem a escada e esperam (549-561). No fim ele deita o leito e o amigo mais próximo o abraça (533-547).

Versículos que o código da cena manda dizer, com a etiqueta Bíblia Livre: Marcos 2:3 “E vieram a ele uns que…” (linha 226).

Lugares usados pelos passos (os outros 41 nomes estão no campo `lugares` do JSON):

| Lugar | x | z | y | X no Unreal (cm) | Y no Unreal (cm) | Z no Unreal (cm) |
|---|---|---|---|---|---|---|
| `rua` | -10,37 | 320,62 | — | -1037 | 32062 | terreno |
| `lugar-dele` | -18,52 | 321,12 | — | -1852 | 32112 | terreno |
| `leito` | -18,34 | 318,52 | — | -1834 | 31852 | terreno |
| `fim-dele` | -8,27 | 319,84 | — | -827 | 31984 | terreno |

Página do fim: “Naquela tarde ele desceu a rua com o leito nas costas, e quem estava na porta de casa se levantou para ver. O Evangelho não diz de quem era a casa cheia: esta, perto da praia, é uma escolha do jogo.” (Narrativa do jogo); Bíblia Livre · Marcos 2:12 (trecho): “Nunca vimos algo assim.”.

Quem fica no mundo: `paralitico` em `escada`, diz “Quem fez o buraco conserta o buraco. Eu amasso…”; `amigo-1` em `escada-2`, diz “A ideia do telhado foi minha. A dona da…”; `amigo-2` em `telhado`; `dona` em `dona-fica`, diz “Todo mundo que passa pergunta pelo buraco. Eu mostro…”. Pelo código: O telhado fica remendado: barro novo sobre o buraco de 2,6 × 1,0 m ([ThroughTheRoof.swift:104-107](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/ThroughTheRoof.swift#L104-L107)).

### 6.6 `mc-levi` — A mesa de Levi

| Campo | Valor |
|---|---|
| Passagem | Marcos 2:13-17 |
| Lugar (texto da lista) | Cafarnaum |
| Ordem na lista | 6 |
| Resumo na lista | “No caminho do cais, todos passam longe do homem que cobra os impostos. Hoje alguém para diante da mesa dele.” (Narrativa do jogo) |
| Hora e tempo do começo | manhã (`morning`); bom (`fair`) |
| Conta como cura (`cura`) | não |
| Começo no jogo | x -7,8; z 292; rumo 185° |
| Começo no Unreal | X -780; Y 29200; Z do terreno; Yaw 185 para malha com frente em −Y (95 para seta em +X) |
| Abertura | Bíblia Livre · Marcos 2:13: “Jesus voltou a sair para o mar; toda a…” |
| Dados e código | [`ios/Dados/missoes/mc-levi.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/Dados/missoes/mc-levi.json), [`ios/Dados/missoes/textos/mc-levi.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/Dados/missoes/textos/mc-levi.json), `Episodes/TollByTheRoad.swift` |

Pessoas, na ordem em que entram. Os quatro discípulos (`simao`, `andre`, `tiago`, `joao`) andam com Jesus e não estão nesta tabela.

| Nome | Rótulo na tela | Figura, em ordem de preferência | Entra no passo | Onde | Corpo |
|---|---|---|---|---|---|
| `povo` | Morador | grupo de 15 (`elenco` 2) | `praia` | `rua-cima` | — |
| `pescador` | Pescador | `anciao`; cor 5; 1,66 m | `praia` | `beira` | — |
| `levi` | Levi | `mercador`, `escriba`; cor 4 | `praia` | `banco-levi` | `banco:0.5` |
| `cobrador` | Cobrador | `viajante`; cor 6 | `praia` | `banco-2` | `banco:0.5` |
| `fila` | Homem da fila | grupo de 4 (`elenco` 20) | `praia` | `fila-1` | — |
| `carregador` | Carregador | `estivador`, `cordoeiro`; cor 1 | `casa` | `fora-1` | `cruzados` |
| `malvista` | Vizinha malvista | `tintureira`, `hortela`; cor 7 | `casa` | `fora-2` | — |
| `tropeiro` | Tropeiro | `pastor`, `oleiro`; cor 3 | `casa` | `fora-3` | — |
| `escriba` | Escriba | `escriba`; cor 0 | `escribas` | vem de `rua-leste` para `escriba-1` | `cruzados` |
| `fariseu` | Fariseu | `mestre`, `anciao`; cor 2 | `escribas` | vem de `rua-leste` para `escriba-2` | — |

| N.º | Passo (linha no JSON) | Tipo | Objetivo na tela | O que o jogador faz | O que encerra | O que se diz |
|---|---|---|---|---|---|---|
| 1 | `praia` (49) | `ir` | Vá até a beira do lago | Andar até `margem`. Vão com ele: os quatro. | Jesus a até 2 m de `margem`. | — |
| 2 | `ensino` (65) | `esperar` | Ensine quem veio até o lago | Botão “Ensinar a multidão” em `margem` (raio 3 m); depois o tempo passa. | 9 s depois do início. | ao abrir — Narrativa do jogo: “Os da frente se sentam na areia, para que…”<br>no fim — Narrativa do jogo (`pescador`): “O senhor vai para o lado do cais? Tenho…” |
| 3 | `cesto` (84) | `levar` | Leve o cesto do pescador ao posto de impostos | Pegar `cesto` em `cesto` e pôr em `balcao`. | A coisa no chão, inteira, a até 1,6 m de `balcao`. | ao abrir — Narrativa do jogo (`pescador`): “Uma parte de tudo o que sai do lago…”<br>no fim — Narrativa do jogo (`cobrador`): “Pode deixar aí. Está anotado. O próximo!” |
| 4 | `chamado` (104) | `cuidar` | Pare diante da mesa de Levi | Botão “Chamar Levi” em `levi` (alcance 3,2 m): gesto `convite`, 2,6 s. | O toque aconteceu e a mão voltou. | no toque — Bíblia Livre · Marcos 2:14: “E enquanto passava, ele viu Levi, filho de Alfeu…” |
| 5 | `casa` (118) | `acompanhar` | Vá com Levi até a casa dele | Andar com `levi`, que vai a 1,35 m/s até `porta`. | `levi` a menos de 0,9 m do lugar e Jesus a até 4,4 m. | ao abrir — Narrativa do jogo (`fila#1`): “O Levi largou a mesa? No meio da manhã?”<br>ao abrir — Narrativa do jogo (`levi`): “Deixei as moedas onde estavam. Alguém vai contá-las, e…”<br>ao abrir — Narrativa do jogo (`levi`): “O senhor entraria na minha casa? Faz anos que…”<br>no fim — Narrativa do jogo (`levi`): “Entrem todos. Hoje a mesa é para quem quiser.” |
| 6 | `lugares` (144) | `cena` | Chame para dentro quem ficou na rua | Ver a nota da cena. | A cena decide (nota). | — |
| 7 | `mesa` (160) | `cena` | Sente-se à mesa e parta o pão | Ver a nota da cena. | A cena decide (nota). | no fim — Bíblia Livre · Marcos 2:15: “E aconteceu que enquanto estava sentado à mesa na…” |
| 8 | `escribas` (174) | `escutar` | Ouça o que dizem à porta | Ficar a até 9 m de `mesa` e ouvir. | Tudo dito e ouvido, no mínimo o tempo de leitura das falas. | ao abrir — Bíblia Livre · Marcos 2:16: “Quando os escribas e os fariseus o viram comer…”<br>no fim — Narrativa do jogo: “O carregador escuta. Pousa o pão, levanta-se e sai…” |
| 9 | `resposta` (191) | `procurar` | Responda a quem ficou à porta | Procurar `escriba` no círculo de 4 m em volta de `soleira`. Botão “Responder aos escribas”, alcance 2,2 m. | Falar com `escriba`. | no fim — Bíblia Livre · Marcos 2:17: “Jesus ouviu e lhes respondeu: Os que têm saúde…” |
| 10 | `ausente` (204) | `levantar` | Encontre quem saiu da mesa | Botão “Tomar pela mão” em `carregador` (alcance 1,9 m): toma a mão e ergue, 2,4 s. | O toque aconteceu e a mão voltou. | no toque — Narrativa do jogo (`carregador`): “Eu ouvi o que disseram de mim. O senhor…” |
| 11 | `volta` (220) | `conduzir` | Volte com ele para a casa de Levi | Levar `carregador` até `mesa`; quem é levado vem atrás de Jesus. | Jesus a até 2,4 m do lugar e `carregador` a menos de 6,4 m. | no fim — Narrativa do jogo (`levi`): “Abram espaço! Este lugar é dele, e o pão…” |

Notas da cena. Os números entre parênteses são linhas de `Episodes/TollByTheRoad.swift`.

- `ensino`: A gente senta na areia um a um, a partir de 0,8 s (70-76).
- `lugares`: Três que olham da rua: `carregador`, `malvista`, `tropeiro`. "Chamar para a mesa", alcance 2,6 m, 1,5 s; cada um responde uma fala autoral e depois de 3,2 s vai sentar a 1,0 m/s (17, 113, 130-154). Fato `chamados`. Quem fica no lugar deles recebe "Dê um passo para o lado" (173, 183). Termina com os três sentados e sem fala (158).
- `mesa`: "Sentar-se à mesa" (alcance 1,2 m do banco), depois sentado "Partir o pão" 4,2 s; fato `pao` (114-128). Termina com o pão partido (159).
- `escribas`: No fim o carregador põe o pão na mesa e sai a 1,35 m/s antes que alguém fale com ele (185-191).

Lugares usados pelos passos (os outros 25 nomes estão no campo `lugares` do JSON):

| Lugar | x | z | y | X no Unreal (cm) | Y no Unreal (cm) | Z no Unreal (cm) |
|---|---|---|---|---|---|---|
| `margem` | -8,5 | 331 | — | -850 | 33100 | terreno |
| `cesto` | -3,4 | 329,2 | — | -340 | 32920 | terreno |
| `balcao` | 27,1 | 313,5 | — | 2710 | 31350 | terreno |
| `porta` | -49,84 | 299,3 | — | -4984 | 29930 | terreno |
| `mesa` | -51,4 | 304,07 | — | -5140 | 30407 | terreno |
| `soleira` | -49,84 | 300,3 | — | -4984 | 30030 | terreno |

Página do fim: “Levi deixou a mesa dos impostos e abriu a mesa de casa. Gente que ninguém convidava tem agora um lugar nela. O Evangelho não diz onde ficavam o posto e a casa: esses lugares são do jogo.” (Narrativa do jogo); Bíblia Livre · Marcos 2:17 (trecho): “Eu não vim para chamar os justos, mas sim…”.

Quem fica no mundo: `carregador` em `areia`, diz “Levi rasgou a conta que eu devia. Agora trabalho…”; `levi` em `frente-da-casa`, diz “Deixei uma mesa e ganhei outra. Entre! Sempre cabe…”; `malvista` em `fora-2`, diz “Hoje me cumprimentaram na rua. Pelo nome.”; `cobrador` em `banco-levi`, diz “Fiquei no lugar do Levi. Conto as moedas na…”.

### 6.7 `mc-mao` — A mão que ele escondia

| Campo | Valor |
|---|---|
| Passagem | Marcos 3:1-6 |
| Lugar (texto da lista) | Cafarnaum |
| Ordem na lista | 7 |
| Resumo na lista | “Sábado de chuva na sinagoga. No banco da parede, um pedreiro cobre a mão direita com a esquerda para que ninguém pergunte.” (Narrativa do jogo) |
| Hora e tempo do começo | manhã (`morning`); chuva (`rain`) |
| Conta como cura (`cura`) | sim |
| Começo no jogo | x -42,5; z 190,4; rumo 285° |
| Começo no Unreal | X -4250; Y 19040; Z do terreno; Yaw 285 para malha com frente em −Y (195 para seta em +X) |
| Abertura | Narrativa do jogo: “Sábado de chuva. As oficinas estão fechadas, os barcos…” |
| Dados e código | [`ios/Dados/missoes/mc-mao.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/Dados/missoes/mc-mao.json), [`ios/Dados/missoes/textos/mc-mao.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/Dados/missoes/textos/mc-mao.json), `Episodes/WitheredHand.swift` |

Pessoas, na ordem em que entram. Os quatro discípulos (`simao`, `andre`, `tiago`, `joao`) andam com Jesus e não estão nesta tabela.

| Nome | Rótulo na tela | Figura, em ordem de preferência | Entra no passo | Onde | Corpo |
|---|---|---|---|---|---|
| `construtor` | Velho construtor | `anciao`; cor 5; 1,64 m | `rua` | `rua` | — |
| `homem` | Pedreiro | `estivador`, `cordoeiro`; cor 1 | `rua` | `lugar-homem` | `banco:0.42`, `esconde-mao` |
| `tecelao` | Tecelão | `viajante`; cor 7 | `rua` | `lugar-tecelao` | `banco:0.42` |
| `velho` | Pescador | `pescador`; cor 4 | `rua` | `lugar-velho` | `banco:0.42` |
| `chefe` | Chefe da sinagoga | `mestre`, `escriba`; cor 0 | `rua` | `lugar-chefe` | `banco:0.42` |
| `calado-1` | Fariseu | `escriba`; cor 2 | `rua` | `lugar-1` | `banco:0.42` |
| `calado-2` | Fariseu | `mercador`, `anciao`; cor 6 | `rua` | `lugar-2` | `banco:0.42` |
| `calado-3` | Fariseu | `mestre`, `oleiro`; cor 3 | `rua` | `lugar-3` | `banco:0.42` |

| N.º | Passo (linha no JSON) | Tipo | Objetivo na tela | O que o jogador faz | O que encerra | O que se diz |
|---|---|---|---|---|---|---|
| 1 | `rua` (49) | `acompanhar` | Acompanhe o velho construtor até a sinagoga | Andar com `construtor`, que vai a 0,8 m/s até `fora`. | `construtor` a menos de 0,9 m do lugar e Jesus a até 4,4 m. | ao abrir — Narrativa do jogo (`construtor`): “Levantei metade das paredes desta rua, senhor. Agora mal…”<br>ao abrir — Narrativa do jogo (`construtor`): “Tive um bom aprendiz. As mãos dele achavam o…” |
| 2 | `degraus` (79) | `cuidar` | Ampare o velho construtor nos degraus | Botão “Amparar o velho construtor” em `construtor` (alcance 1,9 m): gesto `mao`, parte `ombro`, 1,8 s. | O toque aconteceu e a mão voltou. | ao abrir — Narrativa do jogo (`construtor`): “Fui eu que assentei estes degraus. Com chuva, nem…” |
| 3 | `banco` (94) | `conduzir` | Leve o velho construtor ao lugar dele | Levar `construtor` até `ate-mestre`; quem é levado vem atrás de Jesus. | Jesus a até 1,8 m do lugar e `construtor` a menos de 5,8 m. | no fim — Bíblia Livre · Marcos 3:1: “Jesus entrou outra vez na sinagoga; e estava ali…” |
| 4 | `homem` (113) | `procurar` | Encontre o homem da mão definhada | Procurar `homem` no círculo de 9 m em volta de `meio`. Botão “Falar com ele”, alcance 2,2 m. Outros que respondem: `tecelao`, `velho`, `chefe`. | Falar com `homem`. | com `tecelao` — Narrativa do jogo (`tecelao`): “As minhas estão aqui, manchadas de tinta. O senhor…”<br>com `velho` — Narrativa do jogo (`velho`): “O pedreiro? Chega antes de todos e senta do…”<br>com `chefe` — Narrativa do jogo (`chefe`): “Seja bem-vindo, mestre. O sábado acaba quando o sol…”<br>no fim — Narrativa do jogo (`homem`): “Esta mão assentava pedra. Um dia secou, e eu…”<br>no fim — Bíblia Livre · Marcos 3:2: “E prestavam atenção nele, se o curaria no sábado…” |
| 5 | `meio` (132) | `cena` | Chame o pedreiro para o meio | Ver a nota da cena. | A cena decide (nota). | — |
| 6 | `pergunta` (141) | `cena` | Pergunte a quem observa | Ver a nota da cena. | A cena decide (nota). | no fim — Bíblia Livre · Marcos 3:4 (trecho): “E mantiveram-se calados.” |
| 7 | `mao` (150) | `cuidar` | Volte ao homem que espera no meio | Botão “Estende a tua mão” em `homem` (alcance 3,3 m): gesto `ordem`, 3,4 s. | O toque aconteceu e a mão voltou. | no toque — Bíblia Livre · Marcos 3:5: “E olhando ao redor para eles com indignação, sentindo…” |
| 8 | `calados` (163) | `escutar` | Fique com ele | Ficar a até 8 m de `meio` e ouvir. | Tudo dito e ouvido, no mínimo o tempo de leitura das falas. | ao abrir — Bíblia Livre · Marcos 3:6: “Assim que os fariseus saíram, tiveram reunião com os…”<br>ao abrir — Narrativa do jogo (`construtor`): “Fui eu que pus a primeira pedra nessa mão…”<br>no fim — Narrativa do jogo (`homem`): “As duas. Eu tenho as duas! Amanhã cedo eu…” |
| 9 | `noite` (178) | `esperar`<br>hora: manhã (`morning`)<br>tempo: bom (`fair`) | Saia da sinagoga e espere o dia nascer | Botão “Esperar o dia nascer” em `fora` (raio 3,2 m); depois o tempo passa. | 5 s depois do início. | — |
| 10 | `agua` (198) | `levar`<br>hora: manhã (`morning`) | Leve água para a massa do muro | Pegar `jarro` em `jarro` e entregar a `homem` com “Entregar a água” (alcance 1,8 m). | A entrega. | ao abrir — Narrativa do jogo: “Do lado da sinagoga vem um som que a…”<br>no fim — Narrativa do jogo (`homem`): “Pode soltar, senhor. Eu seguro. Com as duas.” |

Notas da cena. Os números entre parênteses são linhas de `Episodes/WitheredHand.swift`.

- `meio`: "Chamar para o meio" (alcance 3 m, convite 2,2 s; no toque Mc 3:3) (89-115). Ele acompanha a 0,95 m/s; se Jesus fica a mais de 4,4 m por 1,2 s ele perde a coragem e volta ao banco, e pode ser chamado de novo (147-167). Termina com ele parado a menos de 2,7 m do meio, Jesus a menos de 2,6 m e nenhuma fala em curso (171-173).
- `pergunta`: "Perguntar a todos" a menos de 3 m do meio, 5 s; no toque Mc 3:4 (trecho). Depois "Olhar nos olhos dele" para os três `calado-*`, alcance 2,7 m, 2,6 s cada; nenhum responde, cada um tem uma linha autoral narrada (12-17, 94-135). Fatos `perguntou`, `olhou`. Termina com os três olhados (174).
- `mao`: No toque ele estende a mão em 1,3 s, o tremor acaba em 3,2 s, em 4,4 s ele olha as duas mãos (197-209).
- `calados`: Os três levantam-se e saem sem olhar para ninguém (212-223); o construtor abraça o homem (225-247).

Versículos que o código da cena manda dizer, com a etiqueta Bíblia Livre: Marcos 3:3 “E Jesus disse ao homem que…” (linha 109).

Lugares usados pelos passos (os outros 27 nomes estão no campo `lugares` do JSON):

| Lugar | x | z | y | X no Unreal (cm) | Y no Unreal (cm) | Z no Unreal (cm) |
|---|---|---|---|---|---|---|
| `fora` | -63,8 | 186,9 | — | -6380 | 18690 | terreno |
| `ate-mestre` | -67,34 | 174,13 | — | -6734 | 17413 | terreno |
| `meio` | -62,64 | 174,4 | — | -6264 | 17440 | terreno |
| `jarro` | -55,2 | 189,4 | — | -5520 | 18940 | terreno |

Página do fim: “O pedreiro voltou ao muro do pátio, e o velho construtor voltou a reclamar do prumo dele. O Evangelho não conta o ofício do homem: isso é do jogo.” (Narrativa do jogo); Bíblia Livre · Marcos 3:5 (trecho): “Estende a tua mão. E ele estendeu; e sua…”.

Quem fica no mundo: `homem` em `obra`, diz “Esta fiada vai ficar reta. Olhe só: uma mão…”; `construtor` em `obra-mestre`, diz “Ele erra o prumo e eu reclamo. Que alegria…”; `calado-1` em `degrau`, diz “Eu estava naquele banco e não respondi. Ainda penso…”.

### 6.8 `mc-monte` — Os doze

| Campo | Valor |
|---|---|
| Passagem | Marcos 3:13-19 |
| Lugar (texto da lista) | Um monte acima de Cafarnaum |
| Ordem na lista | 7,5 |
| Resumo na lista | “Muita gente o segue. No fim da tarde ele sobe o monte e chama alguns pelo nome.” (Narrativa do jogo) |
| Hora e tempo do começo | entardecer (`sunset`); vento (`windy`) |
| Conta como cura (`cura`) | não |
| Começo no jogo | x -211,5; z -108; rumo 328° |
| Começo no Unreal | X -21150; Y -10800; Z do terreno; Yaw 328 para malha com frente em −Y (238 para seta em +X) |
| Abertura | Narrativa do jogo: “Eles vêm de longe e dormem onde ele para…” |
| Dados e código | [`ios/Dados/missoes/mc-monte.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/Dados/missoes/mc-monte.json), [`ios/Dados/missoes/textos/mc-monte.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/Dados/missoes/textos/mc-monte.json), `Episodes/TheTwelve.swift` |

Pessoas, na ordem em que entram. Os quatro discípulos (`simao`, `andre`, `tiago`, `joao`) andam com Jesus e não estão nesta tabela.

| Nome | Rótulo na tela | Figura, em ordem de preferência | Entra no passo | Onde | Corpo |
|---|---|---|---|---|---|
| `roda-do-fogo` | Quem veio de longe | grupo de 6 (`elenco` 4) | `chamar` | `fogo` | — |
| `familia` | Quem veio da Judeia | grupo de 5 (`elenco` 31) | `chamar` | `roda-1` | — |
| `viajantes` | Quem veio de Tiro | grupo de 5 (`elenco` 17) | `chamar` | `roda-2` | — |
| `velha` | Velha da Judeia | `matriarca`, `feirante`; cor 2; 1,52 m | `chamar` | `velha` | `sentado` |
| `homem` | Homem da beira do Jordão | `pastor`, `oleiro`; cor 6; 1,73 m | `chamar` | `homem` | — |
| `pastor` | Pastor | `pastor`, `anciao`; cor 3; 1,67 m | `chamar` | `pastor` | — |
| `filipe` | Filipe | `estivador`, `pescador`; cor 1; 1,75 m | `chamar` | `f-1` | `agachado` |
| `bartolomeu` | Bartolomeu | `mestre`, `oleiro`; cor 4; 1,72 m | `chamar` | `f-2` | `sentado` |
| `mateus` | Mateus | `mercador`, `escriba`; cor 4; 1,7 m | `chamar` | `f-3` | `sentado` |
| `tome` | Tomé | `cordoeiro`; cor 2; 1,78 m | `chamar` | `f-4` | `cruzados` |
| `tiago-de-alfeu` | Tiago, filho de Alfeu | `pescador`; cor 6; 1,66 m | `chamar` | `f-5` | `agachado` |
| `tadeu` | Tadeu | `estivador`, `pescador`; cor 3; 1,71 m | `chamar` | `t-1` | — |
| `zelote` | Simão, o zelote | `cordoeiro`; cor 7; 1,8 m | `chamar` | `t-2` | `cruzados` |
| `judas` | Judas Iscariotes | `viajante`; cor 5; 1,74 m | `chamar` | `t-3` | `sentado` |

| N.º | Passo (linha no JSON) | Tipo | Objetivo na tela | O que o jogador faz | O que encerra | O que se diz |
|---|---|---|---|---|---|---|
| 1 | `chamar` (61) | `cena` | Chame os que você quer com você | Ver a nota da cena. Vão com ele: os quatro. | A cena decide (nota). | no fim — Bíblia Livre · Marcos 3:13 (trecho): “Ele subiu ao monte, e chamou para si os…” |
| 2 | `fica` (94) | `escolher` | Responda ao homem que se levantou | Escolher a até 4,5 m de `homem`: “Confiar a ele o fogo” (`fogo`); “Confiar a ele os que ficam” (`gente`). | Uma opção que segue. | ao abrir — Narrativa do jogo (`homem`): “E eu? Eu venho atrás de você desde o…”<br>opção `fogo` — Narrativa do jogo (`homem`): “O fogo... Está bem. Quando vocês descerem, ele ainda…”<br>opção `gente` — Narrativa do jogo (`homem`): “Tem velho aqui, tem gente doente. Está bem. Eu…” |
| 3 | `subida` (121) | `cena` | Suba o monte e chame quem falta | Ver a nota da cena. | A cena decide (nota). | — |
| 4 | `falta` (132) | `levantar` | Volte e procure Tadeu | Botão “Tomar Tadeu pela mão” em `tadeu` (alcance 1,9 m): toma a mão e ergue, 2,4 s. | O toque aconteceu e a mão voltou. | ao abrir — Narrativa do jogo (`filipe`): “Esperem. Falta um. Tadeu vinha logo atrás de mim.”<br>no toque — Narrativa do jogo (`tadeu`): “A tira da sandália arrebentou. Eu não gritei para…”<br>no toque — Narrativa do jogo (`tadeu`): “E logo quem voltou foi o senhor.” |
| 5 | `junto` (149) | `acompanhar` | Suba com Tadeu | Andar com `tadeu`, que vai a 0,92 m/s até `alto`. | `tadeu` a menos de 0,9 m do lugar e Jesus a até 4,4 m. | no fim — Bíblia Livre · Marcos 3:13 (trecho): “então vieram a ele.” |
| 6 | `nomes` (175) | `cena`<br>tempo: bom (`fair`) | Ponha a mão no ombro de cada um | Ver a nota da cena. | A cena decide (nota). | ao abrir — Bíblia Livre · Marcos 3:14: “E constituiu doze para que estivessem com ele, para…”<br>ao abrir — Bíblia Livre · Marcos 3:15: “para que tivessem poder de curar as enfermidades e…” |
| 7 | `pao` (191) | `gesto`<br>hora: noite (`night`) | Fique com eles | Botão “Partir o pão com eles” em `alto` (raio 2,2 m): gesto `partir`, 5,5 s. | O toque aconteceu e a mão voltou. | ao abrir — Narrativa do jogo (`tome`): “Judas ainda tem pão na bolsa. Sentem, sentem. Lá…”<br>no fim — Narrativa do jogo: “O pão deu a volta na roda. Ninguém perguntou…” |

Notas da cena. Os números entre parênteses são linhas de `Episodes/TheTwelve.swift`.

- `chamar`: No acampamento, cinco pessoas, em qualquer ordem: Filipe, Bartolomeu, Mateus, Tomé, Tiago filho de Alfeu. "Chamar ...", alcance 3,4 m, 1,2 s, e cada um responde uma fala autoral (9-15, 112-130). Fato `chamados`. Tiago leva primeiro a lenha ao fogo (195-208). Termina com os cinco chamados e a lenha entregue (91).
- `subida`: Na subida, três: Tadeu, Simão o zelote, Judas Iscariotes (16-20). Tadeu cai atrás na pedra sem dizer nada: a sandália arrebentou (232-245). Termina com os três chamados, Tadeu parado e Jesus a menos de 5 m do `ombro` (92-94).
- `nomes`: Quadro de abertura de 6 s (258-265). Onze gestos em qualquer ordem (quem tem corpo próprio é um dos quatro; os outros oito são atores): mão no ombro 1,4 s; em Judas 3,4 s; nos quatro, que têm corpo próprio, uma bênção de 2 s no lugar da mão no ombro (273-292). Cada um diz a sua parte literal de Mc 3:16-19 (23-35); "Tiago e João" recebem um gesto só. Fato `nomeados`. Quando faltam quatro, o dia corre a 0,045 e pede noite (82-86). Termina com todos os presentes nomeados (95).
- `pao`: O pão passa de mão em mão: a partir de 2,2 s, mais 0,9 s por pessoa (296-303).

Versículos que o código da cena manda dizer, com a etiqueta Bíblia Livre: Marcos 3:16 “Eram eles: Simão, a quem pôs…” (linha 24); Marcos 3:17 “Tiago filho de Zebedeu, e João…” (linha 25); Marcos 3:18 “e André, Filipe, Bartolomeu, Mateus, Tomé…” (linha 26); Marcos 3:19 “e Judas Iscariotes, o que o…” (linha 34).

Lugares usados pelos passos (os outros 38 nomes estão no campo `lugares` do JSON):

| Lugar | x | z | y | X no Unreal (cm) | Y no Unreal (cm) | Z no Unreal (cm) |
|---|---|---|---|---|---|---|
| `fogo` | -225 | -130 | — | -22500 | -13000 | terreno |
| `homem` | -226,5 | -147,5 | — | -22650 | -14750 | terreno |
| `ombro` | -306,5 | -314 | — | -30650 | -31400 | terreno |
| `pedra` | -299,5 | -297 | — | -29950 | -29700 | terreno |
| `alto` | -316 | -338 | — | -31600 | -33800 | terreno |

Página do fim: “Ele podia ter mandado os doze para longe naquela mesma noite. Primeiro quis que ficassem com ele.” (Narrativa do jogo); Bíblia Livre · Marcos 3:14 (trecho): “E constituiu doze para que estivessem com ele,”.

Quem fica no mundo: o fogo `fogo-do-acampamento` em `fogo`; o fogo `fogo-do-monte` em `fogueira`; `zelote` em `r-11`, também à noite, diz “Já acendi fogo em monte para chamar homens para…”; `homem` em `f-4`, também à noite, diz “O fogo não apagou nenhuma noite. Quem chega de…”; `velha` em `velha`, também à noite, diz “Filipe fez um nó tão bom na minha trouxa…”; `tadeu` em `vila-1`, diz “Tira nova, das boas. Tomé apostou que não dura…”; `tome` em `vila-2`, diz “Eu pergunto muito, eu sei. Mas naquela noite, lá…”; `filipe` em `campo-1`, diz “Eu pensei que ia aprender a falar às multidões…”; `bartolomeu` em `campo-2`, diz “Este é o lugar onde ele orou antes do…”. Pelo código: O burro do homem do fogo fica no acampamento em (−244; −128) ([TheTwelve.swift:305-308](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/TheTwelve.swift#L305-L308)).

### 6.9 `mc-semeador` — O semeador na praia

| Campo | Valor |
|---|---|
| Passagem | Marcos 4:1-20 |
| Lugar (texto da lista) | Cafarnaum |
| Ordem na lista | 8 |
| Resumo na lista | “A praia fica pequena para tanta gente. De um barco, com um campo semeado à vista de todos, uma história fala de quatro terras.” (Narrativa do jogo) |
| Hora e tempo do começo | manhã (`morning`); bom (`fair`) |
| Conta como cura (`cura`) | não |
| Começo no jogo | x 14; z 323; rumo 85° |
| Começo no Unreal | X 1400; Y 32300; Z do terreno; Yaw 85 para malha com frente em −Y (-5 para seta em +X) |
| Abertura | Narrativa do jogo: “Manhã clara, sem vento. À beira da estrada, um…” |
| Dados e código | [`ios/Dados/missoes/mc-semeador.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/Dados/missoes/mc-semeador.json), [`ios/Dados/missoes/textos/mc-semeador.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/Dados/missoes/textos/mc-semeador.json), `Episodes/SowerOnTheShore.swift` |

Pessoas, na ordem em que entram. Os quatro discípulos (`simao`, `andre`, `tiago`, `joao`) andam com Jesus e não estão nesta tabela.

| Nome | Rótulo na tela | Figura, em ordem de preferência | Entra no passo | Onde | Corpo |
|---|---|---|---|---|---|
| `semeador` | Semeador | `pastor`, `anciao`; cor 3; 1,68 m | `saco` | `semeador-1` | — |
| `povo` | Morador | grupo de 14 (`elenco` 5) | `saco` | `rua` | — |
| `mais` | Moradora | grupo de 10 (`elenco` 31) | `margem` | `beco` | — |
| `barqueiro` | Barqueiro | `estivador`, `pescador`; cor 5 | `margem` | `cais` | — |
| `moradora` | Moradora | `tintureira`, `tecela`; cor 6 | `aperto` | `espera-1` | — |
| `cordoeiro` | Cordoeiro | `cordoeiro`; cor 2 | `aperto` | `espera-2` | — |

| N.º | Passo (linha no JSON) | Tipo | Objetivo na tela | O que o jogador faz | O que encerra | O que se diz |
|---|---|---|---|---|---|---|
| 1 | `saco` (35) | `levar` | Leve o saco de sementes até o campo | Pegar `saco` em `estrada` e pôr em `beirada`. | A coisa no chão, inteira, a até 2,4 m de `beirada`. | ao abrir — Narrativa do jogo (`semeador`): “O senhor vai para aquele lado? Meu campo é…”<br>no fim — Narrativa do jogo (`semeador`): “Deus lhe pague. Aí dentro está o pão do…” |
| 2 | `margem` (55) | `ir` | Vá até a beira do lago | Andar até `margem`. | Jesus a até 2,2 m de `margem`. | — |
| 3 | `aperto` (67) | `cena` | Embarque no segundo cais | Ver a nota da cena. | A cena decide (nota). | ao abrir — Narrativa do jogo: “Quem está atrás não escuta e empurra. Quem está…”<br>ao abrir — Narrativa do jogo (`moradora`): “Mais um passo para trás e o senhor ensina…”<br>no fim — Bíblia Livre · Marcos 4:1: “Jesus começou outra vez a ensinar junto ao mar…” |
| 4 | `remar` (84) | `navegar` | Reme até ficar diante da multidão | Levar o barco até `largo`. | O barco a até 6 m. | — |
| 5 | `parabola` (92) | `cena` | Ensine do barco | Ver a nota da cena. | A cena decide (nota). | — |
| 6 | `volta` (98) | `cena` | Volte para a terra | Ver a nota da cena. | A cena decide (nota). | ao abrir — Narrativa do jogo: “O povo se levanta devagar. Alguns repetem baixo as…”<br>no fim — Bíblia Livre · Marcos 4:10: “E quando Jesus esteve só, os que estavam junto…”<br>no fim — Bíblia Livre · Marcos 4:13: “E disse-lhes: Não sabeis o significado desta parábola? Como…” |
| 7 | `terras` (111) | `cena` | Mostre as quatro terras | Ver a nota da cena. | A cena decide (nota). | ao abrir — Narrativa do jogo (`moradora`): “Eu vi o homem semear a manhã toda, atrás…”<br>no fim — Narrativa do jogo (`semeador`): “Ainda tenho uns punhados no saco. O senhor não…” |
| 8 | `punhado` (123) | `cena` | Semeie um punhado | Ver a nota da cena. | A cena decide (nota). | no fim — Narrativa do jogo: “Ele cobre a semente com o pé, devagar, como…”<br>no fim — Narrativa do jogo (`semeador`): “Quarenta anos semeando, e só hoje percebi que a…” |

Notas da cena. Os números entre parênteses são linhas de `Episodes/SowerOnTheShore.swift`.

- `aperto`: O povo aperta: anéis de 1,15 m e 2,7 m (100-108). Termina quando Jesus está no barco solto (227); o barco é o esquife no segundo cais (24,36; 355,6).
- `parabola`: O barco é levado sozinho ao ancoradouro (42; 347,4), proa para a terra (11, 196). Jesus vai à proa em 2,1 s e senta em 1,3 s (198-204). Cinco partes, um botão por parte: "Começar a parábola" (Mc 4:2-3), "Falar do caminho" (4:4), "Falar das pedras" (4:5-6), "Falar dos espinhos" (4:7), "Falar da terra boa" (4:8-9); 3,4 s a primeira, 5,4 s as outras (16-20, 269-286). O botão espera o semeador chegar à terra da parte (258). Fato `partes`. Termina com ele de volta aos remos (228).
- `volta`: Termina quando ele desembarca (229). O povo vai para casa (141-156).
- `terras`: Quatro terras no campo, em qualquer ordem; o botão aparece quando ele pisa nela: "Mostrar o caminho pisado" (Mc 4:15), "Mostrar as pedras" (4:16-17), "Mostrar os espinhos" (4:18-19), "Mostrar a terra boa" (4:20); 3,6 s; depois dos versículos uma fala autoral de quem anda com ele (22-27, 247-249, 288-298). Fato `terras`. Termina com as quatro (230).
- `punhado`: "Receber um punhado" do semeador (alcance 2 m), "Semear aqui" numa das quatro terras (250-253, 300-334). Terra errada: a semente se perde, uma linha autoral diz como, e o semeador abre o saco de novo (29-33). Termina com a semente na terra boa, fato `semeado` (231, 325-327).

Versículos que o código da cena manda dizer, com a etiqueta Bíblia Livre: Marcos 4:2 “E ensinava-lhes muitas coisas por parábolas…” (linha 17); Marcos 4:3 “Ouvi: eis que o semeador saiu…” (linha 17); Marcos 4:4 “E aconteceu que, enquanto semeava, uma…” (linha 17); Marcos 4:5 “E outra caiu em pedregulhos, onde…” (linha 18); Marcos 4:6 “Mas, quando saiu o sol, queimou-se…” (linha 18); Marcos 4:7 “E outra caiu entre espinhos; e…” (linha 18); Marcos 4:8 “Mas outra caiu em boa terra…” (linha 19); Marcos 4:9 “E disse-lhes: Quem tem ouvidos para…” (linha 19); Marcos 4:15 “E estes são os de junto…” (linha 23); Marcos 4:16 “E, semelhantemente, estes são os que…” (linha 24); Marcos 4:17 “Mas não têm raiz em si…” (linha 24); Marcos 4:18 “E estes são os que se…” (linha 25); Marcos 4:19 “mas as preocupações deste mundo, a…” (linha 25); Marcos 4:20 “E estes são os que foram…” (linha 26).

Versículos do arquivo de textos que nem o roteiro nem a cena citam pela chave: Marcos 4:11 “E respondeu-lhes: A vós é concedido…”; Marcos 4:12 “para que vendo, vejam, e não…”.

Lugares usados pelos passos (os outros 13 nomes estão no campo `lugares` do JSON):

| Lugar | x | z | y | X no Unreal (cm) | Y no Unreal (cm) | Z no Unreal (cm) |
|---|---|---|---|---|---|---|
| `estrada` | 20,6 | 321,4 | — | 2060 | 32140 | terreno |
| `beirada` | 41,2 | 319,4 | — | 4120 | 31940 | terreno |
| `margem` | 42 | 332,6 | — | 4200 | 33260 | terreno |
| `largo` | 42 | 359,5 | — | 4200 | 35950 | terreno |

Página do fim: “O punhado ficou na terra boa. Volte daqui a uns dias e veja o que nasceu. O Evangelho diz apenas que foi junto ao mar: este campo e esta praia são escolhas do jogo.” (Narrativa do jogo); Bíblia Livre · Marcos 4:14: “O semeador semeia a palavra.”.

Quem fica no mundo: `semeador` em `campo`, diz “Nas pedras nasceu primeiro e já amarelou. Na terra…”; `moradora` em `sombra`, diz “Contei a história em casa. Agora, quando alguém se…”.

### 6.10 `mc-tempestade` — A travessia da tarde

| Campo | Valor |
|---|---|
| Passagem | Marcos 4:35-41 |
| Lugar (texto da lista) | Mar da Galileia |
| Ordem na lista | 9 |
| Resumo na lista | “No fim de um dia inteiro ensinando, um barco sai para a outra margem. O vento desce das colinas, e ele dorme na popa.” (Narrativa do jogo) |
| Hora e tempo do começo | entardecer (`sunset`); bom (`fair`) |
| Conta como cura (`cura`) | não |
| Começo no jogo | x 27,4; z 327,6; rumo 175° |
| Começo no Unreal | X 2740; Y 32760; Z do terreno; Yaw 175 para malha com frente em −Y (85 para seta em +X) |
| Abertura | Narrativa do jogo: “O sol desce atrás do Arbel. Ele ensina na…” |
| Dados e código | [`ios/Dados/missoes/mc-tempestade.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/Dados/missoes/mc-tempestade.json), [`ios/Dados/missoes/textos/mc-tempestade.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/Dados/missoes/textos/mc-tempestade.json), `Episodes/CrossingAtEvening.swift` |

Pessoas, na ordem em que entram. Os quatro discípulos (`simao`, `andre`, `tiago`, `joao`) andam com Jesus e não estão nesta tabela.

| Nome | Rótulo na tela | Figura, em ordem de preferência | Entra no passo | Onde | Corpo |
|---|---|---|---|---|---|
| `povo` | Morador | grupo de 13 (`elenco` 17) | `convite` | `praia` | — |
| `pescador` | Pescador | `estivador`, `pescador`; cor 5 | `convite` | `remendo` | — |
| `vigia` | Velho pescador | `anciao`; cor 1; 1,64 m | `jarro` | `vigia` | — |

| N.º | Passo (linha no JSON) | Tipo | Objetivo na tela | O que o jogador faz | O que encerra | O que se diz |
|---|---|---|---|---|---|---|
| 1 | `convite` (24) | `gesto` | Chame os seus para atravessar o lago | Botão “Chamar para a outra margem”: gesto `convite`, 3,2 s. | O toque aconteceu e a mão voltou. | no fim — Bíblia Livre · Marcos 4:35: “Naquele dia, chegando o entardecer, disse-lhes: Passemos para o…” |
| 2 | `jarro` (40) | `levar` | Leve o jarro vazio até o barco | Pegar `jarro` em `jarro` e pôr em `tabuas`. | A coisa no chão, inteira, a até 2,6 m de `tabuas`. | ao abrir — Narrativa do jogo (`pescador`): “Vão sair a esta hora? Então levem este jarro…”<br>no fim — Narrativa do jogo (`vigia`): “Sinta só: o vento parou. Quando o Arbel segura…” |
| 3 | `embarcar` (59) | `cena` | Embarque no segundo cais | Ver a nota da cena. | A cena decide (nota). | no fim — Bíblia Livre · Marcos 4:36: “Então despediram a multidão, e o levaram consigo assim…” |
| 4 | `largo` (68) | `navegar`<br>tempo: vento (`windy`) | Reme para o lago aberto | Levar o barco até `largo`. | O barco a até 18 m. | no fim — Narrativa do jogo: “A praia fica pequena. Em Cafarnaum acendem-se as primeiras…” |
| 5 | `popa` (80) | `cena` | Entregue os remos e descanse na popa | Ver a nota da cena. | A cena decide (nota). | ao abrir — Narrativa do jogo (`simao`): “O senhor falou o dia inteiro e nem se…”<br>no fim — Narrativa do jogo: “Ele dorme antes que o remo bata na água…” |
| 6 | `temporal` (91) | `cena`<br>tempo: temporal (`squall`) | Mantenha a proa contra as ondas e tire a água | Ver a nota da cena. | A cena decide (nota). | ao abrir — Narrativa do jogo: “As colinas somem. Primeiro vem o barulho, depois o…”<br>no fim — Narrativa do jogo: “Homens que nasceram neste lago já não sabem o…” |
| 7 | `acordar` (103) | `cena`<br>tempo: temporal (`squall`) | Acorde o Mestre | Ver a nota da cena. | A cena decide (nota). | — |
| 8 | `ordem` (109) | `cena`<br>tempo: temporal (`squall`) | De pé, fale ao vento e ao mar | Ver a nota da cena. | A cena decide (nota). | no fim — Narrativa do jogo: “Ninguém diz nada. Escuta-se a água pingar dos remos.” |
| 9 | `palavra` (118) | `cena`<br>tempo: bom (`fair`) | Fale aos que estão no barco | Ver a nota da cena. | A cena decide (nota). | no fim — Narrativa do jogo: “Ele volta aos remos. O lago está tão liso…” |

Notas da cena. Os números entre parênteses são linhas de `Episodes/CrossingAtEvening.swift`.

- `jarro`: O povo vai para casa enquanto ele leva o jarro (46, 60-72).
- `embarcar`: Termina com o barco solto e a tripulação a bordo (312). A tripulação são os quatro, se andam com ele; se não, dois pescadores do cais ([BoatCrew.swift:162-176](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/BoatCrew.swift#L162-L176)).
- `popa`: "Entregar os remos": ele anda até a popa em 2,6 s, senta em 1,3 s e deita em 2,2 s; outro rema (105-128, 255). Termina deitado e com o remador no lugar (313).
- `temporal`: O jogador gira o barco (proa) e tem "Tirar água" (2,4 s, −0,075 por segundo) (180-191, 256, 268-269). Água entra a 0,011 + 0,05·(través)² por segundo, vezes a força do vento. Aos 100% o barco é aliviado por todos: água 0,8, trégua de 8 s, 4,4 s de esgoto (200-204). Não há naufrágio nem perda. Mc 4:37 é dito quando a água passa de 42% ou depois de 24 s (193-195). Termina com 40 s ou mais, ao menos três esgotamentos (os do jogador e os de todos contam), Mc 4:37 dito e sem fala (314).
- `acordar`: "Acordar o Mestre"; um dos seus vai até ele, ajoelha, mão no ombro; 0,6 s depois Mc 4:38; aos 3,2 s ele acorda (130-135, 257). Termina com ele de pé (315).
- `ordem`: "Repreender o vento e o mar", gesto de ordem 4,6 s; no toque Mc 4:39; o tempo passa a `fair` preso e o clima corre 7 vezes mais depressa por 9 s (92-96, 259, 277-289). Termina com vento abaixo de 5 m/s, ondulação abaixo de 0,6 e sem fala (316).
- `palavra`: "Falar aos seus" 4,4 s: Mc 4:40 e 4:41 (260, 290-300). Termina com ele de volta aos remos (317).

Versículos que o código da cena manda dizer, com a etiqueta Bíblia Livre: Marcos 4:37 “E levantou-se uma grande tempestade de…” (linha 195); Marcos 4:38 “Jesus estava na popa dormindo sobre…” (linha 133); Marcos 4:39 “Então ele se levantou, repreendeu o…” (linha 284); Marcos 4:40 “E perguntou-lhes: Por que sois tão…” (linha 297).

Lugares usados pelos passos (os outros 3 nomes estão no campo `lugares` do JSON):

| Lugar | x | z | y | X no Unreal (cm) | Y no Unreal (cm) | Z no Unreal (cm) |
|---|---|---|---|---|---|---|
| `jarro` | 27,2 | 332,4 | — | 2720 | 33240 | terreno |
| `tabuas` | 24,6 | 351,4 | — | 2460 | 35140 | terreno |
| `largo` | 66 | 462 | — | 6600 | 46200 | terreno |

Página do fim: “O barco é seu: reme, ou volte ao cais. O Evangelho não diz de que praia saíram nem onde o vento os alcançou. O barco do jogo tem quase o tamanho do que foi achado na lama do lago, em Ginosar, em 1986.” (Narrativa do jogo); Bíblia Livre · Marcos 4:41: “E ficaram muito atemorizados, e diziam uns aos outros…”.

Quem fica no mundo: `vigia` em `vigia`, diz “Eu vi do cais. Vento de temporal vai cansando…”; `pescador` em `remendo`, diz “Meu irmão ia num dos outros barquinhos. Diz que…”. Pelo código: As redes, a esteira e a almofada ficam na popa do esquife ([CrossingAtEvening.swift:360-365](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/CrossingAtEvening.swift#L360-L365)).

### 6.11 `mc-sepulcros` — O homem que ninguém segurava

| Campo | Valor |
|---|---|
| Passagem | Marcos 5:1-20 |
| Lugar (texto da lista) | Margem leste do lago |
| Ordem na lista | 10 |
| Resumo na lista | “Do outro lado do mar, um homem vive entre sepulturas. Já tentaram prendê-lo com ferro. Ninguém tentou parar e esperar por ele.” (Narrativa do jogo) |
| Hora e tempo do começo | manhã (`morning`); vento (`windy`) |
| Conta como cura (`cura`) | sim |
| Começo no jogo | x 6404,6; z 7237,4; rumo 84° |
| Começo no Unreal | X 640460; Y 723740; Z do terreno; Yaw 84 para malha com frente em −Y (-6 para seta em +X) |
| Abertura | Bíblia Livre · Marcos 5:1: “E chegaram ao outro lado do mar, à terra…”<br>Narrativa do jogo: “Amanhece cinzento. Não há cais nem casa nesta praia…” |
| Dados e código | [`ios/Dados/missoes/mc-sepulcros.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/Dados/missoes/mc-sepulcros.json), [`ios/Dados/missoes/textos/mc-sepulcros.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/Dados/missoes/textos/mc-sepulcros.json), `Episodes/AmongTheTombs.swift` |

Pessoas, na ordem em que entram. Os quatro discípulos (`simao`, `andre`, `tiago`, `joao`) andam com Jesus e não estão nesta tabela.

| Nome | Rótulo na tela | Figura, em ordem de preferência | Entra no passo | Onde | Corpo |
|---|---|---|---|---|---|
| `guardador` | Guardador de porcos | `pastor`, `cordoeiro`; cor 6 | `aviso` | `aviso` | `aponta` |
| `homem` | Homem das sepulturas | `estivador`, `cordoeiro`; cor 4 | `aviso` | `sepulcro-2` | `agachado` |
| `povo` | Morador | grupo de 9 (`elenco` 41) | `povo` | vem de `campo` para `povo` | `encolhido` |
| `irma` | Mulher do jarro | `moca`, `tecela`; cor 1 | `povo` | vem de `campo` para `irma-1` | `encolhido` |

| N.º | Passo (linha no JSON) | Tipo | Objetivo na tela | O que o jogador faz | O que encerra | O que se diz |
|---|---|---|---|---|---|---|
| 1 | `aviso` (46) | `procurar` | Fale com o homem que faz sinal na trilha | Procurar `guardador` no círculo de 8 m em volta de `aviso`. Botão “Falar com ele”, alcance 2,2 m. | Falar com `guardador`. | no fim — Narrativa do jogo (`guardador`): “Volte, senhor! Lá em cima só moram os mortos…”<br>no fim — Narrativa do jogo (`guardador`): “Os porcos que eu guardo pastam atrás do morro…” |
| 2 | `rastros` (64) | `cena` | Suba e olhe o que ficou pelo caminho | Ver a nota da cena. | A cena decide (nota). | ao abrir — Bíblia Livre · Marcos 5:2: “Assim que Jesus saiu do barco, veio das sepulturas…” |
| 3 | `encontro` (76) | `cena` | Vá até a clareira, diante das sepulturas | Ver a nota da cena. | A cena decide (nota). | — |
| 4 | `ordem` (88) | `cena` | Fique diante dele | Ver a nota da cena. | A cena decide (nota). | ao abrir — Bíblia Livre · Marcos 5:7: “E gritou em alta voz: Que tenho eu contigo…” |
| 5 | `levanta` (97) | `levantar`<br>tempo: bom (`fair`) | Dê a mão a ele | Botão “Tomar pela mão” em `homem` (alcance 1,9 m): toma a mão e ergue, 2,4 s. | O toque aconteceu e a mão voltou. | no toque — Narrativa do jogo (`homem`): “Está quieto. Aqui dentro está quieto. Eu escuto o…” |
| 6 | `agua` (109) | `levar` | Traga para ele o jarro que deixaram no caminho | Pegar `jarro` em `jarro` e entregar a `homem` com “Dar de beber” (alcance 1,8 m). | A entrega. | no fim — Narrativa do jogo (`homem`): “Esta água é do poço de casa. Minha irmã…” |
| 7 | `tunica` (129) | `cuidar` | Vista-o com a túnica da trouxa | Botão “Vestir a túnica nele” em `homem` (alcance 1,9 m): gesto `maos`, parte `ombro`, 3,4 s. | O toque aconteceu e a mão voltou. | — |
| 8 | `povo` (141) | `escutar` | Fique ao lado dele | Ficar a até 8 m de `pedra` e ouvir. | Tudo dito e ouvido, no mínimo o tempo de leitura das falas. | ao abrir — Bíblia Livre · Marcos 5:14: “Os que apascentavam os porcos fugiram, e avisaram na…”<br>ao abrir — Bíblia Livre · Marcos 5:15: “Então aproximaram-se de Jesus, e viram o endemoninhado sentado…”<br>ao abrir — Bíblia Livre · Marcos 5:16: “E os que haviam visto contaram-lhes o que acontecera…”<br>ao abrir — Narrativa do jogo (`guardador`): “É ele. É o mesmo homem, eu juro. Eu…”<br>no fim — Bíblia Livre · Marcos 5:17: “Então começaram a rogar-lhe que saísse do território deles.” |
| 9 | `barco` (163) | `conduzir` | Volte para o barco | Levar `homem` até `barco`; quem é levado vem atrás de Jesus. | Jesus a até 3 m do lugar e `homem` a menos de 7 m. | ao abrir — Narrativa do jogo (`homem`): “Eles têm medo, senhor. Ontem era de mim.”<br>ao abrir — Narrativa do jogo (`homem`): “Este barco tem lugar para mais um? Eu remo…”<br>no fim — Bíblia Livre · Marcos 5:18: “Quando Jesus entrava no barco, o que fora endemoninhado…” |
| 10 | `casa` (185) | `cuidar` | Responda a ele | Botão “Enviá-lo para casa” em `homem` (alcance 1,9 m): gesto `mao`, parte `ombro`, 3,2 s. | O toque aconteceu e a mão voltou. | no toque — Bíblia Livre · Marcos 5:19: “Jesus se recusou, porém lhe disse: Vai para a…” |
| 11 | `irma` (200) | `escutar` | Espere mais um instante | Ficar a até 11 m de `barco` e ouvir. | A cena decide (nota). | ao abrir — Narrativa do jogo (`irma`): “Esta túnica fui eu que remendei. Olhe para mim…”<br>ao abrir — Narrativa do jogo (`homem`): “Você é a do jarro. Você é a que…”<br>no fim — Bíblia Livre · Marcos 5:20: “Então ele foi embora, e começou a anunciar em…” |

Notas da cena. Os números entre parênteses são linhas de `Episodes/AmongTheTombs.swift`.

- `rastros`: Três rastros, em qualquer ordem, alcance 2,4 m, olhar 2,4 s: "Olhar os ferros" (Mc 5:3-4), "Olhar o jarro" (narração autoral), "Olhar o pano" (Mc 5:5) (127-130, 170-187). A cada um, o homem muda de sepulcro a 2,6 m/s (227-236). Fato `viu`. Termina com os três (347).
- `encontro`: Chegar a menos de 8 m andando, ou correr a mais de 2,6 m/s a menos de 27 m, o faz fugir para outro sepulcro (240-250). Parado (menos de 0,15 m/s) a menos de 23 m por 3,2 s, ele vem: Mc 5:6 (251-265). A 2,25 m ele se prostra; o lugar fica no fato `chao` (268-282). Termina com ele prostrado e sem fala (348).
- `ordem`: Três palavras em ordem, alcance 3,6 m: "Ordenar que saia" (Mc 5:8), "Perguntar o nome" (Mc 5:9 em duas partes, 5:10, 5:11, 5:12), "Permitir" (Mc 5:13 e uma narração autoral) (131-168). Fato `ordem` 1-3. Na terceira a sombra sai dele, corre para o norte em três fios por 7 s, o tempo passa a `fair` preso (287-308). A manada não aparece: é só contada. O espírito nunca é visto. Termina 1,2 s depois de tudo quieto (349).
- `irma`: A irmã vem sozinha a 1,05 m/s e os dois se abraçam. Termina 2,4 s depois do abraço ou aos 26 s, e sem fala (351).

Versículos que o código da cena manda dizer, com a etiqueta Bíblia Livre: Marcos 5:3 “que morava nas sepulturas, e nem…” (linha 180); Marcos 5:4 “pois muitas vezes fora preso com…” (linha 180); Marcos 5:5 “E sempre dia e noite andava…” (linha 182); Marcos 5:6 “Quando ele viu Jesus de longe…” (linha 264); Marcos 5:8 “(Pois Jesus havia lhe dito: “Sai…” (linha 153); Marcos 5:9 “Então perguntou-lhe: Qual é o teu…” (linha 158); Marcos 5:10 “E rogava-lhe muito que não os…” (linha 159); Marcos 5:11 “Havia ali perto dos montes uma…” (linha 159); Marcos 5:12 “E todos aqueles demônios rogaram-lhe, dizendo…” (linha 159); Marcos 5:13 “Imediatamente Jesus lhes permitiu. Então aqueles…” (linha 163).

Lugares usados pelos passos (os outros 23 nomes estão no campo `lugares` do JSON):

| Lugar | x | z | y | X no Unreal (cm) | Y no Unreal (cm) | Z no Unreal (cm) |
|---|---|---|---|---|---|---|
| `aviso` | 6425,2 | 7234,6 | — | 642520 | 723460 | terreno |
| `jarro` | 6461,5 | 7230,1 | — | 646150 | 723010 | terreno |
| `pedra` | 6485 | 7242 | — | 648500 | 724200 | terreno |
| `barco` | 6403,4 | 7236,6 | — | 640340 | 723660 | terreno |

Página do fim: “Ele quis entrar no barco e foi mandado para casa, com o que contar. A irmã é do jogo. O lugar também é uma escolha: os manuscritos dizem Gadarenos, Gerasenos ou Gergesenos, e o jogo segue a tradição antiga de Kursi.” (Narrativa do jogo); Bíblia Livre · Marcos 5:19 (trecho): “Vai para a tua casa, aos teus, e anuncia-lhes…”.

Quem fica no mundo: `homem` em `depois`, diz “Amanhã eu vou a Hipos, depois a Gádara. Eu…”; `ouve-1` em `ouve-1`, diz “Eu passei por aqui no outono e fugi dele…”; `ouve-2` em `ouve-2`, diz “Já ouvi três vezes. Cada vez trago mais alguém…”; `irma` em `irma-3`, diz “O jarro agora fica em casa. Quem vai buscar…”. Pelo código: Os ferros quebrados ficam na rocha; o homem fica vestido e limpo ([AmongTheTombs.swift:377-380](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/AmongTheTombs.swift#L377-L380)).

### 6.12 `mc-manto` — A mão na roupa

| Campo | Valor |
|---|---|
| Passagem | Marcos 5:24-34 |
| Lugar (texto da lista) | Cafarnaum |
| Ordem na lista | 11 |
| Resumo na lista | “Uma multidão aperta Jesus na rua estreita. Alguém toca a roupa dele sem dizer nada, e só ele percebe.” (Narrativa do jogo) |
| Hora e tempo do começo | manhã (`morning`); vento (`windy`) |
| Conta como cura (`cura`) | sim |
| Começo no jogo | x -9; z 322,5; rumo 0° |
| Começo no Unreal | X -900; Y 32250; Z do terreno; Yaw 0 para malha com frente em −Y (-90 para seta em +X) |
| Abertura | Bíblia Livre · Marcos 5:24 (trecho): “Uma grande multidão o seguia, e o apertavam.” |
| Dados e código | [`ios/Dados/missoes/mc-manto.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/Dados/missoes/mc-manto.json), [`ios/Dados/missoes/textos/mc-manto.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/Dados/missoes/textos/mc-manto.json), `Episodes/GarmentInTheCrowd.swift` |

Pessoas, na ordem em que entram. Os quatro discípulos (`simao`, `andre`, `tiago`, `joao`) andam com Jesus e não estão nesta tabela.

| Nome | Rótulo na tela | Figura, em ordem de preferência | Entra no passo | Onde | Corpo |
|---|---|---|---|---|---|
| `multidao` | Gente da rua | grupo de 19 (`elenco` 21) | `subida` | `chegada` | — |
| `carregador` | Carregador | `estivador`, `cordoeiro`; cor 5 | `subida` | `ombro-1` | — |
| `padeira` | Padeira | `forneira`, `padeira`; cor 1 | `subida` | `ombro-2` | — |
| `pescador` | Pescador | `pescador`; cor 6 | `subida` | `ombro-3` | — |
| `tecela` | Tecelã | `tecela`; cor 0 | `subida` | `ombro-4` | — |
| `mulher` | Mulher da multidão | `hortela`; cor 2; 1,58 m | `subida` | `praia` | `curvado`, `encolhido` |
| `idoso` | Homem idoso | `anciao`; cor 4; 1,63 m | `subida` | `canto-do-idoso` | — |
| `vizinha` | Vizinha | `matriarca`, `feirante`; cor 6; 1,55 m | `casa` | `vizinha-1` | — |
| `fiandeira` | Fiandeira | `moca`, `padeira`; cor 3 | `casa` | `vizinha-2` | `cruzados` |

| N.º | Passo (linha no JSON) | Tipo | Objetivo na tela | O que o jogador faz | O que encerra | O que se diz |
|---|---|---|---|---|---|---|
| 1 | `subida` (41) | `conduzir` | Suba a rua com a multidão | Levar `multidao` até `esquina`; quem é levado vem atrás de Jesus. | Jesus a até 5,5 m do lugar e ao menos 70% do grupo a menos de 9,5 m. | ao abrir — Narrativa do jogo (`multidao#2`): “Ele desceu do barco agora mesmo! Venham, venham depressa!”<br>ao abrir — Narrativa do jogo (`multidao#5`): “Não empurre! Tem gente de idade aqui no meio.” |
| 2 | `cesto` (64) | `levar` | Pegue o cesto do homem idoso | Pegar `frutas` em `cesto-caido` e entregar a `idoso` com “Devolver o cesto” (alcance 1,8 m). | A entrega. | ao abrir — Narrativa do jogo: “No aperto, alguém esbarra num homem idoso. O cesto…”<br>ao abrir — Narrativa do jogo (`idoso`): “As minhas frutas! Vão pisar em tudo, e eu…”<br>no fim — Narrativa do jogo (`idoso`): “Ninguém tinha parado por minha causa. Muito obrigado.” |
| 3 | `toque` (81) | `cena` | Siga até o largo | Ver a nota da cena. | A cena decide (nota). | ao abrir — Bíblia Livre · Marcos 5:25: “E havia uma certa mulher, que tinha um fluxo…”<br>ao abrir — Bíblia Livre · Marcos 5:27 (trecho): “Quando ela ouviu falar de Jesus, veio entre a…”<br>no fim — Bíblia Livre · Marcos 5:29: “E imediatamente a fonte do seu sangue parou se…”<br>no fim — Bíblia Livre · Marcos 5:30: “Jesus logo notou em si o poder que dele…” |
| 4 | `quem` (99) | `procurar` | Procure quem tocou a sua roupa | Procurar `mulher` no círculo de 8 m em volta de `largo`. Botão “Falar com esta pessoa”, alcance 2,2 m. Outros que respondem: `carregador`, `padeira`, `pescador`, `tecela`. | Falar com `mulher`. | ao abrir — Bíblia Livre · Marcos 5:31: “E seus discípulos lhe disseram: Eis que a multidão…”<br>ao abrir — Bíblia Livre · Marcos 5:32: “E ele olhava em redor, para ver quem havia…”<br>com `carregador` — Narrativa do jogo (`carregador`): “Eu? Vim empurrado desde a praia, senhor. Mas as…”<br>com `padeira` — Narrativa do jogo (`padeira`): “Não fui eu. Passou por mim uma mulher curvada…”<br>com `pescador` — Narrativa do jogo (`pescador`): “Encostei no senhor umas dez vezes, sem querer. Todo…”<br>com `tecela` — Narrativa do jogo (`tecela`): “Vi uma mão pegar a beira da sua roupa…” |
| 5 | `verdade` (126) | `escutar` | Ouça toda a verdade | Ficar a até 5,5 m de `diante` e ouvir. | Tudo dito e ouvido, no mínimo o tempo de leitura das falas. | ao abrir — Bíblia Livre · Marcos 5:33: “Então a mulher temendo, e tremendo, sabendo o que…”<br>ao abrir — Narrativa do jogo (`mulher`): “Fui eu. Sangro há doze anos. Já não tenho…”<br>ao abrir — Narrativa do jogo (`mulher`): “Tive medo de falar na frente de todos. Pensei…” |
| 6 | `filha` (142) | `levantar` | Levante a mulher | Botão “Tomar pela mão” em `mulher` (alcance 1,9 m): toma a mão e ergue, 2,4 s. | O toque aconteceu e a mão voltou. | no toque — Bíblia Livre · Marcos 5:34: “E ele lhe disse: Filha, a tua fé te…” |
| 7 | `casa` (153) | `acompanhar` | Vá com ela até a porta de casa | Andar com `mulher`, que vai a 1,25 m/s até `porta-dela`. | `mulher` a menos de 0,9 m do lugar e Jesus a até 4,4 m. | ao abrir — Narrativa do jogo: “Ela não procura mais o muro. Anda pelo meio…”<br>ao abrir — Narrativa do jogo (`mulher`): “Moro logo ali. Faz anos que eu só passo…”<br>no fim — Narrativa do jogo (`vizinha`): “Venha cá. Doze anos sem um abraço é tempo…” |

Notas da cena. Os números entre parênteses são linhas de `Episodes/GarmentInTheCrowd.swift`.

- `subida`: Os quatro que responderão depois andam dentro da multidão; a mulher segue 6,5 m atrás (12-15, 40-46).
- `toque`: Andando com calma pelo largo: depois de 5 m, ou de 9 s, ela vem por trás a 1,75 m/s (2,3 e 3,2 m/s se ficou longe) até 0,74 m das costas e segura a barra da roupa; Mc 5:28 é dito nesse momento (54-100). Correr (acima de 2,7 m/s) a deixa para trás; ela volta. Termina 3,4 s depois do toque e sem fala (102-105).
- `casa`: No fim a vizinha a abraça na porta (120-124).

Versículos que o código da cena manda dizer, com a etiqueta Bíblia Livre: Marcos 5:28 “Pois dizia: Se tão somente tocar…” (linha 97).

Versículos do arquivo de textos que nem o roteiro nem a cena citam pela chave: Marcos 5:26 “que tinha sofrido muito por meio…”.

Lugares usados pelos passos (os outros 18 nomes estão no campo `lugares` do JSON):

| Lugar | x | z | y | X no Unreal (cm) | Y no Unreal (cm) | Z no Unreal (cm) |
|---|---|---|---|---|---|---|
| `esquina` | -6,6 | 283,6 | — | -660 | 28360 | terreno |
| `cesto-caido` | -6,1 | 281,6 | — | -610 | 28160 | terreno |
| `largo` | -8,6 | 270 | — | -860 | 27000 | terreno |
| `diante` | -9,3 | 271,7 | — | -930 | 27170 | terreno |
| `porta-dela` | -4,75 | 259,8 | — | -475 | 25980 | terreno |

Página do fim: “No meio de tanta gente, ele parou por uma só pessoa e a chamou de filha. Ela voltou para casa pela rua cheia, sem se esconder de ninguém.” (Narrativa do jogo); Bíblia Livre · Marcos 5:34: “E ele lhe disse: Filha, a tua fé te…”.

Quem fica no mundo: `mulher` em `porta-dela`, diz “Hoje fui ao poço na hora em que todas…”; `vizinha` em `vizinha-1`, diz “Doze anos morando ao lado, e só agora sei…”; `idoso` em `casa-do-idoso`, diz “Leve uma fruta. São as mesmas daquele dia: nenhuma…”.

### 6.13 `mc-paes` — Grama verde

![Fim de tarde num campo com flores. Jesus e os discípulos estão em pé em volta de cestos de pães e peixes. Mais longe, grupos de pessoas esperam sentados na grama.](../imagens/jogo/13-missao-os-paes.jpg)

*A missão "Grama verde" (Marcos 6:30-44). Jogo do iPhone, desenhado na prévia do PC.*

| Campo | Valor |
|---|---|
| Passagem | Marcos 6:30-44 |
| Lugar (texto da lista) | Encosta de Tabgha |
| Ordem na lista | 12 |
| Resumo na lista | “Eles procuravam descanso e acharam uma multidão com fome. A tradição guarda a memória dos pães em Tabgha desde o século IV; Lucas fala de Betsaida. O jogo mostra só algumas das rodas de gente.” (Narrativa do jogo) |
| Hora e tempo do começo | manhã (`morning`); bom (`fair`) |
| Conta como cura (`cura`) | não |
| Começo no jogo | x -2040; z 1064; rumo 0° |
| Começo no Unreal | X -204000; Y 106400; Z do terreno; Yaw 0 para malha com frente em −Y (-90 para seta em +X) |
| Abertura | Bíblia Livre · Marcos 6:32: “E foram-se num barco a um lugar deserto à…”<br>Bíblia Livre · Marcos 6:33: “Mas as multidões os viram ir, e muitos o…” |
| Dados e código | [`ios/Dados/missoes/mc-paes.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/Dados/missoes/mc-paes.json), [`ios/Dados/missoes/textos/mc-paes.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/Dados/missoes/textos/mc-paes.json), `Episodes/LoavesOnTheGrass.swift` |

Pessoas, na ordem em que entram. Os quatro discípulos (`simao`, `andre`, `tiago`, `joao`) andam com Jesus e não estão nesta tabela.

| Nome | Rótulo na tela | Figura, em ordem de preferência | Entra no passo | Onde | Corpo |
|---|---|---|---|---|---|
| `grupo-1` | Gente da multidão | grupo de 18 (`elenco` 100) | `chegada` | `perto-1` | — |
| `grupo-2` | Gente da multidão | grupo de 10 (`elenco` 130) | `chegada` | `perto-2` | — |
| `grupo-3` | Gente da multidão | grupo de 10 (`elenco` 150) | `chegada` | `perto-3` | — |
| `grupo-4` | Gente da multidão | grupo de 18 (`elenco` 170) | `chegada` | `perto-4` | — |
| `grupo-5` | Gente da multidão | grupo de 10 (`elenco` 200) | `chegada` | `perto-5` | — |
| `grupo-6` | Gente da multidão | grupo de 10 (`elenco` 220) | `chegada` | `perto-6` | — |
| `discipulo-1` | Discípulo | `viajante`; cor 4 | `chegada` | `fila-1` | — |
| `discipulo-2` | Discípulo | `cordoeiro`; cor 6 | `chegada` | `fila-2` | — |
| `discipulo-3` | Discípulo | `escriba`; cor 1 | `chegada` | `fila-3` | — |
| `discipulo-4` | Discípulo | `pescador`; cor 3 | `chegada` | `fila-4` | — |
| `homem` | Homem do embornal | `oleiro`; cor 2 | `ver` | `homem` | — |

| N.º | Passo (linha no JSON) | Tipo | Objetivo na tela | O que o jogador faz | O que encerra | O que se diz |
|---|---|---|---|---|---|---|
| 1 | `chegada` (47) | `ir` | Suba até a multidão | Andar até `mesa`. Vão com ele: os quatro. | Jesus a até 3,4 m de `mesa`. | ao abrir — Narrativa do jogo (`simao`): “Contei gente de quatro aldeias. Correram pela margem enquanto…”<br>ao abrir — Narrativa do jogo (`tiago`): “E nós nem comemos ainda.”<br>no fim — Bíblia Livre · Marcos 6:34 (trecho): “Quando Jesus saiu do barco, viu uma grande multidão…” |
| 2 | `ensinar` (75) | `esperar` | Ensine a multidão | Botão “Ensinar” em `mesa` (raio 4 m); depois o tempo passa. | 7 s depois do início. | ao abrir — Bíblia Livre · Marcos 6:34 (trecho): “Assim, começou a lhes ensinar muitas coisas.”<br>no fim — Bíblia Livre · Marcos 6:35: “E quando já era tarde, os seus discípulos vieram…”<br>no fim — Bíblia Livre · Marcos 6:36: “Despede-os, para eles irem aos campos e aldeias circunvizinhos…” |
| 3 | `conselho` (92) | `escutar` | Responda aos discípulos | Ficar a até 7 m de `mesa` e ouvir. | Tudo dito e ouvido, no mínimo o tempo de leitura das falas. | ao abrir — Bíblia Livre · Marcos 6:37: “Mas ele respondeu: Dai-lhes vós mesmos de comer. E…”<br>ao abrir — Narrativa do jogo (`discipulo-1`): “Duzentos denários são mais de meio ano de trabalho…”<br>ao abrir — Bíblia Livre · Marcos 6:38 (trecho): “E ele lhes disse: Quantos pães tendes? Ide ver.” |
| 4 | `ver` (104) | `procurar` | Veja o que os discípulos acharam | Procurar `discipulo-3` no círculo de 16 m em volta de `busca`. Botão “Ouvir o que ele achou”, alcance 2,2 m. Outros que respondem: `discipulo-1`, `discipulo-2`. | Falar com `discipulo-3`. | com `discipulo-1` — Narrativa do jogo (`discipulo-1`): “Nada. Saíram correndo de casa e ninguém pensou em…”<br>com `discipulo-2` — Narrativa do jogo (`discipulo-2`): “Uma mulher tinha figos. Já deu todos a quem…”<br>no fim — Narrativa do jogo (`discipulo-3`): “Estavam no embornal deste homem, embrulhados num pano. Ele…”<br>no fim — Bíblia Livre · Marcos 6:38 (trecho): “Quando souberam, disseram: Cinco, e dois peixes.” |
| 5 | `grama` (129) | `cena` | Faça sentar a todos em grupos | Ver a nota da cena. | A cena decide (nota). | ao abrir — Bíblia Livre · Marcos 6:39: “E mandou-lhes que fizessem sentar a todos em grupos…”<br>no fim — Bíblia Livre · Marcos 6:40: “E sentaram-se repartidos de cem em cem, e de…” |
| 6 | `ceu` (148) | `gesto` | Tome os pães e abençoe | Botão “Levantar os olhos e abençoar” em `mesa` (raio 2 m): gesto `orar`, 3,6 s. | O toque aconteceu e a mão voltou. | no fim — Bíblia Livre · Marcos 6:41 (trecho): “Ele tomou os cinco pães e os dois peixes…” |
| 7 | `partir` (162) | `gesto`<br>hora: entardecer (`sunset`) | Parta os pães | Botão “Partir os pães” em `mesa` (raio 2 m): gesto `partir`, 7 s. | O toque aconteceu e a mão voltou. | no fim — Bíblia Livre · Marcos 6:41 (trecho): “e partiu os pães, e os deu aos seus…” |
| 8 | `repartir` (176) | `cena` | Dê os cestos aos discípulos | Ver a nota da cena. | A cena decide (nota). | — |
| 9 | `sobras` (183) | `cena` | Recolham os pedaços que sobraram | Ver a nota da cena. | A cena decide (nota). | ao abrir — Bíblia Livre · Marcos 6:42: “Todos comeram e se saciaram.”<br>no fim — Bíblia Livre · Marcos 6:43: “E dos pedaços de pão e dos peixes levantaram…”<br>no fim — Bíblia Livre · Marcos 6:44: “Os que comeram os pães eram quase cinco mil…” |

Notas da cena. Os números entre parênteses são linhas de `Episodes/LoavesOnTheGrass.swift`.

- `grama`: Seis rodas. "Mostrar a grama a eles" (alcance 4 m, 0,8 s) senta a roda mais próxima; 2,6 s depois os discípulos sentam outra (245-278). Quem demora mais de 24 s senta onde está (100-111). Fato `sentados`. Termina com as seis sentadas (309).
- `partir`: Um cesto vazio vira cheio por segundo, cinco cestos (224, 76-83).
- `repartir`: Quatro discípulos levam um cesto cada ("Dar um cesto a ele", alcance 2,6 m) para as rodas 1 a 4; as rodas 5 e 6 são de Jesus: ele pega um cesto na esteira e escolhe "Pôr o cesto no meio deles" (alcance 3 m) (248-256, 279-297). Correr a mais de 3 m/s por 0,7 s com o cesto o faz cair (190-197). Cesto perdido é reposto a cada 1,5 s (199-206). Com quatro rodas servidas, alguém da roda 6 chama (228-233). Fato `servidos`. Termina com as seis servidas (310).
- `sobras`: Os discípulos buscam os cestos; dois das rodas mais altas são de Jesus: "Pôr na fileira" (alcance 2,6 m) (170-180, 257-260). Fato `cestos`. Termina com doze cestos na fileira (311).

Versículos do arquivo de textos que nem o roteiro nem a cena citam pela chave: Marcos 6:30 “Os apóstolos juntaram-se de volta a…”; Marcos 6:31 “E ele lhes disse: Vinde vós…”.

Lugares usados pelos passos (os outros 25 nomes estão no campo `lugares` do JSON):

| Lugar | x | z | y | X no Unreal (cm) | Y no Unreal (cm) | Z no Unreal (cm) |
|---|---|---|---|---|---|---|
| `mesa` | -2040 | 972,6 | — | -204000 | 97260 | terreno |
| `busca` | -2041 | 962 | — | -204100 | 96200 | terreno |
| `perto-2` | -2040 | 960,2 | — | -204000 | 96020 | terreno |

Página do fim: “A encosta demora a esvaziar. Quem veio correndo volta devagar, e doze cestos ficam na grama para contar o que houve.” (Narrativa do jogo); Bíblia Livre · Marcos 6:42: “Todos comeram e se saciaram.”.

Quem fica no mundo: `homem` em `caminho`, diz “Eram cinco. Eu mesmo contei antes de sair de…”; `mulher` em `caminho-mulher`, diz “Sentei nesta grama com gente que eu nunca tinha…”.

### 6.14 `mc-sobre-o-mar` — Contra o vento

| Campo | Valor |
|---|---|
| Passagem | Marcos 6:45-52 |
| Lugar (texto da lista) | Lago da Galileia |
| Ordem na lista | 13 |
| Resumo na lista | “Despeça a multidão, suba ao monte para orar e vá até os discípulos, que remam contra o vento. Marcos fala de Betsaida e não diz de onde o vento soprava: no jogo ele vem do oeste, e a praia da chegada é escolha do jogo.” (Narrativa do jogo) |
| Hora e tempo do começo | entardecer (`sunset`); bom (`fair`) |
| Conta como cura (`cura`) | não |
| Começo no jogo | x -2046; z 1121; rumo 200° |
| Começo no Unreal | X -204600; Y 112100; Z do terreno; Yaw 200 para malha com frente em −Y (110 para seta em +X) |
| Abertura | Narrativa do jogo: “A tarde acaba na praia. Os cestos estão cheios…” |
| Dados e código | [`ios/Dados/missoes/mc-sobre-o-mar.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/Dados/missoes/mc-sobre-o-mar.json), [`ios/Dados/missoes/textos/mc-sobre-o-mar.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/Dados/missoes/textos/mc-sobre-o-mar.json), `Episodes/WalkingOnTheLake.swift` |

Pessoas, na ordem em que entram. Os quatro discípulos (`simao`, `andre`, `tiago`, `joao`) andam com Jesus e não estão nesta tabela.

| Nome | Rótulo na tela | Figura, em ordem de preferência | Entra no passo | Onde | Corpo |
|---|---|---|---|---|---|
| `remador-1` | Discípulo | `viajante`; cor 4 | `barco` | `remador-1` | — |
| `remador-2` | Discípulo | `cordoeiro`; cor 2 | `barco` | `remador-2` | — |
| `avo` | Mulher idosa | `matriarca`, `feirante`; cor 5; 1,54 m | `barco` | `avo` | — |
| `pai` | Lavrador | `estivador`, `oleiro`; cor 6 | `barco` | `pai` | — |
| `tecela` | Tecelã | `tecela`; cor 1 | `barco` | `tecela` | — |
| `casa-avo` | Gente da multidão | grupo de 5 (`elenco` 310) | `barco` | `roda-avo` | — |
| `casa-pai` | Gente da multidão | grupo de 7 (`elenco` 330) | `barco` | `roda-pai` | — |
| `casa-tecela` | Gente da multidão | grupo de 6 (`elenco` 350) | `barco` | `roda-tecela` | — |

| N.º | Passo (linha no JSON) | Tipo | Objetivo na tela | O que o jogador faz | O que encerra | O que se diz |
|---|---|---|---|---|---|---|
| 1 | `barco` (36) | `cena` | Mande os discípulos subirem no barco | Ver a nota da cena. Vão com ele: os quatro. | A cena decide (nota). | ao abrir — Narrativa do jogo (`andre`): “O barco está pronto. Cabe todo mundo, se o…” |
| 2 | `despedir` (58) | `cada` | Despeça a multidão | Cuidar de cada um, em qualquer ordem: `avo` “Despedir-se dela” (gesto `maos`, `ombro`, 2,2 s); `pai` “Abençoar esta casa” (gesto `bencao`, 2,6 s); `tecela` “Tomar a mão dela” (gesto `mao`, `mao-direita`, 2,2 s). | Os 3 cuidados. | ao abrir — Narrativa do jogo: “Três casas ainda esperam na praia.”<br>com `avo` — Narrativa do jogo (`avo`): “Levo pão para a vizinha que não anda. Vou…”<br>com `pai` — Narrativa do jogo (`pai`): “Vim com fome e com pressa. Volto sem nenhuma…”<br>com `tecela` — Narrativa do jogo (`tecela`): “O caminho é escuro, mas somos muitos. Quem fica…”<br>no fim — Bíblia Livre · Marcos 6:46: “E, depois de os despedir, foi ao monte para…” |
| 3 | `monte` (87) | `ir` | Suba ao monte | Andar até `monte`. | Jesus a até 4 m de `monte`. | — |
| 4 | `orar` (96) | `gesto`<br>tempo: vento (`windy`) | Ore, sozinho no monte | Botão “Orar” em `monte` (raio 9 m): gesto `orar`, 7 s. | O toque aconteceu e a mão voltou. | — |
| 5 | `ver` (109) | `cena`<br>hora: noite (`night`) | Procure o barco no lago | Ver a nota da cena. | A cena decide (nota). | ao abrir — Bíblia Livre · Marcos 6:47: “Ao anoitecer, o barco estava no meio do mar…” |
| 6 | `andar` (119) | `cena` | Vá até eles | Ver a nota da cena. | A cena decide (nota). | — |
| 7 | `falar` (126) | `cena` | Fale com eles | Ver a nota da cena. | A cena decide (nota). | ao abrir — Bíblia Livre · Marcos 6:49: “Mas quando eles o viram andando sobre o mar…”<br>ao abrir — Bíblia Livre · Marcos 6:50 (trecho): “pois todos o viam, e ficaram perturbados.” |
| 8 | `subir` (136) | `cena` | Suba no barco com eles | Ver a nota da cena. | A cena decide (nota). | — |
| 9 | `margem` (143) | `navegar`<br>tempo: bom (`fair`) | Leve o barco até a praia | Levar o barco até `praia-do-oeste`. | O barco a até 13 m. | ao abrir — Bíblia Livre · Marcos 6:51: “E subiu a eles no barco, e o vento…”<br>ao abrir — Bíblia Livre · Marcos 6:52: “pois não haviam entendido o que tinha acontecido com…”<br>ao abrir — Narrativa do jogo (`simao`): “Doze cestos sobraram ontem, e esta noite eu só…” |
| 10 | `terra` (157) | `ir`<br>hora: manhã (`morning`) | Desça à praia | Andar até `areia`. | A cena decide (nota). | ao abrir — Narrativa do jogo (`tiago`): “Terra. Nunca gostei tanto de areia molhada.” |

Notas da cena. Os números entre parênteses são linhas de `Episodes/WalkingOnTheLake.swift`.

- `barco`: "Mandar que subam no barco" a menos de 9 m da beira; no toque Mc 6:45; sobem um a um por cima da borda, dois remam (353, 377-386). Termina quando o barco está a mais de 9 m da praia e sem fala (404).
- `despedir`: Três casas (`avo`, `pai`, `tecela`): quem se despediu leva a sua casa inteira (388-399).
- `ver`: "Olhar para o lago": Mc 6:48 parte 1; a câmera sai dos olhos dele, vai até o barco em 3,4 s, fica 7 s e volta em 3,4 s (354, 361-365, 435-445). Termina depois disso e sem fala (405).
- `andar`: A partir deste passo o lago o sustenta (`lakeHold = .yes`) até ele subir no barco (255). Sobre água funda: Mc 6:48 parte 2 (312-317). Correr a mais de 3,2 m/s a menos de 36 m por 0,6 s assusta: o barco rema 22 m para longe (318-329). Termina a menos de 17 m do barco, devagar, sem fuga e com o versículo dito, ou ao subir (406).
- `falar`: "Falar com eles" 4,2 s: Mc 6:50 (356, 372-376). Quem sobe sem falar diz ao sentar (263). Termina com a fala acabada (407).
- `subir`: Subir no barco número 10 da frota (10, 65). Termina com ele no leme (408); então o tempo passa a `fair` preso (428-431).
- `terra`: Os da tripulação descem pela proa, um a um (338-347). Termina com ele em terra a menos de 5 m de `areia`, seco, e todos desembarcados (410).

Versículos que o código da cena manda dizer, com a etiqueta Bíblia Livre: Marcos 6:45 “Logo depois, ordenou seus discípulos a…” (linha 380); Marcos 6:48 “E viu que se cansavam muito…” (linha 316).

Lugares usados pelos passos (os outros 14 nomes estão no campo `lugares` do JSON):

| Lugar | x | z | y | X no Unreal (cm) | Y no Unreal (cm) | Z no Unreal (cm) |
|---|---|---|---|---|---|---|
| `beira` | -2046 | 1127 | — | -204600 | 112700 | terreno |
| `monte` | -2221 | 1056 | — | -222100 | 105600 | terreno |
| `praia-do-oeste` | -2310 | 1345 | — | -231000 | 134500 | terreno |
| `areia` | -2328 | 1340 | — | -232800 | 134000 | terreno |

Página do fim: “Eles remaram a noite inteira contra o vento, e ele foi até eles andando. O barco ficou na praia do oeste: você pode voltar a usá-lo quando quiser.” (Narrativa do jogo); Bíblia Livre · Marcos 6:50 (trecho): “Tende coragem! Sou eu, não tenhais medo.”.

Quem fica no mundo: `pescador-do-oeste` em `rede`, diz “Esse barco amanheceu aqui. Perguntei a eles como atravessaram…”. Pelo código: O barco 10 fica na praia do oeste, se ninguém o levou a outro lugar ([WalkingOnTheLake.swift:464-467](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/WalkingOnTheLake.swift#L464-L467)).

### 6.15 `mc-decapolis` — Abre-te

| Campo | Valor |
|---|---|
| Passagem | Marcos 7:31-37 |
| Lugar (texto da lista) | Margem de Decápolis |
| Ordem na lista | 14 |
| Resumo na lista | “Do outro lado do lago, um homem que não ouve espera no meio de gente que fala por ele. O Evangelho não diz em que ponto da margem foi; o jogo o põe abaixo de Hipos.” (Narrativa do jogo) |
| Hora e tempo do começo | manhã (`morning`); chuva (`rain`) |
| Conta como cura (`cura`) | sim |
| Começo no jogo | x 5694; z 10898; rumo 247° |
| Começo no Unreal | X 569400; Y 1089800; Z do terreno; Yaw 247 para malha com frente em −Y (157 para seta em +X) |
| Abertura | Bíblia Livre · Marcos 7:31: “Então Jesus voltou a sair da região de Tiro…” |
| Dados e código | [`ios/Dados/missoes/mc-decapolis.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/Dados/missoes/mc-decapolis.json), [`ios/Dados/missoes/textos/mc-decapolis.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/Dados/missoes/textos/mc-decapolis.json), `Episodes/DeafManOfDecapolis.swift` |

Pessoas, na ordem em que entram. Os quatro discípulos (`simao`, `andre`, `tiago`, `joao`) andam com Jesus e não estão nesta tabela.

| Nome | Rótulo na tela | Figura, em ordem de preferência | Entra no passo | Onde | Corpo |
|---|---|---|---|---|---|
| `homem` | Homem surdo | `cordoeiro`; cor 5 | `caminho` | `homem` | — |
| `irmao` | Irmão do homem | `mercador`, `viajante`; cor 2 | `caminho` | `irmao` | — |
| `povo` | Gente da margem | grupo de 18 (`elenco` 40) | `caminho` | `povo` | — |

| N.º | Passo (linha no JSON) | Tipo | Objetivo na tela | O que o jogador faz | O que encerra | O que se diz |
|---|---|---|---|---|---|---|
| 1 | `caminho` (38) | `ir` | Desça até a margem do lago | Andar até `diante`. Vão com ele: os quatro. | Jesus a até 3,4 m de `diante`. | ao abrir — Narrativa do jogo (`simao`): “Estas são as terras das dez cidades. Aqui quase…”<br>ao abrir — Narrativa do jogo (`joao`): “Mas vieram esperar por ele, e com esta chuva.” |
| 2 | `pedido` (56) | `escutar` | Ouça o que eles pedem | Ficar a até 6 m de `diante` e ouvir. | Tudo dito e ouvido, no mínimo o tempo de leitura das falas. | ao abrir — Bíblia Livre · Marcos 7:32: “E trouxeram-lhe um surdo que dificilmente falava, e rogaram-lhe…”<br>ao abrir — Narrativa do jogo (`irmao`): “Desde a doença ele não ouve nada. As palavras…”<br>ao abrir — Narrativa do jogo (`irmao`): “Todos querem explicar ao mesmo tempo. Ele olha de…” |
| 3 | `chamar` (71) | `cena` | Chame o homem sem palavras | Ver a nota da cena. | A cena decide (nota). | — |
| 4 | `aparte` (81) | `cena` | Leve-o à parte, até a árvore | Ver a nota da cena. | A cena decide (nota). | — |
| 5 | `ouvidos` (89) | `cuidar` | Toque os ouvidos dele | Botão “Tocar os ouvidos dele” em `homem` (alcance 1,9 m): gesto `maos`, parte `ouvido`, 3,2 s. | O toque aconteceu e a mão voltou. | no toque — Bíblia Livre · Marcos 7:33 (trecho): “E tomando-o em separado da multidão, pôs os seus…” |
| 6 | `lingua` (103) | `cuidar` | Toque a língua dele | Botão “Tocar a língua dele” em `homem` (alcance 1,9 m): gesto `mao`, parte `boca`, 2,6 s. | O toque aconteceu e a mão voltou. | no toque — Bíblia Livre · Marcos 7:33 (trecho): “cuspiu, e tocou-lhe a língua.” |
| 7 | `ceu` (116) | `gesto` | Levante os olhos ao céu | Botão “Levantar os olhos ao céu”: gesto `orar`, 4,2 s. | O toque aconteceu e a mão voltou. | no fim — Bíblia Livre · Marcos 7:34: “Depois, levantando os olhos ao céu, suspirou, e disse…” |
| 8 | `ouvir` (127) | `cena`<br>tempo: bom (`fair`) | Fique com ele | Ver a nota da cena. | A cena decide (nota). | ao abrir — Bíblia Livre · Marcos 7:35: “Imediatamente os ouvidos dele se abriram, e o que…”<br>ao abrir — Narrativa do jogo (`homem`): “Este barulho… é a chuva? Ela faz barulho quando…” |
| 9 | `volta` (139) | `acompanhar` | Volte com ele até o povo | Andar com `homem`, que vai a 1,7 m/s até `diante`. | `homem` a menos de 0,9 m do lugar e Jesus a até 5 m. | ao abrir — Narrativa do jogo (`homem`): “Escute os burros! Escute a água! E isto é…”<br>ao abrir — Narrativa do jogo (`homem`): “Vou chamar o meu irmão pelo nome. Faz muito…” |
| 10 | `silencio` (153) | `gesto` | Peça que não contem a ninguém | Botão “Pedir que não contem a ninguém” em `diante` (raio 5 m): gesto `ordem`, 2,2 s. | O toque aconteceu e a mão voltou. | ao abrir — Narrativa do jogo (`irmao`): “Ele me chamou. Vocês ouviram? Ele me chamou pelo…”<br>no fim — Bíblia Livre · Marcos 7:36: “Jesus lhes mandou que a ninguém dissessem; porém, quanto…”<br>no fim — Bíblia Livre · Marcos 7:37: “E ficavam muito admirados, dizendo: Ele faz tudo bem!…” |

Notas da cena. Os números entre parênteses são linhas de `Episodes/DeafManOfDecapolis.swift`.

- `chamar`: O som fica abafado (0,9) de 0,2 a 8 s para mostrar o que ele ouve (170). "Acenar para ele", alcance 3,2 m, 0,9 s, só vale diante dos olhos dele: menos de 4 m e menos de 0,95 rad da frente (58-61, 109-128). Termina com ele chamado (147).
- `aparte`: Ele segue 0,9 a 2,35 m/s enquanto vê; a mais de 7,5 m perde-o e procura em volta (86-104). "Pedir que esperem" faz a multidão parar, fato `esperam` (112, 129-141). Termina a menos de 3,2 m da `sombra`, ele a menos de 3 m, a multidão a mais de 9 m (148).
- `ouvir`: Abafado 0,85 desde `ouvidos`; o som volta entre 0,6 e 3,4 s (171-172). Termina depois de 10 s e sem fala (149).
- `silencio`: No fim o povo se espalha em três direções a 1,7 m/s (154-162).

Lugares usados pelos passos (os outros 18 nomes estão no campo `lugares` do JSON):

| Lugar | x | z | y | X no Unreal (cm) | Y no Unreal (cm) | Z no Unreal (cm) |
|---|---|---|---|---|---|---|
| `diante` | 5630,4 | 10925,4 | — | 563040 | 1092540 | terreno |
| `sombra` | 5591,6 | 10955,4 | — | 559160 | 1095540 | terreno |

Página do fim: “Ele pediu silêncio, e a notícia correu a margem inteira. Quem passar por ali vai ouvir aquele homem de longe.” (Narrativa do jogo); Bíblia Livre · Marcos 7:37 (trecho): “Ele faz tudo bem! Aos surdos faz ouvir, e…”.

Quem fica no mundo: `homem` em `estrada`, diz “Reconheci os seus passos antes de ver o senhor…”; `irmao` em `estrada-irmao`, diz “Ele fala o dia inteiro. Eu deixo. Esperei anos…”.

### 6.16 `mc-betsaida` — Pela mão, para fora da aldeia

| Campo | Valor |
|---|---|
| Passagem | Marcos 8:22-26 |
| Lugar (texto da lista) | Betsaida |
| Ordem na lista | 15 |
| Resumo na lista | “Um cego espera sentado junto ao muro. Leve-o pela mão até o campo: a vista dele volta em dois tempos. O lugar exato de Betsaida ainda é discutido; o jogo a põe no monte acima do lago.” (Narrativa do jogo) |
| Hora e tempo do começo | manhã (`morning`); bom (`fair`) |
| Conta como cura (`cura`) | sim |
| Começo no jogo | x 5222,6; z -3076; rumo 355° |
| Começo no Unreal | X 522260; Y -307600; Z do terreno; Yaw 355 para malha com frente em −Y (265 para seta em +X) |
| Abertura | Bíblia Livre · Marcos 8:22 (trecho): “Então veio a Betsaida.” |
| Dados e código | [`ios/Dados/missoes/mc-betsaida.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/Dados/missoes/mc-betsaida.json), [`ios/Dados/missoes/textos/mc-betsaida.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/Dados/missoes/textos/mc-betsaida.json), `Episodes/ManOfBethsaida.swift` |

Pessoas, na ordem em que entram. Os quatro discípulos (`simao`, `andre`, `tiago`, `joao`) andam com Jesus e não estão nesta tabela.

| Nome | Rótulo na tela | Figura, em ordem de preferência | Entra no passo | Onde | Corpo |
|---|---|---|---|---|---|
| `amigo` | Irmão do cego | `pastor`, `viajante`; cor 1 | `chamado` | `amigo-chega` | — |
| `cego` | Homem cego | `oleiro`; cor 6 | `chamado` | `muro` | `sentado` |
| `irma` | Vizinha | `matriarca`, `feirante`; cor 4; 1,55 m | `chamado` | `irma-ao-lado` | `cruzados` |
| `vizinhos` | Vizinho | grupo de 13 (`elenco` 21) | `chamado` | `vizinhos-vem` | — |

| N.º | Passo (linha no JSON) | Tipo | Objetivo na tela | O que o jogador faz | O que encerra | O que se diz |
|---|---|---|---|---|---|---|
| 1 | `chamado` (37) | `acompanhar` | Siga o homem que veio chamar você | Andar com `amigo`, que vai a 1,45 m/s até `junto-do-muro`. Vão com ele: os quatro. | `amigo` a menos de 0,9 m do lugar e Jesus a até 4,4 m. | ao abrir — Narrativa do jogo (`amigo`): “Disseram que era o senhor, e eu desci correndo…”<br>ao abrir — Narrativa do jogo (`amigo`): “É o meu irmão. Ele já enxergou um dia…” |
| 2 | `pedido` (58) | `escutar` | Ouça o que eles pedem | Ficar a até 5 m de `junto-do-muro` e ouvir. | Tudo dito e ouvido, no mínimo o tempo de leitura das falas. | ao abrir — Bíblia Livre · Marcos 8:22 (trecho): “E trouxeram-lhe um cego, e rogaram-lhe que o tocasse.”<br>ao abrir — Narrativa do jogo (`cego`): “Todos se calaram de repente. Foi o senhor que…” |
| 3 | `mao` (73) | `levantar` | Tome o homem pela mão | Botão “Tomar pela mão” em `cego` (alcance 1,9 m): toma a mão e ergue, 2,4 s. | O toque aconteceu e a mão voltou. | no toque — Bíblia Livre · Marcos 8:23 (trecho): “Ele tomou o cego pela mão e o tirou…” |
| 4 | `fora` (84) | `cena` | Leve-o pela mão para fora da aldeia | Ver a nota da cena. | A cena decide (nota). | — |
| 5 | `primeira` (95) | `cuidar` | Ponha as mãos sobre ele | Botão “Pôr as mãos sobre os olhos dele” em `cego` (alcance 1,9 m): gesto `maos`, parte `olhos`, 3,4 s. | O toque aconteceu e a mão voltou. | no toque — Bíblia Livre · Marcos 8:23 (trecho): “Depois cuspiu nos olhos dele e, pondo as mãos…” |
| 6 | `arvores` (109) | `cena` | Veja com os olhos dele | Ver a nota da cena. | A cena decide (nota). | ao abrir — Bíblia Livre · Marcos 8:24: “Ele levantou os olhos e disse: Vejo as pessoas…” |
| 7 | `segunda` (118) | `cuidar` | Ponha de novo as mãos sobre os olhos dele | Botão “Pôr as mãos de novo” em `cego` (alcance 1,9 m): gesto `maos`, parte `olhos`, 3,4 s. | O toque aconteceu e a mão voltou. | no toque — Bíblia Livre · Marcos 8:25 (trecho): “Então Jesus pôs de novo as mãos sobre os…” |
| 8 | `clareza` (131) | `cena` | Veja com os olhos dele | Ver a nota da cena. | A cena decide (nota). | ao abrir — Bíblia Livre · Marcos 8:25 (trecho): “Assim ele ficou restabelecido, e passou a ver todos…” |
| 9 | `casa` (140) | `acompanhar` | Ande com ele até o caminho de casa | Andar com `cego`, que vai a 1,05 m/s até `volta`. | `cego` a menos de 0,9 m do lugar e Jesus a até 4,4 m. | ao abrir — Bíblia Livre · Marcos 8:26: “Então o mandou para sua casa, dizendo: Não entres…”<br>ao abrir — Narrativa do jogo (`cego`): “Aquilo é o lago. Eu lembrava dele menor.”<br>ao abrir — Narrativa do jogo (`cego`): “E o senhor vinha o tempo todo do meu…” |

Notas da cena. Os números entre parênteses são linhas de `Episodes/ManOfBethsaida.swift`.

- `fora`: Mão na mão, ele anda 0,64 m ao lado. Mais de 1,95 m/s por 0,55 s, ou 1,5 m de distância por 1,6 s, solta a mão (93-101). Cinco coisas no chão (jarro, cesto, pedra, saco, corda): a menos de 0,44 m delas ele tropeça (7, 103-110). "Tomar pela mão" recomeça, alcance 1,9 m (122-132). Três falas dele pelo caminho, aos 12%, 42% e 72% de 62 m (113-117). Os vizinhos ficam na última casa (119). Termina na mão dele, a menos de 3 m de `fora` (184).
- `arvores`: A imagem corre para o claro em 0,7 s e o jogador vê com os olhos do homem, embaçado 0,92 (170-180); os vizinhos andam de um lado para outro (155-166). Termina depois de 9 s e sem fala (185).
- `clareza`: De novo os olhos dele; o embaçado some entre 1,5 e 4,9 s (178). Termina depois de 10 s e sem fala (186).

Lugares usados pelos passos (os outros 16 nomes estão no campo `lugares` do JSON):

| Lugar | x | z | y | X no Unreal (cm) | Y no Unreal (cm) | Z no Unreal (cm) |
|---|---|---|---|---|---|---|
| `junto-do-muro` | 5223,4 | -3147,6 | — | 522340 | -314760 | terreno |
| `fora` | 5224,2 | -3087,5 | — | 522420 | -308750 | terreno |
| `volta` | 5246 | -3089 | — | 524600 | -308900 | terreno |

Página do fim: “Ele foi para casa pelo campo, sem entrar na aldeia. Quando você passar por ali, vai encontrá-lo trabalhando, de olhos bem abertos.” (Narrativa do jogo); Bíblia Livre · Marcos 8:25 (trecho): “Assim ele ficou restabelecido, e passou a ver todos…”.

Quem fica no mundo: `cego` em `campo`, diz “Bom dia! Vi o senhor de longe, desde a…”; `amigo` em `campo-amigo`, diz “Ele me conta as cores das coisas o dia…”.

---

## 7. A abertura, a primeira passagem e o que vem logo depois

### 7.1 O filme e a descida do céu

Um jogo novo começa com um filme de 55,7 s, `PrivateAssets/abertura.mp4`, que não está no Git. As legendas estão em [`ios/Dados/abertura.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/Dados/abertura.json) e são todas literais, com "Bíblia Livre · referência".

| De (s) | Até (s) | Referência |
|---|---|---|
| 2,0 | 7,3 | Isaías 9:2 |
| 8,4 | 14,2 | Lucas 2:7 |
| 15,2 | 21,5 | Lucas 2:52 |
| 22,3 | 26,9 | Marcos 1:9 |
| 27,3 | 31,1 | Marcos 1:10 |
| 32,2 | 38,8 | Marcos 1:13 |
| 40,5 | 44,7 | Marcos 1:14 |
| 45,3 | 49,1 | Marcos 1:15 |
| 50,1 | 54,1 | Marcos 1:16 |

O filme pode ser pulado e revisto em Ajustes ("Ver a abertura"). Se o arquivo falta, falha ou fica 6 s parado, o jogo segue sem ele ([`App/PrologueView.swift:47-60`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/PrologueView.swift#L47-L60)).

Depois a câmera desce do céu até as costas de Jesus: 11,6 s, de 380 m de altura, com 1,1 s dentro da nuvem ([`Game/SkyArrival.swift:5-9`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/SkyArrival.swift#L5-L9)). Os comandos não respondem durante a descida; o jogador pode apressá-la, oito vezes mais depressa ([`:29`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/SkyArrival.swift#L29)). A primeira missão só anda quando o filme termina.

### 7.2 `mc-pescadores` — Pescadores de gente, Marcos 1:16–20

Dados em [`src/data/mc-pescadores.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/src/data/mc-pescadores.json); regras em `Missions.swift`. Os pontos vêm de [`public/world/cafarnaum.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/public/world/cafarnaum.json).

![Jesus, de costas, em pé nas pedras da praia. À frente, dois pescadores trabalham com a água nos tornozelos, ao lado de dois barcos de madeira.](../imagens/jogo/04-pescadores.jpg)

*Simão e André no trabalho, antes do chamado. Jogo do iPhone, desenhado na prévia do PC.*

| Ponto | x | z | X no Unreal (cm) | Y no Unreal (cm) |
|---|---|---|---|---|
| `start`, começo | −9,1 | 35,1 | −910 | 3510 |
| `beach`, praia | −12 | 335 | −1200 | 33500 |
| `simao` | −204,5 | 433,8 | −20450 | 43380 |
| `barco_margem` | −368 | 533,4 | −36800 | 53340 |
| `barco` de Zebedeu | −386,5 | 551,8 | −38650 | 55180 |

Z vem do terreno. O rumo do começo não é um número fixo: Jesus olha para o primeiro ponto da rota até a praia que esteja a mais de 12 m ([`GameSimulation.swift:530-533`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/GameSimulation.swift#L530-L533)).

| N.º | Objetivo na tela | O que o jogador faz | O que encerra | O que se diz | Contador |
|---|---|---|---|---|---|
| 1 | Desça até a praia | Anda até o lago. | Está a até 18 m de `beach`, ou em chão a até 0,6 m com o lago a menos de 45 m ([`Missions.swift:153`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Missions.swift#L153), [`GameSimulation.swift:522-527`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/GameSimulation.swift#L522-L527)). | — | 0 |
| 2 | Chame Simão e André | Botão "Chamar" a até 7 m de `simao`. | A fala acabou. | Bíblia Livre · Marcos 1:17: "Vinde após mim, e farei serdes pescadores…" | 2 |
| 3 | Chame Tiago e João | Botão "Chamar" a até 13 m de `barco_margem`. | A fala acabou. | Bíblia Livre · Marcos 1:20: "eles deixaram o seu pai Zebedeu no…" | 4 |

As fases são `intro`, `play`, `line` e `done` ([`Missions.swift:42`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Missions.swift#L42)). `intro` espera o começo; `line` dura o tempo de leitura; `done` abre a página do fim.

**Como eles vêm** (`Calling/Calling.swift`). Cada um dos quatro passa por trabalhando, chamado, saltando (só Tiago e João, por cima da borda do barco, 0,74 s, [`:257`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Calling/Calling.swift#L257)), vindo e seguindo.

| Número | Valor | Fonte |
|---|---|---|
| Atraso de cada um depois da palavra: Simão, André, Tiago, João | 0,30; 0,48; 0,34; 0,62 s | [`Calling/Calling.swift:238`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Calling/Calling.swift#L238) |
| Larga o que tem na mão; começa a andar | +0,35 s; +0,62 s | [`:244-248`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Calling/Calling.swift#L244-L248) |
| Corrida até Jesus, no máximo; últimos passos | 4,35 m/s; 1,45 m/s | [`:283`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Calling/Calling.swift#L283) |
| Lugar de cada um atrás de Jesus (à direita, atrás) | Simão −1,20 / −0,10; André 1,25 / 0,25; Tiago −0,98 / 1,60; João 1,02 / 1,85 m | [`:105`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Calling/Calling.swift#L105) |
| Velocidade máxima ao seguir | 5,6 m/s | [`:401`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Calling/Calling.swift#L401) |
| Câmera que mostra a chamada | 7 s | [`:484`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Calling/Calling.swift#L484) |

No barco ficam Zebedeu (figura `anciao`, 1,71 m) e dois empregados (1,74 m e 1,72 m) ([`Calling/BoatFamily.swift:7-11`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Calling/BoatFamily.swift#L7-L11)). Eles não são chamados e continuam ali.

**Página do fim** ([`App/MissionBanner.swift:179-198`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/MissionBanner.swift#L179-L198)): "MISSÃO CONCLUÍDA", o contador "Discípulos" com quatro pontos, "Simão, André, Tiago e João deixaram as redes." com "Narrativa do jogo", e os botões "Continuar explorando" e "Jogar de novo".

### 7.3 Logo depois: a volta, o ensino e a região

| Etapa | Gatilho | O que se diz | Fonte |
|---|---|---|---|
| Volta a Cafarnaum | Jesus a até 25 m do ponto `start` ([`Story/Story.swift:34`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Story/Story.swift#L34)) | Bíblia Livre · Marcos 1:21 até o primeiro ponto e vírgula: "Eles entraram em Cafarnaum" | [`Story/FreeRoam.swift:24-58`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Story/FreeRoam.swift#L24-L58) |
| Ensino na porta da sinagoga | Botão "Ensinar" a até 6 m do lugar; some além de 7,5 m; durante a fala, passar de 12 m do lugar interrompe | Marcos 1:21, o resto; Marcos 1:22 até a primeira vírgula; no fim, anúncio de Marcos 1:29 | [`Story/Teaching.swift:38-41`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Story/Teaching.swift#L38-L41), dados em [`src/data/mc-ensino.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/src/data/mc-ensino.json) |
| Lugares da região | Entrar no raio: fonte bíblica 60 m, passagem 25 m, relevo 30 m | Faixa de 6 s com o nome | [`Story/Places.swift:14`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Story/Places.swift#L14), [`Story/Story.swift:73-78`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Story/Story.swift#L73-L78) |

Os cinco lugares são "Cafarnaum", "Margem do mar da Galileia", "Redes de Simão e André", "Barco de Zebedeu" e "Mirante do mar da Galileia". O painel diz "O episódio termina aqui. A região continua aberta para caminhar." ([`Story/Story.swift:107`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Story/Story.swift#L107)).

Nada disto é pré-requisito de outra missão.

---

## 8. O Templo

### 8.1 O que é

`mt-templo`, "Casa de oração", Mateus 21:12–13. Dados em [`src/data/templo.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/src/data/templo.json), regras em `Temple/`. É uma fase à parte: tem mapa próprio, simulação própria e coordenadas próprias. Entrar nele salva a Galileia e a deixa parada como está; sair volta ao mesmo lugar ([`App/GameModel.swift:785-808`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/GameModel.swift#L785-L808)).

![Jesus, de costas, no átrio do Templo. No pátio de pedra clara há mesas com moedas, cambistas sentados, compradores e uma fileira de colunas.](../imagens/jogo/06-atrio-do-templo.jpg)

*O átrio do Templo, com as mesas dos cambistas. Jogo do iPhone, desenhado na prévia do PC.*

### 8.2 Passos

| N.º | id e objetivo | O que o jogador faz | O que encerra | O que se diz |
|---|---|---|---|---|
| 1 | `entrar`, "Entre no Templo" | Atravessa o portão. | z < 12,6 m e \|x\| < 22 m ([`Temple/TempleCourt.swift:55`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TempleCourt.swift#L55)) | Mateus 21:12: "Jesus entrou no Templo de Deus" |
| 2 | `mesas`, "Vire as mesas dos cambistas" | Botão "Virar a mesa", cinco vezes, a até 1,75 m. | A quinta mesa caiu e a fala acabou. | Mateus 21:12: "virou as mesas dos cambistas" |
| 3 | `cadeiras`, "Vire as cadeiras dos que vendiam pombas" | Botão "Virar a cadeira", quatro vezes, a até 1,45 m, só depois que ninguém está sentado nela. O vendedor se levanta quando Jesus chega a 3,6 m. | A quarta cadeira caiu e a fala acabou. | Mateus 21:12: "e as cadeiras dos que vendiam pombas." |
| 4 | `palavra`, "Diga o que está escrito" | Botão "Falar", em qualquer lugar do pátio. | A fala acabou. | Mateus 21:13: "Está escrito: “Minha casa será chamada casa…" |

Todas as falas são trechos literais com "Bíblia Livre · referência". As fases são `intro`, `play`, `windup`, `line` e `done` ([`Temple/TemplePlay.swift:51`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TemplePlay.swift#L51)). `windup` dura 0,62 s, do momento em que as mãos agarram até a peça virar ([`:53`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TemplePlay.swift#L53)).

### 8.3 O pátio e as pessoas

Coordenadas do Templo: a mesma convenção de eixos, com a origem no pátio. A conversão é a da [seção 1.2](#12-conversão-de-lugares-e-ângulos). Onde pôr esse pátio num mundo do Unreal não está no código; **sugestão**: um mapa separado, como é hoje.

| Número | Valor | Fonte |
|---|---|---|
| Meio pátio | 22 × 15 m | [`Temple/TempleCourt.swift:48`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TempleCourt.swift#L48) |
| Muros | 9 m | [`:48`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TempleCourt.swift#L48) |
| Portão; meia largura | (0; 15); 2,6 m | [`:50`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TempleCourt.swift#L50) |
| Saída leste; meia largura | (22; −2); 2,4 m | [`:50`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TempleCourt.swift#L50) |
| Começo | (0; 21,5) | [`:51`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TempleCourt.swift#L51) |
| Profundidade dos pórticos | 4,5 m | [`:57`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TempleCourt.swift#L57) |
| Mesa: comprimento, fundo, altura | 1,56; 0,78; 0,78 m | [`:44`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TempleCourt.swift#L44) |
| Cadeira: largura, fundo, assento | 0,46; 0,44; 0,46 m | [`:45`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TempleCourt.swift#L45) |
| Moedas por mesa | 40 | [`src/data/templo.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/src/data/templo.json) |
| Pessoas | 29 no pátio (5 cambistas, 8 compradores, 4 vendedores, 2 compradores junto às cadeiras, 10 peregrinos) e 6 na galeria | [`:70-110`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TempleCourt.swift#L70-L110) |
| Gaiolas | 12 | `Temple/TempleCourt.swift` |
| Andar, apressar, passear das pessoas | 1,25; 2,05; 0,62 m/s | [`Temple/TemplePeople.swift:38`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TemplePeople.swift#L38) |

Ninguém é tocado, ferido nem perseguido: as pessoas se assustam, recolhem o que é seu e saem. A nota do próprio dado diz que o texto não dá número de mesas nem de cadeiras; as quantidades são do jogo, e as moedas espalhadas vêm de João 2:15. Os paralelos, na tela de leitura, são Marcos 11:15–17, Lucas 19:45–46 e João 2:13–17.

### 8.4 Fim e saída

1,4 s depois da última fala vem a página do fim ([`Temple/TempleSimulation.swift:253`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TempleSimulation.swift#L253)). O jogador pode continuar no pátio, ir até a saída leste, "Viajar à Galileia" ([`:360`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TempleSimulation.swift#L360)), ou ao parapeito, "Ver Jerusalém" e "Olhar o portão" ([`:361`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Temple/TempleSimulation.swift#L361)).

O Templo só é salvo no fim, como `mt-templo` com 4 feitos e mais uma vez vivida. **Quem sai no meio perde o que fez ali**, e a próxima visita começa do portão. "Jogar de novo" monta tudo outra vez ([`App/TempleModel.swift:143-152`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/TempleModel.swift#L143-L152)).

---

## 9. Diário, cronologia, recompensas e progresso

### 9.1 O diário

O jogo não tem um diário em que o jogador escreva ou releia o que viveu; [`ios/README.md`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/README.md) o lista como "ainda fora do app". O que existe com esse nome no código é o resumo da página Jornada do menu ([`App/GameModel.swift:830-852`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/GameModel.swift#L830-L852)), refeito quando o menu abre: objetivo e dica atuais, passagens vividas, lugares achados, dia e hora, bolsa, encomenda em curso, estado do salvamento e "Voltar a lugar seguro".

O menu tem seis páginas: Jornada, Missões, Mapa, Bíblia, Ofícios e Ajustes ([`App/MenuView.swift:5`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/MenuView.swift#L5)).

### 9.2 A página das missões

"n de N vividas" e um cartão por missão com título, passagem, lugar, resumo e o estado: "Vivida" ou "passo de passos". Os botões são "Jogar", "Continuar", "Do começo" e "Viver de novo" ([`App/MissionsView.swift:69-75`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/MissionsView.swift#L69-L75)). A missão aberta fica em cima, em "AGORA", com "Continuar" e "Deixar para depois" ([`:25-38`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/MissionsView.swift#L25-L38)). No mapa, um losango dourado marca cada começo.

A página do fim mostra o versículo, o `texto` de `fim`, "Próxima: …" e os botões "Continuar explorando" e "Ver todas as missões" ([`:106-148`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/MissionsView.swift#L106-L148)). A próxima é a primeira não vivida depois desta na lista; se não há, a primeira não vivida antes dela ([`Episodes/MissionList.swift:46-51`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/MissionList.swift#L46-L51)).

### 9.3 O painel durante o jogo

Objetivo, dica, distância em metros, "Missão n de N" na primeira passagem ou "título · n de N" nas outras, e a fala com a etiqueta ([`App/MissionBanner.swift:61-67`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/MissionBanner.swift#L61-L67)). O título da abertura fica 4,6 s ([`:10`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/MissionBanner.swift#L10)).

### 9.4 A cronologia

A página Bíblia mostra "A história em ordem", de [`src/data/biblia-cronologica.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/src/data/biblia-cronologica.json): dez momentos, 26 versículos literais.

| Momento | Passagem principal |
|---|---|
| nascimento | Lucas 2:6–7 |
| batismo | Marcos 1:9–11 |
| Caná | João 2:7–9 |
| ensino | Mateus 5:3–5 |
| pães | João 6:10–11 |
| entrada em Jerusalém | Mateus 21:8–9 |
| refeição | Lucas 22:19–20 |
| cruz | João 19:28–30 |
| túmulo | Marcos 16:5–7 |
| reencontros | Mateus 28:18–20 |

Cada momento traz `titulo`, `fase`, `lugar`, `evangelho`, `versiculos` e `passagens` paralelas com a relação entre elas ("Também em: …"). A passagem jogável dos pescadores entra na lista depois do último momento do mesmo Evangelho que vem antes dela, e cada versículo dela leva "Vivido", "Agora" ou "A seguir" ([`Story/Bible.swift:23-26`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Story/Bible.swift#L23-L26)). Ler não abre nem fecha nada. As 16 missões do mundo aberto não aparecem na cronologia.

### 9.5 Recompensas

**Nenhuma missão dá moedas, pontos, níveis ou itens.** O que uma missão deixa é:

1. as pessoas de `permanece`, que o reconhecem e falam com ele;
2. a mudança do mundo escrita no código da cena (telhado remendado, campo semeado, barco na praia do oeste);
3. a marca "Vivida" e a página do fim;
4. se `cura` é verdadeiro, mais uma cura na memória da cidade.

Nove missões têm `cura`: `mc-sinagoga`, `mc-sogra`, `mc-leproso`, `mc-telhado`, `mc-mao`, `mc-sepulcros`, `mc-manto`, `mc-decapolis` e `mc-betsaida`. As curas das ruas e as das missões se somam; o jogador não vê a conta. Cinco curas desde o último entardecer trazem a cidade à porta de Simão ao pôr do sol, com três doentes, oito vizinhos e Marcos 1:32–34 ([`Healing/SunsetCrowd.swift:7-8`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/SunsetCrowd.swift#L7-L8)). Isso acontece a menos de 130 m da casa, e o sol espera enquanto Jesus está a menos de 45 m.

Nas ruas há doentes entre as missões (`Healing/RoadOfMercy.swift`): no máximo dois esperando numa cidade e um numa estrada ([`:11`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/RoadOfMercy.swift#L11)), a 55 m ou mais um do outro ([`:8`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/RoadOfMercy.swift#L8)), postos entre 40 e 116 m de Jesus ([`:9`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/RoadOfMercy.swift#L9)). Os gestos livres (orar, abençoar, sentar-se, ensinar, repartir o pão, chamar) não curam e não multiplicam nada.

Moedas vêm só do comércio: +2 por encomenda entregue, +1 por venda ([`MarketPlay.swift:100`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/MarketPlay.swift#L100), [`:131`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/MarketPlay.swift#L131), [`:147`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/MarketPlay.swift#L147)) e, na rota entre cidades, 2 + preço + distância ÷ 5000 m, arredondada para baixo ([`Galilee/GalileeJourney.swift:131`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/GalileeJourney.swift#L131)).

### 9.6 Os ofícios

Seis ofícios fora das missões ([`Story/VillageTasks.swift:9-16`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Story/VillageTasks.swift#L9-L16)). Cada um termina com "Ofício concluído · título" e não dá prêmio.

| id | Título | Etapas |
|---|---|---|
| `bread` | Do grão ao pão | `milled`, `baked` |
| `yard` | Bichos do quintal | `fed`, `watered` |
| `market` | Da olaria à feira | `accepted`, `delivered`, `bought`, `shared` |
| `table` | Mãos de artesão | `picked`, `placed` |
| `lake` | Pesca no cais | `caught`, `perfect` |
| `evening` | Luz na janela | `night`, `light` |

### 9.7 O que conta como progresso

Uma missão está vivida quando o registro das missões a tem em `vividas` ou o save tem `completions` maior que zero ([`EpisodeDirector.swift:39`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodeDirector.swift#L39)). Repeti-la soma uma vez e não apaga nada.

---

## 10. O save e os outros registros

Tudo é texto guardado por chave (hoje, nas preferências do aplicativo). Há um save principal e vários registros pequenos que levam o `id` do save no nome da chave.

### 10.1 O save principal

`Save.swift`. Chave `gta:save`; a cópia boa anterior em `gta:save:prev`. É JSON, o mesmo da versão web.

| Campo | Tipo | Sentido |
|---|---|---|
| `v` | inteiro | Versão. Hoje **1** (`saveVersion`, [`Save.swift:4`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Save.swift#L4)). |
| `id` | texto | Identidade do jogo salvo. |
| `createdAt`, `updatedAt` | número | Milissegundos desde 1970. |
| `playSeconds` | número | Segundos jogados na primeira passagem. Visitas ao mundo aberto não contam ([`GameSimulation.swift:633`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/GameSimulation.swift#L633)). |
| `episodes` | objeto id → `{missionsDone, completions, firstCompletedAt, lastCompletedAt}` | Progresso por missão. As duas datas podem ser nulas. |
| `current` | `{episode, mission, pos: {x, z}, heading}` ou nulo | Lugar na primeira passagem. A chave precisa existir, mesmo nula. `heading` é em radianos. |

`pos` está em metros do jogo. **Sugestão**: no Unreal, guardar os mesmos números do jogo e converter só ao colocar o ator; assim um save continua legível dos dois lados.

### 10.2 Quando se escreve

| Momento | Fonte |
|---|---|
| Um passo da primeira passagem terminou, ou passaram mais de 10 s | [`App/GameModel.swift:538`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/GameModel.swift#L538) |
| O menu abriu | [`:821`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/GameModel.swift#L821) |
| Uma missão foi escolhida | [`:453`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/GameModel.swift#L453) |
| Antes de entrar no Templo; no fim dele | [`:788`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/GameModel.swift#L788); [`:795-802`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/GameModel.swift#L795-L802) |
| O aplicativo saiu da frente | [`:937`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/GameModel.swift#L937) |
| A página do fim de uma missão apareceu | [`:539-540`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/GameModel.swift#L539-L540), [`:952-955`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/GameModel.swift#L952-L955) |

Durante uma visita ao mundo aberto o save principal não é reescrito por esses momentos, salvo no fim de uma missão: o lugar da visita e a missão aberta vão para os registros próprios ([`:960-962`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/GameModel.swift#L960-L962)). Sobre um telhado ou montado, o lugar guardado é o último da rua ([`GameSimulation.swift:653`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/GameSimulation.swift#L653)). Quem sai no meio do filme ou da descida recomeça do filme ([`App/GameModel.swift:963-964`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/GameModel.swift#L963-L964)). Uma escrita que falhou é tentada de novo na próxima vez, e a página Jornada avisa.

### 10.3 O que torna um save inválido

`parseSave` ([`Save.swift:147-175`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Save.swift#L147-L175)) devolve um destes resultados:

| Resultado | Quando | O que o jogo faz |
|---|---|---|
| vazio | não há texto | Começa um jogo novo. |
| corrompido | não é JSON; falta `v`; `id`, datas, `episodes` ou `current` faltam ou têm o tipo errado | Guarda o texto em `gta:save:corrupt:<milissegundos>`, tenta `gta:save:prev` e, se ela também falha, começa um jogo novo ([`:198-214`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Save.swift#L198-L214)). |
| mais novo | `v` maior que 1 | Não apaga e não escreve por cima. O jogador pode jogar, sem salvar. |
| indisponível | o armazenamento não pôde ser lido | O mesmo: joga sem salvar. |
| bom | tudo confere | Continua. |

**Não há migração**: só existe a versão 1. Um save bom também é ajustado ao mundo: se `current` aponta para outra missão que não a do progresso, ou para um ponto onde hoje não se pode estar em pé, Jesus começa no começo ([`GameSimulation.swift:355-361`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/GameSimulation.swift#L355-L361)). O progresso fica.

[`Save.swift:100-113`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Save.swift#L100-L113) sabe unir dois saves: vale o maior de cada progresso, e o lugar do mais recente. Nenhum lugar do aplicativo chama essa função hoje.

### 10.4 O registro das missões

Chave `gta:missoes:v1:<id do save>` (`Episodes/EpisodeRecord.swift`). Máximo 65.536 bytes.

| Campo | Tipo | Sentido |
|---|---|---|
| `v` | 1 | Versão. |
| `aberta` | estado ou ausente | A missão jogada por último. |
| `abertas` | objeto id → estado | As outras deixadas no meio. Registros antigos não têm o campo. |
| `vividas` | lista de ids | Vividas até o fim. |
| `ruas` | objeto nome → texto | Memória das cenas de rua. |

Um **estado** é `{id, step, done: [nomes], facts: {chave: texto}, place: [x, z, rumo em radianos]}`. A escolha feita num passo é o fato `escolha:<id do passo>`.

Um registro com outra versão, ilegível ou grande demais fica intocado, e o que acontece naquela visita não é guardado ([`:25-36`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodeRecord.swift#L25-L36), [`:60-63`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodeRecord.swift#L60-L63)). Um `step` que não existe mais no roteiro é ignorado, e a missão começa do começo ([`EpisodeDirector.swift:61`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/EpisodeDirector.swift#L61)). Por isso **mudar a ordem ou o número de passos de uma missão muda o sentido de um estado guardado**: o número do passo é guardado, não o nome.

Em `ruas`, `RoadOfMercy` guarda as curas (até 12 à espera, até 120 curados, a conta e o entardecer; [`Healing/MercyMemory.swift:4-45`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Healing/MercyMemory.swift#L4-L45)), e `FreeGestures` guarda as amizades dos gestos livres (até 48; [`Game/FreeGestures.swift:50-74`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/FreeGestures.swift#L50-L74)).

### 10.5 Os outros registros

| Chave | Guarda | Limite | Fonte |
|---|---|---|---|
| `gta:world-state:v1:<id>` | encontros e o ensino, em etapas que nunca voltam; revisão de conteúdo `cafarnaum-r15` | 65.536 bytes, 500 encontros | [`Story/WorldRecord.swift:12-41`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Story/WorldRecord.swift#L12-L41) |
| `gta:places` | lugares achados | — | [`Story/Places.swift:79`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Story/Places.swift#L79) |
| `gta.oficios.r16.<id>` | etapas dos ofícios | 1024 bytes | [`Story/VillageTasks.swift:55`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Story/VillageTasks.swift#L55) |
| `gta.casa.i1.<id>` | dia (1 a 99.999), hora, azeite (0 a 1), se a história da casa foi contada | 1000 bytes | [`Home/HomeLife.swift:40`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Home/HomeLife.swift#L40) |
| `gta.village.r17.<id>` | bolsa, comércio, portas, lamparinas, trabalho em curso; lê `r16` uma vez se `r17` falta | 24.000 caracteres | [`Household.swift:93-94`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Household.swift#L93-L94) |
| `gta.workshop.r17.<id>` | peças das oficinas | 32.000 caracteres | [`Crafts/Handwork.swift:31`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Crafts/Handwork.swift#L31), [`Crafts/Workshop.swift:541`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Crafts/Workshop.swift#L541) |
| `gta.journey.r17.<id>` | rota de comércio entre cidades | 512 caracteres | [`Galilee/GalileeJourney.swift:169`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/GalileeJourney.swift#L169), [`:184`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/GalileeJourney.swift#L184) |
| `gta.visit.<extensão do mapa em número inteiro>.<id>` | lugar da visita ao mundo aberto, câmera, porto, marca do mapa | 2048 caracteres | [`Galilee/VisitCheckpoint.swift:52-54`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Galilee/VisitCheckpoint.swift#L52-L54) |

`gta:places` é a única chave sem o `id` do save: um jogo novo continua com os lugares achados.

Ajustes: `gta:ios:som`, `:camera`, `:tempo`, `:dia`, `:medidas`, `:qualidade` ([`App/GameModel.swift:163-184`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/App/GameModel.swift#L163-L184)).

### 10.6 Começar de novo

"Jogar de novo" a primeira passagem zera os feitos dela e guarda as vezes vividas; o save mantém o `id` ([`GameSimulation.swift:535-562`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/GameSimulation.swift#L535-L562), [`Save.swift:89-97`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Save.swift#L89-L97)). As outras missões, a casa e as ruas ficam. Um botão que apague o jogo inteiro: não encontrado.

---

## 11. O que já existe para o Unreal e o que falta

### 11.1 As tabelas

`tools/unreal/tabelas.mjs` lê os roteiros e escreve uma tabela JSON por assunto e um cabeçalho C++ com as estruturas das linhas:

`node tools/unreal/tabelas.mjs --saida PASTA [--ios PASTA] [--jogo PASTA] [--cabecalho ARQUIVO.h]`

`--ios` recebe a pasta `ios/` do ramo `claude/ios-nativo-swift-250a68`, onde ficam os roteiros. Em 28/12/2026, o gerador escreve 23 tabelas. As 14 abaixo são as que tocam esta parte; as outras nove (`DT_Obstaculos`, `DT_Copas`, `DT_Portas`, `DT_Objetos`, `DT_PecasSoltas`, `DT_Toldos`, `DT_Bancas`, `DT_Moradores`, `DT_Gestos`) pertencem a outras partes da planta.

| Tabela | Linha | Estrutura em `tools/unreal/Tabelas.h` |
|---|---|---|
| `DT_Missoes` | id da missão; `Ordem` é `float`, por causa do 7,5 de `mc-monte` | [`:10`](../../../tools/unreal/Tabelas.h#L10) |
| `DT_Lugares` | `missao__lugar` | [`:43`](../../../tools/unreal/Tabelas.h#L43) |
| `DT_Passos` | `missao__passo`; `Ordem` a partir de 0; 0 em `Raio`, `Segundos`, `Passo` e `Limite` quer dizer padrão | [`:56`](../../../tools/unreal/Tabelas.h#L56) |
| `DT_Falas` | `missao__passo__momento__de__n`; momento `abertura`, `falas`, `depois`, `opcao` ou `alvo` | [`:110`](../../../tools/unreal/Tabelas.h#L110) |
| `DT_Elenco` (marcas do quadro) | — | [`:136`](../../../tools/unreal/Tabelas.h#L136) |
| `DT_Opcoes`, `DT_Alvos`, `DT_Permanece` | — | [`:189`](../../../tools/unreal/Tabelas.h#L189), [`:204`](../../../tools/unreal/Tabelas.h#L204), [`:229`](../../../tools/unreal/Tabelas.h#L229) |
| `DT_Versiculos` | `Mark_1_21` | [`:256`](../../../tools/unreal/Tabelas.h#L256) |
| `DT_Abertura` | — | [`:271`](../../../tools/unreal/Tabelas.h#L271) |
| `DT_Pessoas`, `DT_Vilas`, `DT_Marcos`, `DT_Trilhas` | — | [`:284`](../../../tools/unreal/Tabelas.h#L284), [`:296`](../../../tools/unreal/Tabelas.h#L296), [`:309`](../../../tools/unreal/Tabelas.h#L309), [`:319`](../../../tools/unreal/Tabelas.h#L319) |

`tools/unreal/importar-tabelas.py` as leva para `/Game/GTA/Dados`. O próprio arquivo diz que **ainda não foi executado no editor**.

As tabelas já trazem os lugares convertidos para X, Y e Z em centímetros; Z vale 0 onde só o terreno sabe a altura, e `bTemAltura` diz qual é o caso. `Rumo` fica como no jogo: é o Yaw de uma malha com frente em −Y. `Raio` e `Passo` ficam em metros e metros por segundo.

### 11.2 O que as tabelas não cobrem

- a primeira passagem ([`src/data/mc-pescadores.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/src/data/mc-pescadores.json)), o ensino (`mc-ensino.json`), o Templo (`templo.json`) e a cronologia (`biblia-cronologica.json`);
- o código das 16 cenas: os 43 passos `cena` e as notas da [seção 6](#6-as-16-missões-em-dados-passo-a-passo);
- o save e os registros da [seção 10](#10-o-save-e-os-outros-registros);
- as regras: a ponte entre o Swift e o Unreal, `unreal/Ponte/Sources/GTABridge/Bridge.swift`, fica no projeto Unreal, ainda não publicado, e hoje só expõe `gta_ready()`. Nenhuma regra de missão passa pela ponte.

### 11.3 Dois caminhos para a máquina

**Sugestão A: as regras em Swift, pela ponte.** A biblioteca executa `GameSimulation` inteira e o Unreal só mostra. As 16 cenas vêm prontas. A ponte teria de expor, por quadro, a entrada do jogador, a posição de cada pessoa com postura e braços, os botões oferecidos, a fala, o painel, a câmera da cena e os eventos.

**Sugestão B: as regras em C++, com as tabelas.** Um subsistema do mundo faz o papel de `EpisodeDirector`; um objeto por missão faz o de `EpisodePlay`, com os três estados da [seção 4.2](#42-estados); uma classe por missão tem os ganchos da [seção 4.5](#45-os-ganchos-do-código-da-cena). As 16 cenas são reescritas a partir da [seção 6](#6-as-16-missões-em-dados-passo-a-passo).

A escolha não está no código. O que os dois caminhos têm em comum: a máquina nunca espera uma animação do Unreal para decidir que um passo acabou, salvo o toque de um gesto, e tudo o que a cena mostra sai do estado guardado.

### 11.4 Ordem de construção (sugestão)

1. Tabelas importadas; painel com objetivo, dica, distância e fala com as duas etiquetas.
2. A primeira passagem, de ponta a ponta: três passos, sem código de cena.
3. A máquina com os tipos `ir`, `escutar`, `levar`, `cuidar`, `levantar`, `gesto`, `acompanhar`, `conduzir`, `procurar`, `abrir`, `cada`, `escolher`, `esperar`.
4. `mc-sinagoga`: seis desses tipos (`ir`, `escutar`, `abrir`, `cuidar`, `levantar`, `conduzir`), um passo `cena` e três passos com acréscimos do código.
5. O registro das missões, com sair no meio e voltar.
6. A hora do dia presa pela missão; o que fica depois do fim.
7. `navegar` e as duas missões de barco; o Templo por último, como mapa à parte.

### 11.5 Provas de que está igual

- Com os mesmos roteiros e textos de `ios/Dados/missoes`, o Unreal aceita e recusa as mesmas missões que as regras da [seção 3.7](#37-o-que-torna-um-roteiro-inválido).
- Cada passo da [seção 6](#6-as-16-missões-em-dados-passo-a-passo) termina pelo mesmo motivo e com o mesmo número.
- Sair em qualquer passo e voltar põe as mesmas pessoas nos mesmos lugares.
- Uma missão começada às 16 h termina com a mesma luz, por mais que o jogador demore.
- Nenhuma fala aparece sem uma das duas etiquetas, e nenhum versículo difere do arquivo de textos.
- Nenhum passo move Jesus sem que o jogador peça.
- Sem a figura de uma pessoa, ela não aparece.

---

## 12. Lacunas e incertezas

**Pendente ou não provado**

- [`ios/README.md`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/README.md) diz que ninguém jogou as missões inteiras com o dedo num aparelho. As provas que ele cita são testes automáticos; esta leitura não executou nenhum.
- Os tempos exatos da rede de Simão e André (`Calling/CastNet.swift`) e a luz do Templo (`Temple/TempleLight.swift`) não foram lidos em detalhe para esta parte.
- Não há voz gravada, diário escrito pelo jogador nem modo de apagar o jogo inteiro.
- `mc-semeador` traz Marcos 4:11 e 4:12, `mc-manto` traz 5:26 e `mc-paes` traz 6:30 e 6:31 no arquivo de textos, e nada os diz.
- O texto de Marcos 1:22 está com duas palavras coladas ("temautoridade") em [`ios/Dados/missoes/textos/mc-sinagoga.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/Dados/missoes/textos/mc-sinagoga.json) e em [`src/data/mc-ensino.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/src/data/mc-ensino.json). O jogo mostra só o trecho até a primeira vírgula, por isso não aparece. Conferir na fonte antes de usar o versículo inteiro. João 2:17, em [`src/data/templo.json`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/src/data/templo.json), diz "me tem me devorado"; se é assim na fonte, não foi verificado.
- O campo `ref` das 16 missões usa hífen ("Marcos 1:21-28"), e os outros dados usam traço ("Marcos 1:16–20").

**Escolhas do jogo que o texto bíblico não diz**, e que as próprias páginas do fim ou os comentários do código declaram: a casa do paralítico; o posto e a casa de Levi; o ofício e a cidade do homem da mão ressequida; o monte dos doze; a praia e o campo do semeador; a praia de partida e o vento da travessia; a irmã e a túnica do homem dos sepulcros, e o lugar em Kursi; a direção do vento perto de Betsaida.

**Tensões com as regras.** [`ios/MISSOES.md:43`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/MISSOES.md#L43) proíbe efeito mágico, e o código mostra uma sombra no corpo de quem está atormentado: em `mc-sinagoga` ela some aos poucos; em `mc-sepulcros` ela sai em três fios que correm para o norte por 7 s ([`Episodes/AmongTheTombs.swift:287-308`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Episodes/AmongTheTombs.swift#L287-L308)). Se isso deve ir para o Unreal, a decisão é da direção do projeto.

Jesus muda de lugar em quatro casos. Dois acontecem quando o jogador pede: "Voltar a lugar seguro" e o começo de uma missão pela lista. Dois acontecem ao abrir um jogo salvo cujo lugar não serve mais: a visita ao mundo aberto recomeça na praça, com aviso ([`Game/Wayfaring.swift:228-235`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/Game/Wayfaring.swift#L228-L235)), e a primeira passagem recomeça no ponto `start`, sem aviso ([`GameSimulation.swift:354-361`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/GTACore/Sources/GTACore/GameSimulation.swift#L354-L361)). Se a regra "nenhum teleporte para resgatar o jogador" proíbe também isso, a decisão é da direção do projeto.
