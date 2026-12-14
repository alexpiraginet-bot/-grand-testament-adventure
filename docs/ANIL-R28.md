# Dois fios de anil

Um encontro opcional e ficcional na visita livre a Cafarnaum. O pescador, a marca azul e a pedra não são apresentados como episódio bíblico ou reconstrução arqueológica comprovada.

## Experimente

1. Em **Lago**, marque **Mapa → Arredores → Fundo de pedra**. Salte do fim do cais, nade até o ponto e use **Mergulhar**.
2. Aproxime-se da pedra clara. Use **Trocar ação** até **Examinar âncora** e confirme. Para o teclado, Q e E. O retorno à superfície continua como primeira opção. Mover o personagem cancela a inspeção antes de ela terminar.
3. Volte à superfície e procure a marca do pescador do Cedro. Se estava seguindo outro destino, busque **Cedro** na aba **Barcos**. Nade até o homem na popa e use **Contar da âncora**. Se preferir começar no barco, pergunte primeiro sobre a corda.
4. O pescador empresta uma boia. Volte à pedra no início de um mergulho, com pelo menos seis segundos antes da subida, e confirme **Prender a boia**. Solte o analógico para o personagem nadar até a posição de alcance. Use movimento, impulso ou a subida para interromper a aproximação. Uma obstrução cancela a tentativa.
5. Acompanhe o cabo até a superfície. Passe a nado pela boia e volte depois no mesmo perfil. A pedra permanece no leito. Uma marcação concluída volta flutuando quando o perfil é reaberto.

O jogador pode conversar com o pescador, pedir o leme e explorar a área em outras ordens. O cesto do Junco e a história principal conservam seus próprios estados. Se o navegador bloquear armazenamento local, a marca vale apenas para a visita atual. Os fatos da visita não sincronizam entre dispositivos.

## Integração

- `anchor-story.ts` valida a distância da pedra, a fase do mergulho e o pescador presente naquele instante. `anchor-encounter.ts` liga o cenário, a animação e a câmera. O registro local usa as etapas já existentes de `WorldStateStore` e um segundo fato para a colocação. O mapa aguarda o retrato do tripulante quando ele ainda não terminou de carregar.
- `anchor-visit.ts` entrega direção e intensidade ao controlador de nado. Não altera as coordenadas do personagem. A rotação e a distância finais precisam permitir contato. A pose do braço em `traversal-pose.ts` procura a posição real do nó e solta o cabo antes da saída da boia. No modo de movimento reduzido a inspeção dispensa a transição de câmera e a conversa não muda a vista.
- A amarra em `cedro-lashing.ts` faz parte do casco próximo. `stone-anchor.ts` acompanha a inclinação do leito. Em `anchor-buoy.ts`, o flutuador de caniço solta o cabo durante 3,6 segundos, depois acompanha a onda. `buoy-contact.ts` modela o desvio, a tensão e a volta com amortecimento. Um casco pode empurrar a boia para baixo. A linha entre pedra e boia é uma curva aproximada, sem simulação de cada fibra.
- Tudo foi modelado para o jogo, reaproveitando os materiais locais. Não há dependência de um serviço de modelos ou de voz durante a partida.

## Reproduzir

Após `npm run build`, sirva `dist` em HTTP e informe o endereço local ao Playwright com `--url=http://127.0.0.1:4173`. Os roteiros usam um relógio de teste, leitura do estado de jogo e câmera programada para olhar para os destinos. O nado, as escolhas e o salto passam pelos controles do jogo. Só a opção `--quick` posiciona diretamente no lago.

```sh
node tools/check_anchor.mjs --webkit --map --ask --post --break --brush --reload --shots=qa/cedro
node tools/check_anchor.mjs --webkit --desktop --quick --break --brush --reduced
node tools/check_anchor.mjs --webkit --desktop --high --quick
node tools/check_dive.mjs --webkit --map --audio --twice
```

O primeiro roteiro fala com o pescador antes de descer, interrompe e retoma as duas interações, atravessa a posição da boia e volta a abrir o jogo. O segundo descobre a pedra antes de falar com o pescador. O terceiro exercita o perfil alto. O último ignora o encontro por completo. Os testes no WebKit de Linux não substituem um iPhone físico ou uma medição de desempenho na placa do jogador.
