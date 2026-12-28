# Diário de desenvolvimento — Grand Testament Adventure

Pedido de Alex: registrar cada melhoria para depois construir uma série de Reels.
Este diário guarda fatos verificáveis, decisões e limitações. Não é roteiro aprovado
nem autorização de publicação social. Código publicado e episódio de Reel publicado
são etapas diferentes.

## 13/11/2026 — R11, conferência RTX da branch Claude e primeiro rig de NPC

Alex aceitou a recomendação de validar a branch do Claude na RTX e depois
preparar o primeiro NPC finalizado. Registro de continuidade às 19:13 UTC;
este horário de registro não mede a duração trabalhada. Worktree isolada
`codex/claude-rtx-r11`, base Claude `7dc836b`; main observada `cdf7360`.
Coordenação na PR #1, comentário `6862475124`, preservando a branch do autor.

Build inicial do jogo/painel e 269 testes passaram. Cópia imutável de baseline:
`index-Bizgc6U3.js`, SHA-256
`751bc77a56e70acf9d354e742db111ea0643aa57fbefa85dc91bee3fb1d4aecd`.
NVIDIA observada: RTX5060Ti, driver616.92,16GB; Ollama sem modelo carregado.
Aplicativos do usuário permanecem abertos; viewport móvel no PC não é iPhone.
Bench original não carrega fauna nem mede custo CPU completo: essas limitações
serão registradas e complementadas por percurso jogável separado.

Frentes sem edição concorrente: QA/bench, pós-processamento/testes e autoria
isolada de um NPC. Hipótese do master: mistura de transparência, profundidade
e velocidade incompatíveis no TRAA; candidato delimitado SMAA espacial,
sem temporal/DLSS, mantendo efeitos desligados por padrão. O candidato só
será aceito após comparação visual e funcional, sem inferir êxito do build.
Também será conferido o descarte dos recursos de pós-processamento.

Simão é o primeiro candidato de malha existente para rig local. Nenhuma nova
geração/compra Tripo; autoria e fontes ficam fora do Git, preservadas. Processos
Blender pesados e geração local aguardam janela livre dos benchmarks. Rig,
animação e aprovação visual são etapas separadas; não colocar A-pose ou humano
geométrico no jogo. Os parágrafos anteriores registram o início; resultados abaixo.

### Resultado e tentativa rejeitada

A baseline revelou erro real WGSL no `fx=alto`: GTAO recebia profundidade MSAA.
O pré-passe opaco sem MSAA corrigiu o shader, mantendo MSAA4 na cor. O custo
extra foi medido; não comparar com a versão quebrada como se fosse ganho ou
perda do mesmo efeito. Off preservou a imagem da vila byte a byte.

As duas matrizes somaram 43.200 quadros medidos, em seis poses, dois viewports
e três presets por build. A tentativa de SMAA passou tecnicamente, mas tornou
visíveis pontos escuros na água e mais ruído no horizonte. Duas revisões
rejeitaram a troca; o código final conserva TRAA no Master. O teste curto com
AO indireta reduziu esse ruído, uma pista para investigação separada, não
aprovação geral. As versões, limites e evidências estão em
[QA-RTX-R11.md](QA-RTX-R11.md) e [GRAFICO-MASTER.md](GRAFICO-MASTER.md).

Build final do jogo/painel e 279 testes passaram. Fonte funcional `69d0840`,
bundle local `index-ClM63sgn.js`, SHA-256
`b996e4bfd93af8b6cd3b8fb3c7f6c85e8c76f4d0dfabf5a78fee4a50601b4b7a`.
O carimbo local inclui `+alterado` por documentos/métricas ainda em trabalho.
Smoke final: Alto em seis poses e dois viewports, 100 quadros por pose;
32 verificações jogáveis do Master, além de um smoke Master/AO indireta.
Zero erros capturados. Não equivale a teste em Safari físico; FPS perto de
100 no PC não prova capacidade de celular ou margem livre da GPU.

