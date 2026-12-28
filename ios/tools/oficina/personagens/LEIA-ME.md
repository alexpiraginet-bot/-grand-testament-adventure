# Oficina de personagens

Scripts de Blender 5.2 (só CPU, sem rede, sem serviços) que dão esqueleto, pesos, pano, rosto e níveis de detalhe aos personagens.
As malhas são **privadas**: entradas e saídas ficam em `ios/oficina-privada/` (ignorada pelo Git e fora do aplicativo; `ios/PrivateAssets/` entra inteira no aplicativo e só guarda o que ele usa). Nenhum script contém dados de malha.

## Um corpo esculpido em pose A → herói pronto

```bash
bash ios/tools/oficina/personagens/novo-heroi.sh ios/oficina-privada/novo/higgs/jesus-rodin.glb rodin
# um discípulo: altura em metros, nome dos arquivos que saem e o que o olho vê e a cor esconde
bash ios/tools/oficina/personagens/novo-heroi.sh MALHA.glb tiago --altura 1.81 --figura tiago --saida ios/oficina-privada/novo/discipulos
# um morador da rua
bash ios/tools/oficina/personagens/novo-heroi.sh MALHA.glb pastor --altura 1.73 --dicas sem-veu --rua homem
```

`--dicas` (separadas por vírgula): `braco-nu` (separa o braço da túnica na cava; serviu para o estivador da rua, mas no Tiago a beira do braço ficou parecendo uma almofada, e uma superfície só com `axila.py` ficou melhor), `sem-manto`, `manto-preso` (o manto não solta pontas), `veu`, `sem-veu`, `olhos=X:Y:X:Y` (olho esquerdo e direito da pessoa,
em milímetros para o lado e acima do chão). Elas só valem na etapa `preparar`. Olhe sempre `NOME-marcas.png` depois dela: olhos no lugar errado aparecem ali, em um minuto, e não no fim.
`--desde ETAPA` recomeça de uma etapa posterior.

Fora isso, nada é ajustado à mão: cinto, barra, gola, juntas, olhos e boca são achados na própria malha. Pede uma pessoa em pé, pose A, de frente para +z,
de túnica com cinto, com um material de cor, normal e aspereza. Cerca de 40 minutos em dez núcleos.

| Etapa | Script | O que faz |
|---|---|---|
| preparar | `preparar.py`, `corpo.py`, `manto.py`, `remendo.py` | mede o corpo, 1,78 m, pés em y = 0; fecha a perna sob a túnica; separa mangas do tronco; solta as pontas do manto e refaz a túnica que elas escondiam; fecha os furos que sobram (`remendo.py`); põe globos oculares e pálpebras |
| níveis | `niveis.py`, `reduzir.py` | perto (~45 mil triângulos), médio (~15 mil), longe (~4 mil), com mais malha em rosto, mãos e cabelo |
| assar | `assar_nivel.py` | cor sem luz pintada, normal e aspereza a partir da escultura; cada pano só recebe a cor do seu próprio lado e os retalhos de cor do outro são limpos; 4096, 2048 e 1024 |
| montar | `esqueleto.py`, `pesos.py`, `pano.py`, `passos.py`, `andar.py`, `montar.py` | 65 juntas do `heroi.glb` nas proporções novas, postura lida de `HeroPosture.swift`, malha de pano, rosto, clipes, medidas |
| axila | `axila.py` | muda só os pesos, nos arquivos prontos: onde um clipe estica ou vira o pano perto do ombro, a diferença é repartida com o tecido em volta |
| linho | `linho.py` | só para Jesus, nos quatro arquivos prontos: troca a saia em tubo por linho largo em pregas (abaixo, "A saia de linho") |
| manto | `manta.py` | só para Jesus, depois de `linho.py`: um manto tecido, do ombro esquerdo ao quadril direito (abaixo, "O manto e o cabelo") |
| mangas | `manga.py` | só para Jesus, depois de `manta.py`: duas mangas largas até o antebraço e a túnica inteira sob os braços (abaixo, "As mangas") |
| cabelo | `cabelo.py` | só para Jesus, depois de `manga.py`: ondas até os ombros em cartelas transparentes, com shader próprio |
| boca | `boca.py` | só para Jesus, depois de `cabelo.py`: os dois lábios e o bigode sobem juntos, 5 mm nos cantos e nada no meio; antes a boca caía e ele parecia aflito |
| barra | `barra.py` | só para Jesus, depois de `boca.py`: a saia da túnica 4 cm mais curta, juntas do pano e pele juntas; antes ela escondia o calcanhar e ele parecia deslizar. Mais de 4 cm, o pano fica leve demais: abre na parede e mostra a perna no salto de muro |
| emenda | `emenda.py` | só para Jesus, por último: a camisa que aparece no ombro e no peito direitos recebe a luz do linho ao lado (era um retalho cinza com a beira em serra), as riscas vermelhas continuam por cima dela e as nervuras do linho antigo ficam pela metade. A dobra de trás da beira do manto, que furava uma prega no peito como um fio laranja, fica 5 mm atrás do pano. O manto é tingido de garança velha (`DYE`), o triângulo de pele que faltava junto do pescoço é fechado (`HOLE`) e a beira da camisa sobe por trás do recorte do linho no peito (`NOTCH`). No rosto, o relevo da pele da testa fica em 30% e o do contorno dos olhos em 50% (`CALM`), a íris clareia para castanho (`IRIS`) e as pontas do cabelo esculpido, que furavam as mechas novas na têmpora, chegam para dentro (`LOCKS`). Os dois vincos na raiz do nariz recebem luz mais macia (`FROWN`). Do cabelo saem os fios soltos, as mechas que ficam isoladas do volume e as pontas que pendem abaixo dele (`SINGLE`, `ALONE`, `TIPS`): 1.516 faces nos corpos de perto, 160 no médio. Muda normais, duas figuras, uns 630 pontos e a lista de triângulos do cabelo |
| rua | `rua.py` | no lugar de montar, com `--rua`: 31 juntas e o formato `.mesh` |

