# Pomares e caminhos da Galileia

A paisagem usa o [relevo da região](RELEVO-GALILEIA.md) para escolher onde aparecem oliveiras, palmeiras, arbustos, tufos secos, afloramentos de basalto e pequenos alinhamentos de pedra. As posições vêm de regras de composição do cenário. Não há um levantamento histórico das árvores ou das divisas de cada propriedade.

## Do centro à estrada

A vegetação original de Cafarnaum continua no centro. As novas árvores começam a aparecer a 510 m da origem e atingem a densidade regional a 842 m. O gerador verifica os troncos do cenário original na zona em comum. Dois campos de variação, com escalas de 155 m e 49 m, atravessam as bordas das células. As fileiras mais regulares aparecem nas áreas cultivadas. Altitude, exposição e inclinação modulam as clareiras, os arbustos e os afloramentos. As palmeiras ficam nas cotas mais baixas e suaves.

A superfície de contato usa os mesmos triângulos de 12 m do solo próximo. Cada amostra guarda a altura e as duas componentes de inclinação. A base de uma pedra ou moita acompanha o chão e o eixo do tronco permanece vertical. Ao longe a posição acompanha a transição para a malha de 24 m. A sombra projetada das plantas próximas usa a luz da cena. Uma mancha de contato de bordas suaves reforça o apoio visual dos troncos e das rochas.

As cinco praças têm um raio livre de pelo menos 14 m. Os troncos, as rochas e os arbustos ficam a pelo menos 10 m dos limites das casas e entradas. Tufos baixos podem ocupar os intervalos. Os troncos e blocos com colisão deixam pelo menos 20 m de margem horizontal para a circulação e o desembarque. Os alinhamentos baixos seguem as curvas de nível e se interrompem em caminhos e mudanças bruscas de inclinação.

## Lavouras e margens

No computador, em qualidade acima da baixa e com a região expandida ativa, as estradas de pelo menos 3 m orientam pequenas lavouras. A distribuição favorece as aproximações às cinco povoações e a saída norte de Cafarnaum. A posição, a rotação e a cor de maturação de cada gleba dependem da semente do trecho. As áreas urbanas ficam livres, com um afastamento de 538 m da origem e de 190 a 247 m das outras praças.

Cada módulo de 4,8 × 4,4 m reúne duas fileiras. O terreno precisa estar entre 2,1 e 480 m acima do lago, com inclinação de até 19,7%. Os quatro cantos do módulo passam por um segundo teste para evitar desníveis bruscos. As fileiras param antes da pista, dos troncos e das casas. Cada variedade de cor usa as mesmas folhas e espigas, desenhadas numa textura gerada localmente. Só as pontas balançam com o vento. A sombra das espigas próximas e dos juncos acompanha a luz da cena.

Os acostamentos recebem ervas e seixos entre 1,32 e 6,8 m depois da borda da pista. Na costa, os juncos e seixos ficam na areia seca, fora de um raio de 3,6 m da entrada de cada cais. O gerador compara o plano de apoio com a altura da malha nos quatro cantos de uma área de 3 × 3 m e rejeita diferenças acima de 5,4 cm. O detalhe baixo deixa de ocupar a memória da célula antes de as árvores distantes saírem de cena.

## O que ocupa espaço

As árvores e os blocos grandes têm colisão circular independente da qualidade gráfica. O teste `blocked(x,z,r)` também funciona para uma célula que ainda não apareceu na câmera. Os galhos, os tufos, as lavouras, os juncos, os seixos e as fiadas baixas são decorativos. A vegetação dessa camada não pode ser derrubada ou coletada.

A lista de estradas e ruas é imutável e compartilhada entre `galileeGrove`, o sexto argumento de `props` e a opção `lanes` de `groundCover`. O índice agrupa trechos em quadrados de 48 m e evita varrer todas as estradas durante a caminhada. Os tufos de chão crescem nas margens, deixando livre a faixa de passagem. Seixos e palha ainda podem aparecer sobre a terra batida.

Em Cafarnaum, o filtro de vias roda depois da distribuição original. Assim, a retirada de um obstáculo não altera os sorteios de posição, rotação e escala dos demais. Uma árvore retirada também sai das consultas de colisão. Os blocos antigos passam por um teste final de ocupação com as dimensões de cada malha já posicionada, inclusive quando a origem do modelo está fora do centro.

## Limites por perfil

| Alcance em metros | Computador | Perfil leve |
| --- | --- | --- |
| Oliveiras, quatro níveis de detalhe | 24 / 79 / 203 / 672 | 14 / 45 / 119 / 378 |
| Palmeiras, quatro níveis de detalhe | 27 / 88 / 226 / 672 | 16 / 50 / 138 / 378 |
| Basalto, dois níveis | 47 / 206 | 28 / 122 |
| Arbustos, dois níveis | 27 / 142 | 14 / 78 |
| Tufos secos | 69 | 38 |
| Fiadas de pedras | 138 | 76 |
| Sombras de contato | 184 | 95 |
| Fileiras de cereal, três níveis | 28 / 78 / 232 | Desligado |
| Juncos da margem | 63 | Desligado |
| Ervas dos acostamentos | 58 | Desligado |
| Seixos das margens | 39 | Desligado |

