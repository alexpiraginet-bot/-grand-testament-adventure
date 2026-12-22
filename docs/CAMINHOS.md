# As margens dos caminhos de Cafarnaum

Na saída da feira, observe os fragmentos de cana perto das barracas e as folhas secas junto às raízes. Siga a estrada até o lago. No chão batido, a maior parte dos seixos é pequena e baixa. Perto da margem aparecem grupos de pedras mais claras ou escuras, conforme a umidade. Em terreno seco, procure tufos de relva com as folhas mais velhas arqueadas para fora.

O posicionamento é uma interpretação artística. A distribuição da vegetação e dos fragmentos não foi levantada em campo. A superfície, a topografia e os obstáculos continuam os mesmos.

## Onde os detalhes aparecem

- `ground-cover-layout.ts` divide o terreno em quadrados de quatro metros. As amostras respeitam a orientação das casas e das soleiras, o diâmetro dos troncos e o espaço das ruas. O algoritmo testa de novo cada broto que possa ultrapassar o limite livre da planta de origem.
- A altura e a inclinação seguem o triângulo que aparece na tela. Em mudanças bruscas de plano, o gerador descarta peças que poderiam flutuar. Há uma faixa livre de relva junto à água e no centro das vias.
- `ground-cover-shapes.ts` define a forma das pedras, dos talos partidos, das folhas dobradas, da relva e das ervas de folha larga. Cada tipo compartilha uma malha com variações individuais de escala, cor e orientação. A camada dispensa downloads adicionais.
- `ground-cover.ts` mantém perto do personagem as células necessárias e guarda a seleção anterior para o retorno. Quando o jogador percorre 1,45 m, os novos exemplares ocupam primeiro as vagas dos que saem. Girar a câmera no lugar preserva os buffers.
- No computador, o vento curva as pontas. A passagem do personagem comprime os talos e cria uma breve esteira de movimento. O efeito é visual e reversível. Ele não desloca objetos sólidos nem interfere na navegação.

## Qualidade e custo

| Perfil | Alcance da relva | Alcance dos fragmentos | Grupos por passe de cor | Sombras |
| --- | ---: | ---: | ---: | --- |
| Ultra | 17 m | 12,5 m | até 6 | contato e projeção solar |
| Alto | 13,5 m | 10 m | até 6 | contato e projeção solar |
| Leve e celular | 8,5 m | 6,5 m | até 5 | recebe luz e sombra do cenário |

O perfil leve usa menos exemplares e malhas mais simples. Não aplica vento nem a esteira dos passos. A posição das peças mantidas coincide com a do perfil completo para as mesmas rotas e obstáculos. A transição para o terreno distante é gradual.

Com `?debug`, consulte `__gta.groundCover()` no console. O campo `triangles` soma a geometria selecionada, `draws` conta os grupos visíveis da camada e `dropped` indica quantos exemplares ficaram de fora por falta de espaço na última atualização. A câmera pode descartar grupos. A passagem de sombra e os reflexos podem desenhá-los de novo.

## Verificação

```sh
npm run typecheck
node --test test/ground-cover.test.ts test/ground-village.test.ts test/grove.test.ts
```

Os testes cobrem a faixa livre das rotas, os acessos, o acúmulo de folhas sob copas, a estabilidade das amostras depois de viagens longas, a pressão dos passos e a ausência de alterações no relevo.

Em uma simulação local, percorremos os oito segmentos de `missionRoutes` com 495 posições. Cada trecho de comprimento L foi dividido em `ceil(L / 1.51)` partes. O cenário de teste continha as 434 casas, soleiras, bancas e árvores. Usamos um volume de referência para o muro decorativo. As caixas dos trabalhos e do cais e as rotas adicionais dos moradores ficaram de fora desse ensaio.

| Perfil | Mediana de triângulos | Percentil 95 | Máximo na rota | Máximo em 823 posições |
| --- | ---: | ---: | ---: | ---: |
| Ultra | 32.638 | 57.997 | 69.127 | 119.925 |
| Alto | 17.433 | 28.551 | 38.454 | 61.869 |
| Leve | 1.530 | 2.705 | 3.300 | 4.503 |

O ensaio maior incluiu as 495 posições da rota, 228 pontos em grade e 100 posições dispersas pela região. Não houve perdas por limite de instâncias. Os valores medem somente a geometria adicional por seleção. Não permitem estimar a taxa de quadros de uma placa ou de um celular.

## Revisão visual

Na primeira versão, alguns talos isolados pareciam plantados em intervalos regulares. A revisão agrupou brotos de tamanhos diferentes e curvou as lâminas externas. Também retiramos faces enterradas dos seixos para reduzir o custo de cada grupo. Em WebGPU com renderização por software, a cena isolada de terreno permitiu verificar a raiz fixa, a flexão e o retorno dos talos após a passagem do personagem.

### Comparação no jogo

Em uma cópia instrumentada do jogo, abrimos `?debug&q=ultra&gl=1` em Chromium com WebGL2 e SwiftShader, a 1280 × 800. Interrompemos o avanço da simulação, colocamos a câmera perto do chão e ocultamos o protagonista para ver a superfície. Em cada par, a única alteração deliberada foi a visibilidade do grupo `As margens do caminho`. Descartamos a primeira comparação em outro ponto porque parte da cena terminou de carregar entre os dois quadros.

| Vista | X (m) | Z (m) | Distância ao alvo | Chamadas sem e com detalhes | Triângulos adicionais no quadro |
| --- | ---: | ---: | ---: | ---: | ---: |
| Banca | −6,55 | 36,08 | 1,97 m | 321 → 330 | 97.651 |
| Esquina do mercado | −2,82 | 100,79 | 1,95 m | 353 → 362 | 82.105 |
| Margem do lago | −9,69 | 331,44 | 2,36 m | 438 → 448 | 86.670 |

As contagens incluem passagens de sombra e, na margem, o reflexo da água. Algumas texturas de moradores atingiram o tempo limite durante o ensaio em software. As imagens permitem conferir o chão, sem avaliar a qualidade final dos retratos. Não houve medição de DLSS nem de desempenho de uma GeForce neste teste.

### Perfil leve e retorno à mesma posição

Em Chromium com tela de toque emulada a 390 × 844, testamos a rua, a esquina do mercado, a descida ao lago e a margem. A camada acrescentou de 2 a 5 chamadas e de 1.304 a 3.172 triângulos desenhados por quadro nessas quatro vistas. A primeira tentativa, com prioridade de CPU reduzida, excedeu o limite de espera do roteiro de teste. O ensaio completo foi repetido com prioridade normal. Os números são do renderizador por software. Falta medir em aparelho físico.

Ao simular uma sequência de atualizações fora da câmera, o teste encontrou matrizes de pedras desatualizadas. A camada agora reúne todos os trechos de buffer que mudaram até a próxima leitura pelo renderizador. Também passou a usar a versão dos atributos para decidir quando reenviar os dados das instâncias. Na cena de terreno isolada, fizemos 14 atualizações da seleção no percurso de ida e volta. Com a câmera e o tempo da cena restaurados, os JPEGs inicial e final foram idênticos byte a byte em cada um dos dois testes, WebGL2 e WebGPU.
