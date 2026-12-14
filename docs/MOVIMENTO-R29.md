# Ruas de Cafarnaum

## Da padaria até a lamparina

Entre em **Explorar a Galileia**. Abra **Mapa → Arredores** e busque **Casa 43**. Selecione a entrada para revelar a planta e depois **Seguir**. O personagem chega a pé, para no lado de fora, vira para a puxadeira e deixa a decisão de abrir com você. E ou o botão de ação abre a porta. Q ou **Trocar ação** alterna entre opções próximas. Marque **Lamparina · Casa 43** e siga de novo para entrar. Use a luz. Experimente a Casa 103 para percorrer as vielas.

- Digitar **43** ou **Entrada da Casa 43** encontra a mesma soleira. A escada de uma cobertura acessível continua com uma entrada própria na busca. Use **Terraços** para vê-las.
- **Forno**, **esteira**, **moinho**, **cesto**, **jarro** e **lamparina** sugerem o mais próximo em linha reta. Com o número, como em **Moinho da Casa 43**, a busca considera só aquela casa. O jogo consulta as peças da planta. Uma peça inexistente não é substituída.
- Digitar não muda o destino. No teclado, Enter na busca dá foco à sugestão e um segundo Enter abre a planta. No toque, selecione a sugestão. O guia atravessa apenas caminhos livres. Se for preciso abrir ou fechar, ele para e espera uma ação. Mover o direcional assume o controle.
- Em alguns pátios pequenos, uma porta aberta separa o fundo da casa da saída. O guia agora procura o puxador atrás da folha, mostra **Feche a porta** e volta a calcular o trajeto a partir da nova posição. É possível passar para o lado livre, reabrir e sair.
- No modo automático, a câmera acompanha a chegada pela rua. Ao entrar, mantém a direção do caminho e tenta ver por um dos lados da folha se a câmera encolher demais. A ajuda de enquadramento é desativada em movimento reduzido e na câmera manual. Não move o personagem nem altera o eixo do direcional.

## Movimento e convivência

A colisão horizontal resolve a posição dos pés antes do avanço vertical. Um pequeno acréscimo de altura do chão, ao sair e ao voltar de um salto, podia acionar o desvio lateral de paredes. Durante o voo, a nova tolerância acompanha apenas a superfície do terreno até 60% de inclinação e até 2,6 cm por subpasso. A tolerância dos pés sobre objetos sólidos não aumentou. Uma subida que intercepta o arco do salto não transforma velocidade para cima em impacto de queda. Sob vigas, a cabeça continua respeitando a madeira.

Um pedestre pode dar um passo curto de costas ou de lado, virar o olhar gradualmente e responder ao pedido de passagem ou às desculpas. Não há dano ou queda do pedestre. A velocidade de contato considera a direção em que a pessoa se desloca, inclusive quando está recuando. Em fila, o guia pode regressar ao caminho antes do segundo pedestre. Se a passagem continuar ocupada, tenta um arco mais aberto com o mesmo limite de 180 avaliações e os mesmos testes de colisão. Um destino ocupado exige esperar ou voltar ao controle manual.

## Como reproduzir

Com o jogo compilado e servido em HTTP local, informe o endereço com `--url=http://127.0.0.1:4173`. Use Playwright com um perfil descartável. Os testes usam relógio controlado. O teste de salto define uma única posição inicial na rua. As visitas às casas partem da praça e usam os comandos normais do jogo desde o início.

```sh
node tools/check_uphill.mjs --webkit --shots=qa/ladeira
node tools/check_home_walk.mjs --webkit --home=43 --shots=qa/casa-43
node tools/check_home_walk.mjs --webkit --desktop --home=103 --dt=.221 --shots=qa/casa-103
node tools/check_street_passage.mjs --webkit --bump --shots=qa/esbarrao
node tools/check_street_passage.mjs --webkit --shots=qa/passagem
node tools/validate_journey.ts --full
```

O roteiro de salto aceita `--old` para registrar uma referência sem exigir o novo alcance. As comparações de física usam a mesma corrida, direção e rua. Nenhum desses relógios mede FPS. O WebKit de Linux não reproduz a memória, a GPU, o teclado virtual ou as interrupções de um iPhone físico.