Cada célula de 96 m tem uma semente fixa. Uma janela acompanha o jogador e prepara as próximas células por distância. As mais próximas recebem prioridade imediata depois de uma troca de posição. O trabalho restante se reparte entre quadros. Uma reserva de até 64 células separada da janela atende às consultas de colisão. Os objetos distantes deixam de ocupar os lotes ativos e reaparecem nas mesmas posições ao voltar.

As matrizes de troncos e copas são compartilhadas. Cada troca de detalhe reaproveita os espaços liberados e respeita uma capacidade calculada a partir da grade. A vegetação regional original usa no máximo 23 lotes de desenho por perfil na passagem principal, antes de sombras ou pós-processamento. Os buffers de transformação e cor reservam 3.184.632 bytes no perfil de computador e 1.069.916 bytes no leve. Esses números excluem geometrias, texturas, cópias de GPU e memória dos demais sistemas. `diagnostics()` informa os lotes, triângulos, contagens por nível, área ativa e fila de geração.

No perfil de computador a camada de lavouras e margens acrescenta até seis lotes e 1.441.340 bytes em matrizes e cores. A textura das espigas tem 1.024 × 256 pixels. Os três níveis de detalhe usam 256, 72 e 20 triângulos por módulo. A contagem separada fica em `diagnostics().fields`. No perfil leve a geometria e a textura dessa camada nem chegam a ser criadas.

## Recursos

- O atlas botânico e as malhas próximas vêm de `tools/grove/pack.mjs` e `src/grove-shapes.ts`. Na partida, a região reutiliza os materiais, troncos, copas e o vento da vila.
- A casca de oliveira usa [Bark Willow 02](https://polyhaven.com/a/bark_willow_02), de Charlotte Baglioni. A de palmeira usa [Palm Tree Bark](https://polyhaven.com/a/palm_tree_bark), de Dimitrios Savva e Rico Cilliers. Ambas têm licença CC0. O [catálogo do projeto](../public/grove/SOURCES.json) identifica os arquivos e seus hashes.
- O basalto, a textura de grãos minerais, os brotos agrupados e as silhuetas distantes são criados localmente em `src/galilee-grove-shapes.ts`. A câmera pode contornar as copas sem girar as folhas para o observador.
- O atlas de espigas, os pares de fileiras, os juncos e os seixos de beira de estrada vêm de `src/galilee-fields-shapes.ts`. As fileiras combinam faixas longitudinais e brotos transversais com orientação fixa no mundo. O algoritmo da distribuição está em `src/galilee-fields-layout.ts`.

## Verificação

Execute no Node 24, a partir da raiz do projeto.

```sh
npm run typecheck
node --test test/galilee-fields.test.ts test/galilee-grove.test.ts test/ground-cover.test.ts test/grove.test.ts test/galilee-field.test.ts
node tools/galilee_access.mjs
node tools/galilee_roads_walk.mjs
```

No ensaio de caminhada, as 1.866 árvores do cenário central permaneceram nos mesmos lugares. A simulação de 66 trechos verificou 325.438 m de ida e volta pelas 33 estradas. O ensaio de acesso também percorreu as ligações entre a praça, a saída para o norte e o cais. Essas simulações verificam a circulação com obstáculos estáticos, sem medir a taxa de quadros.

Os testes comparam as alturas com a interpolação da malha, verificam acessos, margens e contatos, percorrem estradas, atravessam o lago, chegam ao limite e retornam. Também comparam o conjunto visível de troncos e pedras com uma geração independente e verificam o descarte dos recursos emprestados pela vila.

Para conferir visualmente, um trecho de estrada para Genesaré fica em `x = -3963, z = 1334`. Duas oliveiras próximas ficam visíveis a partir de `x = -5665, z = 2110`. As comparações de desenvolvimento usam o mesmo relevo, luz, estrada e câmera, alternando a visibilidade do grupo `Bosques da Galileia`. A captura isolada em Chromium com WebGPU e SwiftShader não mede o desempenho de uma placa dedicada.


O teste de deslocamento percorre 434 m na saída norte e outros 434 m perto da margem de Betsaida. A cada 31 m compara a contagem de módulos, ervas, juncos e seixos com uma geração independente. Também testa as quatro passarelas, o retorno após mudar de região e o desligamento no perfil leve.

### Amostras da camada de lavouras e margens

Com a rede regional e as moradias do teste, sem carregar a vila central, após estabilizar a fila de células no perfil de computador, foram observadas as seguintes contagens na passagem principal. São valores da cena naquele ponto. As contagens de lotes e triângulos excluem a camada original de bosques e as sombras.

| Posição no mapa em metros | Módulos de cereal | Ervas | Juncos | Grupos de seixos | Lotes | Triângulos |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Centro de Cafarnaum (0, 0) | 0 | 0 | 0 | 0 | 0 | 0 |
| Saída norte (0, -831) | 394 | 53 | 0 | 17 | 5 | 22.865 |
| Cais de Betsaida (3384, -840) | 0 | 0 | 273 | 67 | 2 | 20.655 |

Para comparar a lavoura no nível do caminho, use `x = -1, z = -827` olhando em direção a `x = -28, z = -806`. Para ver a organização das glebas de cima, use `x = 4, z = -843`, a 29 m de altura. Alterne apenas o grupo `Campos e margens da Galileia`. As fotos isoladas mantêm as árvores da vila ligadas e por isso podem diferir um pouco da tabela.
