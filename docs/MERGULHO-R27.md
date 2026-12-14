# Nadar abaixo da superfície

O mergulho é uma escolha na exploração livre. Na saída de Cafarnaum, entre em **Mapa → Arredores → Fundo de pedra**, siga para o fim do cais, salte e nade cerca de 41 m em direção ao marcador. Na água livre, **Mergulhar** leva para baixo. **Voltar à superfície** sobe no mesmo ponto. As duas ações usam E, a ação principal do controle ou o botão com o nome da ação na tela. O botão de salto dá impulso debaixo d'água. Na superfície, escolha **Voltar ao cais** e use **Subir** junto à borda.

## Condições de jogo

- O marcador sugere uma visita. A ação vale no lago navegável, inclusive fora dessa posição, a partir de 3,1 m de profundidade, com espaço para o corpo girar e emergir. Afaste-se dos cascos, termine a rota de retorno e deixe livres as mãos antes de descer.
- Ao mergulhar, a profundidade acompanha o relevo. O contador mede até o início da subida automática em 28 s de jogo. Também se começa a subir ao chegar perto de um banco raso ou de um obstáculo. Não há afogamento nem perda de vida. Se um casco cobrir o nadador, o controle de direção permanece disponível para sair de baixo. O tempo para no modo foto e nos menus.
- A rota de volta se mantém durante a exploração. A checagem da altura de terraços exclui água profunda. Sem isso, o leito mais de 3 m abaixo do nível de nado fazia a margem deixar de ser oferecida.
- O avanço horizontal, o impulso e o desvio de paredes continuam no controlador de nado. A componente vertical usa aceleração limitada em passos de até 1/120 s, prévia do relevo em uma grade de 25 cm e margem de frenagem. O casco em movimento é consultado separadamente. A câmera troca a linha de água uma vez por passagem e respeita o piso ao girar.
- O som de margem perde agudos sob a água. Há bolhas junto ao rosto, expiração e respiração ao voltar, cardume local e pequenas pedras e plantas. O conjunto de fundo fica oculto em terra. A simulação do cardume é local, sem criar moradores persistentes.
- A luz refratada é uma projeção procedural de ondas própria do jogo. Gere novamente com `node tools/bake-dive-caustics.mjs`. A imagem WebP de 331.030 bytes contém 48 quadros. Se estiver incompleta ou o perfil combinar região, três cascatas de sombra e oclusão indireta com efeitos, o piso usa a fórmula sem textura extra. Isso conserva o orçamento de 16 amostradores do material.

## Como verificar

Use `npm run build`, sirva o diretório compilado em HTTP local e instale o navegador do Playwright em seu ambiente de teste. As verificações leem o estado de depuração e avançam um relógio de teste. Não medem FPS. No exemplo o servidor está na porta 4173.

```sh
node tools/check_dive.mjs --webkit --map --audio --twice --shots=qa/ida
node tools/check_dive.mjs --webkit --desktop --high --quick --orbit --audio
node tools/check_dive.mjs --webkit --quick --auto
node tools/check_dive.mjs --webkit --quick --shelf --z=416
node tools/check_dive.mjs --webkit --quick --missing-light --fast
node tools/check_dive.mjs --webkit --quick --cascades --fast
```

A primeira variante vai do cais ao fundo e volta por comandos de jogo, incluindo duas descidas e a subida do cais. Só as variantes com `--quick` posicionam o jogador de início na água. `--orbit` usa ângulos programados no modo foto. Os testes automatizados em WebKit para Linux não cobrem um iPhone real, GPU RTX, controle físico nem a resposta tátil do aparelho.
