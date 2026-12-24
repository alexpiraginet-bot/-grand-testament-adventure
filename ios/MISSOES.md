# Como se escreve uma missão

Uma missão é **um arquivo de dados** com o nome dela. O jogo a encontra pelo nome do arquivo: não há lista central para
editar. Código próprio só existe quando os dados não bastam. O modelo completo é
[`Dados/missoes/mc-sogra.json`](Dados/missoes/mc-sogra.json) (Marcos 1:29-34), com
[`HouseOfSimon.swift`](GTACore/Sources/GTACore/Episodes/HouseOfSimon.swift) e
[`HouseOfSimonTests.swift`](GTACore/Tests/GTACoreTests/HouseOfSimonTests.swift).

## 1. Quem edita o quê

Várias mãos escrevem ao mesmo tempo. Cada uma só mexe nos seus arquivos:

| Grupo | Missões | Arquivos só dele |
| --- | --- | --- |
| A | `mc-sinagoga`, `mc-deserto`, `mc-leproso`, `mc-telhado`, `mc-monte` | `Episodes/GrupoA.swift`, os JSON, as cenas e os testes das missões A, `PlayerText.swift` |
| B | `mc-levi`, `mc-mao`, `mc-semeador`, `mc-tempestade`, `mc-sepulcros` | `Episodes/GrupoB.swift`, os JSON, as cenas e os testes das missões B |
| C | `mc-manto`, `mc-paes`, `mc-sobre-o-mar`, `mc-decapolis`, `mc-betsaida` | `Episodes/GrupoC.swift`, os JSON, as cenas e os testes das missões C |
| Ruas | curas no caminho | `Episodes/Ruas.swift`, as cenas e os testes das ruas |

Uma cena por arquivo, em `Episodes/`, com o nome do que mostra. Um teste por missão, em `Tests/GTACoreTests/`.
O motor (`Episodes/Episode*.swift`, `Episodes/Stage/`, `Hero/CarePose.swift`) é de todos. Se faltar algo nele, a mudança
é pequena, só acrescenta, vai num commit separado e não muda o que as outras missões já usam.

## 2. Os arquivos de uma missão

```
ios/Dados/missoes/<id>.json          o roteiro: lugares, passos, gente, falas do jogo
ios/Dados/missoes/textos/<id>.json   os versículos, copiados pelo script; nunca à mão
ios/GTACore/Sources/GTACore/Episodes/<Cena>.swift    só se os dados não bastarem
ios/GTACore/Tests/GTACoreTests/<Cena>Tests.swift     a missão jogada do começo ao fim
```

As quinze passagens já estão geradas. `python ios/tools/gerar-missoes.py --conferir` compara letra por letra com a
Bíblia Livre. Uma passagem nova entra na lista do próprio script.

**Regras do texto**, conferidas ao abrir o arquivo:

- Versículo aparece como "Bíblia Livre · Marcos 1:31"; o que o jogo escreveu, como "Narrativa do jogo".
- `{"versiculo": "Mark.1.31"}` mostra o versículo inteiro. `"trecho"` mostra um pedaço, que tem de estar igual na fonte
  e não pode mudar o sentido. Um pedaço que termina antes do fim da frase precisa continuar verdadeiro sozinho.
- `"voz"` diz quem fala uma narrativa. Jesus nunca tem voz inventada: o que ele diz é versículo. Deus não é personagem.
- Só adultos. Uma passagem que cita crianças é contada pelo versículo, sem figura.
- Quem está doente é gente, não susto. Quem é libertado treme e se encolhe; nada de sangue, monstro ou efeito mágico.
- Frases curtas, em português simples. No máximo 260 letras por fala.

## 3. O roteiro

```json
{
  "id": "mc-sogra", "titulo": "A cidade à porta", "ref": "Marcos 1:29-34", "lugar": "Cafarnaum",
  "resumo": "Duas linhas para a lista de missões.",
  "ordem": 2,
  "inicio": { "x": -9, "z": 184.5, "rumo": 170 },
  "hora": "morning", "tempo": "fair",
  "lugares": { "porta": [-11.6, 242.57], "esteira": [-16.05, 246.15, 1.835] },
  "abertura": [ { "versiculo": "Mark.1.29" } ],
  "passos": [ … ],
  "fim": { "texto": "…", "versiculo": "Mark.1.34", "trecho": "…" },
  "permanece": [ … ]
}
```

