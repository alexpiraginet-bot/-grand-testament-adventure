# De barco pelo mar da Galileia

## Da vila ao lago

1. Escolha **Explorar Cafarnaum**. No mapa, procure **Barco de pesca** em **Atividades**. O embarque fica no segundo cais, a leste da pesca com tarrafa.
2. Termine a entrega em andamento, pouse a carga e solte o animal que estiver conduzindo. Caminhe até a prancha e escolha **Embarcar**.
3. O personagem atravessa a prancha e o barco sai do canal estreito. Ao aparecer **Remando no lago**, use o controle de movimento ou escolha uma travessia.
4. Para a primeira viagem, use **Q** ou **Trocar ação** até ver **Navegar para Betsaida**. Confirme com **E** ou com o botão de ação. Se já marcou um porto no mapa, ele tem preferência. O barco continua sozinho enquanto você observa a paisagem. **Assumir o leme** devolve o controle.
5. O piloto reduz a vela, entra de popa e amarra o barco. O personagem atravessa o trapiche até a terra firme. Explore a região a pé e procure **Barco de pesca** no mapa quando quiser voltar.
6. Para sair do porto, escolha **Embarcar** na entrada ou sobre o trapiche. Ao fim da manobra, selecione outro porto ou **Voltar a Cafarnaum**. No cais de origem, aguarde **Barco atracado** e escolha **Desembarcar**.

Os destinos são **Genesaré**, **Magdala**, **Tibérias** e **Betsaida**. Cada acesso seco liga a caminhada à viagem por água. O lugar de desembarque fica na margem e pode estar a alguns quilômetros da praça. O barco permanece no porto que você visitou por último.

| Movimento | Teclado | Analógico ou tela |
| --- | --- | --- |
| Remar | W ou seta para cima | Para cima |
| Frear e remar de ré | S ou seta para baixo | Para baixo |
| Virar o casco | A e D ou setas laterais | Esquerda e direita |
| Remar com mais força | Shift e W | Corrida e avanço |
| Trocar de ação ou destino | Q | Trocar ação |
| Confirmar | E | Botão de ação |

Os comandos acompanham a proa. Para olhar ao redor, arraste a imagem ou use o analógico direito. Solte os remos para deixar o barco deslizar. É possível girar quase no lugar e sair de ré. **Passagem de barcos** indica uma faixa reservada à frota ou ao cais. **Águas rasas** indica um baixio. Se aparecer **Limite da região**, vire em direção ao centro do lago ou escolha um porto para retornar.

### Vela e tempo de travessia

Em águas livres, procure **Içar vela**. A vela se abre gradualmente e impulsiona o barco mesmo sem pressionar o avanço. Vire com o leme e use **Recolher vela** para voltar aos remos. Puxar o comando para trás também recolhe a vela e freia. A vela baixa perto dos baixios e do canal de Cafarnaum.

O piloto de travessia usa a vela e acelera o relógio de navegação em até **4×** em água profunda. No controle manual, mantenha **Shift** ou o comando de corrida, com o leme reto, para obter o mesmo efeito. Virar manualmente devolve o tempo normal. A viagem percorre todo o caminho. Um atalho por terra ou uma passagem rasa exige um desvio.

O mapa e o modo foto suspendem a manobra. Para mudar o destino durante a travessia, marque outro porto, feche o mapa e confirme a ação exibida. O barco freia antes de tomar o novo rumo. A posição em plena água só vale durante a sessão. O porto de desembarque pode ser restaurado pela visita livre. A pesca com tarrafa, as capturas e as moedas continuam no primeiro cais. O barco da narrativa permanece dedicado à campanha.

Quando a região ampliada está indisponível, o passeio original continua na enseada de 279 × 180 m. Nesse modo, **Limite da enseada** marca a borda navegável. Selecione **Voltar ao cais**, **Retomar remos** para interromper a manobra ou **Desembarcar** ao chegar.

## Construção e física

O casco usa as proporções do barco da Galileia registradas em [Porto de Cafarnaum](PORTO.md). O modelo de referência mede 8,3 m de comprimento e 2,3 m de boca. O casco jogável recebe a escala de 0,93 já atribuída a essa embarcação na frota. Os apoios dos remos, o estrado, o velame e os trapiches são interpretações para o jogo. As posições dos quatro portos foram escolhidas sobre o relevo digital por acesso e profundidade. Não há levantamento arqueológico dessas estruturas no projeto.

A prancha do segundo cais leva ao estrado do barco. A altura sob os pés combina o ressalto de madeira da borda e o plano instantâneo do estrado. A inclinação do casco vem de quatro amostras da superfície renderizada, na proa, popa e nos dois bordos. O movimento inclui uma pequena inclinação por aceleração e curva. O esqueleto do protagonista dirige cada remo por meio de metas independentes para os punhos. As pás entram na água durante a fase de força e saem durante a recuperação. O primeiro contato produz som. Os redemoinhos e a esteira ficam na água quando o barco muda de direção.

