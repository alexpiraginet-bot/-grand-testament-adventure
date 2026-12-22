# DLSS 5 na edição instalada

## Host direto e módulo 310.9.16, 22/12/2026

O host antigo, feito para vídeo, passava cada quadro por um DLAA e um ReShade
escondidos. `tools/windows/neural/host.cpp` chama o módulo 310.9.16 assinado
pela NVIDIA diretamente, com o modelo B. RTX 5060 Ti, driver 621.47, no cais,
câmera parada, simulação ativa, Ultra e Master, janela de 1920 × 1080:

| Imagem 3D | Motor antigo, isolado | Host direto, isolado | No jogo, neural |
|---|---:|---:|---:|
| 1280 × 720 | 10,7 ms | 3,9 ms | 65 a 70 FPS |
| 1920 × 1080 | 21,8 ms | 7,5 ms | 50 a 53 FPS |
| 2560 × 1440 | 38,5 ms | 10,6 ms | 38 a 40 FPS |

"No jogo" conta quadros neurais apresentados em janelas de 3,5 s, com o processo em
prioridade alta para imitar a janela em foco. Faltam caminhada, vila cheia e uma
sessão longa. Até quatro quadros seguem ao mesmo tempo, o que acrescenta atraso
entre o comando e a imagem, ainda não medido. Com o neural ligado, a sombra do sol
e o reflexo do lago são redesenhados em quadros alternados.
O módulo não é distribuído neste repositório.

# Histórico: DLSS 5 Generic

## Ensaio local de 13/12/2026

O jogo processou e exibiu quadros com **DLSS 5 Generic**, uma integração local
experimental e não oficial, em uma RTX 5060 Ti de 16 GB com driver 616.92.
O módulo privado registrou `DLSSNR 310.8.0` em D3D12, `NGX 1` e `NR18 True`
após a avaliação do recurso 18. A entrada e a saída têm a mesma resolução
(DLAA 1×). O ensaio dispensa geração de quadros e aumento de resolução.
Esses resultados valem para a configuração testada. Não há certificação
da NVIDIA ou distribuição de SDK, pesos ou executáveis neurais neste repositório.

Na [janela instalada para Windows](../tools/windows/README.md), use **Pausa → Ajustes → DLSS 5**
ou **F8**. Aguarde **Ativo · NR confirmado**. Com **F9**, arraste o divisor para
comparar a entrada à esquerda e a saída à direita do mesmo quadro, antes da
interface. A [ponte local](../tools/windows/LocalFrames.cs) confere os dois
arquivos privados por SHA-256. O [jogo](../src/neural-display.ts) envia cor e
vetores de movimento, verifica o cabeçalho, a sequência e o estado 1 da
resposta e volta à imagem nativa em caso de falha. O site público continua
com o renderizador do navegador.

### Cafarnaum R16

Teste com WebGPU, WebView2 158.0.4370.61, circulação Ultra e 1.193 pessoas
cadastradas. Os nove pares de rua, vila e porto tiveram estado 1 nas três
resoluções. A janela de ensaio media 1.920 × 1.080. A tabela usa a resolução
da imagem 3D antes do ajuste à janela.

| Imagem 3D | Cena fixa, nativo | Cena fixa, neural | Caminhada, nativo | Caminhada, neural |
|---|---:|---:|---:|---:|
| 2560 × 1440 | 84,87 FPS | 14,44 FPS | 61,30 FPS | 13,78 FPS |
| 1920 × 1080 | 81,89 FPS | 23,27 FPS | 61,10 FPS | 22,28 FPS |
| 1280 × 720 | 76,99 FPS | 37,68 FPS | 59,49 FPS | 31,04 FPS |

Para cada resolução e modo, foram 120 intervalos por cena fixa, após
aquecimento, e duas caminhadas de cerca de 2,86 s no cais com a simulação
ativa e teclado simulado. O cálculo divide a contagem pelo tempo total.
O modo nativo conta chamadas de `requestAnimationFrame`. O modo neural conta
apenas avanços de `presented`, quando o jogo compõe um quadro confirmado.
São medidas da aplicação. O tempo do módulo em **Ajustes** cobre só parte
desse percurso. O registro privado completo tem SHA-256
`48959483d4527759d32488b868632c8d016c29d03fd8f10efe472f11963e9d38`.

### Galileia R17

A revisão `7f431fa` percorreu as três resoluções na mesma janela de 1920 × 1080
com WebGPU, simulação Ultra e 5.824 pessoas cadastradas. O teste controlado
usou rua, vila, praça de Tibérias e porto. Para cada modo e resolução, são
480 intervalos com a câmera parada (120 em cada cena) e duas caminhadas no
cais. Usamos a contagem dividida pelo tempo total, como no ensaio R16.