- **Medidas** em metros: x para leste, z para sul. `rumo` em graus: 0 norte, 90 leste. O terceiro número de um lugar é a
  altura, para cama, terraço ou barco; sem ele vale o chão.
- **`ordem`** segue o Evangelho e não se repete. Os números reservados: sinagoga 1, sogra 2, deserto 3, leproso 4,
  telhado 5, levi 6, mao 7, monte 7.5, semeador 8, tempestade 9, sepulcros 10, manto 11, paes 12, sobre-o-mar 13, decapolis 14,
  betsaida 15.
- **`hora`**: `morning`, `sunset`, `night`. **`tempo`**: `fair`, `windy`, `rain`, `squall`. Um passo também pode mudá-los.
  Aberta pela lista, a missão já começa na sua hora, com a rua e o dia novos. Perto do objetivo o relógio espera; longe dele, o dia anda.
  Quem dorme ou descansa no meio não perde nada: o passo e quem já foi cuidado ficam guardados, e a hora da cena volta quando ele chega perto.
- **`permanece`** é a mudança que fica no mundo. Quem está ali continua no lugar depois da missão, em todas as visitas, e
  com `fala` e `rotulo` responde a quem conversa. À noite vai para casa andando, como os moradores e os curados das ruas, e de manhã está de volta.
  `"noite": true` deixa ali quem vigia ou se senta à fogueira.
- **`"cura": true`** diz que a passagem tem uma cura ou uma libertação. Ela conta, junto com as das ruas, para a tarde em que a cidade vem à porta de Simão.
- **A missão seguinte** não se escreve: a página do fim oferece a próxima da lista que ainda não foi vivida.

Toda missão tem um começo, um meio com jogo de verdade, uma virada e algo que fica. O teste `MissionBookTests` confere os
arquivos: chaves desconhecidas, lugares onde não se pode pisar, gente sem nome, falta do versículo.

### Passos

Todo passo tem `id`, `tipo`, `objetivo` (o que fazer) e pode ter `detalhe`, `falas` (ao abrir), `depois` (ao terminar),
`quadro` (gente que entra ou muda), `hora`, `tempo`, `raio` (metros), `discipulos` (quais dos quatro vão com ele).

| `tipo` | O que o jogador faz | Precisa |
| --- | --- | --- |
| `ir` | chega a um lugar, ou perto de `quem`; `limite` dá um prazo em segundos, com `falhou` | `ate` ou `quem` |
| `acompanhar` | anda com alguém no passo dele; se ficar para trás, o outro espera | `quem`, `ate`, `passo` |
| `conduzir` | vai na frente e um grupo, uma pessoa ou uma maca o segue | `quem`, `ate` |
| `procurar` | acha alguém; o mapa mostra só a área. `alvos` são os outros, cada um com a sua resposta | `quem`, `ate`, `raio` |
| `abrir` | atravessa a multidão pedindo passagem | `quem` (grupo), `ate` |
| `cuidar` | toca ou ordena, com `gesto` e `parte` | `quem` |
| `levantar` | toma pela mão e levanta quem está no chão | `quem` |
| `cada` | cuida de várias pessoas, em qualquer ordem | `alvos` |
| `gesto` | um gesto sem outra pessoa: `orar`, `partir`, `bencao`, `ordem`, `ensinar` | `gesto` |
| `levar` | pega `coisa` em `de` e pousa em `ate`, ou entrega a `quem` | `coisa`, `de`, `ate` ou `quem` |
| `escutar` | fica perto até ouvir tudo; se sair, a fala espera | `ate` |
| `escolher` | escolhe entre ações; com `"segue": false` a opção responde e o passo continua | `opcoes` |
| `esperar` | deixa o tempo passar; com `botao` ele decide quando começa | `segundos` |
| `navegar` | leva um barco até um lugar do lago | `ate`, `raio` |
| `subir` | chega a um terraço | `ate` |
| `cena` | o código da cena decide quando acabou | uma classe |

