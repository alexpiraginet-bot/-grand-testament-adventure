# Revisão pedida: movimento, física do corpo e naturalidade

Este arquivo é para quem vai revisar, pessoa ou outro modelo. O dono do jogo viu o vídeo de 23/12/2026 e achou a caminhada do herói e do povo
feia, sem realismo e sem naturalidade. Queremos uma segunda opinião técnica antes de reescrever essa parte.

- Repositório: `alexpiraginet-bot/-grand-testament-adventure`, branch `claude/ios-nativo-swift-250a68`, pasta `ios/`.
- Jogo de mundo aberto na Galileia do século I, em Swift e Metal, para iPhone. Régua de qualidade: Red Dead Redemption 2, sem copiar nada dele.
- Jesus anda sempre ereto, calmo, em postura de comando.

## Onde está o movimento

Tudo em `ios/GTACore/Sources/GTACore/`, lógica pura, sem dependência da Apple.

| Arquivo | O que faz |
| --- | --- |
| `Gait.swift` | cadência do clipe em função da velocidade |
| `Hero/HeroBody.swift` | ordem das camadas do herói: clipe, postura, pés, mãos, roupa |
| `Hero/HeroPosture.swift` | coluna ereta, braços e tronco na corrida, soma do balanço |
| `Hero/Balance.swift` | inclinação nas partidas, paradas e curvas, braços como pêndulo, respiração |
| `Hero/FootPlacement.swift` | contato dos pés, rolagem do calcanhar, rampas e degraus |
| `Hero/ClothSheet.swift`, `Hero/ClothChains.swift` | túnica e manto como malha de juntas simulada, mangas e cabelo em cadeias |
| `PersonPose.swift` | andar e gestos das 31 juntas do povo, tudo por fórmula |
| `Traversal.swift` | velocidades e aceleração do herói |
| `StreetCrowd.swift`, `Townspeople.swift`, `Resident.swift` | para onde o povo anda e em que ritmo |

## Defeitos já confirmados por nós

1. **Um clipe só para tudo.** O herói tem um único `walk`, gerado por IA, tocado mais depressa ou mais devagar de 0,06 a 5,2 m/s. A corrida é
   esse mesmo clipe com correções por cima.
2. **"Andar" é rápido demais.** `Motion.walkSpeed` é 2,5 m/s. Pela fórmula de `cadence`, isso dá 173 passos por minuto com 0,87 m cada um: uma
   pessoa já estaria trotando. A 1,3 m/s a mesma fórmula dá 118 passos por minuto, dentro do normal.
3. **O povo anda por senos.** `solveStep` usa uma passada de amplitude fixa (cerca de 0,30 da altura por passo) em qualquer velocidade. Quadril,
   tronco, ombros e cotovelos são senos na mesma fase. Só mudam altura e um ângulo de braço, então todos andam igual.
4. **A túnica incha.** No meio do balanço da perna, a frente da túnica vira um balão na altura do joelho e a barra fecha por baixo.
5. **Tronco e braços rígidos** no passo lento: pouca rotação de bacia contra os ombros, pouca transferência de peso para o lado.

## O que pedimos

1. Confirme, corrija ou descarte cada defeito acima, com arquivo e linha. Aponte os que não vimos.
2. Diga como ligaria captura de movimento real a este código. A ideia em estudo é a base 100STYLE (CC BY 4.0), com mistura por velocidade e por
   pessoa, mantendo o contato dos pés de `FootPlacement`. Vale mais *motion matching*, árvore de mistura ou curvas cíclicas por junta, com
   dezenas de pessoas em cena num iPhone?
3. Dê números: velocidades de passeio, passo firme, trote e corrida; comprimento do passo por altura; rotação de bacia e tórax; subida e balanço
   lateral do centro de massa; amplitude dos braços.
4. Explique a causa do balão da túnica em `ClothSheet.swift` e uma correção que aguente correr, parar e virar.
5. Ordene as mudanças pelo ganho visível em cada uma.

## Limites

- As malhas do herói, dos discípulos e do povo são privadas e **não estão aqui**. Os testes que precisam delas se pulam sozinhos.
- O que o revisor afirmar sem rodar deve vir marcado como não verificado. Para rodar: `swift test --package-path ios/GTACore`.
- Não envie commits para esta branch. Responda por texto, *issue* ou *pull request* próprio.
