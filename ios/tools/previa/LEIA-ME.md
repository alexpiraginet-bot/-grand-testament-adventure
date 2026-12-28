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
| `vira` | vira o corpo no lugar, como quem atende alguém: `[[t, graus, rapidez]]` |
| `camera` | câmera de cinema em marcas: `[t, x, altura, z, alvo x, altura do alvo, alvo z, abertura]` |
| `presa` | as marcas da câmera acompanham o personagem |
| `dele` | com `presa`: as marcas são medidas à direita e à frente dele, no rumo em que estava na primeira foto |
| `gesto` | gestos livres no tempo, contado da primeira foto: `"sentar:-3 orar:0.5"`. Tempo negativo é antes dela |
| `pao` | quantos pães há na bolsa, para `repartir` |
| `PREVIA_MAOS=3` | usa só três núcleos, para filmar várias tomadas ao mesmo tempo |
| `contar` | triângulos e chamadas de cada passagem e de cada grupo (gente, casas, plantas...), e o que foi desenhado sem que um só ponto ficasse à vista, também em `NOME.conta.json`; num filme, uma linha por quadro |
| `volta` | gira a câmera uma volta inteira em tantas direções, só contando, sem desenhar, e diz o mais caro de cada coisa e em que direção |
| `limites` | com `contar`, `volta` ou `vigiar`: o máximo de `cena`, `sombras`, `reflexo` e `soma` (cena e reflexo juntos), em triângulos, de `chamadas` e de `placa` (memória da placa, em MB); de `faltas` e `voltas`, o que `vigiar` conta. Quem passa faz o programa sair com erro 4 |
| `vigiar` | olha todos os quadros e diz que casa ou monumento está com menos do que a distância pede, o que chegou e o que voltou atrás |
| `atraso` | segundos de jogo entre pedir uma parede e ela existir; 0,1 sem dizer nada |
| `aviso` | o iOS avisa que falta memória, tantos segundos depois da primeira foto |
| `troca` | outra qualidade durante o jogo: `[[t, nível]]`. Só vai até o detalhe com que o app abriu |
| `memoria` | cada buffer e textura que o app criou, com os bytes que teria no aparelho, em `NOME.memoria.json`; leva uns 3 minutos |
| `medir` | tempo do processador em tantos quadros, sem desenhar: mediana, 95% e pior, em `NOME.tempos.json` |

## Orçamento

`orcamento.json` guarda catorze lugares vistos de um lado só e doze voltas inteiras, com o que cada um pode custar: uns 8% acima do que custavam em
27/12/2026. Os catorze nunca passam das metas da seção 6 de [`ARQUITETURA.md`](../../ARQUITETURA.md); **quatro voltas passam**, todas no alto, e a tabela de lá diz quais e quanto. Rode depois
de mexer em desenho, malhas ou lugares, com o app já montado (`VEZES=3` diz quantos ao mesmo tempo). Um lugar que passa do limite reprova o conjunto. Aumentar um limite é uma decisão, escrita no mesmo commit.

## Paredes que chegam durante um filme

O app monta paredes ao lado dos quadros e as entrega na fila principal. A prévia passa por essa fila a cada 0,1 segundo de jogo, espera o construtor terminar e só então
entrega, para o mesmo filme sair igual duas vezes. Até 27/12/2026 ela nunca passava: um filme mostrava até o fim as paredes da primeira foto.
O atraso é uma conta deste computador (6,5 ms por casa, cinco casas no máximo), não de um iPhone.

## O olho que se acostuma

O jogo abre o olho aos poucos em lugar escuro, um tanto a cada quadro. A prévia só desenha o último quadro antes da foto. Até 28/12/2026 os quadros não desenhados não contavam:
**toda foto de lugar escuro saía mais escura do que o telefone mostra**, até 2,55 vezes em luz. Agora eles contam, como se tivessem visto o mesmo que a foto. Lugares com medida acima de -3, como uma rua
ao sol, saem iguais. Não compare o escuro de uma foto anterior a essa data com o de uma nova.

## O que ela não prova

- FPS, calor, memória e bateria: nada aqui vale para um iPhone.
- MetalFX e memória de bloco: não existem nesta placa.
- O compilador da Apple: quem confirma é o workflow [`ios.yml`](../../../.github/workflows/ios.yml), no macOS.

Um erro que só aparece no Mac já aconteceu mais de uma vez: função de vértice que chama outra função de vértice, `max`
com tipos misturados e expressões Swift lentas demais. Por isso nenhuma mudança conta como pronta só com a prévia.
