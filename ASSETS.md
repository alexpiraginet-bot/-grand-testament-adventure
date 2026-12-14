# Malhas recebidas e divisão do trabalho

## Galileia R17, 13/12/2026

O [manifesto regional](public/world/galilee-r17.json) reúne as fontes, as coordenadas dos lugares e
o SHA-256 de [galilee-r17.bin](public/world/galilee-r17.bin). São 1.640.961 alturas em 3.281.922 bytes.
O [mapa](src/galilee-atlas.ts) usa essa mesma grade para desenhar o relevo, com as
[estradas](src/data/galilee-roads-r17.json) e as ruas geradas pelo jogo. O terreno cobre 30,72 km
de lado, incluindo o lago. As faixas externas do [horizonte](docs/TERRENO-REGIONAL.md) são cênicas.
Consulte [fontes e reprodução](docs/RELEVO-GALILEIA.md) e [licenças](LICENSE-DATA.md).

Os [seis povoados](docs/POVOADOS.md) usam as bibliotecas da R16. O cadastro regional de referência
reúne 3.483 moradores e 2.341 viajantes. As 5.824 identidades compartilham aparências, roupas e
animações. A circulação máxima seleciona até 240 pessoas em um raio de 118 m. A câmera pode mostrar
menos. Os testes de [povoados](test/galilee-towns.test.ts) e [viajantes](test/galilee-caravans.test.ts)
conferem os lotes e a população da simulação.

## Cafarnaum R16, 13/12/2026

Os recursos desta edição têm três formas de entrega. O Git contém o código, os catálogos e os
recursos da vila descritos abaixo. A preparação do jogo baixa os modelos licenciados do projeto.
A instalação particular pode receber mais três pescadores. Consulte [Créditos e licenças](ATTRIBUTION.md)
e a [licença dos dados](LICENSE-DATA.md) para identificar as condições de cada conjunto.

### Modelos Tripo fora do Git

Os GLBs gerados no Tripo pela conta de Alex, as animações e as texturas desses modelos
têm condições próprias. Os originais, exportações e versões preparadas ficam fora do controle
de versão. Os catálogos públicos registram a origem, os perfis e os SHA-256.

`npm run assets` e `npm run build` verificam os três conjuntos a seguir. Quando um arquivo
falta, a ferramenta correspondente o busca no [servidor de recursos do projeto](src/data/asset-host.json).
O tamanho e o SHA-256 devem conferir. Os totais são de arquivos em disco, somando todos os
perfis disponíveis. O jogo seleciona os modelos necessários em cada aparelho.

| Conjunto e catálogo | Diretório local | Arquivos GLB | Bytes |
|---|---|---:|---:|
| [Herói e cenário R1](src/data/tripo-assets.json), entradas `runtime` | `public/models/tripo-r1/` | 14 | 11.576.256 |
| [Galinha e jumento R8](public/fauna/SOURCES.json), [perfis aprovados](src/fauna-assets-manifest.ts) | `public/models/fauna-r8/` | 4 | 4.841.404 |
| [Simão R12](src/data/npc-assets.json), duas resoluções de textura | `public/models/npc-r12/` | 2 | 2.688.540 |

Na abertura, a [seleção do cenário](src/runtime-models.ts) pede **seis** arquivos do catálogo R1,
totalizando 6.260.272 bytes. São o herói, o barco, o muro, as pedras e duas redes.
As três casas fechadas e as cinco plantas originais permanecem no catálogo de compatibilidade.
A R16 monta habitações acessíveis e gera a vegetação no próprio cenário. O herói de produção
usa 17.481 triângulos, 65 articulações e o clipe `walk`. Em caso de falha na preparação dele,
a abertura oferece nova tentativa. A [validação do protagonista](src/character-quality.ts)
exige o esqueleto animado.

A [edição instalada](docs/ELENCO.md) admite seis GLBs adicionais de André, Tiago e João,
dois por personagem, com 11.619.396 bytes ao todo. O [catálogo local](src/data/fishermen-r16.json)
marca o conjunto com `localOnly`. O preparador particular grava os binários em
`assets-src/installed/models/elenco-r16/`, fora de `public/`. Copie esse conjunto somente
para o diretório particular da instalação. A preparação web normal dispensa esses arquivos.
O [carregador](src/cast-assets.ts) restringe o uso à janela instalada ou ao ensaio local.

### Moradores distribuídos com a vila