Saem `heroi-4096.glb`, `heroi.glb`, `heroi-medio.glb`, `heroi-longe.glb` e, em `ios/oficina-privada/novo/oficina/`, `NOME-medidas.json` e `NOME-poses.glb`.

## Um morador da rua

`rua.py` escreve em `ios/oficina-privada/novo/pessoas/ID/` e acrescenta a pessoa ao `pessoas.json` ao lado, na forma de `src/data/portraits.json` e na leitura de `PersonMesh.swift`:
as 31 juntas com os mesmos nomes; um nível cheio (cerca de 45 mil triângulos) e três de rua (31.000, 8.300 e 2.050), cada um com corpo e rosto; vértice de 22 bytes, 12.000 unidades por metro, comprimido com gzip.
Mapas: rosto 1024 e 512, cor 1024 e 2048, normal 2048, aspereza 1024; `ultra` repete `high`. O `v` dos mapas conta de baixo para cima.
A mais que nas antigas: `clothes` (barra, cinto, gola, manga, em partes da altura) e `tones` (cor linear média da túnica e do manto; pele de rosto, mãos, braços e canelas em quatro números: 10 %, metade, 90 % e média).
Uma prega reta perde todos os pontos quando a malha é reduzida, e um triângulo do quadril à barra não acompanha o joelho: atravessa o pano de trás. `bendable` põe pontos no meio das arestas compridas da saia,
dentro do mesmo limite de triângulos nos níveis de rua (no nível cheio eles somam: a tintureira tem 60 mil).
As pernas escondidas pela roupa saem da malha, porque na rua não há física de pano. Quem carrega cesto precisa da pegada medida, e as pessoas novas ainda não a têm.

`saia.py` conserta antes de tudo uma escultura cuja saia comprida veio rasgada embaixo: corta o pano acima do rasgo e fecha a barra com um cone que continua as pregas.

## Uma malha antiga, já com esqueleto → a mesma pessoa, melhor

