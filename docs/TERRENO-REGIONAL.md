# Terreno regional da Galileia

A Galileia tem **30.720 m de lado**. A área central de 3.072 m continua a cargo da malha de Cafarnaum. Ao redor dela, a malha regional cobre 934,281216 km², incluindo o fundo do lago. Os [dados de elevação e os limites históricos](RELEVO-GALILEIA.md) descrevem o recorte completo. A extensão do terreno e a área alcançável pelo jogador diferem conforme água, inclinação, obstáculos e margem de movimento.

## Instalação na cena

1. Carregue `GalileeField` e conecte o campo com `terrain.extend`. A altura em metros continua acessível por `terrain.heightAt(x,z)`.
2. Adicione `groundMesh` à raiz da cena com `terrain.n - 1` segmentos. A malha externa lê as normais, as cores e a vegetação sugerida pela cor de 1.024 vértices do perímetro. O centro permanece intacto.
3. No modo regional, instale `galileeLand(scene, terrain, groundTextures, mobile)` no lugar do antigo `farMesh`. Use 36.864 m para o lado do plano de água. A área adicional é cênica.
4. Entregue as polilinhas de estradas e ruas em metros a `land.setRoads(lanes)`. Passe o retorno a `connectCoreRoads(ground, groundTextures, field)` para compartilhar a pintura com a vila. Refaça essa ligação a cada troca do conjunto de vias.
5. Chame `land.update(player.pos)` antes de renderizar, inclusive no quadro de uma viagem rápida. `land.diagnostics()` informa a fila pendente, os níveis ativos, os buffers e a resolução das vias. `land.dispose()` libera geometrias, material e texturas próprias. Os mapas PBR de origem e a malha da vila pertencem ao chamador.

## Solo, contato e custo em movimento

A grade regional de origem mede a elevação a cada **24 m**. A malha de perto interpola essa grade a cada **12 m**, com a mesma diagonal sudoeste–nordeste de Cafarnaum. Isso mantém o contato calculado por `renderedGroundHeight` nos dois triângulos de cada célula. Os 12 m representam uma subdivisão gráfica. A interpolação não aumenta a resolução do levantamento.

O mapa usa 1.584 lotes de 768 m agrupados em 100 setores. A câmera pode descartar setores fora do enquadramento. As distâncias da tabela são horizontais, em metros, até a parte mais próxima de cada lote. A transição de altura acontece por vértice. A coluna de carga indica quando o nível mais fino entra na fila.

| Passo da grade | Transição no PC | Carga no PC | Transição móvel | Carga móvel |
| --- | ---: | ---: | ---: | ---: |
| 12 → 24 m | 310–530 | 656 | 172–258 | 372 |
| 24 → 48 m | 1.040–1.550 | 1.740 | 580–855 | 1.005 |
| 48 → 96 m | 2.580–3.750 | 4.060 | 1.700–2.250 | 2.450 |
| 96 → 192 m | 5.900–7.900 | 8.300 | 3.860–4.920 | 5.200 |

A seleção reavalia os lotes a cada 16 m de deslocamento, com uma folga de 96 m na saída de um nível. A fila dá prioridade ao entorno do jogador. Se uma sequência de viagens interromper as atualizações, os lotes finos deixados para trás são liberados ao saltar duas faixas de distância. Na chegada a um novo ponto, a vizinhança de 160 m recebe a grade fina de imediato. O horizonte pode se refinar por mais alguns quadros. Após a fila terminar, a câmera estacionária não reconstrói o terreno.

No encontro de duas resoluções, as células do lado mais grosseiro incorporam todos os pontos da borda mais fina, inclusive nos cantos. Os dois lados entram juntos no quadro. Os vértices duplicados têm atributos e deslocamentos iguais. O setor reaproveita os buffers disponíveis e envia somente o trecho ativo à GPU. O cache de buffers temporários de CPU é limitado a 6 MiB no PC e 3 MiB no móvel.

## Materiais e caminhos

