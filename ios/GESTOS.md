# Os gestos livres

Seis coisas que ele pode fazer em qualquer lugar, com as mãos livres. Ficam no botão **Gestos**: um toque abre o leque, um toque
escolhe. O que não dá para fazer agora aparece apagado, e tocar nele diz o motivo. Escolhido com o analógico empurrado, o gesto começa quando ele
é solto, e o jogo avisa. Nenhum gesto cura, multiplica ou pede leitura antes.

| Gesto | O que ele faz | Como a rua responde |
| --- | --- | --- |
| Orar | Fica ereto, abre as mãos e levanta os olhos. Aparece Marcos 1:35 ou 6:46 | O som baixa, quem está perto para com respeito |
| Abençoar | Vira-se para quem está mais perto e estende a mão | Alguns inclinam a cabeça, um responde e se lembra depois |
| Sentar-se | Desce sobre um joelho e uma mão até o chão firme e plano, com as costas retas. Andar ou pular levanta | — |
| Ensinar | Diz Marcos 4:3-9, e na vez seguinte 4:14-20, versículo por versículo | Quem está livre vem andando, um de cada vez, e forma um meio círculo |
| Repartir o pão | Parte um pão da bolsa e entrega os pedaços | Até quatro pessoas recebem, a mais cansada primeiro, e agradecem |
| Chamar | Estende a mão a quem está à frente dele | A pessoa caminha com ele e depois se despede |

## Ensinar

- Serve de pé ou sentado. De pé, ele primeiro se vira para o lado que tem lugar e onde a câmera vê quem ouve, longe das bancas.
- "Próximo versículo" adianta. Sem tocar em nada, o ensino segue sozinho e termina depois do último versículo. "Encerrar o ensino", o
  próprio gesto ou andar terminam antes. Interrompido cedo, o mesmo trecho volta na próxima vez.
- Enquanto alguém de uma missão fala, o versículo espera e depois aparece. Nenhum é gasto sem ser visto. Vale também para a oração.
- O limite de ouvintes segue a qualidade: 6, 9, 12 ou 16 (`StreetActivity.listeners`). Parte da primeira fila se senta no chão.
- Só há lugar onde ninguém atrapalha: longe de porta, banca e passagem, com o olhar livre até ele. Em 651 de 732 pontos da vila cabem doze.
- Onde a rua é estreita o jogo avisa, e quem passa só para um pouco, olha e segue.
- A câmera dá a volta quando ele começa, e se preciso mais duas vezes, para mostrar quem chegou. Se o jogador mexer nela, ela fica onde ele a pôs.
- Quem trabalha ou vende levanta a cabeça por um momento e continua.
- No fim vão embora aos poucos. Alguns contam o que ouviram, e só do que foi dito mesmo. Um ou dois podem seguir com ele.

## Repartir o pão

- Gasta **um** pão, no momento em que o primeiro pedaço é entregue. Quem sai andando antes disso continua com o pão na bolsa.
- O pão sai da dobra do manto e volta para lá se ele parar. Na missão dos cinco pães é igual.
- Cada um tem o seu lugar num arco, a um braço do outro. O pedaço passa da mão dele para a mão da pessoa, que o come em três mordidas.
- Sem pão, o botão diz onde assar ou comprar. Sentado, ele precisa se levantar.

## Chamar

- Quem é chamado vem até ele, mesmo dando a volta numa parede.
- Até três pessoas, no próprio passo e sem empurrar. Cada uma procura caminho em volta de gente e bancas enquanto anda. Duas andam ao lado dele, onde o jogador as vê, e a terceira atrás. Onde a rua aperta, todas
  vão atrás. Quando ele para, elas esperam olhando para ele.
- Quem anda devagar demais agradece e fica.
- "Seguir seu caminho", com ele parado ao lado delas, despede todas. Sozinhas, elas voltam depois de 95 segundos de companhia, a 75 metros de
  onde estavam, se ficarem 17 metros para trás ou se ele ficar mais de 40 segundos numa casa ou num píer. Quando ele monta ou entra num barco,
  despedem-se logo.
- Os discípulos continuam com o caminho deles (`Calling`) e não contam nessas três.

## As regras por baixo

- `GTACore/Game/FreeGestures.swift` é o corpo e o tempo dos gestos. `StreetGestures.swift` diz o que acontece nos três da rua.
  `StreetCircle.swift` move a gente: cada um deixa o que fazia, anda com os próprios pés e volta. Ninguém pula de lugar à vista.
- Missão que precisa das mãos dele, cena, noite e viagem vencem: todos são soltos e voltam andando. Só quem está fora da vista já aparece de
  volta no lugar, como o resto da rua. Depois de uma noite dormida, todos estão nas suas coisas.
- O círculo não é salvo. O que fica salvo é a lembrança de quem ouviu, comeu ou caminhou com ele, escrita na hora. Quem ainda está com ele fala do
  que está acontecendo, no mesmo dia fala de hoje, e só depois daquele dia.
- Sentado, a túnica é **assentada** sobre as pernas, coluna por coluna, da cintura até a barra no chão (`Hero/SeatedRobe.swift`). Solta, ela virava do
  avesso nas canelas. O pão na mão de alguém pertence à pessoa desenhada (`DrawnPerson.bread`): quem sai da imagem leva o pão junto.
- Versículos vêm de `Dados/missoes/textos/mc-semeador.json`. O resto é "Narrativa do jogo".

## Limites

- Crianças não aparecem no jogo, então não aparecem aqui.
- Quem carrega cesto ouve de pé e não recebe pão.
- Correndo, ele deixa os acompanhantes para trás. Na rua estreita o terceiro pode ficar uns 7 metros atrás e chega quando ele para.
- Com o celular em pé a imagem é estreita, e quem anda ao lado dele quase sempre fica fora dela. Com o celular deitado, aparece em cerca de quatro
  quintos do caminho.
- `StreetGesturesTests` olha todos, em cada quadro: parede, casa, porta, chão, distância e salto.
