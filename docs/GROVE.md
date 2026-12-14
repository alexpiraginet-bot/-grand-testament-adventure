# Vegetação e caminhos de Cafarnaum

A vegetação de R16 é uma interpretação artística do entorno do lago. O relevo vem do terreno do jogo. A distribuição de árvores, o formato das copas e as marcas de passagem nas ruas são escolhas da equipe, sem pretensão de localizar plantas ou soleiras da Antiguidade.

## Forma e movimento

`src/grove-shapes.ts` constrói as malhas indexadas da oliveira, do zambujeiro e da tamareira. As raízes entram no solo, os ramos mudam de seção ao longo de curvas e as folhas menores ficam em superfícies arqueadas com recorte de transparência. Esses ramos permanecem presos à planta quando a câmera gira. Na palmeira, as folhas mais antigas se curvam para baixo e ganham tons de palha.

`src/grove.ts` compartilha a matriz de cada instância entre madeira e folhagem. A animação local das pontas usa o relógio do jogo. A passagem de luz pelas folhas é uma aproximação de luz diurna. Os galhos e folhas menores são detalhes visuais. A colisão do jogador e os obstáculos de navegação usam os troncos.

`src/grove-layout.ts` usa o mesmo sorteio de árvores nos dois perfis. O posicionamento verifica altura nos triângulos do terreno, declive, acessos, ruas, obstáculos, distância entre troncos e espaço dos animais do primeiro mercado. O jogo recebe as posições de habitat antes da seleção por distância.

| Alcance em metros | Leve | Alto |
| --- | ---: | ---: |
| Árvores com sombra e geometria próxima | 20 | 32 |
| Árvores na distância intermediária | 63 | 105 |
| Árvores no horizonte | 350 | 620 |
| Arbustos próximos e distantes | 17 e 73 | 29 e 135 |
| Juncos próximos e distantes | 23 e 96 | 40 e 165 |
| Gramíneas próximas e distantes | 11 e 30 | 23 e 61 |
| Ervas próximas e distantes | 9 e 28 | 18 e 50 |

A seleção é refeita depois de aproximadamente 2,24 m de deslocamento. Uma tolerância de 1,5 m ao sair de cada faixa evita trocas repetidas. As instâncias mantêm suas posições no buffer quando possível. Cada faixa recebe espaço para a maior concentração que pode ser vista naquele raio, calculada pela distribuição no mapa.

## Procedência e orçamento

O atlas de folhas, ramos, espigas, juncos e folhas de palmeira é gerado pelo código de `tools/grove/pack.mjs`. A casca usa fotografias publicadas sob [CC0 1.0 pela Poly Haven](https://polyhaven.com/license).

- [Bark Willow 02](https://polyhaven.com/a/bark_willow_02), de Charlotte Baglioni. A casca de salgueiro representa visualmente as rugas da madeira antiga das oliveiras.
- [Palm Tree Bark](https://polyhaven.com/a/palm_tree_bark), de Dimitrios Savva e Rico Cilliers.

`public/grove/SOURCES.json` registra as origens, as derivações, os tamanhos e os hashes SHA-256. A cor usa sRGB e as normais OpenGL usam dados lineares. O navegador solicita cinco arquivos WebP da mesma origem. A segunda resolução fica disponível se um arquivo falhar.

| Arquivos de vegetação em trânsito | Leve | Alto |
| --- | ---: | ---: |
| Folhas | 1.024 × 1.024 | 2.048 × 2.048 |
| Cor e normal da oliveira | 512 × 512 | 1.024 × 1.024 |
| Cor e normal da tamareira | 256 × 512 | 512 × 1.024 |
| Total comprimido | 604.680 bytes | 1.730.596 bytes |

Os cinco GLBs de vegetação substituídos somam 3.025.436 bytes no catálogo original. `STARTUP_MODELS` os retira do carregamento do jogo. O repositório mantém a relação anterior para reprodutibilidade.

## Solo e circulação

`src/ground-village.ts` rasteriza uma textura linear RG8 local no carregamento. Um canal registra a cobertura de solo e o desgaste dos caminhos da missão, acessos e vias dos bairros. O outro guarda a proximidade de paredes e raízes. As faixas se unem pelo valor máximo, evitando que uma travessia escureça a outra. O campo cobre 608 × 768 m com dois ou três texels por metro. A imagem base ocupa 3.735.552 ou 8.404.992 bytes em memória, antes dos níveis de mipmap. Não há transferência desse campo pela rede.

Em `src/ground-surface.ts`, uma leitura desse campo substitui o cálculo de distâncias a cada trecho de rua por fragmento. A correção de cor amostra o nível de 8 × 8 da textura de terra existente para reduzir a repetição da mancha clara a cada dois metros. As margens recebem cascalho e relevo mais pronunciado. A proximidade das paredes atenua a luz ambiente. A areia recebe uma variação fina de grãos e fica mais lisa sob a água. O material continua usando as fotografias, normais e rugosidade já documentadas em `public/textures/ground/LICENSE.json` e `public/textures/ground/r13/manifest.json`.

O efeito de contato é estático. A forma do terreno, o nível do lago, os percursos da missão, as colisões físicas e o campo de elevações permanecem sob os sistemas originais.

## Apoio das pedras de basalto

O agrupamento do catálogo Tripo contém cinco pedras separadas. O modo opcional de orientação em `src/rock-grounding.ts` estima o centro de cada uma pelos vértices únicos e procura um plano de apoio que reduza a altura desse centro. Uma rotação rígida limitada a 48 graus ajusta posição, normal e tangente. Cada pedra desce até sua própria base, preservando as arestas, as coordenadas de textura e o arquivo original. É uma aproximação estática para a montagem da cena.

Para acomodar as bases mais largas, a distribuição prioriza trechos com declive inferior a 6,2% e evita o espaço das casas e dos troncos. O teste de suporte continua verificando os extremos do terreno sob cada instância nos dois níveis de detalhe.

## Reprodução

Use Node 24 e as dependências do projeto. Para refazer os mapas de casca, salve a resposta de `https://api.polyhaven.com/files/<id>` em `<id>.json`, usando os identificadores `bark_willow_02` e `palm_tree_bark`. Na mesma pasta, salve os JPGs de 1K das entradas `Diffuse` e `nor_gl` como `<id>-Diffuse.jpg` e `<id>-nor_gl.jpg`. Os links e hashes usados estão no registro de fontes. O gerador confere o MD5 do fornecedor antes de converter os arquivos.

```sh
node tools/grove/pack.mjs /caminho/para/os/originais
node --test test/grove.test.ts test/ground-village.test.ts test/ground-surface.test.ts test/ground-materials.test.ts test/ground-basalt.test.ts test/rock-grounding.test.ts
npx tsc --noEmit
```

As verificações cobrem a procedência, os orçamentos de textura, a integridade das malhas, a estabilidade das colisões entre perfis, a seleção por distância após teletransporte, o contato com a base de paredes e a continuidade das faixas de circulação. Para comparar visualmente a rua e o mercado, use a posição inicial e a praça em `x=-12.88`, `z=44.37`, orientação `-0.94`, inclinação `0.02` e distância de câmera `3.96`, mantendo a mesma resolução e a mesma luz.
