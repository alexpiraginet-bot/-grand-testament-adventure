# Créditos e licenças

O jogo apresenta uma seleção destes créditos em **Créditos** e um resumo no fim do episódio.
O [registro de recursos](ASSETS.md) distingue o conteúdo do repositório, os arquivos
baixados na preparação do jogo e o elenco adicional da instalação particular.

## Texto bíblico: Bíblia Livre (BLIVRE), CC BY 4.0 Brasil

> Todas as Escrituras em português citadas são da Bíblia Livre (BLIVRE), Copyright © Diego Santos, Mario Sérgio, e Marco Teles, http://sites.google.com/site/biblialivre/ - fevereiro de 2018. Licença Creative Commons Atribuição 4.0 Brasil (http://creativecommons.org/licenses/by/4.0/br/). Reprodução permitida desde que devidamente mencionados fonte e autores.

Alteração indicada: os colchetes da BLIVRE (palavras acrescentadas pelos tradutores) são retirados no texto guardado em
`src/data/mc-pescadores.json` (ex.: "Tiago [filho] de Zebedeu" vira "Tiago filho de Zebedeu") e em
`src/data/mc-ensino.json` (Marcos 1:21, 1:22 e 1:29, gerado por `tools/build_teaching.py` com o SHA-256 da fonte
conferido). Nenhuma fala mostrada na tela tem colchete. A grafia do arquivo de origem é mantida mesmo onde parece um
descuido dele (Marcos 1:22 traz "temautoridade"): o jogo cita desse versículo só a oração anterior, sem corrigir o texto.

Na Bíblia do jogo (`src/data/biblia-cronologica.json`, gerado por `tools/build_bible.py`), os versículos dos outros
momentos da leitura são copiados da BLIVRE **sem alteração**, com os colchetes e a pontuação do arquivo de origem
(`fontes/blivre/porbr2018_vpl.zip` do Bíblia Conectada, SHA-256 conferido contra `fontes/SHA256SUMS`).

## Ordem de leitura: Bíblia Conectada