`coisa`: `cesto`, `jarro`, `pao`, `peixe`, `frutas`, `graos`, `corda`, `saco`.
`gesto`: `mao`, `maos`, `erguer`, `ordem`, `convite` (chama com a mão aberta, de até 3 m), `bencao`, `partir`, `orar`, `ensinar` (a mão aberta acompanha
a palavra, sem luz). `parte`: `cabeca`, `testa`, `ombro`, `olhos`, `ouvido`, `boca`, `mao-esquerda`, `mao-direita`, `peito`.
`fica` diz como a pessoa fica depois do toque.

Nenhum passo prende o jogador. Ele pode sair andando, abrir a Bíblia, voltar depois ou deixar a missão pelo menu.

### Gente: o `quadro`

Cada item muda só o que diz; o resto fica como estava.

```json
{ "nome": "idosa", "rotulo": "Idosa", "figura": ["matriarca", "feirante"], "cor": 6, "altura": 1.52,
  "de": "rua-sul", "em": "parede-1", "postura": "curvado", "cajado": true, "olha": "ele", "passo": 1.3 }
{ "grupo": "cidade", "rotulo": "Vizinho", "quantos": 16, "elenco": 3, "de": "rua-norte", "em": "praca",
  "raio": 3.0, "aberto": 259.7, "olha": "ele" }
{ "maca": "padiola", "rotulo": "Vizinho que carrega a maca", "doente": "enfermo", "em": "fundo", "rumo": 170, "elenco": 11 }
```

- **`figura`** é uma lista, a melhor primeiro. Hoje existem `pescador`, `oleiro`, `cordoeiro`, `escriba`, `viajante`,
  `anciao` (homens) e `padeira`, `feirante`, `tecela`, `hortela` (mulheres). Outras estão a caminho: `estivador`,
  `mestre`, `pastor`, `mercador`, `moca`, `forneira`, `matriarca`, `tintureira`. Escreva sempre uma que já existe no fim
  da lista: quem não tem corpo revisado não aparece. `cor` vai de 0 a 7.
- **`simao`, `andre`, `tiago`, `joao`** são os quatro, com o corpo deles: basta `em`, `rumo` e `passo`; `"ordem": "segue"`
  os devolve ao caminho dele e `"sai": true` os tira da cena. Uma missão também tem de funcionar sem eles, porque os
  corpos são privados.
- **`postura`**: `de-pe`, `curvado`, `agachado`, `um-joelho`, `de-joelhos`, `sobre-calcanhares`, `prostrado`, `sentado`,
  `deitado`, `recostado`, `banco` (ou `banco:0.5`, a altura do assento).
- **`bracos`**: `soltos`, `braco-doente`, `cobre-rosto`, `cobre-ouvido`, `dor`, `suplica`, `gratidao`, `louvor`,
  `encolhido`, `cajado`, `aponta`, `oferece`, `cruzados`, `esconde-mao`, `estende-mao`, `mostra-maos`, `assenta` (põe pedra), `baixa-olhos`.
- **`tremor`** 0 a 1 e **`cajado`** para apoiar-se.
- **`olha`**: `ele`, o nome de alguém ou de um lugar.
- **Grupo**: `ordem` é `roda` (em volta de `em`, com a abertura no rumo `aberto`), `segue`, `fila` ou `livre`. Uma pessoa
  do grupo é `cidade#3`, também em `voz`; um grupo em que alguém fala precisa de `rotulo`.
- **Maca**: os quatro que a levam vêm com ela. `"ordem": "livre"` a põe no chão; com `em`, eles a levam até lá antes.
  Quem deita nela tem a sua marca antes da marca da maca.
- **Quem deita numa esteira da casa** deita com os pés no rumo `rumo`. Ponha o meio do corpo uns 40 cm para os pés, para a
  cabeça não cair atrás do travesseiro.
- **Lâmpada**: `{ "lampada": "cama", "em": "luz-da-cama" }` põe um pedestal com a chama acesa. Ilumina quem está perto,
  dentro da casa ou na rua. O quarto de um doente, uma mesa à noite e uma vigília precisam dela: sem luz ninguém vê o rosto.
  `"sai": true` a tira. Dentro de casa, conte com ela até de dia.
  Encoste-a numa parede e deixe livre o caminho até a porta: ele não atravessa o pedestal. `MissionBookTests` recusa lâmpada
  dentro de parede. Ninguém fica a menos de um metro da chama, ou a roupa aparece queimada de branco.
