# Peças moles com esqueleto

Rede, toldo, saco e corda que se deformam no jogo. O Blender 5.2 simula o tecido no processador; depois um esqueleto é ajustado à simulação. É obra própria do projeto (MIT): nada foi baixado.

O app não precisa do Blender. O resultado fica em `ios/Dados/oficina/moveis.bin` e `moveis.json` (com o SHA-256). Quem lê e anima é `ios/GTACore/Sources/GTACore/Soft/`.

## Refazer

```bash
bash ios/tools/oficina/moveis/moveis.sh PASTA            # tudo
bash ios/tools/oficina/moveis/moveis.sh PASTA saco       # só uma peça; as outras precisam já estar em PASTA
```

`pecas.bin` precisa existir: o toldo e o saco partem das peças paradas da oficina. Depois de `rede`, `toldo` ou `saco`, a opção `--fit` refaz só o ajuste, sem simular.

## Arquivos

| Arquivo | O que faz |
|---|---|
| `tecido.py` | simulação de tecido a 60 quadros por segundo, com guia, vento e presilhas |
| `esqueleto.py` | juntas, até 4 pesos por vértice e movimento de cada junta, por mínimos quadrados alternados |
| `peca.py` | a peça pronta: malha, pesos em bytes e clipes |
| `acervo.py` | lê de volta as peças paradas |
| `rede.py`, `toldo.py`, `saco.py`, `corda.py` | uma peça cada |
| `exportar_moveis.py` | grava o arquivo compacto e recusa mais de 2,5 MB |
| `ver.py`, `fotos.py` | imagens e filme em Cycles |

## Peças

| Peça | Juntas | Clipes | Erro médio do ajuste |
|---|---|---|---|
| `rede` | 48 | `reunida`, `lançar`, `cair`, `puxar`, `arrastar`, `monte` | 20 mm (a meta era 15) |
| `toldo` | 24 | `brisa`, `vento`, `rajada` | 4,5 mm |
| `saco` | 12 | `parado`, `erguer`, `carregar`, `cair` | 5,0 mm |
| `corda` | 16 | nenhum: `RopeChain` a move durante o jogo | — |

## Medidas

Metros, x para a direita, y para cima, frente em +z. Clipes a 30 quadros por segundo.

- **Rede:** raio 2,15 m. O caminho dela não está nos clipes; o jogo põe a peça no centro da rede.
- **Toldo:** mesmos cantos de `Feira / toldo`. Eles não se movem.
- **Saco:** mesma pose de `Feira / saco`. Em `erguer` e `carregar`, a origem acompanha os braços; em `cair`, `height` diz quantos metros a origem está acima do chão. Os braços entram em x −0,09 e +0,10.
- **Corda:** deitada em +x, de 0 a 3 m, uma junta a cada 20 cm.

## Imagens

`fotos.py` desenha as matrizes calculadas pelo próprio motor em Swift. Primeiro rode `SoftBodyTests` com `MOVEIS_OUT=PASTA`; depois, com as texturas do app em PNG na pasta `TEX`:

```bash
TEX=... blender -b --factory-startup -P ios/tools/oficina/moveis/fotos.py -- PASTA SAIDA tiras   # ou dupla, ou filme
```
