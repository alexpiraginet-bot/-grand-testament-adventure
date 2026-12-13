# Cinco praças da Galileia

Partindo de Cafarnaum, procure as vias que levam às praças de Betsaida, Tibérias, Corazim, Magdala e Genesaré. Cada praça reúne um poço, um banco e bancas de pão, frutas, grãos, cerâmica e peixe. À volta delas há 1.245 casas para visitar. Com as 434 de Cafarnaum, são 1.679 no jogo.

## Entrar e explorar

Aproxime-se da entrada, olhe para a porta e use **E**, **Enter** ou o botão de ação. Se aparecer outra ação, use **Q** ou **Trocar ação**. A porta abre para dentro. Para fechá-la pelo lado de dentro, avance pelo pátio e dê um passo para a direita antes de se virar. Isso deixa livre o arco da folha.

A procura pelos ingredientes do pão é uma maneira de conhecer os vizinhos. Cada pátio tem dois entre quatro objetos de trabalho. Procure grãos, moa a farinha, pegue água no jarro e asse o pão no forno. Nos fundos ficam a esteira para descansar e a lamparina. Compare três casas pelos números mostrados no jogo.

| Casa | Lugar | Planta e objetos |
| --- | --- | --- |
| 513 | Betsaida | Pátio aberto, moinho e grãos. Uma sala ao fundo. |
| 1311 | Magdala | Galeria sobre o jarro e moinho do outro lado do pátio. Uma sala ao fundo. |
| 670 | Tibérias | Forno e jarro perto da entrada. Duas salas com acessos independentes pelo pátio. |

## Quarteirões e dimensões

O [gerador](../src/galilee-towns.ts) distribui fileiras de casas em dois lados de cada rua. Em Betsaida os grupos se abrem no relevo. Em Tibérias o eixo principal é quase paralelo ao lago. Em Corazim cinco conjuntos acompanham a encosta. Em Magdala os quarteirões se cruzam em direção ao porto. Genesaré tem travessas mais espaçadas e ocupação mais solta.

| Localidade | Casas | Pátio aberto | Galeria lateral | Duas salas | Salas cobertas | Janelas |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Betsaida | 221 | 95 | 93 | 33 | 254 | 486 |
| Tibérias | 378 | 126 | 130 | 122 | 500 | 897 |
| Corazim | 214 | 85 | 82 | 47 | 261 | 485 |
| Magdala | 252 | 84 | 98 | 70 | 322 | 587 |
| Genesaré | 180 | 76 | 67 | 37 | 217 | 406 |
| **Total regional adicionado** | **1.245** | **466** | **470** | **309** | **1.554** | **2.861** |

As três colunas de plantas classificam cada casa uma única vez. As de duas salas também têm galeria. Os 169 trechos de ruas locais somam 4,72 km entre as casas, além das estradas regionais. As faixas de terra batida terminam antes das praças e dos degraus. Becos e travessas podem ser percorridos mesmo onde não há uma faixa marcada.

- As [praças](../src/galilee-sites.ts) preservam no mínimo 10 m de raio sem casas. A posição de referência de cada lugar também fica livre. Em Tibérias, deslocar a praça 190 m para leste reduziu a inclinação do centro de cerca de 36% para menos de 2%.
- O gerador afasta as casas pelo menos 20 m da água no terreno do jogo. Ele verifica o entorno na grade de 12 m da superfície visível. A altura da fundação fica limitada a 1,34 m e a escada a cinco degraus.
- Cada [planta](../src/dwelling-plan.ts) define a posição da parede, os vãos, o giro da porta, a escada e os objetos. O vão da entrada tem 1,54 m de largura. As passagens internas têm 1,44 m. A mesma geometria informa o desenho e o teste de colisão.

## A feira e os viajantes

O jogo cadastra **3.483 moradores** e **2.341 viajantes** quando o relevo regional e os modelos de moradores estão disponíveis. O elenco de referência tem **5.824 pessoas**. Os 318 novos moradores entram depois dos 3.165 anteriores para conservar a identidade de quem já estava nas ruas. Há clientes que chegam às bancas, duplas que conversam, vizinhos que atravessam uma praça e pessoas que percorrem as ruas entre quarteirões.