- **Fogueira**: uma lâmpada cujo nome começa por `fogo` (`{ "lampada": "fogo", "em": "fogueira" }`) é lenha acesa no chão, com
  pedras em volta, e ilumina até uns 16 m. O lugar de quem se senta em roda fica a mais de 1,6 m dela.
- **Porta aberta**: a folha abre para dentro do pátio, esconde quem está atrás e encosta na câmera. Ponha quem recebe Jesus à
  vista de quem entra.
- **`"sai": true`** com `em` manda a pessoa embora andando. Ninguém some na frente do jogador.
- Quem já está na cena e recebe um `em` novo vai andando de onde está. Quem é novo vem de `de`.

### Salvar no meio

O jogo guarda o passo, quem já foi curado, as escolhas e os fatos da cena. Ao continuar, ele refaz os `quadro` dos passos
anteriores de uma vez e abre o passo atual. Por isso, tudo o que um passo mostra no começo tem de sair dos dados ou de
`play.state`, nunca de uma variável da cena.

## 4. Código da cena

Só para o que os dados não dizem. A classe entra na lista do seu grupo:

```swift
enum GrupoA { static let scenes: [String: EpisodeScene.Type] = ["mc-sogra": HouseOfSimon.self] }

final class HouseOfSimon: EpisodeScene {
    override func began(_ step: EpisodeStep, isSudden: Bool) { if step.id != "caminho" { door("esteira", open: true, isSudden: isSudden) } }
    override func touched(_ name: String, _ step: EpisodeStep) { … }
}
```

| Método | Quando |
| --- | --- |
| `began(step, isSudden:)` | o passo abriu e as marcas já estão postas; `isSudden` = começo ou volta, tudo já no lugar |
| `update(dt, step)` | a cada quadro |
| `isDone(step)` | decide o fim do passo; `nil` deixa a regra do tipo; obrigatório em `cena` |
| `offers(step)` / `took(id, step)` | botões próprios, com `SceneOffer` |
| `touched(nome, step)` | o instante do toque, do encontro ou da entrega |
| `grip` | o texto do botão enquanto as mãos dele trabalham; com o dedo no botão, `game.isHolding` |
| `hearsay(morador)` | o que um vizinho da rua responde a uma saudação durante a missão |
| `chose`, `failed`, `ended`, `goal`, `hint`, `closed` | escolha, prazo vencido, fim do passo, alvo, texto de ajuda, fim da missão |
| `class remains(game)` | o mundo depois da missão, a cada visita: porta aberta, lâmpada acesa |

Ao alcance da cena: `play["nome"]` (uma pessoa), `play.group("cidade")`, `play.litter("padiola")`, `play.performer("simao")`,
`play.place("porta")`, `play.say([...])`, `play.set("fato", "valor")` e `play.fact("fato")` (vão para o save),
`play.finishStep()`, `door(...)`, `lamp(...)`, `stage`, `game`.

Uma pessoa (`StagedPerson`) entende `go(to:pace:facing:)`, `take(postura, bracos)`, `hold(bracos)`, `turn(to:)`, `watches`,
`faces`, `tremble`, `calm()`, `speak(segundos)`, `after(segundos) { }`, `reach(...)`/`letGo()`. O palco (`Stage`) faz
`embrace(a, b)`, `gather([...])`, `lay(Mat(...))`, `litter(...)`; a maca pode ser descida por cordas com
`hang(at:y:heading:)`, para o telhado de Marcos 2.

**Mostrar outra coisa** por alguns segundos, como quem vira o rosto: `play.show(from: olho, to: alvo, fov: 50, seconds: 4)`. Quem
mexe na câmera a tem de volta na hora. Vale um plano por passo, e só quando o jogador perderia o que importa.

**A luz do dia** muda devagar com `hora` (uns dois segundos). `game.dayPace = 0.045` a estica para meio minuto, como em
[`TheTwelve.swift`](GTACore/Sources/GTACore/Episodes/TheTwelve.swift); `closed()` devolve `1`.

**A rua que dorme:** `game.people?.crowd.isAsleep = true` tira da rua o povo do dia e fecha as bancas, para uma cena de madrugada como a de
"Ainda escuro". Devolva `false` em `closed()` e quando ele já estiver longe da vila, para ninguém surgir à vista.

