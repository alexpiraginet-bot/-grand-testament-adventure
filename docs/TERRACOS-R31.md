# Terraços da Galileia

Na exploração regional, abra **Mapa → Arredores → Terraços**. Toque em **6 cidades** para escolher uma delas e em **Com salto** para filtrar as travessias. Você também pode escrever **salto Tibérias**, **escada de Magdala** ou **terraço 454**. A busca aceita termos sem acento. O teclado seleciona primeiro o endereço e depois confirma a marcação. Digitar nunca move o personagem.

A lista mostra oito resultados por página, em ordem de distância em linha reta. O número no cartão é a casa de saída. O texto menor identifica o destino de um salto. Selecione a casa para ver a rota a pé. **Seguir** termina na rua. A chegada também aparece na planta de uma casa com escada. Use a ação para subir. No meio da subida ou da descida, a mesma ação inverte o sentido.

| Cidade | Casas | Com escada | Pares de telhados | Acesso perto da praça | Uma travessia |
| --- | ---: | ---: | ---: | ---: | --- |
| Cafarnaum | 434 | 44 | 11 | 47 | 397 → 398 |
| Betsaida | 221 | 34 | 15 | 454 | 454 → 455 |
| Tibérias | 378 | 48 | 14 | 735 | 735 → 734 |
| Corazim | 214 | 28 | 7 | 1046 | 1068 → 1069 |
| Magdala | 252 | 38 | 17 | 1314 | 1491 → 1492 |
| Genesaré | 180 | 24 | 2 | 1518 | 1532 → 1533 |
| **Região** | **1.679** | **216** | **66** | | |

O mapa curto de Cafarnaum mantém os [15 acessos e as duas duplas originais](TERRACOS-R26.md). As referências acima descrevem o cenário do jogo. São endereços internos, não uma planta arqueológica dos telhados históricos.

## Travessia

- Aguarde o fim da subida ao lado da escada. Com o personagem parado, use **Trocar ação** até **Cruzar o vão**. Confirme para fazer a corrida assistida. No teclado use Q e E. Movimente o analógico, ande ou pule para assumir o controle. Não há teletransporte entre telhados.
- Você também pode correr e saltar por conta própria. Use o analógico até o limite ou W + Shift. Pressione **Pular** ou Espaço no último passo junto à borda. A direção e a velocidade importam. O pouso é resolvido pela gravidade e pelas colisões, inclusive quando o personagem erra o salto.
- Cada uma das 66 duplas oferece os dois sentidos. O jogo confere posição dos apoios, desnível e espaço para frear. Se a passagem ficar obstruída pouco antes da partida, o personagem freia e recua. A intervenção não muda o destino de um salto já iniciado.
- Caminhe até a outra escada e escolha **Descer a escada**. Se cair em um pátio, procure a porta, abra por dentro e volte à rua. Se alguém ocupar o pé da escada, espere a pessoa passar ou volte a subir. O menu mantém a recuperação no último apoio seguro.
- O jumento e os demais animais continuam no chão. Deixe as mãos livres para subir. Não é necessário comprar ou gastar itens.

## Como conferir

- A região usa 2.786 degraus. As escadas próximas e distantes são instanciadas em até quatro lotes. A página de endereços monta apenas os cartões visíveis na página escolhida. Esses limites são de escadas e cartões, não da cena completa.
- Os testes regionais verificam a posição de todas as portas, a circulação e as rotas até as escadas. As simulações de salto usam a física do jogo em frequências distintas e cobrem recuo, interrupção e retorno. Os testes de interface usam o mapa, o CSS e os dados reais das escadas sobre um terreno simplificado.
- Os comandos abaixo pressupõem uma compilação local em HTTP, Playwright e os navegadores correspondentes. Os percursos regionais posicionam o jogador na praça da cidade uma vez. O restante é feito com entradas no mapa, botões de ação, direção e câmera de teste. O percurso manual em Cafarnaum inicia na rua da escada. Os quadros usam tempo controlado e não medem FPS ou latência do aparelho.

```sh
npm run build
node --test test/roof-*.test.ts test/terrace-directory.test.ts test/worldmap-terraces.test.ts
node tools/check_roof_map.mjs
node tools/check_roof_map.mjs --webkit
node tools/check_terraces.mjs --url=http://127.0.0.1:4173 --webkit --city=Betsaida --cross --pages
node tools/check_terraces.mjs --url=http://127.0.0.1:4173 --webkit --city=Tibérias --cross --desktop
node tools/check_terraces.mjs --url=http://127.0.0.1:4173 --webkit --city=Genesaré --cross --reverse
node tools/check_terraces.mjs --url=http://127.0.0.1:4173 --webkit --home=396 --manual --map --pages
```
