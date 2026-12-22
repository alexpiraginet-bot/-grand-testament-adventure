# Galileia · relevo e referências geográficas

Cafarnaum fica na origem de uma grade regional de **30,72 km de lado**. O quadrado cobre **943,7184 km²** no sistema métrico do jogo, incluindo a água e as bordas. Essa medida descreve o recorte de terreno. A pé e de barco, a área acessível depende do declive, da profundidade, dos obstáculos e da margem do mapa. A borda sul atravessa o lago.

O recorte original da vila tem 3,072 km de lado. As duas áreas compartilham o centro, os eixos e a escala. Em coordenadas do jogo, a direção positiva de `x` aponta para leste, a de `z` para sul e a de `y` para cima. O nível do lago vale zero.

| Característica | Recorte de Cafarnaum | Grade regional |
| --- | ---: | ---: |
| Lado | 3.072 m | 30.720 m |
| Amostras por lado | 257 | 1.281 |
| Intervalo de amostragem | 12 m | 24 m |
| Altura gravada | Centímetros | Decímetros |
| Terrarium | z14 | z13 |

## O que os dados permitem afirmar

O relevo vem de dados modernos de elevação de [AWS Terrain Tiles](https://registry.opendata.aws/terrain-tiles/), com créditos a SRTM/GMTED2010 (USGS), ETOPO1 (NOAA) e Mapzen. Os 72 ladrilhos regionais em formato Terrarium têm [hashes SHA-256](../data/galilee-tiles.sha256). O pixel de origem corresponde a cerca de 16,05 m no centro. A convenção de escala local usa o cosseno da latitude de Cafarnaum, como no gerador do primeiro episódio. A quantização em decímetros é o formato de armazenamento. A precisão do levantamento e a da posição histórica são distintas.

As coordenadas vêm de [OpenBible.info Bible Geocoding Data](https://www.openbible.info/geo/), CC BY 4.0. Geocodificação por OpenBible.info. O gerador confere a grafia de cada nome no versículo da Bíblia Livre, CC BY 4.0 Brasil. Créditos completos em [ATTRIBUTION.md](../ATTRIBUTION.md). O [manifesto](../public/world/galilee-r17.json) mantém a latitude, a longitude e a referência textual usadas para projetar cada ponto.

| Referência geográfica | Livro e versículo | x (m) | z (m) |
| --- | --- | ---: | ---: |
| Cafarnaum | Marcos 2:1 | 0 | 0 |
| Corazim | Mateus 11:21 | −1.038,7 | −3.371,1 |
| Betsaida | Lucas 9:10 | 5.231,5 | −3.258,7 |
| Genesaré | Lucas 5:1 | −6.336,3 | 2.287,9 |
| Magdala | Mateus 15:39 | −5.744,5 | 6.014,1 |
| Tibérias | João 6:23 | −2.882,5 | 11.959,6 |
| mar da Galileia | Marcos 1:16 | 1.405,4 | 6.922,2 |

Essas referências situam o jogador na região. A posição das praças, trilhas, estruturas e pontos de embarque é uma escolha para a aventura. As [praças](../src/galilee-sites.ts) preservam o ponto de referência em separado para permitir pequenos deslocamentos até um piso mais plano. Genesaré é uma referência de região. A ocupação humana, o fundo do lago e a linha da costa do século I continuam sujeitos a incerteza histórica.

## Como as superfícies se encontram

1. O gerador projeta as amostras a partir dos centros dos pixels. Identifica o maior trecho plano conectado abaixo de −150 m e confere se a mediana coincide com o nível de referência do jogo, −213 m.
2. A água do modelo de elevação fornece a altura da superfície. Para a navegação, o jogo cria um leito com profundidade inicial de 25 cm, declive de 1 para 14 e limite de 9 m. Uma suavização junto à margem reduz a forma de escada da grade. O leito é uma aproximação para o jogo.
3. O gerador encaixa o recorte central nas coordenadas comuns. A diferença de altura entre os levantamentos diminui gradualmente nos primeiros 72 m externos. A correção é aplicada sobre o relevo da região para conservar o perfil das encostas.
4. Em execução, [GalileeField](../src/galilee-field.ts) mantém os pontos centrais na precisão da grade original. Dentro do perímetro, delega as consultas ao próprio terreno de Cafarnaum. Na primeira linha exterior de 24 m, ajusta a interpolação bilinear para coincidir também com os pontos intermediários da borda de 12 m. As consultas além do quadrado ficam limitadas à última amostra.
5. O arquivo binário usa 3.281.922 bytes em inteiros de 16 bits com sinal, em ordem little-endian. Cada linha vai de oeste para leste, começando no canto noroeste. O carregador valida tamanho e SHA-256 antes de converter as 1.640.961 amostras para uma tabela de 6,26 MiB em memória. A malha de altitudes dispensa novas requisições de dados ao cruzar de um lugar para outro.

## Reproduzir e verificar

Use o recorte central já versionado e um checkout de [bíblia-conectada](https://github.com/alexpiraginet-bot/biblia-conectada/tree/1bd5cafd77f1e1ee4736e379112503260f418d1b) na revisão `1bd5cafd77f1e1ee4736e379112503260f418d1b`. O gerador confere os hashes de `passagens.json` e do arquivo de texto BLIVRE antes da leitura. A reprodução de referência usou Python 3.12.14, NumPy 2.3.5, SciPy 1.17.0, Pillow 10.4.0 e curl. Com as dependências instaladas, execute na raiz do jogo.

```sh
python3 -I tools/build_galilee.py ../gta-src --check
node --test test/data.test.ts test/galilee-field.test.ts
```

A primeira execução baixa os ladrilhos públicos para `tools/.cache/galilee/`. Cada execução confere os arquivos contra o manifesto. Com `--check` a comparação dos três artefatos é byte a byte. Para gerar os arquivos novamente, remova apenas essa opção. Uma revisão intencional dos dados requer atualizar também o hash fixado no carregador.

O teste de continuidade percorre a cada metro os quatro lados da junção, verifica os nós centrais, os cantos, as duas margens da primeira faixa e o limite exterior. O teste de conectividade procura um caminho de Cafarnaum até cada uma das cinco praças por amostras de solo com mais de 55 cm de altura sobre a água e desnível de até 35% entre vizinhos. Ele examina a grade antes das construções e da vegetação. A travessia com colisões e o desempenho gráfico precisam de verificações próprias.