**Bichos de quem está ali**: `animals(.chicken, "fogo", radius: 3)` e `animals(.donkey, "arvore", facing: 1.2)` trazem galinhas ou um
burro para longe das casas. Ficam depois da missão, como todo animal.

**O que o sofrimento deixa no corpo** é pintado, nunca encenado: `pessoa.marks = BodyMarks(gloom:, dirt:, sores:, torn:)`, de 0 a 1.
`dirt` é poeira no pano, `torn` a barra rasgada, `sores` manchas pálidas na pele. `gloom` é a sombra fria no chão, e só vale para
quem o texto diz atormentado; os animais se afastam dela. Na cura, misture até `.none` devagar.

**O telhado** (`stage.hatch = RoofHatch(...)`) abre um vão entre as vigas de uma casa. A maca desce com `hang(at:y:heading:)`,
`tilt` a inclina e `knot(0...3)` diz onde a corda está presa. Os pés e a chuva não conhecem o vão: não ponha ninguém para andar
em cima dele.

As mãos de Jesus fora dos passos prontos:

```swift
var plan = Care.Plan(.lay(.eyes), for: who, hold: 2.4)     // .raise, .command, .bless, .breakBread, .pray, .teach
plan.becomes = (.standing, .thanks)
plan.onTouch = { … }
game.care(plan)
```

Enquanto as mãos dele ajudam alguém, a câmera mostra os dois de lado, na rua ou num quarto pequeno, e volta sozinha. Se o
jogador girar a vista, ela é dele. Nada disso precisa de código na missão (`CareCamera.swift`).

Ele anda até o lado da pessoa, contorna quem estiver no caminho, vira-se, dobra um joelho só se ela estiver no chão, e o tronco
continua ereto. Para ordenar, chega a um metro e meio, frente a frente. Se ninguém deixar espaço, o jogo diz “Chegue um pouco
mais perto.”: deixe um lado livre junto de cada pessoa a curar. Gente da cena dá passagem; quem está sentado, deitado ou no
posto da rua (um vendedor, um vizinho à porta) não. A luz do momento é fraca e quente, vem de cima dos dois, e some a menos de
um metro de uma lâmpada acesa. Não acrescente brilho, faísca ou raio.

### Mais do que as mãos

- **Ver e ouvir por outra pessoa**: a cena devolve `senses` (`eye`, a câmera dela; `haze`, de 0 a 1, a névoa em que tudo é vulto alto;
  `hush`, de 0 a 1, o mundo ao longe). Vale enquanto a cena devolver. Exemplos: `ManOfBethsaida.swift`, `DeafManOfDecapolis.swift`.
- **Levar pela mão**: `game.care.led = pessoa`, e nil para soltar. O braço dele fica baixo ao lado do corpo; a pessoa alcança `Care.hands(of:y:)`.
- **Sinal a alguns passos**: `plan.isFromAfar = true`. **As duas mãos na cabeça**: `isBoth` com `.lay(.ear)`; a pessoa deixa que ele chegue perto, e ele fica ereto.
- **Passo mais lento**: quem leva alguém pela mão anda devagar; se correr, solta.
- **Água que sustenta**: `game.lakeHold = .yes` só enquanto o texto pede, e `.untilLand` no fim. **Barco da cena**: `game.ride?.others.put(id, at:heading:)`
  e a tripulação como `Errand` com `isAboard`. Exemplo: `WalkingOnTheLake.swift`. Os remos passam pela palma (`body.points.oars`), não pelo pulso.
- **Pão nas mãos dele**: o gesto `partir` já traz o pão, inteiro e depois em duas metades. Numa oração, a cena põe `game.care.hasBread = true`
  enquanto `care.isActive`, e há um pão em cada palma. Exemplo: `LoavesOnTheGrass.swift`; o desenho é de `Stage/BreadInHands.swift`.
- **Animais de quem acampa**: `animals(.donkey, "lugar")`, longe das casas.
- **Uma lâmpada de cena** aparece de longe à noite, ao ar livre.

### Banco, barco, coisas e tempo

