# De barco pela enseada de Cafarnaum

## Como embarcar

1. Escolha **Explorar Cafarnaum** na abertura. O passeio está disponível na visita livre e mantém a posição da campanha salva.
2. No mapa, procure **Barco de pesca** na lista de **Atividades** em **Arredores**. A marca fica no segundo cais, a leste da pesca com tarrafa. Siga pela rampa até a prancha curta entre o cais e o barco de madeira sem mastro.
3. Termine qualquer entrega, pouse o que estiver carregando e solte o animal que estiver conduzindo. Use **Embarcar** com a ação habitual do teclado, da tela ou do controle.
4. O personagem atravessa a prancha e o barco deixa o canal estreito. Quando aparecer **Remando no lago**, você controla os remos.
5. Escolha **Voltar ao cais** para entrar na rota de retorno. Antes da manobra de atracação, **Retomar remos** devolve o comando. Espere o aviso **Barco atracado** e use **Desembarcar**.

| Movimento | Teclado | Analógico esquerdo ou joystick na tela |
| --- | --- | --- |
| Remar | W ou seta para cima | Para cima |
| Frear e remar de ré | S ou seta para baixo | Para baixo |
| Virar o casco | A e D ou setas laterais | Esquerda e direita |
| Remar com mais força | Shift e W | Comando de corrida e avanço |
| Embarcar, voltar e desembarcar | E | Botão de ação |

O sentido dos comandos acompanha a proa. Arraste a imagem ou use o analógico direito para olhar ao redor. Soltar os comandos deixa o barco deslizar até a resistência da água conter o movimento. Dá para girar quase no lugar e sair de ré quando outra embarcação ocupa o caminho. O aviso **Passagem de barcos** indica uma faixa reservada à deriva dos veleiros. **Limite da enseada** indica o fim da área navegável.

O mapa e o modo foto suspendem a manobra. A posição no lago permanece apenas nesta sessão. A pesca com tarrafa, as capturas e as moedas continuam no primeiro cais. O barco da narrativa conserva o papel original.

## Construção e física

O casco usa as proporções do barco da Galileia registradas em [Porto de Cafarnaum](PORTO.md). O modelo de referência mede 8,3 m de comprimento e 2,3 m de boca. O casco jogável recebe a escala de 0,93 já atribuída a essa embarcação na frota. Os apoios dos remos, o estrado e o modo de remar são interpretações para o jogo.

A prancha do segundo cais leva ao estrado do barco. A altura sob os pés combina o ressalto de madeira da borda e o plano instantâneo do estrado. A inclinação do casco vem de quatro amostras da superfície renderizada, na proa, popa e nos dois bordos. O movimento inclui uma pequena inclinação por aceleração e curva. O esqueleto do protagonista dirige cada remo por meio de metas independentes para os punhos. As pás entram na água durante a fase de força e saem durante a recuperação. O primeiro contato produz som. Os redemoinhos e a esteira ficam na água quando o barco muda de direção.

O controle integra impulsos periódicos, resistência linear e quadrática, deriva lateral e resposta gradual ao giro. Cada intervalo é dividido em passos de até 1/120 s. Veja também [Física do barco](BARCO-R16.md). A área aberta mede 279 × 180 m, com um canal de acesso adicional junto ao cais. O casco pode girar por completo nessa área sem tocar o fundo. A folga para a frota leva em conta a extensão dos cascos e todo o ciclo de deriva de cada um. Por isso uma rota pode estar reservada mesmo quando a embarcação está no outro extremo do percurso.

No limite, o movimento perde força na direção proibida e ainda permite deslizar lateralmente. Durante o passeio, o jogo retém as curvas do caminho necessárias para contornar os barcos. Assim que surge uma passagem direta, elimina os desvios intermediários. O retorno percorre os trechos livres, desacelera nas curvas, alinha a popa com o canal e entra de ré no ponto de partida.

A física é uma aproximação para controle em tempo real. Não simula pressão em cada ponto do casco, vento navegável, danos por colisão ou a hidrodinâmica integral do lago.

## A vida na frota

Seis embarcações em movimento e um barco ancorado recebem um pescador cada. Eles recolhem a linha de pesca, fazem pausas e cumprimentam quem se aproxima. Os pés acompanham a posição e a inclinação do estrado, enquanto a linha passa entre as mãos animadas. O barco do jogador e o barco da narrativa ficam livres.

A tripulação usa os modelos articulados e as texturas já carregados pela vila. A visibilidade aumenta gradualmente com a aproximação e o fim da carga. O limite de exibição é de 78 m no perfil leve e 143 m no completo. Se um retrato não carregar, o barco continua sua trajetória sem esse pescador. Esses tripulantes fazem parte da ambientação e não contam como moradores da vila nem oferecem missões.

## Reprodução

Execute no ambiente de desenvolvimento após preparar os recursos do jogo.

```sh
npx tsc --noEmit
node --test test/harbor-ride-crew.test.ts test/harbor-ride.test.ts test/harbor.test.ts test/harbor-sky.test.ts
```

Os testes cobrem as duas malhas do relevo, bloqueio de embarque com carga ou animal, oito direções de comando em cada sentido de giro, frenagem, ré, borda da área, retorno interrompido e retomado, atracação e desembarque. Com o GLB revisado disponível, medem o alcance dos dois punhos, o comprimento dos remos, o contato com a água e a sincronização do áudio. Essa verificação usa uma cópia em memória dos dados de animação sem gerar outro arquivo do personagem.

O teste de tripulação decodifica os dois modelos, verifica o apoio das sandálias a menos de 6 mm do estrado em cinco distâncias por barco e nas duas malhas de água e confirma que as texturas da vila continuam compartilhadas. Também verifica o cumprimento ao entrar no alcance, a linha de pesca, a transição de visibilidade e a remoção dos personagens ao fechar a cena.

Na página de diagnóstico com `?debug`, consulte `window.__gta.harbor().ride` para acompanhar a fase atual, a posição do casco, o apoio dos pés, a velocidade, as etapas da rota de retorno, os dois remos e os contatos com a água. A marca de embarque fica em `window.__gta.harbor().ride.spot`. Os barcos com tripulantes em alcance aparecem em `window.__gta.harbor().crew.onDeck`, com distância, gesto e nível de detalhe. O roteiro de teste posiciona o personagem junto ao segundo cais antes de caminhar até a prancha. Do embarque ao desembarque, a posição é controlada pelo jogo.