A [simulação de viagens](../src/galilee-caravans.ts) organiza 910 duplas e 521 pessoas sozinhas. Cada grupo percorre uma das faixas de ida e volta das estradas. Quem se aproxima pode parar para um cumprimento ou contornar um obstáculo. Depois de uma breve separação, o parceiro reduz o passo e espera.

Ao longe, o jogo calcula o avanço pelo tempo de simulação. Ao chegar perto, os viajantes usam o mesmo controle de movimento, contatos e interações dos demais moradores. A pausa interrompe o relógio das viagens. Os perfis de atividade limitam as pessoas selecionadas ao redor do jogador. A distância, os obstáculos e a câmera podem reduzir a quantidade visível.

| Perfil | Raio de seleção | Máximo de pessoas selecionadas |
| --- | ---: | ---: |
| Moderada | 38 m | 40 |
| Alta | 70 m | 100 |
| Intensa | 90 m | 156 |
| Máxima | 118 m | 240 |

Na comparação da praça de Tibérias, o jogador ficou parado no centro. A cada 0,05 s, contou-se quem estava em um raio de 15 m na atividade máxima. A configuração anterior incluía os 3.165 moradores, com os mesmos lotes e bancas. A atual inclui os novos encontros e as viagens. Após 15 s, havia 12 pessoas na primeira simulação e 45 na segunda. Delas, 5 e 22, respectivamente, caminhavam acima de 0,1 m/s. É uma amostra reproduzível da simulação com os modelos de referência. O fluxo varia com o lugar e a trajetória do jogador.

## Fontes e interpretação

A [grade de elevação moderna e as referências geográficas](RELEVO-GALILEIA.md) situam os povoados. Os lotes, as ruas e as quantidades de casas são escolhas para a aventura. Genesaré nomeia uma região e a localização de [Betsaida](https://www.bibleplaces.com/bethsaida/) continua em debate. O [mapa bíblico regional](https://www.churchofjesuschrist.org/study/scriptures/bible-maps/map-11?lang=eng) serve como referência de leitura do entorno do lago.

A descrição de [Corazim pela autoridade israelense de parques](https://en.parks.org.il/reserve-park/korazim-national-park/) orientou a divisão em conjuntos de casas com pátio e vielas. Parte dos vestígios visíveis pertence a períodos posteriores ao cenário do jogo. O mercado e o porto de [Magdala](https://www.bibleplaces.com/magdala/) e os relatos do eixo urbano em [Tibérias](https://www.seetheholyland.net/tiberias/) orientaram o desenho. A implantação no jogo é uma interpretação artística. Os traçados e as dimensões não pretendem reproduzir um levantamento arqueológico do século I.

## Como verificar

Com Node 24 e as dependências do projeto instaladas, execute na raiz do repositório.

```sh
node --test test/galilee-towns.test.ts test/galilee-field.test.ts test/dwellings.test.ts test/household.test.ts
node --test test/galilee-caravans.test.ts test/street-life.test.ts test/street-motion-fidelity.test.ts
```

O teste usa a grade regional e as estradas do jogo. Procura acesso entre cada praça e cada escada em uma malha de 64 cm com folga de 46 cm em casas, entradas e mobiliário da feira. Nos últimos metros, usa o controlador de colisão para subir a escada, testar a porta fechada, abrir, entrar, fechar pelo lado de dentro, reabrir e sair. Confere a passagem para cada sala e uma posição de interação para cada um dos 4.980 objetos domésticos. Essa verificação mede o acesso estático. Pessoas, animais, vegetação e objetos transportados exigem verificações em jogo.


O ensaio de circulação verifica o cadastro nos diferentes perfis, as posições de serviço da feira e as rotas de missão com um acompanhante. Inclui uma câmera parada na estrada para testar a passagem das duplas, o comportamento durante uma conversa, a pausa e a retomada. Os testes rodam com Node, sem renderização.
