# Pelas ruas a trote · R32

Em **Explorar a Galileia**, aproxime-se de um jumento com as mãos livres. A primeira opção fica perto da padaria de Cafarnaum, a poucos metros da praça inicial. O jogo conserva a opção de dar água, acalmar ou conduzir o animal. Se estiver acompanhando uma galinha, solte-a primeiro.

## Percurso de verificação

1. Escolha **Mapa → Arredores**, procure **montaria**, marque **Montar jumento** e escolha **Seguir**. Se ele já tiver andado, aproxime-se da lateral. Um pátio no mapa indica uma área de busca quando o animal ainda está longe.
2. Escolha **Montar jumento**. O personagem caminha até o apoio, segura a manta, passa a perna e pega a corda. Tente cancelar no meio do movimento. O personagem volta pelo mesmo caminho e o jumento mantém a posição por alguns segundos.
3. Atravesse a praça para sudoeste. Solte o direcional, olhe para o animal de frente e volte a andar para a frente. O animal gira. Para recuar, posicione a câmera atrás dele e puxe o direcional para trás.
4. Trote, freie e solte o direcional. Escolha **Descer do jumento** em uma rua aberta. Durante o movimento, **Parar e descer** primeiro reduz a velocidade. Se a rua estiver cheia, espere ou procure outro trecho.
5. Caminhe até a praça, abra **Arredores** e escolha **Voltar ao jumento**. A posição pertence a esta visita. No modo História o elenco, as missões e as opções de cuidado permanecem independentes.

| Ação | Teclado | Toque | Controle Xbox |
| --- | --- | --- | --- |
| Alternar, confirmar | Q e E | Trocar ação, depois o botão de ação | X e A |
| Andar e virar | WASD ou setas | Analógico esquerdo | Analógico esquerdo |
| Trotar | Segurar Shift | Empurrar até a borda | RB ou L3 em movimento |
| Frear | Espaço | Frear | B |
| Descer, interromper a transferência | E | Ação indicada | A |

## Continuidade do movimento

O controlador de montaria reserva o agente que está na rua. A seleção exige uma malha de jumento aprovada, com esqueleto compatível, apoio no terreno e espaço para montar e descer. A transição dura 2,16 s além da aproximação, aceita os dois lados e pode inverter a curva com a mão ou o pé ainda em apoio. A entrada não consome água nem inventário.

A locomoção usa aceleração de até 3,2 m/s², frenagem de até 4,8 m/s², trote de até 4 m/s e recuo de até 0,85 m/s. A inclinação e o raio da curva reduzem o ritmo. O percurso é subdividido para testar a silhueta entre quadros. Moradores, fauna, barracas, árvores, paredes, água, margens e passarelas mantêm prioridade. Portas, escadas, embarcações e mergulhos são ações a pé. O mapa guarda o último apoio terrestre seguro ao salvar no meio da viagem.

A distribuição dos animais conserva as posições recentes na sessão, inclusive fora do setor onde nasceram. A lista é limitada à capacidade de fauna do perfil. Limpar ou encerrar a visita libera essas posições. Os dados antigos de campanha e de exploração continuam legíveis.

## Animação e som

A manta é uma malha com os mesmos ossos do jumento. As patas usam a distância efetivamente percorrida, o giro e a altura de solo sob cada casco. A passada tem quatro contatos e o trote alterna os pares diagonais. Os impactos têm posição estéreo e camada própria de pedra no piso duro. O passo humano e as pegadas permanecem desligados em cima da manta.

O cavaleiro acompanha a inclinação da manta, o balanço das costas e a virada. Mãos, dedos, joelhos e sandálias recebem alvos próprios. A correção local da túnica preserva a malha original e é desfeita ao sair. Ainda pode haver estiramento de textura no instante em que a perna atravessa a garupa. No ensaio extremo de rampa de 11°, a sola entrou até 1,5 cm no piso durante a mistura com a caminhada. Em chão plano, a variação correspondente ficou em poucos milímetros. A mão esquerda pode tocar a túnica nos primeiros quadros de repouso.

## Repetir os ensaios

Na raiz, use Node 24 e as dependências do projeto. Os ensaios Web usam Playwright instalado no ambiente de QA e servidor local. Os perfis descartáveis não acessam o progresso real do jogador.

```sh
npm run build
npm run preview -- --host 127.0.0.1
node tools/check_riding.mjs --webkit --desktop --walk --dt=.149 --shots=qa/rua
node tools/check_riding.mjs --webkit --left --cancel --dt=.16 --shots=qa/lateral
node tools/check_riding.mjs --webkit --map --dt=.16 --shots=qa/mapa
```

A opção `--walk` sai do mercado usando os comandos normais. A opção `--map` usa a busca e a caminhada guiada da própria interface. O teste de lateral posiciona o jogador uma única vez antes de iniciar a aproximação. O relógio de teste avança em passos definidos. A saída em quadros serve para verificar os movimentos, sem estimar o desempenho do celular ou da placa gráfica.

Nesta etapa as verificações de toque usam WebKit em Linux. Continuam pendentes os ensaios em iPhone físico e na máquina Windows com a RTX 5060 Ti. O perfil experimental de imagem do aplicativo nativo é independente da montaria. Nenhum resultado desta etapa demonstra integração oficial da NVIDIA.
