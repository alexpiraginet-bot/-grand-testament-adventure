# Prévia do app neste PC

Desenha o app do iPhone sem um Mac. O código Swift de `ios/App` e os shaders de `Shaders.metal` são compilados quase sem
mudança; o que falta no Linux é trocado por versões simples. É uma **prova de imagem e de regra**, não um iPhone.

| Peça | Papel |
| --- | --- |
| `gerar.mjs` | converte `Shaders.metal` em C++ e monta a tabela de funções |
| `metal.hpp` | tipos, texturas e funções da linguagem do Metal em C++ |
| `raster.cpp`, `raster.h` | placa de vídeo em software: triângulos, profundidade, mistura, MSAA, sombras |
| `Metal.swift`, `SwiftUI.swift` | as partes de Metal, UIKit e SwiftUI que o app usa |
| `Principal.swift` | abre o jogo, segue um pedido em JSON e grava as fotos |
| `Contagem.swift` | conta triângulos e chamadas, lista a memória e mede o tempo do processador |
| `previa.sh` | monta e roda no WSL |

## Uso

```sh
node ios/tools/previa/gerar.mjs ios/App/Shaders.metal PASTA     # grava functions.h
FUNCOES=PASTA bash ios/tools/previa/previa.sh montar            # dentro do WSL, com Swift 6.4
bash ios/tools/previa/previa.sh foto pedido.json SAIDA
bash ios/tools/previa/previa.sh orcamento [LUGAR...]            # confere o custo de cada lugar de orcamento.json
```

As imagens do app precisam estar decodificadas em `$PREVIA/imagens` (`.rgba`: largura, altura e os pontos). Faltando alguma, o programa grava
ali o original (`.original`) e sai com erro 3.

Exemplo de pedido:

```json
{"nome": "praia", "em": [-190, 398, 0], "segundos": 2, "largura": 1280, "altura": 800}
```

| Campo | Efeito |
| --- | --- |
| `segundos` | tempo de jogo antes da primeira foto |
| `quadros`, `intervalo` | várias fotos, com esse tempo entre elas |
| `andar`, `olhar` | direção do analógico e arrasto da câmera |
| `desfoque`, `calma` | a chave "Desfoque de movimento" dos Ajustes, e o Reduzir Movimento do aparelho. Com câmera de cinema, use `passo` igual a `intervalo`, senão o borrão sai errado |
| `passos` | mudanças do analógico no tempo: `[[t, x, z, correr]]` |
| `camera` | câmera de cinema em marcas: `[t, x, altura, z, alvo x, altura do alvo, alvo z, abertura]` |
| `presa` | as marcas da câmera acompanham o personagem |
| `dele` | com `presa`: as marcas são medidas à direita e à frente dele, no rumo em que estava na primeira foto |
| `PREVIA_MAOS=3` | usa só três núcleos, para filmar várias tomadas ao mesmo tempo |
| `contar` | triângulos e chamadas de cada passagem e de cada grupo (gente, casas, plantas...), e o que foi desenhado sem que um só ponto ficasse à vista, também em `NOME.conta.json`; num filme, uma linha por quadro |
| `limites` | com `contar`: o máximo de `cena`, `sombras` e `reflexo` (triângulos), `chamadas` e `placa` (memória da placa, em MB); quem passa faz o programa sair com erro 4 |
| `memoria` | cada buffer e textura que o app criou, com os bytes que teria no aparelho, em `NOME.memoria.json`; leva uns 3 minutos |
| `medir` | tempo do processador em tantos quadros, sem desenhar: mediana, 95% e pior, em `NOME.tempos.json` |

## Orçamento

`orcamento.json` guarda catorze lugares com o que cada um pode custar: uns 8% acima do que custavam em 27/12/2026, e nunca acima das metas da
seção 6 de [`ARQUITETURA.md`](../../ARQUITETURA.md). Rode depois de mexer em desenho, malhas ou lugares, com o app já montado (`VEZES=3` diz quantos
ao mesmo tempo). Um lugar que passa do limite reprova o conjunto. Aumentar um limite é uma decisão, escrita no mesmo commit.

## O que ela não prova

- FPS, calor, memória e bateria: nada aqui vale para um iPhone.
- MetalFX e memória de bloco: não existem nesta placa.
- O compilador da Apple: quem confirma é o workflow [`ios.yml`](../../../.github/workflows/ios.yml), no macOS.

Um erro que só aparece no Mac já aconteceu mais de uma vez: função de vértice que chama outra função de vértice, `max`
com tipos misturados e expressões Swift lentas demais. Por isso nenhuma mudança conta como pronta só com a prévia.
