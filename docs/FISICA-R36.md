# Física em Cafarnaum · R36

## Para jogar

| Lugar | Experimente | O que observar |
| --- | --- | --- |
| Primeiro cais | Ande e depois corra contra um cesto. | A intensidade e a altura do contato mudam o deslizamento e o tombo. |
| Ponta do cais | Pegue uma pedra. De frente para o lago, segure a ação até ler **Solte para lançar**. | Um lançamento rasante pode quicar e deixar anéis. A pedra afunda. Um cesto de junco flutua. |
| Feira | Aproxime-se de um banco, de uma banca de pães e de um jarro no pátio. | O banco e o jarro podem se deslocar. A banca e a ânfora cheia balançam sobre a base. |
| Caminho da praia | Na jornada, depois da chamada de Simão, caminhe em direção a ele. | Se o caminho ao lado estiver livre, ele cede a passagem e retoma a caminhada. As falas de convivência aparecem como **Narrativa do jogo**. |
| Barco | Longe da amarra, alterne para **Andar no convés**. Cruze de um bordo para o outro. | O peso muda a inclinação. Ao saltar por um lado livre, o casco recua. |
| Cavalete de pesca | Encoste na rede e dê um passo para trás. | A rede cede, recupera a tensão e volta a acompanhar o vento. |
| Entrada de uma casa | Atravesse os degraus andando e depois correndo. | Na corrida, o personagem pode perder parte de uma passada. É possível mudar de direção ou saltar durante a recuperação. |

**E** executa a ação destacada. **Q** muda de alvo ou de ação. No celular, use a mão e a troca de ação. Para pousar, dê um toque curto. Para lançar, segure por 0,38 s de jogo e solte. Também é possível escolher **Arremessar**. A pausa cancela o gesto em andamento.

## Alcance da simulação

- O jogo carrega Rapier ao começar a jogar. A Galileia e o Templo usam o mesmo módulo WebAssembly, cada um com seu próprio mundo. O passo da Galileia é de 1/120 s.
- Objetos soltos entram na simulação a 12 m. A passagem para estático acontece depois de 20 m. Um arremesso visível termina antes da suspensão. Em uma viagem distante, preservamos pose e velocidade para a retomada. O limite de objetos dinâmicos acordados é 96 no PC e 32 no perfil móvel.
- A tabela em `src/physics/materials.ts` define massa, atrito, restituição e densidade efetiva. A ação das mãos aceita artigos físicos soltos de até 5 kg. A bandeja e seu conteúdo formam uma peça. Afastar um artigo da banca preserva o registro de compra e venda.
- Cestos, bancos, jarros de pátio, rolos, pedras selecionadas e mercadorias são peças interativas. Construções, objetos decorativos incorporados às malhas e árvores permanecem no cenário. A oficina conserva seu sistema de peças e fragmentos. A posição dos objetos soltos vale durante a visita e não integra o arquivo de progresso.
- Pessoas e animais terrestres próximos têm cápsulas cinemáticas. O movimento dos personagens continua sob o controle da navegação. A resposta ao contato preserva todos em pé, inclusive quando um objeto lançado encontra a cápsula. A galinha se afasta ao cruzar o caminho. O jumento livre pode ceder a passagem a quem vem correndo. Ao se aproximar a pé, você ainda consegue chegar ao lado da sela.
- O casco responde à carga e ao contato com o cais e outros barcos. As rotas guiadas, as amarras e os corredores de entrada continuam valendo. A área livre do convés é delimitada pelas travessas e bordas.
- Os panos e cordas próximos usam uma malha massa-mola de uma camada, com até 12 painéis no PC e 6 no perfil móvel. As velas e o veleiro consultam o mesmo vento. À distância ficam as representações simplificadas.
- Os mapas de Jerusalém e da Galileia permanecem separados. O retorno pelo portão leste e os episódios mantêm seus próprios pontos de entrada.

## Verificação

`npm run build` valida os catálogos, o TypeScript, os testes sem tela e os três pacotes de produção. Para repetir o núcleo da física com Node 24, execute `node --test test/galilee-physics.test.ts test/galilee-placement.test.ts test/galilee-handling.test.ts test/boat-contact.test.ts test/companions.test.ts test/fabric.test.ts test/traversal.test.ts`.

O [ensaio do Windows](../tools/windows/README.md) usa um perfil de diagnóstico. A janela de jogo mantém o som silenciado durante o ensaio. Evite comparar o desempenho com e sem gravação de vídeo. Os contadores de física medem o trabalho de CPU por passo. O tempo de um quadro inclui ainda a animação, o desenho do cenário e os efeitos.
