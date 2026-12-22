# Caminhada acelerada na Galileia

Em **Explorar a Galileia**, marque um destino no mapa e escolha **Seguir**.
O personagem começa no ritmo habitual. Durante um percurso de mais de 200 m,
use **T**, toque em **4×** ou pressione **L3** com o analógico centralizado.
Repita o comando para voltar ao ritmo normal. Mova o personagem para
assumir a direção.

O indicador mostra a distância pelo caminho e o tempo estimado até o destino.
O cálculo considera as curvas e a aproximação final. Quando alguém ocupa
a passagem, o personagem procura um desvio curto e volta à mesma estrada.
Se o caminho continuar fechado, pode esperar até 6 s por um pedestre.
Um obstáculo fixo sem pedestres por perto interrompe a caminhada após cerca
de 1,6 s. Nesse caso, contorne o obstáculo ou trace a rota novamente.
A próxima caminhada começa a 1×.

## Ritmo, curvas e colisão

- Em terreno livre, o ritmo aumenta gradualmente até 4× ao longo de 24 m.
  Curvas fechadas reduzem o ritmo. O personagem passa a 1× nas viradas de
  90 graus ou mais. Em curvas sucessivas ele pode ficar abaixo de 4× por
  todo o trecho.
- A desaceleração final começa até 24 m antes dos últimos 90 m. Esses 90 m
  são percorridos a 1×, dando tempo para reconhecer a banca ou procurar a
  entrada de uma casa. O botão desaparece nessa aproximação.
- Cada avanço passa pelo mesmo controlador de colisão da caminhada manual.
  Mesmo a 4×, cada subpasso do personagem respeita a distância permitida em
  um quadro a 1×. O controlador também faz suas próprias subdivisões. Uma
  colisão que desvia o jogador interrompe o avanço restante daquele quadro.
  O [planejador local](../src/galilee-passing.ts) usa o controlador para
  testar alternativas antes de mudar o caminho. Esses testes deixam o
  personagem onde ele está.
- A estimativa usa o tempo de simulação e a distância ainda por percorrer.
  A pausa e o tempo perdido contra obstáculos não se acumulam para o
  próximo movimento. O limite de tempo por quadro pode alongar a viagem
  em aparelhos lentos. O piloto do barco tem um controle de ritmo próprio.

## Ensaio com moradores e viajantes

Com Node 24 e as dependências do projeto instaladas, execute na raiz do
repositório um dos comandos abaixo.

```bash
node tools/validate_journey.ts --short
node tools/validate_journey.ts --full --pace=both
node tools/validate_journey.ts --full --pace=4 --wait=3.85
```

O [ensaio](../tools/validate_journey.ts) inicia uma visita em memória
e confere as seis retiradas, as seis entregas, o saldo e o início da segunda
volta da [jornada](JORNADA.md). A simulação de CPU avança 1/30 de segundo
por vez. Usa o perfil de população **Máxima**, as rotinas de moradores,
viajantes e animais, o relevo regional, a vegetação e os obstáculos das
casas, bancas, mesas e portos. O teste usa as dimensões cadastradas do
muro e aproxima a posição da câmera para os pedestres. Não mede o desempenho
gráfico, a entrada de comandos ou a taxa de quadros do jogo instalado.

- **--short** é o modo padrão. Testa cerca de 160 m de saída e 160 m de
  chegada por estrada longa, além dos trajetos dentro das praças. Reposiciona
  o personagem entre essas duas amostras e contabiliza cada trecho omitido.
- **--full** acompanha todos os metros sem reposicionar o personagem.
  Também confere a separação entre o personagem e os pedestres ao fim de
  cada quadro de simulação.
- **--pace=both** testa primeiro 1× e depois 4×, com uma nova população a
  cada volta. Use **--pace=1** ou **--pace=4** para escolher só um ritmo.
- **--wait** varia a demora entre ações de 0 a 60 segundos. O padrão é
  0,67 s, arredondado para o quadro mais próximo. A partida tem uma espera
  fixa de aproximadamente 0,85 s. Mudar a demora altera os encontros.

Cada linha da saída é um objeto JSON. Os números de cada entrega são
acumulados. Uma interrupção encerra o comando com código diferente de zero.
Quando o controlador para antes do destino, o relatório identifica a etapa,
as coordenadas e os pedestres próximos. Uma volta completa bem-sucedida
registra `status: "ok"`, `completed: 6` e `skippedRoadSections: 0`.

Em uma execução completa com o intervalo padrão, a distância planejada foi
54.647,79 m. Os desvios alteraram a distância efetivamente percorrida e o
tempo de deslocamento. A população chegou a 240 pessoas ativas nos dois
ritmos. A menor distância medida entre os centros do personagem e de um
pedestre foi 0,5953 m. O limite de colisão é 0,595 m.

| Ritmo solicitado | Distância percorrida | Desvios | Tempo nos percursos | Tempo da simulação com paradas |
| --- | ---: | ---: | ---: | ---: |
| 1× | 54.648,56 m | 5 | 2 h 55 min 13 s | 2 h 55 min 21 s |
| 4× | 54.650,66 m | 13 | 45 min 47 s | 45 min 55 s |

## Ensaio de deslocamento com obstáculos fixos

No teste complementar da [primeira volta](JORNADA.md), a simulação percorreu
os caminhos das seis entregas, incluindo as retiradas, sem reposicionar o
personagem. A cada início de percurso, o teste solicitou a aceleração assim
que a rota ficou disponível. Os trechos curtos mantiveram o ritmo normal.

| Percurso | Distância | Previsão a 1× | Simulação com 4× solicitado |
| --- | ---: | ---: | ---: |
| Banca de Cafarnaum até a entrega em Corazim | 3.710,81 m | 11 min 54 s | 3 min 13 s |
| Primeira volta completa, a pé | 54.647,79 m | 2 h 55 min 09 s | 45 min 29 s |

O ensaio usou a velocidade de base de 5,2 m/s e alternou intervalos de
1/60, 1/32, 1/20 e 1/25 de segundo. Foram 79.142 quadros de simulação e
306.817 chamadas ao controlador de colisão. O ensaio incluiu obstáculos
estáticos, sem pedestres móveis, desenho de quadros ou intervenção de uma
pessoa. O tempo de simulação do percurso é independente do tempo gasto
para executar o teste na CPU.

## Verificação

```bash
node --test test/galilee-cruise.test.ts test/galilee-passing.test.ts test/galilee-journey.test.ts
npm run typecheck
```

Os testes de caminhada cobrem o percurso de Corazim a Tibérias com
intervalos variáveis, viradas sucessivas, uma parede fina e uma passagem
temporariamente bloqueada. Os testes da jornada verificam separadamente
as entregas e as travessias. Para repetir o ensaio complementar, no teste
da primeira volta em [galilee-journey.test.ts](../test/galilee-journey.test.ts)
chame `actor.togglePace()` imediatamente após `actor.start(...)` e some os
intervalos enviados a `actor.step(...)` em cada trecho.

Em [RoadCruise](../src/galilee-cruise.ts), `eligible` indica se o comando
está disponível, `accelerated` registra o pedido, `pace` informa o fator
instantâneo e `etaSeconds` estima os segundos de jogo restantes. O retorno
de `togglePace()` é o novo estado do pedido. A aceleração se encerra
ao chegar, ao entrar nos últimos 90 m ou ao interromper o percurso.
