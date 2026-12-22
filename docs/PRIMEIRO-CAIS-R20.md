# Manobras no primeiro cais

Em **Lago** ou na exploração livre, os três barcos amarrados no primeiro cais de Cafarnaum agora saem de suas vagas. São **12 embarcações controláveis em 24** nesta edição regional. As outras oito embarcações livres e o barco de pesca do segundo cais conservam seus comandos. A missão do episódio conserva o barco de Zebedeu.

## Teste uma volta

1. Escolha **Lago**. Abra **Mapa → Barcos** com M ou tocando o radar. Selecione **Embarque · Poente**. O ponto fica no cais, ao lado da vela recolhida. Aproxime-se sem carregar caixas ou conduzir animais.
2. Use a ação de embarque com **E**, **A** no controle Xbox ou o botão na tela. O personagem espera a abertura e atravessa até o posto de comando. Antes da primeira remada, **Q**, **X** ou **Trocar ação** revela a opção de descer.
3. Para manobrar, segure a direção indicada. O Poente e o Madrugada saem para a frente. A Enseada precisa dar ré primeiro. Solte a direção para parar e inverta para voltar. Pode escolher **Concluir saída** e interromper com **Parar manobra** ou assumir a direção a qualquer momento.
4. Em água aberta, experimente curvas, pare e salte no convés. Para entrar na água, aponte para uma lateral livre e use o salto quando aparecer **Nadar**. Nade de volta ao meio da lateral e use **Subir**. Se houver outro casco, um cais ou fundo insuficiente, procure um trecho melhor.
5. Ao leme, use a opção **Canal** do barco no mapa. Aproxime-se devagar, solte o movimento, escolha **Atracar no cais** e depois **Concluir atracação** ou siga a direção indicada. O personagem caminha de volta assim que o barco é amarrado.

A prancha segue altura e inclinação do casco. Se houver alguém no caminho, a passagem espera. Durante a manobra, o barco segue a faixa estreita do canal. É possível reverter e esperar se outra embarcação cruzar essa faixa. Só há comando livre depois da saída. Uma embarcação ainda amarrada é acessível pela prancha. Se a deixar solta no lago, o mapa acompanha o casco na água. As posições valem pela sessão.

## Em caso de dificuldade

- Não encontra o botão de atracar? Chegue a até 2 m da marca, com velocidade total de até 0,52 m/s e rotação de até 0,28 rad/s. O jogo também aceita a proa virada para o outro lado. Chegar à marca não inicia uma viagem automática.
- Uma pessoa muito próxima no mercado pode responder ao esbarrão. A conversa com quem acabou de falar ganha prioridade. Os presentes continuam exigindo escolha explícita. Moradores cedem espaço sem cair.
- **Pausa → Jornada → Voltar a lugar seguro** recupera uma posição seca. A preferência de reduzir movimento e as opções de câmera se aplicam à visita. Ao preparar gráficos pela primeira vez, um carregamento lento oferece a alternativa de reiniciar em modo leve sem perder a região.
- Se quiser ir a outro porto por viagem guiada, use o **barco de pesca no segundo cais**. O primeiro cais é para manobra local e navegação manual.

A [lista da frota R18](TRAVESSIA-R18.md#frota) identifica as demais embarcações e os [controles da travessia](TRAVESSIA-R18.md#controles). Na R20, os itens 0, 1 e 2 passam a ser Poente, Enseada e Madrugada. As quatro barcas de carga ainda dependem de saídas próprias nos portos regionais. Os sete barcos tripulados conservam o pescador e a interação de cumprimento. Um deles oferece [O cesto de junco](CESTO-R19.md). Liberar o comando exige preservar o pescador e a devolução. O barco de Zebedeu continua reservado ao episódio.

## Verificação

Com Node 24, as dependências do projeto e Playwright instalado para o ensaio de interface, execute o roteiro abaixo.

```sh
npm run build
python3 -m http.server 4173 --bind 127.0.0.1 --directory dist
# Em outro terminal
node tools/check_traversal_controls.mjs
node tools/check_traversal_controls.mjs --webkit
node tools/check_fishing_trip.mjs --url=http://127.0.0.1:4173 --webkit --chart --pier --shots=/tmp/galileia-cais
```

O último roteiro combina a volta do Poente com o encontro do pescador, recolhimento do cesto, entrega e nova visita no mesmo perfil. Usa WebKit, analógico sintético e toques do Playwright, com rumo de câmera calculado pelo diagnóstico. Para teclado e Chromium, remova `--webkit`. Não há reposicionamento do jogador durante o percurso. Os resultados em Linux não medem gestos físicos, temperatura ou FPS de um iPhone.

As suítes `test/first-pier*.test.ts` verificam espaço na malha tridimensional, passos nos três barcos, ação manual e assistida, tráfego, retorno e recuperação. Os percursos usam os próprios cascos. A travessia pela prancha é guiada. A navegação no canal usa uma trajetória contínua com validação geométrica. O movimento livre no lago usa o simulador de cada barco.
