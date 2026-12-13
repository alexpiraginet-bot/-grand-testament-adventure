# Física do barco de pesca

Em **Explorar Cafarnaum**, procure **Barco de pesca** na lista de atividades do mapa. O embarque fica no segundo cais. [Navegação na enseada](NAVEGACAO.md) explica o percurso e os controles.

## O que observar

- Reme paralelo à faixa reservada a um veleiro e depois aproxime a proa em ângulo. A resistência aumenta na direção do contato. O barco conserva o movimento ao longo da faixa e pode contorná-la.
- Se a faixa encontrar a borda da enseada, solte o avanço, reme de ré e faça a curva. **Voltar ao cais** também funciona nesse encontro. A manobra freia a deriva lateral antes de virar.
- Em águas livres, acelere, vire e inverta a curva. O casco demora um pouco a acompanhar a nova inclinação. Os pés se ajustam ao estrado e a posição das mãos governa os remos.
- Ao inverter o sentido da remada, a espuma da viagem anterior continua na água e se dissipa. A nova esteira nasce no lado oposto.
- Acione **Desembarcar** assim que aparecer a ação. A prancha termina de baixar enquanto o personagem se aproxima da borda do casco.

## Modelo físico

O jogo corta o casco de madeira em 65 seções transversais. O cálculo usa 20 camadas abaixo da linha d’água para estimar o volume submerso. A distribuição da largura na superfície fornece a área de flutuação, seu centro e os momentos de área que governam a resposta às inclinações. A tabela aproxima os resultados de `src/harbor-ride-buoyancy.ts`.

| Grandeza no casco jogável | Valor aproximado |
| --- | ---: |
| Área da linha d’água | 7,36 m² |
| Volume submerso de referência | 1,69 m³ |
| Massa adotada para o remador vestido | 78 kg |
| Aumento do calado no centro de flutuação | 10,6 mm |

São escolhas da simulação. A massa adicional desloca água doce com densidade de 1.000 kg/m³. A posição do estrado fica à frente do centro de flutuação e faz a proa baixar ligeiramente em repouso. Em marcha, a aceleração e a reação da água durante a curva alteram essa inclinação. Quatro amostras das ondas definem o plano de equilíbrio. Três movimentos amortecidos seguem a altura, a inclinação longitudinal e o balanço lateral. Junto ao cais a transição converge para a mesma pose usada pelas amarras.

A navegação e a resposta do casco usam subpassos de no máximo 1/120 s. A resistência no contato é proporcional à componente da velocidade que aponta para a região reservada. A faixa inclui a deriva prevista da outra embarcação durante todo o seu ciclo. O limite da enseada é uma restrição do jogo.

O passeio leva apenas o protagonista. Animais guiados e objetos carregados ficam em terra. Os pescadores dos outros barcos fazem parte do cenário animado. O vento move os tecidos da frota. A propulsão do jogador vem dos remos. O cálculo não inclui correntes de navegação, embarque de passageiros, furos no casco ou uma simulação completa da pressão do fluido.

## Verificação

Com as dependências e os recursos do projeto preparados, execute na raiz do repositório.

```sh
npx --no-install tsc --noEmit
node --test test/harbor-ride*.test.ts test/harbor.test.ts test/lake-surface.test.ts
```

O teste de contato mantém os remos em potência máxima por 60 segundos simulados em três direções. Compara as posições a 20, 89, 90, 119, 120 e 144 atualizações por segundo. Cada posição final deve ficar a menos de 2,5 cm das demais na mesma direção. Depois, o barco precisa sair de ré e voltar ao cais. O teste de inversão examina a malha da espuma nos dois perfis gráficos. Essas frequências são entradas de teste em CPU. A taxa de quadros de uma placa de vídeo exige medição no jogo.