O material usa a mesma orientação de UV e as mesmas fotografias de cascalho, terra e areia da vila. A altura, a exposição da encosta, a inclinação e a curvatura local modulam a paleta. A terra usa os canais de normal e rugosidade disponíveis. Os setores próximos projetam sombras e todos podem recebê-las. À distância, a profundidade da névoa é ajustada no material regional, preservando a cor da iluminação da cena e o valor original junto à vila.

As vias são pintadas no solo. Cada polilinha fornece `points` com coordenadas `x` e `z` e `width` com a largura total em metros. Uma tabela RG8 aponta para páginas de cobertura R8 que contêm vias. A página vazia é compartilhada. O filtro linear conta com dois texels de margem para que o traçado atravesse cada página. O custo do sombreador independe do número de segmentos. A máscara de uso da vila, as rotas de missão e o solo regional mantêm suas funções.

Na medição com 4.219 segmentos de estradas e sem as ruas das praças, 4.569 páginas de 64 m ocuparam 17.107.200 bytes no PC e 4.622.400 no perfil móvel, somando tabela e atlas. A resolução da máscara resultou em 1,14 e 2,46 m por texel, respectivamente. O total muda com a rede inserida. Os atlas têm limites de 4.096 e 2.048 texels por lado. Redes excepcionalmente densas podem recorrer a páginas de 192 m.

## Limite cênico

O limite físico fica em ±15.360 m. Além dele há oito faixas de fundo, até ±18.432 m, para o horizonte continuar visível quando o jogador olha para fora. Elas prolongam as mesmas bordas dos setores, sem abrir uma nova área de exploração. A altura de colisão, o mapa e o arquivo de elevação regional ignoram essas faixas.

Os perfis de [galilee-land-scenery.ts](../src/galilee-land-scenery.ts) reaproveitam as sobras dos 72 ladrilhos Terrarium z13 do levantamento. A fonte é AWS Terrain Tiles, Mapzen, SRTM/GMTED2010 do USGS e ETOPO1 da NOAA, com [somas de verificação](../data/galilee-tiles.sha256). O mosaico local alcança cerca de 3,2 km além do lado oeste, 3,0 km a leste, 0,9 km ao norte e 1,2 km ao sul. Fora da parte disponível, a última amostra é prolongada na névoa. Essa porção é uma aproximação visual.

A tabela guarda alturas inteiras relativas ao lago. Cada anel contém as faces oeste, sul, leste e norte, nessa ordem. São 321 amostras por face, de −15.360 a +15.360 m com passo de 96 m, projetadas radialmente até a distância do anel. A primeira faixa suaviza a passagem entre a tangente local e o perfil cênico. As normais e cores das faixas usam a variação radial e transversal dos perfis.

### Conferência dos perfis

Com as cópias locais dos ladrilhos usadas pelo gerador regional, o trecho abaixo reconstrói e confere as 10.272 alturas decorativas. Ele lê os arquivos locais e confere os hashes antes da composição. A área conectada à água do sul recebe a cota de fundo de −9 m. A terra seca tem cota mínima de 1 m nessas faixas de fundo.

```sh
python -B - <<'PYTHON'
from pathlib import Path
import json, math, re, sys
import numpy as np
from scipy import ndimage
sys.path.insert(0, "tools")
from build_galilee import CACHE, SUMS, mercator, read_tile

meta = json.loads(Path("public/world/cafarnaum.json").read_text())
place = meta["center"]
cx, cy = mercator(place["lon"], place["lat"])
metres = 40075016.686 * math.cos(math.radians(place["lat"])) / (256 * 8192)
known = {name: sha for sha, name in (s.split() for s in SUMS.read_text().splitlines())}

def tile(x, z):
    assert (CACHE / f"13_{x}_{z}.png").is_file()
    return read_tile((x, z), known)[-1]

grid = np.block([[tile(x, z) for x in range(4901, 4910)] for z in range(3299, 3307)])
grid -= meta["lake_level_m"]
low = ndimage.label(grid <= .05)[0]
water = low == low[-1, round(cx - 4901 * 256 + 4400 / metres)]
grid[water] = -9
grid[~water] = np.maximum(1, grid[~water])
samples = []
for r in (72, 216, 432, 792, 1176, 1632, 2256, 3072):
    a = np.arange(-15360, 15361, 96) * (15360 + r) / 15360
    b = np.full_like(a, 15360 + r)
    for x, z in ((-b, a), (a, b), (b, a), (a, -b)):
        u = x / metres + cx - 4901 * 256 - .5
        v = z / metres + cy - 3299 * 256 - .5
        samples.extend(np.rint(ndimage.map_coordinates(grid, [v, u], order=1, mode="nearest")))
text = Path("src/galilee-land-scenery.ts").read_text().split("new Int16Array([")[1].split("])")[0]
stored = np.fromstring(re.sub("//.*", "", text).strip().rstrip(","), dtype=np.int16, sep=",")
np.testing.assert_array_equal(stored, samples)
print(len(stored))
PYTHON
```

