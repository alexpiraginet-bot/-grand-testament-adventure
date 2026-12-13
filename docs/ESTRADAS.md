# Estradas da Galileia

A saída norte de Cafarnaum, a cerca de 457 metros da origem do mapa, dá acesso a **162,72 km de caminhos**. A partir dali, suba a encosta até Corazim, siga pelo delta até Betsaida ou acompanhe a margem oeste em direção a Genesaré, Magdala e Tibérias. As trilhas interiores voltam a se encontrar nos vales e nas cristas. Há também quatro ramais para os embarcadouros.

A rede regional tem 33 trechos, 27 pontos de ligação ou chegada e 4.252 vértices. A largura total varia de 3,3 a 4,8 m. As distâncias são projeções horizontais do eixo de cada via. Essa conta exclui as ruas internas dos povoados. As duas ligações de Cafarnaum, do mercado à saída norte e do mercado ao cais, entram separadamente por `accessTrails()` em `galilee-access.ts`. Com esses 836 m, a rede guiada chega a 35 trechos e **163,56 km**. O traçado é uma interpretação para o jogo sobre o relevo regional. A posição exata das estradas e dos cais na Antiguidade é incerta.

| Destino a partir da saída norte | Distância pela rede |
| --- | ---: |
| Corazim | 3,19 km |
| Cais de Betsaida | 4,57 km |
| Praça de Betsaida | 6,14 km |
| Praça de Magdala | 11,75 km |
| Praça de Tibérias | 18,86 km |

## Terreno e circulação

O gerador `tools/galilee_roads.mjs` confere o SHA-256 do campo de elevação e combina a malha de Cafarnaum com os dados regionais. A busca A* usa amostras a cada 6 ou 12 m, com custo maior nas encostas, nas aproximações da água e nas subidas fortes. A vegetação existente fica protegida perto de Cafarnaum. Na região ampliada, os caminhos e as ruas orientam a colocação das árvores, rochas, casas e barracas.

O gerador arredonda as curvas, remove pontos redundantes e revisa as voltas mais íngremes. Antes de gravar o catálogo, confere a inclinação longitudinal na interseção com cada aresta da malha visível de 12 m. O limite ao longo do eixo é de 30% de rampa, cerca de 16,7°. A verificação do piso seco cobre o centro e os dois lados da via em intervalos de até um metro.

`galileeRoads(terrain)` decodifica o catálogo local quando a região está carregada. O jogo dispensa a busca de terreno durante a partida. `connectCoreRoads` aplica a mesma cobertura de terra batida às duas malhas, usando as coordenadas do mundo. A textura pertence ao terreno regional. Ao chamar `setRoads` de novo, passe o campo retornado a `connectCoreRoads` no mesmo quadro. O valor nulo remove a cobertura e restaura o material original.

## Guia de percurso

`shortestRoadPath(roads, from, to)` projeta cada extremo no trecho mais próximo, inclusive em curvas. O algoritmo de Dijkstra seleciona as ligações pela distância em metros. O índice de comprimentos é reaproveitado enquanto o vetor de estradas permanecer o mesmo. Use um novo vetor quando o traçado mudar.

Se um ponto estiver a mais de 720 m da rede, se os acessos somados já excederem a distância direta ou se os trechos estiverem desconectados, o guia devolve o rumo direto. Os acessos fora das estradas podem encontrar água, casas ou outros obstáculos. Dentro das vilas, `cartography-route.ts` pode refinar o acesso ao destino.

O `RegionalGuide` só habilita a caminhada automática quando há uma rota. Até 96 m, usa o mesmo `WalkingGuide` do mapa local. Entre 96 e 720 m, aproveita o caminho existente se o acesso for curto e o desvio pequeno. Nas viagens regionais, `roadSection` seleciona os trechos conectados e `footpath` verifica o acesso nas duas extremidades. Uma porta trancada encerra o percurso na maçaneta até a abertura. Um alvo sem acesso fica indicado pela bússola.

Use `sync(posição, destino, agora)` para atualizar o guia com o relógio em milissegundos. Enquanto `pending` estiver ativo, `advance(3)` executa uma parte da busca com orçamento de aproximadamente 3 ms. Quando `usable` estiver ativo, o botão de caminhada pode passar `points` ao piloto.

A classe `RoadCruise` segue uma cópia da linha na ordem dos vértices. O controle de movimento recebe o deslocamento de cada quadro, inclusive nas curvas e na chegada. O guia nunca atribui a posição final diretamente ao personagem. Uma viagem de ida e volta pode passar pela mesma coordenada várias vezes.

- `start(pontos)` aceita a linha uma vez, com a posição atual no início. `active`, `status` e `remaining` informam o estado e os metros restantes.
- `step(pos, dt, velocidade, mover)` usa segundos e metros por segundo. Forneça uma função que chame o mesmo `VillagePhysics.move` e os mesmos bloqueios do movimento manual. O limite é de 5,2 m/s e 0,1 segundo por quadro.
- Após cerca de 1,6 segundo sem avanço sustentado, o guia passa para `blocked`. Um impedimento breve permite seguir a viagem. O guia também identifica posições inválidas e deslocamentos maiores que o passo solicitado.
- `cancel()` devolve o controle livre. A interface pode cancelar ao trocar de alvo, embarcar ou assumir o movimento manual.

## Verificação local

Com Node 24 e as dependências do projeto instaladas, execute os comandos na raiz do repositório.

```sh
node tools/galilee_roads.mjs --check
node --test test/galilee-roads*.test.ts test/galilee-cruise.test.ts
node tools/galilee_roads_walk.mjs
```

O primeiro comando compara o resultado com o catálogo versionado. Para gravar um novo catálogo após uma mudança intencional, remova `--check`. Os testes comparam todos os 729 pares de pontos do grafo com um cálculo independente, examinam as margens e verificam curvas, idas e voltas, pausas e bloqueios.

O ensaio de travessia parte da praça de Corazim, percorre todas as estradas nos dois sentidos e volta à mesma praça sem reposicionar o personagem. São **325,44 km simulados** com caminhada, corrida e duração variável dos quadros. A simulação usa as paredes, as portas, os mercados, as mesas, o cais local, os troncos e as células de vegetação regional. O muro decorativo de pátio usa uma caixa de colisão de teste. Depois do retorno, 36 viagens independentes combinam quatro pontos de partida de Cafarnaum com as cinco praças e os quatro cais externos. Cada destino precisa ser atingido pelo controle de movimento, sem desvios do guia. Os pedestres em movimento, a renderização e o desempenho de GPU ficam fora desse ensaio.