- **Sentar num banco de verdade:** `Seating(stage)` leva alguém até um `SeatPlace(ponto, graus, height:, reach:)`, vira-o e o senta; `rise`
  o levanta. Chame `seating.update(dt)` a cada quadro. `game.sit(SeatPlace)` senta Jesus. Exemplo: `WitheredHand.swift`.
- **Coisas da cena:** `stage.place("mc-x/coisa") { [StageGood("Feira / saco", at: …, scale: …)] }` desenha uma forma do cenário onde a cena quiser;
  `stage.put` faz o mesmo com fios finos (`CordSegment`, até 1 cm de raio: mais grosso parece fita). `nil` tira. `stage.drift` põe sombra e
  poeira no chão sem ninguém nela.
- **Marcas do sofrimento:** `who.marks = BodyMarks(gloom:dirt:sores:torn:)`. A sombra e o pó são tudo o que se vê de um espírito imundo.
- **Correr:** acima de 1,75 m/s o passo de uma pessoa da cena vira corrida; `pace: 2.6` é gente fugindo.
- **Jesus no barco:** `ride.berth = Berth(ahead:up:aside:)` com `sit`, `lie`, `sleeps` e `pace` o põe em qualquer ponto do casco; ele anda por
  dentro do barco até lá. Outro rema enquanto `isRowedForHim`. `BoatCrew` cuida de quem está a bordo, com ou sem os quatro. `Care` também funciona a
  bordo. `pilot.mooring` prende o barco num ponto do lago, e `pilot.waits` segura a partida até todos subirem.
- **Mar alto:** `game.climate.swell` levanta as ondas para uma cena (`high` de `CrossingAtEvening.swift`). Acima do que o vento sozinho faz aparecem
  ondas curtas, espuma arrastada e cristas quebradas, iguais no núcleo e no desenho. Volte a 1 em `closed()`.
- **Cenário próprio:** móveis e construções da missão entram por `placesOfGroupB` (`GrupoB.swift`), chamado por último, para não mexer no resto
  da vila. Use uma semente sua (`SeededRandom`), nunca a do `Furnisher`.
- **Uma cena que vive entre missões** também pode ficar em `GrupoB.streets`; outra cena a acha com `game.episodes?.street(BoatCrew.self)`.

### Gente das ruas

Para quem cura no caminho, fora das missões: uma subclasse de `StreetScene` na lista `Ruas.scenes`. Vive o tempo todo.
`update(dt, isFree:)` diz se pode chamar gente agora (nenhuma missão aberta). `offers`, `took`, `pins` (mapa e radar),
`line` (versículo ou narrativa do momento), `beheld` (quem a câmera mostra de lado com Jesus, de corpo inteiro, depois que a mão
já voltou: a cura só acaba quando todos viram a mudança; se o jogador andar ou girar a vista, ela volta a ser dele), `recall`/`remember` (memória no save, com o nome da classe no começo da chave).
As pessoas são as mesmas do palco: `stage?.enter("ruas/cego", StageLook("viajante"), at: p, .sitting, .plead, isSudden: false)`.
Use nomes que comecem por `ruas/`. Traga-as longe dos olhos dele, a mais de 40 m, e tire-as com `stage.leave`.

A primeira dessas cenas existe: os doentes e os atormentados do caminho, em `GTACore/Healing/`.

| Arquivo | O que tem |
| --- | --- |
| `Ailment.swift` | os oito males: gesto, tempo da mão, sinais no corpo, versículo e o que o jogo conta |
| `LifeStory.swift` | as 34 vidas: nome, falas, parente. Aqui se escreve gente nova |
| `Encounter.swift` | um encontro: ele nota, ouve, segura o botão, a sombra resiste, a pessoa muda |
| `MercyPlaces.swift` | onde alguém pode esperar: beira de rua, de estrada, pátio; longe de portas, bancas e missões |
| `RoadOfMercy.swift` | o ritmo: até dois por perto numa cidade e um numa estrada, a 55 m um do outro, nunca o mesmo mal |
| `HealedLife.swift` | quem foi curado mora ali, cumprimenta, traz pão, conta de outros e às vezes o acompanha |
| `SunsetCrowd.swift` | depois de cinco curas, a cidade vem à porta ao pôr do sol (Marcos 1:32-34) |
| `MercyMemory.swift` | o que fica no save |

