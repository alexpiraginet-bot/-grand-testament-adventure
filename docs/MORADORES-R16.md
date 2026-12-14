# Moradores de Cafarnaum

## Como encontrar as atividades

Na visita livre, avance até a mesa do pão. Dois clientes param nas laterais e uma dupla conversa na passagem atrás da banca. Na jornada, siga a rua do lago para acompanhar os viajantes. No Mercado das Oliveiras, procure o oleiro e o vendedor de pescados perto do poço. No porto, alguns trabalhadores caminham ao longo da borda dos dois píeres mais largos. A extremidade do primeiro fica livre para a pesca.

Aproxime-se de um morador, vire-se para ele e use **E** ou o botão de ação. **Q** e o seletor da interface alternam os alvos disponíveis. Com figos na bolsa, também aparece a opção de oferecer uma porção. A pessoa interrompe o passeio para responder. Na banca, a troca tem prioridade sobre o cumprimento. A missão conserva sua prioridade padrão.

## O que cada perfil simula

| Perfil de moradores | Raio de seleção | Máximo ativo |
| --- | ---: | ---: |
| Leve ou dispositivo móvel | 38 m | 40 |
| Alto | 70 m | 100 |
| Ultra no navegador ou Intensa no aplicativo | 90 m | 156 |
| Máxima no aplicativo | 118 m | 240 |

O aplicativo no Windows seleciona Máxima quando a qualidade está em Ultra e a circulação em Automática. Em **Pausa → Ajustes → Circulação de moradores**, escolha outro limite sem reiniciar a partida. Moderada usa o limite de 40, e Alta usa 100. A mudança entra em vigor ao retomar a simulação. As rotas, as compras e os cumprimentos continuam associados às mesmas pessoas.

O jogo escolhe os moradores mais próximos dentro do raio. Perto do limite, quem já está ativo tem pequena preferência para evitar trocas de modelo a cada quadro. Em ruas vazias, o número ativo pode ficar abaixo do máximo. O perfil móvel tem prioridade inclusive se a URL pedir Ultra.

O cenário de teste desta revisão usa a topografia de Cafarnaum, 434 casas, 72 mesas de trabalho e 1.866 troncos. Com esse arranjo, o gerador distribuiu **1.193 moradores** pelo mapa. Desses, 965 têm um percurso e 567 seguem trajetos com mais de dois pontos. Há 75 vendedores, 76 compradores, 259 viajantes, 98 duplas de conversa, 27 trabalhadores da orla e 560 moradores nas vizinhanças. Algumas pessoas alternam conversa e caminhada. As posições, profissões e rotinas são escolhas de ambientação. A geração mantém as mesmas identidades em todos os perfis para o mesmo terreno, obstáculos e catálogo.

## Circulação e custo

- `src/street-routines.ts` atribui os postos e os percursos. O planejador considera as paradas dos vizinhos ao escolher a cor das roupas. A banca de frutas dá preferência à feirante do modelo 3 quando disponível.
- `src/street-space.ts` verifica cada trecho inteiro contra os volumes das casas, soleiras, mesas, bancas e troncos. Preserva espaço para abrir as portas, usar as bancas e acompanhar a história. Os trabalhadores do porto seguem a altura do piso do cais.
- `src/street-neighbours.ts` indexa os corpos por células de três metros. A simulação de animais consulta essa mesma ocupação ao escolher um passo.
- `src/fauna-population.ts` verifica a ocupação ao admitir ou readmitir um animal terrestre. Um ponto ocupado fica de fora da seleção atual. A identidade fica preservada no setor para a próxima seleção. Se a fauna já estiver presente quando os moradores terminarem de carregar, os pedestres dão espaço com um passo de saída.
- `src/street-motion.ts` coordena as pausas, turnos de fala, desvios e retomadas. A cada passo, os pedestres em movimento testam contato com o jogador, outros moradores e animais próximos. À distância, espaçam as decisões de ultrapassagem. Ao ceder espaço para a câmera, um morador espera a passagem ficar livre antes de voltar.
- `src/residents.ts` seleciona os ativos e atribui o nível de detalhe. O grupo mais próximo recebe até 12 vagas e os dois primeiros grupos juntos recebem até 40. `src/crowd-scene.ts` aplica o teste de visibilidade e anima as malhas. Fora da área ativa, o morador conserva a posição e a etapa do percurso até a próxima aproximação.

## Verificação

```sh
node --test test/street-life.test.ts test/resident-models.test.ts test/interactions.test.ts test/oficios.test.ts test/fauna-population.test.ts
npx --no-install tsc --noEmit
```

Os testes cobrem a seleção nos cinco mercados, o limite de cada perfil, o acesso às rotas da história, as distâncias às portas, o contato com outras pessoas e animais e a saída do campo da câmera. Usam a topografia e as dimensões reais da cena. O teste de saída da câmera também usa um trecho de rua isolado para verificar se o morador volta ao ponto original.

Para inspecionar a execução no computador, abra `?debug&q=ultra`, entre na visita livre e aguarde `__gta.residents().status === "ready"`. A mesma função informa os campos abaixo.

| Campo | Leitura |
| --- | --- |
| `total` | População planejada em todo o mapa |
| `tier`, `radius`, `limit` | Perfil de retratos, raio em metros e limite de moradores ativos |
| `active`, `moving` | Pessoas selecionadas e quantas estão se deslocando |
| `visible` | Pessoas mantidas pela regra de proximidade ou linha de visão. A câmera pode enquadrar apenas parte delas |
| `agents` | Identidade, cargo, posição, gesto, atividade e parceiro dos moradores ativos |
| `portraits`, `portraitFailures` | Retratos carregados e falhas de carregamento |

Para comparar desempenho, repita a mesma posição, orientação da câmera e resolução em todos os perfis. As verificações em Node medem a lógica e os dados da cena. Taxa de quadros e custo de GPU precisam ser medidos no jogo em execução.