Nesta ordem, cada uma com `-- PESSOA PASTA`: `esculpir.py`, `vestir.py`, `reduzir.py`, `assar.py … 4096`, `pintar.py … 4096`, `armar.py … SAIDA.glb perto 2048`. `elenco.py` diz quem é quem.
Alisa a silhueta, dá relevo às pregas pintadas, refaz mapas e pesos e acrescenta as juntas de pano, rosto e dedos. A saia usa a mesma malha de pano (`pano.py`).
De longe: `longe.py -- PESSOA PASTA 6000` e `armar.py … SAIDA-longe.glb longe 1024` (mesmos mapas e os mesmos clipes já simulados).

Três coisas que as malhas antigas exigem, todas em `armar.py`:
- **Tampa da saia** (`outer`): a túnica curta é fechada por baixo. Essa tampa não entra na medida das filas, senão a barra abre como um sino.
- **Bainha** (`SEWN`): a malha de pano termina onde começa a dobra costurada, 1,5 cm acima da barra.
- **Coxa** (`with_the_leg`, `drawn_in`): a pele escondida segue a perna, não a bacia, e não é mais grossa que a perna que o pano conhece (`parts` em `pano.py`).

## Pano que vira com o braço

`avesso.py` roda sozinho no fim das duas linhas. Entre a manga e o tronco ficam retalhos feitos para a pose A; com o braço para baixo eles viram,
a normal aponta para dentro do corpo e o retalho sai preto. O script troca só as normais desses vértices pelas da postura de caminhar.

`axila.py` cuida do resto: atrás da axila o peso do braço caía de tudo a nada em dois ou três centímetros, e a corrida rasgava ali a manga ou o manto.
O arquivo de perto vai primeiro: os leves tentam também os pesos dele, já consertados, e fica o que esticar e virar menos.
A medida (esticado, pano virado) escolhe, mas não decide: num ensaio do Tiago ela melhorou e abriu um furo pequeno que se via andando. Olhar sempre de costas, andando e correndo.

O nível `-longe` (4 mil triângulos) mostra manchas cor de pele na frente da saia curta do Tiago, e a causa não foi achada. O `-medio` serve no lugar dele.

## Ver e medir

`mostrar.py antes-depois|poses|filme` desenha com Cycles; `medir.py` mede tronco, cabeça e joelho; `ver.py` mostra um GLB em qualquer pose.

## O pano

`pano.py` simula a saia e as pontas do manto como tecido de lã: nós com massa (0,35 kg/m²), fios que quase não esticam, pregas que abrem, ar, peso,
atrito e colisão com quadril, coxas, canelas, pés e, para o manto, tronco, braços e a própria saia. 60 passos por segundo, 8 subpassos.
O motor roda o mesmo cálculo em `Hero/ClothSheet.swift`: **o que mudar num lado tem de mudar no outro** (`WOOL` = `Wool`, `parts` = `part`).
A túnica foi modelada como um tubo reto preso pelo cinto: junto ao cinto as pregas abrem 6 %, da terceira fila para baixo até 60 %. Sem isso o passo não caberia na barra.
A montagem para com erro se alguma fila de uma malha de pano não segurar tecido nenhum (`pano.held`); `ClothSheetTests` confere o mesmo nos GLB.
As pontas do manto recebem o ar dos dois lados (`bow`, `wake`); a saia, encostada no corpo, menos (`front`, `lee`).
Enviesado: a saia é firme (`shear`), as pontas do manto são mais soltas (`drape`); firmes como a saia, voam feito tábua na corrida.
Medir o caimento sempre **em metros**: cada arquivo conta nas suas próprias unidades (no herói, uma unidade da bacia são 1,796 m).

## A saia de linho

A saia esculpida é um tubo estreito, e um tubo não balança. `linho.py ENTRADA.glb SAIDA.glb perto|medio|longe` (com o Python do Blender) a corta sob o cinto
e tece outra: uma malha só, 1,90 m de pano na barra em volta de um corpo que pede cerca de 1,3 m, em dez pregas desiguais. São 40 colunas por 9 filas de juntas, quatro
colunas por prega, para que a prega seja da malha e não só do desenho. É uma camada só: o lado de dentro é o mesmo pano, escurecido no shader.
As outras ilhas do mapa são reunidas em blocos inteiros e a saia ganha uma faixa própria embaixo. Sempre a partir do arquivo de antes da troca, nunca de um já trocado.
Com ela o herói passa de 256 juntas: `JOINTS_0` é de 16 bits.
O motor reconhece a malha fina (mais de 24 colunas) e usa `Weave.linen`; as túnicas de 20 colunas continuam em `Weave.wool`, com os números de `pano.py`.
`pano.py` não conhece o linho: os clipes assados não têm faixas da saia, quem a move é só o motor.
Para experimentar números sem tocar no jogo: `ClothFilm` (teste que só roda com `PANO=pasta`) lê `trama.json` e grava as matrizes de cada quadro.

