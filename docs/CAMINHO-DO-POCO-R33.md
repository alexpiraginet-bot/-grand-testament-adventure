# O caminho do poço · Galileia R33

Na exploração livre, pergunte a um morador pelo poço. Ele se vira, responde, caminha à sua frente e aponta ao chegar. Se houver espaço, ele se desvia de quem cruza a rua. Dê água a um animal depois ou siga com as atividades do mercado. A conversa é um encontro fictício, separado das falas das missões.

## Como encontrar alguém

1. Escolha **Explorar a Galileia**. Em **Mapa → Arredores**, procure **guia**. Marque **Pedir o caminho do poço** e selecione **Seguir**. A pessoa pode se mover desde a abertura do mapa.
2. Com as mãos livres e no nível da rua, olhe para quem está próximo. Selecione **Pedir o caminho do poço** com **Q** ou **Trocar ação**. Use **E** ou toque na ação para confirmar. O pedido de passagem mantém a prioridade quando a pessoa está logo à frente.
3. Comece a caminhada em dupla. Para andar por conta própria, use o direcional. Se ele esperar, aproxime-se e escolha **Acompanhar**. **Dispensar guia** encerra o passeio. A pessoa retorna a pé.
4. Ao chegar, escolha **Tirar água**. Use **Agradecer** perto do guia. A água entra pelo sistema existente de provisões. Há uma janela de dez segundos para conversar antes que ele volte.
5. Para ajustar o áudio, abra **Ajustes → Vozes na rua**. As legendas continuam com volume zero. A câmera é livre ao arrastar. A ajuda de enquadramento respeita os ajustes de câmera, o movimento reduzido e a câmera de foto.

## Limites do encontro

O indicador procura pessoas próximas a até 30 m e um local disponível para o jogador ficar. O pedido é para quem estiver em terra, livre de carga, parceiros e postos fixos, entre 4 e 65 m de um poço em linha reta. A busca de rota tem um limite de 105 m e procura apoio dos dois lados do poço. A pessoa precisa estar ao alcance ao confirmar. Se o acesso estiver ocupado, tente outra pessoa ou marque o próprio poço.

Há um guia de cada vez, inclusive durante o retorno. Ele anda a até 1,32 m/s, espera se você ficar mais de 4,5 m atrás e volta a andar quando a distância cai para 2,75 m. Pode se despedir depois de 12 s de espera, se você se afastar mais de 12 m ou se sair da rua. A dupla usa os controles e colisões normais. Quando o jogador impede a saída, a assistência procura um passo curto para o lado. Se ninguém puder sair, é possível assumir o controle e contornar a multidão. O mapa e as memórias breves de conversa valem para a visita atual.

## Voz e movimento

Os esbarrões leves e os pedidos de passagem reutilizam as falas e os tempos da interação correspondente. A cortesia do herói, a indicação do caminho e o movimento de mandíbula nos modelos detalhados são gestos procedurais. A mandíbula aproxima os intervalos de fala. O banco local contém 45 trechos de voz sintética em português do Brasil, com 844.460 bytes no MP3. Os créditos estão em `public/AVISOS.txt`. O jogo pode seguir sem áudio se a rede, a decodificação ou o dispositivo de som falhar.

## Reprodução

```sh
npm run build
npm run preview -- --port 4173
```

Em outro terminal, com Playwright, os navegadores e a URL de loopback disponíveis, execute as opções desejadas.

```sh
node tools/check_well_walk.mjs --webkit --map --wait --dt=.103 --voiced --clear
node tools/check_well_walk.mjs --webkit --desktop --brief --mute
node tools/check_well_walk.mjs --webkit --id=3254 --dt=.077 --voiced --clear
node tools/check_street_passage.mjs --webkit --bump --voiced
node tools/check_street_passage.mjs --webkit --voiced
```

A opção `--map` começa na praça, sem mudar a posição inicial. Nos outros casos, apenas a posição e a câmera de partida são preparadas. Use `--shots=pasta` para registrar imagens e o trajeto. O relógio de teste por quadros permite reproduzir ações sob renderização por software. O ritmo de produção dos quadros não mede o desempenho em uma GPU física. A opção `--clear` confere visibilidade do herói e a posição da câmera em relação aos volumes das casas. Ela não mede a visibilidade de todos os objetos da cena.

Em ensaio de planejamento com os moradores nas posições de partida, os 46 poços das seis cidades tiveram ao menos uma rota. Dos 688 candidatos na amostra, 670 estavam dentro do alcance e obtiveram rota. O teste de integração em `test/well-visit.test.ts` acompanha a ida, a retirada de água, a despedida e a volta pela grade de ruas de Cafarnaum, incluindo a saída da padaria em que o jogador precisava abrir espaço. População em movimento pode alterar a disponibilidade. WebKit Linux com toque simulado não comprova desempenho ou comportamento em iPhone real.
