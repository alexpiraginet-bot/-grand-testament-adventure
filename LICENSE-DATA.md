# Licença dos dados

A licença MIT do arquivo `LICENSE` vale só para o código. Os arquivos de dados abaixo derivam de fontes abertas que
pedem crédito; cada um segue a licença da fonte de onde veio. O que é nosso neles (seleção, recorte, cálculo da margem,
pontos das missões) sai sob a **Creative Commons Atribuição 4.0 Internacional (CC BY 4.0)**, com o crédito
"Grand Testament Adventure" junto dos créditos das fontes.

| Arquivo | Vem de | Licença da fonte |
|---|---|---|
| `src/data/mc-pescadores.json` (versículos, falas, nomes) | Bíblia Livre (BLIVRE) | CC BY 4.0 Brasil; aviso exato em `ATTRIBUTION.md` |
| `src/data/attribution.json` | o aviso dos autores da BLIVRE | o próprio aviso, para copiar sem mudar |
| `src/data/biblia-cronologica.json` (a Bíblia do jogo: ordem de leitura e versículos) | roteiro de leitura do Bíblia Conectada (`site/src/lib/chronological-reading.ts`, curadoria editorial do projeto); versículos da Bíblia Livre, copiados sem alteração | MIT (o roteiro, como o código do Bíblia Conectada); CC BY 4.0 Brasil (o texto), aviso exato em `ATTRIBUTION.md` |
| `public/world/cafarnaum.json` (ponto de Cafarnaum, nome dos lugares) | OpenBible.info Bible Geocoding Data; nomes da BLIVRE | CC BY 4.0; CC BY 4.0 Brasil |
| `public/world/*-heights.json`, `public/world/radar.png`, `data/terrain-tiles.sha256` | AWS Terrain Tiles: SRTM/GMTED2010 (USGS), ETOPO1 (NOAA), Mapzen | atribuição pedida pela fonte (crédito em `ATTRIBUTION.md`) |
| [Manifesto da Galileia](public/world/galilee-r17.json) e coordenadas de referência em [galilee-sites.ts](src/galilee-sites.ts) | Geocodificação por OpenBible.info, nomes da BLIVRE e projeção local do projeto | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) e CC BY 4.0 Brasil |
| [Alturas](public/world/galilee-r17.bin), [hashes dos ladrilhos](data/galilee-tiles.sha256) e perfis de altura em [galilee-land-scenery.ts](src/galilee-land-scenery.ts) | AWS Terrain Tiles, Terrarium z13 e recorte central de Cafarnaum | [Atribuição das fontes de elevação](https://github.com/tilezen/joerd/blob/master/docs/attribution.md) |
| [Estradas da Galileia](src/data/galilee-roads-r17.json) | Traçados do projeto calculados sobre o relevo e as referências geográficas acima | CC BY 4.0 para os traçados, com crédito às fontes do mapa |
| Textos da [planta para Unreal Engine](docs/unreal/README.md) (`docs/unreal/**/*.md`) | Projeto; os versículos citados vêm da Bíblia Livre | CC BY 4.0; CC BY 4.0 Brasil (o texto bíblico) |
| [Mapas da planta](docs/unreal/imagens/pranchas) (`mapa-*.png`) e [extratos que os desenham](tools/unreal/pranchas/dados) | Dados do jogo, lugares da OpenBible.info e relevo da AWS Terrain Tiles | CC BY 4.0 para o desenho, com os créditos dos lugares e do relevo |
| [Pranchas técnicas e diagramas](docs/unreal/imagens/pranchas) (`tec-*.png`, `diagrama-*.png`) | Código e dados do jogo | CC BY 4.0 |
| [Exemplos das 23 tabelas](tools/unreal/exemplos) (`DT_*.json`) | Dados do jogo; versículos da Bíblia Livre; coordenadas sobre as referências geográficas acima | CC BY 4.0; CC BY 4.0 Brasil (os versículos); créditos dos lugares e do relevo |

Nos módulos TypeScript citados, estas condições abrangem os dados geográficos.
O código que os processa segue a licença MIT. O [mapa regional](src/galilee-atlas.ts)
combina esses dados em tempo de execução. Ao reproduzir o mapa em uma publicação ou
vídeo, preserve os [créditos dos lugares e do relevo](ATTRIBUTION.md#lugares-openbibleinfo-bible-geocoding-data-cc-by-40).

Ao redistribuir qualquer um desses arquivos, mantenha os créditos de `ATTRIBUTION.md`. Se o texto bíblico for alterado,
indique a alteração, como pede a licença da BLIVRE.

As citações de Marcos 1:21, 1:22 e 1:29 em `src/data/mc-ensino.json` também vêm da BLIVRE.
O aviso literal e a descrição da retirada dos colchetes estão em [ATTRIBUTION.md](ATTRIBUTION.md).

## Recursos com condições próprias

A licença das contribuições de dados da tabela se limita aos arquivos indicados. Para os
recursos visuais, sonoros e tipográficos, consulte as fontes e os avisos de cada conjunto.

### Fotografias da planta para Unreal Engine

A [capa](docs/unreal/imagens/capa.jpg) e as [fotografias do jogo](docs/unreal/imagens/jogo) mostram personagens cujos
modelos têm licença à parte e não estão neste repositório. As imagens ficam aqui para documentar o projeto. Este documento
não concede licença sobre esses personagens nem sobre os seus modelos, mapas e animações.

### Fontes sob CC0 1.0

Os manifestos abaixo identificam os materiais de origem sob [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/),
as adaptações e os arquivos preparados para o jogo. A indicação de CC0 refere-se aos recursos
identificados em cada manifesto. Uma pasta pode reunir fontes externas e desenhos próprios.

| Conjunto | Origem e registro |
|---|---|
| Chão | Poly Haven, [Rocky Gravel](public/textures/ground/LICENSE.json), [Dirt e Damp Beach Sand](public/textures/ground/r13/manifest.json) |
| Madeira e casas | Poly Haven, [madeira](public/textures/facade-r13/SOURCES.json) e [texturas de habitação](public/textures/dwellings/SOURCES.json) |
| Céu | Poly Haven, [Kloofendal 48d Partly Cloudy](public/textures/sky/LICENSE.json) e [três panoramas da enseada](public/harbor/sky/LICENSE.json) |
| Cascas de árvores | Poly Haven, [Bark Willow 02 e Palm Tree Bark](public/grove/SOURCES.json). O mesmo registro distingue a folhagem desenhada pelo projeto |
| Moradores de base | [Recursos do MakeHuman e linho do Poly Haven](public/residents-r16/SOURCES.json) |
| Gravações e efeitos | Freesound e OpenGameArt, [fauna e lago](public/audio/fauna/SOURCES.json) e [sons da vila](public/audio/vila/SOURCES.json) |

Os nomes dos autores e os links das fontes estão em [Créditos e licenças](ATTRIBUTION.md).

### Tipografia, arte e modelos

- Inter, Marcellus, Space Grotesk e Space Mono seguem a SIL Open Font License 1.1.
  Os textos das licenças ficam junto aos arquivos em [public/fonts](public/fonts/).
- A arte da abertura, o desenho do barco, os objetos renderizados da bolsa e os dez moradores
  detalhados são produções do projeto. Sua procedência está documentada no
  [manifesto da interface](docs/ui-r16.json) e no [registro do ateliê](docs/atelier-inputs-r16.json).
  Este documento não concede licença de redistribuição dessas obras. As licenças das
  [ferramentas de geração](ATTRIBUTION.md#pessoas-animais-e-objetos-3d) se aplicam às
  respectivas ferramentas e componentes.
- Os modelos Tripo, seus mapas e animações seguem os termos próprios da conta de origem e
  permanecem fora do Git. Os catálogos com identificadores e hashes permitem conferir cada
  arquivo. A publicação de um catálogo não autoriza a redistribuição do modelo correspondente.
  Veja [ASSETS.md](ASSETS.md).

Os avisos de software constam de [AVISOS.txt](public/AVISOS.txt). Componentes locais opcionais da
edição [Windows](tools/windows/README.md), incluindo o módulo neural, dependem de suas respectivas licenças.
