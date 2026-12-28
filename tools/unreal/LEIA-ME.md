[← Planta para Unreal Engine](../../docs/unreal/README.md)

# Os dados do jogo em tabelas do Unreal

Estas ferramentas leem os dados do jogo em Swift e escrevem **23 tabelas** que o Unreal sabe importar (`DataTable`), uma por arquivo. Escrevem também `Tabelas.h`, o cabeçalho C++ com a estrutura de cada linha.

> **Situação em 28/12/2026.** O gerador roda, e a mesma entrada dá sempre a mesma saída. O importador **nunca rodou no editor do Unreal**, e o `Tabelas.h` nunca foi compilado.

## O que há aqui

| Arquivo | O que faz |
|---|---|
| [`tabelas.mjs`](tabelas.mjs) | lê os dados do jogo e escreve as tabelas em JSON e o `Tabelas.h` |
| [`Tabelas.h`](Tabelas.h) | as estruturas de linha em C++. É gerado: não edite à mão |
| [`importar-tabelas.py`](importar-tabelas.py) | leva as tabelas para dentro do projeto Unreal, em `/Game/GTA/Dados` |
| [`exemplos/`](exemplos) | as primeiras cinco linhas de cada uma das 23 tabelas, sem nenhuma mudança |
| [`pranchas/`](pranchas) | os programas que desenham os mapas e as pranchas da planta |

As tabelas inteiras não estão no repositório. Uma delas, a dos moradores, tem 157 MB.

## As 23 tabelas

| Grupo | Tabela | Linhas | Uma linha é |
|---|---|---|---|
| Missões | [Missoes](exemplos/DT_Missoes.json) | 16 | uma missão |
| | [Passos](exemplos/DT_Passos.json) | 148 | um passo de missão |
| | [Falas](exemplos/DT_Falas.json) | 276 | uma fala, com a etiqueta que a acompanha |
| | [Versiculos](exemplos/DT_Versiculos.json) | 154 | um versículo literal da Bíblia Livre |
| | [Elenco](exemplos/DT_Elenco.json) | 333 | alguém ou algo na cena de um passo |
| | [Lugares](exemplos/DT_Lugares.json) | 423 | um lugar com nome numa missão |
| | [Opcoes](exemplos/DT_Opcoes.json) | 8 | uma escolha do jogador |
| | [Alvos](exemplos/DT_Alvos.json) | 19 | uma das pessoas ou coisas a alcançar num passo |
| | [Permanece](exemplos/DT_Permanece.json) | 50 | alguém ou algo que fica no mundo depois da missão |
| | [Abertura](exemplos/DT_Abertura.json) | 9 | um texto do filme de abertura |
| Mundo | [Vilas](exemplos/DT_Vilas.json) | 6 | uma vila além do relevo medido |
| | [Marcos](exemplos/DT_Marcos.json) | 10 | um marco da região |
| | [Trilhas](exemplos/DT_Trilhas.json) | 30 | uma estrada da terra em volta, ponto a ponto. As 33 da região do lago vêm de outro arquivo |
| | [Pessoas](exemplos/DT_Pessoas.json) | 8 | um corpo de morador: altura e ossos |
| Jogo rodando | [Obstaculos](exemplos/DT_Obstaculos.json) | 92.633 | uma caixa que segura os pés, o corpo ou a câmera |
| | [Copas](exemplos/DT_Copas.json) | 1.377 | a copa de uma árvore |
| | [Portas](exemplos/DT_Portas.json) | 2.599 | a folha de uma porta, aberta e fechada |
| | [Objetos](exemplos/DT_Objetos.json) | 6.584 | uma coisa solta, com o seu atrito e a sua densidade |
| | [PecasSoltas](exemplos/DT_PecasSoltas.json) | 8.012 | o desenho de uma coisa solta |
| | [Toldos](exemplos/DT_Toldos.json) | 1.486 | um pano de feira que o vento move |
| | [Bancas](exemplos/DT_Bancas.json) | 1.460 | uma banca, um poço ou um banco |
| | [Moradores](exemplos/DT_Moradores.json) | 17.261 | uma pessoa da rua: ofício, rota e horário |
| | [Gestos](exemplos/DT_Gestos.json) | 6 | os tempos de um gesto livre |