Código entregue na [PR #7](https://github.com/alexpiraginet-bot/-grand-testament-adventure/pull/7),
direcionada à branch Claude da PR #1. Não sobrescreve a branch do autor nem
afirma merge/deploy da produção. Efeitos continuam opcionais.

### Simão com rig local

A malha existente recebeu 22 joints deformantes e dois clipes próprios,
espera e caminhada. Foram conferidos skin/pesos, loop e contato dos pés no
GLB reimportado, materiais preservados por hash e 40,24 s de gravação no
Three/Chromium. Duas revisões de sequências consideraram o candidato apto
à integração controlada; rig e textura reais, sem humano geométrico.
Detalhes, hashes, vídeo e limitações em [NPC-SIMAO-R11.md](NPC-SIMAO-R11.md).
O jogo ainda não carrega esse ator: falta perfil móvel e validação no terreno,
colisão, seguidores e cinemática. Nenhum crédito Tripo novo foi consumido.

O agregado autorizado desta sessão foi publicado em `metrics/development`,
commit `7e29ff1292291ef1357039b6cb40e09a696ee42b`, às 19:35:24 UTC. Só metadados
da própria sessão; não são tokens observados dos agentes/Claude nem cobrança
de API. Não houve publicação social ou coleta de outras conversas.

## Linha do tempo comprovável

### 13/11/2026 — abertura e urgência Safari

Relato: iPhone 17 Pro Max/Safari encerrando repetidamente a página. Worktree
isolada `codex/ios-startup-r7`, base `016079d`, preservando R7 de seguidores/cais
e a PR paralela do Claude. Início da prioridade por volta de 13:00 UTC (estimado).
Arte HTML com cruz/progresso real, limites de textura antes do upload, fila móvel,
cancelamento de falhas e recuperação manual. Após visualizar, Alex mudou e
aprovou a identidade marfim/bordô/dourado em toda a interface fora do gameplay.
Build 109/109; sete cenários de carregamento Chrome e três tamanhos de painel
passaram. Medições e limites em [ABERTURA-SAFARI-R7.md](ABERTURA-SAFARI-R7.md).
Teste no iPhone real ainda depende do proprietário; imagens-conceito não são
captura de gameplay. Registros/tokens continuam pelo coletor da sessão autorizada,
sem inferir consumo das outras sessões. Publicação solicitada explicitamente.

As datas abaixo são as datas de autoria armazenadas no Git, com seu fuso original.
Não representam duração do trabalho, hora de cada captura nem comprovação nova de
um teste antigo. Handoffs históricos são relatos daquela entrega.

| Data Git | Entrega / commit | O que foi registrado | Evidência e limite |
|---|---|---|---|
| 2026-11-12 21:26:09Z | `1ad6154` — save em nuvem e exportação | Implementação de save/nuvem e contrato para outra engine | Histórico Git e `HANDOFF.md`; nuvem continuou desligada. Não é teste de DLSS. |
| 2026-11-12 21:36:21Z | `84443a7` — handoff da sessão de origem | Apelido e recuperação, continuidade do protótipo | `HANDOFF.md`; build/testes relatados pela sessão de origem, não repetidos aqui por este diário. |
| 2026-11-12 19:10:23−03:00 | `8bc56a0` — continuidade local | Preservação do projeto, pacote de malhas e licenças separadas | `HANDOFF-CODEX.md`, `ASSETS.md`; preparar arquivos não prova sessão Claude autenticada. |
| 2026-11-12 19:28:02−03:00 | `23870fb` — Construa conosco | Formulário de ideias/problemas e composição de issue GitHub | `docs/CONSTRUA-CONOSCO.md`, `shots/feedback/`; nenhum feedback fictício foi publicado. Jogador confirma no GitHub. |
| 2026-11-12 19:59:46−03:00 | `293fc84` — publicação inicial | Link público Vercel e conexão com o repositório correto | `docs/PUBLICACAO.md`, `shots/publicacao/`; cenário ainda usava formas simples. |
| 2026-11-12 20:09:01−03:00 | `917a69d` — evidência da publicação | Build/testes, acesso anônimo e limitações registrados | `docs/PUBLICACAO.md`; separar viewport móvel de telefone físico. |
| 2026-11-12 21:25:18−03:00 | `6e35ff1` — visual R1 | Herói Tripo com rig nativo, 13 malhas de cenário, vila e caminhos | `docs/TRIPO-RUNTIME-R1.md`; `shots/production-r1-{integration,world,episode}/`. 14 assets e três missões verificados naquela versão; NPCs provisórios. |
| 2026-11-12 21:41:08−03:00 | `424a096` — visual R2 | Céu fotográfico CC0, água rasa, reflexos e exposição | `docs/CAFARNAUM-CENARIO.md`; `shots/production-r2-integration/`, incluindo `PUBLICACAO-VERIFICADA.json`. 34 testes no build daquela revisão. |
| 2026-11-13 06:48:33−03:00 | `4d7cf86` — visual e jornada R3 | Rua menos regular, decoração orientada pela fachada, tecido/pregas dos NPCs e dicas contextuais de jornada | `shots/r3-final-*` e `shots/production-r3-integration/PUBLICACAO-VERIFICADA.json`; deploy público conferido READY. Sem NPCs Tripo rigados ou teste em telefone físico. |
| 2026-11-13 07:35:41−03:00 | `08785fe` — R4 publicada | Água, Colabore/Pix, prestação de contas e medição de esforço; fauna própria em preparação | 81 testes no build, QA público em WebGPU/WebGL2 e apoio nos dois viewports. Malhas Quaternius rejeitadas, sem fauna ativa entregue. |
| 2026-11-13 08:08:53−03:00 | `3d3f9c8` — R5 publicada | Metas revisáveis, candidatura voluntária e plano público | 92 testes e QA público de comunidade/apoio; rascunhos interceptados, sem candidatura ou pagamento enviados. |
| 2026-11-13 08:54:42−03:00 | `3ac7854` — R6 publicada | Entrada/Colabore cristalinos, mapa de visão geral e convite no rig real | 97 testes e seis suítes públicas; mapa sobre os mesmos 3.072 m. Desembarque posterior dos discípulos ainda pendente. |

Os instantes UTC das duas primeiras linhas antecedem a continuidade local
(18:26 e 18:36 em UTC−3). A diferença de fuso não deve virar uma falsa ordem na edição.

### Evidência local R3, antes da publicação

O relatório `shots/r3-final-build.log` registra **39 testes passando**. A integração
em `shots/r3-final-integration/report.json` registra 14 assets e zero erros de página;
amostra de FPS: desktop WebGPU 87,3–94,7, viewport móvel emulado 47,7–93,9 e WebGL2
89,8–95,5. Transferência de recursos nessa execução local: 17.887.926 bytes.
O cenário contém 158 casas, 20 pátios, 89 jarros, 69 toldos e oito segmentos de
caminho; são contagens do cenário artístico, não demografia histórica.
Esses dados não substituem a conferência pública posterior nem um telefone físico.

### Incremento Claude — HUD móvel (13/11/2026, sobre `4d7cf86`)

Autoria: sessão Claude Code na nuvem, branch `claude/quirky-hamilton-bt0y7w`, PR em rascunho.
Commit e deployment de produção: **pendentes** até revisão/merge; não presumir publicação.

- **Problema observado:** no celular o joystick só aparecia onde o dedo tocava e o botão de ação
  era um círculo com texto; `docs/ALTO-NIVEL.md` pedia joystick sempre visível e ícone de mão.
  Na paisagem 844×390, o botão de ação (posição anterior) cobria a linha "MARCOS 1:16-20" da placa.
- **Mudança:** joystick em repouso fixo no canto inferior esquerdo. Toque perto dele o conduz
  a partir do centro fixo; toque longe, ainda no lado esquerdo, traz a base para baixo do dedo
  durante o gesto e ela volta ao soltar. Raio do controle lido do layout. Botão com mão em SVG
  desenhado no código (sem emoji, `aria-hidden`), nome acessível = verbo da ação ("Chamar").
  Na paisagem, joystick e botão descem às bordas; em telas deitadas de até 340 px de altura
  o joystick fica com 96 px e a linha de referência da placa é omitida (a referência segue na legenda).
- **Arquivos:** `src/joystick.ts` (novo), `src/input.ts`, `src/hud.ts`, `src/hud.css`, `index.html`,
  `test/joystick.test.ts` (novo), `tools/check_touch.mjs` (novo), README e este diário.
- **Fontes/licenças:** nenhuma fonte externa nova; o desenho da mão é código deste repositório (MIT).
- **Evidência:** build completo com assets verificados por SHA-256 e 41/41 testes. `tools/check_touch.mjs`
  em 390×844, 844×390 (toque) e 1280×800, todos sobre `4d7cf86`: controle fixo e recentrado andam, soltar para o herói,
  `AnimationMixer` real com `walk` ≥ 0,9 de peso e ossos mudando, toque real no botão da mão
  dispara a fala, sem sobreposição com missão, radar, links e legenda, zero erros de página/HTTP.
  Varredura de layout de 320×568 a 932×430 em retrato e paisagem. Capturas e relatório em
  `shots/touch-r1/` (fora do Git).
- **Limites:** Chromium sem GPU (WebGL2 por software, cerca de 0,5–1 fps); FPS dessa máquina
  não representa jogo nem telefone. Viewport emulado não é celular físico. Em 568×320 o botão
  encosta (0 px) na última linha da placa do radar, sem cobri-la.
- **Possível Reel:** antes/depois do HUD de celular. Ainda sem gravação de vídeo nem aprovação.

### Sessão Claude na nuvem de 13/11/2026 — todas as mudanças e o consumo

Branch `claude/quirky-hamilton-bt0y7w`, PR em rascunho
[#1](https://github.com/alexpiraginet-bot/-grand-testament-adventure/pull/1), base `4d7cf86`.
Nada desta sessão está em produção até a PR ser revisada e integrada.

**Mudanças, na ordem dos commits:**

| Commit | O que mudou | Evidência | Limite |
|---|---|---|---|
| `a21d215` | Joystick sempre visível no celular (`src/joystick.ts`), botão de ação com mão em SVG provisório, paisagem sem cobrir a placa do radar, `tools/check_touch.mjs` | 41/41 testes no build com assets; `check_touch` em 390×844, 844×390 e 1280×800 sobre `4d7cf86`; varredura de layout 320×568 a 932×430 | viewport emulado; ícone provisório |
| `feb946b` | Diário do HUD, README, tabela de referência; pedido de arte do ícone ao Codex/Higgsfield em `ASSETS.md` | — | — |
| `4a61f47` | Mesma cena medida (`src/bench.ts`, `?bench`, `tools/bench.mjs`) e pós-processamento sob medição (`src/postfx.ts`, `?fx=alto/master`, desligado por padrão); `docs/GRAFICO-MASTER.md` | 44/44 testes; bench roda as variantes e grava imagens | sem GPU aqui: nenhum FPS vale para o jogo |
| `87ef481` | Registro da repetição 1280×800 no diário | relatório `shots/touch-r1/report.json` (local) | — |
| `dab8a9f` | Correção: o GTAO precisa de um amostrador de normal; nomes `packNormalToRGB`/`unpackRGBToNormal` da r186 | antes: `fx=alto` com 2 erros de console (`normalNode.sample is not a function`); depois: `alto` e `master` percorrem a rota com 0 erros | a oclusão não funcionava no primeiro commit |
| `d0eeb85` | Plano cinematográfico nas falas (`src/cinematic.ts`): dois planos escolhidos ao começar a fala, faixas de cinema, HUD recolhido, sai ao andar, respeita movimento reduzido | 48/48 testes (4 novos); conferência de navegador registrada na PR | conferido só em viewport emulado |
| `fbaeb0b` | Barra de qualidade AAA de mundo aberto, pilar por pilar, sem copiar nada da Rockstar (título retitulado depois, ver `docs/PLANO-AAA.md`) | — | plano, não entrega |
| `2a8a8e1` | Conferências determinísticas em renderizador lento: captura atômica do plano, `__gta.freeze()` (só `?debug`, segura o relógio da história), gesto reto no joystick, bench espera 24 quadros por foto | 48/48 testes; repetição da conferência registrada na PR | ver "Tentativas" abaixo |
| (este registro) | `tools/session_usage.py`: soma do consumo de tokens pelo transcrito e valor equivalente em preço de API | executado nesta sessão | ver nota de valor |
| `906ff83` | Correção do diagnóstico do `fx=master`: o TRAA derruba a água transparente na maioria dos quadros; `master` bloqueado | curva de cor quadro a quadro; duas hipóteses refutadas e uma isolada (ver "Tentativas") | causa exata em aberto |
| `072ca70` | A mira do plano cinematográfico acompanha o grupo enquanto os chamados andam até Jesus; `framed` exige os três no quadro; caminhadas do teste partem do corredor da missão | `check_touch` verde em 390×844, 844×390 e 1280×800: plano entra, 3/3 no quadro, sai ao andar (PC), 0 erros, 17.897.302 bytes servidos localmente | viewport emulado; NPCs ainda são formas provisórias |
| `bbefb20` | Registro da conferência verde do plano cinematográfico | ver linha acima | — |
| `2e3211c` | Plano AAA verificado (R4–R17, `docs/PLANO-AAA.md`) e correções de registros apontadas por ele | revisão adversarial do plano | plano, não entrega |
| `7cecdfc` | Build carimbado com o commit (`src/build-info.ts`, créditos) e `tools/bench.mjs` com máquina, teto de quadros, cache quente e rede (`BENCH_NET=4g`) | relatório de `2e3211c` (árvore alterada): 2ª visita com cache quente 11.931 bytes contra 17.901.187 na 1ª | perfil de rede é deste repositório, não medição de operadora |
| `68c4939` | `tools/compare_bench.mjs`: compara dois relatórios plano a plano e recusa máquina, tela ou commit diferentes | testes de carimbo estrito | — |
| `09963bd` | Testes-guarda: orçamento das malhas, rig provisório fora do herói, nenhum binário rastreado | 83/83 testes em `b471dfb` | — |
| `40b9f83` | Diário de sessão local (`src/session-log.ts`): recargas, quedas, erros, só nesta aba | testes com valores literais | base do teste de 10 min no celular, ainda não feito |
| `e703d01` | Tempo de GPU/CPU por quadro e estimativa de memória de textura no bench | relatório: GPU "n/d" com motivo (SwiftShader sem `EXT_disjoint_timer_query_webgl2`), CPU p95 0,8 ms, textura 1.204 MB pelo renderer contra 1.010,8 MB estimados (49 RGBA8) | software; nenhum tempo vale para o jogo |
| `af77202` | Correções das revisões adversariais das peças do R4 | revisão + testes | — |
| `b471dfb` `5bca3b3` `cd06f51` | Diário de sessão, tempos e memória ligados ao jogo; etapas da prova de sessão registradas; resumo do bench corrigido | 83/83 testes | — |
| `a47dbb5` | Prova do diário de sessão no navegador terminada | `{"ok":true,"loads":3,"uncleanEnds":1}`: recarga limpa não acusa nada; queda do renderizador (CDP `Page.crash`) é achada na recarga | Chromium emulado, não celular |
| `02781cd` | Variantes de visual sob medição (`src/look.ts`): `?tm=`, `?exp=`, `?atmo=1`, `?shadow=csm` | 88/88 testes; imagens A/B na base antiga (ver abaixo) | desligadas por padrão |
| `08d51c1` | `?ao=indireta`: GTAO só na luz ambiente/indireta (pré-passe de profundidade/normal, `builtinAOContext` da r186) | 89/89 testes | custa um segundo passe de geometria |
| `c1cb55a` `8b9f00d` | `?cam=mola` (`src/camera.ts`) e `tools/check_camera.mjs` | 95/95 testes | — |
| `af033e9` | Merge da `main` (`c664f9f`, inicialização segura no iOS e R4–R6 do Codex) | 165/165 testes, `tsc` limpo, build com assets; prévia Vercel pronta | ver "Integração com a main" |
| `fd65c11` | Mapa/Colabore/Créditos clicáveis durante a fala; arrastar o olhar sai do plano cinematográfico | achado pelo `check_hero_gesture` do Codex no build integrado | — |
| `9c05537` | Correções da revisão adversarial (10 achados confirmados, ver abaixo) | 167/167 testes; simulação do `CSMShadowNode` real | — |
| `cecfa1e` | Atividade estimada no `tools/session_usage.py`; resultados das variantes no roteiro gráfico | conferência da união de intervalos | — |
| `b7f62b8` | A barra de links elevada deixa o toque passar para a mão e o joystick; painéis voltam depois das faixas de cinema | achado pelo `check_touch` deitado (844×390) no build integrado | reconferência no navegador em andamento |
| `caf7244` | Merge da `main` (`ea39f63`, fauna própria R8 e áudio de natureza do Codex) | testes e build com assets; suítes de carga, toque e fauna rodadas no build integrado (ver "Fim da tarde") | fauna opcional expira aos 30 s reais no renderizador por software daqui |
| `14ce1b1` `6b339be` `740c25a` `1e4779b` `d0c055d` `cf7c4a7` `8b8af85` | Mundo aberto depois do episódio: "Continuar explorando", volta a Cafarnaum com a oração literal de Marcos 1:21 ("Eles entraram em Cafarnaum"), cinco lugares para encontrar (posições dos dados do mundo), aviso a 40 m do limite da região, "Explorar a região" no cartão inicial, radar aponta o lugar mais próximo por encontrar | testes de `freeroam.ts` e `places.ts`; `tools/check_roam.mjs` | conferência de navegador final na árvore conciliada com a R9 |
| `0f5e9fe` | Medidas das variantes de visual na base integrada, em `docs/GRAFICO-MASTER.md` | `shots/merge-r3/bench-*` (local) | sem GPU: imagens e draw calls, nenhum FPS |
| `b0dd3d3` `fe8d67b` `c39170f` `a66b232` | Bíblia do jogo (ideia de Alex): leitura em ordem do Bíblia Conectada (10 momentos, 26 versículos literais da BLIVRE, SHA-256 da fonte conferido), a passagem jogada no seu lugar da ordem, e a linha da missão selada até a leitura. A Bíblia orienta, não tranca o mundo (confirmado por Alex) | `test/bible.test.ts`; `tools/build_bible.py --check`; `tools/check_bible.mjs` passou em 390×844 e 1280×800 sobre `a66b232` (17:54 UTC) | viewport emulado, renderizador por software; repetição na árvore conciliada com a R9 em andamento |
| `30e8820` | Painel de devs (`painel.html`, link no rodapé do Colabore): commits por autoria, coautoria e conta, por dia, PRs, issues e contas de fora, lidos da API pública do GitHub; acessos declarados como não medidos | 6 testes sobre respostas gravadas deste repositório; `tools/check_painel.mjs` em 1280×800 e 390×844, recusa do GitHub e nova tentativa | sem fonte de medição de acessos: decisão de Alex |
| `6878694` | Merge da R9 do Codex (`4438ba7`, PR #5): sem NPCs provisórios. O plano cinematográfico passa a enquadrar o herói e o lugar do encontro; ninguém é desenhado na volta à vila; o aviso de cena em desenvolvimento aparece também no epílogo | 252/252 testes, `tsc` limpo, build | conferência de navegador em andamento neste registro |

Fora do Git: ambiente de nuvem pessoal "Grand Testament + Bíblia Conectada" criado com aprovação do Alex,
liberando só `grand-testament-assets.vercel.app` e `grand-testament-adventure-lexprojects.vercel.app`.
A PR #1 foi aberta como rascunho. Nenhuma issue, cobrança, migração de banco ou deploy de produção foi feito.

**Tentativas que falharam, com causa raiz (material honesto para os Reels):**

1. `fx=alto` e `fx=master` no primeiro commit (`4a61f47`) davam 2 erros de console e rodavam **sem oclusão**: o GTAO
   amostra a normal com `.sample(uv)` e recebeu um valor já desempacotado. Corrigido em `dab8a9f`.
2. A conferência do plano cinematográfico falhou três vezes. Hipóteses testadas uma de cada vez: obstáculos sem
   altura (falsa: todos têm `top`), qualidade alta (falsa: o plano entra também), corrida no teste (verdadeira: o
   estado era lido numa segunda chamada, depois de a fala de ~7 quadros acabar). Corrigido em `2a8a8e1`.
3. Uma repetição falhou antes, na caminhada: o herói parou num jarro da viela porque o gesto empurrava levemente para
   a direita. Colisão parar a animação é o jogo funcionando; o teste passou a empurrar reto.
4. As fotos do bench em `fx=master` saíram sem a água do raso. **Primeiro diagnóstico (errado, registrado no commit
   `2a8a8e1`):** histórico do TRAA atravessando o corte de câmera. A curva de cor quadro a quadro (água G>R, chão R>G)
   desmentiu: a água fica ausente na maioria dos quadros e aparece em quadros isolados, mesmo 24 quadros depois.
   Testado e refutado: reiniciar o histórico do TRAA no corte (`setSize`, duas variações) e entregar cor com alfa 1.
   Isolado: sem TRAA (com velocidade no MRT e sem MSAA) a água aparece. **Bloqueio aberto:** o `master` (TRAA) não
   desenha direito superfícies transparentes como a água; `fx=master` não deve virar padrão até resolver.

**Bench neste contêiner (sem GPU, Chromium com WebGL 2 por software, 640×400, `tools/bench.mjs` às 10:26 UTC):**
draw calls por plano (vila, viela, margem, pescadores, barco, panorama) — `fx=off` 174/78/174/203/123/41,
`fx=alto` 187/91/187/216/136/54, `fx=master` 189/93/189/218/138/56; memória de textura informada pelo renderer
1.206 / 1.210 / 1.218 MB; zero erros. Tempos de quadro dessa execução não valem para o jogo (software, ~0,5 fps).

**Consumo de tokens desta sessão (retrato no momento deste registro, 8 arquivos; respostas de 2026-11-13T09:39:24.792Z a 2026-11-13T11:02:47.196Z):**

| grupo | modelo | velocidade | respostas | input | output | cache_read | cache_write_5m | cache_write_1h | cache_write_sem_ttl | usd_equivalente_api |
|---|---|---|---|---|---|---|---|---|---|---|
| principal | claude-opus-5-5 | standard | 197 | 413 | 214.524 | 74.495.859 | 0 | 560.883 | 0 | 23.68 |
| workflow | claude-opus-5-5 | standard | 294 | 588 | 313.323 | 56.838.981 | 1.393.382 | 0 | 0 | 24.60 |

Total equivalente em preço de API: US$ 48.28. O valor é **equivalente em preço de lista da API** (claude-opus-5-5: entrada US$ 4,00, saída US$ 20,00,
leitura de cache US$ 0,20 por milhão; escrita de cache 1,25× a entrada com TTL de 5 min e 2× com TTL de 1 h), não
fatura: a sessão roda no plano da conta claude.ai, cobrado pelo plano. Conversão para reais não feita (precisa de
uma cotação com fonte). Reproduzir: `python3 -I tools/session_usage.py <pasta-do-transcrito-da-sessão>`.
O workflow do plano de qualidade AAA ainda estava rodando neste retrato; o total final entra no fechamento da sessão.

#### Tarde de 13/11 — variantes de visual, integração com a `main` e revisão

Alex escolheu seguir **só no navegador** (resposta "A"), buscando o melhor visual web; a versão nativa saiu do plano.

**Imagens A/B na base antiga (`02781cd`, software, 1280×800, mesmos seis planos):** `?atmo=1` muda em média
0,16–0,54 (de 255) nos planos próximos e 4,27 no panorama: com os valores escolhidos a névoa quase não aparece.
`?tm=agx` muda 11,9–17,3, mas deixa a imagem lavada e com menos contraste na exposição 1,08: pior, não promover.
Nenhuma das duas acrescenta draw call (máximo de 203 por plano nas três variantes). As cascatas e a combinação não
chegaram a sair nessa base (rodada interrompida para medir sobre a base integrada).

**Integração com a `main`:** a `main` recebeu o hotfix de inicialização do iOS (`c664f9f`) com 73 arquivos novos ou
alterados desde a base desta PR. O merge (`af033e9`) manteve o fluxo do Codex inteiro: carga com prazo, primeiro
quadro antes do cartão, perda de dispositivo/contexto como erro final com "Tentar novamente", sem recarga automática.
O diário de sessão deixou de recarregar com `?gl=1` e só anota a perda. A PR ficou sem conflito (`mergeable_state:
clean`). Esta PR acrescenta 16,16 kB gzip ao JS da `main` (341,47 kB em `9c05537` contra 325,31 kB em `c664f9f`,
builds feitos aqui com `vite build`).

**Revisão adversarial (4 lentes, 8 agentes; cada achado confirmado por um segundo agente):** a primeira tentativa não
rodou (limite de uso da conta atingido; resultado vazio não foi tratado como "nada encontrado"). Na segunda:
1. `?shadow=csm` quase sem sombra além de ~24 m: cada cascata herdava a câmera de sombra da caixa (`far` 220) e o
   `CSMShadowNode` a põe 200 m na direção do sol. Simulação com o nó real da r186, fração do chão visível fora da
   profundidade da cascata: antes 1–65% / 92–100% / 100%; depois de `9c05537`, 0% nas três, em seis ângulos.
2. **O `?bench` parou de funcionar depois do merge**: a `main` segura o quadro enquanto a fase é `intro`; o bench agora
   é exceção.
3. O diário anotaria perda de dispositivo falsa quando a `main` descarta o renderizador depois de uma falha.
4. Mola da câmera não era exata com o herói andando (atraso caía ~v·dt/2 em fps baixo); agora o passo trata o alvo
   como movendo em linha reta no quadro e o atraso é 2v/ω em qualquer fps (testado de 1/144 a 0,25 s).
5. Cascatas não acompanhavam o redimensionamento; 3× a memória de sombra no celular e em `q=low`; `?tm=off` gravava
   uma exposição que o three ignora; o pipeline do `?fx` não compilava antes do cartão; README falava em recarga.

**Tentativas que falharam nesta tarde (causa raiz):**
1. A prova do diário de sessão travou duas vezes: primeiro competindo com o bench pela CPU; depois esperando a
   resposta de `Page.crash`, que nunca chega (o renderizador morre antes). Esperar o evento `crash` e recarregar pelo
   CDP resolveu (`a47dbb5`); o Playwright recusa recarregar uma página que caiu.
2. Duas asserções de teste minhas estavam erradas, não o código: tolerância de continuidade apertada demais
   (`look.test.ts`) e uma conta da união de intervalos (`session_usage.py`). Corrigidas com a conta explícita.
3. O modo cinema escondia Mapa/Colabore/Créditos durante a fala (achado pelo teste do Codex); a correção elevou a
   barra e ela passou a cobrir a mão e o joystick deitado (achado pelo meu `check_touch`); corrigido em `b7f62b8`.
4. Ao reiniciar a conferência apaguei a pasta local `shots/merge-r1` (provas de `af033e9`: 7/7 no `check_loading`,
   falha do `check_hero_gesture`). Ficaram no registro da sessão; a rodada sobre `9c05537` substitui essas provas.

**Conferência de navegador do build integrado (`9c05537`, Chromium com WebGL2 por software, sequencial):**
`check_loading` 7/7 casos (lento PC/celular, falha e nova tentativa, modo seguro, perda de contexto na carga e com o
jogo pronto, sem recarga automática). `check_touch` 390×844 passou; 844×390 falhou pelo toque coberto (corrigido em
`b7f62b8`, reconferência em andamento). `check_hero_gesture` passa pela pausa do Colabore e os três ângulos agora
diferem, mas esgota os 15 s reais que o script dá para a missão avançar a ~1 fps; um controle com a `main` pura no
mesmo ambiente está na fila para separar ambiente de regressão. Demais suítes: em andamento.

#### Fim da tarde de 13/11 — fauna integrada, mundo aberto, Bíblia, painel e R9

**Pedidos de Alex nesta parte:** retomar código, mundo aberto e história deixando tudo commitado e publicado; uma
**Bíblia cronológica dentro do jogo** (a do Bíblia Conectada), que o jogador abre para saber o próximo passo, em vez
de só seguir um marcador; confirmação de que **a Bíblia não tranca o mundo**; uma **tela de analytics para devs**
(acessos e quem/quantos contribuíram). Pelo Codex, a pedido de Alex: R9 sem bonecos de esfera/cilindro, prioridade a
um trecho vila–praia bem acabado, e casas/solo como próxima frente desta sessão, em branch isolada.

**Fila de navegador sobre `9c05537` (`shots/merge-r3`, local; Chromium com WebGL2 por software, um teste por vez):**
passaram `check_loading`, `check_camera`, `check_session`, `check_world` e os dois benches. Falharam
`check_hero_gesture` (15 s reais para a missão avançar), `check_worldmap` (clique esgota 30 s em 1280×800; 390 e 320
passam), `check_premium` ("touch target"), `check_support`, `check_collaboration` e `check_feedback` (clique esgota
30 s), `check_tripo` (andar mais de 1 m em 2 s) e `shots`. **Controles com a `main` pura no mesmo ambiente:**
`check_hero_gesture` e `check_worldmap` falham do mesmo jeito sem nada desta PR, logo são limite do ambiente
(~0,3 fps em 1280×800, ~0,6 fps em 390×844), não regressão. Os controles das outras suítes ficaram na fila e **ainda
não rodaram**: essas falhas seguem sem classificação.
`check_camera`: maior salto da câmera 0,488 m (fixa) contra 0,506 m (`?cam=mola`), 0 quadros dentro de casas nas duas;
o benefício da mola não apareceu no navegador. Medidas das variantes na base integrada: `docs/GRAFICO-MASTER.md`.

**Fila sobre `caf7244` (com a fauna R8):** `check_fauna_scene` celular passou (22 verificações). Falharam
`check_loading` (casos `slow-desktop` e `fail-retry`), `check_touch`, fauna desktop, 404 parcial e áudio. Causa
observada nos registros: a fauna opcional tem prazo de 30 s **reais** por arquivo e, a ~0,3 fps, expira; o cancelamento
deixa erros `THREE.GLTFLoader: Couldn't load texture blob:` no console, que as suítes contam como erro. O
`check_touch` passou a separar esses erros somente quando o aviso de expiração da fauna está presente. O controle
dessas suítes na `main` pura (`ea39f63`) está na fila; até ele rodar, a causa é observação, não prova.

**Mundo aberto, Bíblia e painel:** ver a tabela de commits. Decisões tomadas por mim com a delegação de Alex
("o resto, decida pelo melhor para a evolução"), registradas em `docs/NARRATIVA.md`: o epílogo mostra só a primeira
oração de Marcos 1:21 e a Bíblia mostra o versículo inteiro; o mapa do Codex ainda lista as missões (alinhar com ele);
a leitura não é guardada entre visitas. O painel é construído por um `vite.painel.config.ts` próprio: como segunda
página do mesmo build ele tirava o CSS do tema e o auxiliar de pré-carga do Vite para arquivos à parte, ou seja, dois
pedidos a mais na abertura do jogo; separado, o CSS do jogo sai com o mesmo nome e hash (`index-CoqAIWud.css`).
**Acessos não são medidos hoje:** a API da Vercel responde "Web Analytics not found" para o projeto do jogo
(consulta de leitura em 13/11, 17:57 UTC) e o jogo não tem contador. O painel declara isso a partir de um registro no
repositório (`ACCESS` em `src/project-stats.ts`, com a data da conferência), e um teste impede que alguma página
carregue um contador enquanto o registro disser que não há fonte. Nenhum número de acesso foi inventado; a fonte de
medição depende de Alex.

**Contagem de visitas (pedido de Alex às ~18:07 UTC: `npm i @vercel/analytics`):** a produção passou a responder
200 em `/_vercel/insights/script.js` (antes 404), sinal de que o Web Analytics foi ligado no projeto. Instalado
`@vercel/analytics` 2.0.1 (MIT, sem dependências obrigatórias; versão exata no `package.json`, como as demais).
`src/analytics.ts` chama o `inject()` do pacote **só no build que a Vercel faz para produção** e corta do endereço
tudo depois de `?` ou `#` antes do envio. Medido: +2.435 bytes no JS do jogo (+1,09 kB gzip pelo relatório do Vite).
`tools/check_analytics.mjs`, com uma cópia do script servido em produção (SHA-256 `050e35bf7e6e9659…`, 4.522 bytes)
e os pedidos respondidos localmente: build local não pede nada; build de produção carrega o script e envia **uma**
visita com `{"o": endereço sem parâmetros, "sv", "sdkn", "sdkv", "r": ""}`; nenhum cookie, nada no armazenamento;
navegador automatizado carrega o script e **não** envia visita (os testes e agentes não inflam a contagem). Os
créditos do jogo ganharam a seção "Visitas" dizendo isso. O painel de devs não é contado. A API de consulta ainda
responde "Web Analytics not found": só haverá número depois que esta versão estiver em produção e receber visitas.
`npm` avisou de 4 vulnerabilidades moderadas no conjunto de dependências; não foram investigadas nem alteradas aqui.

**Conciliação com a R9 (`6878694`):** os trechos da R9 em `main.ts`, `hud.ts` e `journey.ts` ficaram como o Codex
escreveu (herói sem substituto, nenhum ator/colisor/seguidor de radar para participantes, aviso de cena em
desenvolvimento). Dois conflitos em `main.ts` (a chamada do HUD da jornada/Bíblia e os ganchos de depuração). O que
dependia dos atores retirados foi adaptado: plano cinematográfico, volta à vila, `check_roam`, `shots` e a guarda do
rig (o herói chega ao `animated-actor.ts` por `character-quality.ts`). O JS do jogo caiu de 1.236,36 kB para
1.229,10 kB (362,29 → 359,68 kB gzip) com a saída de `people.ts` do grafo. A fila do navegador foi trocada para essa
árvore quando o `check_bible` de `a66b232` terminou (passou nos dois tamanhos de tela); as demais conferências de
`a66b232` não rodaram e são substituídas pelas da árvore conciliada.

**Tentativas que falharam nesta parte (causa raiz):**
1. Literal de teste errado: 421,4 m no `places.test.ts`; a conta à mão dá 421,03 m. Corrigido o teste, não o código.
2. As marcas do contador não eram desenhadas ao entrar por "Explorar a região" (o contador só era montado por uma
   missão); `drawCounter` passou a ser comum (`cf7c4a7`).
3. `build_bible.py`: linhas do `SHA256SUMS` com espaços quebravam a leitura; e a primeira versão retirava colchetes do
   texto. Passou a usar o texto da BLIVRE como está, que é como o site do Bíblia Conectada o mostra.
4. O script que ligava a Bíblia ao `main.ts` abortou numa âncora duplicada, sem escrever nada; refeito com âncora
   única e conferido por `git diff --stat`.
5. O painel como segunda página do build mudou o bundle do jogo (ver acima); refeito com configuração própria.
6. A guarda do rig falhou depois do merge da R9 por conferir um import que mudou de arquivo; a conferência agora
   segue o caminho novo e continua exigindo o `animated-actor.ts`.
7. `check_roam` falhou na árvore conciliada em 23 s ("the found place is announced"): o aviso de lugar encontrado dura
   6 s reais e o teste o lia em quatro idas ao navegador, com a máquina ocupada por um `npm`/`tsc` meu ao mesmo tempo.
   A leitura passou a ser uma só, no mesmo instante em que o lugar é encontrado; repetição na fila.
8. A primeira asserção do `check_analytics` esperava a visita sem o campo do site de origem; o script da Vercel envia
   `"r": ""` quando a página é aberta direto. Corrigida a expectativa, não o código.

**Consumo real da sessão até 13/11/2026 17:53:25 UTC** (`python3 -I tools/session_usage.py <pasta do transcrito>`;
38 arquivos; respostas desde 09:39:24 UTC). Substitui o retrato anterior, que era parcial:

| grupo | modelo | respostas | input | output | cache_read | cache_write_5m | cache_write_1h | usd_equivalente_api |
|---|---|---|---|---|---|---|---|---|
| principal | claude-fable-5-2 | 174 | 362 | 274.636 | 102.955.312 | 0 | 1.139.040 | 49.80 |
| principal | claude-opus-5-5 | 635 | 1.417 | 529.421 | 306.777.585 | 0 | 1.362.632 | 82.85 |
| workflow | claude-opus-5-5 | 1.109 | 2.228 | 1.509.632 | 197.189.024 | 6.829.664 | 0 | 103.79 |

Total equivalente em preço de lista da API: **US$ 236,44**. Atividade estimada: **6,77 h** (intervalos entre respostas
até 5 min, sem sobreposição; estimativa, não ponto batido). Não é fatura: a sessão roda no plano da conta claude.ai.
O modelo da sessão foi trocado por Alex durante a tarde; a linha `claude-fable-5-2` usa o preço de lista da referência
da API que acompanha o Claude Code (US$ 8 entrada, US$ 40 saída, US$ 0,20 leitura de cache por milhão), acrescentado
ao script neste commit. Cinco respostas sintéticas (sem tokens) ficam fora da tabela. Conversão para reais não feita.

#### Noite de 13/11 — R10, visitas, conferências da árvore final, interrupção e retomada

**Conciliação com a R10 (`b1959be`, 18:25 UTC):** a `main` recebeu casas e solo do Codex (`cdf7360`). Um conflito, a
linha de import do `main.ts` (a R10 deixou de importar `settlementLayout` ali; este branch tinha acrescentado o import
do contador ao lado). A integração da R10 ficou como escrita. 269/269 testes, `tsc` limpo.

**Frente de casas descartada, nunca enviada:** antes de saber que o Codex tinha assumido casas e solo, escrevi
`house-fit.ts` (casa em proporção própria dentro do lote: de até 2,148× entre eixos para no máximo 1,12×, os três
modelos em uso, 89/43/26, corredor da missão refeito nos testes; 263/263). Ficou só numa árvore local e não entra em
lugar nenhum: a R10 cobre proporção e bases. Custo real de duplicar trabalho por falta de aviso a tempo.

**Conferências de navegador, na ordem (Chromium com WebGL 2 por software, uma por vez):**

| Árvore | Passou | Falhou / não rodou |
|---|---|---|
| `6878694` (conciliada com a R9) | `check_bible` (390×844 e 1280×800), `check_touch` (três tamanhos; plano cinematográfico entra sem NPCs, 3/3 no quadro), `check_npc_visual` celular (22 verificações) e herói 404 | `check_roam` falhou (ver 1 abaixo); `check_npc_visual` desktop, `check_loading` e `check_painel` não rodaram: a fila foi trocada quando a `main` mudou |
| `b1959be` (com a R10) | `check_bible`, `check_touch`, `check_npc_visual` celular; `check_analytics` nos dois builds | `check_roam` falhou (ver 2); `check_loading` começou às 18:54:48 UTC e foi cortado pela interrupção da sessão |
| `aa2340f` (a `main` publicada, `9dcd6cc`, mais o ajuste do teste) | `check_painel`, `check_analytics`, `check_bible`, `check_touch`; `check_loading` 6 de 7 casos | `check_roam`: celular completo, PC falhou (ver 3); `check_loading` caso `slow-desktop` (erros `Couldn't load texture blob:` da fauna opcional cancelada aos 30 s reais, a mesma assinatura de `caf7244`: limite deste renderizador, não mudança desta sessão) |

O que as falhas do `check_roam` eram, uma a uma:
1. O teste lia o aviso de lugar encontrado em quatro idas ao navegador; com a máquina ocupada por comandos meus, levou
   mais que os 6 s do aviso. Leitura passou a ser única (`9cc3444`).
2. O teste lia a etiqueta "Narrativa do jogo" da volta à vila depois de abrir e fechar a Bíblia; a narrativa dura 7 s de
   jogo e a orientação já estava no lugar. O estado de abertura do epílogo passou a ser lido de uma vez, incluindo o
   aviso "Cena em desenvolvimento" (`7dc836b`).
3. **Defeito do jogo, não só do teste:** em 1280×800 o aviso do primeiro lugar nunca chegou a ser desenhado. Ele era
   regido pelo relógio duas vezes: um temporizador de 6 s que o escondia e uma animação CSS de 6 s que o apagava. O
   primeiro lugar é encontrado no primeiro quadro depois de Começar, justamente quando um quadro pode demorar mais que
   isso. A correção saiu em dois passos, e o primeiro estava incompleto:
   - `e70e1ba` trocou só o temporizador por tempo de jogo. O `check_roam` **passou** nos dois tamanhos de tela e eu
     registrei a correção como feita; ao olhar as capturas do próprio teste, o aviso não estava em nenhuma. Teste
     verde, imagem reprovada: a animação CSS continuava no relógio.
   - `3c16be2` passou a opacidade para o tempo de jogo também (`placeNoticeOpacity` em `places.ts`: entra em 0,3 s, sai
     em 0,7 s, sem transição para quem pede menos movimento; testado com valores feitos à mão).
   O teste também precisou de três acertos até provar o que diz: tirar a captura numa carga com o relógio normal do
   jogo (0,05 s por quadro; no relógio acelerado do teste os 6 s do aviso acabam em doze quadros, antes de a captura
   sair) (`6d982d8`); e trocar um critério inválido, "o que está no centro do aviso", que sempre devolvia o cenário
   porque o HUD não recebe cliques por desenho, por visibilidade de toda a cadeia de elementos (`2a19a0f`).
   Também atualizei o teste para a R12: Simão é o único que pode aparecer seguindo, e só quando o ator dele carregou
   (`aa2340f`).

**Interrupção:** por volta de 18:55 UTC a sessão parou pelo limite de uso da conta e voltou às 21:43 UTC; os processos
em segundo plano (fila de conferências, servidores de prévia) se perderam. Nada do que estava enviado se perdeu.

**O que aconteceu nesse intervalo, conferido no Git ao voltar (não é trabalho desta sessão):** o Codex assumiu a
continuidade a pedido de Alex. A PR #7 (R11: profundidade sem MSAA para o GTAO no WebGPU, SMAA rejeitado) foi
integrada neste branch em `7d27546`; a PR #8 (R12: Simão, primeiro NPC com rig e animação) em `d1e92ac`; a **PR #1 foi
marcada como pronta e integrada na `main` pela conta do Alex às 20:42 UTC (`81f4d2a`)**; a PR #9 registrou a
publicação (`9dcd6cc`). Ver `CONTINUIDADE-R12.md`, `QA-R12.md` e `PUBLICACAO.md`. A cobertura em GPU real dos fluxos
desta sessão (Bíblia, epílogo, exploração, toque) é a da QA do Codex na R12.

**Conferido em produção ao voltar (21:48 UTC, só leitura):** bundle `index-C2WyNIhZ.js`, 1.253.357 bytes, SHA-256
`444f649c16d68661c871059373154701f1f30c3a336361a74ab78257f0e60f87`. O contador de visitas está ligado nele (o
padrão de `countVisits` é verdadeiro, contra falso no build local) e a Vercel serve o script (o mesmo
`050e35bf7e6e9659…`). `painel.html` responde 200. **A API de consulta da Vercel ainda responde "Web Analytics not
found"**: daqui não dá para afirmar que visitas estão sendo registradas; a confirmação é a aba Analytics do projeto.

**Resultado final do `check_roam` (build de `2a19a0f`, 22:56 UTC):** passou em 390×844 e 1280×800, agora com o aviso
"Lugar encontrado · 1 de 5 · Cafarnaum" visível nas duas capturas (`shots/main-2a19a0f/roam/*-0-lugar.png`, locais).
É a primeira vez que o fluxo inteiro de exploração passa neste ambiente: volta a Cafarnaum com a oração literal de
Marcos 1:21, cinco lugares, aviso a 20 m do limite, entrada por "Explorar a região", lugar encontrado lembrado depois
de recarregar. No celular o Simão carregou e seguiu; no PC o ator dele ficou indisponível neste renderizador e o
jogo seguiu sem ele. 302/302 testes e `tsc` limpo em `2a19a0f`.

**Encontros e interações:** li `INTERACOES-E-ENCONTROS.md`. Nada foi implementado por esta sessão. O que caberia aqui
sem arte nova é a base lógica (um consumidor do botão de ação por quadro, estados puros do encontro, registro local
versionado); ficou perguntado a Alex se é comigo ou com o Codex, para não repetir o caso das casas.

**Consumo real da sessão até 13/11/2026 22:57:16 UTC** (`python3 -I tools/session_usage.py <pasta do transcrito>`;
respostas desde 09:39:24 UTC). Substitui o retrato das 17:53:

| grupo | modelo | respostas | input | output | cache_read | cache_write_5m | cache_write_1h | usd_equivalente_api |
|---|---|---|---|---|---|---|---|---|
| principal | claude-fable-5-2 | 341 | 750 | 458.389 | 198.825.191 | 0 | 2.182.916 | 93.03 |
| principal | claude-opus-5-5 | 635 | 1.417 | 529.421 | 306.777.585 | 0 | 1.362.632 | 82.85 |
| workflow | claude-opus-5-5 | 1.109 | 2.228 | 1.509.632 | 197.189.024 | 6.829.664 | 0 | 103.79 |

Total equivalente em preço de lista da API: **US$ 279,67**. Atividade estimada: **8,03 h** (intervalos entre respostas
até 5 min, sem sobreposição; não inclui as ~3 h em que a sessão ficou parada). Não é fatura: a sessão roda no plano da
conta claude.ai, e foi o limite desse plano que a interrompeu. Respostas sintéticas (sem tokens) ficam fora da tabela.
Conversão para reais não feita. Nenhum número de outra sessão foi somado aqui.

#### 14/11 — R13 integrada ao branch e base lógica dos encontros

**Pedido de Alex (14/11, ~12:10 UTC):** "Tem algo que possa continuar? Se sim, manda ver." As duas perguntas da véspera
(integrar a PR #10; quem faz a base dos encontros) não foram respondidas uma a uma. `Assumption:` tomei o pedido como
sinal verde para a base dos encontros, que era o que eu tinha dito que podia continuar, e **não** como pedido para
integrar a PR #10, que segue em rascunho.

**Conferido antes de começar:** a `main` tinha recebido a R13 do Codex (`732a451`: solo com terra e areia, fachadas,
lago) e nenhum arquivo de interação ou encontro existia nela. Merge da `main` no branch (`be4622a`), sem conflito;
321/321 testes e `tsc` limpo na árvore conciliada.

**Entregue (ver `docs/ENCONTROS-BASE.md`):** três módulos puros, sem nada visível no jogo e fora do bundle.
`interactions.ts` decide quem recebe o botão de ação em cada quadro, na ordem do plano, e o rótulo do botão sai da
mesma decisão; `encounters.ts` tem as sete etapas do primeiro encontro, com o objeto mudando de mãos só no contato do
gesto e eventos repetidos sem efeito; `world-state.ts` é o registro local e versionado dos fatos (`accepted`,
`returned`, `completed`), separado do save de progresso, que não foi tocado. 23 testes novos, 344/344 no total.

**Como foi conferido:** valores esperados feitos à mão; duas regras quebradas de propósito (ordem do destino do botão e
cancelar depois do contato) e os testes acusaram as duas; `vite build` ok e o bundle do jogo não contém os módulos.
**Não houve conferência de navegador, porque nada muda no jogo.** Não é um encontro jogável: faltam o ator adulto, o
objeto e as animações do herói de pegar e carregar. Nenhuma fala foi escrita.

**Aviso de lugar encontrado depois da R13:** `check_roam` repetido no build de `1fbfbda` (12:32 UTC): passou em
390×844 e 1280×800, com o aviso visível na captura sobre o solo novo da R13 (`shots/main-1fbfbda/roam/`, local). As
outras conferências de navegador não foram repetidas depois da R13.

**Escolhas minhas que o plano não fixa**, para revisão: alcance de altura de 0,5 m e cone de 100° à frente do herói
(o plano só dá 1,5 m e 2,5 m); coisas a fazer antes de conversas na ordem dos candidatos; `returned` e `completed`
como momentos distintos.

**Consumo real da sessão até 14/11/2026 12:18:02 UTC** (`python3 -I tools/session_usage.py <pasta do transcrito>`;
respostas desde 13/11 09:39:24 UTC). Substitui o retrato das 22:57 de ontem:

| grupo | modelo | respostas | input | output | cache_read | cache_write_5m | cache_write_1h | usd_equivalente_api |
|---|---|---|---|---|---|---|---|---|
| principal | claude-fable-5-2 | 363 | 798 | 502.283 | 216.278.243 | 0 | 3.072.568 | 112.51 |
| principal | claude-opus-5-5 | 635 | 1.417 | 529.421 | 306.777.585 | 0 | 1.362.632 | 82.85 |
| workflow | claude-opus-5-5 | 1.109 | 2.228 | 1.509.632 | 197.189.024 | 6.829.664 | 0 | 103.79 |

Total equivalente em preço de lista da API: **US$ 299,15**. Atividade estimada: **8,25 h** (intervalos entre respostas
até 5 min, sem sobreposição). Não é fatura: a sessão roda no plano da conta claude.ai. Respostas sintéticas (sem
tokens) ficam fora da tabela. Conversão para reais não feita. Nenhum número de outra sessão foi somado aqui.

### Publicação R3 registrada

O commit completo é `4d7cf867945741c4d28c7ce1d8f9fe1cd8f2318f`, com data de autoria
Git `2026-11-13T06:48:33-03:00`. O registro
`shots/production-r3-integration/PUBLICACAO-VERIFICADA.json`, observado em
`2026-11-13T09:54:56.3260697Z`, associa esse SHA ao deployment
`dpl_8FxdsULHRteALFo2zGBNg6TKevHQ`, estado `READY`, HTTP 200 no domínio público.

O registro público lista 14 assets e zero erros de página, avisos ou falhas HTTP
nas execuções desktop WebGPU, viewport móvel WebGPU e desktop WebGL2; cada uma
registrou 16.730.339 bytes transferidos. As três missões completaram nos dois
viewports, com quatro seguidores. Isso preserva a evidência daquela execução,
não uma nova conferência de produção feita ao escrever este diário. O teste de
episódio usa teleporte/ações de debug; viewport móvel usa a GPU do PC.

### R4 publicada — água, colaboração e transparência

O problema visual observado motivou ondulações em duas escalas na água, normal
combinada, rugosidade variável, reflexo do céu e transparência conforme profundidade
e ângulo da câmera. A animação passa a seguir o tempo do jogo e pausa com ele.
O nível da superfície e os dados de terreno foram preservados. É uma aproximação
com material físico e transparência; não é refração em screen space, ray tracing
ou DLSS. Alteração em `src/world.ts`; comparar imagens e movimento reais antes de
concluir que o acabamento melhorou sem regressão de desempenho.

A investigação de fauna encontrou modelos genéricos, mas Alex rejeitou sua
qualidade visual: **Quaternius e derivados não integram a entrega**. A simulação
determinística em `src/fauna-simulation.ts` fica reservada para malhas próprias;
os testes cobrem terreno/água, pausa, estabilidade inicial e separação durante
60 segundos. Os três PNGs próprios de burro, galinha e peixe são referências
para o Tripo, não modelos rigados nem animais presentes no jogo. Fontes e limites
estão em `docs/FAUNA-GALILEIA.md`; não usar contagens do simulador como população
entregue ou reconstrução histórica.

Colabore preserva a composição de issue no GitHub e acrescenta, na mesma página,
apoio voluntário pela chave de e-mail autorizada. Copiar Pix não comprova pagamento.
A prestação de contas usa registros públicos revisados, valores em centavos,
recebimentos anônimos e links de comprovantes reais quando disponíveis. Ainda não
foram informados recebimentos, gastos do jogo ou abertura conferida: os totais
começam como **—**. Claude R$ 799/mês e Codex R$ 999/mês, pagos dia 6 segundo Alex,
ficam como assinaturas gerais; a parcela do jogo não foi definida nem debitada dos
apoios. Detalhes em `docs/APOIE.md`, `src/data/accountability.json` e testes próprios.

A medição de esforço lê apenas metadados autorizados, com cobertura parcial,
intervalos estimados sem dupla contagem e tokens observados com origem. Equivalente
hipotético de API não é despesa paga nem custo da assinatura. Fontes:
`tools/collect_project_usage.mjs`, `tools/project-usage-core.mjs`,
`src/effort.ts`/`src/effortui.ts`; snapshot real em
`public/metrics/development.json`. A branch pública `metrics/development` foi
publicada e lida por HTTP 200; o navegador consultou a fonte remota. O serviço
recebe snapshots e pode ter atraso de cache; não há coleta permanente instalada.
Sem atualização recente, a UI informa desatualização e não extrapola valores.

Ensaios anteriores estão em `shots/r4-world/` e `shots/r4-integration/`. Evidência
final: `shots/r4-final-build.log` (81/81), `shots/r4-final-support/` (abas, Pix,
contas e telemetria, incluindo refresh/fallback sintético separado dos dados reais).
Produção: `shots/production-r4-integration/PUBLICACAO-VERIFICADA.json` associa
`08785fe50b9995b7712a24e2b53bcbbb575d1804` ao deployment
`dpl_BnhY9vLRZA6CPErsZeZeX2b2aZ8r`, READY, HTTP 200 e bundle `index-BKHkIuyv.js`.
`shots/production-r4-support/report.json` confirma apoio nos dois viewports, fonte
remota, zero erros e nenhuma escrita de pagamento. Clipboard foi simulado.

Nessa amostra pública: PC WebGPU 89,1–95,5 FPS; viewport móvel no PC 49,6–94,8;
WebGL2 88,3–96,0. Cada caso carregou 14 assets e 16.739.661 bytes, com zero erros,
avisos ou falhas HTTP. São amostras curtas do script, não percentis de benchmark
contínuo ou teste em telefone físico. A PR #1 do Claude permanece separada,
incluindo seus efeitos opcionais; estes números não medem a PR combinada com R4.

### Série de Reels e expansão do mundo

Alex pediu uma sessão separada para produzir os bastidores desde os primeiros
vídeos e os conceitos até o jogo real, sempre com link para jogar. Handoff local:
`D:/BentoLabs/04-Fotos-e-videos/Grand-Testament-Adventure/Serie-Reels-R1/HANDOFF-SERIE.md`.
As quatro referências recebidas em 13/11 incluem uma captura e conceitos de
deserto, pesca e Caná; não anunciar essas regiões ou “24 capítulos” como entregues.
A visão de mundo completo foi registrada em `docs/VISAO-MUNDO-ABERTO.md` como
expansão por etapas. A criação de sessão não equivale a Reel renderizado ou postado.

### R5 — metas revisáveis e colaboração voluntária

Alex ampliou o escopo para dezenas de missões nos quatro Evangelhos e pediu uma
estimativa para a campanha e para 200 voluntários. O plano usa uma referência de
caixa de R$300 mil, faixa de R$200–500 mil, com trabalho principal não remunerado
excluído. Primeiro marco de R$15 mil incluído, sem somar ao total. São hipóteses
de planejamento sem cotações ou gastos. Prazo com núcleo pequeno: 36–60 meses;
com 200 pessoas ativas e coordenação suficiente: 12–24 meses. Não são garantias
nem contagem de colaboradores existentes. As premissas estão em
`docs/ESTIMATIVA-PROJETO.md`, com dados validados em `src/data/project-plan.json`.

Colabore ganhou a aba Participe da equipe: nove frentes, disponibilidade e portfólio
opcional. O envio abre um rascunho GitHub com consentimento público; o candidato
confirma lá e os mantenedores analisam. Não há inscrição/contratação automática,
coleta de telefone/e-mail nem concessão de permissão. O template direto do GitHub
e o fluxo estão em `docs/VOLUNTARIOS.md`.

Build local: 92 testes. `shots/r5-community/` verifica os valores reais do plano,
navegação de três abas, pausa/foco e composição de candidatura nos dois viewports.
O rascunho de QA é sintético, window.open foi interceptado e nenhuma candidatura
foi enviada. `shots/r5-support/` cobre a regressão de Pix, contas e uso observado.
Publicada em `3d3f9c8f74e9aff0b74c32f86acce5327039ad22`, deployment
`dpl_Bg7HYru687BvoPAgK7sKzkwbD8eb` READY. Conferidos no domínio público os bundles
`index-CSnHhZh8.js` e `index-CZGO82_i.css`. QA público de colaboração e apoio passou
em 1280×800 e 390×844: `shots/production-r5-community/` e
`shots/production-r5-support/`, sem publicação de issue ou pagamento.
São viewports no PC, não testes em telefone físico. Prova completa:
`shots/production-r5-community/PUBLICACAO-VERIFICADA.json`.

Arquivo privado do diário: `INDEX-1b9aab97db4d.md`, com 42 arquivos R5 verificados
por hash, sem vídeos novos. O conjunto R5 tem SHA próprio e não relabela R4.

Por novo pedido de Alex, foram separados 13 arquivos de imagem para a série e
uma eventual proposta ao Tripo: oito capturas da ferramenta, uma referência de
entrada, duas capturas do GLB e duas do jogo. Fontes e cópias foram comparadas
por SHA-256. A pasta privada `Serie-Reels-R1/Fontes-Tripo` contém manifesto e
limites de uso; a sessão de Reels recebeu o caminho. Não há captura dedicada
da tela de rig nem gravação contínua da geração. Os prints brutos exigem recorte
de informações pessoais. `PROPOSTA-PATROCINIO-TRIPO.md` é rascunho local não enviado,
sem patrocínio confirmado e sem autorização implícita de postagem social.

### R6 — publicada e verificada

Publicada em **`3ac7854649a83183748bd61161d74d4e75fdc87a`**, deployment
`dpl_GJC9ZKJKEDjx1DFGruB972cwvPGo` **READY**, com os bundles públicos
`index-Dnf5SMyV.js` e `index-itFozVSF.css` conferidos. O registro
`shots/production-r6-community/PUBLICACAO-VERIFICADA.json`, observado em
`2026-11-13T12:02:54.736Z`, relaciona commit, deployment, hashes dos relatórios
e limites. Build local: **97/97 testes**, em `shots/r6-build.log`.

A entrada e o Colabore passaram ao material de cristal pérola claro, com azul-tinta,
cobalto, contornos irisados discretos e o cenário real visível. O painel usa três
abas, convite lateral no PC e composição compacta no celular; valores do plano,
consentimento, rascunhos, Pix e limites das contas foram preservados. Código CSS
nativo, sem biblioteca nova nem imagem conceitual substituindo o jogo. Fontes:
`docs/DIRECAO-VISUAL-R6.md`, `src/menus.css`, `src/feedback.css`, `index.html`,
`src/feedbackui.ts` e a organização de metas em `src/project-plan-ui.ts`.

O mapa de visão geral em `src/worldmap.ts`/`src/worldmap.css` acrescenta zoom,
arrasto, objetivo atual, escala e posição, com pausa e retorno de foco. Ele mostra
o terreno existente de **3.072 × 3.072 m**: não amplia a região jogável, o DEM,
as missões ou o horizonte distante. Focar uma missão no mapa não teletransporta
o jogador. Os estados de fala e conclusão continuam protegidos.

Jesus recebeu postura de repouso e convite aplicados sobre o **rig real do GLB**:
oito ossos ajustados, preservando a hierarquia de 65 ossos e o clipe `walk`.
É uma camada procedural, não um clipe novo do Tripo. O gesto acompanha a fala
literal de Marcos 1:17; não é repetido na narração de Marcos 1:20. Durante a fala,
Jesus se orienta para os chamados e os discípulos ficam parados, olhando para ele.
Os que estão no barco permanecem no convés até terminar a fala. A saída posterior
ainda usa seguidores que podem atravessar água a pé: **o desembarque não foi
resolvido**. Fontes: `docs/POSTURA-HEROI-R6.md`, `src/hero-posture.ts`,
`src/animated-actor.ts`, `src/main.ts` e testes correspondentes.

| Evidência local | Resultado e escopo |
|---|---|
| `shots/r6-build.log` | 97 testes passaram e build concluído. |
| `shots/r6-premium/report.json` | Entrada/abas em 1280×800, 390×844 e 320×740; campos de 16 px, alvos de 44 px, contraste forçado, sem cortes ou escritas de rede detectados. |
| `shots/r6-worldmap-final/report.json` | Três viewports: escala de terreno real, zoom/arrasto, pausa, foco e proteção de fases. Endpoints de fala/conclusão preparados por debug. |
| `shots/r6-gesture/report.json` | GLB real em 1280×800 e 390×844, gesto, ouvintes, pausa, retorno ao repouso e exclusão da narração; locais/câmeras preparados por debug. |
| `shots/r6-community/report.json` | Dois viewports: plano real, abas, rascunhos, pausa e composição GitHub. Candidatura sintética interceptada; nenhuma issue enviada. |
| `shots/r6-support/report.json` | Dois viewports: Pix, contas sem valores inventados e esforço observado. Clipboard simulado; nenhum pagamento ou upload. |
| `shots/r6-integration/report.json` | Herói e 14 assets nos ensaios WebGPU PC/móvel emulado e WebGL2 PC; sem erros de página, avisos ou falhas HTTP nos casos registrados. |

Premium e mapa passaram **antes do último refinamento de postura/NPCs em
`src/main.ts`**; CSS e módulo do mapa não mudaram depois desses testes. Gesto,
comunidade, apoio e integração foram verificados após o refinamento. Isso delimita
a cobertura; não apresentar todos os relatórios como execução simultânea do último
build. Os viewports continuam rodando no PC, sem Safari/iPhone/Android físicos.
Os testes de gesto/endpoints não comprovam percurso contínuo da R6.

Depois do deploy, **as seis suítes públicas passaram**, sem erros registrados:
premium e mapa em 1280×800, 390×844 e 320×740; gesto, comunidade e apoio em
1280×800 e 390×844; integração em WebGPU PC/móvel emulado e WebGL2 PC. Fontes:
`shots/production-r6-premium/`, `production-r6-worldmap/`,
`production-r6-gesture/`, `production-r6-community/`, `production-r6-support/`
e `production-r6-integration/`, todas sob `shots/`. Essa conferência pública inclui
o build final; preserva as limitações de teleporte preparatório, emulação móvel,
clipboard/rascunhos interceptados e ausência de pagamento/candidatura real.

Separadamente, a auditoria `shots/r6-gameplay-audit/` percorreu as três missões
com teclado/mouse reais no baseline **`d6539ae58bec172b2ddd8e6bb50092e7bcc67244`**.
Seu relatório `docs/MAPA-E-JOGABILIDADE-AUDITORIA-R6.md` antecede o redesign, mapa
e gesto. Essa prova não deve receber o SHA da R6 nem ser citada como travessia
final dela. Registrou água no desembarque, borda invisível, interior com poucos
destinos e acabamento desigual; ampliar quilômetros não corrige esses problemas.

A PR #1 do Claude exige integração coordenada: há sobreposição em `src/main.ts`
e `index.html`. Preservar o conjunto de motivos de pausa (`panelPauses`), abertura e
fechamento do mapa, gestos do herói, ouvintes durante a fala, três abas e dados de
Colabore; combinar os diários. Reconsultar o HEAD da PR e testar a combinação,
sem presumir que seus efeitos gráficos já estão presentes nesta R6.

Pedido editorial mais recente: **3–5 segundos de gameplay real, congelar o quadro
e apresentar um conceito gerado sobre o mesmo enquadramento**. A sessão de Reels
`01a1d480-3c37-74c2-93eb-9adff5607bc6` já recebeu esse briefing. Capturar movimento
real e preservar o frame de origem; rotular claramente o conceito e manter a
correspondência de câmera/composição. A pasta privada
`D:/BentoLabs/04-Fotos-e-videos/Grand-Testament-Adventure/Serie-Reels-R1/Fontes-R6/`
agora contém dois artefatos distintos:

- `Video-Convite-R1/convite-marcos-1-17-gameplay-R6-4s.mp4`: quatro segundos
  contínuos do jogo real local, H.264, 390×844, 25 fps, 100 quadros, sem áudio.
  Foi capturado no Chrome do PC com viewport móvel emulado; posição/câmera foram
  preparadas por debug **antes** da tomada, a tecla E acionou a missão real e não
  houve edição de estado durante os quatro segundos. Não é caminhada completa,
  captura de telefone nem demonstração de 25 fps de desempenho do renderer.
  `metadata.json`/`ffprobe.json` guardam origem e verificação. SHA-256 do MP4:
  `c40d1a826ea959f97bc68d5fdc8f5fb07c10c797ba466bbf7300e1dd7d4dec4b`.
- `Conceito-Convite-R1/meta-grafica-convite-r1.png`: imagem de conceito gerada
  por `image_gen`, 992×1586, com quadro real de origem e prompt/proveniência
  preservados. SHA-256:
  `EBEB0DD9D579A0886A9244F2358A38805E1C245574905BA6661DEE50DC9C016B`.
  Não representa pixels entregues pelo jogo nem processamento DLSS.

A prévia comparativa foi concluída em `Fontes-R6/Previa-Comparativo-R1.mp4`:
8,466667 s, 720 × 1280, sem áudio. Quatro segundos reais, 0,7 s de congelamento,
0,6 s de dissolução e o conceito estático. SHA-256:
`116cfc14203045687e67e82cd8d9a6b4dbb41b437bc8bb54a8904151fa6de194`.
FFprobe e decode completo passaram; cinco quadros de controle foram inspecionados,
com leitura adicional do começo, transição e fim pelo integrador. A imagem gerada
não corresponde pixel a pixel ao cenário; o rótulo conceitual permanece legível.
Fontes e prévia foram encaminhadas à sessão da série. Narração/trilha e montagem
do Reel completo continuam naquela sessão; nenhuma publicação social ou
demonstração de DLSS decorre desses arquivos.

## Seis possíveis episódios, ainda sem roteiro ou publicação

1. **“Começamos com formas simples: o que já precisava funcionar?”** Mostrar a
   primeira publicação, controles e missões. Fonte: `shots/publicacao/episodio/`.
   Não chamar o protótipo de versão final.
2. **“Como o personagem ganhou movimento?”** Comparar o personagem provisório
   com o herói R1 e mostrar o clip de caminhada real. Fontes: R0 e
   `shots/production-r1-integration/`. Só há walk próprio; não anunciar uma biblioteca
   completa de animações ou seis NPCs Tripo rigados.
3. **“Por que a cidade parecia vazia?”** Comparar composição R1 e R3: densidade,
   orientação das portas, percursos e recuos. Fontes: `production-r1-world` e
   `r3-final-world`. A vila é composição artística sobre relevo; contagem de casas
   não é dado arqueológico de população.
4. **“Um céu de 307 kB mudou a cena?”** Mostrar comparação R1/R2 com mesma câmera,
   nuvens, reflexos e transparência no raso. Fonte: `public/textures/sky/LICENSE.json`
   (306.662 bytes nos dois derivados) e capturas R1/R2. É panorama LDR, não ray tracing.
5. **“Uma missão clara precisa de mais que uma seta.”** Mostrar as dicas de direção,
   aproximação e interação na R3, com as falas literais BLIVRE preservadas. Fonte:
   `src/journey.ts`, testes e capturas do episódio R3. Não atribuir texto de interface a Jesus.
6. **“Quem joga pode construir junto.”** Mostrar Construa conosco e uma revisão
   que passou por código, teste e deploy. Fonte: `docs/CONSTRUA-CONOSCO.md`, relatórios
   e commits. Não fingir comentários de jogadores, aprovação ou uma issue já enviada.

## O que ainda falta para editar os Reels

- Gravação contínua de gameplay nas mesmas posições antes/depois; screenshots são
  quadros reais, mas não substituem vídeo de movimento. O arquivador só copia vídeos
  existentes e informa quando a contagem é zero.
- Gravação contínua da R4 publicada; build, commit, deploy e QA público já estão registrados acima.
- Performance em iPhone/Android físicos. Os números atuais vêm do PC e seus viewports.
- NPCs Tripo rigados, acabamento final de vegetação/arquitetura e animações adicionais.
- Contribuição do Claude identificada por branch/commit/arquivo real antes de atribuir autoria.
- Seleção editorial dos trechos, narração, trilha licenciada, legendas e aprovação de Alex.
- Nada de DLSS ativo, reconstrução arqueológica exata ou qualidade da imagem-conceito
  como se fossem recursos já entregues.

## Preservação de cada próximo passo

Para cada incremento, registrar: problema observado; hipótese; arquivos alterados;
fontes/licenças; evidência antes/depois; teste e suas limitações; commit; deployment
quando houver; estado editorial do possível Reel. Guardar falhas relevantes também,
com rótulo claro, sem substituir uma referência por uma imagem gerada como prova.

O script `tools/archive_development.mjs` copia somente capturas, vídeos, relatórios
e logs selecionados já existentes. Confere SHA-256 na origem e na cópia. Originais
permanecem no projeto; o destino é:

`D:/BentoLabs/04-Fotos-e-videos/Grand-Testament-Adventure/Diario`

```powershell
node tools/archive_development.mjs
# Comando da revisão R6 publicada e verificada:
node tools/archive_development.mjs --r6-commit 3ac7854649a83183748bd61161d74d4e75fdc87a
```

R3 permanece fixa em `4d7cf867945741c4d28c7ce1d8f9fe1cd8f2318f`.
`--commit` associa somente a R4, fixada por padrão em `08785fe50b9995b7712a24e2b53bcbbb575d1804`.
`--r5-commit` associa somente a R5, fixada por padrão em `3d3f9c8f74e9aff0b74c32f86acce5327039ad22`.
`--r6-commit` associa somente a R6; sem esse argumento, R6 recebe `working-tree`.
A entrada separada `baselineR6Audit` contém somente `shots/r6-gameplay-audit`,
fixada em `d6539ae58bec172b2ddd8e6bb50092e7bcc67244`; nunca herda o SHA funcional R6.
As fontes funcionais R6 incluem `shots/r6-build.log`, `r6-premium`, `r6-gesture`,
`r6-worldmap-final`, `r6-community`, `r6-support`, `r6-integration` e as respectivas
pastas `production-r6-*` (mapa: `production-r6-worldmap`). Nesta atualização, o
arquivador já foi executado com o SHA funcional R6. O índice privado
`INDEX-bd171721607b.md` preserva **122 arquivos R6** e **26 da auditoria anterior**,
com origem/cópia conferidas por SHA-256. Não há vídeos nesse conjunto arquivado;
os novos materiais de `Serie-Reels-R1/Fontes-R6` estão separados e não devem ser
inferidos a partir da contagem zero de vídeos do índice.
Seleções de evidência de futuras revisões
devem ser adicionadas separadamente, sem relabelar capturas históricas.
Snapshots, manifests e índices recebem identificadores de conteúdo e são imutáveis:
uma cópia divergente causa erro, não sobrescrita. Fontes ausentes ficam como pendência.
O programa imprime o caminho do índice mais recente. Não faz upload, não publica
redes sociais, não gera vídeo e não modifica memórias do assistente.

## 13/11/2026 — fauna própria R8

Pedido: povoar o mapa com animais e sons, preservando o padrão visual e a
correção de abertura no iPhone da R7. Base `c664f9f`; trabalho isolado em
`codex/fauna-original-r8`, sem modificar a branch de Claude.

Produção no site Tripo: 175 créditos nesta revisão, somados aos 1.025 já
registrados. Teto de 1.200 atingido; saldo observado 2.015. Não houve compra.
A ampliação de até 300 créditos foi perguntada, mas não presumida aprovada.
Ovelha, cabra e peixe aguardam geração própria; seus substitutos rejeitados
não voltaram ao jogo.

Galinha detalhada e burro detalhado foram preservados com seus originais.
Os rigs automáticos chegaram com classificação inadequada; as cópias receberam
animação local revisada, pés/cascos funcionais, variantes desktop/mobile e
hashes distintos. Galinha: 7.886 triângulos, caminhada a 0,24 m/s, dois ossos
adicionais de pé. Burro: 17.688 triângulos, caminhada a 0,38 m/s e repouso.
Ver `QA-GALINHA-R8-BIRDWALK.md` e `QA-BURRO-R8-WALK.md`; não há IK de terreno.

O mundo usa setores determinísticos e população próxima ao jogador, até 24
animais no celular/48 no PC. Só malhas aprovadas e carregadas produzem emissores
de animal. Cinco sons CC0 foram adaptados e creditados; aves e água ocupam
habitats, cacarejo/zurro vêm das posições dos animais. Limites de três vozes,
cache PCM de 12 MiB, pausa dos menus e botão de som. Uma retenção de buffer
fora do cache foi encontrada e corrigida com teste de regressão.

Build integrado inicial: 166 testes CPU + typecheck, bundle `index-By9uYN8-.js`.
O ensaio nativo de áudio encontrou depois o raio físico sendo usado como
alcance sonoro; o animal ficava inaudível. Correção com agente completo no
teste: 167 testes CPU + typecheck, bundle final `index-BvfTbjcg.js`. A falha
anterior foi guardada junto das evidências; não conta como áudio aprovado.
QA de cena no Chrome e WebKit é registrada por bundle; o WebKit Windows não
oferece Web Audio e mostra “Som indisponível”. Não equivale a Safari físico,
escuta humana ou prova de FPS no iPhone. Capturas são gameplay real de QA;
reposicionamentos via debug ficam identificados e não contam como missão
completada. Nenhuma evidência desta revisão usa DLSS.

Horas/tokens: snapshot agregado atualizado em 13/11 às 14:58:29 UTC, somente
da sessão autorizada. Publicado na branch `metrics/development`, commit
`d7e4aba7b478364efd4d92163cf1822f240f1d21`. Horas são atividade estimada e
valores em USD equivalência hipotética de API, não cobrança da assinatura.
Não foram coletadas conversas alheias nem inventadas horas de Claude.

## 13/11/2026 — R9, humanos provisórios retirados e direção visual aprovada

Alex rejeitou os NPCs feitos de esferas/cilindros e preferiu a ausência temporária
a modelos inacabados. Trabalho isolado em `codex/visual-quality-r9`, base
`ea39f630591439516e7314089d0a07d0955e3916`. A R9 retira criação, animação,
colisão e seguidores no radar desses personagens. Os IDs de participantes
continuam servindo ao progresso narrativo e aos saves. Perto dos encontros,
um aviso identifica a cena em desenvolvimento; nenhuma citação foi reescrita.
Falha do herói abre recuperação, sem boneco substituto. Os seis candidatos
Tripo sem rig/animação continuam fora da cena.

Ver `DIAGNOSTICO-VISUAL-R9.md`: auditoria de fontes/capturas R8 encontrou três
casas em 158 construções, proporções esticadas, fundações lisas expostas e um
material de chão praticamente uniforme. Não há prova de um limite do navegador.
Alex aprovou priorizar um trecho vila–praia bem acabado e poucos personagens
completos, preservando o mapa maior e investigando detalhe por região. Perfil
visual 30 FPS e KTX2 são propostas a testar, não otimizações já entregues.

Coordenação enviada à PR #1 e ao chat `GTA JC` no aplicativo Claude pelo
Computador, com leitura de retorno da mensagem enviada. Sua branch observada
era `a66b232`; ela não foi editada. Mantido o alinhamento de Alex: a Bíblia
orienta, mas não impede explorar/agir antes da leitura. A continuidade sugerida
para Claude é concluir jornada/analytics e depois tratar casas/solo sem
reintroduzir humanos provisórios. Envio confirmado não equivale a tarefa
concluída pelo outro agente.

Build/typecheck e 172 testes passaram. QA `check_npc_visual.mjs`: Chrome desktop
24/24, Chrome móvel 22/22, WebKit Windows 12/12 e herói 404 com retentativa 14/14.
As missões usaram E/toque reais após posicionamento explícito de QA; não foi
uma caminhada contínua do episódio. Um segmento W atravessou a antiga posição
do NPC, sem colisor invisível. Fauna própria R8 preservada. Vinte e três
capturas e quatro relatórios têm manifesto com hashes. Bundle funcional:
`index-7Z8RWWVI.js`, SHA-256
`57262772fec1784854f16e42b6316a7201d6d5c6bf5af5143c51645fb0d83514`.
Ver `QA-NPC-QUALIDADE-R9.md`. iPhone físico, desempenho térmico e acabamento de
casas/solo permanecem pendentes; a remoção de NPCs não é entrega de novas malhas.

Uso agregado da própria sessão atualizado em 13/11 às 17:40:26 UTC, branch
`metrics/development`, commit `35e441dcead64cab84dbd55377b2d6a512a70bb8`.
Horas estimadas e equivalência hipotética de API permanecem separadas de
pagamentos. Nenhuma nova geração ou compra Tripo; teto anterior consumido.

## 13/11/2026 — R10, primeiro acabamento de vila/solo

Registro inicial às 17:54 UTC. Alex autorizou prosseguir na direção aprovada e
pediu documentação de tudo. Base main `a1c5b21`; branch isolada
`codex/village-quality-r10`. Claude permanece com jornada/Bíblia/analytics;
Codex assume esta primeira revisão de casas/solo e avisa o escopo na PR #1.

Divisão: agente de casas em módulo próprio, agente de material do chão em
módulo próprio, agente de QA com capturas comparáveis e integrador em world.ts.
Sem escrita simultânea no mesmo arquivo. Fontes/modelos existentes preservados;
sem mudança de relevo de origem, sem NPC procedural, sem novo gasto Tripo.
Não foi iniciada uma IA local concorrente com o benchmark gráfico nesta GPU;
a revisão independente dos módulos e a inspeção do navegador foram realizadas
por agentes separados, com conferência final pelo integrador.

As 158 casas agora preservam a proporção do GLB runtime, com escala uniforme,
fachada mantida no mesmo alinhamento e colisores/decoração/fauna ajustados ao
footprint final. Uma saia texturada acompanha o terreno no lugar da base
retangular cinza. Trilha e margem têm menos relevo aparente que o cascalho;
transições de areia/umidade usam altura e variação espacial. Os três mapas de
solo foram reaproveitados, sem novo arquivo de imagem, modelo ou áudio.
Modelos, relevo e rotas originais foram preservados. Ver `CASAS-R10.md` e
`SOLO-R10.md`; não houve reconstrução das fontes brutas do Tripo.

Build, TypeScript e **184/184 testes** passaram. Comparação A/B: três posições,
mesmas poses/controles e tamanhos 1280×800/390×844; **36/36 verificações Chrome
por versão**, herói e fauna preservados, sem NPCs provisórios. Cada passagem
sondou 2.262 pontos de rota; um trecho usou caminhada W real, mas o restante
foi posicionado para QA. Candidata WebKit: **12/12 verificações**. Os PNGs reais
e relatórios têm hashes; não são imagens-conceito. `QA-VILA-R10.md` contém
procedimento, dimensões, bytes, medições e limitações.

Uma medição curta WebKit foi desfavorável (47,67 contra 56,26 FPS), motivando
novo par com 10 s de aquecimento e 10 s de medição. Nesse par, R9 ficou em
54,49 FPS e R10 em 62,80; a queda não se reproduziu. Ambos os resultados foram
preservados. Não se afirma ganho de desempenho nem validação de Safari físico.
Chrome ficou perto de 100 FPS, limitado pelo ritmo observado do ambiente.
Casas ainda têm apenas três variantes simples e atlas limitados; a base pode
ficar alta nas encostas e a margem do DEM permanece reta em alguns trechos.
Esta entrega melhora implantação/material e não encerra a qualidade artística.

Uso agregado da própria sessão publicado às 18:12:46 UTC em
`metrics/development`, commit `c4998ad20f32f7fe911e6c024b3a9354bd442ea7`.
Horas são atividade estimada e preços de API uma equivalência hipotética,
separada dos pagamentos. Não se inventou consumo de Claude ou de subagentes.

### Nova direção: interações que mudam a vida das pessoas

Durante a revisão, Alex propôs montar o burro, pegar a galinha, conversar com
pessoas e deixar palavras de ânimo. O centro da experiência será aproximar-se,
ouvir e ajudar, com consequência observável. `INTERACOES-E-ENCONTROS.md`
registra um primeiro encontro autoral, seleção contextual, animações,
persistência e dependências para animais. É um plano, não funcionalidade
implementada. Citações bíblicas continuam literais/referenciadas; falas
autorais recebem a etiqueta Narrativa do jogo. Não exigir leitura para agir.

Claude avançou até `7c02464` com painel e diário, incluindo a integração R9
em sua própria branch. Ela foi consultada sem alteração; casas/solo continuam
na worktree Codex. A publicação desta R10 e o handoff final serão vinculados
na PR e no arquivo privado de evidências, sem publicar Reels automaticamente.

## 13/11/2026 — R12, continuidade e primeiro Simão no jogo

Alex pediu que Codex assumisse o trabalho. A base de Claude foi preservada;
a PR #7, com a correção RTX R11 e documentação do rig, entrou na branch da
PR #1 antes da integração do NPC. O histórico da bancada, inclusive a
tentativa SMAA rejeitada, permanece em `QA-RTX-R11.md`. A nova worktree é
`codex/takeover-r12`, com ownership separado de runtime, assets e QA.

Simão usa a malha própria revisada, 22 juntas, idle e caminhada. Derivados
determinísticos de 1024/512 pixels preservam os dados de geometria/skin/clipes;
a versão móvel tem 924.912 bytes. Carrega depois de entrar no jogo. Uma falha
de download não cria personagem geométrico ou colisor invisível. O seguidor
valida terreno seco e paredes; mantém 0,70 m/s, sem corrida ou teleporte de
recuperação. Outros participantes continuam somente na narrativa até terem
malhas e animações aprovadas. Não houve nova geração ou gasto Tripo.

O primeiro build passou 300 testes, mas o navegador encontrou a rejeição da
base relativa `./` usada pelo Vite. Corrigimos o contrato catálogo/carregador
e a regressão passou no conjunto de 301 testes. Uma falha posterior do teste
de epílogo era uma leitura do HUD antes do quadro de atualização; a espera
foi corrigida. No móvel, um gesto curto ainda deixava o herói na água e o
NPC corretamente esperava: ajustamos o percurso do teste, mantendo a regra
de terreno. Tentativas e capturas anteriores foram preservadas.

A revisão independente levantou uma dúvida sobre orientação via Bíblia.
Conferimos a escolha explícita de Alex em `NARRATIVA.md`: a leitura revela
a orientação, mas chegar ao encontro permite agir. Essa decisão foi mantida.
O painel recebeu um aviso quando os totais são parciais na página de 100
issues/PRs. Dados públicos recebidos continuam tratados como texto, sem
executar instruções de comentários.

Builds, testes de navegador, publicação dos assets e resultados finais do
jogo são rastreados em `CONTINUIDADE-R12.md` e `QA-R12.md`. Screenshots são
do jogo real; posicionamentos de QA não provam caminhada contínua pelo mapa.
WebKit no Windows não substitui Safari no iPhone. O diário e os recibos
privados ficam disponíveis para a série de Reels, sem publicação social.

## 13/11/2026 — R13, revisão da estratégia visual e da demonstração

Alex questionou por que mods parecem tão mais completos e pediu uma estrutura
mais ambiciosa para gerar interesse. A auditoria da árvore main `9dcd6cc`
identificou repetição de três modelos de casa, materiais de solo reaproveitados,
terreno regional sem microtopografia, água simples, animações limitadas e poucas
categorias de ação. Não tratamos a aprovação dos testes como qualidade artística.

Registro documental iniciado às 21:46 UTC; a pesquisa começou antes desse
registro, sem horário inicial aferido. Branch `codex/demo-direcao-r13`, responsável
Codex; três agentes fizeram leituras independentes de código, bases web e
alternativas GTA/FiveM/Unreal. Uma consulta local Gemma terminou sem parecer
utilizável e foi descartada; não foi usada como prova nem repetida.

`DEMO-CONVINCENTE-R13.md` propõe uma viela–pátio–margem com encontro completo,
produção artística concentrada e uma comparação limitada de ferramentas. A
pesquisa confirma que OpenSA usa Three/Rapier com arquivos do jogo-base; FiveM
exige GTA V e cliente PC; Unreal no navegador por Pixel Streaming depende de
renderização remota. Documentamos fontes, limites, estimativas condicionais,
reaproveitamento e critérios de decisão. Não instalamos outro motor, não
compramos assets e não modificamos o runtime ou as metas financeiras públicas.

Esta etapa entrega diagnóstico e plano, não novo cenário, benchmark de engine
ou gameplay melhorado. Horas totais e tokens desta revisão ficaram sem medição;
nenhum consumo foi inventado ou somado manualmente ao painel público.

### R13 — execução do primeiro marco após aceite de Alex

Alex respondeu “Vou seguir o que recomendar”. A primeira implementação mantém
Three e o jogo existente; divide solo, fachadas e QA entre agentes, com água,
integração e revisão final sob Codex. Primeiro horário de execução aferido:
22:10:45 UTC, depois do início real não cronometrado. A baseline R12 permaneceu
intacta, com cenário/câmeras/viewport pinados para a comparação.

Entraram materiais distintos de terra e areia CC0, madeira CC0, 13 fachadas
selecionadas nos primeiros 100 m, orientação corrigida de duas casas B, pórticos
curtos e novo material/malha local de água. Autores, derivados, hashes, perfis
e limitações estão nos documentos R13. Não houve Tripo pago, nova engine nem
novos humanos procedurais. O carregamento de mapas e água recebeu descarte em
abort/falha, e a estimativa de memória passou a incluir mapas em nós TSL.

A primeira água parecia espelho cinza e foi rejeitada apesar de zero erros.
A revisão integrada, em 16 poses com câmeras efetivas iguais às da baseline,
revelou solo dourado nas laterais e portas com aparência de grade. A primeira
correção expandiu Dirt às laterais sem novos samplers. A segunda identificou
seções de tábuas orientadas no mundo em vez de acompanhar a rotação da casa.
Registrar o problema e corrigir precedeu qualquer publicação desta amostra.

Uso observado da própria sessão agregado/publicado às 22:37:37 UTC, branch
`metrics/development`, commit `0fa2ef2d2fd8a6b7f236fd25c2f862717cd67f85`.
É cobertura parcial de Codex; não inclui Claude/subagentes. Horas são atividade
estimada, preço de API é comparação teórica, não gasto bancário. Nenhum log
privado foi publicado. O conector Vercel respondeu indisponível; usamos a
integração Git/CLI existente, sem mudar autenticação, plano ou permissões.

A validação final e o hash publicado ficam na PR #11 e em `QA-CAFARNAUM-R13.md`.
Amostra não significa demo completa: kit de casas, costa irregular e o encontro
com ação/consequência continuam como próximos trabalhos. Os registros privados
servem aos Reels; nenhum vídeo foi publicado em rede social.

O build congelado `0b8f5a8` passou 320 testes e 34 verificações comparativas de
navegador, com 18 PNGs. Um smoke independente com câmera/efeitos padrão passou
18 verificações e o joystick por toque emulado deslocou o personagem 5,06 m.
O integrador conferiu as imagens: porta fechada e solo coerente melhoraram,
mas a repetição das casas e a costa reta permanecem. Nenhuma medição em telefone
físico foi feita. Seis conjuntos de trabalho, incluindo tentativas rejeitadas,
foram copiados ao acervo privado e 62 arquivos tiveram SHA-256 confrontado.

## 14/11/2026 — R15: ação contextual, ensino e correções de apoio

Codex integrou a base de encontros do Claude e os commits `5477b9a` e
`5ec789e` num worktree próprio, `codex/cafarnaum-interacoes-r15`. O chat
existente GTA JC recebeu o handoff, sem mudar o modelo. As responsabilidades
de main/HUD e módulos de jornada/layout foram separadas. O laboratório neural
R14 e a automação permanecem pausados por ordem de Alex.

E/toque agora despacha só a ação mostrada: missão, conversa opcional com Simão
ou ensino. Q/toque troca o alvo. A conversa usa a malha animada já aprovada,
é identificada como Narrativa do jogo e não avança missão. O retorno a
Cafarnaum leva a Ensinar; duas orações literais da BLIVRE precedem o destino
seguinte. A casa e o pátio são escolhas do jogo; as cenas ausentes ficam
declaradas. O fato de conclusão é salvo localmente sem alterar o save principal.

A revisão corrigiu eventos repetidos de Enter/Space, ações sob Créditos,
escrita sobre versão futura do registro do mundo e IDs como `__proto__`.
A QA no navegador encontrou também um erro real de câmera: andar para trás
recentrava a câmera em direção ao novo heading e curvava o percurso.
O recuo agora mantém o referencial. A revisão bíblica impediu um intervalo
contínuo falso sobre versos ausentes e estados Vivido sem layout seguro.

Cinco ilhas do GLB de pedras estavam em alturas locais diferentes; a cópia
runtime agora as apoia individualmente e consulta o terreno desenhado. A
rede aberta foi corrigida no pivô, mas reprovada em XZ: não há profundidade
segura em 12 m. Foi ocultada, sem falsificar transparência ou geometria.
A margem continua angular: grade de 12/16 m. Esse defeito está documentado
para uma revisão da malha costeira, junto da vegetação e do kit de casas.

Montaria: controlador lógico com velocidade 1,6×, reserva, varredura e saída
segura passou os testes. Não está no gameplay: pose do cavaleiro e ciclo
adequado do burro a 4 m/s precisam ser produzidos e revisados. Novos NPCs,
multidão e cenas adicionais também não foram apresentados como concluídos.

Build final desta rodada: **418 testes passaram**, typecheck e dois bundles
Vite concluídos. A primeira rodada de QA falhou por uma suposição do teste
sobre foco; a segunda expôs o recuo da câmera. Ambas foram preservadas.
Depois da correção, 28 verificações integradas passaram em 1280×800 e
390×844 por toque emulado: conversa, pausa, missões, ensino, recarga e
persistência. A referência bíblica recebeu a correção final em seguida;
a nova execução passou novamente 28/28, com fontes estáveis, zero erros
JS/HTTP e mais 9 verificações isoladas de entrada. Resultados finais e hashes
estão em `docs/evidence/r15-qa-summary.json`. As 32 capturas ficam localmente
em `shots/context-game-r15-release/`. A revisão independente não identificou
novos defeitos P0/P1/P2 no escopo integrado.

Uma travessia separada percorreu a rua de 58,6625 m por KeyW, com zero amostras
bloqueadas/câmera em prédio e zero erro JS. Houve alinhamento de câmera por
debug e entrada em exploração preparada; os testes de encontros usaram
teletransporte declarado. Isso não é prova de jogo integral manual ou Safari
físico. Versos de Marcos 1:21,22,29 conferidos contra o ZIP BLIVRE original.

IA local: Gemma 285/1000 tokens de entrada/saída; Qwen 177/311. Total medido
1.773 tokens, sem conversão fictícia em reais. A proposta Qwen de exigir
WebSockets/backend foi rejeitada. Nenhum gasto, download grande, geração
Tripo, nova voz ou retomada da automação R14. Não houve leitura de conversas
alheias nem publicação de credenciais.

Plano, evidências, rejeições e próximos critérios: `ENTREGA-INTERACOES-R15.md`.
Os horários dos arquivos e relatórios delimitam atividade observada; não
foram convertidos em horas humanas de desenvolvimento contínuo.

## 13/12/2026 · Cafarnaum R16 e Galileia R17

Na [vila](CAFARNAUM-VIVA-R16.md), aproximamos a câmera de quem trabalha. A padeira atende na feira, os vizinhos param para conversar e o jogador pode seguir de uma casa ao cais. Os pátios têm plantas, porta com dobradiça e utensílios. A mão acompanha o moinho. A cerâmica pode cair e se quebrar. Os moradores usam malhas articuladas com detalhe variável. As rotinas e as identidades foram distribuídas para o jogo.

O passo seguinte foi atravessar a antiga borda da vila. A [Galileia](GALILEIA-R17.md) acrescenta cinco povoados, estradas, plantações e portos no mesmo terreno. O recorte de 30,72 km de lado inclui terra e água. No Guia, a área e o comprimento dos caminhos são calculados a partir dos dados do nível. A mesma página separa o elenco regional das pessoas que estão sendo simuladas perto do jogador.

A primeira entrega testada no Windows foi o pão de Cafarnaum para Corazim. O trajeto guiado mede cerca de 3,71 km. Em outra viagem, a saída de Corazim ficou bloqueada por pedestres. O seguidor de estrada passou a verificar o espaço lateral, reduzir o ritmo e esperar quando não há passagem segura. Na repetição, a encomenda de água percorreu 6,46 km e chegou à oficina de Betsaida. A câmera próxima do comerciante foi ajustada porque a ânfora central de uma banca podia cobrir seu rosto.

O [ensaio de portas](PORTAS-DA-GALILEIA.md) percorre a entrada e a saída de cada casa sem moradores em volta. O [teste de viagem](VIAGEM-ACELERADA.md) mantém a circulação. No [teste da interface](VALIDACAO-REGIAO.md), a retomada preservou a posição, a reserva de pão, o destino e o saldo após o recarregamento. A [validação gráfica](DLSS5-STATUS.md) registra a diferença entre a execução WebGL no navegador e o módulo local experimental da edição instalada.

As capturas dos Reels foram montadas em dois vídeos verticais. O primeiro apresenta o mapa, a população e as atividades. O segundo acompanha a entrega de pão. A montagem foi editada para duração, com narração sintética e legendas em português do Brasil. Os vídeos, as gravações brutas, o módulo neural e os registros particulares do Windows ficam fora do repositório.

## 14/12/2026 · Fase do Templo, primeira versão jogável (Claude, ramo `claude/templo`)

Pedido de Alex em 13/12: construir a fase de Jesus virando as mesas no Templo. Em 14/12 ele autorizou o Claude a
construir, em vez de só coordenar o Codex. Base: `ab67fef` (R34). Só arquivos novos, mais uma dependência e uma
linha no script de build; nenhum arquivo do jogo da Galileia foi alterado.

O que existe: página própria `templo.html` com Mateus 21:12–13 em quatro missões (entrar, virar cinco mesas, virar
quatro cadeiras, dizer o que está escrito). As falas na tela são fragmentos literais da Bíblia Livre, extraídos por
`tools/build_templo.py` do mesmo arquivo conferido por SHA-256, e o teste recusa qualquer fala que não esteja no
versículo. As quantidades (5 mesas, 4 cadeiras, 40 moedas por mesa) são do jogo e o cartão final diz isso.

Mesas, cadeiras, bancos, gaiolas e 200 moedas são corpos rígidos (Rapier 0.21.0, Apache 2.0). A mesa gira sobre os
pés do lado oposto ao jogador e o dinheiro é lançado à frente dela. Quem está junto à peça se levanta e se afasta
antes de ela sair das mãos; ninguém é atingido, e o teste do episódio inteiro mede essa distância a cada passo.
Vendedores e compradores saem pelo portão leste; os dez peregrinos ficam. Não há açoite nem animais nesta versão.

Tentativas que falharam e ficaram registradas: corpos criados dormindo não fazem contato entre si no Rapier (as
moedas atravessavam a mesa); o primeiro impulso jogava a mesa no ar e ela caía sempre igual, com as moedas presas
embaixo; moedas em pé rolavam sem parar e passaram a deitar quando quase paradas; a pedra das texturas da vila é
escura para Jerusalém e foi só clareada por cor.

Verificação em 14/12, no PC (RTX 5060 Ti), navegador embutido, WebGPU: episódio jogado do início ao cartão final em
1280×800; viewport 390×844 e 375×812 com direcional e botão de ação por clique real; tecla W real move o herói. O
painel de pré-visualização entrega poucos quadros por segundo à página, então FPS em tela não foi medido; o custo
por quadro, desenhando 240 quadros seguidos e esperando a GPU, foi 1,62 ms parado e 1,71 ms durante a queda de uma
mesa em 1280×800. `tsc` passa; os 5 testes novos passam; na suíte inteira, 1397 passam e 1 falha
(`galilee-field`, quebra de linha CRLF do checkout no Windows, sem relação com esta fase). Pacote da página:
5,31 MB (1,95 MB gzip), dos quais a maior parte é o Rapier com o WASM embutido.

Limites: viewport móvel no PC não é celular físico; o módulo neural (DLSS 5 experimental) não foi testado nesta
página; fora do portão só há piso até o horizonte; todas as mesas terminam de pernas para o ar; o herói continua só
com o clipe `walk`, e o gesto de virar a mesa é uma camada de juntas calculada.

Esforço desta sessão Claude (leitura do próprio registro local, sem adaptador no coletor): início 14/12 00:03 UTC,
última leitura 09:31 UTC, sem atividade entre 00:45 e 08:50 UTC (cerca de 1 h 24 min com atividade registrada); 230 respostas do modelo
`claude-fable-5-2`; tokens de entrada 469, saída 315.195, criação de cache 2.169.399, leitura de cache 62.326.199.
Inclui a coordenação do Codex na noite de 13/12. Nenhum valor em dinheiro foi calculado.

### 14/12/2026 · Passagem da fase do Templo para o Codex

Alex não conseguiu abrir o PR pelo navegador (o `gh` deste PC não está autenticado) e pediu que o Codex assuma e
termine. O ramo `claude/templo` foi enviado ao GitHub e ganhou `docs/HANDOFF-TEMPLO-CODEX.md`, com o que existe, o
que foi verificado, o que falta em ordem e o texto do PR. Nenhum código da fase mudou nesta entrada. O PR ainda não
existe; a junção com `e4b6ee3` (que altera `src/animated-actor.ts`) continua sem teste.

### 14/12/2026 · Integração do Templo no PR #16

O rascunho liga `claude/templo` a `codex/cafarnaum-vila-viva-r16`. Após juntar a R34A (`e4b6ee3`), passaram
o TypeScript, os 1.427 testes, a compilação e a passagem em WebKit até o cartão final. A primeira verificação
usou toque simulado e aproximação instrumentada dos móveis. Não equivale a um aparelho de mão físico.

O navegador carrega a física apenas no Templo. Vite emite o WebAssembly do Rapier 0.21.0 em arquivo separado.
O teste de integridade compara o binário com o pacote de testes de Node. No ensaio com WebKit o JavaScript do
episódio caiu de 5,31 MB para 979 kB, mais 293 kB do motor e 3,08 MB de WASM. O executável admite as duas
páginas da origem local. A verificação dos hashes de terreno aceita o fim de linha de checkouts Windows.

### 14/12/2026 · Do lago ao pátio de Jerusalém

A R35A de Cafarnaum foi reunida ao ramo do Templo. A entrada pedida por Alex está na lista **Episódios**.
Também há acesso pelo Guia do mapa e pela ordem de leitura da Bíblia, logo após a entrada em Jerusalém.
A Galileia e a Judeia são regiões distintas. A viagem registra a conclusão de Mateus 21 em separado e mantém
a campanha e o ponto de retorno seguro da Galileia. Sair antes do fim recomeça apenas a passagem do Templo.
Escolher o Templo antes do carregamento da vila cancela os recursos pendentes. A volta pelo histórico
reconcilia o perfil salvo. O Rapier continua fora da abertura da Galileia.

A foto de teste mostrava o personagem num piso vazio a perder de vista. Agora o vestíbulo sul termina
num parapeito com vista de Jerusalém. As laterais têm muretas e o caminho de volta passa por um portão de
madeira a leste. As duas folhas abrem para os moradores. Atravessar nessa hora oferece a viagem ao jogador,
que pode recusar e continuar. E também oferece a viagem com as folhas fechadas. A câmera recolhe perto dos
batentes e colunas. A passada acompanha o deslocamento real. F ou a seta do objetivo orientam a vista.
O menu de viagem funciona com toque, teclado e controle. No Windows, a altura de imagem e a projeção
ultrawide são as mesmas nas duas páginas. A opção local de processamento neural é experimental.

O cenário é interpretação artística. As casas escalonadas, pérgolas, terraços, colinas e galerias externas
compõem a vista e ficam fora da área caminhável. Usamos o atlas vegetal e as malhas de oliveira já presentes
na Galileia. A pedra, o piso e as juntas têm material próprio gerado por `tools/build_templo_stone.mjs`.
Peregrinos adultos passeiam em dois circuitos fora do pátio. O elenco do episódio conserva as rotas da
missão. Há sombras de contato nos pés dos personagens. O gesto sobre o rig traz as mãos à borda da peça
com os pés apoiados. O ponto de pega afeta a rotação e permite queda lateral ou completa. O toque do
móvel e as moedas continuam sem atingir pessoas. As falas vêm do texto de Bíblia Livre original.

O ensaio de limites cobriu 32 rumos em quatro cadências, 1.584 órbitas de câmera e 15 posições de espera
na saída. `tools/check_temple_travel.mjs` confere a navegação, as margens da tela e o perfil salvo em
WebKit ou Chromium. `tools/check_temple_walk.mjs` usa eventos de teclado e mouse, sem teletransporte,
até a conclusão e o regresso à lista. Os testes de dimensão ou de toque simulados não comprovam desempenho
em celular físico. Em teste separado, a travessia de barco na Galileia preserva a ação de retorno em água
profunda quando ela está ativa. Mergulhar continua disponível pela troca de ação.

### 14/12/2026 · Perfil da imagem ao trocar de região

A primeira execução da R35T no PC revelou uma diferença entre o executável e a página. O WebView2 abria o
Templo em WebGPU com a proporção correta, mas a página não reconhecia a janela instalada e perdia o perfil
de imagem e a resolução selecionada. A lista das duas páginas locais agora coincide nos dois lados. O teste
cobre a ida ao Templo, páginas desconhecidas, janela incorporada, protocolos e origens diferentes.

### 14/12/2026 · A volta pelo portão leste

Na R35T, o teste no aplicativo do Windows percorreu 120,63 m com teclado e mouse em WebGPU,
3440 × 1369, da entrada ao cartão final e de volta à lista. As cinco mesas caíram em duas
posições, três a 86,43° e duas a 179,98°. A projeção manteve 52° na vertical na Galileia e
no Templo. O modo nativo e o processamento de imagem local experimental foram testados em uma
RTX 5060 Ti. Isso não mede FPS em tela nem comprova suporte a um produto DLSS da NVIDIA.

O retorno à Galileia ainda exigia que o jogador escolhesse outra vez entre a campanha e a
exploração. Quem usa Mapa → Guia → Viajar a Jerusalém ou abre a passagem pela Bíblia agora pode
voltar pelo portão leste ou pelo menu diretamente ao modo de onde saiu. O sinal de viagem dura
uma navegação por trecho, fica na aba e identifica o perfil e o modo. A posição vem sempre dos
pontos seguros da Galileia. Outra instalação, outro perfil, uma visita pela lista de episódios,
uma nova abertura normal ou a falta de um ponto válido mantêm a escolha na tela inicial.

O teste `tools/check_temple_roundtrip.mjs` abre a Galileia, anda, viaja pelo mapa, confirma o
regresso e compara as coordenadas sem definir a posição ou editar o progresso. No WebKit,
algumas filas de personagens ainda pediam texturas ou malhas na saída. A troca interrompe os
downloads opcionais antes da navegação. O programa não pede confirmação ao fechar uma página.

### 14/12/2026 · Templo servido dentro de uma pasta

Ao abrir a prévia pelo botão de jogar, o pátio carregava, mas a folha de estilos pedia três
fontes na raiz do servidor e o ícone também retornava 404. O Windows e a hospedagem na raiz
já encontravam os arquivos. Nas duas compilações secundárias, o Vite agora usa o diretório
público para resolver os endereços e pula somente a cópia repetida. A Galileia continua
responsável pela primeira cópia. O teste de viagem carrega as três fontes de fato e verifica
o caminho do ícone. O teste de retorno ganhou a opção `--bible` para viajar pela própria Bíblia.

### 14/12/2026 · A leitura ao regressar de Jerusalém

Ao testar a viagem pela Bíblia, voltamos à posição certa em Cafarnaum e vimos outra vez
“Abra a Bíblia” para Marcos 1:16. A viagem na mesma aba agora lembra o passo lido. Só o
reaproveita ao retomar a mesma missão do mesmo perfil. Viajar pelo mapa antes de ler a
passagem mantém o pedido de leitura. O dado desaparece na chegada, sem mudar o formato
dos arquivos de progresso. O teste confere a instrução da missão e as coordenadas.

### 14/12/2026 · Contato e equilíbrio em Cafarnaum

À saída da praia, no encontro com Simão, reproduzimos um bloqueio da caminhada.
O navegador do personagem aceitava uma posição da margem que o recuo recusava
por usar outra amostra do relevo. Os dois agora validam o mesmo trecho. Na janela
instalada, após a chamada, Simão abriu passagem e retomou o caminho. As falas de
convivência aparecem com a indicação de narrativa do jogo.

A Galileia abre seu mundo Rapier quando começa a partida. O motor vem do mesmo
módulo usado em Jerusalém. No cais, na vila e na feira é possível empurrar
objetos soltos e carregar os leves. O pano cede ao toque. No barco o jogador
pode sair do leme e mudar de bordo. O casco responde à mudança de peso e ao salto.

O teste nas portas mostrou que a suavização da câmera escondia a altura dos
degraus. O pé agora lê a aresta real e a câmera mantém o percurso suave.
O salto entre terraços conserva a velocidade de saída. Os testes cobrem também
a passagem do objeto pelo limite de simulação e a retomada depois de uma viagem.
O [guia da R36](FISICA-R36.md) traz os controles e os limites desta versão.

### 22/12/2026 · Primeira fatia nativa para iPhone

Alex pediu o jogo em Swift, com o melhor gráfico possível no iPhone. A pasta `ios/` nasceu na branch
`claude/ios-nativo-swift-250a68`, a partir de `claude/motor-jogabilidade-r43`, sem mudar nada em `src/`.
O [plano](../ios/PLANO.md) escolhe Metal direto com MetalFX e o porte da nossa própria colisão. O
[mapa](../ios/MAPA-MODULOS.md) dá destino aos 400 módulos e falha quando um novo fica de fora.

A lógica virou um pacote sem dependência da Apple. Um script no Node 24 executa os módulos originais e grava 434
casas, 8 trechos de rota, 400 colisões e 1.050 amostras de caminhada. Os 78 testes em Swift passaram neste PC, com o
Swift 6.4.4 oficial no WSL, e no macOS do GitHub, onde o teste do herói é pulado porque a malha é privada. Para saber
se a comparação acusa mesmo um desvio, mudamos a gravidade em 0,0001 e uma semente: 15.491 comparações falharam.

O app desenha relevo, casas, portas, céu e lago, com sombra do sol, toque, câmera, missões e gravação do progresso.
Compilou para iPhone, sem assinatura, e para o simulador ([execução](https://github.com/alexpiraginet-bot/-grand-testament-adventure/actions/runs/51042042785),
commit `a82d680`). Dois testes de toque passaram no simulador: segurar o analógico leva o jogador na direção da praia, e
a falta da malha mostra o erro com "Tentar novamente", sem outro corpo no lugar. As fotos mostram o cenário **sem o
herói**, com aviso na tela. O herói real foi conferido à parte, num desenho em CPU com as mesmas malhas e matrizes.

Tentativas e correções:

- O leitor do herói aceitava só trilhas lineares. O arquivo verdadeiro também usa trilhas em degrau, e o teste com
  ele mostrou o erro antes de qualquer tela.
- A primeira compilação no macOS parou porque o MetalKit traz outras funções `dot` e `cross`.
- O teste de toque falhou sem mensagem com a assinatura do simulador desligada. Com a assinatura local, passou.
- O Xcode por MCP não serve no Windows: ele conversa com um Xcode no mesmo Mac. Por isso o compilador ficou no WSL.
- Uma revisão do renderizador por modelo local apontou três erros que não existiam. Nada foi mudado por ela.

Limites: nenhum iPhone físico foi usado. FPS, calor, memória e MetalFX continuam **sem medição**, e os níveis de
qualidade são pontos de partida. Faltam pessoas, nado visível, apoio do pé nos degraus, interiores mobiliados e som.
Uso de tokens e horas desta sessão: **sem medição**, porque o coletor ainda não lê sessões do Claude.

### 22/12/2026 · iPhone: da primeira fatia à vila jogável

Alex cobrou o jogo inteiro no simulador, não só a primeira fatia. O porte segue por partes na mesma branch.
Os módulos originais de cena agora rodam no Node e gravam a vila pronta (`cenario.bin`, 31 MB, fora do Git), que o
app desenha em Metal. Entraram, nesta ordem:

- vila completa, relva, água com reflexo da margem, moradores com conversas e passagem (`b29fb02` a `7eda93e`);
- objetos soltos com o Jolt 5.7.0, comparado com o Rapier do original (`0d8b70a`, `bb489e6`);
- moer, assar, comprar, descansar, acender lamparinas, pôr do sol e noite (`14961a4`, `f243340`);
- sons, história depois do barco, Bíblia, mapa, ofícios e créditos (`7012292`, `715786f`);
- rede de pesca e vasos de barro que quebram (`a951c14`);
- barco a remo de Cafarnaum e a frota no lago (`3ac4154`, `036a102`);
- busca de caminho a pé (`0111179`), bancos, pedrinhas que quicam e espuma do nado (nesta entrada).

Como foi verificado: 179 testes em 30 classes passaram no WSL. Eles comparam o Swift com números gravados dos módulos
originais, entre eles a espuma de 1.500 quadros de caminhada, nado, mergulho e pedrinha. No macOS do GitHub, a
[execução do commit `dec8ab3`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/actions/workflows/ios.yml)
passou nos 166 testes daquele momento e nos 3 de toque no simulador, e compilou o app para iPhone. Barco, bancos,
pedrinhas e espuma ainda **não foram vistos em Metal**: só os shaders e a tipagem foram conferidos neste PC.

Tentativas e correções:

- As primeiras fotos da vila saíram embaralhadas: o simulador não soma o vértice inicial de cada peça. O shader passou
  a ler esse número da própria peça.
- Jarros e cestos sumiam bem na frente do jogador, porque a distância mínima valia mesmo sem uma versão mais detalhada.
- A execução de `dec8ab3` terminou com falha em um passo: a conferência dos objetos precisa do Rapier, que é dependência
  de desenvolvimento e não era instalado no Mac. A instalação foi corrigida e aguarda a próxima execução.
- O teste da espuma acusou desvio de 1,6 mm. Era o arredondamento do passo de tempo na gravação, não o porte.
- A cor do lago ao longe era a do céu em qualquer hora. Agora usa a tinta de manhã, pôr do sol e noite do original.

Limites: herói ausente das fotos, porque a malha é privada. FPS, calor, memória e MetalFX em iPhone físico, horas e
tokens desta sessão: **sem medição**. Faltam as partes listadas em [`ios/README.md`](../ios/README.md).

### 22/12/2026 · iPhone: pescadores, o cesto e todos os barcos do lago

A [execução do commit `0d99702`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/actions/runs/51113902335)
terminou com sucesso no macOS do GitHub: 179 testes do pacote, com 1 pulado (o do herói privado) e nenhuma falha, mais 3
de toque no simulador, e o app compilado para iPhone. As fotos em Metal mostram o barco de pesca, os cais, a pedrinha e
o pôr do sol. O defeito visto nelas foi o nome da ação que saía do botão redondo; agora ele ocupa duas linhas.

Entraram depois disso:

- os sete pescadores a bordo, que puxam a linha, olham e respondem, e o cesto de junco que um deles perdeu (`e8a7488`);
- a pilotagem dos outros barcos: três do primeiro cais, oito livres e os sete dos pescadores, por empréstimo (`a935c9c`);
- o que se vê e se segura neles, e a ligação com o jogo (nesta entrada): prancha, cordas que descem para embarcar,
  varejão, remos, cana do leme, escota, esteira na água, sons de batida, avisos do painel e barcos marcáveis no mapa.

Como foi verificado: 188 testes em 34 classes passaram no WSL. Um passeio de 12,4 minutos por seis barcos, executado nos
módulos originais, confere no Swift quadro a quadro com folga de 1 cm, incluindo mãos, pás dos remos, leme e varejão.
Dois testes jogam com analógico e botões: tirar o barco Enseada do cais e amarrá-lo de novo, e pedir, usar e devolver o
leme de um pescador. A prancha, as cordas e os remos foram vistos num desenho de CPU, **ainda não em Metal**.

Tentativas e correções:

- O barco 13 se afastava do original depois de 75 s. Quadro a quadro, as duas versões são iguais até ali. O contato é
  achado por divisões ao meio, e um arredondamento o deixa 3 mm para o outro lado; raspar no obstáculo amplia isso.
  O roteiro passou a raspar menos, e só esse barco tem folga de 5 cm.
- No primeiro teste jogado, o barco não andava: a proa sai do canal virada para a praia. O roteiro agora rema de ré.

Limites: o barco de Zebedeu e as redes da história usam malhas privadas e ainda não aparecem no app. FPS, calor, memória e
MetalFX em iPhone físico, horas e tokens desta sessão: **sem medição**.

### 22/12/2026 · iPhone: o mundo no nível do vídeo de referência

Alex definiu o vídeo "Pescadores de gente" como piso de jogabilidade, gráfico e mapa, e pediu o mundo inteiro cheio e com boa
física. Plano em [`ios/ARQUITETURA.md`](../ios/ARQUITETURA.md); fontes históricas em [`ios/REFERENCIAS.md`](../ios/REFERENCIAS.md).

O que entrou, do commit `2ece9a2` ao desta entrada:

- **Episódio:** rede lançada, Simão e André correm da água, o barco de Zebedeu, e os quatro seguem Jesus.
- **Corpo de Jesus:** malha nova escolhida por Alex (Rodin 2.5, a partir de referências próprias, sem rosto de pessoa real), sempre
  em postura de comando. O volume estranho do quadril vinha do cinto e do manto soldados ao corpo; foram separados.
- **Movimento com peso:** arranque, freada, curva e apoio. A primeira versão inclinava demais na curva fechada; o limite lateral
  caiu para 60% do frontal.
- **Mundo:** casas de pedra irregular, praças, portão de Tiberíades, sinagoga de Magdala, feira, praia e estradas cheias por regra.
- **Primavera:** relva e anêmonas crescem na placa de vídeo, só onde a câmera vê. Antes, a planície parecia um deserto e a praia tinha
  cem metros, porque a areia dependia só da altura. Agora depende da distância até a água.
- **Som:** 76 tomadas novas calculadas pelo Earshot. Nenhum passo se repete em seguida, e a relva soa como relva.
- **Filme de lançamento:** plano em [`ios/LANCAMENTO.md`](../ios/LANCAMENTO.md).

Como foi verificado: 361 testes em 64 classes no WSL, com as malhas privadas; tipos do app conferidos contra versões simples das
bibliotecas da Apple; fotos de antes e depois na prévia do PC (`ios/tools/previa`). **O Mac ainda não compilou estes commits.**

Tentativas rejeitadas: relva fina e escura demais; flores que pareciam papel; ondas do lago com azulejos vistos do alto; a primeira
filmagem, lenta demais: calculava relva fora do quadro e tinha processos demais disputando o processador.

Limites: ninguém ouviu os sons novos ainda, só o nível foi medido. As aldeias da região seguem fileiras retas, herdadas da web,
e as fontes dizem que não havia traçado em grade. FPS, calor, memória e MetalFX em iPhone físico, horas e tokens: **sem medição**.

### 23/12/2026 · iPhone: cada cidade do lago com o que é seu

As fotos de referência (duas por lugar, Nano Banana 3 e GPT Image 2.6) viraram obra no mapa. Antes, as cinco cidades tinham as
mesmas casas e mudava só o terreno.

- **Magdala:** cais de pedra de 30 m com degraus, amarras, sacos, talhas e cestos, e uma torre no fim. Anda-se da praia até a borda.
- **Betsaida:** juncos em manchas, da areia úmida até a água na altura do joelho.
- **Corazim:** muros baixos que seguem a encosta, um acima do outro, e trigo.
- **Genesaré:** 16 hortas em leiras e 10 parreirais em estacas.
- **Tiberíades:** duas paredes em obra, com andaime, pedras cortadas e guindaste de madeira.
- **Cafarnaum:** 51 escadas de pedra para os terraços, que se sobem com o passo comum; molhes de basalto; pedras da oficina no lugar
  das bolas facetadas da praia antiga; folhas de um verde mais seco.
- **Tela:** letras pequenas com um véu escuro atrás, e nomes do mapa que não se cobrem mais.

- **Gente trabalhando:** 78 pessoas em capina, ceifa, parreiras, obras, tanques e varais de rede, e um grupo no cais. Curvam-se com os
  pés parados e as mãos na planta, passam à seguinte e se levantam para responder a quem as cumprimenta.

- **Roupas da rua:** metade das figuras saía quase preta, porque a textura já era escura e a tinta só multiplicava. Agora a textura dá
  as dobras e a cor vem de uma paleta de lã e linho (crua, garança, pastel, nogueira), com cinto de couro, barra e véu separados pela cor
  original, e duas listras verticais em parte das túnicas. `ios/tools/oficina/roupas.py` mede a cor de cada textura.

- **Ferramentas:** foice na ceifa e nas parreiras, enxada nas hortas, maço nas obras. A mão fecha no cabo, o golpe sobe devagar e desce
  rápido, e o som sai do lugar de cada um na hora da batida, até 26 m. Quem corta pedra agora é homem e está ao alcance da pedra.
- **Trigo e junco:** as espigas eram lâminas lisas de perto; ganharam duas fileiras de grãos e ponta fina.
- **Lago visto do alto:** o ladrilho das ondas aparecia como uma grade, com riscos retos até o horizonte. As fileiras agora se curvam e
  uma segunda camada, maior e girada, entra em manchas. São mais duas leituras de textura por ponto da água.

- **Mais perto do vídeo de referência:** cinco momentos do vídeo foram postos ao lado do jogo e medidos em luz e cor. O nosso era mais claro,
  mais amarelo e com céu demais. A imagem final ganhou uma revelação de filme (meios-tons mais escuros, sombra sem marrom, tintas mais
  contidas); a câmera ficou mais alta e mais próxima, de modo que quem está à frente aparece acima da cabeça de Jesus; e os seixos vão até a água.
- **Noite:** as ruas eram quase pretas. Agora há lua cheia, com sombra, e as cores se apagam como para o olho no escuro, menos as da chama.
  A noite do original continua no código para os testes de comparação.
- **Discípulos em quarto pequeno:** ao retomar a missão num quarto apertado, André aparecia dentro de Jesus e não saía. Agora cada um procura
  lugar livre ao lado dele. O teste passa por até catorze casas perto do lago.

As plantas são só lugares: a placa de vídeo faz crescer as folhas, com menos folhas e menos pés à distância.

Como foi verificado: testes no WSL; tipos e sombreadores do app conferidos no PC; fotos de antes e depois com a mesma câmera, feitas
por duas montagens da prévia lado a lado. No Mac do GitHub, o commit `6fe6f40` passou inteiro: 365 testes, app compilado e os três
testes de toque no simulador. O commit `a5cd596`, com as cidades,
as pessoas trabalhando, o véu das letras e os nomes do mapa, também passou inteiro: 371 testes, 16 pulados, nenhuma falha. O commit
`48474b9`, com as cores das roupas, também: 372 testes, 16 pulados, nenhuma falha, e as fotos do simulador mostram as cores novas.
O commit `806a8e7`, com ferramentas, espigas e água, também: 375 testes, 16 pulados, nenhuma falha, e a foto do simulador mostra o cais de
Magdala com sua gente. O commit
`a4efc25`, com a cor de filme, a noite, os seixos e a câmera nova, também: 376 testes, 17 pulados, nenhuma falha. As fotos do simulador
mostram a cor nova de dia; a noite e os seixos não foram fotografados lá.

**O pulo:** o original sobe 0,90 m sob 12,9 m/s². O herói com peso agora sobe 0,50 m parado e 0,58 m correndo, sob 9,81 m/s². Com isso, pedras
de 55 e 60 cm ficavam altas demais para o pulo e baixas demais para as mãos; ele agora começa a escalar em 44 cm. Um teste sobe em pedras
de 20 cm a 1,50 m, de 5 em 5, e falha sem esse ajuste. O salto do barco, a corrida entre telhados e a passagem sobre o muro seguem como no original.

**Luz devolvida pelo chão:** quem está no contraluz recebe a claridade da areia no lado da sombra, e o rosto volta a ser lido.

O Mac recusou o commit `3c2b5b1`: uma linha de `Works.swift` era lenta demais para o compilador da Apple, embora passasse no PC. As
expressões foram divididas, e o medidor local agora procura a partir de 22 ms nos arquivos novos.

Tentativas rejeitadas: espigas em triângulo, que pareciam pontas de flecha; trigo em todos os degraus de Corazim, que escondia os muros; trigo claro demais; hortas pequenas que sumiam
no capim. O passeio de jumento falhou com as escadas novas porque o teste ia reto contra as pessoas; o teste agora desvia, como um jogador.

Também rejeitados: revelação que deixava o casco e a túnica de Simão sem detalhe nenhum; noite com o azul da água e o verde do campo vivos
demais; e bancas na praça de partida, que é a saída do burro e das galinhas. A lua quase apagou as candeias, porque o brilho delas vinha da
claridade; um teste acusou, e agora vem da hora.

Também rejeitados: enxada que subia até o rosto; dedos esticados, porque em oito das dez figuras a junta do polegar move outros dedos;
maço que batia no ar, a meio metro da pedra.

**Filme de lançamento, versão deitada (16:9, 60 s):** 23 tomadas da prévia deste PC, com as cidades e as roupas novas. Duas tomadas saíram com
Tiago todo verde, porque sete filmagens ao mesmo tempo leram uma imagem pela metade e guardaram a cópia ruim. O leitor agora confere o tamanho,
e as duas foram refeitas. Os letreiros que cobriam o rosto de Jesus foram para o lado. Ninguém ouviu a trilha ainda. Nada foi publicado.

Limites: em iPhone físico, FPS, calor e memória: **sem medição**.
Horas e tokens: **sem medição**.

## 23/12/2026 · iPhone em Swift: corpo novo e passagem na rua (Claude, ramo `claude/ios-nativo-swift-250a68`)

- **Corpo de Jesus:** Alex estranhou o volume do quadril. A causa era o pano: a túnica e o manto eram cadeias soltas que se cruzavam e
  estufavam ali. O pano agora é uma folha só, com as cadeias ligadas entre si, e o corpo foi refeito a partir do modelo que Alex aprovou.
  Medido no PC: parado, a folga maior é de 2,3 cm; em 3.536 amostras a 1,4 e a 4,6 m/s, a perna não saiu da túnica; 0,27 ms por quadro.
  A malha é privada: o repositório guarda só o tamanho e o resumo SHA-256 em `ios/Dados/corpos.json`.
- **Ninguém o prende contra a parede:** andando contra alguém entre a pessoa e um muro, ele ficava parado. Agora a pessoa cede: vai para o
  lado ou, sem espaço, anda à frente até achar lugar. O teste novo falha quando essa regra é desligada.

O commit anterior, `1966c5f`, passou inteiro no Mac do GitHub: 378 testes, 17 pulados por falta das malhas, nenhuma falha.
Defeitos ainda visíveis no corpo: um entalhe escuro na borda do manto atrás do braço esquerdo, pano amassado sob essa axila, manga
esquerda esticada com o braço todo erguido, e a ponta da frente do manto que voa demais na corrida.

Em iPhone físico, FPS, calor e memória: **sem medição**. Horas e tokens: **sem medição**.

## 23/12/2026 · iPhone em Swift: tempo, vento e coisas que quebram; preparo para o TestFlight (Claude, ramo `claude/ios-nativo-swift-250a68`)

- **Um só ar para tudo:** tempo bom, vento, nublado, chuva e temporal. O mesmo valor de vento dobra as plantas, empurra os toldos e a roupa de
  Jesus, levanta o lago, enche as velas, arrasta o que é leve e dá o volume do som. O tempo muda sozinho, nunca durante uma fala, e os cinco
  primeiros minutos são sempre de tempo bom. Em Ajustes, o jogador pode fixar o tempo.
- **Panos das ruas:** eram peças paradas; o original os mexia e o app não. Agora pendem da corda e o vento os empurra contra o peso do tecido.
- **Chuva:** gotas com lugar no mundo, respingos, chão molhado, poças com céu refletido e telhado que protege dentro das casas. No temporal há
  clarões suaves dentro das nuvens, com 16 s ou mais entre um e outro, e o trovão chega depois, pela distância. Quem anda na rua aperta o passo.
- **Coisas que quebram:** jarros e ânforas partem quando a pancada passa do limite. Empurrada ao andar, a ânfora só balança; na corrida, cai
  e rola; a 4,6 m/s ou mais, quebra. Os cacos caem com peso, a água escorre, e um vaso novo aparece ali quando ele já está longe.
- **Som:** vento, chuva, chuva no telhado e trovão são calculados no próprio app, sem gravação de terceiros. Ninguém os ouviu ainda; os testes
  medem emenda, volume e corte.

Tentativas rejeitadas: ordem trocada de três campos entre o Swift e a placa de vídeo, que embaralhou as cores; chuva que continuava com o céu já
aberto; riscos de chuva longos e grossos, que pareciam arranhões; anéis de gota grandes demais; ânfora que tombava com um esbarrão; capim e terra molhados que brilhavam como neve; noite de temporal em que não se via a rua.

Defeito achado e ainda aberto: quando ele bate correndo numa parede e para de uma vez, a túnica infla até a cintura.

### Para o TestFlight

1. **Commit estável anterior:** `d9d98a3`. No Mac do GitHub: 391 testes, 20 pulados por falta das malhas, nenhuma falha; app de iPhone
   compilado sem assinatura, com 155 MB sem o herói; os três testes de toque no simulador passaram.
   **Commit desta entrada:** `c4f88b9`. No Mac do GitHub: 403 testes, 20 pulados, nenhuma falha; app de iPhone com 155 MB sem o herói, com ícone,
   privacidade e criptografia conferidos; testes no simulador aprovados
   ([execução](https://github.com/alexpiraginet-bot/-grand-testament-adventure/actions/runs/51304890234)).
2. **O que um build assinado pede:**

| Item | Estado |
| --- | --- |
| Identificador | `app.grandtestament.adventure` no projeto; falta registrar na conta de Alex |
| Ícone | feito: 1024×1024, sem transparência nem cantos, a partir de `public/images/lago.svg` |
| Versão | 0.1.0 (1); cada envio pede um número de build maior |
| Manifesto de privacidade | feito: sem rastreio, sem coleta, `UserDefaults` com o motivo CA92.1 |
| Textos de permissão | nenhum: o app não usa câmera, microfone, localização, fotos, movimento nem rede |
| Criptografia | declarado que não usa a que exige licença; só confere os próprios arquivos com SHA-256 |
| Equipe da Apple | falta. Fica em `ios/Equipe.xcconfig`, que o Git ignora; nunca no projeto público |
| Conta, certificado e ficha no App Store Connect | faltam; são de Alex |
| Aparelho físico | falta: o app nunca rodou num iPhone, e o Mac nunca compilou com as malhas privadas |

3. **Arquivos privados que o build precisa** (em `ios/PrivateAssets`, fora do Git; bytes):

| Arquivo | Bytes | Arquivo | Bytes |
| --- | ---: | --- | ---: |
| `jesus-4096.glb` | 8.492.848 | `tiago-fina.glb` | 2.382.256 |
| `jesus.glb` | 4.934.568 | `tiago-leve.glb` | 1.359.768 |
| `jesus-medio.glb` | 3.647.452 | `joao-fina.glb` | 2.647.756 |
| `simao-fina.glb` | 1.763.628 | `joao-leve.glb` | 1.413.640 |
| `simao-leve.glb` | 924.912 | `jumento-1024.glb` | 1.807.872 |
| `andre-fina.glb` | 2.446.936 | `jumento-512.glb` | 1.095.040 |
| `andre-leve.glb` | 1.369.040 | `galinha-1024.glb` | 1.250.520 |
| | | `galinha-512.glb` | 687.972 |

   Também fora do Git, mas refeitos no Mac pelos scripts `assar-*.mjs`: `cenario.bin` (12.078.114), `galileia.bin` (16.020.890) e `templo.bin` (975.875).

O material de trabalho da oficina (4 GB) saiu de `PrivateAssets`, que entra inteira no app; `gerar-projeto.mjs` agora recusa qualquer arquivo fora
das listas. O Mac do GitHub confere ícone, manifesto e criptografia dentro do app pronto. Nada foi enviado à Apple.

**Itens que podiam esperar a App Store, feitos no commit seguinte:**

- **Textos provisórios:** saíram da tela. O texto portado do original continua igual, porque os testes o comparam; `PlayerText.swift` troca as
  frases na hora de mostrar, e um teste falha se o original ganhar outra frase do tipo.
- **Privacidade em Ajustes:** diz que o jogo não coleta dados, não usa a internet e guarda o progresso no aparelho e no backup do iPhone, se houver.
  Conferido no código: não há rede, câmera, localização nem rastreio. Falta o endereço público da política, que o App Store Connect pede.
- **Configuração `Loja`:** igual à Release, mas ignora os argumentos `-diagnostico-*`, `-medir` e `-qualidade`. *Product › Archive* usa essa
  configuração, e o Mac do GitHub passa a compilar o app de iPhone com ela.

Em iPhone físico, FPS, calor e memória: **sem medição**. Horas e tokens: **sem medição**.

## 23/12/2026 · iPhone em Swift: revisão do tempo e da loja, pele do povo e poeira (Claude, ramo `claude/ios-nativo-swift-250a68`)

Quatro revisores leram o código do tempo, do desenho, do som e da loja, e outros quatro tentaram refutar cada achado. De 24 achados, 22 se confirmaram;
dois deles repetiam outro, visto por dois revisores. Corrigidos nesta rodada:

- **Jarro de água das casas:** solto, ele deixava para trás o bloco invisível da casa. Bastava andar contra ele para o jarro sair 58 cm do lugar e
  uma parede invisível ficar ali. Agora os dois são um só: andando, ele fica; na corrida, cai, quebra e o caminho abre. Sem o jarro, a casa não
  oferece "Encher cantil". Sem a correção, o teste novo falha nas 14 casas experimentadas.
- **Cacos:** só descansam sobre algo. Antes podiam parar no ar a até 30 cm da borda de uma mesa, ou atravessar as tábuas do píer.
- **Tempo:** muda também na visita livre e depois da última missão. Jogo recomeçado abre com tempo bom.
- **Som:** nenhum trovão se perde quando os quadros variam de duração; a troca de volta da chuva não abaixa mais o volume; durante uma ligação
  nada se acumula para tocar depois. No pátio a chuva soa como fora de casa.
- **Chuva em casa:** cai no pátio e no terraço, que são abertos. Só os quartos e a varanda têm teto, e o que está neles fica seco.
- **Panos na corda:** a luz acompanhava o lado errado do pano inclinado, e as pontas saíam até 5,6 cm da corda.
- **Loja:** arquivar o app agora falha se faltar um modelo privado ou se ele não for o registrado. Conferido neste PC com o mesmo script em quatro
  casos; no Xcode, ainda não. A mensagem de erro não manda mais reinstalar, o que apagaria o progresso. O episódio diz onde termina.
  A chave do cache no GitHub inclui a pasta da oficina, e o `.DS_Store` do Finder não trava mais o gerador.

Fica aberto: o link da política de privacidade dentro do app, que depende do endereço público.

- **Pele do povo:** braços e pernas eram de duas a cinco vezes mais escuros que o rosto em quase todas as figuras. A diferença foi medida em cada
  uma (`ios/tools/oficina/pele.py`) e corrigida. Cada pessoa tem ainda um tom de pele próprio, e cerca de uma em quatro tem cabelo grisalho.
- **Vento na rua:** a roupa do povo mexe, e a terra seca levanta uma poeira baixa e discreta.
- **Prévia deste PC:** fechava ao abrir, porque reservava menos espaço por vértice do que o desenho das pessoas passou a usar. Era defeito da
  ferramenta, não do jogo; agora ela recusa a compilação nesse caso.

Tentativas rejeitadas: poeira que só nascia no meio exato do caminho e não se via; véu amarelo, que de longe parecia cabelo loiro.

Visto e ainda aberto: furos escuros no cabelo branco do ancião; rolo da esteira que parece um tronco; poças da rua com cara de mancha chapada.

Evidências locais: `shots/ios-2026-12-23/` (`pele-antes-e-agora.jpg`, `jarro-quebra.jpg`, `chuva-na-casa.jpg`). Em iPhone físico: **sem medição**.
Horas e tokens: **sem medição**.

## 23/12/2026 · iPhone em Swift: túnica na parada e doze personagens novos (Claude, ramo `claude/ios-nativo-swift-250a68`)

- **Túnica e manto:** ao bater numa parede na corrida, ou parar de repente, o pano inflava. Agora ele sente no máximo 10 m/s² e 4,5 rad/s do quadril.
  Medido nos testes: na batida em um único passo, a ponta do manto sobe até 87 cm (eram 126) e a saia abre 53 cm (eram 63); na parada em 0,1 s,
  82 cm (eram 118); na meia-volta em um passo, 78 cm (eram 115). Correndo reto a 4,6 m/s, a ponta não passa mais 20 cm à frente do joelho
  (passava em 16% dos quadros). Conferido também em fotos da prévia, correndo contra a parede de uma casa.
- **O que piorou:** correndo em curva para a esquerda, a ponta do manto passa de 90 cm em 13,8% dos quadros (máximo 97 cm, altura do cinto; antes
  0% e 78 cm). Na curva para a direita foi o contrário: 2,5% para 0%. Fica assim por ora. O rasgo da malha na axila continua aberto: uma
  tentativa de refazer só os pesos melhorou os números e piorou a imagem, e foi descartada.
- **Doze personagens:** Alex autorizou 456 créditos do Higgsfield (38 por corpo, Rodin 2.5). Saldo conferido: de 1.324,64 para 868,64. Saíram os
  doze, sem falha: Simão, André, Tiago, João, matriarca, moça, padeira, escriba, estivador, mercador, pastor e tintureira. As referências são
  imagens de IA próprias, sem semelhança com pessoa real. **Ainda não estão no jogo:** falta esqueleto, versão leve e revisão em movimento.
  Defeito visto: a barra do vestido da tintureira veio rasgada. As malhas são privadas, como as anteriores.

- **Rua pronta para mais gente:** o jogo aceita oito moradores novos sem mudar o plano das ruas nem as rotinas, que são comparados com a versão web.
  Cada um só aparece se todos os seus arquivos forem os revisados; sem eles, a rua continua com os dez. Medido no plano real da vila, com corpos
  emprestados no lugar dos novos: quem tem um sósia a menos de 14 m cai de 36% para 12%; a menos de 8 m, de 2,3% para zero. O pátio do Templo usa a mesma regra.
- **Memória:** as texturas sem transparência são comprimidas ao abrir (ASTC 4 × 4), com um quarto do tamanho. Cada pessoa da rua passa de 56 para 14 MB no
  nível máximo, por conta. Em texturas reais a diferença ficou entre 40 e 47 dB, e a foto da mesma rua muda em média 0,1 em 255. Uma textura de
  2048 leva 60 ms neste PC. A primeira versão, toda em Swift, levava 270 ms e a segunda, com SIMD do Swift, 337 ms; o miolo passou para C.
  Falta o chip da Apple ler esses blocos: há um teste para isso, que só roda no Mac.

- **Mac do GitHub:** o commit `f960c48` passou inteiro em 23/12 (execução 51319258719): 413 testes de lógica, 22 pulados, nenhuma falha; aplicativo para
  iPhone de 156 MB sem o herói, com ícone, privacidade e criptografia conferidos; toque no simulador aprovado.
- **Poças que refletem a rua:** antes eram manchas brancas, com um céu que não era o daquele lugar. Agora o espelho do lago serve também à rua molhada:
  muros, toldos, portas e pessoas aparecem na poça, na altura de cada uma, e as gotas misturam um pouco de céu. A primeira versão ficou apagada, e a
  segunda, preta. A prévia ganhou `-passe`, que salva a imagem de uma etapa do desenho, e ela mostrou que o espelho estava certo: ali ele refletia o muro
  de basalto. O custo num iPhone segue sem medição; o espelho só é desenhado com chão molhado, plano e pisado à frente.
- **Revisão independente** da compressão, do elenco e do espelho: seis defeitos reais, todos corrigidos antes do envio. Os principais: moradores novos
  perderiam o cesto que carregam, roupas não medidas seriam tingidas com a cor errada, o espelho mudava de repente a 160 m do lago e as portas faltavam nele.

Evidências locais: `shots/ios-2026-12-23/` (`tunica-na-parede.jpg`, `discipulos-antes-agora.jpg`, `doze-novos.jpg`, `texturas-antes-e-agora.jpg`, `pocas-antes-e-agora.jpg`). Em iPhone físico: **sem medição**.
Horas e tokens: **sem medição**.

## 23/12/2026 · iPhone em Swift: direção nova — fases, casa, curas e mundo maior (Claude, ramo `claude/ios-nativo-swift-250a68`)

Alex pediu, nesta manhã, quatro coisas para o jogo no iPhone: de 10 a 15 fases bem completas com as missões de Jesus; mapas bem maiores, sem
barreira invisível; uma casa de Jesus, com cama, para dormir à noite e recomeçar o dia; e pessoas doentes e endemoniadas pelo caminho, que o
jogador possa ver, curar e libertar no dia a dia do mundo aberto. Pediu também que agentes trabalhassem em paralelo.

- **Como foi dividido:** um ramo por frente, cada um com sua cópia e sua compilação. A base das missões vem primeiro; depois, três grupos de cinco
  fases e as curas na rua, ao mesmo tempo. A casa e o mundo correm à parte. No fim, um agente junta os ramos e outro tenta quebrar o resultado.
- **Fases escolhidas:** Marcos 1:21–28, 1:29–34, 1:35–39, 1:40–45, 2:1–12, 2:13–17, 3:1–6, 4:1–20, 4:35–41, 5:1–20, 5:24–34, 6:30–44, 6:45–52,
  7:31–37 e 8:22–26. Todas cabem na região que o jogo já tem. Ficam de fora as passagens que põem crianças em cena.
- **Cuidados:** versículo literal com referência; o resto como "Narrativa do jogo". O espírito impuro aparece só no que a pessoa sofre, nunca como
  criatura, e doença não é tratada como possessão. As curas da rua se apoiam em Mateus 4:23–24 e Marcos 1:32–34; cada encontro é do jogo.
- **Estado:** em construção. Nada disso está no aplicativo ainda.

- **Pedras do campo:** 1.300 pedras soltas eram sólidos pretos de doze faces, herdados da versão web. O aplicativo passou a pôr no lugar delas as
  rochas da oficina, com o mesmo lugar, tamanho e giro, sem refazer o cenário nem tocar em `src/`. Conferido em foto. O commit `2b6a046` saiu com
  o teste das rochas quebrado: ele limitava a altura a 90 m, e há pedras a 112 m no morro. Eu tinha rodado outra classe. Agora ele compara cada pedra com o chão.
- **Saco macio:** a peça com esqueleto existe, mas foi feita para braços por baixo, e Jesus segura o saco pelos lados. Ligá-la pioraria a pegada,
  então ficou de fora.

Em iPhone físico: **sem medição**. Horas e tokens: **sem medição**.

## 23/12/2026 · iPhone em Swift: o caminho da primeira missão, o jumento preso e o roteiro do TestFlight (Claude, ramo `claude/ios-nativo-swift-250a68`)

- **Mac do GitHub:** o commit `de6f738` passou inteiro ([execução](https://github.com/alexpiraginet-bot/-grand-testament-adventure/actions/runs/51327138603)):
  427 testes, 22 pulados por falta das malhas, nenhuma falha; aplicativo de 156 MB sem o herói; toque no simulador aprovado.
- **Do barco de Simão ao de Zebedeu:** era uma planície de areia vazia. Agora há uma trilha com relva até a borda, redes a secar, um barco em conserto,
  tendas, cevada, oliveiras e gente no trabalho. Os dois lugares do chamado ficam livres num raio de 21 m. A primeira tentativa não pôs nada: a
  língua de terra fica só 10 a 20 cm acima do lago, e a regra de "chão seco" recusava tudo ali.
- **Plantas da época:** os arbustos e juncos da versão web tinham forma de figueira-da-índia, planta das Américas. Viraram pimpinela-espinhosa,
  mostarda em flor e juncos finos.
- **Braços:** com as mãos livres, pendiam abertos de 16 a 36 graus, conforme o corpo. Agora ficam entre 11 e 17.
- **O jumento preso:** o teste da cavalgada falhou depois que a rua mudou de gente. A causa era antiga e grave: quem parasse encostado no jumento o
  prendia para sempre, porque todo passo, até para longe, contava como pancada, e nem dava para descer. Corrigido. As pessoas também ganharam um segundo
  lugar, mais perto, para abrir passagem: em quatro cavalgadas de 35 a 38 m, as paradas foram 1, 1, 3 e 6, contra 1, 1, 3 e 11. Uma versão anterior, que
  as deixava passar a 76 cm do eixo, piorou para 30 e foi descartada. O cavaleiro do teste passou a tentar também seguir reto, como faz um jogador.
- **Ponta do manto:** com os braços mais fechados, a mão jogava a ponta a 1,42 m numa meia-volta em 0,25 s. Ela agora sobe no máximo a 1,6 m/s e chega a 85 cm.
- **Tinta na pele:** a cor da roupa manchava os braços de quem tem a pele do tom do pano. O pintor agora sabe, pela posição no corpo, onde só pode haver braço.
- **TestFlight:** [`ios/TESTFLIGHT.md`](../ios/TESTFLIGHT.md) diz o que depende de Alex e o que rodar no Mac; `ios/tools/testflight.sh` confere, assina e só
  envia com `--enviar`. **O script nunca rodou num Mac**; aqui só a sintaxe foi conferida. Nada foi enviado à Apple.

Evidência local: `shots/ios-2026-12-23/margem-antes-e-agora.jpg`, da prévia neste PC. Em iPhone físico: **sem medição**. Horas e tokens: **sem medição**.

## 23/12/2026 · iPhone em Swift: a casa de Jesus, o dia que passa e o sono (Claude, ramo `claude/ios-casa`)

Pedido de Alex: Jesus ter a própria casa, com cama e uma estrutura completa, onde possa dormir à noite para o dia recomeçar.

- **A casa:** uma das moradas de Cafarnaum perto do começo, sem outro morador, marcada no mapa. Tem cama de madeira com palha, manta de lã e manto
  enrolado como travesseiro, lamparina, mesa baixa com pão, arca, prateleira, bacia, talhas e um canto com bancada e ferramentas. O jogo diz uma vez,
  como "Narrativa do jogo", que Mateus 4:13 e Marcos 2:1 falam de Cafarnaum e que ninguém sabe qual era a casa. Os versículos não são citados, porque
  o texto deles ainda não está nos dados do repositório.
- **O dia passa:** cerca de 29 minutos de jogo por dia inteiro. Sol, sombra, céu, lua e lamparinas seguem a hora. As bancas fecham ao pôr do sol e
  recolhem a mercadoria; quem o jogador vê anda até uma porta, e ninguém some à vista. "O dia passa enquanto você joga", em Ajustes, desliga isso.
- **O sono:** à noite, "Deitar-se". Ele senta na borda, deita de costas e puxa a manta, que toma a forma do corpo. A chama baixa, o céu gira sobre os
  telhados em poucos segundos e ele se levanta ao amanhecer. O dia novo repõe vasos quebrados, coisas espalhadas, mercadoria e azeite, sorteia o
  tempo e conta os dias no progresso. Um progresso antigo abre sem esse registro.
- **Tentativas corrigidas:** a sala estava preta de dia, porque nada levava a luz do pátio para dentro; agora a passagem ilumina o quarto. Moradores
  parados na frente do jogador nunca iam embora, e um que não achava caminho sumia. O baú e um cesto fechavam dois cantos do quarto. A câmera da noite
  ficava atrás de uma palmeira.
- **O que falta:** só a cama desta casa serve para dormir. Com a manta ainda baixa, a ponta do manto pende sobre a borda da cama.
- **Falhas que já existiam no commit de partida** (`5b2dbca`), conferidas numa cópia dele: `testRocksOfTheWorkshopReplaceTheBallsOfTheShore` e
  `testHeRidesTheDonkeyThroughTheStreet`. Não foram tratadas aqui.

As imagens são da prévia do PC, não de um iPhone. Em iPhone físico: **sem medição**. Horas e tokens: **sem medição**.
## 23/12/2026 · iPhone em Swift: gente nova, o tamanho do mundo e sombras pela metade (Claude, ramo `claude/ios-nativo-swift-250a68`)

- **Mac do GitHub:** `c61cc1a` passou inteiro ([execução](https://github.com/alexpiraginet-bot/-grand-testament-adventure/actions/runs/51359874983)) e
  `99c29a1` também ([execução](https://github.com/alexpiraginet-bot/-grand-testament-adventure/actions/runs/51370403101)): 431 testes, 23 pulados por falta
  das malhas, nenhuma falha; aplicativo de 156 MB sem o herói; três testes de toque aprovados no simulador.
- **Gente nova:** Simão, André, Tiago e João ganharam corpos próprios, e a rua ganhou oito pessoas diferentes. Cada uma nasceu de três vistas geradas no
  Higgsfield, virou malha no Rodin 2.5 e recebeu esqueleto e pano na oficina local. As malhas são privadas e não estão no repositório. A tinta da roupa
  desce agora até a barra de uma túnica longa e reconhece a manga pelo osso do braço. Restam pequenas frestas em quem corre: na cava de Tiago, na borda
  do manto de João e no braço direito de Simão.
- **O tamanho do mundo**, contado pelo próprio jogo com o ramo do mundo maior, ainda não juntado: 61,44 × 61,44 km (3.775 km²), 12 cidades e vilas,
  2.599 casas (130.650 m²), 17.174 pessoas, 1.137 bancas e poços, 412 km de estradas, 6.574 objetos soltos e cerca de 365 milhões de triângulos sem a
  vegetação. A vila sozinha tem 434 casas e 1.395 pessoas; a região antiga, 1.679 e 8.677. O relevo fora do quadrado antigo é modelado, não medido.
- **Sombras:** a prévia passou a contar triângulos e chamadas (`"contar": true`). As duas camadas de sombra custavam mais que a cena: 3,7 contra 1,7 milhão
  de triângulos na rua da feira, no nível alto. Três cortes: o que cabe inteiro na camada próxima não entra na distante; o que joga a sombra onde a câmera e
  o reflexo não olham não é desenhado; pessoas projetam sombra com uma malha um passo mais leve, e casas distantes, com a parede lisa.

| Cena, nível alto | Sombra antes | Agora | Chamadas de sombra | Diferença média da foto, de 0 a 255 |
| --- | --- | --- | --- | --- |
| Rua da feira | 3,71 M | 1,80 M | 1.001 → 450 | 0,012 |
| Margem | 3,25 M | 1,67 M | 885 → 428 | 0,005 |
| Noite | 3,87 M | 1,90 M | 1.043 → 488 | 0,018 |
| Tarde | 3,49 M | 1,65 M | 904 → 451 | 0,013 |
| Chuva | 3,71 M | 1,85 M | 1.001 → 468 | 0,001 |
| Templo | 0,35 M | 0,27 M | 57 → 45 | 0,000 |
| Magdala | 3,31 M | 1,86 M | 836 → 530 | 0,021 |
| Perto da casa | 3,32 M | 2,30 M | 888 → 619 | 0,003 |

A cena da rua, no nível alto, tem 1,7 milhão de triângulos visíveis: acima da meta de 0,8 milhão da `ios/ARQUITETURA.md`. Com chuva, o reflexo soma mais
1,2 milhão. São os próximos cortes. Em iPhone físico: **sem medição**. Horas e tokens: **sem medição**.

### 23/12/2026, tarde: o crivo das peças repetidas, o Reels do mapa e a caminhada reprovada

- **Mac do GitHub, commit `7d0b37d` (sombras):** execução 51380632142 aprovada; 431 testes, 23 pulados, nenhuma falha; app de 156 MB sem o herói.
- **Crivo (`ios/App/Sieve.swift`):** vasos, bancas, panos e árvores são peças repetidas. A placa calculava todas as cópias e jogava fora as que não apareciam.
  Agora cada passada recebe só as cópias que a câmera, a sombra ou o reflexo alcançam, por uma esfera em volta de cada uma, com folga para o vento mais forte.
  As oito fotos de comparação saíram **idênticas, diferença zero em todos os pixels**.

| Cena, nível alto | Sombra antes | Agora | Cena e reflexo antes | Agora |
| --- | --- | --- | --- | --- |
| Rua da feira | 1,80 M | 0,89 M | 1,66 M | 0,98 M |
| Margem | 1,67 M | 0,83 M | 1,54 M | 1,05 M |
| Noite | 1,90 M | 0,86 M | 1,51 M | 0,95 M |
| Tarde | 1,65 M | 0,88 M | 1,74 M | 1,22 M |
| Chuva | 1,85 M | 0,91 M | 2,91 M | 1,64 M |
| Magdala | 1,86 M | 0,93 M | 1,63 M | 1,27 M |
| Perto da casa | 2,30 M | 1,16 M | 1,70 M | 1,17 M |

- **Reels do mapa:** 54 s, vertical, da vila ao mundo de 3.775 km², com making of. Cenas desenhadas no PC com o código do app. Não publicado.
- **Reprovado por Alex no Reels:** a caminhada do herói e do povo, sem realismo nem naturalidade. Causas confirmadas no código em `ios/REVISAO-MOVIMENTO.md`.
  Com autorização de Alex, foram baixados 30 arquivos (62 MB) da base de captura de movimento 100STYLE, CC BY 4.0, com CRC conferido.
- Em iPhone físico: **sem medição**. Horas e tokens: **sem medição**.

### 23/12/2026, noite: o povo anda como gente

- **Corte:** o PC reiniciou por volta das 14:45 e o trabalho só recomeçou às 19:36. Nada gravado se perdeu; as frentes em paralelo continuaram do ponto salvo.
- **Passos gravados (`ios/tools/andar`, `ios/GTACore/Sources/GTACore/Walk`):** 23 gravações da base 100STYLE (CC BY 4.0, Ian Mason, Sebastian Starke, Taku Komura) viraram
  16 jeitos de andar e 7 de esperar, em 280 KB. Cada passada é descrita por harmônicos, com todas as passadas de cada gravação, e o efeito da curva e da
  velocidade é separado. O corpo de cada figura recebe os ângulos nos próprios ossos, e as pernas alcançam o chão com o próprio comprimento.
- **Povo da rua (`PersonPose.swift`, `StreetWalk.swift`):** cada pessoa tem sempre o mesmo jeito; idosos andam mais devagar. A planta do pé fica presa no chão até o
  pé rolar. A perna empurra a frente e as costas da túnica, que voltam com atraso próprio. O som do passo acompanha o calcanhar desenhado. As fórmulas
  da versão web continuam disponíveis, e os testes comparados com o TypeScript passam sem mudança.
- **Medido nas 18 figuras:** o pé de apoio se move menos de 2 cm/s no meio da passada; antes da trava, 11 a 17 cm/s. Nenhuma junta salta ao começar, virar e parar.
- **Rejeitado no caminho, visto em filme:** cabeça caída no peito de quem parava, mão cruzando a barriga, braços abertos do jeito "pesado", barra que só seguia a coxa.
- **Tintas:** quatro cores de roupa eram quase a cor da pele, e uma mulher de túnica marrom parecia despida de longe. Foram trocadas, com teste.
- **Falta:** o herói e os discípulos com passos gravados e a túnica do herói, em ramos próprios. Quem para ainda junta os pés deslizando por uma fração de segundo.
- Filmes desenhados no PC com o código do app. Em iPhone físico: **sem medição**. Horas e tokens: **sem medição**.

### 23/12/2026, fim da noite: Jesus e os discípulos andam com passos gravados, e a túnica cai reta

- **Mac do GitHub, commit `decf5e8` (povo andando):** execução 51476936294 aprovada; 442 testes, 23 pulados, nenhuma falha; compilou para iPhone e passou nos testes de
  toque do simulador. App de 156 MB sem o herói.
- **Herói e discípulos (`RecordedGait.swift`, `FootPlacement.swift`):** bacia, tronco, braços e joelhos vêm das gravações da 100STYLE, um jeito para cada um dos cinco. O pé fica
  onde pisou. Quem começa a andar sai com o pé de trás, e quem para pousa o pé que está no ar. Antes era um clipe só, acelerado para qualquer velocidade.
- **Velocidades (`Game/Weight.swift`):** passo calmo de 1,45 m/s e passo firme de 1,9 m/s; antes, "andar" era 2,5 m/s com 173 passos por minuto. Agora são 100 a 125.
- **Túnica (`Hero/ClothSheet.swift`):** as pregas abriam a cada passo e nada as fechava. Parada, a túnica tem 114 cm de volta no joelho; andando, ficava perto de 140 cm. Agora
  a prega fecha devagar e o pano desce reto. O manto deixa a túnica aparecer menos: o ponto mais fundo caiu de cerca de 100 para 59 mm, e ainda não é zero.
- **Povo:** quem para ou vira dá um passo pequeno em vez de juntar os pés deslizando. O primeiro teste disso passava mesmo sem a correção; foi refeito e agora falha sem ela.
  Custo medido no PC, com otimização: 9 milionésimos de segundo por pessoa andando; a fórmula antiga custava 4.
- **Golas e mangas:** a tinta da roupa seguia uma altura única. Nas dez figuras antigas sobrava uma faixa cor de pele nos ombros, e o ancião tinha uma mancha vermelha no
  cotovelo. A tinta agora segue o contorno do pescoço, e cada figura tem o comprimento da própria manga, medido na textura (`ios/tools/oficina/mangas.py`).
- **Verificado:** 451 testes no PC, nenhuma falha. Filmes de antes e agora, de lado, de frente, de costas, começando e parando, desenhados no PC com o código do app.
- **Refeito:** a primeira filmagem "de frente" e "de costas" tinha a câmera no lugar errado, e numa delas dentro de uma parede.
- **Mac do GitHub, commit `c752f85` (herói, discípulos, túnica, golas):** execução 51490058517 aprovada; 453 testes, 31 pulados, nenhuma falha; compilou para iPhone e passou nos
  testes de toque do simulador. Os testes pulados precisam de arquivos privados, que não vão para o Mac público. App de 156 MB sem o herói.
- **Falta:** a ponta de trás do manto abria em tiras num momento do passo; rever em filme. Alex ainda não avaliou o andar novo. Em iPhone físico: **sem medição**.
  Horas e tokens: **sem medição**.
## 23/12/2026 · iPhone em Swift: a base das missões e a primeira inteira (Claude, ramo `claude/ios-missoes`)

Pedido de Alex: de 10 a 15 fases bem completas de Jesus, e poder curar doentes e libertar endemoniados também no dia a dia, no mundo aberto. Esta etapa
fez a base e **uma** missão. As outras catorze e as curas nas ruas ainda não existem.

- **Versículos:** `ios/tools/gerar-missoes.py` copia as quinze passagens de Marcos da Bíblia Livre, com o hash da fonte conferido. O jogo recusa um trecho
  que não esteja no versículo, e recusa fala inventada com o nome de Jesus.
- **Missões em dados:** cada uma é um JSON com lugares, passos, pessoas e textos. Há dezesseis tipos de passo, entre eles acompanhar, conduzir, abrir
  caminho, cuidar, levantar, levar, navegar e escolher. O andamento fica salvo no meio. Quem escreve começa por `ios/MISSOES.md`.
- **Gente de cena:** com os mesmos corpos da rua, posturas em código, multidão que se abre, maca com quatro carregadores e lâmpadas.
- **As mãos de Jesus:** pôr a mão, tomar pela mão e erguer, ordenar, abençoar, partir o pão e orar, sempre ereto. Medido no corpo real, ao erguer a mulher:
  os punhos ficam a no máximo 9,6 cm um do outro em 103 quadros. A câmera vai para o lado nesse momento e volta quando a pessoa mexe nela.
- **Marcos 1:29-34, "A cidade à porta":** da rua de manhã à lâmpada da noite, jogada inteira por teste em cerca de quatro minutos de jogo.
- **O que foi refeito:** ele se levantava antes da mão dela chegar; no aperto da multidão ficava preso ou tocava de longe, e agora contorna e as pessoas dão
  passagem; a luz da cura queimava as mãos; para ordenar, ficava a dois metros e pequeno na tela, e agora chega frente a frente; uma lâmpada foi posta dentro
  da parede, e o teste de todas as missões passou a recusar isso.
- **Limites:** com a porta aberta para dentro, a câmera fica colada quando ele encosta na folha (o cálculo da câmera da casa não mudou nesta etapa). Os menus só tiveram os tipos conferidos.

Imagens desta etapa: prévia neste PC. Em iPhone físico: **sem medição**. Horas e tokens: **sem medição**.

## 23/12/2026 · iPhone em Swift: cinco missões de Marcos 1 a 3 (Claude, ramo `claude/ios-fases-a`)

Pedido de Alex: fases completas, diferentes entre si, com gente, jogo no meio e uma mudança que fica. Esta etapa escreveu cinco e melhorou a que já existia.

| Missão | Onde e quando | O que as mãos fazem | O que fica no mundo |
| --- | --- | --- | --- |
| 1:21-28, "O sábado na sinagoga" | sala de basalto, de manhã | ensinam, ordenam, levantam o homem do chão | ele abre a porta da sinagoga; o pai conta que o filho dormiu a noite inteira |
| 1:35-39, "Ainda escuro" | casa que dorme, vila no escuro, morro ao amanhecer | carregam um cesto, oram | o vigia do campo e a filha dele |
| 1:40-45, "Se quiseres" | estrada acima da última casa, na chuva | tocam primeiro, depois lhe entregam a comida que ninguém punha na mão dele | ele mora de novo na última casa, com a mulher que lhe levava o cesto |
| 2:1-12, "Pelo telhado" | casa cheia, de manhã, com a lamparina acesa | ensinam, recebem a maca que desce, ordenam | o homem amassa o barro do remendo com os amigos que abriram o buraco |
| 3:13-19, "Os doze" | encosta com vento, pôr do sol, fogueira à noite | chamam com a mão aberta, pousam no ombro de cada um, partem o pão | o fogo do monte e o do acampamento, com quem os guarda |

- **Sinagoga:** o edifício novo tem bancos, colunas, mesa do rolo e janelas altas, e a palavra na sinagoga da jornada antiga (Marcos 1:21-22) agora acontece lá dentro.
- **O homem do canto** é mostrado só pelo que sofre: fica longe, treme, a roupa está rasgada, uma sombra fria e poeira o cercam e depois vão embora.
  Enquanto sofre, só diz o que está no versículo. Doença comum nunca recebe essa sombra.
- **O telhado:** os quatro abrem o vão entre as vigas, o barro cai na sala, e o jogador firma o leito que desce. Se ele virar, puxam de volta e tentam outra vez.
- **Quem fica para trás:** em cada missão algo pode dar errado sem castigo. Quem passa sem ver Tadeu parado na pedra ouve que falta um e volta.
- **Fogueira:** a primeira versão usava cinco chamas de lamparina ampliadas e saía como dentes brancos. Agora é uma chama pintada, com línguas, fagulhas, pedras em volta e estalo da lenha.
  Ela também foi para a rua de "A cidade à porta", onde os rostos ao anoitecer mal se viam.
- **Corrigido no motor:** o que fica de uma missão só aparecia perto do primeiro lugar da lista; quem ficava longe dali, como no alto do monte, nunca era visto.
  Quem retomava a oração de antes do sol via a cena em pleno dia, porque a luz ia devagar demais até a noite; agora a retomada já abre na hora certa.
  E o dia clareava dois segundos depois de ele começar a orar; agora fica escuro enquanto o versículo é lido, porque o texto diz "ainda escuro", e só então amanhece devagar.
  Na mesma missão, a rua de madrugada estava cheia de feirantes conversando ao lado de quem dormia no chão; agora ali só há quem dorme e dois pescadores a caminho dos barcos.
  Moitas da vila antiga atravessavam o chão da sinagoga, construída depois; foram retiradas dali.
- **Rejeitado:** quadros da sala com uma coluna na frente; luz da cura sobre quem só ensina.
- **Limites:** o vão do telhado não existe para os pés nem para a chuva; os quatro discípulos ainda não sabem se sentar e ficam de pé na roda.
  O que é incerto em cada lugar está em `ios/REFERENCIAS.md`.

Testes: 471 passaram e 1 falhou. O que falhou é o das pedras da margem (`MonumentTests`), que já falhava no ramo de origem.
Cada missão é jogada do começo ao fim pelos testes, também sem os corpos dos quatro discípulos, e retomada no meio.

## 23/12/2026 · iPhone em Swift: os doentes e os atormentados do caminho (Claude, ramo `claude/ios-curas`)

Pedido de Alex: ver na rua pessoas doentes e endemoniadas e poder curá-las no dia a dia, no mundo aberto. Base no texto: Mateus 4:23-24, Marcos 1:32-34,
Mateus 8:16-17, Marcos 6:56 e Mateus 11:5. As pessoas e as falas são do jogo, com a etiqueta "Narrativa do jogo"; os versículos são literais.

- **Quem se encontra:** cego com bastão, quem não anda (na esteira ou de muleta), febre no pátio com alguém da casa ao lado, mão ferida, costas
  encurvadas, doença de pele, surdez e o tormento. São 34 vidas escritas, cada uma com nome, duas falas e o que diz nos dias seguintes. Só adultos.
- **O tormento** aparece no que a pessoa sofre: anda de um lado para o outro, treme, leva as mãos à cabeça, tem a roupa rasgada, uma sombra fria no chão e
  pó que gira aos pés. Os vizinhos passam longe, galinhas e burros se afastam e a chama da lâmpada não sossega. Não há criatura nem voz própria.
- **O gesto** é outro para cada mal, e o botão fica apertado enquanto a mão repousa. Quem solta cedo ouve um pedido de calma. Ao atormentado, Jesus fala de
  pé, frente a frente; a sombra resiste três vezes e depois deixa a pessoa em paz. Sem barra, pontos ou lista de troféus.
- **Depois:** o corpo se endireita, a roupa e a pele ficam limpas, o bastão cai de lado, a esteira é enrolada, os parentes abraçam e quem passa para e olha.
  A pessoa fica curada no save, mora ali, cumprimenta de dia, às vezes traz pão, conta de outros e uma em cada três o acompanha por um trecho.
- **Ritmo:** até duas pessoas à espera por perto numa cidade e uma numa estrada, a mais de 55 m uma da outra e nunca com o mesmo mal. Num passeio de 330 s
  pela vila, o teste encontrou sete. No mapa só entra quem alguém contou onde está. Depois de cinco curas, a cidade vem à porta de Simão ao pôr do sol.
- **A câmera:** voltava para trás de Jesus logo depois do gesto, e as costas dele escondiam a pessoa no momento da mudança. Agora os dois ficam na imagem, de
  lado e de corpo inteiro, até a mudança acabar; também quando ele ouve alguém de perto e quando para diante da cama num pátio. Quem anda ou gira a vista
  recebe a câmera de volta na hora. Medido em quatro curas (tormento com o celular em pé e deitado, costas encurvadas, esteira): cabeça e joelhos na imagem em todos os quadros.
- **Corrigido ao olhar as imagens:** o bastão do cego atravessava a túnica de Jesus durante a cura, e agora fica ao lado do corpo; a esteira parecia tábua escura,
  porque todas as varas viravam o mesmo lado para longe do sol; o ancião tinha tinta de roupa nos antebraços; quem cobre a boca cobria os olhos.
- **Corrigido pelos testes:** quem ele deixava para trás era o primeiro a aparecer de novo na cidade seguinte. Agora espera a vez depois dos outros.
- **Tentativa rejeitada:** manchas da pele e do pó com contorno nítido, que pareciam mapa desenhado no corpo. Ficaram manchas de borda suave.

- **No pátio da febre** a câmera olhava de dentro da casa, através da cortina da passagem, e a cortina tapava a cena. Agora ela fica do lado do pátio.
- **Conferido no commit `d898248`:** 83 classes de teste, 465 testes passaram e 1 falhou (`MonumentTests`, pedras da margem, que já falhava na base deste ramo).
- **Limites:** cenas na sombra e ao entardecer ficam escuras, com rostos difíceis de ler longe da lâmpada. Menus e avisos na tela não aparecem na prévia.

## 23/12/2026 · iPhone em Swift: cinco missões de Marcos, da mão na roupa ao caminho sobre o lago (Claude, ramo `claude/ios-fases-c`)

Um reinício do PC cortou a sessão no meio da primeira. O trabalho continuou da mesma cópia, sem refazer nada. As cinco são jogadas inteiras por teste, do começo
ao fim, e outra vez a partir de um jogo salvo no meio. Todas falam por versículos literais da Bíblia Livre; o resto leva a etiqueta "Narrativa do jogo".

- **"A mão na roupa", Marcos 5:24-34:** rua de Cafarnaum numa manhã de vento, no aperto da multidão. Uma mulher toca a roupa dele, e quem joga procura quem foi.
  O cesto de um homem idoso está no meio do aperto, e alguém tem de tirá-lo dali. Ela conta a verdade, ele a levanta, e no fim ela mora na rua e cumprimenta. A filha de Jairo, na outra parte do relato, ficou de fora: o jogo só mostra adultos.
- **"Grama verde", Marcos 6:30-44:** encosta de Tabgha, da manhã ao pôr do sol. A multidão se senta em rodas, os cinco pães são contados, partidos e levados
  em cestos de verdade, de roda em roda, e as sobras enchem os doze cestos. O texto fala de cinco mil homens; o jogo mostra só algumas das rodas.
- **"Contra o vento", Marcos 6:45-52:** ele manda os discípulos embarcarem, despede três casas, ora no monte, vê a luz do barco no lago e vai até eles andando sobre
  a água. Quem corre os assusta: eles remam para longe, e basta voltar a andar com calma. Depois sobe, o vento para e o barco vai até a praia do oeste, onde fica.
- **"Abre-te", Marcos 7:31-37:** chuva na margem abaixo de Hipos. O homem não ouve, então ele o chama por sinais, pede que os outros esperem e o leva para longe da
  multidão. Os dedos nos ouvidos e na língua, os olhos no céu, e só então o som da chuva volta aos ouvidos de quem joga.
- **"Pela mão, para fora da aldeia", Marcos 8:22-26:** ele conduz o cego pela mão. A vista volta em dois tempos, e a imagem mostra os dois pelos olhos dele:
  primeiro vultos altos como árvores, depois tudo nítido.

**O que é incerto, e a tela diz:** o lugar dos pães (Tabgha é memória do século IV; Lucas fala de Betsaida), o ponto da margem na Decápolis, que o texto não dá, e o
lugar de Betsaida, ainda discutido. Marcos não diz de onde vinha o vento, e a chegada em Genesaré está em 6:53, fora da passagem: a praia do oeste é escolha do jogo.

**O que foi refeito:** a mão nos lábios cobria o rosto do homem, e agora são as pontas dos dedos; ele se inclinava para alcançar os ouvidos, e a pessoa agora fica
perto e ele, ereto; o cesto das sobras era posto debaixo dos pés dele; a oliveira da praça ficava no meio da cena da mulher; a multidão se sentava já ao pôr do sol, a grama saía parda e os rostos escuros, e agora senta de dia, na grama verde, e o sol se põe enquanto comem; ele abençoava e partia os pães de mãos vazias, e agora há um pão em cada palma e um que se abre em duas metades; os quatro discípulos seguiam os dois
quando deviam ficar com a multidão; no primeiro teste do lago o barco partia antes de todos embarcarem, e eles o seguiam a pé pela água; do monte, a luz do barco
não aparecia; os remos passavam ao lado da mão; a palavra dele aos discípulos saía sem gesto nenhum e antes do grito deles, e agora vem depois, frente a frente.

**Mudanças na base:** ver e ouvir por outra pessoa (névoa, silêncio, câmera), conduzir pela mão, sinal a alguns passos, as duas mãos em volta de uma cabeça, animais de
quem acampa, água que sustenta os passos só enquanto uma missão pede, gente que anda sobre as tábuas de um barco em movimento, e lâmpadas de cena vistas de longe.

**Testes:** cada missão tem um teste que a joga inteira por `GameSimulation` e outro que salva e continua no meio. A bateria completa deu 86 classes, 462 testes aprovados
e 1 reprovado: `MonumentTests.testRocksOfTheWorkshopReplaceTheBallsOfTheShore`, que já falhava em `claude/ios-missoes`, a base deste ramo, e não foi tocado aqui.

**Limites:** cenas de chuva e de noite são escuras longe de uma lâmpada; no barco, algumas mãos seguram o remo com os dedos abertos; o pão nos cestos é o mesmo modelo
em todos, e os doze cestos de sobras parecem iguais; menus e faixa de passo só tiveram os tipos conferidos.

## 24/12/2026 · iPhone em Swift: cinco missões de Marcos, de Levi às sepulturas (Claude, ramo `claude/ios-fases-b`)

Cinco missões inteiras sobre a base do dia 23. Cada uma começa no mundo aberto, é jogada por teste do começo ao fim e também retomada do meio, e deixa
algo no lugar depois. Os versículos são os da Bíblia Livre, com referência; o resto leva a etiqueta "Narrativa do jogo".

- **Marcos 2:13-17, "A mesa de Levi":** da praia ao posto de impostos na beira da estrada, e a refeição no pátio, com lugar para quem ninguém convidava.
- **Marcos 3:1-6, "A mão que ele escondia":** sábado de chuva na sinagoga de pedra preta de Cafarnaum, um salão novo em que se entra. No outro dia o homem levanta
  o muro com as duas mãos.
- **Marcos 4:1-20, "O semeador na praia":** ele ensina sentado no barco, com o povo na margem e o campo à vista. As quatro terras podem ser pisadas, e o punhado
  que o jogador lança brota depois.
- **Marcos 4:35-41, "A travessia da tarde":** o barco enche, os companheiros remam e tiram água, ele dorme na popa sobre a almofada, é acordado, e a palavra dele
  acalma o lago.
- **Marcos 5:1-20, "O homem que ninguém segurava":** perto de Kursi, na margem leste. Quem corre ou chega perto demais o espanta; quem fica parado é procurado por
  ele. O sofrimento aparece como inquietação, pano rasgado, sombra e poeira que saem dele, nunca como criatura. A manada é contada, não mostrada.
- **O que é escolha do jogo:** o posto e a casa de Levi, o ofício do pedreiro, o campo do semeador, a praia da partida e a irmã do homem das sepulturas. O nome da
  região varia nos manuscritos. A tela final de cada missão diz isso.
- **O que foi refeito depois de ver as fotos:** as sepulturas eram três caixas de reboco soltas no capim, e viraram fachadas cortadas no pé da encosta, com rochas dos
  lados e em cima; as ondas do temporal pareciam as de um dia de brisa; o discípulo ficava dentro da folha da porta; a lâmpada de pé flutuava sem o pé; o jarro
  da irmã não estava lá, embora o botão mandasse olhar; o pano no espinheiro parecia um pente; o homem vestido continuava com a túnica velha; o jarro de tirar
  água atravessava o casco.
- **O que os testes e as fotos acharam:** a irmã parava a 70 cm e o abraço nunca vinha quando alguém estava no caminho; retomando no temporal, o botão de repreender o vento
  aparecia antes de ele chegar à popa e não fazia nada; retomando depois da palavra, o temporal voltava. Na casa de Levi, um convidado se sentava no vão da
  porta e os quatro companheiros, que tinham achado o caminho com a porta ainda fechada, ficavam do lado de fora a refeição inteira. Agora procuram de novo.
- **Limites:** à noite e no temporal a imagem é escura, e rostos longe da luz se leem mal. A bainha do homem das sepulturas é esfiapada na própria malha, mesmo com a túnica
  nova. Menus e tela final só tiveram os tipos conferidos.

Imagens desta etapa: prévia neste PC. Em iPhone físico: **sem medição**. Horas e tokens: **sem medição**.

## 24/12/2026 · iPhone em Swift: as 17 missões num jogo só (Claude, ramo `claude/ios-missoes`)

Os ramos da casa, do mundo maior, das curas e dos três grupos de missões foram juntados. A jornada original e as dezesseis missões de Marcos agora começam no mesmo mundo aberto.

- **O que quebrou ao juntar e foi corrigido:** os doze cestos de sobras devolviam sempre o mesmo cesto; um vizinho de Betsaida ficava preso contra uma quina e a cena nunca
  acabava; ele desistia do gesto a 3 cm do lugar, depois de dar a volta na maca; o relógio do dia corria durante cenas que seguram o pôr do sol; a borda antiga do lago ainda
  parava o barco; gente das cenas nascia por cima de um animal.
- **Quem para entre a câmera e Jesus sai da imagem:** na sinagoga cheia, a cabeça de um homem tapava a parte de baixo da tela. Agora ele some aos poucos e volta quando
  sai da frente. A sombra dele fica. Os discípulos ainda não têm isso.
- **Um defeito que só existe no código otimizado:** o casco do burro girava errado no começo de cada passo. O compilador (Swift 6.4.4, `-O`, x86) copiava só dois dos quatro
  números da rotação. A compilação de depuração, a única que os testes usavam, nunca mostrou isso, e o app da loja é otimizado. Não sabemos se o mesmo erro existia no
  ARM do iPhone. O giro agora é recalculado na cópia, e **os testes do pacote no Mac do GitHub passam a rodar otimizados** (`ios/tools/testar-pacote.sh`).
- **Tentativas que não resolveram o casco:** ignorar giros menores que um bilionésimo e separar a cópia em duas linhas.
- **Testes:** neste PC, em código otimizado, 114 classes. Na primeira passada, 589 aprovados e 1 reprovado: o teste que mede o tempo do pano, com 14 processos ao mesmo tempo
  (0,51 ms contra o limite de 0,50). Ele agora usa o melhor segundo de dez e mediu 0,30 ms. O teste de duas horas seguidas de tecido passou em 274 s e, no dia a dia, roda dez minutos.
- **Limites:** o interior da sinagoga é escuro longe das lâmpadas e da porta; ninguém jogou essas missões com o dedo; menus e tela final só tiveram os tipos conferidos.

Imagens: prévia neste PC. Em iPhone físico: **sem medição**. Horas e tokens: **sem medição**.

### 24/12/2026, madrugada: o Mac recebe as 17 missões, a câmera se acostuma ao escuro e o andar é refeito

- **Mac do GitHub, commit `d38d22c`:** execução 51524174086. O app compilou para iPhone (163 MB sem o herói) e passou nos testes de toque do simulador, inclusive abrir e deixar
  uma missão. A lógica teve 555 testes aprovados, 45 pulados e **2 reprovados**: os dois dependiam dos corpos privados, que não estão no Mac público. Corrigidos depois.
- **A câmera se acostuma ao escuro (`meterFragment`):** sinagoga, quarto de noite e temporal estavam escuros demais. O brilho da imagem é medido em 96 pontos e a exposição abre até
  um limite, menor de noite. Medidas, em potências de dois: rua de dia -2,5; lago no temporal -3,8; sinagoga -4,4; quarto de noite -5,9. De dia nada muda.
- **Discípulos na frente da câmera** também somem aos poucos.
- **O andar de Jesus, refeito depois de uma crítica dos filmes:** dois passos iguais, balanço claro da perna e peso sobre o pé que apoia; corrida mais alta, sem agachar; parada em
  passos curtos, sem se jogar para trás; meia-volta dando passos, em vez de girar no lugar em meio segundo. O braço esquerdo já não corta o manto a cada passada.
- **O que isso quebrou:** quatro testes de missão. O jogador de teste desviava das pessoas trocando de lado a cada 0,7 s, menos do que ele agora leva para virar.
  Numa missão, a oferta só aparece para quem parou, e o teste não esperava.
- **Falta:** as pontas do manto e a barra da túnica, ainda em correção. Alex ainda não avaliou o andar novo. Em iPhone físico: **sem medição**. Horas e tokens: **sem medição**.

### 24/12/2026, 05h30: ponto estável com as 17 missões, e a túnica nova

- **Ponto estável: commit `b5df048`, execução 51539951842 do Mac do GitHub, toda verde.** Lógica: 558 testes aprovados, nenhum reprovado, 53 pulados (dependem dos corpos privados).
  App para iPhone: 163 MB sem o herói; ícone, privacidade e criptografia conferidos. Simulador: os quatro testes de toque passaram. Nada foi enviado à Apple.
- **Sentar à mesa de Levi:** em 7 dos 16 pontos em que o botão aparecia, ele não fazia nada. Entre a mesa e o banco há 14 cm para passar, e do outro lado estão a mesa e os joelhos de Levi.
  Agora o botão fica na ponta livre do banco e Jesus entra primeiro na linha dele. Um teste senta a partir de todos os pontos em que o botão aparece (12 de 12).
- **Bancos em geral:** Jesus passou a virar o corpo antes de andar, e isso gastava o tempo do caminho até um banco às suas costas. O tempo de virar já não conta.
- **Túnica:** a saia é cortada mais larga e o cinto a deita em pregas; o manto fica baixo nas voltas, e o braço o afasta em vez de atravessá-lo.
- **Uma missão guarda a sua hora** mesmo depois de uma noite de sono, e curados de missões e de ruas voltam para casa pelo mesmo relógio.
- **Evidência:** filme lado a lado do andar reprovado em 23/12 e do atual, na pasta local de evidências. Prévia neste PC, com o código do app.
- **Limites:** a corrida ainda é um movimento construído, não uma gravação: a base usada não passa de 1,9 m/s, e ele corre a 5,2. A saia ainda arredonda à frente do joelho na corrida.
  Desempenho, calor e memória num iPhone: **sem medição**. Horas e tokens: **sem medição**.

### 24/12/2026, 06h30: tudo o que passa do joelho tem corpo, e uma queda do jogo a menos

- **Pedras:** 1.020 das 1.037 pedras soltas herdadas da versão web eram só desenho, e Jesus as atravessava ou ficava com os pés dentro delas. Agora toda pedra acima de 24 cm tem corpo
  e ele a contorna; as mais baixas ficaram rasas o bastante para pisar por cima. O mesmo vale para o terreno do semeador e para as sepulturas do outro lado do lago.
- **O resto do mundo:** um exame de 102.861 coisas desenhadas acima do joelho achou outras sem corpo: talhas e lenha dos 218 acampamentos, remos encostados, bancos sob cobertas de
  caniço, feixes e sacos das eiras. Todas ganharam o seu. O exame virou teste permanente (`DressingTests.testNothingOverTheKneeIsOnlyAPicture`).
  Ficam de fora, de propósito, plantas, armações e estacas por baixo das quais se passa, esteiras, camas estendidas e os cavaletes das bancas de ofício.
- **Queda do jogo, achada pela suíte:** o que o mercador recolhia à noite continuava na lista do lugar. Quem passasse ali encontrava objetos invisíveis e sólidos; de manhã eles existiam
  duas vezes, e o jogo fechava quando Jesus se afastava. Corrigido em `ObjectPhysics.takeAway`. O teste novo falha sem a correção (3 objetos sólidos já recolhidos, 35 corpos para 32 coisas) e passa com ela.
- **Do ramo `claude/ios-junto`:** as duas mãos de Jesus nas orelhas do surdo, e os quatro discípulos sobre as tábuas do cais, ao lado dele.
- **Verificação:** neste PC, commit `fbd7fcb`: 117 classes, 621 testes aprovados, nenhum reprovado. No Mac do GitHub: ainda não rodou com estas mudanças.
- **Limites:** o exame olha o meio de cada coisa, não as bordas. Em iPhone físico: **sem medição**. Horas e tokens: **sem medição**.

## 24/12/2026 · iPhone em Swift: missões, casa, noite e curas num mundo só (Claude, ramo `claude/ios-junto`)

Os seis ramos pedidos (`ios-fases-a`, `ios-fases-b`, `ios-fases-c`, `ios-curas`, `ios-casa`, `ios-mundo`) existem e estão inteiros neste ramo, junto com o que
`ios-missoes` recebeu até o commit `846df20`. Juntar o código foi a parte menor. O trabalho foi fazer as partes valerem ao mesmo tempo.

- **A hora:** cada missão guarda a sua hora no relógio da vila. Dormir no meio de uma missão não a perde: ao acordar, o passo, as pessoas e os objetos dela estão lá.
- **A tarde à porta** acontece na casa de Simão, como no texto (Marcos 1:29-33). A casa de Jesus é outra, e nenhuma cena usa as duas.
- **Os curados** das missões e das ruas são guardados do mesmo jeito e voltam para casa à noite pelo mesmo relógio.
- **O menu** mostra as missões na ordem das passagens de Marcos, com a do Templo (Mateus 21) no fim, e uma só "próxima missão".
- **O mundo maior:** todo lugar de missão a que se vai a pé foi conferido no terreno novo.
- **Ajudantes repetidos** (contas de vetor, curvas, leitura de bytes, conversões para o motor de física) viraram um de cada.

**O que as fotos mostraram e os testes não viam:**

- **O surdo de Decápolis:** os braços de Jesus se cruzavam sempre que as duas mãos tocavam alguém, e as mãos paravam a 23 e 31 cm das orelhas. Havia duas causas: o lado
  de cada mão estava trocado, e quem passava perto empurrava o homem para trás durante o gesto. Agora quem está entre as duas mãos não é empurrado, os dedos chegam às
  orelhas (menos de 5 cm, medidos no corpo) e Jesus fica reto, a cabeça sobre o quadril.
- **O cais:** os quatro discípulos se amontoavam em cima de Jesus, dois deles a 41 cm do centro do corpo dele. Eles liam o fundo do lago em vez das tábuas e achavam que todo cais
  era água funda. Agora ficam de 0,87 a 1,27 m dele.
- **Tentativas rejeitadas no cais:** dar a cada um um lugar livre em volta de Jesus sem corrigir o chão, e fazê-los contornar quem está no caminho da prancha. As distâncias
  medidas não mudaram um centímetro, porque a causa era outra.

**Verificação neste PC:**

- Commit `a2991e0`, código otimizado: 117 classes, 628 testes aprovados, nenhum reprovado, 4 pulados: três só rodam a pedido (filmes, exame
  por raios, peças para fotos) e um espera modelos de longe com pano, que esta cópia não tem.
- Commit `456d570`, conferência completa com código de depuração: 117 classes, 619 aprovados, nenhum reprovado, 10 pulados. Sete deles esperavam os modelos de pano da oficina,
  que faltavam nesta cópia e depois foram trazidos. Shaders e tipos do app sem erro; restam dois avisos antigos do Metal sobre concorrência e uma variável sem uso.
- Projeto do Xcode e textos bíblicos: iguais às fontes (17 passagens). No Mac do GitHub este ramo **não rodou**.

**Limites:** ninguém jogou isto com o dedo; menus e telas finais só tiveram os tipos conferidos; na chuva, a cena do surdo é escura longe do rosto dele; o salão da sinagoga
parece vazio nas partes sem povo. Imagens: prévia neste PC. Em iPhone físico: **sem medição**. Horas e tokens: **sem medição**.

### 24/12/2026: outra pessoa tenta quebrar o jogo junto (Claude, mesmo ramo, commits `67bd131` a `8737243`)

Quem não escreveu o código jogou como um jogador teimoso: um robô de teste passou pelos passos das dezesseis missões de Marcos e, no meio de cada um, saiu andando, fechou e
reabriu o jogo, foi para longe, dormiu, chegou de noite, pegou chuva forte, encheu as mãos, apertou tudo cedo demais ou pulou do barco. O que travava foi
reproduzido antes de ser chamado de defeito, corrigido num commit pequeno e ganhou teste.

**O que quebrava, e agora não quebra:**

- **Falas deixadas no meio:** quem se afastava enquanto alguém falava e voltava depois ficava esperando para sempre uma fala que já não vinha. Oito passos de oito missões.
- **Gente presa:** Levi dentro da própria banca de impostos depois de reabrir o jogo; um convidado que ia e vinha sem fim entre os quatro; a mulher do manto posta dentro de uma casa
  de porta fechada. Agora cada um acha a saída, e ninguém é posto do outro lado de uma parede.
- **O que foi feito fica feito:** fechar o jogo logo depois de uma cura devolvia o homem doente, e o botão "Mandar que se levante" continuava aceso enquanto ele já enrolava o leito.
- **Duas missões em aberto:** começar a segunda apagava o ponto da primeira, embora a página diga "Deixar para depois". Agora cada uma espera a sua vez. Registros antigos
  continuam valendo.
- **Um saco de grãos prendia Jesus:** posto no chão entre uma parede e uma pessoa, encostava no peito dele e nenhum passo era aceito até o fim do jogo.
- **Mãos ocupadas:** com uma talha nas mãos, o botão da missão não fazia nada e não dizia por quê. Agora ele pousa o que leva e atende.
- **A maca numa viela:** os quatro que carregam o paralítico só andavam onde havia espaço dos dois lados e podiam não sair do lugar.
- **O barco largado no lago:** quem pulava na água no meio do semeador ou da tempestade não tinha mais como continuar. O painel agora leva ao barco, onde quer que ele esteja.
- **Mostarda no piso da sinagoga:** três plantas ocupavam o lugar de arbustos da versão web que ficaram embaixo do prédio; uma saía pelas pedras justamente onde está o homem de
  Marcos 1:23. A poeira em volta dele também brilhava como se estivesse na rua. Foto de antes e depois guardada na oficina.

**O que foi conferido e estava certo:** todos os versículos (missões, textos em Swift, Templo e Bíblia cronológica) são iguais ao arquivo da Bíblia Livre; 544 linhas autorais lidas,
nenhuma fala inventada na boca de Jesus, nenhuma criança em cena, nenhum desrespeito aos doentes; a sigla do nome do jogo não aparece em tela nenhuma; nenhum modelo privado nem
segredo no Git; Jesus ereto, visto de dois lados, em nove missões.

**Suspeitas que não eram defeito:** gente "dentro da pedra" no cais de Magdala estava em pé sobre ele; dois passos da caminhada sobre o mar pareciam travados porque o robô não usa o
botão de pular a bordo; um lugar fechado de menos de um metro quadrado só foi alcançado porque o teste pôs Jesus ali.

**Verificação neste PC:** a rodada final foi interrompida por queda da internet. Feita depois da junção em `claude/ios-missoes`, no registro de 12h27 abaixo.

**Custo de um quadro da simulação** neste PC, código otimizado: 0,18 a 0,34 ms nas ruas e na praia, 1,6 a 1,9 ms nas missões com multidão, pior quadro medido 6,2 ms. Não é
medida de iPhone.

**Limites:** na tarde à porta, quem estiver a menos de um metro e meio de Jesus pode esconder metade dele até o jogador girar a câmera. A câmera pode entrar na copa de uma oliveira da
vila: 2 de 264 olhares medidos nas ruas. "Repartir", nos pães, é longo: mais de cinco minutos com o robô teimoso. Ninguém jogou com o dedo. No Mac do GitHub este ramo **não rodou**.
Em iPhone físico: **sem medição**. Horas e tokens: **sem medição**.

## 24/12/2026 · iPhone em Swift: a túnica de quem monta, o jeito de esperar dos quatro e a sinagoga cheia (Claude, ramo `claude/ios-missoes`)

**Resultados do Mac do GitHub** (`macos-26`, Xcode 26.6, simulador de iPhone):

- `a735531`: aprovado, 572 testes e 55 pulados (execução 51551834638). Traz a queda de quem ficava perto da banca à noite; não usar.
- `59c83f4`: aprovado, 576 testes e 57 pulados, os quatro testes de toque passaram (execução 51559638940). **É o ponto estável enviado.** Tem um defeito visível conhecido: em
  cerca de uma montaria em três, a túnica fica presa na cintura.

**O que mudou depois dele:**

- **A túnica de quem monta:** a perna, ao passar por cima da sela, puxava a saia para dentro do quadril. Em 12 de 32 montarias Jesus cavalgava de pernas nuas; agora em nenhuma das 32.
  A primeira correção, conferida em uma foto só, parecia boa e não bastava: o defeito dependia do lado e do passo em que ele montava.
- **O jeito de esperar dos quatro:** parados, Simão, André, Tiago e João ficavam iguais, de braços abertos e palmas para a frente. Agora cada um tem os seus hábitos: a mão no
  cinto, uma mão sobre a outra, a mão no manto, os braços soltos. O olhar passeia, o peso fica numa perna e o quadril acompanha. As mãos seguem a roupa do corpo de cada um, medida na malha.
  Jesus não usa isto: continua ereto, em postura de comando.
- **Tentativa rejeitada:** Tiago com a mão no peito. Na foto a mão pairava longe da roupa e parecia continência; ele ficou com as mãos juntas.
- **Defeito achado pela suíte, não pela foto:** em quatro mãos de três discípulos (as duas de André, a esquerda de Simão e a de João) os ossos dos dedos têm os nomes ao contrário, do mínimo
  ao indicador. A palma era calculada para o lado errado. Agora o indicador é o dedo ao lado do polegar, seja qual for o nome.
- **Quem passa na frente:** um morador entre a câmera e Jesus agora some aos poucos em toda a distância até ele, e não só perto da lente. Quem fala com Jesus continua visível.
- **A sinagoga no sábado:** os bancos tinham 12 pessoas e o salão parecia vazio. Agora são 52, em duas fileiras e três paredes, e 67 pessoas na sala. Os lugares de que a cena precisa ficam livres.

- **A câmera:** no vídeo de referência do Alex, Jesus ocupa 56% da altura da tela; no jogo eram 47%, e com os quatro atrás a câmera recuava até 2,4 m a mais. Agora ela fica a 2,46 m dele
  (eram 2,95) e recua no máximo meio metro na corrida e 12 cm por discípulo.

**Reprovação do Alex em 24/12, e o que ela mostrou:** o andar e o correr continuam sem naturalidade. A causa está no método: as gravações eram resumidas em oito ondas de uma passada
média, os dois lados eram igualados, e a corrida é toda construída. Nenhum passo gravado chegava à tela. Em andamento, ainda **não entregue**: tocar gravações contínuas e escolher
o trecho conforme o direcional (*motion matching*, escrito por nós), e refazer o caimento da túnica, do manto, das mangas e do cabelo. A prova passa a ser o filme de costas ao lado do vídeo dele.

**Verificação neste PC**, commit `5926f43`: 119 classes, 627 aprovados, nenhum reprovado. Cópia limpa, sem os modelos privados: 577 aprovados, nenhum reprovado, 61 pulados.
Tipos do app sem erro; ficam os dois avisos antigos do Metal sobre concorrência. **Limites:** imagens da prévia neste PC; em iPhone físico, **sem medição**. Horas e tokens: **sem medição**.

**Mac do GitHub, commit `a529ffb`** (execução 51582639227): aprovado, 578 testes, nenhuma falha, 61 pulados; app para iPhone montado, 163 MB sem o herói; os quatro testes de toque passaram.
É o novo ponto estável, no lugar de `59c83f4`. Ainda **sem** o andar novo.

## 24/12/2026 · iPhone em Swift: a saia de linho de Jesus (Claude, ramo `claude/ios-roupa`)

Alex achou o andar e o correr pouco naturais, e a referência é um filme dele. Visto de costas, parte da diferença era da roupa: na referência a túnica é linho largo e pesado, na nossa era um tubo estreito.

**O que mudou:**

- **A saia foi tecida de novo:** 1,90 m de pano na barra, em dez pregas desiguais que são da malha, e não só do desenho. Cada prega se move: a panturrilha de trás leva a barra, e ela cai depois.
  São 40 colunas por 9 filas de juntas. O rosto, o tronco, as mangas, o manto e o cabelo são os mesmos.
- **Os quatro discípulos e a multidão** continuam com a túnica de antes.
- **Quem monta:** com a barra mais justa nos joelhos, uma perna saía por fora do pano e ficava nua. O pano agora cede enquanto os joelhos estão afastados e volta devagar quando ele desce.
- **Na cama:** a saia ficava em pé sobre ele como uma caixa. Eram duas causas: a barriga que segura a túnica na sela apontava sempre para o céu, também com ele deitado, e as pregas ficavam firmes demais.
  Agora a barriga acompanha o tronco e o pano amolece quando ele se deita de costas.

**Tentativas rejeitadas:**

- Sombra das pregas pintada na cor: de lado virava listra de zebra quando a prega se abria. Ficou bem mais fraca.
- Um vento que puxava o pano para trás dele: nenhum ganho visível, e o manto saía do lugar.
- Amolecer o pano sempre que o tronco se inclina: no mergulho as pernas apareciam mais. Ficou só para quem está deitado de costas.

**Verificação neste PC:** suíte completa, 120 classes, 636 aprovados e 2 reprovados, os dois na soma de conferência das malhas dos moradores, que contava os índices das juntas em 8 bits; os
valores são os mesmos, agora guardados em 16. Corrigido o teste, a classe passa. Testes novos: pernas dentro da túnica ao montar, túnica deitada na cama, saia que não vira do avesso e custo do pano dele.
Cada um foi visto falhar sem a correção, menos o de custo, que é um limite.

**Custo neste PC:** o pano dele passou de 0,20 para 0,41 ms por quadro, correndo; perto da câmera ele tem 51 mil triângulos, antes 48 mil. O pano dos outros custa o mesmo.

**Limites:** visto na prévia deste PC, ainda não no Mac nem num iPhone. O manto continua uma faixa lisa, as mangas estreitas e o cabelo em cordas: são as próximas etapas. Na corrida, vista de costas, o pano ainda entra entre
as pernas e lembra uma calça em quatro ou cinco de cada doze quadros.

## 24/12/2026, 12h27 · iPhone em Swift: andar de gravações contínuas, saia de linho e missões revisadas, juntos (Claude, ramo `claude/ios-missoes`)

**O andar** (`f45e632`): Jesus e os quatro tocam trechos contínuos de gravações de gente real, escolhidos conforme o direcional (*motion matching*, código nosso; dados 100STYLE, CC BY 4.0).
A 1,45 m/s, a diferença entre um passo e o seguinte foi de 0,4° para 4,9°, os braços balançam 26/33° (eram 19/25°) e os cotovelos dobram 26/27° (eram 13/15°). **Ainda ruim:** de lado o quadril vai à
frente do peito, o quadril balança menos que na gravação (2,5 contra 3,6 cm), a gravação toca a 0,77 da velocidade e a palma esquerda abre para a frente. A corrida continua a antiga, construída.

**Três defeitos que só o mundo grande mostrou**, quando os testes das missões deixaram a vila pequena e passaram ao mapa do app:

- André seguia Jesus para um canto atrás da banca de impostos e nunca mais saía: encostado no banco, o lugar dele contava como ocupado, e a busca de caminho desistia na hora. Agora a busca
  começa do lugar livre ao lado, e quem segue e não consegue passar procura um caminho próprio. Sem teletransporte. O teste novo foi visto falhar sem a correção.
- Quem esperava a mão de Jesus no ombro recuava quando ele chegava perto, como todo o povo faz para ele passar, e a mão ficava 2 cm curta. Agora quem espera o toque fica parado.
- Uma pessoa podia parar a 23 cm do carregador ajoelhado ao lado da maca. Agora os carregadores também ocupam lugar.

**Dados de movimento:** com o sim do Alex ("Pode baixar o que precisar"), 143 arquivos BVH da Universidade Carnegie Mellon (43 MB, cópia `una-dinosauria/cmu-mocap`, soma de cada um conferida) e
2 pacotes da UFSC (19 MB). Ficam fora do Git. Servem à corrida, ainda **não feita**.

**Teste no aparelho:** Alex quer testar no iPhone dele. Passo a passo em `ios/TESTE-NO-IPHONE.md`, com `ios/tools/preparar-mac.sh`; **nunca executado num Mac**.

**Verificação neste PC:** 122 classes, 646 aprovados, nenhum reprovado; tipos do app sem erro. **Limites:** imagens da prévia neste PC. Em iPhone físico, **sem medição**. Horas e tokens: **sem medição**.

## 24/12/2026, 14h00 · iPhone em Swift: nova versão estável `2d48795`, aprovada no Mac do GitHub (Claude, ramo `claude/ios-nativo-swift-250a68`)

**Resultado:** execução 51624494262, concluída com sucesso (Xcode 26.6): 122 classes, 591 testes aprovados, nenhum reprovado, 71 pulados, quase todos por falta dos corpos privados; 4 testes de toque aprovados
no simulador; app para iPhone montado sem assinatura, 165 MB sem os personagens privados. Substitui `a529ffb` como versão estável.

**Tentativas antes dela, as duas por defeito nos testes e não no jogo:**

- `f5e94a1`: o teste novo do canto da banca exigia o corpo privado do André e falharia sem a pasta privada. Visto na cópia limpa neste PC; agora é pulado quando o corpo não existe.
- `8052782` (execução 51616812348, reprovada): o compilador do Mac desistiu de uma expressão longa em `StubbornPlayer.swift`, que passava no Linux. Virou um laço simples; a busca por outras lentas não achou nenhuma nova.

**O que ela traz:** a primeira versão do andar de gravações contínuas, a saia de linho e as missões revisadas. **Não traz:** a segunda versão do andar, a corrida de gravações, o manto e o cabelo novos.

**Limites:** o simulador público roda sem Jesus e sem os quatro, que são privados. Em iPhone físico, **sem medição**: ninguém instalou o jogo num aparelho ainda. Horas e tokens: **sem medição**.

## 24/12/2026, 16h20 · iPhone em Swift: contagem por grupo, memória e tempo do processador (Claude, ramo `claude/ios-junto`)

Só medição: nada muda para quem joga. A prévia agora diz **quem** gasta os triângulos, e não só em que passagem. O aviso de cada desenho (`note`) só existe na prévia; o app é montado sem ele.

| Lugar, nível alto | Cena | Sombras | Reflexo | Chamadas |
| --- | --- | --- | --- | --- |
| rua do mercado | 985 mil | 889 mil | 0 | 679 |
| a mesma, na chuva | 957 mil | 918 mil | 661 mil | 985 |
| praia | 506 mil | 445 mil | 332 mil | 308 |
| noite | 701 mil | 673 mil | 0 | 499 |
| tarde | 1.298 mil | 944 mil | 0 | 864 |
| Magdala | 1.198 mil | 909 mil | 0 | 775 |
| perto da casa | 1.260 mil | 1.228 mil | 0 | 935 |
| pães | 524 mil | 227 mil | 259 mil | 320 |
| sinagoga | 1.042 mil | 478 mil | 325 mil | 696 |

A meta do nível alto é 800 mil na cena, 700 chamadas e 250 MB. Seis destes nove lugares passam dos 800 mil, e quatro passam das 700 chamadas.

**Memória, estimada na rua do mercado:** 443 MB no essencial, 602 no alto e 1.062 no ultra, mais uns 375 MB de listas no processador. São os bytes de cada buffer e textura que o app criou, contados como no aparelho (ASTC 4×4).

**Processador deste PC, nível alto, 600 quadros, com outras tarefas rodando:** mediana de 4,1 a 5,6 ms por quadro e 95% entre 7,8 e 9,8 ms, em quatro lugares. Na rua, um quadro em cada sete custa uns 5 ms a mais: os quatro
discípulos, a mais de 55 m, movem o corpo todos no mesmo quadro.

**Achados:** o capim manda de 43 a 106 mil triângulos por quadro e, nos cinco lugares conferidos (rua, casa, tarde, Magdala e praia), nenhum aparece, porque ali não cresce nada; as folhas das portas são desenhadas todas, vistas ou não;
um cesto de perto tem 32.590 triângulos; as casas com todas as pedras entram também na sombra, com 12,7 vezes os triângulos das paredes lisas.

**Verificação:** 16 fotos com e sem a contagem, idênticas byte a byte; a da praia só foi tirada com ela. Tipos do app sem erro na montagem final. **Limites:** números deste PC; em iPhone físico, **sem medição**. Horas e tokens: **sem medição**.

## 27/12/2026, 15h20 · iPhone em Swift: a cena dentro das metas de projeto (Claude, ramo `claude/ios-junto`)

As metas da seção 6 de `ios/ARQUITETURA.md` (alto: 800 mil triângulos na cena, 700 chamadas, 250 MB de cenário) foram alcançadas nos dezessete lugares fixos, **contadas na prévia deste PC**. São metas de projeto: ninguém mediu
um iPhone. Três dos dezessete são do nível essencial, que não tem meta própria; a memória do alto e do ultra foi estimada em doze.

| Lugar | Cena | Sombras | Reflexo | Chamadas | Diferença média / maior local (de 255) |
| --- | --- | --- | --- | --- | --- |
| rua do mercado, alto | 985 → 482 mil | 889 → 620 mil | 0 | 679 → 439 | 0,62 / 8,2 |
| perto da casa, alto | 1.260 → 542 mil | 1.228 → 834 mil | 0 | 935 → 496 | 0,83 / 6,1 |
| tarde, alto | 1.298 → 669 mil | 944 → 577 mil | 0 | 864 → 430 | 0,54 / 10,0 |
| Magdala, alto | 1.198 → 783 mil | 909 → 679 mil | 0 | 775 → 491 | 0,78 / 5,2 |
| rua alta, alto | 880 → 504 mil | 797 → 523 mil | 0 | 579 → 394 | 0,74 / 5,2 |
| noite, alto | 701 → 328 mil | 673 → 435 mil | 0 | 499 → 320 | 0,57 / 14,4 |
| praia, alto | 506 → 263 mil | 445 → 305 mil | 332 → 135 mil | 308 → 221 | 0,13 / 1,8 |
| rua do mercado, chuva, alto | 957 → 485 mil | 918 → 653 mil | 661 → 307 mil | 985 → 613 | 0,49 / 6,6 |
| rua do mercado, temporal, alto | 959 → 489 mil | 918 → 653 mil | 661 → 307 mil | 985 → 613 | 0,48 / 6,6 |
| pães, alto | 524 → 454 mil | 227 → 211 mil | 259 → 152 mil | 320 → 251 | 0,20 / 4,5 |
| sinagoga, alto | 1.042 → 585 mil | 478 → 253 mil | 325 → 141 mil | 696 → 272 | 0,50 / 4,3 |
| rua do mercado, essencial | 768 → 365 mil | 740 → 478 mil | 0 | 539 → 379 | 0,62 / 6,1 |
| rua do mercado, chuva, essencial | 736 → 365 mil | 732 → 478 mil | 0 | 535 → 379 | 0,43 / 5,7 |
| pães, essencial | 405 → 335 mil | 160 → 145 mil | 0 | 180 → 154 | 0,21 / 4,7 |
| rua do mercado, ultra | 1.303 → 630 mil | 1.011 → 728 mil | 0 | 793 → 481 | 0,59 / 6,2 |
| rua do mercado, chuva, ultra | 1.196 → 634 mil | 1.056 → 776 mil | 823 → 364 mil | 1.143 → 674 | 0,51 / 5,1 |
| pães, ultra | 719 → 618 mil | 386 → 339 mil | 259 → 152 mil | 320 → 251 | 0,18 / 4,5 |

**Memória da placa, estimada** (bytes de cada buffer e textura, em MB; "cenário" é tudo menos corpos e alvos de tela):

| Rua do mercado | Cenário, antes → agora | Meta | Tudo, antes → agora | Listas no processador |
| --- | --- | --- | --- | --- |
| essencial | 307 → 208 | | 443 → 344 | 372 → 311 |
| alto | 400 → 241 | 250 | 602 → 444 | 375 → 315 |
| ultra | 560 → 326 | 350 | 1.062 → 828 | 384 → 324 |

Em nove outros lugares, no alto, o cenário fica entre 224 MB (pães) e 248 MB (Magdala).

**O que mudou, um commit por corte:**

- `fa6a38f` Paredes, chão e lago divididos em partes, cada uma só onde a passagem a vê. Capim só onde cresce. Na sombra, a casa de paredes lisas no lugar de cada pedra.
- `ffa07af`, `e2aebbb` Pessoas da mesma forma, plantas do mesmo tipo, toldos e peças repetidas numa chamada só.
- `e9b8dfe`, `c1e459d` Vila e região dividem as mesmas imagens; as pedras dos monumentos são feitas quando ele chega perto.
- `e0d60a1`, `6db0495`, `d016ec0` A água desenha as pessoas um degrau mais simples, nada do que fica debaixo dela, e na rua molhada nada além das casas que ela já mostrava.
- `70f99a5`, `8fcb6b5`, `e116c1c` Vértices repetidos guardados uma vez, folhas, chão, cores das casas e céu em blocos ASTC, e o mapa das estradas sem o que nunca é lido.
- `fb4e232` O orçamento por lugar. `13cd13f` O que as paredes escondem é decidido com um terço do trabalho.

**Como verifiquei, neste PC:**

- Os dezessete lugares fotografados antes e depois. Os cortes de malha e de chamadas (os cinco primeiros) dão fotos idênticas byte a byte; a diferença da tabela vem quase toda das imagens em blocos. Olhei os pares e não vi diferença.
  Folhas lado a lado em `D:/BentoLabs/90-Trabalho-temporario/gta-ramos/junto/folhas-corte/`.
- Onze caminhadas de dez segundos (671 quadros). Média de 0,16 a 0,71; um quadradinho de 16 × 16 chega a variar 20 de um quadro para o outro, nas manchas de sol entre as folhas: a borda da mancha muda de forma.
  Olhei os piores trechos quadro a quadro: nada aparece nem some de repente.
- O orçamento virou conferência: `bash ios/tools/previa/previa.sh orcamento` conta catorze lugares e reprova o que passar. Vi cada um reprovar uma vez em cada quantidade, com o limite logo abaixo do que ele gasta.
- A suíte inteira rodou uma vez, em `13cd13f`: 126 classes, 671 testes passaram e **1 falhou**, `ClothStopTests.testTheRobeLiesDownWithHim` (a túnica na cama). Ele lê a malha privada da oficina, que nesta pasta é a de 23/12,
  anterior à saia nova que o teste espera. Com a malha que o jogo usa (`HEROI=jesus-medio`), as classes que leem esse arquivo passam: 20 testes, nenhuma falha. Não troquei o arquivo: é do ramo da roupa. Depois disso só mudou um
  teste, dividido em contas curtas para o compilador do Mac (`b098b51`), e a classe dele passou. Tipos do app sem erro, só os dois avisos já conhecidos, conferidos no Linux e não no Mac.

**Tempo do processador, neste PC** (i7-13700F, com outros programas rodando; mediana de três rodadas de 600 quadros, em ms, antes → agora):

| Lugar | Preparar o quadro | Montar os passes |
| --- | --- | --- |
| perto da casa | 1,0 → 1,4 | 0,4 → 1,5 |
| sinagoga | 1,1 → 1,2 | 0,4 → 1,1 |
| Magdala | 1,3 → 1,3 | 0,5 → 1,0 |
| rua na chuva | 1,3 → 1,0 | 0,6 → 1,0 |

Medir mostrou um custo que eu não tinha visto: desenhar as paredes no quadro que esconde levava a preparação a 2,7–3,5 ms. Agora os quadradinhos são preenchidos oito de cada vez, e as paredes vistas do sol só são refeitas quando o
sol dá um passo, uma parede muda ou ele anda. Dezessete fotos e cinco caminhadas iguais byte a byte. Montar os passes ainda custa de 0,4 a 1,1 ms a mais do que antes: é a conferência do que se vê. Se num iPhone a placa ganha mais do que
isso, só um iPhone responde.

**Tentativas rejeitadas:**

- As imagens de relevo das casas em blocos: a parede da rua alta perdia juntas entre as pedras (15 de 255 num ponto). Ficaram inteiras, e o céu foi comprimido no lugar delas.
- Encurtar o alcance do reflexo também no lago: um barco distante perdia parte do reflexo. Vale só para a rua molhada.
- A malha simples de Jesus na sombra e no reflexo: o pano dele é escrito na malha fina, que é do ramo `claude/ios-roupa`.
- Espalhar os quatro discípulos por quadros diferentes (o pico de 5 ms de um quadro em sete): mexe no corpo e no pano deles, dos outros dois ramos. **Continua aberto.**
- Reduzir o raio das casas com todas as pedras: não foi preciso, e a pedra apareceria na frente de quem joga.

**Limites:** números deste PC; em iPhone físico, **sem medição** de quadros, calor ou memória. A contagem vale para esses lugares: num canto molhado do pátio, fora da lista, cena e reflexo juntos ainda somam 965 mil triângulos e 715
chamadas. Depois de um salto pelo mapa, os monumentos ficam lisos até as pedras serem feitas. A memória é estimada 3 a 5 segundos depois de chegar, e não numa caminhada longa. Horas e tokens: **sem medição**.

## 27/12/2026, 16h40 · iPhone em Swift: o que podia estragar a primeira abertura num iPhone (Claude, ramo `claude/ios-junto`)

Um colega leu o código e apontou nove riscos para o dia em que Alex instalar o jogo pelo Xcode. Cada um foi conferido antes de mexer. Oito valiam como descritos. O da memória valia em parte.
**Nada disto rodou num Mac nem num iPhone.** Os scripts rodaram aqui, numa cópia descartável, com imitações das ferramentas da Apple. Os números são deste PC.

| Risco | Conferi | Conserto |
| --- | --- | --- |
| Modelo privado velho, faltando ou cortado só aparecia no celular, e a mensagem culpava o celular | valia: um `jesus.glb` de um byte dava "Tudo pronto" | `2859c92` confere tamanho e SHA-256 dos 79 e diz o nome de cada um; o Xcode também avisa ao apertar ▶; a mensagem do jogo diz qual arquivo falta |
| Depois de escolher a equipe, o script parava e o `git pull` podia recusar | valia | `38cdc49` `.teste` e a equipe moram em `ios/Equipe.xcconfig`, fora do Git; `preparar-mac.sh --atualizar` |
| Sem o Xcode, ou com ele não escolhido, o pedido era o errado | valia | `267424f` diz qual dos três casos é, com a linha para colar |
| A plataforma iOS do Xcode não era conferida | valia | `f2cdae9` baixa se faltar; o guia fala dela |
| Memória sem nenhuma defesa | em parte, ver abaixo | `5a4dc3c`, `9eab7e1`, `bc36ba2` |
| Calor e lentidão sem resposta | valia: o essencial não tinha para onde descer | `7abbc3a` |
| Dedo na beirada saía do jogo | valia | `1ae6f00` a primeira passada só mostra a barra |
| A tela apagava sozinha | valia | `3b9dc99` acesa ao carregar e ao jogar; no menu pode apagar |
| O cenário não era assado de novo numa atualização | valia | `63afd93` carimbo das fontes; o que parou no meio recomeça |

**Memória, neste PC, nível essencial, rua do mercado:**

- O processo inteiro da prévia foi de 963 para 889 MB, três medidas de cada, com 2 MB de variação. Ele inclui a placa de vídeo em software, então não é o que um iPhone vai gastar; vale a diferença, 74 MB.
- As listas no processador foram de 311 para 272 MB (no alto, de 315 para 276). A placa não mudou: 347 e 447 MB. Os números do apontamento (443 e 602) eram de antes dos cortes de hoje.
- O que saiu só servia para montar o cenário: o arquivo da região aberto (34,5 MB) e fechado (16 MB), e as listas de peças e plantas. Quatro fotos nos dois níveis mais baixos, idênticas ponto a ponto.
- Se o iOS avisa que falta memória, ficam só as paredes à vista: na rua do mercado, de 21,4 para 9,7 MB.
- O `-medir` agora mostra os MB livres e o calor. É ele que vai dizer, no primeiro dia, se 3 ou 4 GB bastam. O guia ensina a ligar.

**Calor e lentidão:** morno, a imagem encolhe 8%; quente, vale o nível de baixo, e o essencial ganhou um degrau próprio (metade da resolução, menos plantas); crítico ou em Pouca Energia, 30 quadros. Três segundos seguidos com
quadros perdidos e a placa ocupada encolhem a imagem 10%, até 70%. Ela volta devagar, e espera mais onde já falhou. A qualidade escolhida em Ajustes muda nitidez e quadros na hora; as texturas, na próxima abertura.

**Como verifiquei:**

- Os defeitos dos scripts foram reproduzidos antes do conserto, com a saída errada na tela, e refeitos depois.
- Onze testes novos. Com o comportamento antigo de volta, oito deles falham; os outros três guardam o que não devia mudar.
- A suíte inteira rodou uma vez, em `bc36ba2`: 127 classes, 682 testes passaram e **1 falhou**, `ClothStopTests.testTheRobeLiesDownWithHim`, a mesma falha já registrada na entrada anterior (a malha da oficina desta pasta é antiga; é do ramo da roupa).
- O roteiro do Mac, já pronto, rodou mais uma vez na cópia descartável: tudo certo; com um modelo cortado; e sem a plataforma iOS, com a equipe escolhida no projeto. Cada caso deu a mensagem certa.
- Tipos do app sem erro, só os dois avisos já conhecidos, também na versão da loja. Conferidos no Linux e não no Mac.

**Tentativas rejeitadas:**

- Guardar menos paredes nos aparelhos de 3 e 4 GB. O apontamento falava em 144 MB; medi o depósito inteiro: de 20 a 28 MB. O ganho seria de até 13 MB, e as paredes chegariam atrasadas na frente de quem joga. Ficou só para o aviso do iOS.
- A primeira versão desse aviso esquecia só o que ele deixou para trás. O teste mostrou que não liberava nada: a lista do que ele pode alcançar logo já enche o depósito sozinha.
- Decidir só pelo tempo da placa: uma placa com folga baixa o próprio relógio e parece lenta. Agora precisa também faltar quadro.
- Tirar as listas do jogo e parar aí: o processo só caiu 49 MB. A regra do capim guardava o mundo inteiro dentro dela, e a contagem de objetos não vê isso. Achei porque medi o processo.

**Limites:**

- Os arquivos agora são lidos mapeados, o que no iPhone não conta como memória do jogo, pelo que a Apple descreve. Neste Linux nenhum apareceu mapeado: o ganho **não foi visto**.
- Se a menor imagem ainda perder quadros, o jogo não cai sozinho de 60 para 30. O alcance do capim e as sombras continuam os da abertura.
- O pico durante a abertura não mudou de forma que eu possa afirmar. O maior bloco que sobra é a lista de peças da vila, 42 MB.
- Sair do jogo durante a abertura já está tratado no ramo `claude/ios-nativo-swift-250a68`, e não aqui. Dali copiei, com o mesmo texto, os consertos da beirada, da tela acesa e a linha do `-medir`, para a junção ser simples.

Horas e tokens: **sem medição**.

## 27/12/2026, 19h30 · iPhone em Swift: a borda da sombra abre com a distância (Claude, ramo `claude/ios-luz`)

Das doze técnicas de imagem que Alex mandou adaptar, esta é a das sombras suaves. Toda sombra tinha a borda da mesma largura. Agora ela é nítida no pé e na base da parede, e macia sob toldo, varal, oliveira e palmeira.

**Como ficou** (`nearLight` e `evened` em `Shaders.metal`, números em `QualitySettings`):

- No mapa de perto, até 24 m do herói, cada ponto procura primeiro quem faz a sombra e mede a distância. A borda abre 2 cm por metro, até 25 cm do meio dela.
- Depois lê a sombra em pontos espalhados num disco desse tamanho. O chão inclinado entra na conta, para a parede não sujar nem vazar luz.
- Quatro pontos vizinhos da tela dividem o trabalho e juntam o que viram. Não sobra grão fixo na tela que pudesse nadar quando ele anda.
- Fora dos 24 m, no reflexo da água e no nível essencial, tudo continua como era.

| Nível | Leituras do mapa por ponto ao sol, antes | Agora (procura + borda) |
| --- | --- | --- |
| essencial | 4 | 4 |
| alto | 9 | 6 + 8 = 14 |
| ultra | 9 | 8 + 12 = 20 |
| máximo | 16 | 12 + 16 = 28 |

Nenhum passe novo e nenhuma textura nova. No calor e em Pouca Energia, valem as contas do nível de baixo.

**Como verifiquei:**

- Folha antes e depois em sete pares, mesmo lugar, hora e quadro: rua do mercado às 9 h e perto do pôr do sol, mureta, árvore, sala com a porta aberta e praça da praia. Fica fora do Git: `gta-ramos/luz/folhas/sombras.jpg`. O claro médio da rua às 9 h foi de 83,3 para 82,9 em 255.
- Dezesseis quadros seguidos com a câmera parada e ele passando, no nível alto: o tremor nas bordas não aumentou. Na área do toldo, o 1% pior foi de 6,5 para 4,3 em 255; na borda mais marcada, de 8,7 para 5,5.
- Seis quadros seguidos com a câmera do jogo, sob a oliveira, vistos lado a lado: sem grão.
- Também vistos: sol a 7 graus, pátio do Templo e nado no lago.
- Um teste novo prende os números por nível, e outro mudou para cobrar a economia no calor. O novo falhou quando dei leituras ao essencial.
- Tipos do app conferidos no Linux, só com os avisos antigos.

**Tentativas rejeitadas:**

- Borda de 3 cm por metro, até 32 cm: a sombra dos postes finos sumia do chão.
- 1,2 cm por metro, até 16 cm: quase igual a antes numa tela de celular.
- Juntar os vizinhos com as funções de quadra da placa: daria no mesmo, com mais risco em aparelho e simulador. Ficaram as derivadas.

**Limites:**

- Tempo de placa: **sem medição**. Só a prévia neste PC rodou; nenhum iPhone e nenhum Xcode viu este código.
- A prévia não tem MSAA de verdade. Precisei ensinar a ela a derivada de uma derivada. No essencial, com isso, as paredes mudaram 0,1 em 255 em média, sem diferença que eu veja. Acredito que seja da prévia, e não provei.
- A borda é muito mais larga que a do sol de verdade (perto de 1 cm por metro), para aparecer no celular.
- As manchinhas de sol entre as folhas da oliveira ficaram menos recortadas.
- O recorte em serra na lateral dos degraus das casas já existia e continua.

Horas e tokens: **sem medição**.

## 27/12/2026, 21h05 · iPhone em Swift: o sol aparece na poeira do ar (Claude, ramo `claude/ios-luz`)

Segunda técnica da lista neste ramo, a luz volumétrica. O sol baixo agora mostra a poeira entre as casas, sob o toldo e a oliveira, e no quarto com a porta aberta. Ao meio-dia quase some. Com chuva, nuvem fechada ou lua não existe.

**Como ficou** (`litAir` em `Shaders.metal`, `airLooks` em `QualitySettings`, `dust` em `DayLight`):

- Do olho até cada ponto, por no máximo 38 m, o jogo pergunta várias vezes ao mapa de sombras se ali bate sol. A soma entra na imagem antes da curva de tons.
- A conta roda no passe da sombra de contato, que já usa metade da largura e da altura. Dezesseis pontos vizinhos começam em distâncias diferentes, e o passe seguinte junta os dezesseis sem misturar o que está perto com o que está longe.
- O ar é mais grosso junto ao chão, desigual, e anda com o vento. Contra o sol ele brilha mais. Quanto mais poeira na frente, menos cada metro soma, para não virar farol.
- Um raio inteiro ao sol conta pouco: isso já é a névoa que existia. O que aparece é a diferença entre sol e sombra.
- Dentro do quarto o ar conta mais, em qualquer hora com sol.

| Nível | Leituras do mapa por ponto da meia imagem | Por ponto da imagem |
| --- | --- | --- |
| essencial | 0 | 0 |
| alto | 10 | 2,5 |
| ultra | 14 | 3,5 |
| máximo | 20 | 5 |

Cada leitura leva junto um cálculo de ruído. Nenhum passe novo. As duas imagens de meia resolução passaram de 4 para 8 bytes por ponto: pela conta, até 3,2 MB a mais no alto, 4,6 no ultra e 6 no máximo. No calor e em Pouca Energia valem os números do nível de baixo.

**Como verifiquei:**

- Folha com dez pares, mesmo lugar, hora e quadro, fora do Git: `gta-ramos/luz/folhas/luz-na-poeira.jpg`. Outra, `as-duas-tecnicas.jpg`, vai da versão sem mexer até o fim das duas técnicas.
- Contra os quadros `look-f`, `g` e `h` do filme de Alex, medidos do mesmo jeito: lá os 5% mais escuros ficam entre 24 e 28 em 255, e o contraste entre 40 e 48. Na rua às 17h18 fomos de 11 para 24, e de 50 para 47. São cenas diferentes, então isso é só um rumo.
- Igual à versão anterior, ponto a ponto, no essencial e à noite. Na chuva, diferença máxima de 1 em 255.
- Dezesseis quadros seguidos no nível alto. Com a câmera parada, a luz nova treme 0,01 em 255 no quarto e 0,23 na rua com gente passando. Com a câmera do jogo andando, o tremor da imagem inteira não aumentou. Recortes ampliados: sem grão, sem halo em volta de gente e postes.
- O caminho do simulador rodou numa cópia da prévia fora do repositório. A imagem saiu igual, menos em pontos soltos nas beiradas. A prévia não sabia gravar profundidade por ponto; ensinei só à cópia.
- Dois testes novos e um ampliado. Quebrei as regras de propósito e os três falharam. Depois, a bateria inteira: 666 passaram, nenhum falhou.
- `previa.sh orcamento`: os catorze lugares cabem, sem mexer em limite.

**Tentativas rejeitadas:**

- A primeira versão somava todo o ar ao sol: um véu cinza na rua às 9 h e um clarão de farol contra o sol.
- Engrossar o ar também sob a varanda: parecia fumaça.
- Força total com o sol no horizonte: às 18h30 a vila ficava dentro de uma névoa vermelha. Agora a poeira cede quando o sol está quase deitado.
- Sem cuidado fora do mapa de sombras: com a câmera a 273 m dele, aparecia luz falsa. Agora ali não há poeira, e a imagem é a de antes.

**Limites:**

- Tempo de placa: **sem medição**. Nenhum iPhone e nenhum Xcode viu este código. O MetalFX não roda na prévia; só conferi os tipos.
- Na maior parte da rua o efeito se lê como ar quente e empoeirado. Raios separados aparecem sob a oliveira e no quarto, e são discretos.
- Olhando contra o sol às 17h12, a parede da direita ainda perde contraste. No campo das palmeiras os 5% mais escuros foram a 36, mais claros que os do filme.
- A luz não atravessa folha nem pano: ou passa ou não passa, como no mapa de sombras. Sombra de nuvem quebrada não corta a poeira.
- Os quadros seguidos foram feitos antes dos dois últimos ajustes, o do horizonte e o de fora do mapa. Conferi que nenhum dos dois muda a imagem no lugar do toldo; nos outros não repeti.

Horas e tokens: **sem medição**.

## 27/12/2026, 23h20 · iPhone em Swift: as pegadas afundam no chão (Claude, ramo `claude/ios-luz`)

Terceira técnica da lista neste ramo. O pé dele agora deixa marca na areia, na poeira da rua e na beira molhada do lago, no lugar e no momento em que a sola apoia de verdade. Os passantes, os discípulos, as pessoas das cenas e o burro montado também deixam, perto da câmera.

**Como ficou** (`Footprints` e `Steps` em GTACore, `troddenAt` em `Shaders.metal`, `footprints` em `QualitySettings`):

- O andar gravado já sabe quando cada sola está plantada. Na hora em que ela desce, fica uma marca do pé esquerdo ou do direito, com o rumo do pé. Quem está parado não deixa nada.
- A marca é um relevo: fundo chato, parede, e uma borda baixa de areia empurrada. A sombra da parede cai para dentro. São 14 mm na rua, 18 mm na areia seca e 12 mm na areia úmida.
- Na poeira o fundo escurece 21%. Na areia úmida, até 46%, e bem junto da água ele brilha.
- Some com o tempo: 170 s na praia, 75 s na poeira. A lâmina da onda e a chuva apagam antes. Nenhuma some de um golpe.
- Só terra nua guarda marca. Telhado, cais, degrau, quarto e sala não guardam. Pedra, calçamento e seixo cortam a marca no próprio desenho do chão.
- O casco do burro montado deixa uma marca redonda.

| Nível | Marcas ao mesmo tempo |
| --- | --- |
| essencial | 0 |
| alto | 96 |
| ultra | 160 |
| máximo | 240 |

Custo: nenhum passe novo e nenhuma textura nova. O chão lê uma tabela de 48 por 48 quadrados de meio metro, e no máximo quatro marcas por ponto, só onde há marca. A tabela ocupa 17 KB por quadro. No calor e em Pouca Energia valem os números do nível de baixo.

**Como verifiquei:**

- Folha com cinco pares, mesmo lugar, hora e quadro, fora do Git: `gta-ramos/luz/folhas/pegadas.jpg`.
- No essencial, duas imagens iguais às de antes, ponto a ponto.
- Dezesseis quadros seguidos no nível alto, na praia e na rua. As marcas ficam presas ao chão enquanto a câmera anda. O tremor da imagem inteira foi de 8,09 para 8,22 na praia e de 9,92 para 9,97 na rua (de 255). Quase todo ele é a própria câmera andando.
- Oito testes novos de pegadas, um novo de nível e o do calor ampliado. Quebrei as regras de propósito e sete deles falharam. Com as regras de volta, todos passaram.
- O teste do jogo inteiro anda na rua, sobe num telhado e entra num quarto. Ele mostrou que na rua a sola fica até 6 cm fora do mapa do terreno; a primeira tolerância, de 4,5 cm, perdia passos.

**Tentativas rejeitadas:**

- Marca de 5,5 mm e 13% mais escura na rua: não se via.
- Parede larga, de 2,2 cm, na areia: parecia um sulco, não uma sola.
- Contorno muito irregular: o calcanhar saía em bloco. Ficou com pouco mais da metade daquilo.
- Apagar as marcas mais velhas pela conta de quantas havia: elas sumiam cedo. Agora só começam a ceder depois de 55% do limite.

**Limites:**

- Tempo de placa: **sem medição**. Nenhum iPhone e nenhum Xcode viu este código.
- A câmera do jogo corta o chão logo atrás dele. Andando para a frente, quem joga quase não vê as próprias pegadas: elas aparecem quando ele volta, vira ou para, e nas marcas dos outros.
- Na sombra da rua às 9 h a marca é discreta. Ao sol baixo e na areia ela é clara.
- Galinhas e burros soltos não deixam marca. A marca não muda a silhueta do chão, só a luz.
- Na beira molhada, a espuma acaba numa linha reta e dura sobre a areia. Já era assim antes; não mexi.

Horas e tokens: **sem medição**.

## 28/12/2026, 02h20 · iPhone em Swift: poeira nos passos e ciscos no feixe de sol (Claude, ramo `claude/ios-luz`)

Quarta técnica da lista neste ramo, as partículas. Cada passo em terra batida e seca levanta um pouco de pó. Quando ele corre ou para de repente, levanta mais. E no feixe de sol, na rua ou no quarto, agora flutuam ciscos.

**Como ficou** (`StepDust.swift`, `Steps.swift`, `puffVertex` e `moteVertex` em `Shaders.metal`):

- O pó nasce onde a sola apoia, no mesmo instante da pegada. Andando é uma nuvem pequena. Correndo são três, jogadas para trás e para os lados. Parando de uma corrida são cinco, jogadas para a frente.
- Vale também para quem anda perto da câmera, para o burro montado, casco por casco, e para os burros soltos, a cada meio metro.
- Só terra seca e nua dá pó. Molhado, mato, telhado, píer e piso de casa não dão. O mapa do solo decide.
- A nuvem é rasgada por ruído, cresce, sobe pouco, anda com o vento e some sem salto. Perto do chão ela se desfaz aos poucos, sem linha de corte.
- Os ciscos só aparecem onde bate sol e o ar ao lado está na sombra. Numa praça aberta não aparece nenhum. No quarto brilham mais.

| Nível | Nuvens, no máximo | Ciscos em volta da câmera |
| --- | --- | --- |
| essencial | 0 | 0 |
| alto | 30 | 300 |
| ultra | 48 | 500 |
| máximo | 64 | 900 |

Custo: nenhum passe e nenhuma textura. A nuvem calcula três ruídos por ponto coberto e nenhuma leitura de sombra por ponto; o sol é lido nos vértices, três vezes por vértice da nuvem e até quatro por vértice do cisco. São 2 KB por quadro. No calor e em Pouca Energia valem os números do nível de baixo.

**Como verifiquei:**

- Folha com oito pares, mesmo lugar, hora e quadro, fora do Git: `gta-ramos/luz/folhas/poeira.jpg`.
- No essencial, duas imagens iguais às de antes, ponto a ponto. Na chuva nenhuma nuvem subiu.
- Dezesseis quadros seguidos no nível alto, com a câmera parada. No recorte do chão com as nuvens, o tremor foi de 0,532 para 0,535 em 255. No quarto e sob o toldo não mudou até a segunda casa.
- Sete testes novos da poeira, um novo de nível, e os do calor e das pegadas ampliados. Quebrei seis regras de propósito e sete testes falharam. Com as regras de volta, todos passaram.
- A conferência de tipos do app só mostra os dois avisos antigos.

**Tentativas rejeitadas:**

- Nuvens largas desde o começo: parecia neblina, e a sombra dos postes virava listra no ar.
- Nuvens densas na corrida: pareciam algodão, com um corte reto na beira do quadrado. Agora são mais finas e chegam a zero antes da beira.
- Andando, a primeira medida era tão fina que não se via.
- Ciscos grandes e poucos: pareciam neve. Agora são muitos e pequenos.

**Limites:**

- Tempo de placa: **sem medição**. Nenhum iPhone e nenhum Xcode viu este código.
- As carroças do jogo ficam paradas, então não levantam pó. Galinhas também não, nem a queda de um pulo.
- A nuvem se desfaz no chão, mas não em volta de um móvel ou de uma perna: ali ela é cortada pela forma do objeto.
- Os ciscos são pontos de um a dois pixels. Numa tela pequena, na rua, são discretos.
- Na praia, no lugar fotografado, a corrida não levantou pó nem na areia entre as pedras.
- O pátio do Templo tem outro desenho de cena e ficou sem poeira de passos.

Horas e tokens: **sem medição**.

## 28/12/2026, 04h05 · iPhone em Swift: a luz atravessa pano, folha e dedo (Claude, ramo `claude/ios-luz`)

Quinta técnica da lista neste ramo, o espalhamento da luz. Com o sol por trás, o toldo acende na cor dele, e a sombra das folhas aparece no pano. O mesmo vale para a vela do barco, o pano no varal, a ponta da toalha da banca, a oliveira, a palmeira e o junco. Os dedos dele ganham uma beira quente.

**O que já existia:** a luz fraca dentro da túnica dele, um brilho pequeno nas folhas da vila e a luz atravessando o capim e as plantas da campina. Toldo e vela não tinham nada: por baixo eram pano escuro.

**Como ficou** (`sunThrough` e `fleshGlow` em `Shaders.metal`, `isThin` em `Scenery.swift`, `lightThrough` em `QualitySettings`):

- `isThin` diz quais peças são pano fino com ar dos dois lados. O material não serve para isso, porque o mesmo pano cobre a cama e enche o saco. Rede, saco, cama e mesa ficaram de fora.
- O pano pergunta ao mapa de sombras pelo lado do sol. Por isso a sombra de uma folha ou de um poste cai certo no toldo visto por baixo.
- A cor que atravessa é mais funda que a do pano iluminado de frente, e cresce quando se olha contra o sol. Na folha ela puxa para o amarelo.
- Na mão, o mapa de sombras diz quanto de carne a luz atravessou. Em 6 mm perde metade. Um braço não acende; a ponta do dedo sim.

| Nível | Luz através |
| --- | --- |
| essencial | não |
| alto, ultra e máximo | sim |

Custo: nenhum passe e nenhuma textura. O pano fino visto do lado da sombra passa a ler o mapa de sombras como qualquer lugar ao sol; antes ali não lia. A pele dele no lado da sombra faz quatro leituras. A folha não lê nada a mais. No calor e em Pouca Energia vale o nível de baixo.

**Como verifiquei:**

- Folha com nove pares, mesmo lugar, hora e quadro, fora do Git: `gta-ramos/luz/folhas/luz-atraves.jpg`.
- O lado da sombra continuou escuro. Na rua às 17h18, os 5% mais escuros foram de 22,9 para 22,6 em 255, e o contraste de 48,1 para 49,3.
- No essencial, duas imagens iguais às de antes, ponto a ponto.
- Dezesseis quadros seguidos no nível alto, câmera parada. O tremor foi de 0,502 para 0,507 em 255 na praia com as velas, de 0,343 para 0,356 embaixo da oliveira e de 0,232 para 0,229 sob o toldo.
- Dois testes novos e o do calor ampliado. Quebrei as três regras de propósito e os três falharam. Com as regras de volta, a bateria inteira: 685 passaram, nenhum falhou.
- A conferência de tipos do app só mostra os dois avisos antigos.
- `previa.sh orcamento`: os catorze lugares cabem, sem mexer em limite. Vale para as pegadas, a poeira e a luz através juntas.
- O caminho do simulador rodou numa cópia da prévia fora do repositório, já apagada: rua com poeira, toldo, quarto e praia com pegadas. Tudo aparece. A diferença média para o caminho normal foi de 0,25 a 0,76 em 255.

**Tentativas rejeitadas:**

- Orelha, pescoço e mão de quem passa: acendiam também a touca, o cabelo e a barba. A sombra dessas pessoas no mapa é mais simples que o corpo, então a espessura medida não vale. Tirei.
- A primeira cor de pele aceitava o linho da túnica dele, que ficou com riscas laranja. A faixa agora é mais estreita.
- Dedos inteiros laranja: a luz atravessava 9 mm. Baixei para 6 mm e três quartos da força.

**Limites:**

- Tempo de placa: **sem medição**. Nenhum iPhone e nenhum Xcode viu este código.
- A orelha dele fica embaixo do cabelo, e a orelha de quem passa não acende. O pedido falava em orelhas: isso não está feito.
- A roupa de quem passa também não deixa a luz atravessar.
- O pátio do Templo não usa isso.
- O pano aceso não joga luz colorida no chão nem em quem está embaixo.
- Às 9 h quase não muda: o sol está alto e a câmera olha com ele.
- No quarto fotografado não há pano contra o sol, então ali só mudou a beira da mão.

Horas e tokens: **sem medição**.

## 28/12/2026, 05h45 · iPhone em Swift: o que passa depressa pela câmera se borra (Claude, ramo `claude/ios-luz`)

Sexta técnica da lista neste ramo, o desfoque de movimento. Na corrida, no jumento, no barco à vela e nas viradas rápidas, a borda da imagem corre um pouco, como no cinema. Ele, o jumento, o barco e quem o segue ficam nítidos. Andando quase nada muda; parado, nada.

**Como ficou** (`OpenShutter.swift` no núcleo, `drawnOut` em `Shaders.metal`):

- Só conta o movimento da câmera. O cálculo parte da profundidade da cena e das duas câmeras, a deste quadro e a do anterior, medidas a partir do olho. Por isso a origem das matrizes, que anda de 256 em 256 m, não entra na conta.
- O obturador fica aberto 1/240 de segundo, um quarto de quadro a 60 por segundo, também quando o aparelho cai para 30. Com a câmera longe, como no barco, fica até o dobro: sem isso a água parecia parada. Nos cantos da tela, também o dobro do meio.
- Ele e o que vai com ele têm uma caixa invisível em volta. Dentro dela nada se borra, e o que está atrás não recebe a cor dele. Assim não aparece halo no contorno.
- Na água vale a superfície do lago, porque a profundidade ali é a do fundo.
- Não há desfoque no primeiro quadro, depois de uma pausa, quando a tela gira, quando a lente muda de repente nem quando a câmera corta de lugar.
- Ajustes ganhou a chave "Desfoque de movimento", ligada de início. Com Reduzir Movimento ligado no iPhone, o desfoque some.

| Nível | Leituras da imagem por ponto |
| --- | --- |
| essencial | 0 |
| alto | 5 |
| ultra | 6 |
| máximo | 8 |

Custo: nenhum passe e nenhuma textura; vai junto no passe de tons. Ponto que não se move paga uma leitura da profundidade. Ponto que se move paga as da tabela e, só na área da tela em volta dele, mais uma de profundidade para cada uma. São 416 bytes por quadro. No calor e em Pouca Energia vale o nível de baixo.

**Como verifiquei:**

- Folha com oito pares, mesmo lugar, hora e quadro, fora do Git: `gta-ramos/luz/folhas/desfoque.jpg`.
- Iguais ponto a ponto às imagens de antes: essencial, chave desligada, Reduzir Movimento ligado e ele parado. Andando, a diferença média foi de 0,007 em 255, no máximo 2.
- Dezesseis quadros seguidos de corrida na feira. O tremor caiu de 9,81 para 9,63 em 255, e no chão perto da câmera de 12,75 para 12,32.
- Nove testes novos do obturador, um do nível essencial e o do calor ampliado. Quebrei as regras de propósito e cada um deles falhou; com as regras de volta, passam.
- A conferência de tipos do app só mostra os dois avisos antigos.

**Tentativas rejeitadas:**

- Um quarto de quadro igual na tela toda: na corrida quase não se via. Agora a borda conta mais que o meio.
- Leituras mais separadas, para um rastro mais longo: na virada a palmeira aparecia repetida. Encurtei o rastro.
- Borda dura da caixa em volta dele: no chão se via a linha entre o nítido e o borrado. Agora passa aos poucos.
- Corte de câmera medido só pela velocidade do olho: uma virada rápida em volta dele parecia corte e perdia o desfoque.

**Limites:**

- Tempo de placa: **sem medição**. Nenhum iPhone e nenhum Xcode viu este código. Com o MetalFX só os tipos foram conferidos.
- Gente, animais e folhas não se borram pelo movimento próprio, só pelo da câmera.
- O caminho do simulador foi rodado depois, com a versão final do ramo: ver a entrada das 07h20.
- Ampliando quatro vezes a virada mais rápida, ainda se veem listras finas na folha da palmeira.
- No barco o efeito é discreto e aparece na esteira.
- Quem passa muito perto dele também fica nítido, porque cai na mesma caixa.

Horas e tokens: **sem medição**.

## 28/12/2026, 06h50 · iPhone em Swift: último olhar nas doze técnicas juntas (Claude, ramo `claude/ios-luz`)

Com tudo ligado ao mesmo tempo, duas coisas tinham passado do ponto. A poeira ao sol cobria também o que está perto da câmera, e os pretos da rua ficavam lavados. E a sombra fina dos postes e das cordas sumia do chão, porque a borda larga a dissolvia. Corrigi as duas. O resto ficou como estava.

**Como olhei:** rua da feira, praia, toldos e quarto, perto do pôr do sol e às 9 h, mais a oliveira, a fresta entre casas e o campo com palmeiras, ao lado de três quadros do filme. Medi também os tons. O número é o brilho, de 0 a 255, abaixo do qual ficam os 5% mais escuros da imagem:

| Lugar | antes do ramo | com as técnicas | agora |
| --- | --- | --- | --- |
| Rua, 17h12 | 10 | 26 | 18 |
| Rua, 9 h | 8 | 16 | 13 |
| Toldos, 17h12 | 12 | 23 | 18 |
| Toldos, 9 h | 13 | 28 | 19 |
| Praia, 17h12 | 17 | 24 | 20 |
| Oliveira, 17h12 | 9 | 30 | 21 |
| Campo com palmeiras, 17h12 | 13 | 36 | 27 |

Nos três quadros do filme esse número fica entre 23 e 27. Na rua fiquei um pouco abaixo de propósito: ali o véu caía em cima dele e das pessoas da frente, e no filme a névoa só aparece no fundo da rua.

**O que mudou** (`Shaders.metal`):

- `litAir`: ao ar livre, a poeira até 2 m da câmera conta 35%, e chega ao valor inteiro aos 10 m. No fundo da rua ela dura um pouco mais. Dentro de casa quase nada mudou: no máximo 4 em 255.
- `nearLight`: quando pouca coisa tapa o sol em volta do ponto, como um poste ou uma corda, a borda da sombra fica até 70% mais estreita. Toldo, casa e copa de árvore continuam com a borda larga.
- Custo: nenhuma leitura a mais e nenhuma textura. No essencial nada muda.

**Como verifiquei:**

- Folhas, fora do Git: `gta-ramos/luz/folhas/ultimo-olhar.jpg` (antes e depois desta etapa) e `gta-ramos/luz/folhas/antes-e-agora.jpg` (o ramo inteiro, oito pares, fotos de 1080 de largura).
- Essencial igual ponto a ponto ao de antes. O quarto às 9 h também quase não mudou: diferença média de 0,001 em 255.
- Dezesseis quadros seguidos no alto, câmera parada. O tremor ficou em 0,08 nos toldos e 0,03 no quarto, como antes, e foi de 0,099 para 0,104 junto da oliveira.
- Doze quadros andando na rua às 9 h: 6,20 antes do ramo, 5,89 agora. Ampliei quatro quadros seguidos e as sombras não formigam.

**Tentativas rejeitadas:**

- Poeira perto da câmera a 20%: a rua ficava mais escura que o filme, 15 contra 23 a 27.
- Estreitar todas as bordas de sombra em 20%: os postes continuavam sem sombra. Voltei à largura de antes.

**Limites:**

- Nos toldos às 17h12 três sombras finas no chão continuam quase invisíveis. Acho que é porque o poste está longe delas com o sol baixo, mas não medi essa distância.
- Contra o sol, junto da oliveira, a parede da direita ainda perde contraste.
- No quarto às 9 h quase nenhuma das técnicas novas aparece: no quadro fotografado o sol não entra.
- A comparação com o filme é de tons, com enquadramentos diferentes. O gosto final é do Alex, na tela do telefone.

Horas e tokens: **sem medição**.

## 28/12/2026, 07h20 · iPhone em Swift: custo de cada técnica, folha e filme de antes e agora (Claude, ramo `claude/ios-luz`)

Fechamento da lista de doze técnicas neste ramo. Nada mudou na imagem aqui: são as contas, as provas e o material para o Alex ver.

- **Tabela de custo** na seção 6 de `ios/ARQUITETURA.md`: leituras por ponto, passes e memória, técnica por técnica e nível por nível. É contagem no código. Tempo de placa: **sem medição**.
- **Folha** `gta-ramos/luz/folhas/antes-e-agora.jpg`: rua, praia, toldos e quarto, oito pares, fotos de 1080 de largura. O quarto entrou às 16h18 e às 15 h, porque às 9 h ele quase não muda.
- **Filme** `gta-ramos/luz/folhas/corrida-na-feira-antes-e-agora.mp4`: dez segundos de corrida pela rua da feira, 17h18, lado a lado, no nível máximo, 24 quadros por segundo. É a prévia deste PC, não um iPhone.

**Como verifiquei:**

- Suíte inteira no Linux: 130 classes, 695 testes passaram, nenhum falhou.
- Conferência de tipos do app: só os dois avisos antigos, nenhum erro.
- `previa.sh orcamento`: os catorze lugares cabem, e nenhum limite foi aumentado.
- Caminho do simulador, que grava a profundidade de outro jeito: rodei numa cópia temporária da prévia, já apagada. Corrida na rua e quarto ficaram iguais ao caminho normal, menos pontos soltos nas beiradas (diferença média de 0,9 e 0,7 em 255).

**Tentativas rejeitadas:**

- Primeira montagem do filme: os pretos saíram mais fechados do que nas imagens, porque a conversão perdia a faixa de cor. Refiz e comparei um quadro com a origem.
- Primeira filmagem do "agora": parei no meio, porque a sombra dos postes mudou depois dela. O filme entregue é da versão final.

**Limites:**

- Nenhum iPhone, Xcode ou simulador da Apple rodou este ramo. A prévia não tem o MSAA nem o MetalFX de verdade. Para o MetalFX só os tipos foram conferidos.
- Gente, bichos e folhas não se borram pelo próprio movimento, só pelo da câmera.
- A câmera de abertura, que desce do céu, está em outro ramo. Não foi vista junto com a poeira nem com o borrão.

Horas e tokens: **sem medição**.
