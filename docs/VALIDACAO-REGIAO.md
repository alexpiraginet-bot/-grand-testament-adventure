# Galileia R17 • validação no navegador

O teste abre **Explorar a Galileia** no jogo compilado, confere o Guia
e faz a primeira compra da jornada **A primeira fornada**. O trecho
termina com o pão a caminho de Corazim, após recarregar a página.

## Como repetir

Use Node 24, Playwright para Node e Chromium com WebGL 2. Com o jogo
compilado e os recursos prontos, abra um terminal na raiz do projeto
e sirva a pasta `dist` da versão em teste.

```sh
python3 -m http.server 4243 --bind 127.0.0.1 --directory dist
```

Em outro terminal, na mesma pasta, inicie o teste.

```sh
node tools/check_region.mjs
```

Se o Playwright estiver instalado fora do projeto, indique a pasta
do módulo em `PLAYWRIGHT_PATH`. Para usar o Chromium do sistema, defina
`PLAYWRIGHT_EXECUTABLE_PATH`, por exemplo `/usr/bin/chromium`.
O teste aceita `REGION_URL` para outro servidor local. A página padrão é
`http://127.0.0.1:4243/?debug&gl=1&q=low&region=galilee&dtmax=.125`.

O mesmo processo de navegador roda dois perfis independentes em sequência.
Use `--mobile` para executar apenas 390 × 844 com toque ou `--desktop` para
1280 × 800 com teclado e mouse. O teste usa perfis temporários, bloqueia
requisições a outros servidores e consulta `window.__gta` apenas para leitura.
O próprio jogo move o personagem, registra a compra e salva o progresso.

## O que conferir

| Passo | Critério de aprovação |
| --- | --- |
| Abertura com rede lenta | O teste atrasa as malhas dos moradores. Ao liberá-las, a contagem de pessoas ativas aparece sem fechar e reabrir o guia. |
| Mapa → Região → Guia | Os seis valores do painel coincidem com a região carregada. A soma das casas por cidade corresponde ao total. O texto distingue moradores, viajantes e pessoas simuladas por perto. |
| Bolsa e Jornada | Seis itens de inventário disponíveis para consulta. O primeiro trajeto leva à banca de pão em Cafarnaum. |
| Levar pão | A compra desconta uma moeda e altera o objetivo para **Leve pão a Corazim**. A encomenda viaja separada das provisões. |
| Seguir e acelerar | A distância restante diminui. O ritmo sobe de 1× até 4×. A previsão de chegada cai para menos de 60% da original. |
| Assumir o controle | O atalho T fica inativo durante a pausa. Arrastar o analógico ou pressionar W interrompe o deslocamento automático e a aceleração. |
| Pausar e retomar a rota | Ao recarregar e voltar à exploração, a etapa, o pão, o destino, o saldo e o estado salvo da campanha permanecem iguais. A posição no plano varia menos de 10 cm. O personagem continua parado. |

O roteiro também verifica erros de página, respostas HTTP de erro e
rolagem horizontal involuntária nos painéis e cartões inspecionados.
A rolagem vertical do Guia faz parte da interface móvel.

## Medidas da região

| Indicador | Valor da R17 |
| --- | ---: |
| Lado do mapa | 30.720 m |
| Área do quadrado, incluindo o lago | 943,72 km² |
| Extensão da rede de caminhos | 163,56 km |
| Cidades e portos, incluindo Cafarnaum | 6 cidades e 5 portos |
| Casas | 1.679 |
| Portas de entrada | 1.679 |
| Cômodos | 2.109 |
| Janelas | 3.872 |
| Moradores | 3.483 |
| Viajantes | 2.341 |
| Personagens cadastrados | 5.824 |

O gerador distribuiu as casas por Cafarnaum (434), Tibérias (378),
Magdala (252), Betsaida (221), Corazim (214) e Genesaré (180).
Os 5.824 personagens representam a população do jogo em toda a região.
O número de pessoas ativas perto do jogador depende da posição e do
perfil gráfico. No mercado de Cafarnaum, o perfil leve indicou 40 de 40.

## Resultado de referência

A execução com Playwright 1.62.1 e Chromium 156.0.8078.79 passou nas
duas telas. Em ambas, o saldo caiu de uma moeda para zero e o pão
permaneceu reservado para Corazim. Após a interrupção e a recarga,
as coordenadas salvas coincidiram exatamente com as restauradas.

| Tela e controles | Estimativa inicial | Com aceleração | Pico observado | Capturas |
| --- | ---: | ---: | ---: | ---: |
| 390 × 844, toque | 713,6 s | 192,2 s | 4× | 18 |
| 1280 × 800, teclado e mouse | 713,6 s | 192,1 s | 4× | 16 |

A estimativa é para o trecho de cerca de 3,71 km até a banca de Corazim.
Os valores podem variar conforme o instante de cada comando. A execução
terminou sem erros de página ou HTTP e sem rolagem horizontal indevida
nos elementos verificados.

## Evidências e limites

Cada perfil gera capturas JPG e um `report.json` em
`shots/region/390x844` ou `shots/region/1280x800`. Para mudar a pasta
de saída, defina `REGION_OUTPUT`. Confira `passed` e `shots` no relatório
da execução. A seção `guide.byTown` discrimina as casas por cidade.
`guide.geometry` registra as contagens de portas, cômodos e janelas
do gerador. O [ensaio específico das portas](PORTAS-DA-GALILEIA.md) percorre cada entrada.

Veja o mapa em `guia.jpg`. No celular, `numeros.jpg` e `populacao.jpg`
mostram o painel após rolar a lista. Compare `seguindo.jpg` com
`acelerada.jpg` e `estrada.jpg` com `manual.jpg`. Para conferir a retomada,
compare os campos `saved` e `restored` do relatório e veja `restaurado.jpg`.

O Chromium usa SwiftShader e qualidade leve. O perfil com toque é uma
emulação. Esta verificação cobre o fluxo de interface no navegador.
A taxa de quadros, uma RTX física, o DLSS e o Safari em um aparelho real
exigem testes separados. As previsões de chegada são do relógio do jogo.

## Recuperação se o navegador perder o contexto

No Chromium em Linux, `WEBGL_lose_context` interrompeu deliberadamente o contexto WebGL 2 com a tela de créditos aberta e em seguida, em uma nova sessão, com o mapa regional em um celular emulado. A interface fechou os painéis, apresentou as opções de recuperação e manteve o documento aberto sem recarregar por conta própria. Na execução móvel, selecionar **Abrir modo compatível** reabriu a vila em qualidade leve e permitiu começar o episódio.

```sh
node tools/check_loading.mjs 'http://127.0.0.1:4243/?q=low&fx=off' shots/loss-credits --case=context-loss-credits
node tools/check_loading.mjs http://127.0.0.1:4243/ shots/loss-map --case=context-loss-map
```

Para usar um executável de navegador instalado fora do local padrão, defina `PLAYWRIGHT_EXECUTABLE_PATH` com o caminho dele. No perfil de iPhone 13 do WebKit 26.5, o botão de exploração abriu a rua de Cafarnaum e o mapa regional. Esse teste funcional foi emulado em Linux. A carga de memória do iOS e o desempenho do chip do aparelho não foram medidos.
