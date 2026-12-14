# Animais de Cafarnaum

## Como experimentar

1. Abra o mapa logo após iniciar a jornada. Em **Animais por perto**, marque **Galinha** ou **Jumento**. O mapa salva a posição naquele instante. O animal pode andar quando a partida recomeçar.
2. Chegue perto e vire-se para o animal. Use **E** ou toque no botão de ação. **Q** ou o seletor na tela alterna as opções. A missão continua com prioridade até o jogador escolher outra ação.
3. **Oferecer grãos** usa uma medida da bolsa. A galinha se vira, acompanha os grãos lançados e dá três bicadas. **Dar água ao jumento** usa uma medida de água. O jumento abaixa o focinho até a vasilha. Cestos de grãos e jarros de água permitem repor os ingredientes.
4. **Acalmar** funciona mesmo com a bolsa vazia. O animal observa o jogador e mexe a cabeça. **Conduzir jumento** e **Chamar galinha** fazem um animal acompanhar o jogador a pé. O passo normal se adapta à espécie. Correr pode deixar o animal para trás.
5. **Soltar** funciona por voz, inclusive com o animal atrás do jogador. Ele volta a circular perto de onde parou. Se ficar bloqueado por sete segundos ou se afastar mais de 15 metros, o animal deixa de seguir.

O estoque acompanha o salvamento doméstico. O acompanhamento, as posições móveis, as reações e o prazo de 32 segundos entre ofertas ao mesmo animal são locais à simulação. Pausar interrompe os temporizadores. O jumento acompanha o jogador a pé. O sistema atual não inclui montaria, reprodução ou transporte de carga.

## Distribuição e física

O gerador usa os dois modelos aprovados em `src/fauna-assets-manifest.ts`, com perfis de textura de 512 e 1024 pixels. O carregamento valida os arquivos. O mapa e as ações consultam os atores aprovados e ativos no raio de exibição. Se faltar o modelo de uma espécie, a interface omite seus alvos.

Dois pequenos pátios próximos do começo da jornada recebem prioridade na distribuição. Eles são escolhas de ambientação. As regras de solo seco, declive, distâncias entre corpos, obstáculos e afastamento inicial das rotas da história continuam valendo. O gerador tenta deslocar o grupo dentro do pátio se o ponto central estiver ocupado.

As aproximações verificam a distância até o corpo, o desnível, a linha de visão e o segmento da mão até o animal. Isso impede alimentar uma galinha através de uma parede ou de um banco baixo. A locomoção usa discos de separação, amostras de terreno e uma verificação no meio de cada passo. Uma grade espacial indexa paredes, soleiras, mesas e as estruturas do porto. O teste de contato respeita o ângulo de cada caixa e inclui o raio do corpo ao consultar os troncos. A busca local do único acompanhante procura uma passagem entre obstáculos, moradores e outros animais. Uma passagem estreita para o jumento pode exigir outra rua. O jogador permanece livre para prosseguir nas missões.

Os gestos são calculados nos ossos do modelo carregado. A galinha inclina o tronco em torno do quadril enquanto as duas cadeias das pernas preservam os contatos dos pés do clipe original. O jumento usa pescoço e cabeça para alcançar o vaso. A animação de base volta antes de cada nova amostra. Grãos e vasilha são objetos temporários, criados no primeiro uso e removidos ao descarregar o ator.

## Sons da vila

Os passos do personagem acompanham quatro contatos medidos no ciclo de caminhada. A superfície seleciona terra, piso duro, palha sobre a esteira, areia, lama, água ou madeira do cais. A posição dos moradores direciona os sons da rua e das bancas. Ao oferecer alimento, o som dos grãos e das três bicadas acompanha o gesto da galinha. Durante a pesca, a rede só faz barulho na água quando alcança a superfície. O som da moeda depende de uma mudança no saldo.

Há 36 trechos editados de sete fontes [CC0](../public/audio/vila/README.md) em um único arquivo WAV. O jogo carrega esse banco local depois de iniciar com áudio ativo. Efeitos gerados no navegador completam a sonorização e cobrem uma eventual falha do arquivo. Os cantos, o zurro e as ondas usam [outras gravações](../public/audio/fauna/README.md). Abrir o mapa interrompe os sons do mundo, com um efeito breve de papel. Silenciar corta também os efeitos dos menus.

## Verificação

```sh
node tools/fetch_fauna_assets.ts
node --test test/animal-care*.test.ts test/fauna-*.test.ts test/audio.test.ts test/town-audio.test.ts
npx --no-install tsc --noEmit
```

Os testes usam a topografia de Cafarnaum e cenários controlados com paredes, desníveis, obstáculos e outros animais. Os ensaios de malha medem a altura do bico ou focinho e os deslocamentos dos vértices dos pés nos quatro arquivos GLB. Se os arquivos opcionais estiverem ausentes, esses quatro ensaios aparecem como ignorados. O restante da suíte pode rodar sem os modelos.

No modo local `?debug`, `__gta.fauna().care` informa os contadores de cuidado, o acompanhante e as respostas em curso. `__gta.fauna().renderer.actors` informa o gesto e o grau de inclinação. `__gta.audio().town` registra passos, superfície e efeitos. Nesse painel, `field.ready` confirma a carga do arquivo e `field.played` conta seus trechos. Para verificar o custo, use a mesma cena e a mesma configuração gráfica em cada aparelho. O navegador com toque emulado confirma o fluxo da interface, mas não mede o desempenho de um telefone físico.
