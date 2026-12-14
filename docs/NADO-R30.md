# Entre duas águas

Em **Explorar a Galileia**, siga o ponto de mergulho de Cafarnaum, saia do cais e nade para uma região livre com mais de 3,1 m de água. Use **Mergulhar**. Sem tocar nas setas, o personagem acompanha o fundo como antes. Para observar os peixes de cima, suba um pouco e solte. Continue nadando e orientando a câmera com as duas mãos livres de outros comandos. A profundidade atual e o tempo para a subida aparecem no alto à esquerda.

| Comando | Teclado | Toque | Controle padrão |
| --- | --- | --- | --- |
| Ganhar altura | Z | ↑ | Gatilho esquerdo |
| Descer | X | ↓ | Gatilho direito |
| Fixar a profundidade ou seguir o fundo | C | Fixar ou Auto | Clique no analógico esquerdo em repouso |
| Nadar com impulso | Espaço | Impulso | B |
| Mergulhar ou voltar ao ar | E | Botão de ação | A |
| Alternar ações próximas | Q | Trocar ação | X |

- Um toque breve desloca a altura um pouco, mesmo entre quadros lentos. Segure para continuar. Ao soltar, o corpo desacelera e permanece na altura escolhida, com oscilação de poucos centímetros. Se precisar sair já, escolha **Voltar à superfície**.
- Uma elevação do leito limita a descida e permite nadar sobre o relevo. A profundidade exibida inclui o afastamento do rosto em relação ao plano de flutuação. O ajuste vai de cerca de 1,1 a 6,8 m em água livre e profunda. Em um local mais raso o intervalo é menor.
- A subida automática começa aos 28 s ou antes, ao se aproximar de uma área rasa ou de um obstáculo. A saída espera por uma coluna livre acima do personagem. Afaste-se do casco se necessário. Ao inspecionar a âncora de [Dois fios de anil](ANIL-R28.md), a aproximação retoma a altura automática. O próximo mergulho sempre começa nesse modo.
- A barra desaparece durante a subida, a inspeção e o modo foto. Ao trocar de aba ou de painel, os comandos pendentes são descartados. Enquanto estiver aberta a comparação do perfil experimental, os gatilhos ajustam a divisão da imagem.
- O tecido da coxa acompanha a perna. A palma varre a água sem sair durante a fase estável do nado. A câmera em pé preserva espaço para uma braçada lateral. O brilho da superfície é uma aproximação por sombreamento, com reflexão interna e uma janela de luz refratada.

## Como repetir

Use o ZIP Web em um servidor local ou execute `npm run build` e sirva `dist` por HTTP. Com Playwright e navegadores disponíveis, use os comandos abaixo. O controle virtual e as medidas de enquadramento são verificações de laboratório.

```sh
node --test test/dive*.test.ts test/free-dive*.test.ts test/wet-cloth.test.ts
node tools/check_traversal_controls.mjs
node tools/check_traversal_controls.mjs --webkit
node tools/check_gamepad.mjs
node tools/check_depth.mjs --url=http://127.0.0.1:4173 --webkit --high --time --turn --shots=provas/perto
node tools/check_depth.mjs --url=http://127.0.0.1:4173 --webkit --deep --desktop --turn --shots=provas/longe
node tools/check_depth.mjs --url=http://127.0.0.1:4173 --webkit --deep --reduced --turn
node tools/check_anchor.mjs --url=http://127.0.0.1:4173 --webkit --map --ask --post --break --brush --reload --dt=.23
```

O ensaio de profundidade posiciona o nadador uma vez no começo. A partir dali usa as ações do jogo. O relógio avança por quadros controlados. Toques breves passam pelo navegador. A combinação de dois dedos usa eventos sintéticos. O giro de inspeção orienta a câmera por depuração. A projeção verifica todos os vértices deformados da malha nas poses amostradas. Isso detecta cortes de quadro, mas não detecta oclusão de partes do corpo por elementos do cenário. O roteiro da âncora começa no cais. Estes testes não medem FPS nem substituem um teste no iPhone físico ou na RTX.
