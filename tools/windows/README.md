# Cafarnaum no Windows x64

A janela de jogo usa o Microsoft Edge WebView2 e carrega a cópia local de
`jogo\dist` pelo endereço virtual `https://cafarnaum.example/index.html`.
Depois da instalação, o jogo dispensa Node e servidor HTTP. A tecla F11
alterna a tela cheia. Os dados do jogador ficam no perfil exclusivo
`%LOCALAPPDATA%\GrandTestamentAdventure\Cafarnaum`.

## Separar o progresso das prévias

Use uma pasta nova e acrescente `-PlaytestId R18` ao comando de compilação
para guardar o progresso em `Cafarnaum.Teste-R18` no mesmo diretório de
dados locais. O ensaio automatizado usa o sufixo adicional `.Probe`.
O identificador fica no executável, mesmo se a pasta do jogo mudar.
Uma prévia começa com um perfil vazio. A compilação sem esse parâmetro
conserva o perfil anterior.

## Preparar uma instalação

Use Windows 10/11 x64 com .NET Framework 4.8, WebView2 Runtime Evergreen
atualizado e Windows PowerShell 5.1. Gere a pasta `dist` pelo fluxo normal
do projeto e copie seu conteúdo para `jogo\dist` dentro da instalação.

Obtenha o [SDK Microsoft.Web.WebView2 1.0.3124.44](https://api.nuget.org/v3-flatcontainer/microsoft.web.webview2/1.0.3124.44/microsoft.web.webview2.1.0.3124.44.nupkg)
da fonte oficial. O SHA-256 do pacote é
`31d61a59a5d5ae2ef5dcb9f175b626c1d64218217f879701ec73ed8fd74b65ae`.
Extraia o pacote como ZIP para uma pasta separada. Execute da raiz do projeto,
ajustando os caminhos.

```powershell
.\tools\windows\build.ps1 -Sdk 'D:\SDK\WebView2' -Install 'D:\Jogos\Cafarnaum'
& 'D:\Jogos\Cafarnaum\Cafarnaum.exe'
```

Para incluir o símbolo do lago na janela, use
`node tools/windows/icon.mjs D:\Jogos\Cafarnaum\Cafarnaum.ico` e acrescente
`-Icon 'D:\Jogos\Cafarnaum\Cafarnaum.ico'` à compilação.
O script valida cada arquivo do
SDK usado na instalação e compila com `csc.exe` do .NET Framework. Mantenha os
arquivos `WebView2-LICENSE.txt` e `WebView2-NOTICE.txt` junto das três DLLs.
Feche a janela do jogo antes de recompilar.

## Imagem neural opcional

A imagem nativa funciona mesmo sem o módulo experimental. O modo de
processamento neural requer que o próprio usuário já disponha de uma instalação
autorizada do módulo compatível, da GPU e do driver. O código deste repositório
não inclui esses artefatos nem os obtém pela rede.

```text
Cafarnaum.exe
jogo\dist\index.html
Neural\Direto\nvngx.dll          compilado de neural\host.cpp
Neural\Direto\nvngx_dlssnr.dll   módulo 310.9.16 assinado pela NVIDIA, fornecido pelo usuário
```

O host fala direto com o módulo em D3D12, sem rede e com memória compartilhada.
O SHA-256 do módulo é conferido antes de iniciar o processo. Para compilar com o Zig:

```powershell
zig c++ -target x86_64-windows-gnu -std=c++20 -O2 -s -o nvngx.exe tools/windows/neural/host.cpp -ld3d12 -ldxgi
```

Renomeie o resultado para `nvngx.dll`, o único nome que o módulo aceita. F8
alterna a imagem. Após a primeira confirmação no cabeçalho da resposta, F9
permite comparar a entrada com a saída do mesmo quadro. Em **Pausa → Ajustes → Resolução 3D**,
escolha a altura de 720p, 1080p ou 1440p e use **Salvar e reabrir**.
A posição do barco é temporária, então desembarque antes de reabrir.
Uma sessão nova escolhe 1440p. A câmera usa a proporção real da janela.
Em 3440 × 1440 a 1440p o modo nativo renderiza 3440 × 1440. No modo NR,
o módulo recebe e devolve 2560 × 1440, cobrindo o mesmo campo visual
com menos amostras na horizontal. A apresentação, a divisória e as fotos
recompõem a largura do monitor. Use F11 para a tela inteira.

O tempo reportado pelo módulo cobre uma parte da duração
do quadro. A taxa exibida precisa ser medida de ponta a ponta.
Veja [o ensaio da R16](../../docs/DLSS5-STATUS.md) para a distinção entre a
integração experimental instalada e os efeitos do jogo de navegador.

A janela instalada inicia no perfil Ultra se a qualidade ainda estiver em
Automática. Em **Pausa → Ajustes**, a circulação em Automática associa o Ultra
ao limite máximo de moradores. A física avançada da cerâmica fica ligada
por padrão. O jogador pode trocar essas duas opções sem reiniciar a partida.
Elas não mudam o comportamento da versão web.

## Comunicação local

O host aceita mensagens apenas da página principal mapeada e impede a
navegação para outra origem na janela. A aplicação não recebe acesso a objetos
do Windows. A janela bloqueia requisições web externas. Links HTTPS de créditos
e da comunidade podem abrir no navegador do sistema por iniciativa do
jogador. O modo foto pode salvar PNGs pelo WebView2.

O endereço virtual usa o fragmento `#nr=auto.shared`. O aplicativo reconhece
apenas três mensagens de abertura. Uma nova navegação encerra a conexão
anterior e libera sua memória.

| Mensagem | Imagem | Bytes RGBA8 por imagem | Duas áreas com vetores e cabeçalhos |
|---|---:|---:|---:|
| `nr:open:720` | 1280 × 720 | 3.686.400 | 14.745.632 |
| `nr:open` | 1920 × 1080 | 8.294.400 | 33.177.632 |
| `nr:open:1440` | 2560 × 1440 | 14.745.600 | 58.982.432 |

O tamanho de cada espaço é 16 + 2 × largura × altura × 4 bytes. Cada espaço começa com 16 bytes de cabeçalho, seguidos
pela imagem de entrada RGBA8 e pelos vetores de movimento RG16F. O script
alterna os espaços ao enviar um pedido, nunca enquanto espera a abertura.
O pedido `nr:3` reinicia o histórico e `nr:2` dá sequência.
Até dois pedidos seguem ao mesmo tempo, um por espaço, e as respostas voltam na
ordem. Um espaço só é reutilizado depois que a janela mostrou a resposta dele.
O ensaio com `--probe` e o arquivo local `checks\prefetch.off` usa apenas
um espaço para medir a referência. A janela do jogador ignora esse arquivo.

A mensagem `nr:done:<ms>` indica conclusão da troca com o processo. Os
primeiros 16 bytes contêm quatro inteiros sem sinal de 32 bits em ordem
little-endian, sendo assinatura `0x4e525831`, índice, estado e duração em
microssegundos. Seguem os bytes RGBA8 da saída. Apenas o estado 1 confirma
a avaliação. A janela descarta respostas com formato ou sequência inválidos.
Falhas levam ao modo nativo. Sair da aplicação ou recarregar a página encerra
o processo que a janela iniciou.

## Ensaio da edição instalada

`Cafarnaum.exe --probe` usa um perfil separado, sem ativar a janela, com o
áudio silenciado e com a redução de frequência em segundo plano desativada.
O teste usa `?debug&probe`. A janela executa um script local de confiança em
`checks\probe.js` após carregar o jogo. Esse arquivo é exclusivo de ensaio.
Mantenha o script e os registros locais fora do Git. O ensaio encerra
automaticamente após 12 minutos se o script não solicitar saída.

O script usa `chrome.webview.postMessage` com strings. O host reconhece os
comandos de ensaio somente em `--probe`.

| Pedido | Resultado em `checks` | Confirmação |
| --- | --- | --- |
| `qa:log:mensagem` | Uma linha em `probe.log` | — |
| `qa:shot:vila` | `vila.png` com a tela do jogo e a interface | `qa:saved:vila` |
| `qa:pair:vila` | `vila-A.rgba`, `vila-B.rgba`, `vila-header.bin` | `qa:paired:vila` |
| `qa:exit` | Fim do ensaio | — |

Use nomes com até 64 letras ASCII, dígitos, hífen ou sublinhado. Aguarde cada
confirmação pelo evento `message` antes da nova captura. O par bruto é da
próxima avaliação confirmada solicitada depois do comando. Cada pixel ocupa
quatro bytes. As linhas vêm de cima para baixo, antes de compor a interface.
A janela de diagnóstico em `--probe` mantém 1920 × 1080. A opção
`--probe-wide` reproduz uma janela de 3440 × 1369. Ambas usam um
perfil isolado. Os pares gravam os pixels do módulo antes da apresentação.
O cabeçalho de 16 bytes pertence àquela mesma saída. O log registra o índice,
o estado e a duração. Descarte as amostras com gravação de arquivos ao medir
desempenho.

### Medir uma cena da Galileia

Use `window.__gta.physics(true)` depois do aquecimento para zerar a amostra. Deixe o jogo avançar durante a medição. Ao terminar cada cena, grave uma única linha no log.

```js
const {awake,sleeping,stepMs,medianMs,p95Ms,samples}=window.__gta.physics()
chrome.webview.postMessage('qa:log:PHYS '+JSON.stringify({name,awake,sleeping,stepMs,medianMs,p95Ms,samples}))
```

O campo `name` identifica a cena do roteiro local, como `cais`, `vila`, `patio` ou `pescador`. O tempo de CPU por passo, em milissegundos, inclui a preparação das cápsulas, o contato, os objetos, a água e o tecido. A janela móvel conserva até 1.200 passos. Os contadores excluem corpos fixos e cinemáticos. O modo de depuração oferece `objects()` para ler os artigos no entorno e `batches()` para comparar volumes de desenho e visibilidade no enquadramento principal. Faça a leitura de geometria fora do trecho cronometrado.

### Comparar o efeito de antecipar a cópia

Por padrão, o jogo antecipa a cópia. Execute o ensaio com a configuração
padrão. Feche o processo e crie o arquivo vazio `checks\prefetch.off` na
instalação de teste. Repita a mesma sonda. Só o modo `--probe` lê esse
marcador ao iniciar. Remova o arquivo após o ensaio para voltar ao padrão.
As duas configurações mantêm o mesmo formato de quadro, a resolução, o
processo neural e a ordem estrita das avaliações.

Na configuração padrão, a área contém dois blocos consecutivos de mesmo tamanho.
A submissão alterna os blocos. A mensagem `nr:preload` apenas reserva o próximo
pacote, sem avaliar a imagem. O comando seguinte `nr:2p` ou `nr:3p` consome
a reserva. Um comando comum substitui a reserva quando a imagem foi descartada.
A memória adicional dos dois blocos em conjunto no host e na janela totaliza
cerca de 32 MiB em Full HD ou 56,25 MiB em 1440p, fora os recursos do renderizador.

Confira `stages.dual` (1 em dois blocos), `stages.preloaded` (1 se a cópia
foi adiantada) e `stages.prefill` (ms de cópia antecipada no JS, já incluídos
em `wait`). Compare a duração total, os tempos por intervalo de quadro e as
trocas de modo. Para testar cadência, use a diferença de `presented` entre amostras, contando
apenas quadros confirmados que o jogo compôs na saída. O contador `index`
identifica a resposta do módulo e pode mudar após uma reinicialização.

### Captura mínima de verificação

Um ensaio reproduzível pode usar o seguinte conteúdo em `checks\probe.js`.
Ele aguarda o carregamento, inicia a visita livre e pede um par quando o
processamento estiver confirmado. Se o modo neural estiver desligado no
perfil de ensaio, a execução registra esse estado e encerra.

```js
(async () => {
  const view = window.chrome.webview;
  const send = message => view.postMessage('qa:' + message);
  const deadline = performance.now() + 180000;
  async function waitFor(test) {
    while (!test()) {
      if (performance.now() > deadline) throw Error('Tempo esgotado');
      await new Promise(resolve => setTimeout(resolve, 100));
    }
  }
  try {
    await waitFor(() => window.__gta?.actions && !document.querySelector('#go').disabled);
    document.querySelector('#visit').click();
    await waitFor(() => {
      const state = window.__gta.neural();
      if (!state || state.failed) throw Error('Módulo indisponível');
      if (!state.enabled) throw Error('Modo neural desligado');
      return state.verified && state.index >= 15;
    });
    let captured = false;
    view.addEventListener('message', e => {
      if (e.data === 'qa:paired:teste') captured = true;
    });
    send('pair:teste');
    await waitFor(() => captured);
    send('log:Par de verificação gravado');
  } catch (error) {
    send('log:' + error);
  } finally {
    send('exit');
  }
})();
```
