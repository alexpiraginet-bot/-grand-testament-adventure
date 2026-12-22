# Um assobio na praça

## Encontre o jumento

Em **Explorar a Galileia**, abra **Mapa → Arredores** e procure **montaria**. Marque **Montar jumento** e selecione **Seguir**. A marca serve para localizar o animal. Você decide o que fazer ao chegar.

1. Chegue perto, de mãos livres, com os pés no chão. Escolha **Fazer carinho** usando **Q** ou **Trocar ação**. Confirme com **E** ou com o botão da ação.
2. O personagem dá a volta até o pescoço. Aguarde o gesto terminar. Para soltar, ande, salte ou escolha **Cancelar carinho**. Se mudar de ideia antes de concluir, o animal ainda não aprendeu o chamado.
3. Afaste-se uns cinco metros pela rua. Pare e escolha **Assobiar para o jumento**. Se houver alguém por perto, use **Trocar ação** para alternar entre conversar, dar passagem e chamar.
4. Espere o animal vir andando. Você também pode continuar a pé, virar a câmera ou usar **Parar de chamar**. Se a rua fechar, procure outro trecho livre.
5. Quando ele chegar, aproxime-se pela lateral para oferecer água, conduzi-lo ou subir na sela. Veja [o guia da montaria](MONTARIA-R32.md).

Passar a pé também funciona. As galinhas tendem a abrir caminho para quem vem andando depressa. Ao se aproximar devagar, ainda é possível oferecer grãos. O jumento mantém a posição para quem vai cuidar dele. O personagem desvia o suficiente para passar quando há espaço. Solte o direcional para parar.

## O que acontece na simulação

- A aproximação percorre o pátio com o mesmo controlador de aceleração, piso e colisão da caminhada. A verificação considera pedestres, caixas, troncos, animais, portas, desníveis e a orientação do jumento. Se o espaço mudar durante o trajeto, a aproximação pode ser interrompida. O personagem não muda de posição por corte.
- A colisão do animal acompanha a escala, a inclinação e o lado do focinho. O salto calcula o espaço necessário para a aterrissagem. O caminho de um salto alto e livre sobre uma galinha pode continuar reto. A perna não atravessa o chão para ganhar altura.
- O carinho dura 3,6 segundos depois da aproximação. O alvo da mão vem de pontos da superfície animada do pescoço. O braço, os dedos, o olhar, a manga e a orelha acompanham o contato. O braço relaxa ao interromper o gesto, com uma breve limitação de giro. A velocidade e a direção solicitadas pelo jogador ficam livres imediatamente.
- O enquadramento leva em conta os dois rostos, a palma, o piso, as árvores e as paredes. Respeita a câmera manual e as opções de movimento reduzido. O som do assobio e o da fricção são sintetizados no próprio dispositivo. Os avisos em português funcionam também no mudo.
- O chamado depende daquele indivíduo e vale no trecho carregado da visita atual. O alcance inicial é de 2,55 a 15 metros. O animal pode procurar um desvio e esperar. Se o jogador se afastar demais ou o trajeto continuar impedido, o chamado termina. Nenhum ponto da campanha, compra ou arquivo de progresso é necessário. A interação também não grava o vínculo no perfil.
- Continuam valendo as verificações de espaço para subir e descer da montaria. Uma rua ocupada, uma escada ou uma encosta podem exigir que a pessoa mude de posição. Em um cancelamento com passos laterais, a barra do tecido ou a sandália ainda pode tocar visualmente o casco por instantes.

## Como conferir

Use uma cópia local de uma compilação de teste. O roteiro por mapa sai da praça de Cafarnaum, percorre o caminho até o jumento e usa os comandos da tela. Os cenários laterais preparam apenas o ponto de partida. Todos os testes de navegador abaixo usam uma sessão descartável.

```sh
npm run typecheck
node --test test/donkey-*.test.ts test/animal-*.test.ts test/pat-*.test.ts test/fauna-*.test.ts test/riding*.test.ts
node tools/check_donkey_bond.mjs --url=http://127.0.0.1:4272 --webkit --map --call --ride --dt=.098
node tools/check_donkey_bond.mjs --url=http://127.0.0.1:4272 --webkit --desktop --left --cancel --manual
node tools/check_donkey_bond.mjs --url=http://127.0.0.1:4272 --webkit --brush
node tools/check_riding.mjs --url=http://127.0.0.1:4272 --webkit --map
node tools/check_well_walk.mjs --url=http://127.0.0.1:4272 --webkit --map --wait --dt=.103 --voiced --clear
```

O registro do ensaio distingue o tempo simulado da taxa de quadros da máquina. A versão WebKit do Linux, mesmo em tela estreita e com eventos de toque, não confirma desempenho, áudio ou estabilidade de um iPhone real.