| Imagem 3D | Cena fixa, nativo | Cena fixa, neural | Caminhada, nativo | Caminhada, neural |
|---|---:|---:|---:|---:|
| 2560 × 1440 | 62,95 FPS | 14,34 FPS | 43,46 FPS | 13,02 FPS |
| 1920 × 1080 | 58,30 FPS | 23,05 FPS | 44,25 FPS | 20,90 FPS |
| 1280 × 720 | 58,93 FPS | 33,04 FPS | 46,57 FPS | 25,65 FPS |

Os 12 pares de imagem tiveram estado 1. Em todos eles, as dimensões de
entrada e saída coincidem. O verificador do transporte encontrou zero
diferenças na amostra de cores e vetores de movimento nas três resoluções.
Na praça de Tibérias em 1440p, foram 59,72 FPS em nativo e 14,65 FPS em
neural. O jogo tinha 240 pessoas em simulação, 99 no enquadramento e 43
a até 15 metros. Os grupos podem se sobrepor. O modo leve do navegador
tem limite local de 40 com a densidade automática.

O ensaio anterior, com a câmera em movimento pelo terreno, mede outro
percurso. Na janela de captura em 1920 × 1080, o jogo registrou 3.483 moradores,
2.341 viajantes e limite de 240 pessoas ativas. Em uma corrida de 41,04 m
pela antiga borda norte de Cafarnaum, foram 180 quadros confirmados em 7,89 s
(22,81 FPS). O clipe central contém 133 pares de entrada e saída. Em outro
ensaio, o piloto saiu de Cafarnaum e o jogador desembarcou no porto de
Betsaida. O quadro 6.347 confirmou estado 1 após o desembarque. O teste
posicionou o jogador no começo de cada percurso e deixou a simulação
conduzir a travessia. Essas amostras são locais e curtas. A taxa do vídeo
editado pode incluir repetições de quadros.

## Histórico dos ensaios de novembro

As observações abaixo descrevem o estado das versões anteriores à integração local.

### Atualização de 13/11/2026

A existência do DLSS 5 foi novamente confirmada na [página oficial da NVIDIA](https://www.nvidia.com/en-eu/geforce/news/dlss-5-3d-guided-neural-rendering/).
A tecnologia usa dados do motor para reconstrução neural temporalmente estável;
gerar uma imagem estática não é executar essa integração no jogo.

Por pedido de Alex, foi criada uma imagem aspiracional com `image_gen`, baseada
na captura real R6 do convite. Ela mostra a direção desejada de materiais, luz,
água e personagens, com o rótulo **CONCEITO VISUAL • META DE QUALIDADE**.
Não altera o jogo, não é resultado DLSS e não é uma peça oficial NVIDIA.
O enquadramento é aproximado, não uma comparação pixel a pixel.

Fonte privada da série: `Serie-Reels-R1/Fontes-R6/Conceito-Convite-R1/` no acervo
de vídeos. SHA-256 da imagem: `EBEB0DD9D579A0886A9244F2358A38805E1C245574905BA6661DEE50DC9C016B`.
A montagem solicitada alterna 3–5 segundos de gameplay real, congelamento e
conceito identificado. FPS do gameplay não deve acompanhar a imagem gerada.

### Teste experimental de 12/11/2026

O pedido era qualidade gráfica máxima com a RTX 5060 Ti. Em 12/11 o projeto
ainda não tinha um resultado DLSS 5 ON comprovado.

O Codex executou a demo experimental pública
https://dlss5-webgpu.dlss5-webgpu-standalone.workers.dev/ no Chrome 156, com adaptador
WebGPU NVIDIA/Blackwell e RTX 5060 Ti (16 GB, driver 616.92). A cena padrão falhou
ao buscar `view.json` no servidor de recursos do autor (HTTP 401). A importação do
nosso GLB falhou ao carregar `studio_small_08_1k.hdr`: **Unable to load Neutral
studio · soft**. O indicador permaneceu **DLSS 5 OFF**.

Captura e relatório locais: `assets-src/tripo-r1/qa/dlss5-experiment/`. Não há FPS de
inferência, ganho de qualidade ou comparação ON/OFF medidos. O teste do herói no
viewer Three.js foi separado e funcionou, mas não usa DLSS.

O código experimental inspecionado foi
https://github.com/maanHimself/OpenDLSS-NR, commit
`9d08f4184bbcb9d858e2fb7a7834ec0837a9d2f1`. A licença MIT do código não concede os
direitos de pesos/software da NVIDIA, conforme o NOTICE do repositório.

Em 09/11/2026, a NVIDIA informou no fórum que o SDK de Neural Rendering DLSS 5
ainda estava restrito a parceiros, sem preview público:
https://forums.developer.nvidia.com/t/official-dlss-5-neural-rendering-plugin-access-for-unreal-engine-5-8-2/382731/11

Para continuar, obter acesso legítimo aos recursos/SDK necessários e validar uma
cena local. Não alterar drivers, baixar pesos não autorizados ou chamar DLSS 2/4
de DLSS 5. O caminho experimental WebGPU e o caminho nativo são trabalhos distintos.
