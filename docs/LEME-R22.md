# O leme do pescador

Em **Lago** ou **Explorar a Galileia**, a visita tem **23 embarcações pilotáveis**. Aos [16 barcos dos cinco portos](PORTOS-R21.md) se juntam os sete barcos de trabalho perto de Cafarnaum. O dono continua a bordo. A embarcação de Zebedeu faz parte do episódio e mantém seu roteiro.

## Da água ao comando

1. Abra **Mapa → Barcos → Pescadores**. Selecione um dos tripulantes e marque o rumo pelo botão central. É possível procurar **leme**, o nome do barco ou a palavra **pescador**. As setas mostram outro pescador sem mexer no rumo já marcado.
2. Vá até a popa a nado ou pelo raso. A pessoa tem de estar visível e, para o pedido, a até 4,8 m. Dê um momento para o pescador acabar um gesto ou uma fala. No **Junco**, ajude primeiro a recuperar [o cesto de junco](CESTO-R19.md). Os outros seis admitem um pedido logo na primeira visita.
3. **Cumprimentar** inicia a conversa comum. Para pedir o barco, use **Q** ou **Trocar ação** até ler **Pedir o leme**. Confirme com **E** ou com o botão da ação. O pescador acena e recolhe a linha. Se o barco vinha à deriva, espere que pare.
4. Aproxime-se do meio da lateral, vire para o barco e use **Subir** ou **Espaço**. O personagem põe as mãos na borda e assume o comando. Mova o analógico ou use **WASD**. Experimente saltar no convés. Para entrar na água, use a ação de saída ou salte para a lateral livre.
5. Se sair, o barco espera no lago. Para voltar a bordo, suba de novo pela lateral. Para encerrar, fique na água perto do pescador e use **Q** ou **Trocar ação** até **Devolver o leme**. Confirme. O pescador pode retomar o trabalho onde vocês pararam. A embarcação e o cesto entregue nele acompanham o mesmo casco durante todo o encontro.

| Barco | Como encontrá-lo |
|---|---|
| Junco | Pescador do cesto, junto à praia |
| Brisa, Cedro e Duna | A leste e ao sul do cais, conforme a deriva |
| Lírio, Canela e Orvalho | A oeste do cais, em águas mais abertas |

Os apelidos identificam barcos fictícios no mapa do jogo. A posição do pescador é calculada na popa. O marcador acompanha a deriva, o empréstimo e a parada. Durante o empréstimo, o mapa dá prioridade ao dono do barco atual. O rumo sobre o lago não aciona a caminhada automática.

## Limites desta visita

- Um empréstimo por vez, sem moedas. Não há como levar o barco de outra pessoa enquanto o anterior estiver emprestado. Uma saudação ou um toque repetido não entrega o leme.
- Para evitar que um barco tome o lugar de outro, os corredores de manobra e os lugares usados na recuperação ficam desocupados. Um barco emprestado não ocupa a vaga de uma barca de carga nem comanda a viagem guiada do segundo cais.
- A permissão e a posição em que o barco foi deixado duram uma visita. A recuperação em **Pausa → Jornada → Voltar a lugar seguro** encerra a permissão. O cesto já devolvido continua registrado no perfil. Nada muda nas missões do episódio.
- Na água, o impacto inicial, o retorno à superfície e as braçadas produzem sons distintos. Caminhar no raso ou molhar os pés não dispara a inspiração do mergulho. A orientação do personagem e o lado da braçada contam no som estéreo.

## Como conferir

Sirva o build local em HTTP. Com Playwright e os navegadores disponíveis, o comando abaixo faz o percurso pelo cais, recupera o cesto, recarrega o mesmo perfil de teste e pede o leme do Junco. A câmera usa o diagnóstico para se orientar. O analógico e os comandos são simulados. O roteiro não altera posição, inventário nem progresso para saltar etapas.

```sh
node tools/check_fishing_trip.mjs --url=http://127.0.0.1:4173 --webkit --chart --loan
node tools/check_fishing_trip.mjs --url=http://127.0.0.1:4173 --chart --loan
node tools/check_traversal_controls.mjs --webkit
node --test test/fisher-loan*.test.ts test/fisher-markers.test.ts test/town-audio.test.ts
```

A suíte de simulação compara a posição de cada tripulante ao ponto de interesse e ao casco antes e depois da troca. A passagem pelo mapa não cria personagens extras. As verificações de navegador usam motores de computador e dimensões simuladas de celular. Um teste no iPhone físico e um teste do executável na placa de vídeo precisam de registros próprios.
