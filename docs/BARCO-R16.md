# Física do barco de pesca

Em **Explorar Cafarnaum**, procure **Barco de pesca** na lista de atividades do mapa. O embarque fica no segundo cais. [Navegação pelo lago](NAVEGACAO.md) explica o percurso e os controles.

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

A navegação e a resposta do casco usam subpassos de no máximo 1/120 s. A resistência no contato é proporcional à componente da velocidade que aponta para a região reservada. A faixa inclui a deriva prevista da outra embarcação durante todo o seu ciclo. O limite da enseada continua em vigor na versão local. Na versão regional, a profundidade, os canais, as margens e os limites do mapa definem a passagem.

O passeio leva apenas o protagonista. Animais guiados e objetos carregados ficam em terra. Os pescadores dos outros barcos fazem parte do cenário animado. Na região, a massa do protagonista deixa de atuar sobre o barco quando ele desembarca no trapiche e volta a atuar ao reembarcar.

## Travessia regional

Em água aberta, o barco também pode avançar à vela. Uma brisa de oeste com rajadas altera a velocidade conforme o rumo. A inclinação transversal acompanha o esforço lateral na vela. A abertura da vela e a frenagem levam tempo. O jogo estima a perda de avanço contra o vento sem reconstruir cada bordo da manobra.

O relógio pode avançar quatro vezes mais depressa durante uma travessia. Os subpassos de até 1/120 s continuam valendo. Assim, o limite da distância movida em um subpasso mantém a mesma escala perto de uma costa. A aceleração é uma conveniência de jogo. A velocidade efetiva exibida no diagnóstico não representa o desempenho histórico da embarcação.

O cálculo não inclui correntes de navegação, passageiros, avarias ou uma simulação completa da pressão do fluido.

## Oficinas dos quatro portos

Na visita livre regional, desembarque e caminhe até a manivela à direita de quem chega pelo trapiche. Aproxime-se de frente e use **E** ou o botão de ação. O guincho ergue a carga, aguarda a próxima ação e então a baixa até o estrado. O comando fica indisponível enquanto a carga se move. Solte objetos e animais guiados antes de operar a manivela. Você pode se afastar durante o movimento e voltar ao ponto de embarque sem esperar pelo guincho.

| Porto | Carga do guincho | Referência visual |
| --- | --- | --- |
| Genesaré | Figos | Bancas de frutas e toldos verdes |
| Magdala | Pescado salgado | Pátio de cerâmica com faixas de ocre vermelho |
| Tibérias | Tecidos | Pórticos com colunas e faixas em púrpura |
| Betsaida | Pescado | Redes abertas, cestos de peixe e toldos azuis |

A composição das oficinas e a distribuição das mercadorias são escolhas de ambientação. A malha regional fornece a altitude das fundações e os acessos. As oficinas ficam fora do cadastro de moradias. Os trabalhadores de cais usam os mesmos modelos articulados dos habitantes, sem entrar na contagem da população. Eles se ocupam dos balcões e das cargas e podem cumprimentar o visitante.

O movimento do cesto combina aceleração limitada, um cabo de comprimento variável, gravidade e amortecimento. A manivela gira conforme o comprimento de cabo recolhido pelo tambor. A mão do protagonista acompanha a manivela quando ele está perto e de frente. O cesto percorre 1,51 m e fica preso ao guincho. Os lotes de carga são parte da cena e não alteram a mochila ou o comércio. A posição do guincho vale para a sessão atual.

Uma segunda barca de pesca fica amarrada no lado oposto ao embarque. Ela acompanha as ondas e os cabos ligam a amurada aos postes. O piloto reserva uma área para todo o casco. Esta barca não recebe passageiros. Os corredores dos armazéns e o acesso à estrada permanecem transitáveis. Paredes, balcões, colunas, carga e bases das árvores têm colisão. A câmera também respeita os telhados.

O jogo prepara a silhueta antes da chegada. A versão detalhada agrupa as superfícies fixas em até oito malhas e reaproveita os mapas de material existentes. Um `Worker` recebe uma grade de 81 alturas locais e devolve os buffers de geometria. Em ambientes sem suporte, a preparação ocorre em pequenos lotes no fluxo principal. O jogo libera os buffers locais e os esqueletos temporários quando o visitante se afasta, preservando os materiais e os modelos compartilhados.

## Verificação

Com as dependências e os recursos do projeto preparados, execute na raiz do repositório.

```sh
npx --no-install tsc --noEmit
node --test test/harbor-ride*.test.ts test/harbor.test.ts test/lake*.test.ts
```

O teste de contato mantém os remos em potência máxima por 60 segundos simulados em três direções. Compara as posições a 20, 89, 90, 119, 120 e 144 atualizações por segundo. Cada posição final deve ficar a menos de 2,5 cm das demais na mesma direção. Depois, o barco precisa sair de ré e voltar ao cais. O teste de inversão examina a malha da espuma nos dois perfis gráficos. Essas frequências são entradas de teste em CPU. A taxa de quadros de uma placa de vídeo exige medição no jogo.

Os testes de `test/lake-quay.test.ts` percorrem a largura das estradas, as entradas das oficinas e o caminho até o guincho. Conferem profundidade e distância das barcas, os controles de içamento e o retorno à animação de caminhada. A simulação exercita de 15 a 144 atualizações por segundo, compara a grade transferida com o relevo exibido e verifica a liberação das malhas ao sair do porto.
