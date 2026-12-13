# Acesso às casas da Galileia R17

A simulação percorreu a entrada das **1.679 casas**. Em cada uma, o personagem encontrou a porta fechada, abriu a folha, entrou, saiu, fechou e confirmou que a porta voltou a bloquear a passagem. As 129 portas inicialmente abertas foram fechadas antes do primeiro teste de colisão.

| Cidade | Casas | Entradas e saídas bem-sucedidas por execução |
| --- | ---: | ---: |
| Cafarnaum | 434 | 434 |
| Tibérias | 378 | 378 |
| Magdala | 252 | 252 |
| Betsaida | 221 | 221 |
| Corazim | 214 | 214 |
| Genesaré | 180 | 180 |
| **Total** | **1.679** | **1.679** |

## Como repetir

Use Node 24 com as dependências do projeto instaladas. Na raiz do repositório, execute a caminhada a 30 Hz ou a corrida a 60 Hz com um registro por casa.

```sh
node tools/validate_doors.ts
node tools/validate_doors.ts --run --fps=60 --details
```

O comando imprime um resumo JSON por execução. A opção `--details` inclui uma linha JSON para cada casa, com cidade, posição inicial, movimentos e resultado. Quando há falhas, o programa indica a fase da tentativa e a posição do personagem antes de encerrar com código de erro.

Para repetir os 14 perfis no Bash, combine caminhada e corrida em cada intervalo.

```bash
for hz in 10 15 20 24 30 60 120
do
  node tools/validate_doors.ts --fps="$hz" || exit 1
  node tools/validate_doors.ts --fps="$hz" --run || exit 1
done
```

## O que a prova mede

Cada tentativa começa a 45 cm do primeiro degrau. O personagem avança pelo centro da escada. A partir dessa posição, todo deslocamento passa por `VillagePhysics.move`, inclusive as tentativas de avançar contra a porta fechada. O teste confirma o contato com a folha para distinguir o bloqueio da porta de uma colisão com outro objeto.

O jogador precisa estar ao alcance da ação oferecida por `Household.targets`. As funções `candidates` e `receiver` confirmam a seleção. O script aciona `Household.use` e acompanha a rotação completa pelo relógio da simulação. Depois de entrar 1,10 m a partir da fachada, o jogador precisa estar no piso da casa correta, identificada por `VillagePhysics.at`. Na saída, deve voltar ao espaço exterior e conseguir fechar a porta. A última etapa verifica o bloqueio e o retorno ao ponto de partida.

A matriz cobre caminhada a 2,5 m/s e corrida a 5,2 m/s. As frequências representam passos de física na CPU. O jogo limita o passo normal a 0,05 s. Os perfis de 10 e 15 Hz exercitam o motor com intervalos maiores para testar a subdivisão dos movimentos. Nessa versão, as 14 execuções somaram **23.506 ciclos completos, 47.012 bloqueios e 48.818 giros de porta**, sem falhas. São as mesmas casas testadas sob condições diferentes.

Os colisores estáticos, as oficinas, a vegetação e o relevo vêm da montagem compartilhada com `tools/validate_journey.ts`. A prova isola cada entrada. Ficam fora da medição o trajeto desde a praça, o trânsito de pessoas, a exploração dos demais cômodos, a renderização e o desempenho gráfico.