O controle integra impulsos periódicos, resistência linear e quadrática, deriva lateral e resposta gradual ao giro. Cada intervalo é dividido em passos de até 1/120 s. Veja também [Física do barco](BARCO-R16.md). A folga para a frota leva em conta a extensão dos cascos e todo o ciclo de deriva de cada um. Por isso uma rota pode estar reservada mesmo quando a embarcação está no outro extremo do percurso.

O piloto consulta o relevo de 12 m na vila e de 24 m na região. Junto ao casco, uma malha local de 2 m examina os baixios. A área considerada inclui o raio de uma volta completa. No comando manual, a resistência age contra o movimento em direção ao obstáculo e permite deslizar de lado. O jogo guarda trechos seguros da passagem para possibilitar a volta de uma enseada sem saída direta.

Para a travessia, o piloto verifica a profundidade no centro da rota e nos dois bordos. Quando há espaço suficiente, faz a curva sem parar e valida cada trecho da curva. O trecho final de 12 m até cada trapiche usa a orientação do berço. As estacas, a prancha, a posição dos pés e o ponto de entrada do personagem compartilham as mesmas coordenadas.

A navegação usa um vento simulado e uma estimativa de desempenho conforme a direção. O modelo dispensa ajustes individuais das escotas e manobras de bordejamento pelo jogador. Não prevê correntes navegáveis, avarias ou uma simulação completa da pressão da água.

## A vida na frota

Seis embarcações em movimento e um barco ancorado recebem um pescador cada. Eles recolhem a linha de pesca, fazem pausas e cumprimentam quem se aproxima. Os pés acompanham a posição e a inclinação do estrado, enquanto a linha passa entre as mãos animadas. O barco do jogador e o barco da narrativa ficam livres.

A tripulação usa os modelos articulados e as texturas já carregados pela vila. A visibilidade aumenta gradualmente com a aproximação e o fim da carga. O limite de exibição é de 78 m no perfil leve e 143 m no completo. Se um retrato não carregar, o barco continua sua trajetória sem esse pescador. Esses tripulantes fazem parte da ambientação e não contam como moradores da vila nem oferecem missões.

## Reprodução

Execute no ambiente de desenvolvimento após preparar os recursos do jogo.

```sh
npx tsc --noEmit
node --test test/harbor*.test.ts test/lake*.test.ts
```

Os testes cobrem as duas malhas do relevo, bloqueio de embarque com carga ou animal, oito direções de comando em cada sentido de giro, frenagem, ré, borda da área, retorno interrompido e retomado, atracação e desembarque. Com o GLB revisado disponível, medem o alcance dos dois punhos, o comprimento dos remos, o contato com a água e a sincronização do áudio. Essa verificação usa uma cópia em memória dos dados de animação sem gerar outro arquivo do personagem.

O teste de navegação regional simula o percurso de Cafarnaum a Genesaré, Magdala, Tibérias, Betsaida e de volta ao cais de origem. O percurso ultrapassa 40 km e inclui as quatro caminhadas de ida e volta pelos trapiches. O teste verifica o afastamento da quilha ao leito, os comandos, a continuidade da posição, a restauração de cada ancoradouro e uma saída de ré dos baixios de Betsaida.

A verificação dos 20 trechos de ida e volta entre os cinco cais percorre cerca de 180 km de rotas. A cada 2 m ou menos, confere as duas diagonais possíveis da malha, tanto no eixo quanto a 4,1 m de cada lado. Outra prova segue ao sul em linha reta até a margem externa do mapa e retorna a Cafarnaum. As verificações locais cobrem um retorno atrás de um veleiro e a aproximação pelo lado oposto das estacas dos quatro trapiches.

A curva mais fechada na saída de Cafarnaum, rumo a Betsaida, usa as tangentes da curva para orientar a proa. O teste compara a mesma travessia a 12, 60 e 144 atualizações por segundo. A duração deve variar menos de 0,25 s e a distância menos de 1 mm. As frequências são entradas da simulação, sem medição do desempenho da placa gráfica.

O teste de tripulação decodifica os dois modelos, verifica o apoio das sandálias a menos de 6 mm do estrado em cinco distâncias por barco e nas duas malhas de água e confirma que as texturas da vila continuam compartilhadas. Também verifica o cumprimento ao entrar no alcance, a linha de pesca, a transição de visibilidade e a remoção dos personagens ao fechar a cena.

Na página de diagnóstico com `?debug`, consulte `window.__gta.harbor().ride` para acompanhar a fase atual, a posição do casco, o apoio dos pés, a velocidade, as etapas da rota de retorno, os dois remos e os contatos com a água. O campo `voyage` registra o porto atual, a fração de vela aberta, a aceleração do relógio e a velocidade efetiva em metros por segundo. O campo `speed` na raiz do diagnóstico mede a velocidade longitudinal do casco em tempo de simulação. A marca de embarque fica em `window.__gta.harbor().ride.spot`. Os barcos com tripulantes em alcance aparecem em `window.__gta.harbor().crew.onDeck`, com distância, gesto e nível de detalhe. O roteiro de teste posiciona o personagem junto ao segundo cais antes de caminhar até a prancha. Do embarque ao desembarque, a posição é controlada pelo jogo.