Os sinais do corpo (`who.marks`: sombra, pó, manchas na pele, pano rasgado) valem para qualquer cena. Quem os desenha é
`personFragment`; a sombra no chão e o pó que gira são de `App/GloomView.swift`. Quem sofre nunca vira monstro: não acrescente
criatura, voz ou olhos que brilham. `berth` faz os outros passarem longe, e `stage.disturb` agita a chama de uma lâmpada.

Para ver uma cura na prévia: `-diagnostico-cura blind,2.2` põe Jesus a essa distância de alguém com esse mal, frente a frente, e
`-diagnostico-usar "Tocar os olhos+8"` segura o botão por oito segundos. `-diagnostico-cura porta` com `-diagnostico-hora sunset`
mostra a cidade à porta. Em `foto.sh`, a chave é `cura`.

## 5. Ver e testar

Os atalhos ficam em `$K` = `D:/BentoLabs/90-Trabalho-temporario/gta-ramos/<sua cópia>`, fora do repositório.

**Escolher os lugares.** A planta em letras mostra paredes, portas, esteiras, lâmpadas e fornos com as coordenadas:

```
bash $K/lugar.sh lista                          cidades e portos
bash $K/lugar.sh -15,243,14                     planta de 28 m em volta de um ponto
bash $K/lugar.sh -8,215,40,1 -9,189,-10,241     e o caminho entre dois pontos
```

Sem o atalho, é o teste `PlaceSheet` com `LUGAR` e `CAMINHO` no ambiente.

**Ver uma pose** em segundos: `bash $K/poses.sh saida.png corpo pescador,padeira 35,90` (teste `PoseSheet`).

**Jogar no teste.** `MissionPlayer` usa só o direcional e o botão, como quem está com o celular na mão:

```swift
let p = try MissionPlayer("mc-sogra")              // step: 4 abre no quarto passo; resumes: true continua
XCTAssertTrue(p.go(to: p.place("porta")), p.where)  // anda pelo caminho, contorna gente
p.press("Tomar pela mão")                           // gira a escolha até achar o botão e aperta
XCTAssertTrue(p.reach("mesa"), p.where)             // espera o passo abrir
XCTAssertTrue(p.finish(), p.where)
p.check()                                           // versículos literais, ninguém fora do mundo
```

O teste de cada missão vai do começo ao fim, e confere o que ficou depois. Faça mais dois: um que sai no meio e volta com a
mesma `PhoneMemory` e `resumes: true`, e um com `isAlone: true`, sem os quatro. `bash $K/monta.sh HouseOfSimonTests` acerta o
relógio, compila e roda.

**Fotografar.** Depois de `bash $K/tudo.sh`:

```
bash $K/foto.sh '{"nome":"a","episodio":"mc-sogra:4","segundos":4}'
bash $K/foto.sh '{"nome":"b","episodio":"mc-sogra:4","segundos":3,"usar":["Tomar pela mão"],"quadros":5,"intervalo":0.8,
                  "camera":[[0,-14.2,1.6,244.2,-16,0.6,246,40]]}'
```

`episodio` abre a missão num passo, com tudo o que veio antes já feito, e põe Jesus ao lado de quem importa. `em` escolhe
outro lugar. `usar` aperta os botões na ordem. `camera` filma de fora. Olhe cada foto; confira Jesus **de lado**, ereto e
sereno, e os pés de todos no chão. Guarde o par antes e depois.

A prévia desenha o mundo, não os painéis. A foto é deste PC, não de um iPhone.

Um arquivo Swift novo no app ou um recurso novo pede `node ios/tools/gerar-projeto.mjs`. Missões não pedem: a pasta
`Dados/missoes` inteira já vai no pacote, e o Xcode acha sozinho os arquivos do núcleo.

## 6. No jogo

A página **Missões** do menu mostra a primeira passagem (Marcos 1:16-20), todas as missões e o Templo, na ordem do
Evangelho, com lugar, resumo e o que já foi vivido. Todas estão abertas. No mapa, um losango marca onde cada uma começa;
chegando lá, o botão oferece "Começar". O painel do alto mostra o passo e "2 de 10". No fim, uma página traz o versículo,
o que mudou e a passagem seguinte.
