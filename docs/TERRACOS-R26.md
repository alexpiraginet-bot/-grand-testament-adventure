# De uma rua à outra pelos terraços de Cafarnaum

Na exploração livre, abra **Mapa → Arredores → Terraços**. Filtre por **padaria** e marque **Terraço · Casa 47**. **Seguir** leva à base da escada e devolve o controle. Há 15 acessos escolhidos em Cafarnaum. A busca **salto** localiza os quatro terraços que formam duplas.

| Onde | O que experimentar |
| --- | --- |
| Padaria, Casa 47 | Use **Subir ao terraço**. A meio caminho use **Voltar ao chão** ou inverta a direção novamente. Caminhe pelo teto, pule e volte à escada para descer. |
| Alto, casas 338 e 339 | No topo, escolha **Cruzar o vão**. O personagem se alinha, corre, salta e freia. Você pode reassumir a qualquer momento pelo movimento ou pelo pulo. |
| Planície, casas 397 e 398 | Experimente o salto manual. Corra na direção da outra casa e pule no último passo da borda. A laje da 398 fica cerca de 35 cm acima da 397. |
| Beco | Se sair da borda cedo, o corpo cai e amortece o impacto. Retome a caminhada. Um morador sob a trajetória só reage quando você chega à altura dele. |

Use **E** para confirmar e **Q** para escolher outra ação. Para saltar à mão, use **W + Shift** e depois **Espaço**. Na tela de toque use o analógico, **Pular**, **Trocar ação** e o botão de ação. Deixe as mãos livres ao subir. Se houver alguém ocupando a saída, aguarde ou volte. O menu de recuperação continua disponível.

## Decisões de movimento

- As escadas e as lajes usam as dimensões das casas existentes. A rota de rua termina no chão. A escada tem aproximação, apoios alternados, transição sobre a borda, pausa e retorno, com verificação do espaço na saída. A pose é aplicada ao esqueleto. O som vem do contato com o degrau.
- Corrida assistida e corrida manual usam o mesmo controlador de movimento, impulso, colisões e gravidade. A ajuda se limita às duas duplas testadas, em ambos os sentidos. O salto manual está disponível nas demais lajes.
- A casa na tela persiste durante o pulo. Só o pouso transfere o endereço e habilita ações no destino. A altura separa portas, diálogos, câmera interna, pedestres e o caminho pela rua.
- A geometria das escadas é instanciada e simplificada com a distância. Não se abre uma tela de carregamento para subir.
- A seleção deixa de fora casas sem aproximação livre, com obstáculos nos pontos de chegada ou sem espaço para a transição. As outras construções não ganham escadas com esta mudança.

## Como repetir

Com o site da compilação servido em 127.0.0.1 na porta 4173 e o Playwright disponível, rode os comandos abaixo. O argumento `--home` é o índice interno, igual ao número exibido menos um.

```sh
node --test test/roof-*.test.ts test/worldmap-terraces.test.ts
node tools/check_terraces.mjs --webkit --home=46 --walk --fall --shots=/tmp/rua
node tools/check_terraces.mjs --webkit --home=46 --reverse --shots=/tmp/voltar
node tools/check_terraces.mjs --webkit --home=337 --map --cross --shots=/tmp/alto
node tools/check_terraces.mjs --webkit --home=396 --map --cross --shots=/tmp/planicie
node tools/check_terraces.mjs --home=396 --manual --shots=/tmp/manual
```

O teste de rua inicia na praça, usa o mapa, segue a pé, sobe, cai e exige deslocamento depois do pouso. Os demais preparam uma única posição na rua. Os testes manuais automatizados alinham a câmera e usam teclas. O relógio de simulação é controlado. As execuções WebKit em Linux com toque simulado não medem FPS ou ergonomia em iPhone. A matriz da assistência inclui quatro sentidos, nove posições e seis cadências, com uma sequência irregular e passos de 250 ms. O modo foto e a opção de reduzir o movimento continuam disponíveis.