A primeira jornada e o Templo não estão nas tabelas. A [parte 04](../../docs/unreal/planta/04-missoes.md) descreve os dois.

## Gerar as tabelas

Precisa de Node 24. Os dados do jogo não ficam na `main`: ficam na pasta `ios/` do ramo `claude/ios-nativo-swift-250a68`. Na raiz deste repositório:

```bash
git fetch origin claude/ios-nativo-swift-250a68
git worktree add ../jogo origin/claude/ios-nativo-swift-250a68

# as 14 tabelas das missões e do mundo
node tools/unreal/tabelas.mjs --ios ../jogo/ios --saida ../tabelas

# só as cinco primeiras linhas de cada uma
node tools/unreal/tabelas.mjs --ios ../jogo/ios --saida ../amostra --linhas 5

# o cabeçalho C++
node tools/unreal/tabelas.mjs --ios ../jogo/ios --cabecalho tools/unreal/Tabelas.h
```

O gerador para com erro se encontra um campo que não conhece, um nome repetido ou um trecho bíblico que não seja literal. Ele não descarta nada em silêncio.

### As nove tabelas do jogo rodando

As tabelas do último grupo vêm de dois gravadores, que rodam o próprio jogo. Eles ficam nos testes em Swift daquele ramo e só escrevem quando recebem uma pasta:

```bash
cd ../jogo
npm ci
node ios/tools/assar-cenario.mjs
node ios/tools/assar-galileia.mjs
MUNDO="$PWD/../mundo" swift test --package-path ios/GTACore --filter WorldForUnrealTests
GESTOS="$PWD/../mundo" swift test --package-path ios/GTACore --filter GesturesForUnrealTests

cd -
node tools/unreal/tabelas.mjs --ios ../jogo/ios --jogo ../mundo --saida ../tabelas
```

- O gravador dos gestos lê o modelo do herói, que é privado e não está no repositório. Sem ele falta o `gestos.json`, e `--jogo` para com erro. Para estudar o formato, use os [exemplos](exemplos).
- Esses passos rodaram no computador do projeto. Ninguém os repetiu do zero em outra máquina. Se você tentar, conte numa [issue](https://github.com/alexpiraginet-bot/-grand-testament-adventure/issues) o que aconteceu.

## Importar no Unreal (nunca rodado)

1. Ponha `Tabelas.h` num módulo C++ chamado `GrandTestament` e compile.
2. Defina `GTA_TABELAS` com a pasta onde as tabelas foram escritas.
3. Rode `importar-tabelas.py` no editor, com o Python do editor ligado.

O programa cria uma `DataTable` para cada arquivo e confere a quantidade de linhas. Ele procura as estruturas em `/Script/GrandTestament`.

## Como ler os números

- **Lugares** já estão em centímetros, nos eixos do Unreal: X é leste, Y é sul, Z é altura.
- **Z igual a 0** em rotas, trilhas e lugares sem altura quer dizer: pergunte ao terreno.
- **`Rumo`** conta em graus a partir do norte, no sentido do relógio.
- **`Raio`** e **`Passo`** ficam em metros e em metros por segundo.
- **`bBiblia`** diz se a fala é citação da Bíblia. A etiqueta de `Rotulo` aparece junto da fala.

## Desenhar as pranchas de novo

```bash
python tools/unreal/pranchas/mapas.py
python tools/unreal/pranchas/tecnicas.py --jogo ../jogo
```

`mapas.py` usa só o que está neste repositório. `tecnicas.py` lê os números direto do código do jogo e para se uma regra mudou. Os diagramas pedem também `--mermaid` e `--navegador`. O começo de cada arquivo diz o que instalar.

## Licenças

O código é MIT ([`LICENSE`](../../LICENSE)). Os exemplos são dados e seguem o [`LICENSE-DATA.md`](../../LICENSE-DATA.md). Os versículos são da Bíblia Livre (CC BY 4.0 Brasil) e ficam como estão.
