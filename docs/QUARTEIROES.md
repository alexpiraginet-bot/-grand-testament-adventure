# Cafarnaum · fachadas, quarteirões e feira

## Reconstrução e escolhas artísticas

A cena conserva as plantas, os pátios, as cotas do terreno e as passagens de cada habitação. A alvenaria escura, os pátios agrupados e a presença da pesca seguem as referências reunidas em [Cafarnaum — cenário](CAFARNAUM-CENARIO.md), incluindo a [entrevista arqueológica com Eugenio Alliáta](https://cmc-terrasanta.com/en/media/news/13281/capernaum,-peter%27s-hometown) e a [cronologia do sítio](https://en.parks.org.il/reserve-park/kfar-nahum-capernaum-national-park/).

A posição das 434 casas e das bancas, os padrões dos tecidos, a distribuição de parreiras e os objetos nas paredes são interpretações para o jogo. A quantidade de postos comerciais e de serviço depende do espaço livre no mapa.

- As quinas de basalto têm faces cortadas e relevo irregular. O reboco termina acima da base de pedra e respeita os vãos das janelas e portas. Um postigo aberto fica junto à parede.
- As parreiras partem da cota do terreno. Uma estrutura de madeira sustenta ramos, cachos e folhas dobradas com nervuras. As folhas mais baixas ficam fora do vão de circulação.
- Varais unem cantos opostos. Cada trecho recebe a inclinação entre os pontos de apoio. O vento movimenta as barras livres por uma função do relógio do jogo. Repetir o mesmo instante mantém o mesmo desenho. Esse movimento é uma aproximação visual, sem simulação de colisões de tecido.
- Na feira há armações, toldos de linho, cestos, cerâmicas, peixes, grãos, frutas e pães. O atlas de alimentos tem relevo derivado de uma superfície de altura. A corda do poço acompanha o balde durante a retirada de água.
- As marcas de contato acompanham a malha do terreno nas soleiras, jarros, mesas e pés dos toldos. As lucernas das fachadas projetam uma mancha local de luz ao entardecer e à noite. A iluminação dos interiores continua independente.
- As novas peças decorativas usam os limites físicos existentes. O acesso às casas, o giro das portas, os serviços e as interações continuam sob controle dos sistemas de jogo. Os cestos de exposição e os panos do varal são elementos de cenário.

## Uso dos materiais

As tramas de linho, folhas de parreira, redes, crostas assadas e trançados de junco são gerados localmente em TypeScript. Os mapas de superfície aproveitam o catálogo existente da [Poly Haven, licença CC0 1.0](https://polyhaven.com/license).

| Superfície | Material | Autoria |
| --- | --- | --- |
| Pedra | [Stone Wall](https://polyhaven.com/a/stone_wall) | Charlotte Baglioni e Dario Barresi |
| Reboco | [Rough Plaster Broken](https://polyhaven.com/a/rough_plaster_broken) | Rob Tuytel |
| Lajes | [Cobblestone Floor 02](https://polyhaven.com/a/cobblestone_floor_02) | Rob Tuytel |
| Palha | [Thatch Roof Angled](https://polyhaven.com/a/thatch_roof_angled) | Rob Tuytel e Dimitrios Savva |
| Madeira | [Rough Wood](https://polyhaven.com/a/rough_wood) | Rob Tuytel |

Os manifestos [de habitações](../public/textures/dwellings/SOURCES.json) e [de madeira](../src/data/facade-materials-r13.json) registram as fontes e os formatos.

## Distância, física e memória

O quarteirão mantém a colisão e a posição de cada porta na simulação. A câmera e o jogador escolhem o nível de detalhe visual. Uma troca de nível lê a posição atual da folha móvel, inclusive durante a abertura. Ao voltar de outra região, o jogo reconstrói a geometria estática e restaura a posição visual da porta a partir da simulação.

| Regra | Computador | Móvel |
| --- | ---: | ---: |
| Ativar malha detalhada do setor | 36 m | 23 m |
| Retirar detalhe ao se afastar | 40 m | 27 m |
| Preparar ao se aproximar | 54 m | 41 m |
| Limite de setores residentes no mapa testado | 32 | 20 |
| Ferragens detalhadas | 21 m | 14 m |
| Bancas completas ao se aproximar | 22 m | 16 m |
| Bancas completas ao se afastar | 25 m | 19 m |
| Silhuetas distantes | 670 m | 320 m |

As distâncias das casas são medidas até o retângulo dos centros de cada setor. Cada setor reúne até cinco casas. As silhuetas compartilham lotes maiores, com índices compactados. A faixa entre os limiares de entrada e saída evita trocas contínuas perto da fronteira. As peças pequenas usam uma grade de 16 m e lotes de instâncias com limites calculados após cada atualização.

O Web Worker prepara um setor por vez e transfere os vetores de vértices, normais, cores, coordenadas de textura e índices. O processo principal cria as malhas com os materiais que já estão carregados. Se o worker estiver indisponível, a preparação local avança por casa e por material em momentos ociosos. Uma mudança instantânea para um ponto distante pode exigir trabalho síncrono para preencher a nova vista. A remoção do cache libera a geometria de cada setor e preserva os materiais compartilhados.

## Verificação

Com Node 24 e as dependências do projeto instaladas, na raiz do repositório, execute os comandos abaixo.

```sh
npx tsc --noEmit
node --test test/quarter*.test.ts test/dwellings.test.ts test/handwork-city.test.ts test/town-life-layout.test.ts
node tools/quarter/bench.mjs
node tools/quarter/bench.mjs mobile
```

O ensaio usa seis câmeras, o terreno do jogo e o arranjo de 434 casas. Um bloco com dimensões conservadoras representa o muro auxiliar que normalmente vem do arquivo GLB. O percurso de colisão combina altura, movimento, obstrução e visibilidade. O valor de verificação dessa sequência permaneceu em `20674.059652371` nos dois perfis.

A tabela compara o primeiro protótipo com fachadas e feira enriquecidas, anterior à otimização, com esta revisão. O programa reproduz os números da versão presente na árvore de trabalho. As imagens de comparação da arquitetura usam uma referência visual anterior, o código de casas do commit `116a85e`.

| Medida | Protótipo no computador | Atual no computador | Protótipo móvel | Atual móvel |
| --- | ---: | ---: | ---: | ---: |
| Triângulos médios por câmera | 351.296 | 191.975 | 155.434 | 83.157 |
| Triângulos médios em uma passagem de sombras | 349.318 | 192.521 | 173.047 | 96.406 |
| Chamadas médias de desenho da câmera | 85 | 80 | 56 | 51 |
| Geometria ligada à cena na abertura, MB | 108,80 | 15,69 | 107,52 | 12,53 |
| Geometria após preparar os vizinhos, MB | 108,80 | 20,54 | 107,52 | 15,98 |

Os números acima contam a geometria das casas, dos elementos externos e das bancas. Cada vetor compartilhado de geometria ou instâncias conta uma vez. A memória é medida em MB decimais. Texturas, recursos internos do driver, personagens, árvores, céu e o restante do jogo ficam fora do ensaio. A passagem de sombras usa uma câmera ortográfica de 36 m. O custo de uma cena completa varia com o backend e o número de cascatas. Este ensaio não mede FPS, DLSS nem o desempenho de uma placa específica.

Em um teste isolado no Chromium com WebGL 2 e SwiftShader, o percurso de 736 posições teve oito setores construídos na abertura e mais 56 preparados pelo worker no computador. No perfil móvel foram cinco setores na abertura e mais 46 no worker. Durante esse trajeto, nenhuma nova construção síncrona foi necessária. O percentil 99 da sincronização da cidade ficou em 0,90 ms e 0,60 ms, respectivamente, com um pico de 34,6 ms e um de 10,4 ms no ambiente compartilhado. A medição separa a atualização da cidade do desenho do quadro. Os testes visuais usam a mesma câmera, luz e terreno nos pares de referência da rua, da padaria, da casa e da cena noturna.