## Verificação

Execute `npm run typecheck` e `node --test test/galilee-land.test.ts test/galilee-field.test.ts test/galilee-roads.test.ts test/ground-surface.test.ts test/far-surface.test.ts` a partir da raiz do jogo.

O teste de topologia mede a área projetada, o sentido de todos os triângulos e os pares de arestas na instalação, durante uma troca de detalhe e depois da estabilização. O teste de viagens repetidas pula entre 24 cantos sem deixar a fila terminar e verifica o limite de memória. O teste de contato lança raios verticais sobre lotes de ambas as qualidades imediatamente após cada salto. Ele exige desvio inferior a 0,12 mm em relação aos triângulos do jogo. Essa tolerância verifica a consistência numérica interna, sem indicar precisão geográfica.

| Medida na origem, somente malha externa | PC | Móvel |
| --- | ---: | ---: |
| Triângulos, incluindo as faixas cênicas | 164.824 | 92.408 |
| Vértices nos setores | 103.948 | 64.188 |
| Atributos e índices antes do primeiro envio à GPU | 8.473.200 bytes | 5.175.984 bytes |

Essas contagens incluem os setores fora do enquadramento. O consumo total também inclui as cópias de construção dos lotes, o cache de CPU, os mapas de superfície e eventuais conversões de índice do renderizador. A prévia do terreno, do lago e do céu foi executada em Chromium no Linux, com WebGPU e WebGL2 por software. As capturas testam a composição e os dois caminhos de renderização. Elas não medem desempenho em uma RTX nem em um telefone real.

### Perfil de deslocamento

Uma execução isolada com Node 24.22 em Linux compartilhado mediu somente a chamada de `land.update` com o campo regional carregado. Após cinco viagens rápidas com estabilização da fila, o roteiro percorreu 36.000 posições, de `(15000,14900)` em incrementos de `(-0.30,-0.25)` m, totalizando cerca de 14,06 km. O p99 inclui quadros sem mudança de nível.

| Tempo de atualização do terreno | PC | Móvel |
| --- | ---: | ---: |
| Percentil 99 | 0,344 ms | 0,190 ms |
| Percentil 99,9 | 2,150 ms | 1,381 ms |
| Maior tempo observado na travessia | 25,249 ms | 11,541 ms |

O custo de desenho, reflexos, envio de buffers, outras simulações e carregamento inicial fica fora dessa medição. Picos de tempo ainda são possíveis. Em um segundo roteiro, 90 saltos entre cantos de lotes em quadros consecutivos interromperam repetidamente a fila. Os buffers ativos dos setores atingiram picos de 7,93 MiB no perfil de PC e 6,89 MiB no móvel durante esse roteiro. A contagem exclui o armazenamento de CPU dos lotes e das vias.

Em uma travessia de câmera de 72 quadros pela junção oeste, com luz direcional e um objeto de teste projetando sombra, a fila terminou vazia tanto em WebGL2 no perfil móvel como em WebGPU no perfil de PC. A malha trocou 36 e 72 níveis de lote, respectivamente. O teste usou um deslocamento programado para inspecionar a renderização, inclusive sobre água rasa.