## O manto e o cabelo

Sempre nesta ordem, a partir dos arquivos de antes da troca: `linho.py`, `manta.py`, `manga.py`, `cabelo.py` e, por último, `boca.py`, `barra.py` e `emenda.py`, os três com `ENTRADA.glb SAIDA.glb`. Os quatro primeiros, cada um com `ENTRADA.glb SAIDA.glb perto|medio|longe`.
Depois `node ios/tools/importar-corpo.mjs --registrar`, senão o aplicativo recusa a malha pela soma de conferência.

**Manto:** a faixa esculpida sai. Entra um pano só, que cobre as costas em poucas pregas fundas e desiguais (`RIDGES`), abre do ombro para baixo e cede em curva até o quadril direito.
O que encosta nas costelas e no ombro acompanha o corpo; o que pende tem malha de juntas própria, 9 por 7. A fila de cima é presa em parte pelo tronco e em parte pela bacia:
presa num lado só, ela se solta da cintura quando o quadril gira sob o peito. A ponta da frente usa, sob o cinto, os pesos da saia que está embaixo dela; rígida com a bacia, abria um buraco ali.
Ela tem uma face de dentro própria, porque o shader escurece o avesso de qualquer pano, e no motor não se afasta mais de 4,5 cm da saia (`cling`): solta, aparecia de costas ao lado da mão esquerda.
Sob o manto, a manga e a túnica ficam afundadas (`swings`, 4 cm na axila esquerda); mais rasas, saem pela beira quando o braço vai à frente.
**Cabelo:** o rosto, a barba e o cabelo da testa ficam os esculpidos. Atrás das orelhas entram uma touca escura e umas cem mechas, a maioria de três a cinco centímetros de largura, em quatro camadas, com fios soltos no contorno. Cada mecha é uma faixa arredondada com duas ou três ondas na própria forma, e o desenho dela tem luz na crista dessas mesmas ondas: forma e desenho contam a onda a partir da ponta (`WAVES`, `ends`). As pontas enrolam para dentro, para o pescoço (`rolled`): contra a túnica se vê a barriga da mecha, e não um pente de pontas. Nenhuma linha dá a volta na cabeça: cada mecha começa a ondular numa altura própria (`late`), parte das de cima acaba no caminho, fina e deitada sobre as de baixo (`brief`), e a luz passa do alto para os lados aos poucos (`outward`). Quatro coisas já deram errado e estão no diário: rolos inteiros parecem cordas; muitos fios de tons diferentes viram listras de veludo no alto da cabeça; uma touca mais comprida que as mechas aparece como franja preta na nuca; e ondas que começam todas na altura das orelhas viram uma fileira de pétalas.
São os últimos triângulos do corpo, de fora para dentro. `meshes[0].primitives[0].extras.hair` no GLB diz o primeiro índice deles, e `hairFragment` (Shaders.metal) só desenha dali em diante. Na faixa do cabelo nos mapas (`v` de 0,3672 a 0,5547, logo acima da faixa tecida) a aspereza é quanto o fio cobre e o relevo diz para onde ele corre. Quem mexer na faixa muda `hairStrip` no shader; `HeroDressTests` compara os dois.
**Para pôr este cabelo em outro corpo:** `cabelo.py CORPO.glb SAIDA.glb perto|medio|longe`. O corpo precisa ter a junta `Head`, um cabelo escuro de onde tirar a forma da cabeça, e a faixa tecida de `manga.py` no pé dos mapas. As juntas `hair_*` antigas saem, entram `hair_lock_CC_R` (5 × 2), presas à cabeça. Num corpo pronto, o cabelo que uma rodada anterior pôs, em cartelas ou em rolos, sai inteiro antes; melhor é partir do corpo de `manga.py`, que ainda tem o cabelo de onde vem a forma. Quem reescrever o arquivo depois precisa deixar o cabelo no fim e passar `hair=` a `figura.write`; sem isso ele é desenhado como pano, com cartelas inteiras à vista.
O contorno do alto, visto por trás, é um arco (`ARCH`): mais alto, a cabeça vira um chapéu de lado; mais baixo, a testa esculpida fica de fora como uma tiara. A impressão do jogo escurece muito os tons escuros, por isso o castanho é pintado bem mais claro do que se vê.

