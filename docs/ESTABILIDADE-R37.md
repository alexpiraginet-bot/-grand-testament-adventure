# Galileia R37 • Embarque e troca de imagem

## O que mudou no barco

Na R36, soltar os dois dedos depois de tocar em **Nadar**, antes da atualização seguinte, fazia o jogo ler o analógico centralizado. O personagem pulava no convés. O botão agora guarda a borda indicada no toque. O barco confere de novo a posição no convés e a passagem quando o salto é executado. Se a saída tiver sido bloqueada, a pessoa fica a bordo e recebe o aviso. Um toque em **Pular** permanece vertical. Espaço e controle continuam lendo a direção da atualização. Pausa, perda de foco e ocultação do botão descartam a ação pendente.

### Como reproduzir

Use Node 24 e as dependências do projeto. O teste de toque precisa do Playwright com Chromium, instalado à parte ou indicado por `PLAYWRIGHT_PATH`. Inicie o servidor com `npm run preview` depois de `npm run build`. Em um segundo terminal, execute os comandos abaixo.

```sh
node --test test/boat-input.test.ts test/boat-contact.test.ts test/water-path.test.ts
node tools/check_fleet_return.mjs > fleet.jsonl
node tools/check_boat_return.mjs http://127.0.0.1:4173/ shots/vertical
node tools/check_boat_return.mjs http://127.0.0.1:4173/ shots/horizontal --left --landscape
```

O teste abre um contexto descartável do Chromium. A câmera e a posição inicial são configuradas uma vez, em terra. O restante usa o analógico e os botões da tela. O relógio avança em passos controlados, inclusive um intervalo de 1/12 s depois do toque e da soltura. Cada pasta recebe as telas e `report.json` com os eventos, o tempo do jogo, a inclinação do casco, o modo do personagem, a distância nadada e o barco retomado. Para testar outra versão, use o mesmo script com a URL local do outro build. A opção `--short` começa no cais. É um teste de entrada por toque emulada. Esse relógio não serve para medir FPS.

A varredura sem tela usa os controladores do jogo, relevo, água, cais e obstáculos fixos. Prepara empréstimos e lemes pela lógica da frota. Combina 24 embarcações, os dois lados, cinco condições de deslocamento e peso no convés, a 12, 30 e 60 atualizações por segundo. Cada barco deve concluir ao menos um retorno em água funda por frequência. Em trechos rasos sem rota automática o personagem anda até o casco. A verificação exige subir no barco de origem, respeitar saídas bloqueadas e continuar junto ao assento na atualização seguinte.

## Imagem no Windows

O filtro neural local é experimental e opcional. A imagem nativa é o padrão, inclusive ao restaurar as opções. Uma escolha anterior explícita continua válida dentro do próprio perfil. F8 alterna o processamento quando o módulo local está instalado. F9 permite comparar imagens depois de um quadro confirmado. O pacote portátil sem o módulo e o site usam o renderizador nativo. O filtro não é DLSS oficial.

Em uma janela 16∶9, a troca pode manter o mesmo tamanho de imagem. A R37 evita reescrever as dimensões do canvas nesse caso. Em ultrawide, a imagem nativa continua recuperando a largura real. O ajuste evita a reinicialização redundante do canvas. O efeito sobre os tempos precisa ser medido em cada máquina.

### Protocolo para comparar as quedas curtas

Use cópias de teste com identidades WebView2 distintas conforme o [guia do Windows](../tools/windows/README.md). O executável deve ser compilado com `PLAYTEST` e os identificadores `R37-ControleA`, `R37-ControleB` e `R37-Previa`. A execução com `--probe` ainda acrescenta `.Probe` ao perfil de cada uma. Mantenha o jogo de uso diário fechado e faça as medições sem gravação, em uma máquina ociosa. O procedimento usa o módulo local já disponível na máquina de ensaio.

Use [probe-recovery.js](../tools/windows/probe-recovery.js) em `checks/probe.js`, precedido de `window.recoveryRound = 1;` ou do número da rodada. Guarde o log de cada execução antes da próxima. A corresponde à R35A `a0b55cb`, B à R36 `d72be62` e P à prévia com o SHA a conferir. Alterne A e B, com um mínimo de três pares completos. Dê aos arquivos os nomes `A1.log`, `B1.log`, `P1.log` e assim por diante. A primeira câmera muda entre rodadas pares e ímpares.

- Janela 1920 × 1080, WebGPU a 2560 × 1440, Ultra e efeitos Master. A câmera da vila e a do pátio usam as posições da medição curta da R36. O analisador rejeita desvio de 0,05 ou maior em qualquer componente, SHA misturado ou rodada incompleta.
- Após estabilizar a câmera, registre 300 intervalos nativos. Ligue o filtro, aguarde pelo menos 48 apresentações e registre 180 imagens processadas. Ao desligar, conte 480 intervalos desde o comando, incluindo o primeiro. A medição usa o relógio do navegador e os quadros confirmados pelo módulo no modo filtrado. Não mede tempo exclusivo de GPU nem a apresentação física no monitor.
- FPS é 1000 dividido pela média dos intervalos em milissegundos. Os percentis p50 e p95 usam o posto imediatamente superior. Compare os primeiros 180, os últimos 180 e a aproximação da janela histórica de 180 após 900 ms e 24 atualizações. A reprodução da espera histórica pode variar um quadro por causa do temporizador.
- Para a recuperação, divida o trecho após F8 em blocos consecutivos de 30 quadros. Exija três blocos seguidos com FPS até 3 abaixo do nativo da própria execução ou melhor, p50 até 10% ou 1 ms acima do nativo e p95 até 20% ou 2 ms acima, valendo a maior folga em cada percentil. Registre o início do primeiro bloco e o fim do terceiro. Se faltar confirmação em 480 quadros, deixe o valor em branco. A conclusão do processamento pendente é medida separadamente.
- Compare a diferença dentro de cada par e só depois calcule a mediana. As janelas da medição antiga de uma rodada servem de referência histórica. Não entram na contagem de pares novos.

```sh
node --test test/neural-opt-in.test.ts test/local-frame.test.ts test/desktop-view.test.ts tools/windows/compare-recovery.test.mjs
node tools/windows/compare-recovery.mjs controles > recuperacao-ab.json
node tools/windows/compare-recovery.mjs controles previa > recuperacao-abp.json
```

O resultado inclui SHA-256 dos logs, poses, valor por bloco, deltas pareados e medianas. `BA` mede B menos A, `PB` mede P menos B e `PA` mede P menos A. `old` é a janela histórica reconstruída, `first` a imediata e `tail` a final. `at` e `confirmed` estão em milissegundos desde o comando. `censored` conta as execuções sem recuperação confirmada.