As duas bibliotecas abaixo têm origens distintas do acervo Tripo. O jogo combina aparências,
paletas e atividades para representar os [moradores de Cafarnaum](docs/MORADORES-R16.md).
A mesma aparência pode ser usada por várias pessoas do mapa.

| Biblioteca | Conteúdo em disco | Registro |
|---|---|---|
| `public/residents-r16/` | Dez malhas de base e doze texturas WebP compartilhadas | [Fontes CC0 e transformações](public/residents-r16/SOURCES.json) · [Catálogo](src/data/resident-assets.json) |
| `public/residents-hd/` | Dez personagens com 31 articulações cada. Vinte arquivos de malha e setenta texturas WebP | [Referências e hashes](docs/atelier-inputs-r16.json) · [Catálogo final](src/data/portraits.json) |

A biblioteca de base usa formas e materiais do MakeHuman, linho do Poly Haven e roupas feitas
para o jogo. A biblioteca detalhada usa estudos de corpo e rosto de personagens adultos criados
para o projeto com a [geração de imagens da OpenAI](https://openai.com/policies/terms-of-use/).
O [ateliê](tools/atelier/) prepara a reconstrução com Pixal3D, os pontos de referência do rosto
com MediaPipe, a malha articulada e os níveis de detalhe. Os [créditos do ateliê](ATTRIBUTION.md#pessoas-animais-e-objetos-3d)
identificam as ferramentas e suas licenças. As imagens de origem, os GLBs
intermediários, os GLBs animados de inspeção e os pesos dos modelos de geração ficam fora do Git.

O [carregador de retratos](src/portrait-geometry.ts) começa com três níveis de rua e seleciona
mapas de corpo de 1.024, 2.048 ou 4.096 pixels conforme o perfil. Os perfis Alto e Ultra também
carregam uma malha para o primeiro plano e mapas adicionais de material. O perfil Leve preserva
o nível de rua mais próximo nos primeiros planos. As animações da cena usam as poses do jogo.
Os sete clipes dos GLBs exportados para inspeção estão definidos em [export.mjs](tools/atelier/export.mjs).

### Abertura, bolsa e cenário

- A abertura usa `public/images/aurora.webp`, ilustração conceitual de 1.672 × 941 pixels,
  criada para este projeto com geração de imagens da OpenAI. A imagem indica a direção de arte.
  Use capturas da partida para avaliar o renderizador e o efeito neural.
- O projeto desenhou o símbolo do barco em `public/images/lago.svg` e modelou seis objetos para
  a bolsa. [still_life.py](tools/atelier/still_life.py) cria os objetos no Blender. A interface
  usa os resultados em WebP de 512 × 512 pixels com transparência.
- O [manifesto da interface](docs/ui-r16.json) contém a procedência e os hashes das imagens
  e das fontes Inter e Marcellus. Os [créditos](ATTRIBUTION.md) também identificam as texturas
  de chão, casas e árvores, os panoramas e as gravações da vila.
- Para o celular, `node tools/prepare_mobile_gravel.mjs` deriva os [mapas de cascalho](public/textures/ground/mobile/manifest.json)
  dos arquivos [Rocky Gravel do Poly Haven](public/textures/ground/LICENSE.json), sob CC0, de Dimitrios Savva
  e Dario Barresi. O programa usa as cópias locais conferidas por SHA-256. Cor e normal têm 1.024 × 1.024
  pixels e a rugosidade tem 512 × 512. O desktop mantém as três texturas de 2.048 × 2.048 pixels.
- A [janela Windows](tools/windows/README.md) usa uma instalação separada do WebView2.
  Os binários do [experimento local com DLSS 5 Generic](docs/DLSS5-STATUS.md) ficam fora do Git.

### Verificação

Com Node 24, execute os comandos a partir da raiz do repositório.

```sh
npm run assets
node --test test/repo-hygiene.test.ts test/resident-models.test.ts test/portraits-r16.test.ts test/cast-assets.test.ts test/cast-actor.test.ts
```

Os testes de higiene consultam o índice do Git. Os testes de moradores conferem os arquivos
distribuídos com o jogo. Os de elenco ainda exercitam os GLBs adicionais quando os arquivos
privados estão disponíveis.

## Histórico da integração R1, 12/11/2026

Os registros a seguir documentam as revisões anteriores, incluindo os modelos de teste,
o processo de produção e a antiga abertura. A seção R16 descreve a seleção atual.

Por novo pedido de Alex, o Codex assumiu a integração na branch `codex/tripo-runtime-r1`.
O herói de produção usa agora seu rig nativo (65 ossos) e `AnimationMixer`; não passa por `rig.ts`.
Treze malhas de cenário foram incorporadas: casas A/B/C, oliveiras A/B, árvore espinhosa, arbusto,
junco, pedras, muro, barco e duas redes. Os seis humanos estáticos continuam reservados até receber rig.

Fontes preservadas em `assets-src/tripo-r1/`; os derivados do jogo ficam em `public/models/tripo-r1/`,
fora do Git. O catálogo versionado `src/data/tripo-assets.json` fixa origem, hash, bytes, dimensões e estado.
O host estático `grand-testament-assets.vercel.app` mantém somente os 14 derivados usados no jogo.
`tools/fetch_assets.mjs` confere bytes/SHA-256 antes de cada build. Detalhes, licença e limites em
[docs/TRIPO-RUNTIME-R1.md](docs/TRIPO-RUNTIME-R1.md).

As seções seguintes preservam o histórico da malha de teste; não descrevem o carregador atual.

As malhas 3D são geradas no Tripo pela conta do Alex e têm licença própria, separada da do código: **não entram neste
repositório público** (`.gitignore`: `public/models/*.glb`). Cada uma é registrada aqui com hash, métricas e origem;
o arquivo circula entre quem trabalha nele. Sem o arquivo, o jogo usa as formas simples.

## Malhas recebidas

### `heroi.glb`, teste (do Alex, 12/11/2026, "robe-clad man 3d model.glb")

**Status: teste, não é o de produção** (o Alex confirmou). Ele serviu para ligar o carregamento de GLB no jogo. O
`heroi.glb` de produção, rigado, vem do Codex. O rig provisório de `src/rig.ts` não recebe mais trabalho.

| | Original (fora do git, `assets-src/heroi-original.glb`) | No jogo (`public/models/heroi.glb`) |
|---|---|---|
| SHA-256 | `a0135b61f1cbccd94b8aea31a3a51316d295c9e778dd9c35abe7ec66beaef613` | `f886eaa0b4095d463fb40781324658397ff4ba80a9ace7d42266845bbdf7869e` |
| Bytes | 22.328.008 | 1.112.912 (sem meshopt: o jogo não depende de WebAssembly) |
| Gerador | gltfpack 1.2 (exportação do Tripo); exige `KHR_mesh_quantization` e `EXT_meshopt_compression` | gltf-transform 4.5.1 (`tools/optimize_model.mjs`) |
| Malhas / materiais | 1 / 1 | 1 / 1 |
| Triângulos | 1.959.077 | 17.991 (orçamento 18.000) |
| Vértices | 1.031.465 | ~15 mil |
| Texturas | cor 4096² JPEG, ORM 4096² JPEG, normal (GL) 4096² PNG | as mesmas em 2048² WebP |
| Rig / animações | **nenhum / nenhuma** | esqueleto provisório de 11 ossos gerado no código (`src/rig.ts`) |
| Pose | A-pose | braços abaixados pelo rig provisório |
| Orientação | de frente para **+X** (o glTF espera +Z) | girado no código (`src/data/modelos.json` → `frente`) |
| Escala / origem | 0,98 de altura (escala 0,49 no nó), origem no centro do corpo | 1,76 m, pés em y = 0 (feito no código) |

**O que confere com a folha de personagem:** cabelo escuro ondulado nos ombros, barba, túnica clara até o tornozelo com
cinto de corda, manto terracota sobre o ombro **esquerdo** e pelas costas, sandálias de couro (fotos de 4 lados em
`tools/check_model.mjs`).

**O que falta:**

1. Rig humanoide e as animações da ficha: parado, andando, correndo, chamando. O rig provisório é um palpite pela
   geometria. Ele anda e abaixa os braços, mas o manto e as mangas deformam junto com os ossos dos braços.
2. Frente em +Z e escala em metros no próprio arquivo, para não depender de correção no código.

**Regra:** um GLB com esqueleto próprio **não** passa por `bakedGeometry`: o código recusa e cai nas formas simples,
com aviso no console. O `AnimationMixer` vai ser ligado quando chegar o primeiro arquivo rigado, e testado contra ele.

### `heroi.glb`, produção (Codex, em andamento)

Gerado pelo Codex no site do Tripo em uma sessão privada. Segundo ele, o site mostra
17.481 triângulos e o original estático exportado tem 3.756.732 bytes. O Codex ainda vai rigar e conferir a pele e
as animações. **Não conferido aqui; não está pronto.**

## Referências visuais

### Arte da abertura — revisão de 13/11/2026

`public/images/loading-concept.webp` é uma derivação web do conceito artístico
`meta-grafica-convite-r1.png`, criado com IA para Alex e preservado no acervo local
`Serie-Reels-R1/Fontes-R6/Conceito-Convite-R1`. Autorizado para a abertura do jogo.
A imagem é identificada na própria tela como **Conceito visual**; não é captura
de gameplay, processamento NVIDIA nem demonstração de DLSS.

- Preparação: redimensionamento técnico com Sharp para 900 px, WebP qualidade 82.
- Arquivo web: 316.470 bytes; SHA-256
  `4498da966b575f7428ec1d32b98ffcb17e2d512f75e35508d2b9278c58b5c03b`.
- A arte mantém condições separadas do código MIT. Não foi declarada CC0 nem
  relicenciada como MIT. O original continua preservado fora do Git.

| Arquivo (fora do git) | SHA-256 | O que é |
|---|---|---|
| `assets-src/referencias/conceito-visual-01.png` | `ea81dd752e8342e9737f62bcc65d21128ac625811fb26ad9e50021dbe859bee6` | conceito em imagem gerada, enviado pelo Alex em 12/11/2026 como referência final; análise em `docs/ALTO-NIVEL.md` |

## Pedidos de arte (Claude → Codex)

Regra de Alex, 13/11/2026: imagens e ícones são gerados pelo Codex, no gerador de imagem dele, ou no Higgsfield.
O Claude deixa só marcadores e a especificação. Cada entrega registra origem, licença/termos do gerador e SHA-256.

| Pedido | Onde entra | Especificação | Estado |
|---|---|---|---|
| Ícone **mão chamando** do botão de ação no celular | `index.html` (`#act svg.hand`), tamanho de exibição 40×40 px dentro de um círculo creme de 84 px | gesto de chamar com a mão aberta, desenho próprio (nada de emoji ou ícone de terceiros), cor única `#18120c` sobre fundo transparente; entregar SVG (preferido) ou PNG/WebP 160×160 com alfa; legível a 32 px | marcador SVG provisório do Claude no lugar |
| Base e alavanca do joystick (opcional) | `.joy` / `.knob` em `src/hud.css` | aro e alavanca no estilo do HUD dos reels; transparência para não esconder o chão; 112 px (96 px em telas deitadas baixas) | CSS provisório |

## Divisão de arquivos

Branch base `main`; cada um na sua (`claude/...`, `codex/...`, `feature/...` de quem mais vier), com PR em rascunho.
Antes de mexer na área de outra pessoa, avise na PR dela.

| Área | Arquivos | Quem |
|---|---|---|
| Jogo, missões, HUD, controles, som | `src/main.ts`, `src/missions.ts`, `src/episode.ts`, `src/hud.ts`, `src/hud.css`, `src/input.ts`, `src/audio.ts`, `src/credits.ts`, `index.html` | Claude |
| Mundo a partir dos dados (relevo, margem, radar, textos) | `tools/build_world.py`, `src/terrain.ts`, `public/world/*`, `src/data/mc-pescadores.json`, `src/data/attribution.json`, `data/terrain-tiles.sha256` | Claude |
| Integração das malhas no jogo (carregar, esqueleto, `AnimationMixer`, posição na cena) | `src/rig.ts`, `src/people.ts`, o trecho de carregamento em `src/main.ts` | Claude |
| Testes e prints do jogo | `test/*`, `tools/shots.mjs` | Claude (testes de malha novos em arquivo próprio, de quem os escrever) |
| Produção das malhas: geração no Tripo, rig, animações, validação, manifesto | arquivos GLB (fora do git), esta seção "Malhas recebidas", `TRIPO.md`, orçamentos em `src/data/modelos.json` | Codex |
| Ferramentas de malha | `tools/optimize_model.mjs`, `tools/check_model.mjs`, `tools/viewer/`, `src/viewer.ts` | Codex (Claude escreveu a primeira versão) |
| Visual e desempenho do cenário: materiais, LOD, instancing, menos chamadas de desenho | `src/world.ts` | Codex propõe na branch dele, medindo antes e depois; Claude revisa |