As duas beiras de uma costura precisam ser iguais até o último bit. Com um fio de cabelo de distância, a emenda vira uma linha pontilhada na imagem.

## As mangas

As mangas esculpidas eram justas e rasgavam na axila. `manga.py` tira as duas, com o ombro esquerdo e o flanco direito da túnica, e tece um tubo largo do ombro ao antebraço, com a bainha virada para dentro.
No ombro direito o tubo nasce por cima do pano velho e é costurado nele; no esquerdo nasce debaixo do manto e, ali, usa os pesos do manto (`under`): cada um com os seus, um furava o outro quando o braço subia.
O que sobra da túnica velha sob o manto faz o mesmo. As costelas e o flanco ganham uma camisa inteira, que acompanha o tronco e não o braço, no mesmo linho. O antebraço, que era oco, ganha pele até o cotovelo.
Nos tamanhos leves o pano fica mais fundo sob o manto (`coarse`): o meio de uma face comprida se afasta do pano que os cantos seguem.
No motor quem move é `Hero/SleeveCloth.swift`: cinco anéis de dez juntas por braço. O anel deita sobre o braço, e o que sobra pende para onde um peso num fio curto penderia, com atraso e com ar. A manga esquerda é escrita depois do manto e se recolhe para baixo dele; mudou a trama do manto, confira `valley` e a parte presa ao ombro (`veil`).
As pregas descem ao longo do braço (`FALLS`, `LONG`). Atravessadas, de costas pareciam um casaco acolchoado. A altura delas tem de ser a mesma em -pi e pi: enquanto não era, a manga ficava rasgada por baixo, até 15 mm (`HeroDressTests` confere a costura).
Braço baixo, manga redonda; braço na horizontal, uma prega funda embaixo; antebraço para cima, a bainha escorrega até o cotovelo. O braço esquerdo, sob o manto, é achatado contra ele.
`HeroShirtTests` olha a túnica de oito lados em nove movimentos, na corrida, no andar e em cinco gestos: nenhuma abertura com a largura de um dedo e nenhum pano da túnica na frente do manto.

## Juntas novas


`cloth_tunic_CC_R` (20 colunas a partir da frente, para a esquerda dele; filas 1 a 6 do cinto à barra; em Jesus 40 por 9), `cloth_mantle_back_CC_R` (5 × 6; em Jesus 9 × 7), `cloth_mantle_front_CC_R` (4 × 5),
`cloth_sleeve_L/R` (em Jesus `cloth_sleeve_L/R_CC_R`, 10 × 5), `hair_back/L/R` (em Jesus `hair_lock_CC_R`, 5 × 2), `face_jaw`, `face_lid_L/R`, `face_eye_L/R`, `face_brow_L/R`, `face_mouth_L/R`.
Movem-se em `Hero/ClothSheet.swift` (malha), `Hero/SleeveCloth.swift` (mangas largas), `Hero/ClothChains.swift` (mangas justas, cabelo e os modelos antigos de 8 correntes) e `Hero/Face.swift`.

O rosto em repouso não é o da pose do arquivo: `Face.Rest` baixa as pálpebras, solta as sobrancelhas e levanta os cantos da boca, um valor por pessoa
(`Face.Rest.calm` para Jesus, `Disciple.Name.rest` para os quatro). Corpo com olhos pintados na pele recebe só sobrancelhas e boca. A pele em volta dos
olhos vai em parte com o pescoço (0,15 a 0,24 do peso); os globos pendem só da cabeça, e `SkinnedModel.neckAtEyes` mede essa parte para que fiquem no rosto.