A ordem das passagens na Bíblia do jogo é o roteiro de leitura cronológica do
[Bíblia Conectada](https://www.bibliaconectada.company/cronologia) (`site/src/lib/chronological-reading.ts`): títulos,
fases, lugares e referências são os dele. É uma ordem editorial ampla, que o próprio roteiro descreve como "not a
harmonized historical chronology". A passagem jogada (Marcos 1:16–21) não é um dos momentos do roteiro; o jogo a põe
logo depois do último momento que o mesmo evangelho narra antes dela (o batismo, Marcos 1:9–11), sem fixar a relação
com os relatos dos outros evangelhos (`src/bible.ts`, `test/bible.test.ts`).

## Lugares: OpenBible.info Bible Geocoding Data, CC BY 4.0

**Geocodificação: OpenBible.info**. [Bible Geocoding Data](https://www.openbible.info/geo/),
sob [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Grand Testament Adventure
selecionou os pontos e projetou as coordenadas em metros a partir de Cafarnaum. O
[manifesto regional](public/world/galilee-r17.json) preserva os pontos de origem e a
referência da BLIVRE para cada nome em português.

O [mapa da Galileia](docs/RELEVO-GALILEIA.md) situa Cafarnaum, Betsaida, Tibérias,
Corazim, Magdala, Genesaré e o mar da Galileia. Genesaré designa uma região.
As [praças](src/galilee-sites.ts) têm posições próprias para acomodar o relevo.
Os [povoados e sua população](docs/POVOADOS.md), as [estradas](docs/ESTRADAS.md)
e os [portos](docs/NAVEGACAO.md) são uma recriação para o jogo.

## Relevo: AWS Terrain Tiles

[AWS Terrain Tiles](https://registry.opendata.aws/terrain-tiles/) · Mapzen.
Dados globais SRTM e GMTED2010 por cortesia do U.S. Geological Survey (USGS).
Dados globais ETOPO1 da U.S. National Oceanic and Atmospheric Administration (NOAA).
[Aviso de atribuição da fonte](https://github.com/tilezen/joerd/blob/master/docs/attribution.md).

Os registros SHA-256 identificam os ladrilhos Terrarium de
[Cafarnaum e arredores](data/terrain-tiles.sha256) (z14 e z11) e os
[72 da Galileia](data/galilee-tiles.sha256) (z13). O projeto reamostrou a elevação
moderna, uniu as grades e desenhou o fundo do lago e a transição da margem.
Os [perfis do horizonte](docs/TERRENO-REGIONAL.md) prolongam os últimos dados
disponíveis além do limite de exploração.

## Código de terceiros

[AVISOS.txt](public/AVISOS.txt) acompanha a distribuição e reúne os avisos e as licenças aplicáveis
a cada edição. Inclui three.js, fflate, o decodificador meshoptimizer, o suporte de pré-carregamento
do Vite e o componente de análise de visitas do site da Vercel (MIT), earcut (ISC), MaterialX
(Apache 2.0) e cyrb53, de bryc (domínio público). A Galileia e a fase do Templo usam o motor de física
Rapier, da Dimforge (`@dimforge/rapier3d` 0.21.0, Apache 2.0), com WebAssembly separado.
Os testes em Node usam a edição `-compat` com o mesmo binário. A preparação da
[janela para Windows](tools/windows/README.md) descreve os avisos próprios do Microsoft WebView2.

## Fontes tipográficas

As quatro famílias usam a SIL Open Font License 1.1. Cada link abaixo leva ao texto que
acompanha a fonte. O [manifesto da interface](docs/ui-r16.json) registra as versões,
os endereços de origem e os hashes dos arquivos de Inter e Marcellus.

| Família | Autoria | Arquivo de licença |
|---|---|---|
| Inter 4.001, variável latina | The Inter Project Authors | [Inter-OFL.txt](public/fonts/Inter-OFL.txt) |
| Marcellus 1.000, regular | Brian J. Bonislawsky DBA Astigmatic (AOETI), nome reservado “Marcellus” | [Marcellus-OFL.txt](public/fonts/Marcellus-OFL.txt) |
| Space Grotesk | The Space Grotesk Project Authors | [OFL-SpaceGrotesk.txt](public/fonts/OFL-SpaceGrotesk.txt) |
| Space Mono | The Space Mono Project Authors | [OFL-SpaceMono.txt](public/fonts/OFL-SpaceMono.txt) |

## Superfícies, vegetação e céu

Os materiais e panoramas fotográficos da tabela vêm do [Poly Haven](https://polyhaven.com/license)
sob **CC0 1.0**. São referências contemporâneas de cor, relevo, rugosidade e luz.
Os manifestos registram as fontes, as transformações e os hashes.

| Uso e manifesto | Fontes e autoria |
|---|---|
| [Cascalho](public/textures/ground/LICENSE.json) | [Rocky Gravel](https://polyhaven.com/a/rocky_gravel), Dimitrios Savva e Dario Barresi |
| [Solo e margem](public/textures/ground/r13/manifest.json) | [Dirt](https://polyhaven.com/a/dirt), Charlotte Baglioni · [Damp Beach Sand](https://polyhaven.com/a/damp_beach_sand), Dimitrios Savva |
| [Madeira](public/textures/facade-r13/SOURCES.json) | [Rough Wood](https://polyhaven.com/a/rough_wood), Rob Tuytel |
| [Paredes, piso e cobertura](public/textures/dwellings/SOURCES.json) | [Stone Wall](https://polyhaven.com/a/stone_wall), Dario Barresi e Charlotte Baglioni · [Rough Plaster Broken](https://polyhaven.com/a/rough_plaster_broken) e [Cobblestone Floor 02](https://polyhaven.com/a/cobblestone_floor_02), Rob Tuytel · [Thatch Roof Angled](https://polyhaven.com/a/thatch_roof_angled), Rob Tuytel e Dimitrios Savva |
| [Cascas](public/grove/SOURCES.json) | [Bark Willow 02](https://polyhaven.com/a/bark_willow_02), Charlotte Baglioni · [Palm Tree Bark](https://polyhaven.com/a/palm_tree_bark), Dimitrios Savva e Rico Cilliers |
| [Céu diurno](public/textures/sky/LICENSE.json) e [céu da enseada](public/harbor/sky/LICENSE.json) | [Kloofendal 48d Partly Cloudy](https://polyhaven.com/a/kloofendal_48d_partly_cloudy_puresky) e [Qwantani Moonrise](https://polyhaven.com/a/qwantani_moonrise_puresky), Greg Zaal e Jarod Guest · [Evening Road 01](https://polyhaven.com/a/evening_road_01_puresky), Jarod Guest e Sergej Majboroda. Os três panoramas são da série Pure Sky |
| [Tecido dos moradores de base](public/residents-r16/SOURCES.json) | [Rough Linen](https://polyhaven.com/a/rough_linen), colormass e Rico Cilliers |

O projeto desenhou os padrões de folhagem e constrói as plantas e os interiores das casas.
As referências arqueológicas incluem o Christian Media Center, o Studium Biblicum Franciscanum e
a Israel Nature and Parks Authority. O [histórico do cenário](docs/CAFARNAUM-CENARIO.md) descreve
as escolhas e os limites desta recriação.

## Som

As fontes dos dois conjuntos abaixo estão sob [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/).
As gravações modernas ajudam a ambientar o jogo. Os manifestos documentam os recortes e a conversão.

- [Fauna e lago](public/audio/fauna/README.md) reúne registros de felix.blume, D4XX, zachrau, JKata e
  laughatlantic do Freesound. [Fontes e hashes](public/audio/fauna/SOURCES.json).
- [Passos, objetos e água](public/audio/vila/README.md) reúne 36 trechos de sete fontes. PotatokingXII,
  Nox_Sound, HenKonen e laughatlantic são os autores dos sons do Freesound. Fantozzi e Kenney Vleugels
  ([Kenney.nl](https://kenney.nl/)) são os autores das coleções do OpenGameArt.
  A água usa um trecho da mesma gravação do lago Pukaki do conjunto anterior.
  [Fontes, cortes e ganhos](public/audio/vila/SOURCES.json).

## Pessoas, animais e objetos 3D

- A [base dos moradores](public/residents-r16/SOURCES.json) usa a malha hm08, formas de adultos,
  olhos e materiais de pele de Data Collection AB, Joel Palmius e Jonas Hauquier,
  conforme a [licença dos recursos do MakeHuman](https://static.makehumancommunity.org/about/license.html)
  (CC0 1.0). O projeto preparou roupas, pesos de deformação, poses e níveis de detalhe.
- Os [dez moradores detalhados](docs/atelier-inputs-r16.json) partem de estudos de corpo e rosto
  criados para o jogo com geração de imagens da OpenAI. O [ateliê do projeto](tools/atelier/)
  reúne as ferramentas para reconstruir as figuras em 3D e preparar rostos, articulações e animações.
  O [catálogo](src/data/portraits.json) identifica cada malha e textura distribuída.
- O [processo local de reconstrução](tools/atelier/generate.py) usa
  [ComfyUI](https://github.com/Comfy-Org/ComfyUI/blob/master/LICENSE),
  [BiRefNet](https://github.com/ZhengPeng7/BiRefNet/blob/main/LICENSE),
  [DINOv3](https://github.com/facebookresearch/dinov3/blob/main/LICENSE.md),
  [Pixal3D](https://github.com/TencentARC/Pixal3D/blob/master/LICENSE) de Tencent
  ([avisos](https://github.com/TencentARC/Pixal3D/blob/master/NOTICE)) e componentes
  do [TRELLIS.2](https://github.com/microsoft/TRELLIS.2/blob/main/LICENSE) da Microsoft.
  A medição dos rostos usa o Face Landmarker do
  [MediaPipe](https://github.com/google-ai-edge/mediapipe/blob/master/LICENSE).
  As ferramentas e os pesos de geração ficam fora da distribuição do jogo.
- O herói, os pescadores, os animais e parte dos objetos de cenário usam recursos produzidos
  na conta Tripo de Alex. Esses modelos, mapas e animações ficam **fora do Git** e seguem
  condições próprias. Os catálogos e as diferenças entre as edições estão em [ASSETS.md](ASSETS.md).
  Os arquivos Tripo também ficam fora do repositório do Bíblia Conectada.

## Arte da interface

A abertura usa uma ilustração conceitual criada para Grand Testament Adventure com geração de
imagens da OpenAI. O símbolo do barco e as seis imagens da bolsa são trabalhos do projeto.
O [manifesto da interface](docs/ui-r16.json) identifica a origem, os arquivos e o método de renderização.
Os [termos de uso da OpenAI](https://openai.com/policies/terms-of-use/) constam dos registros de
produção das imagens de referência e da capa. Os [limites das licenças](LICENSE-DATA.md)
distinguem a arte dos dados da Bíblia e do relevo.

## Planta para Unreal Engine

A [planta](docs/unreal/README.md) e os [exemplos de tabelas](tools/unreal/exemplos) usam as fontes já creditadas acima:
Bíblia Livre, OpenBible.info e AWS Terrain Tiles. Falta aqui o que vem da versão para iPhone.

- **Texto bíblico.** Nos versículos das tabelas, os colchetes da BLIVRE foram retirados e as
  palavras ficaram. Em 13 dos 154 foram acertados também os espaços, quase sempre junto da pontuação ("Jesus ." virou "Jesus."). Nenhuma letra mudou.
- **Movimento.** O andar descrito na planta e visto nas fotografias parte de gravações do
  [100STYLE Dataset](https://zenodo.org/records/8127870), sob [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), e do
  [CMU Graphics Lab Motion Capture Database](http://mocap.cs.cmu.edu). Elas foram cortadas, espelhadas e adaptadas aos corpos
  do jogo. As gravações não estão na planta nem nos exemplos.
  Agradecimento pedido pela Carnegie Mellon University: *The data used in this project was obtained from mocap.cs.cmu.edu.
  The database was created with funding from NSF EIA-0196217.*
- **Autores e mudanças, por inteiro:** [`ios/TERCEIROS.md`](https://github.com/alexpiraginet-bot/-grand-testament-adventure/blob/b6f3773/ios/TERCEIROS.md),
  na versão para iPhone.
- **Fotografias do jogo.** Os personagens têm licença à parte. Os [limites das licenças](LICENSE-DATA.md#fotografias-da-planta-para-unreal-engine) explicam.
